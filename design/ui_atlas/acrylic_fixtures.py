"""Lay out acrylic controls for Chrome screenshots. Crops are relative to each control."""
from pathlib import Path
import re

from PIL import Image

HERE = Path(__file__).resolve().parent
VARIANTS = ("primary", "info", "amber")
SCALE = 2


def fixtures():
    # Chrome's gradient dithering and antialiasing depend on screenshot coordinates.
    return [
        sheet(faders, 5, (180, 90), (16, 24)),
        sheet(switches, 4, (180, 100), (24, 24)),
        sheet(buttons, 6, (180, 100), (28, 28)),
    ]


def sheet(controls, columns, cell, origin):
    parts = ['<!doctype html><meta charset="utf-8">',
             '<link rel="stylesheet" href="../acrylic-controls.css">',
             '<link rel="stylesheet" href="acrylic_fixtures.css">']
    sprites = {}

    def add(name, markup, crop, **options):
        row, col = divmod(len(sprites), columns)
        x, y = origin[0] + col * cell[0], origin[1] + row * cell[1]
        dx, dy, w, h = crop
        if name in sprites:
            raise ValueError(f"duplicate acrylic sprite: {name}")
        parts.append(f'<div style="position:absolute;left:{x}px;top:{y}px">{markup}</div>')
        sprites[name] = dict(crop=(x + dx, y + dy, w, h), **options)

    controls(add)
    height = ((len(sprites) + columns - 1) // columns) * cell[1]
    if controls is buttons:
        height = add_icons(parts, sprites, height + cell[1] + origin[1])
    return {"html": "\n".join(parts), "base": HERE, "viewport": (columns * cell[0], height),
            "scale": SCALE, "sprites": sprites}


def faders(add):
    well = '<div class="sl-fader-well"></div>'
    grip = '<div class="sl-fader-grip"></div>'
    fill = '<div class="sl-fader-well"><div class="sl-fader-fill"></div></div>'

    def fader(classes, content, variant="primary"):
        return f'<div class="v-{variant}"><div class="sl-fader {classes}">{content}</div></div>'

    add("fader_well_idle", fader("", well), (0, 5, 128, 28), caps=12, compact=True)
    add("fader_well_bloom", fader("is-hot bloom", well), (-8, -3, 144, 44), caps=24, compact=True, mask=True)
    for variant in VARIANTS:
        for state in ("idle", "hot"):
            add(f"fader_fill_{variant}_{state}", fader(f"is-{state} track", fill, variant),
                (5, 10, 128, 18), caps=8, compact=True)
            add(f"fader_grip_{variant}_{state}", fader(f"is-{state}", grip, variant), (54, 0, 20, 38))
    for state in ("idle", "hot"):
        add(f"fader_glow_{state}", fader(f"is-{state} track bloom", fill),
            (1, 6, 136, 26), caps=16, compact=True, mask=True)
    add("fader_grip_bloom", fader("is-hot bloom", grip), (37, -17, 54, 72), mask=True, trim=True)


def switches(add):
    def thumb(classes, variant="primary"):
        return f'<div class="ac-bank v-{variant} {classes}"><span class="ac-bank-thumb"></span></div>'

    add("switch_well", '<div class="ac-bank v-primary"></div>', (0, 0, 128, 46), caps=14, compact=True)
    for variant in VARIANTS:
        add(f"switch_thumb_{variant}_idle", thumb("", variant), (4, 4, 58, 38), caps=12)
        add(f"switch_thumb_{variant}_pressed", thumb("is-pressing", variant), (4, 4, 58, 38), caps=12)
    add("switch_bloom", thumb("bloom"), (-9, -11, 84, 68), caps=24, compact=True, mask=True)


def buttons(add):
    for size, height, cap, cls in (("normal", 44, 38, ""), ("small", 34, 30, "btn-sm")):
        def button(variant, classes, content=""):
            return f'<button class="ac-btn v-{variant} {cls} {classes}" style="height:{height}px">{content}</button>'

        for variant in ("primary", "secondary", "info", "amber", "danger"):
            for state in ("idle", "hot", "pressed"):
                add(f"button_{size}_{variant}_{state}", button(variant, f"is-{state}"),
                    (-2, -2, 132, height + 4), caps=12, compact=True)
        for variant in ("secondary", "danger"):
            content = '<span class="cap"></span><span class="txt"></span>'
            add(f"button_{size}_cap_{variant}", button(variant, "cap-only", content), (3, 3, cap + 1, height - 6))
        add(f"button_{size}_bloom", button("primary", "is-hot bloom"),
            (-24, -24, 176, height + 48), caps=44, compact=True, mask=True)
        add(f"button_{size}_edge", button("primary", "is-pressed bloom"),
            (-8, -8, 144, height + 16), caps=24, compact=True, mask=True)


def add_icons(parts, sprites, y):
    html = (HERE.parent / "acrylic-controls.html").read_text(encoding="utf-8")
    icons = re.search(r'<svg width="0".*?</svg>', html, re.S)
    if not icons:
        raise ValueError("Missing SVG icons in acrylic-controls.html")
    parts.append(icons.group())
    for i, icon in enumerate(("play", "refresh", "download", "star", "trash", "save", "check")):
        x = 28 + i * 36
        parts.append(f'<svg class="icon" style="position:absolute;left:{x}px;top:{y}px"><use href="#i-{icon}"/></svg>')
        sprites[f"button_icon_{icon}"] = {"crop": (x, y, 16, 16), "mask": True}
    return y + 60


def hairlines():
    images = {}
    for name in ("fader_hairline", "switch_hairline", "button_hairline"):
        hairline = Image.new("RGBA", (256, SCALE), (255, 255, 255, 0))
        for x in range(hairline.width):
            t = (x + 0.5) / hairline.width
            if name == "fader_hairline":
                alpha = (0.26 + 0.08*t*2) if t <= 0.5 else 0.34*(2 - 2*t)
            else:
                alpha = (0.34 if name == "button_hairline" else 0.48) * (1 - abs(2*t - 1))
            for y in range(SCALE):
                hairline.putpixel((x, y), (255, 255, 255, round(alpha*255)))
        images[name] = hairline
    return images
