#!/usr/bin/env python3
"""Build Rizu's UI atlas. Developer dependencies: Lua, CairoSVG, Pillow."""
import argparse
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

import cairosvg
from PIL import Image, ImageStat

ROOT = Path(__file__).resolve().parents[1]
LIMIT = 2048
WHITE = (255, 255, 255, 255)
RESAMPLE = Image.Resampling.BOX


def check(ok, message):
    if not ok:
        raise ValueError(message)


def validate_size(name, w, h):
    check(all(type(n) is int and 0 < n <= LIMIT - 2 for n in (w, h)),
          f"{name}: dimensions must be positive integers within {LIMIT - 2}px")


def render(svg, w, h):
    # Supersample only offline. BOX preserves coverage without ringing outside the path.
    png = cairosvg.svg2png(bytestring=svg.encode(), output_width=w * 4, output_height=h * 4)
    return Image.open(BytesIO(png)).convert("RGBA").resize((w, h), RESAMPLE)


def extrude(atlas, im, x, y):
    w, h = im.size
    atlas.paste(im, (x, y))
    for src, dst in [
        ((0, 0, w, 1), (x, y-1)), ((0, h-1, w, h), (x, y+h)),
        ((0, 0, 1, h), (x-1, y)), ((w-1, 0, w, h), (x+w, y)),
    ]:
        atlas.paste(im.crop(src), dst)
    for sx, dx in ((0, x-1), (w-1, x+w)):
        for sy, dy in ((0, y-1), (h-1, y+h)):
            atlas.putpixel((dx, dy), im.getpixel((sx, sy)))


class Images:
    def __init__(self):
        self.images = {}
        self.hashes = {}

    def add(self, name, im):
        validate_size(name, *im.size)
        key = (im.size, sha256(im.tobytes()).digest())
        if key not in self.hashes:
            self.images[name] = im
            self.hashes[key] = name
        return self.hashes[key]

    def pack(self):
        # Place each extruded rectangle at the lowest skyline edge it fits.
        skyline = [0] * LIMIT
        positions = {}
        right = bottom = 0
        for name, im in sorted(self.images.items(), key=lambda p: (-p[1].height, -p[1].width, p[0])):
            w, h = im.width + 2, im.height + 2
            edges = [0] + [i for i in range(1, LIMIT) if skyline[i-1] != skyline[i]]
            candidates = {0, LIMIT - w}
            for edge in edges:
                if edge <= LIMIT - w:
                    candidates.add(edge)
                if edge >= w:
                    candidates.add(edge - w)
            y, x = min((max(skyline[x:x+w]), x) for x in candidates)
            check(y + h <= LIMIT, f"{name} does not fit the {LIMIT}px atlas")
            skyline[x:x+w] = [y+h] * w
            positions[name] = (x+1, y+1, im.width, im.height)
            right = max(right, x+w)
            bottom = max(bottom, y+h)
        atlas = Image.new("RGBA", (right, bottom))
        for name, (x, y, _, _) in positions.items():
            extrude(atlas, self.images[name], x, y)
        return atlas, positions


def strip_images(images, name, im, inset, height, vertical_inset):
    w, h = im.size
    validate_size(name + " horizontal", w, height)
    check(type(inset) is int and 0 < inset * 2 < w, f"{name}: invalid horizontal caps")
    if height != h:
        # Match the original fixed-radius edges at the widget's actual height.
        s = vertical_inset
        check(s and 2*s < min(h, height), f"{name}: invalid vertical strip inset")
        expanded = Image.new("RGBA", (w, height))
        expanded.paste(im.crop((0, 0, w, s)), (0, 0))
        expanded.paste(im.crop((0, s, w, h-s)).resize((w, height-2*s), Image.Resampling.BILINEAR), (0, s))
        expanded.paste(im.crop((0, h-s, w, h)), (0, height-s))
        im = expanded
    center = im.crop((inset, 0, w-inset, height))
    middle = "pixel" if center.getextrema() == ((255, 255),) * 4 else images.add(name+"/middle", center)
    left = images.add(name+"/left", im.crop((0, 0, inset, height)))
    right = images.add(name+"/right", im.crop((w-inset, 0, w, height)))
    return (left, middle, right)


