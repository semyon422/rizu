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
        sheet(dropdowns, 4, (216, 236), (40, 40)),
        sheet(rockers, 5, (120, 78), (18, 18)),
        sheet(vmenus, 4, (252, 100), (24, 24)),
    ]


def sheet(controls, columns, cell, origin):
    parts = ['<!doctype html><meta charset="utf-8">',
             '<link rel="stylesheet" href="../acrylic-controls.css">',
             '<link rel="stylesheet" href="acrylic_fixtures.css">']
    sprites = {}
    fixtures = 0
    if controls is dropdowns:
        parts.insert(2, '<link rel="stylesheet" href="../acrylic-dropdown.css">')

    def add(name, markup, crop, **options):
        nonlocal fixtures
        row, col = divmod(fixtures, columns)
        fixtures += 1
        x, y = origin[0] + col * cell[0], origin[1] + row * cell[1]
        parts.append(f'<div style="position:absolute;left:{x}px;top:{y}px">{markup}</div>')
        regions = {name + suffix: rect for suffix, rect in crop.items()} if isinstance(crop, dict) else {name: crop}
        for sprite, (dx, dy, w, h) in regions.items():
            if sprite in sprites:
                raise ValueError(f"duplicate acrylic sprite: {sprite}")
            sprites[sprite] = dict(crop=(x + dx, y + dy, w, h), **options)

    controls(add)
    height = ((fixtures + columns - 1) // columns) * cell[1]
    if controls is dropdowns:
        height += origin[1]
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


def nine_crops(x, y, width, height, side, top, bottom):
    xs = ((x, side), (x + width // 2, 1), (x + width - side, side))
    ys = ((y, top), (y + top, height - top - bottom), (y + height - bottom, bottom))
    return {f"_{i * 3 + j + 1}": (xx, yy, w, h)
            for i, (yy, h) in enumerate(ys) for j, (xx, w) in enumerate(xs)}


def dropdowns(add):
    def trigger(variant, classes="", content=""):
        return f'<div class="ac-dd v-{variant} {classes}"><button class="ac-dd-trigger">{content}</button></div>'

    add("dropdown_idle", trigger("primary"), (-2, -2, 132, 50), caps=12, compact=True)
    for variant in VARIANTS:
        for state in ("hot", "open"):
            add(f"dropdown_{variant}_{state}", trigger(variant, f"is-{state} bake-face"),
                (-2, -2, 132, 50), caps=12, compact=True)
    for state, padding in (("hot", 24), ("open", 28)):
        add(f"dropdown_{state}_bloom", trigger("primary", f"is-{state} bloom"),
            (-padding, -padding, 128 + padding * 2, 46 + padding * 2), caps=padding+20, compact=True, mask=True)
    content = '<span class="ac-dd-cap"></span><span class="ac-dd-val"></span><span class="ac-dd-chev-bay"></span>'
    add("dropdown_left_bay", trigger("primary", "bake-bays", content), (3, 3, 41, 40))
    add("dropdown_right_bay", trigger("primary", "bake-bays", content), (87, 3, 38, 40))

    for variant in VARIANTS:
        tray = f'<div class="ac-dd v-{variant}"><div class="ac-dd-menu is-entered bake-tray"></div></div>'
        add(f"dropdown_tray_{variant}", tray, nine_crops(-2, -2, 132, 144, 14, 14, 32))
        glider = f'<div class="ac-dd v-{variant}"><div class="ac-dd-glider is-visible bake-glider"></div></div>'
        add(f"dropdown_glider_{variant}", glider, (-2, -2, 132, 44), caps=10)
    add("dropdown_glider_bloom",
        '<div class="ac-dd v-primary"><div class="ac-dd-glider is-visible bake-glider bloom"></div></div>',
        (-10, -10, 148, 60), caps=22, compact=True, mask=True)
    add("dropdown_bottom_led", '<div class="dd-bake-led"></div>', (0, 0, 100, 3), caps=4, compact=True, mask=True)
    add("dropdown_bottom_bloom", '<div class="dd-bake-led bake-led-glow"></div>', (-16, -24, 132, 42), caps=24, compact=True, mask=True)
    add("dropdown_top_light", '<div class="dd-bake-top-light"></div>', (0, 0, 100, 12), mask=True)
    add("dropdown_pip", '<span class="ac-dd-opt-pip"></span>', (0, 0, 4, 16), mask=True)
    add("dropdown_pip_bloom", '<span class="ac-dd-opt-pip bake-pip-glow"></span>', (-12, -12, 28, 40), mask=True, trim=True)
    for name, icon in (
        ("chevron", '<path d="m6 9 6 6 6-6"/>'),
        ("display", '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8m-4-4v4"/>'),
        ("audio", '<path d="M3 14v-3a9 9 0 0 1 18 0v3M3 14v4a2 2 0 0 0 2 2h2v-8H5a2 2 0 0 0-2 2Zm18 0v4a2 2 0 0 1-2 2h-2v-8h2a2 2 0 0 1 2 2Z"/>'),
        ("clock", '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'),
    ):
        add("dropdown_icon_" + name,
            f'<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round">{icon}</svg>',
            (0, 0, 16, 16), mask=True)


def rockers(add):
    def rocker(variant, classes, puck=False):
        content = '<span class="ac-switch-puck"></span>' if puck else ""
        return f'<label class="ac-switch v-{variant} {classes}"><span class="ac-switch-well">{content}</span></label>'

    add("rocker_well_off", rocker("primary", "rocker-face"), (0, 0, 64, 32))
    add("rocker_puck_off", rocker("primary", "rocker-puck", True), (4, 4, 28, 24), caps=6, compact=True)
    for variant in ("primary", "info", "amber", "danger"):
        add(f"rocker_well_{variant}_on", rocker(variant, "is-on rocker-face"), (0, 0, 64, 32))
        add(f"rocker_puck_{variant}_on", rocker(variant, "is-on rocker-puck", True), (4, 4, 28, 24), caps=6, compact=True)

    for state, cls in (("on", "is-on"), ("hover", "is-hot")):
        add(f"rocker_well_{state}_bloom", rocker("primary", f"{cls} rocker-bloom bloom"),
            (-14, -14, 92, 60), mask=True, trim=True)
    for state, cls in (("off", ""), ("on", "is-on")):
        add(f"rocker_puck_{state}_shadow", rocker("primary", f"{cls} rocker-shadow", True),
            (-4, -4, 44, 40), caps=12, compact=True, mask=True)
    add("rocker_dot", '<div class="rocker-dot"></div>', (0, 0, 5, 5), mask=True)
    add("rocker_slit", '<div class="rocker-slit"></div>', (0, 0, 2, 10), mask=True)
    add("rocker_notch", '<div class="rocker-notch"></div>', (0, 0, 3, 11), mask=True)
    add("rocker_notch_bloom", '<div class="rocker-notch rocker-notch-bloom"></div>', (-12, -12, 27, 35), mask=True, trim=True)



def vmenus(add):
    def thumb(variant, classes=""):
        return f'<div class="ac-vmenu v-{variant} {classes}"><span class="ac-vmenu-thumb"></span></div>'

    for variant in VARIANTS:
        for state, cls in (("idle", ""), ("pressed", "is-pressing")):
            add(f"vmenu_thumb_{variant}_{state}", thumb(variant, cls), (-1, -1, 202, 40), caps=14)
    add("vmenu_bloom", thumb("primary", "bloom"), (-18, -18, 236, 74),
        caps=36, compact=True, mask=True)
    add("vmenu_hover", '<div class="ac-vmenu"><span class="ac-vmenu-hover-rail is-visible"></span></div>',
        (0, 0, 200, 38), caps=10, compact=True)
    add("vmenu_notch", '<div class="vmenu-bake-notch"></div>', (0, 0, 4, 15), mask=True)
    add("vmenu_notch_bloom", '<div class="vmenu-bake-notch bloom"></div>', (-12, -12, 28, 39),
        mask=True, trim=True)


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
    for name in ("fader_hairline", "switch_hairline", "button_hairline", "rocker_hairline"):
        hairline = Image.new("RGBA", (256, SCALE), (255, 255, 255, 0))
        for x in range(hairline.width):
            t = (x + 0.5) / hairline.width
            if name == "fader_hairline":
                alpha = (0.26 + 0.08*t*2) if t <= 0.5 else 0.34*(2 - 2*t)
            else:
                alpha = {"button_hairline": 0.34, "rocker_hairline": 0.36, "switch_hairline": 0.48}[name] * (1 - abs(2*t - 1))
            for y in range(SCALE):
                hairline.putpixel((x, y), (255, 255, 255, round(alpha*255)))
        images[name] = hairline
    return images
