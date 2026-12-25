"""Install the exact, checksummed official LuaLS release for this machine."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import platform
import shutil
import stat
import subprocess
import tarfile
import tempfile
import urllib.request
import zipfile

VERSION = "3.19.4"
RELEASE = f"https://github.com/LuaLS/lua-language-server/releases/download/{VERSION}"
# Official GitHub release asset SHA-256 values:
# https://github.com/LuaLS/lua-language-server/releases/tag/3.19.4
ASSETS = {
    ("Linux", "x64"): ("linux-x64.tar.gz", "a43117ea088ff99c5b312e57c2d491d5fe4d31c9014550778d95aee1e356a558"),
    ("Linux", "arm64"): ("linux-arm64.tar.gz", "daf2d6378fb77f33276918503e2bef365c68f5b53961e0a6a66ae22657340e6d"),
    ("Darwin", "x64"): ("darwin-x64.tar.gz", "3072a274b6b912a3b5c683d908f54d25be24b09df89a2f4eef39376766087bd4"),
    ("Darwin", "arm64"): ("darwin-arm64.tar.gz", "989887857042ee424e0685f2c75cf0081e4e939a56ffcbac4b4a393988066993"),
    ("Windows", "x64"): ("win32-x64.zip", "2e4c5e5bf7c0efc88af194c16e5defe2bda684ed9c26bdcdfeb8408ca889e95c"),
    ("Windows", "ia32"): ("win32-ia32.zip", "76ecbd8e1799c41d11cd58f84a79c6c4f75bdc4c332fba7dbbab7a4152ff8408"),
}


def asset(system=None, machine=None):
    system = system or platform.system()
    machine = (machine or platform.machine()).lower()
    arch = {
        "amd64": "x64", "x86_64": "x64", "x64": "x64",
        "aarch64": "arm64", "arm64": "arm64",
        "ia32": "ia32", "x86": "ia32", "i386": "ia32", "i486": "ia32", "i586": "ia32", "i686": "ia32",
    }.get(machine)
    if (system, arch) not in ASSETS:
        raise RuntimeError(f"No official LuaLS {VERSION} binary for {system} {machine}. See {RELEASE}")
    suffix, digest = ASSETS[system, arch]
    return f"lua-language-server-{VERSION}-{suffix}", digest


def executable(directory: Path, system=None) -> Path:
    return directory / "bin" / ("lua-language-server.exe" if (system or platform.system()) == "Windows" else "lua-language-server")


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify(path, expected):
    actual = sha256(path)
    if actual != expected:
        raise RuntimeError(f"SHA-256 mismatch for {Path(path).name}: expected {expected}, got {actual}")


def safe_path(root, name):
    # Reject absolute paths, traversal, backslash/drive tricks, and symlinks.
    relative = PurePosixPath(name)
    if relative.is_absolute() or "\\" in name or ":" in name or ".." in relative.parts:
        raise RuntimeError(f"Unsafe archive path: {name!r}")
    return root.joinpath(*relative.parts)


def unpack(archive, root):
    root.mkdir()
    if archive.name.endswith(".zip"):
        with zipfile.ZipFile(archive) as source:
            for member in source.infolist():
                target = safe_path(root, member.filename)
                mode = member.external_attr >> 16
                if stat.S_ISLNK(mode):
                    raise RuntimeError(f"Unexpected symlink in archive: {member.filename}")
                if member.is_dir():
                    target.mkdir(parents=True, exist_ok=True)
                else:
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with source.open(member) as src, target.open("xb") as dst:
                        shutil.copyfileobj(src, dst)
    else:
        with tarfile.open(archive, "r:gz") as source:
            for member in source:
                target = safe_path(root, member.name)
                if member.isdir():
                    target.mkdir(parents=True, exist_ok=True)
                elif member.isfile():
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with source.extractfile(member) as src, target.open("xb") as dst:
                        shutil.copyfileobj(src, dst)
                    target.chmod(member.mode & 0o777)
                else:
                    raise RuntimeError(f"Unexpected archive entry: {member.name}")


def check_version(binary):
    if not binary.is_file():
        raise RuntimeError(f"LuaLS executable missing: {binary}")
    try:
        version = subprocess.run(
            [str(binary), "--version"], cwd=binary.parent.parent,
            check=True, capture_output=True, text=True, timeout=30,
        ).stdout.strip()
    except (OSError, subprocess.SubprocessError) as error:
        raise RuntimeError(f"Cannot execute LuaLS {binary}: {error}") from error
    if version != VERSION:
        raise RuntimeError(f"Expected LuaLS {VERSION}, got {version!r}")


def install(cache: Path) -> Path:
    name, digest = asset()
    target = cache / name.removesuffix(".tar.gz").removesuffix(".zip")
    stamp = {"asset": name, "sha256": digest}
    binary = executable(target)

    def verify_cache():
        try:
            if json.loads((target / ".install.json").read_text(encoding="utf-8")) != stamp:
                raise RuntimeError("installation marker does not match release")
            check_version(binary)
        except (OSError, ValueError, RuntimeError) as error:
            raise RuntimeError(f"Invalid LuaLS cache {target}; delete that generated directory and retry: {error}") from error
        return binary

    if target.exists():
        return verify_cache()
    cache.mkdir(parents=True, exist_ok=True)
    # Construct and validate privately, then publish the whole directory at once.
    # A failed download never leaves a half-open installation at the final path.
    with tempfile.TemporaryDirectory(prefix=".install-", dir=cache) as temporary:
        temporary = Path(temporary)
        archive = temporary / name
        url = f"{RELEASE}/{name}"
        import sys
        print(f"Downloading LuaLS {VERSION}: {url}", file=sys.stderr)
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "rizu-luals"})
            with urllib.request.urlopen(request, timeout=60) as source, archive.open("wb") as destination:
                shutil.copyfileobj(source, destination)
        except OSError as error:
            raise RuntimeError(f"Cannot download {url}: {error}. Check network access to GitHub and retry.") from error
        verify(archive, digest)
        extracted = temporary / "extracted"
        unpack(archive, extracted)
        check_version(executable(extracted))
        (extracted / ".install.json").write_text(json.dumps(stamp) + "\n", encoding="utf-8")
        try:
            extracted.rename(target)
        except OSError:
            # Concurrent installs may race; only reuse a fully validated result.
            if not target.exists():
                raise
            return verify_cache()
    return binary
