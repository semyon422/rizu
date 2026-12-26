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
    grip_bloom = next(p for p in shadow_list(hot_grip)
                      if not p.startswith("inset") and "var(--c-glow)" in p)
    assert idle_shadow and hot_shadow

    fixtures, regions, strips = [], {}, {}
    def piece(name, variant, hot, kind):
        i = len(fixtures)
        x, y = 16 + (i % COLUMNS) * CELL_W, 24 + (i // COLUMNS) * CELL_H
        w = WIDTH + 10 if kind in ("fill", "glow") else WIDTH
        cls = f"sl-fader bake-{kind}" + (" bake-hot" if hot else "")
        if kind == "well":
            content = '<div class="sl-fader-well"></div>'
            region = (x, y + 5, w, 28)
            strips[name] = 12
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
    for variant in VARIANTS:
        piece(f"fader_well_{variant}_hot", variant, True, "well")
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
      .bake-glow,.bake-grip-bloom {
        --c-glow:rgba(255,255,255,0.44); --c-glow-soft:rgba(255,255,255,0.22);
      }
      .bake-grip .sl-fader-grip { box-shadow: IDLE_GRIP !important; }
      .bake-grip.bake-hot .sl-fader-grip { box-shadow: HOT_GRIP !important; }
      .bake-grip-bloom .sl-fader-grip {
        background:transparent!important; border-color:transparent!important; box-shadow: GRIP_BLOOM !important;
      }
      .bake-grip-bloom .sl-fader-grip::after { display:none!important; }
    """.replace("IDLE_SHADOW", idle_shadow).replace("HOT_SHADOW", hot_shadow) \
       .replace("IDLE_GRIP", idle_grip_shadows).replace("HOT_GRIP", hot_grip_shadows) \
       .replace("GRIP_BLOOM", grip_bloom)

    sprites = {name: {"crop": region} for name, region in regions.items()}
    for name, cap in strips.items():
        sprites[name].update(caps=cap, compact=True)
    for name in ("fader_glow_idle", "fader_glow_hot", "fader_grip_bloom"):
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


def hairlines():
    images = {}
    for name in ("fader_hairline", "switch_hairline"):
        hairline = Image.new("RGBA", (256, SCALE), (255, 255, 255, 0))
        for x in range(hairline.width):
            t = (x + 0.5) / hairline.width
            if name == "fader_hairline":
                alpha = (0.26 + 0.08*t*2) if t <= 0.5 else 0.34*(2 - 2*t)
            else:
                alpha = 0.48 * (1 - abs(2*t - 1))
            for y in range(SCALE):
                hairline.putpixel((x, y), (255, 255, 255, round(alpha*255)))
        images[name] = hairline
    return images


def fixtures():
    return [fader_fixture(), switch_fixture()]
