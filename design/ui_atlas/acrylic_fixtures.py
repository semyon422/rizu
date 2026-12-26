from pathlib import Path
import re

from PIL import Image

HERE = Path(__file__).resolve().parent
CSS = HERE.parent / "acrylic-controls.css"
VARIANTS = ("primary", "info", "amber")
SCALE = 2
WIDTH = 128
CELL_W, CELL_H = 180, 90
COLUMNS = 5


def page(css, fixtures, viewport, sprites):
    html = ('<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="' + CSS.as_uri() +
            '"><style>' + css + '</style>' + "\n".join(fixtures))
    return {"html": html, "base": HERE, "viewport": viewport, "scale": SCALE, "sprites": sprites}


def rule(css, selector):
    match = re.search(re.escape(selector) + r"\s*\{([^{}]*)\}", css)
    if not match:
        raise ValueError(f"CSS rule missing: {selector}")
    return match.group(1)


def shadow_list(block):
    shadows = re.search(r"box-shadow\s*:\s*([^;]+);", block).group(1)
    # Split between shadows, never between the channels of rgba().
    return [p.strip() for p in re.split(r",\s*(?![^()]*\))", shadows)]


def outer_shadow(block):
    return ", ".join(p for p in shadow_list(block) if not p.startswith("inset"))


def face_shadows(block):
    shadows = shadow_list(block)
    rim = next(p for p in shadows if not p.startswith("inset"))
    return ", ".join(p for p in shadows if p == rim or p.startswith("inset"))