def compile_atlas():
    source = ROOT / "design/ui_atlas"
    lua = shutil.which("luajit") or shutil.which("lua")
    check(lua, "Install Lua or LuaJIT to evaluate the sprite families.")
    program = subprocess.run([lua, "scripts/ui_atlas_svg.lua"], cwd=ROOT, check=True, stdout=subprocess.PIPE)
    shapes = json.loads(program.stdout)
    images = Images()
    entries = {}

    def add(name, im, shape=None):
        shape = shape or {}
        check(re.fullmatch(r"[a-zA-Z0-9_]+", name) and name not in entries, f"invalid or duplicate sprite: {name}")
        tint = shape.get("tint")
        if shape.get("mask"):
            # Retain white RGB even in fully transparent mask pixels (linear sampling).
            alpha = im.getchannel("A")
            if shape.get("shade_alpha"):
                # Legacy fades encode a visible neutral luminance ramp as well as opacity.
                # Preserve it without storing the theme hue in the texture.
                strength = tint[3] if tint else 1
                shade = alpha.point(lambda a: round(a * strength))
                im = Image.merge("RGBA", (shade, shade, shade, alpha))
            else:
                im = Image.new("RGBA", im.size, WHITE)
                im.putalpha(alpha)
        inset = shape.get("slice")
        if inset is not None:
            check(type(inset) is int and 0 < inset * 2 < min(im.size), f"{name}: invalid slice inset")
        strip = None
        if "horizontal" in shape:
            strip = strip_images(images, name, im, shape["horizontal"], shape.get("fixed_height", im.height), inset)
        # Strips need only their caps and center, not the source rectangle.
        ref = strip[0] if strip and inset is None else images.add(name, im)
        entries[name] = (ref, inset, tint, strip)

    add("pixel", Image.new("RGBA", (1, 1), WHITE))
    for file in sorted((source / "png").glob("*.png")):
        with Image.open(file) as im:
            validate_size(file.name, *im.size)
            rgba = im.convert("RGBA")
            # Normalize single-ink raster artwork, but leave multicolor originals intact.
            if rgba.getchannel("A").getbbox():
                rgb = ImageStat.Stat(rgba.convert("RGB"), rgba.getchannel("A")).extrema
                if all(lo == hi for lo, hi in rgb):
                    ink = [lo / 255 for lo, _ in rgb] + [1]
                    add(file.stem, rgba, {"mask": True, "tint": ink if ink != [1, 1, 1, 1] else None})
                    continue
            add(file.stem, rgba)
    import xml.etree.ElementTree as ET
    for file in sorted((source / "svg").glob("*.svg")):
        svg = file.read_text(encoding="utf-8")
        root = ET.fromstring(svg)
        w, h = int(root.attrib["width"]), int(root.attrib["height"])
        validate_size(file.name, w, h)
        add(file.stem, render(svg, w, h))
    for shape in sorted(shapes, key=lambda x: x["name"]):
        name, w, h = shape["name"], shape["width"], shape["height"]
        validate_size(name, w, h)
        add(name, render(shape["svg"], w, h), shape)
    atlas, positions = images.pack()
    # Numeric indices keep aliases small; coordinates always exclude the extrusion.
    ids = {key: i for i, key in enumerate(sorted(positions), 1)}
    lines = [f"-- Generated by scripts/build_ui_atlas.py. Edit {source.relative_to(ROOT).as_posix()} instead.", "return {", "\tquads = {"]
    for key in sorted(positions):
        lines.append("\t\t{%d, %d, %d, %d}," % positions[key])
    lines.extend(["\t},", "\tsprites = {"])
    for name, (key, inset, tint, strip) in sorted(entries.items()):
        fields = [str(ids[key])]
        if inset: fields.append(f"slice = {inset}")
        if tint: fields.append("tint = {" + ", ".join(format(v, ".12g") for v in tint) + "}")
        if strip: fields.append("horizontal = {" + ", ".join(str(ids[k]) for k in strip) + "}")
        lines.append(f'\t\t["{name}"] = ' + "{" + ", ".join(fields) + "},")
    lines.extend(["\t},", "}", ""])
    data = BytesIO()
    atlas.save(data, format="PNG", compress_level=9)
    print(f"{len(entries)} sprites, {atlas.width} x {atlas.height}, {atlas.width * atlas.height * 4 / 1048576:.2f} MiB RGBA8")
    return {ROOT / "resources/ui/atlas.png": data.getvalue(),
            ROOT / "ui/AtlasData.lua": "\n".join(lines).encode()}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="compare against shipped files without modifying them")
    args = parser.parse_args()
    for path, data in compile_atlas().items():
        if not path.exists() or path.read_bytes() != data:
            if args.check:
                sys.exit(f"Out of date: {path.relative_to(ROOT)}")
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
