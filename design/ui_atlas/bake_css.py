#!/usr/bin/env python3
import argparse
from hashlib import sha256
from html import escape
from io import BytesIO
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "build/ui_atlas/css"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def chrome_path(requested=None):
    if requested:
        path = shutil.which(requested)
        require(path, f"Chrome executable not found: {requested}")
        return path
    for name in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "chrome", "msedge"):
        path = shutil.which(name)
        if path:
            return path
    raise ValueError("Install Chrome or Chromium, or specify --chrome /path/to/chrome.")


def local_fixture(html, base):
    policy = ("default-src 'none'; style-src 'unsafe-inline' file:; img-src file: data:; "
              "font-src file: data:; script-src 'unsafe-inline' file:; "
              "connect-src 'none'; form-action 'none'; base-uri file:")
    header = (f'<meta http-equiv="Content-Security-Policy" content="{policy}">'
              f'<base href="{escape(Path(base).resolve().as_uri() + "/", quote=True)}">'
              '<style>html,body{margin:0!important;padding:0!important;background:transparent!important;overflow:hidden}'
              '*,*::before,*::after{transition:none!important;animation:none!important}</style>')
    position = re.search(r"<head\b[^>]*>", html, re.I) or re.search(r"<!doctype[^>]*>", html, re.I)
    at = position.end() if position else 0
    return html[:at] + header + html[at:]


def capture_page(chrome, html, base, viewport, scale):
    require(isinstance(viewport, (list, tuple)) and len(viewport) == 2 and
            all(type(n) is int and n > 0 for n in viewport), "viewport must contain two positive integers")
    require(type(scale) is int and 1 <= scale <= 4, "scale must be an integer from 1 to 4")
    width, height = viewport
    # shortcut: CLI screenshot bounds are exact, not CSS viewport metrics; use CDP if viewport-unit fixtures are needed.
    with tempfile.TemporaryDirectory(prefix="rizu-css-atlas-") as directory:
        tmp = Path(directory)
        page, png = tmp / "bake.html", tmp / "bake.png"
        page.write_text(local_fixture(html, base), encoding="utf-8")
        command = [
            chrome, "--headless", "--no-sandbox", "--disable-gpu",
            "--disable-background-networking", "--disable-component-update", "--disable-sync",
            "--disable-quic", "--host-resolver-rules=MAP * ~NOTFOUND",
            "--proxy-server=http://127.0.0.1:9", "--proxy-bypass-list=<-loopback>",
            "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
            "--hide-scrollbars", "--no-first-run", "--virtual-time-budget=1000", f"--user-data-dir={tmp / 'profile'}",
            "--default-background-color=00000000", f"--force-device-scale-factor={scale}",
            f"--window-size={width},{height}", f"--screenshot={png}", page.as_uri(),
        ]
        run = subprocess.run(command, capture_output=True, text=True, timeout=90)
        if run.returncode or not png.exists():
            raise RuntimeError(f"Chrome capture failed: {run.stderr}")
        with Image.open(png) as screenshot:
            source = screenshot.convert("RGBA")
    require(source.size == (width * scale, height * scale), f"unexpected screenshot size: {source.size}")
    require(source.getpixel((0, 0))[3] == 0, "sprite fixture must leave its top-left pixel transparent")
    return source


