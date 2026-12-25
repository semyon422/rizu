#!/usr/bin/env python3
"""Check all Git-changed Lua files using a single headless LuaLS workspace."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from install import install
from lsp import LanguageServer, LEVELS

SKILL = Path(__file__).resolve().parents[1]
ROOT = SKILL.parents[2]


def git(root, *args):
    result = subprocess.run(["git", "-C", str(root), *args], capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr.decode("utf-8", errors="replace").strip() or f"git {' '.join(args)} failed")
    return result.stdout


def project_root(root):
    path = Path(os.fsdecode(git(root, "rev-parse", "--show-toplevel").rstrip(b"\r\n"))).resolve()
    if path != root.resolve():
        raise RuntimeError(f"Expected the repository root at {root}, found {path}")
    return path


def existing_lua(root, name):
    path = root / name
    # Ignore deletions, gitlinks, and symlinks (including symlinks in ancestors).
    return name.endswith(".lua") and path.is_file() and path.resolve() == path


def changed_files(root, base=None):
    root = project_root(root)
    names = set()

    def include(data):
        names.update(os.fsdecode(name) for name in data.split(b"\0") if name)

    def diff(*args):
        include(git(root, "diff", "--name-only", "-z", "--no-renames", "--diff-filter=ACMRTUXB", *args, "--"))

    diff("--cached")
    diff()
    include(git(root, "ls-files", "--others", "--exclude-standard", "-z"))
    if base:
        ref = git(root, "rev-parse", "--verify", "--end-of-options", base + "^{commit}").decode("ascii").strip()
        merge_base = git(root, "merge-base", "HEAD", ref).decode("ascii").strip()
        diff(merge_base, "HEAD")
    return sorted(name for name in names if existing_lua(root, name))


def report(files, fmt):
    count = sum(len(file["diagnostics"]) for file in files)
    if fmt == "json":
        print(json.dumps({"files": files, "count": count}, indent=2))
    else:
        for file in files:
            for item in file["diagnostics"]:
                code = f" [{item['code']}]" if item["code"] is not None else ""
                print(f"{file['file']}:{item['line']}:{item['column']}: {item['severity']}: {item['message']}{code}")
        print(f"{count} diagnostic(s) across {len(files)} Lua file(s)")
    return 1 if count else 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("install", help="download and verify the pinned LuaLS release")
    changes = sub.add_parser("check-changes", help="check the Git worktree and optionally a PR range")
    changes.add_argument("--base", metavar="REF")
    changes.add_argument("--list", action="store_true", help="only list selected paths")
    check = sub.add_parser("check", help="check specific project Lua files")
    check.add_argument("paths", nargs="+")
    for p in (changes, check):
        p.add_argument("--level", choices=LEVELS, default="Warning")
        p.add_argument("--format", choices=("pretty", "json"), default="pretty")
        p.add_argument("--fast", action="store_true", help="preliminary check without waiting for workspace diagnostic settlement")

    argv = sys.argv[1:] if argv is None else argv
    args = parser.parse_args(argv or ["check-changes"])
    root = project_root(ROOT)
    if args.command == "install":
        print(install(SKILL / "server"))
        return 0
    if args.command == "check-changes":
        names = changed_files(root, args.base)
        if args.list:
            print(json.dumps(names, indent=2) if args.format == "json" else "\n".join(names))
            return 0
    else:
        names = sorted({Path(name).as_posix() for name in args.paths})
        for name in names:
            if Path(name).is_absolute() or ".." in Path(name).parts or not existing_lua(root, name):
                raise RuntimeError(f"Expected an existing project-relative regular Lua file: {name}")
    files = []
    if names:
        binary = install(SKILL / "server")
        with tempfile.TemporaryDirectory(prefix="rizu-luals-") as log_dir:
            with LanguageServer(binary, root, Path(log_dir)) as server:
                if not args.fast:
                    server.settle()
                for name in names:
                    files.append({"file": name, "diagnostics": server.diagnostics(root / name, args.level)})
    return report(files, args.format)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(f"luals: {error}", file=sys.stderr)
        sys.exit(2)
