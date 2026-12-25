#!/usr/bin/env python3
"""Exercise the platform mapping, safe archive extraction and real LuaLS in a temp Git project."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zipfile

from install import ASSETS, VERSION, asset, executable, install, unpack, verify

SKILL = Path(__file__).resolve().parents[1]


def test_packages(downloads):
    for (system, arch), (suffix, digest) in ASSETS.items():
        name, expected = asset(system, arch)
        assert name == f"lua-language-server-{VERSION}-{suffix}"
        assert digest == expected
        if downloads:
            # Optional directory containing the official archives under their
            # published filenames. Only execute the current platform's binary.
            archive = downloads / name
            verify(archive, expected)
            with tempfile.TemporaryDirectory() as tmp:
                out = Path(tmp) / "extract"
                unpack(archive, out)
                binary = executable(out, system)
                assert binary.is_file() and (out / "meta").is_dir() and (out / "script").is_dir()
                if system != "Windows" and os.name != "nt":
                    assert os.access(binary, os.X_OK)
                if system == "Windows":
                    assert binary.read_bytes()[:2] == b"MZ"
    assert asset("Linux", "aarch64") == asset("Linux", "arm64")
    assert asset("Windows", "AMD64") == asset("Windows", "x64")
    try:
        asset("Windows", "ARM64")
    except RuntimeError:
        pass
    else:
        raise AssertionError("Windows arm64 has no native 3.19.4 release")

    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        payload = tmp / "payload"
        payload.write_bytes(b"test")
        verify(payload, hashlib.sha256(b"test").hexdigest())
        try:
            verify(payload, "0" * 64)
        except RuntimeError:
            pass
        else:
            raise AssertionError("Bad digest accepted")
        for ext in (".zip", ".tar.gz"):
            archive = tmp / ("malicious" + ext)
            if ext == ".zip":
                with zipfile.ZipFile(archive, "w") as out:
                    out.writestr("../escaped", "bad")
            else:
                with tarfile.open(archive, "w:gz") as out:
                    out.add(payload, arcname="../escaped")
            try:
                unpack(archive, tmp / ("extract" + ext))
            except RuntimeError:
                pass
            else:
                raise AssertionError("Unsafe path accepted")
            assert not (tmp / "escaped").exists()
    print("PASS: platform assets, digest verification, archive traversal rejection", flush=True)


def test_git_and_server():
    binary = install(SKILL / "server")
    assert install(SKILL / "server") == binary
    with tempfile.TemporaryDirectory(prefix="rizu-luals-test-") as tmp:
        root = Path(tmp).resolve()
        skill = root / ".agents/skills/luals"
        skill.mkdir(parents=True)
        shutil.copytree(SKILL / "scripts", skill / "scripts", ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copy(SKILL / ".gitignore", skill)
        cache = skill / "server"
        cache.mkdir()
        shutil.copytree(binary.parent.parent, cache / binary.parent.parent.name)

        def git(*args):
            return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()

        def write(path, content):
            (root / path).write_text(content, encoding="utf-8")

        def cli(*args):
            return subprocess.run(
                [sys.executable, str(skill / "scripts/luals.py"), *args],
                cwd=root, text=True, capture_output=True,
            )

        git("init", "-q")
        git("config", "user.name", "LuaLS integration test")
        git("config", "user.email", "test@example.invalid")
        git("config", "core.autocrlf", "false")
        write(".gitignore", "ignored.lua\n/.agents/skills/luals/server/\n")
        write(".luarc.json", json.dumps({
            "runtime.version": "LuaJIT", "workspace.checkThirdParty": False,
            "diagnostics.globals": [],
        }))
        for path in [
            "staged.lua", "unstaged.lua", "reverted.lua", "delete.lua",
            "rename.lua", "later-deleted.lua", "committed.lua", "readme.txt",
        ]:
            write(path, "return 1\n" if path.endswith(".lua") else "initial\n")
        git("add", ".")
        git("commit", "-qm", "baseline")
        base = git("rev-parse", "HEAD")
        write("committed.lua", "return 2\n")
        git("add", "committed.lua")
        git("commit", "-qm", "committed Lua change")

        r = cli("check-changes", "--format", "json")
        assert r.returncode == 0 and json.loads(r.stdout) == {"files": [], "count": 0}, r
        write("staged.lua", "return 2\n")
        git("add", "staged.lua")
        write("unstaged.lua", "return 3\n")
        write("reverted.lua", "return 4\n")
        git("add", "reverted.lua")
        write("reverted.lua", "return 1\n")
        write("later-deleted.lua", "return 5\n")
        git("add", "later-deleted.lua")
        (root / "later-deleted.lua").unlink()
        (root / "delete.lua").unlink()
        git("mv", "rename.lua", "renamed space.lua")
        write("untracked space.lua", "return 6\n")
        write("unicode-ñ.lua", "return 7\n")
        if os.name != "nt":
            write("weird\nline.lua", "return 8\n")
        write("ignored.lua", "return not_defined\n")
        write("readme.txt", "changed\n")
        outside = Path(sys.executable).resolve()
        try:
            (root / "outside.lua").symlink_to(outside)
        except OSError:
            pass  # Windows may restrict symlink creation.

        expected = ["renamed space.lua", "reverted.lua", "staged.lua", "unicode-ñ.lua", "unstaged.lua", "untracked space.lua"]
        if os.name != "nt":
            expected.append("weird\nline.lua")
        expected.sort()
        r = cli("check-changes", "--list", "--format", "json")
        assert r.returncode == 0 and json.loads(r.stdout) == expected, r
        r = cli("check-changes", "--list", "--format", "json", "--base", base)
        assert r.returncode == 0 and json.loads(r.stdout) == ["committed.lua"] + expected, r
        r = cli("check-changes", "--list", "--base", "not-a-real-ref")
        assert r.returncode == 2, r
        print("PASS: Git selection (staged, unstaged, untracked, rename, delete, base range, special names, ignored cache)", flush=True)

        write("untracked space.lua", "return nonexistent_fixture_variable\n")
        r = cli("check-changes", "--format", "json")
        assert r.returncode == 1, r
        assert any(
            f["file"] == "untracked space.lua"
            and any(d["code"] == "undefined-global" for d in f["diagnostics"])
            for f in json.loads(r.stdout)["files"]
        ), r
        r = cli("check", "untracked space.lua", "--format", "json", "--fast")
        assert r.returncode == 1, r
        write("untracked space.lua", "return 6\n")
        r = cli("check-changes", "--format", "json")
        assert r.returncode == 0 and json.loads(r.stdout)["count"] == 0, r
        print("PASS: genuine LuaLS 3.19.4 diagnostic (exit 1), single file, corrected files (exit 0)", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", type=Path, help="directory with all six official release archives")
    args = parser.parse_args()
    test_packages(args.assets)
    test_git_and_server()
