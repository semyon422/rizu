#!/usr/bin/env python3
"""Author the 3A fader sprites from design/acrylic-controls.css using headless Chromium.

Run only when changing the acrylic artwork. The normal atlas compiler packs the
checked-in PNGs and strip manifest without a browser. The player loads only its
compiled atlas. Capture at 2x with a transparent background so CSS shadows,
gradient stops, corner antialiasing and lights survive fractional UI scales.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from PIL import Image

HERE = Path(__file__).resolve().parent
CSS = HERE.parent / "acrylic-controls.css"
OUT = HERE / "png"
VARIANTS = ("primary", "info", "amber")
SCALE = 2
WIDTH = 128
CELL_W, CELL_H = 180, 90
COLUMNS = 5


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


def grip_face_shadows(block):
    # Keep only rim and inset shadows so grip artwork stays tightly cropped.
    shadows = shadow_list(block)
    rim = next(p for p in shadows if not p.startswith("inset"))
    return ", ".join(p for p in shadows if p == rim or p.startswith("inset"))


def bake(chrome):
    css = CSS.read_text(encoding="utf-8")
    hot_rules = "\n".join(re.findall(r"\.sl-fader:hover[^{}]+\{[^{}]+\}", css))
    hot_rules = hot_rules.replace(".sl-fader:hover", ".sl-fader.bake-hot")
    idle_shadow = outer_shadow(rule(css, ".sl-fader-fill"))
    hot_shadow = outer_shadow(rule(css, ".sl-fader:focus-within .sl-fader-fill"))
    idle_grip = rule(css, ".sl-fader-grip")
    hot_grip = rule(css, ".sl-fader:focus-within .sl-fader-grip")
    idle_grip_shadows = grip_face_shadows(idle_grip)
    hot_grip_shadows = grip_face_shadows(hot_grip)
    grip_bloom = next(p for p in shadow_list(hot_grip)
                      if not p.startswith("inset") and "var(--c-glow)" in p)
    assert idle_shadow and hot_shadow

    fixtures, regions, strips = [], {}, {}
    def piece(name, variant, hot, kind):
        i = len(fixtures)
        x, y = 16 + (i % COLUMNS) * CELL_W, 24 + (i // COLUMNS) * CELL_H
        # Fader well is 28px border-box at y+5, its fill begins x+5,y+10.
        w = WIDTH + 10 if kind in ("fill", "glow") else WIDTH
        cls = f"sl-fader bake-{kind}" + (" bake-hot" if hot else "")
        if kind == "well":
            content = '<div class="sl-fader-well"></div>'
            region = (x, y + 5, w, 28)
            strips[name] = 12 * SCALE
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
                strips[name] = 8 * SCALE
            else:
                region = (x + 1, y + 6, WIDTH + 8, 26)
                strips[name] = 16 * SCALE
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
      html,body { margin:0!important; padding:0!important; background:transparent!important; overflow:hidden; }
      *,*::before,*::after { transition:none!important; animation:none!important; }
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

    with tempfile.TemporaryDirectory(prefix="rizu-fader-bake-") as directory:
        tmp = Path(directory)
        html = tmp / "bake.html"
        png = tmp / "bake.png"
        html.write_text(
            '<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="' + CSS.as_uri() +
            '"><style>' + hot_rules + fixture_css + '</style>' + "\n".join(fixtures),
            encoding="utf-8",
        )
        command = [
            chrome, "--headless", "--no-sandbox", "--disable-gpu",
            "--disable-background-networking", "--disable-component-update", "--disable-sync",
            "--hide-scrollbars", "--no-first-run", f"--user-data-dir={tmp / 'profile'}",
            "--default-background-color=00000000", f"--force-device-scale-factor={SCALE}",
            f"--window-size={width},{height}", f"--screenshot={png}", html.as_uri(),
        ]
        run = subprocess.run(command, capture_output=True, text=True)
        if run.returncode or not png.exists():
            raise RuntimeError(run.stderr)
        source = Image.open(png).convert("RGBA")
        assert source.size == (width * SCALE, height * SCALE), source.size
        assert source.getpixel((0, 0))[3] == 0, "Chromium did not capture alpha"
        OUT.mkdir(exist_ok=True)
        for name, (x, y, w, h) in regions.items():
            art = source.crop((x*SCALE, y*SCALE, (x+w)*SCALE, (y+h)*SCALE))
            assert art.getchannel("A").getbbox(), name
            if name in ("fader_glow_idle", "fader_glow_hot", "fader_grip_bloom"):
                alpha = art.getchannel("A")
                art = Image.new("RGBA", art.size, (255, 255, 255, 0))
                art.putalpha(alpha)
                if name == "fader_grip_bloom":
                    # Symmetric extents and a transparent pixel prevent clipping and offset drift.
                    x0, y0, x1, y1 = alpha.getbbox()
                    cx, cy = art.width // 2, art.height // 2
                    hw = min(cx, max(cx-x0, x1-cx)+1)
                    hh = min(cy, max(cy-y0, y1-cy)+1)
                    art = art.crop((cx-hw, cy-hh, cx+hw, cy+hh))
            if name in strips:
                # Vertical gradients need only one CSS pixel between the fixed edges.
                cap = strips[name]
                middle = art.width // 2
                compact = Image.new("RGBA", (cap * 2 + SCALE, art.height))
                compact.paste(art.crop((0, 0, cap, art.height)), (0, 0))
                compact.paste(art.crop((middle, 0, middle + SCALE, art.height)), (cap, 0))
                compact.paste(art.crop((art.width - cap, 0, art.width, art.height)), (cap + SCALE, 0))
                art = compact
            art.save(OUT / (name + ".png"), compress_level=9)

    # A separate sprite preserves the hairline's width-relative gradient.
    hairline = Image.new("RGBA", (256, SCALE), (255, 255, 255, 0))
    for x in range(hairline.width):
        t = (x + 0.5) / hairline.width
        alpha = (0.26 + 0.08*t*2) if t <= 0.5 else 0.34*(2 - 2*t)
        for y in range(SCALE):
            hairline.putpixel((x, y), (255, 255, 255, round(alpha*255)))
    hairline.save(OUT / "fader_hairline.png", compress_level=9)
    manifest = OUT / "strips.json"
    previous = json.loads(manifest.read_text()) if manifest.exists() else {}
    for variant in VARIANTS:
        for state in ("idle", "hot"):
            obsolete = f"fader_glow_{variant}_{state}"
            (OUT / (obsolete + ".png")).unlink(missing_ok=True)
            previous.pop(obsolete, None)
    previous.update(strips)
    manifest.write_text(json.dumps(previous, indent=2, sort_keys=True) + "\n")
    print(f"Baked {len(regions)+1} acrylic sprites at {SCALE}x and {len(strips)} strip entries.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chrome", default=shutil.which("google-chrome") or shutil.which("chromium"))
    args = parser.parse_args()
    if not args.chrome:
        parser.error("install Chromium or pass --chrome")
    bake(args.chrome)