def extract_sprite(source, name, spec, scale):
    require(isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9_]+", name), f"invalid sprite name: {name}")
    require(isinstance(spec, dict) and set(spec) <= {"crop", "caps", "mask", "compact", "trim"},
            f"{name}: unknown sprite metadata")
    crop = spec.get("crop")
    require(isinstance(crop, (list, tuple)) and len(crop) == 4 and
            all(type(n) is int for n in crop), f"{name}: crop must be [x, y, width, height]")
    x, y, w, h = (n * scale for n in crop)
    require(x >= 0 and y >= 0 and w > 0 and h > 0 and
            x+w <= source.width and y+h <= source.height, f"{name}: crop outside screenshot")
    for flag in ("mask", "compact", "trim"):
        require(type(spec.get(flag, False)) is bool, f"{name}: {flag} must be boolean")
    art = source.crop((x, y, x+w, y+h))
    alpha = art.getchannel("A")
    bounds = alpha.getbbox()
    require(bounds, f"{name}: crop contains no visible pixels")
    if spec.get("mask"):
        art = Image.new("RGBA", art.size, (255, 255, 255, 0))
        art.putalpha(alpha)
    caps = spec.get("caps")
    if caps is not None:
        require(type(caps) is int and caps > 0 and 2*caps*scale < art.width, f"{name}: invalid cap width")
        caps *= scale
    if spec.get("trim"):
        require(caps is None, f"{name}: trim cannot change fixed cap geometry")
        # Symmetric trimming preserves the sprite center.
        x0, y0, x1, y1 = bounds
        dx = max(0, min(x0, art.width-x1)-1)
        dy = max(0, min(y0, art.height-y1)-1)
        art = art.crop((dx, dy, art.width-dx, art.height-dy))
    if spec.get("compact"):
        require(caps is not None and 2*caps+scale <= art.width, f"{name}: compact requires horizontal caps")
        middle = min(art.width // 2, art.width-caps-scale)
        compact = Image.new("RGBA", (caps*2+scale, art.height))
        compact.paste(art.crop((0, 0, caps, art.height)), (0, 0))
        compact.paste(art.crop((middle, 0, middle+scale, art.height)), (caps, 0))
        compact.paste(art.crop((art.width-caps, 0, art.width, art.height)), (caps+scale, 0))
        art = compact
    require(art.width <= 2046 and art.height <= 2046, f"{name}: exceeds atlas dimensions")
    return art, caps


def load_fixture(manifest):
    manifest = Path(manifest)
    definition = json.loads(manifest.read_text(encoding="utf-8"))
    require(isinstance(definition, dict) and set(definition) <= {"html", "viewport", "scale", "sprites", "inputs"},
            f"{manifest}: invalid fixture metadata")
    relative = definition.get("html")
    require(isinstance(relative, str) and not Path(relative).is_absolute(), f"{manifest}: specify a local relative HTML file")
    html = (manifest.parent / relative).resolve()
    require(html.is_relative_to(manifest.parent.resolve()) and html.is_file() and html.suffix.lower() == ".html",
            f"{manifest}: missing local HTML fixture")
    require(isinstance(definition.get("sprites"), dict), f"{manifest}: sprites must be an object")
    inputs = definition.get("inputs", [])
    require(isinstance(inputs, list) and all(isinstance(p, str) and not Path(p).is_absolute() for p in inputs),
            f"{manifest}: inputs must be local relative paths")
    dependencies = [(manifest.parent / p).resolve() for p in inputs]
    for path in dependencies:
        require(path.is_relative_to(ROOT) and not path.is_relative_to(ROOT / "build") and
                path not in (ROOT / "resources/ui/atlas.png", ROOT / "ui/AtlasData.lua") and path.is_file(),
                f"{manifest}: invalid authoring input: {path}")
    return {"html": html.read_text(encoding="utf-8"), "base": html.parent,
            "viewport": definition.get("viewport"), "scale": definition.get("scale", 2),
            "sprites": definition["sprites"], "inputs": dependencies}


def source_fingerprint():
    files = {HERE / "bake_css.py", HERE / "acrylic_fixtures.py", HERE / "acrylic_fixtures.css",
             ROOT / "design/acrylic-controls.css", ROOT / "design/acrylic-controls.html", ROOT / "design/acrylic-dropdown.css"}
    for directory in (HERE / "css", ROOT / "resources/fonts"):
        files.update(p for p in directory.rglob("*") if p.is_file() and "__pycache__" not in p.parts)
    for manifest in (HERE / "css").glob("*.json"):
        files.update(load_fixture(manifest)["inputs"])
    digest = sha256()
    for path in sorted(files):
        digest.update(path.relative_to(ROOT).as_posix().encode("utf-8") + b"\0")
        digest.update(sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def cache_files(output):
    paths = sorted(output.glob("*.png")) + [output / "strips.json"]
    return {path.name: sha256(path.read_bytes()).hexdigest() for path in paths}


def write_cache_stamp(output, fingerprint):
    stamp = {"source": fingerprint, "files": cache_files(output)}
    (output / "cache.json").write_text(json.dumps(stamp, indent=2, sort_keys=True) + "\n")


def validate_cache(output=OUT):
    try:
        stamp = json.loads((output / "cache.json").read_text())
        require(isinstance(stamp, dict) and stamp.get("source") == source_fingerprint(),
                "authoring inputs changed")
        require(stamp.get("files") == cache_files(output), "generated files changed")
    except (OSError, ValueError) as error:
        raise ValueError(f"CSS sprite cache missing, stale or incomplete; run python3 scripts/build_ui_atlas.py --bake-css ({error})") from None
    return output


def bake_pages(chrome, pages, extras, output=OUT):
    images, strips = dict(extras), {}
    for page in pages:
        source = capture_page(chrome, page["html"], page["base"], page["viewport"], page["scale"])
        for name, spec in page["sprites"].items():
            require(name not in images, f"duplicate CSS sprite: {name}")
            images[name], caps = extract_sprite(source, name, spec, page["scale"])
            if caps is not None:
                strips[name] = caps

    output.mkdir(parents=True, exist_ok=True)
    (output / "cache.json").unlink(missing_ok=True)
    for name, image in sorted(images.items()):
        data = BytesIO()
        image.save(data, format="PNG", compress_level=9)
        path = output / (name + ".png")
        if not path.exists() or path.read_bytes() != data.getvalue():
            path.write_bytes(data.getvalue())
    for path in output.glob("*.png"):
        if path.stem not in images:
            path.unlink()
    (output / "strips.json").write_text(json.dumps(strips, indent=2, sort_keys=True) + "\n")
    print(f"Baked {len(images)} CSS sprites and {len(strips)} strips.")


def bake_css(requested=None):
    from acrylic_fixtures import fixtures, hairlines
    fingerprint = source_fingerprint()
    pages = fixtures()
    pages.extend(load_fixture(path) for path in sorted((HERE / "css").glob("*.json")))
    chrome = chrome_path(requested)
    print(subprocess.run([chrome, "--version"], capture_output=True, text=True, timeout=15).stdout.strip())
    bake_pages(chrome, pages, hairlines())
    require(source_fingerprint() == fingerprint, "authoring inputs changed during bake; rerun")
    write_cache_stamp(OUT, fingerprint)


def main():
    parser = argparse.ArgumentParser(description="Bake local HTML/CSS fixtures into sprite source PNGs.")
    parser.add_argument("--chrome", help="Chrome or Chromium executable")
    args = parser.parse_args()
    try:
        bake_css(args.chrome)
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, f"CSS atlas: {error}\n")


if __name__ == "__main__":
    main()