def fader_fixture():
    css = CSS.read_text(encoding="utf-8")
    hot_rules = "\n".join(re.findall(r"\.sl-fader:hover[^{}]+\{[^{}]+\}", css))
    hot_rules = hot_rules.replace(".sl-fader:hover", ".sl-fader.bake-hot")
    idle_shadow = outer_shadow(rule(css, ".sl-fader-fill"))
    hot_shadow = outer_shadow(rule(css, ".sl-fader:focus-within .sl-fader-fill"))
    idle_grip = rule(css, ".sl-fader-grip")
    hot_grip = rule(css, ".sl-fader:focus-within .sl-fader-grip")
    idle_grip_shadows = face_shadows(idle_grip)
    hot_grip_shadows = face_shadows(hot_grip)
    grip_bloom = ", ".join(p for p in shadow_list(hot_grip)
                           if not p.startswith("inset") and "var(--c-glow" in p)
    well_bloom = outer_shadow(rule(css, ".sl-fader:focus-within .sl-fader-well"))
    assert idle_shadow and hot_shadow

    fixtures, regions, strips = [], {}, {}
    def piece(name, variant, hot, kind):
        i = len(fixtures)
        x, y = 16 + (i % COLUMNS) * CELL_W, 24 + (i // COLUMNS) * CELL_H
        w = WIDTH + 10 if kind in ("fill", "glow") else WIDTH
        cls = f"sl-fader bake-{kind}" + (" bake-hot" if hot else "")
        if kind in ("well", "well-bloom"):
            content = '<div class="sl-fader-well"></div>'
            if kind == "well":
                region = (x, y + 5, w, 28)
                strips[name] = 12
            else:
                region = (x - 8, y - 3, w + 16, 44)
                strips[name] = 24
        elif kind in ("grip", "grip-bloom"):
            content = '<div class="sl-fader-grip"></div>'
            if kind == "grip":
                region = (x + w // 2 - 10, y + 19 - 19, 20, 38)
            else:
                region = (x + w // 2 - 27, y + 19 - 36, 54, 72)
        else:
            content = '<div class="sl-fader-well"><div class="sl-fader-fill"></div></div>'
            if kind == "fill":
                region = (x + 5, y + 10, WIDTH, 18)
                strips[name] = 8
            else:
                region = (x + 1, y + 6, WIDTH + 8, 26)
                strips[name] = 16
        fixtures.append(
            f'<div class="v-{variant}" style="position:absolute;left:{x}px;top:{y}px;width:{w}px">'
            f'<div class="{cls}" style="--val:100%;--val-num:0.5">{content}</div></div>'
        )
        regions[name] = region

    piece("fader_well_idle", "primary", False, "well")
    piece("fader_well_bloom", "primary", True, "well-bloom")
    for variant in VARIANTS:
        for state in ("idle", "hot"):
            hot = state == "hot"
            for kind in ("fill", "grip"):
                piece(f"fader_{kind}_{variant}_{state}", variant, hot, kind)
    piece("fader_glow_idle", "primary", False, "glow")
    piece("fader_glow_hot", "primary", True, "glow")
    piece("fader_grip_bloom", "primary", True, "grip-bloom")
    width = COLUMNS * CELL_W
    height = ((len(fixtures) + COLUMNS - 1) // COLUMNS) * CELL_H
    fixture_css = """
      .bake-fill .sl-fader-well,.bake-glow .sl-fader-well {
        background:transparent!important; border-color:transparent!important; box-shadow:none!important;
      }
      .bake-fill .sl-fader-fill::before,.bake-glow .sl-fader-fill::before { display:none!important; }
      .bake-fill .sl-fader-fill { clip-path:inset(0 round 4px); }
      .bake-glow .sl-fader-fill { background:transparent!important; box-shadow: IDLE_SHADOW !important; }
      .bake-glow.bake-hot .sl-fader-fill { box-shadow: HOT_SHADOW !important; }
      .bake-glow,.bake-grip-bloom,.bake-well-bloom {
        --c-glow:rgba(255,255,255,0.44); --c-glow-soft:rgba(255,255,255,0.22);
      }
      .bake-well-bloom .sl-fader-well {
        background:transparent!important; border-color:transparent!important; box-shadow: WELL_BLOOM !important;
      }
      .bake-grip .sl-fader-grip { box-shadow: IDLE_GRIP !important; }
      .bake-grip.bake-hot .sl-fader-grip { box-shadow: HOT_GRIP !important; }
      .bake-grip-bloom .sl-fader-grip {
        background:transparent!important; border-color:transparent!important; box-shadow: GRIP_BLOOM !important;
      }
      .bake-grip-bloom .sl-fader-grip::after { display:none!important; }
    """.replace("IDLE_SHADOW", idle_shadow).replace("HOT_SHADOW", hot_shadow) \
       .replace("IDLE_GRIP", idle_grip_shadows).replace("HOT_GRIP", hot_grip_shadows) \
       .replace("GRIP_BLOOM", grip_bloom).replace("WELL_BLOOM", well_bloom)

    sprites = {name: {"crop": region} for name, region in regions.items()}
    for name, cap in strips.items():
        sprites[name].update(caps=cap, compact=True)
    for name in ("fader_glow_idle", "fader_glow_hot", "fader_grip_bloom", "fader_well_bloom"):
        sprites[name]["mask"] = True
    sprites["fader_grip_bloom"]["trim"] = True
    return page(hot_rules + fixture_css, fixtures, (width, height), sprites)


def switch_fixture():
    css = CSS.read_text(encoding="utf-8")
    idle = rule(css, ".ac-bank-thumb")
    pressed = rule(css, ".ac-bank.is-pressing .ac-bank-thumb")
    bloom = next(p for p in shadow_list(idle) if not p.startswith("inset") and "var(--c-glow)" in p)
    fixtures, regions, strips = [], {}, {}

    def piece(name, variant, kind, pressing=False):
        i = len(fixtures)
        x, y = 24 + i % 4 * 180, 24 + i // 4 * 100
        cls = f"ac-bank v-{variant} bake-{kind}" + (" is-pressing" if pressing else "")
        if kind == "well":
            width, height, cap = 128, 46, 14
            content = ""
            region = (x, y, width, height)
        elif kind == "thumb":
            width, height, cap = 66, 46, 12
            content = '<span class="ac-bank-thumb"></span>'
            region = (x + 4, y + 4, 58, 38)
        else:
            width, height, cap = 66, 46, 24
            content = '<span class="ac-bank-thumb"></span>'
            region = (x - 9, y - 11, 84, 68)
        fixtures.append(f'<div class="{cls}" style="position:absolute;left:{x}px;top:{y}px;width:{width}px;height:{height}px">{content}</div>')
        regions[name] = region
        strips[name] = cap

    piece("switch_well", "primary", "well")
    for variant in VARIANTS:
        for state in ("idle", "pressed"):
            piece(f"switch_thumb_{variant}_{state}", variant, "thumb", state == "pressed")
    piece("switch_bloom", "primary", "bloom")
    fixture_css = """
      .bake-thumb,.bake-bloom { background:transparent!important; border-color:transparent!important; box-shadow:none!important; }
      .bake-thumb .ac-bank-thumb,.bake-bloom .ac-bank-thumb {
        width:56px!important; transform:translateX(4px)!important;
        backdrop-filter:none!important; -webkit-backdrop-filter:none!important;
      }
      .bake-thumb .ac-bank-thumb { box-shadow: IDLE_SHADOW !important; }
      .bake-thumb.is-pressing .ac-bank-thumb { box-shadow: PRESSED_SHADOW !important; }
      .bake-thumb .ac-bank-thumb::before,.bake-bloom .ac-bank-thumb::before { display:none!important; }
      .bake-bloom { --c-glow:rgba(255,255,255,0.44); }
      .bake-bloom .ac-bank-thumb { background:transparent!important; box-shadow: BLOOM !important; }
    """.replace("IDLE_SHADOW", face_shadows(idle)).replace("PRESSED_SHADOW", face_shadows(pressed)).replace("BLOOM", bloom)

    sprites = {name: {"crop": region, "caps": strips[name]} for name, region in regions.items()}
    for name in ("switch_well", "switch_bloom"):
        sprites[name]["compact"] = True
    sprites["switch_bloom"]["mask"] = True
    return page(fixture_css, fixtures, (720, 200), sprites)



def button_fixture():
    css = CSS.read_text(encoding="utf-8")
    hot = rule(css, ".ac-btn:hover")
    pressed = rule(css, ".ac-btn:active")
    glow = ", ".join(p for p in shadow_list(hot) if not p.startswith("inset") and "var(--c-glow" in p)
    edge = next(p for p in shadow_list(pressed) if not p.startswith("inset") and "var(--c-glow-soft)" in p)
    fixtures, sprites = [], {}

    def piece(name, variant, kind, height, state="idle"):
        i = len(fixtures)
        x, y = 28 + i % 6 * 180, 28 + i // 6 * 100
        small = height == 34
        cls = f"ac-btn v-{variant} bake-{kind} bake-{state}" + (" btn-sm" if small else "")
        cap = 30 if small else 38
        content = '<span class="cap"></span><span class="txt"></span>' if kind == "cap" else ""
        if kind == "face":
            region = (x - 2, y - 2, 132, height + 4)
            spec = {"crop": region, "caps": 12, "compact": True}
        elif kind == "bloom":
            region = (x - 24, y - 24, 176, height + 48)
            spec = {"crop": region, "caps": 44, "compact": True, "mask": True}
        elif kind == "edge":
            region = (x - 8, y - 8, 144, height + 16)
            spec = {"crop": region, "caps": 24, "compact": True, "mask": True}
        else:
            region = (x + 3, y + 3, cap + 1, height - 6)
            spec = {"crop": region}
        fixtures.append(f'<button class="{cls}" style="position:absolute;left:{x}px;top:{y}px;width:128px;height:{height}px">{content}</button>')
        sprites[name] = spec

    for size, height in (("normal", 44), ("small", 34)):
        for variant in ("primary", "secondary", "info", "amber", "danger"):
            for state in ("idle", "hot", "pressed"):
                piece(f"button_{size}_{variant}_{state}", variant, "face", height, state)
        for variant in ("secondary", "danger"):
            piece(f"button_{size}_cap_{variant}", variant, "cap", height)
        piece(f"button_{size}_bloom", "primary", "bloom", height)
        piece(f"button_{size}_edge", "primary", "edge", height)

    icons = re.search(r'<svg width="0".*?</svg>', CSS.with_suffix(".html").read_text(), re.S).group()
    fixtures.append(icons)
    icon_y = 28 + ((len(fixtures) + 5) // 6) * 100
    for i, icon in enumerate(("play", "refresh", "download", "star", "trash", "save", "check")):
        x = 28 + i * 36
        fixtures.append(f'<svg style="position:absolute;left:{x}px;top:{icon_y}px;width:16px;height:16px;color:white;stroke-width:2.3"><use href="#i-{icon}"/></svg>')
        sprites[f"button_icon_{icon}"] = {"crop": (x, icon_y, 16, 16), "mask": True}
    fixture_css = """
      .ac-btn::before { display:none!important; }
      .bake-face.bake-hot { HOT_RULE }
      .bake-face.bake-pressed { PRESSED_RULE transform:none!important; }
      .bake-cap,.bake-bloom,.bake-edge { background:transparent!important; border-color:transparent!important; box-shadow:none!important; }
      .bake-cap { justify-content:flex-start; }
      .bake-cap .txt { padding:0!important; width:1px; }
      .bake-bloom,.bake-edge { --c-glow:rgba(255,255,255,0.44); --c-glow-soft:rgba(255,255,255,0.22); }
      .bake-bloom { box-shadow:BLOOM!important; }
      .bake-edge { box-shadow:EDGE!important; }
    """.replace("HOT_RULE", hot) \
       .replace("PRESSED_RULE", pressed).replace("BLOOM", glow).replace("EDGE", edge)
    fixture_css += ".bake-face.bake-hot { box-shadow:" + face_shadows(hot) + "!important; }"
    fixture_css += ".bake-face.bake-pressed { box-shadow:" + face_shadows(pressed) + "!important; }"
    return page(fixture_css, fixtures, (1080, icon_y + 60), sprites)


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


def fixtures():
    return [fader_fixture(), switch_fixture(), button_fixture()]
