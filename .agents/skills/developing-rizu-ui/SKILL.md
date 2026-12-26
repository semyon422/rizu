---
name: developing-rizu-ui
description: Develop the active Rizu interface with manual layout, retained GUI views, pixel-native text, and offline sprite assets.
---

# Developing the Rizu UI

Read `gui/spec.md`, `design/Rizu Style Guide.html`, and `ui/`. Use `ui.api` for interactions with the game; the UI is the frontend boundary.

## Screens and layout

- Build each screen with the retained `gui.Screen` and `gui.View` types. Place views in a 1920 × 1080 design space with `setRect(x, y, width, height)` or `gui.layout.Layout` for simple splits.
- Layout is explicit. Update geometry only when necessary; avoid per-frame relayout.
- Use `ScreenManager` to navigate. Register each screen once. A screen can veto navigation with `exit() == false`; keep outgoing screens visible only while they animate. The overlay receives input first.
- Add a view using `root:add(view)`; use `setDraw` and `setUpdate` for per-instance hooks. Observe the input routing contracts and use `Painter` for inherited color/opacity.


## Styling and atlas

The dark palette comes from the style guide; use `ui.Colors`. Draw sprites directly with LÖVE's automatic batching rather than adding manual sprite batch wrappers. Avoid raw graphical primitives or runtime shape baking for controls.

Implement reusable controls from the style guide; keep their behavior and proportions in the component code rather than duplicating a per-control specification here. Prefer shared white masks and direct drawing. Keep decorative and input geometry separate where needed, preserve native glyph sizes, and let the screen own values and placement.

Prefer local HTML/CSS fixtures for new complex artwork (gradients, shadows, superellipse corners). Add an HTML file and matching JSON manifest in `design/ui_atlas/css/`. The HTML can use local stylesheets, images and fonts; place artwork at explicit coordinates inside a fixed-size parent on a transparent page. The viewport specifies screenshot bounds, so avoid window-relative units. The manifest uses CSS-pixel coordinates and fixed source scale:

```json
{
  "html": "example.html",
  "viewport": [640, 200],
  "scale": 2,
  "sprites": {
    "example": {"crop": [20, 20, 100, 38], "caps": 10, "compact": true},
    "example_glow": {"crop": [160, 20, 60, 60], "mask": true, "trim": true}
  }
}
```

Leave the top-left pixel transparent. `caps` specifies equal fixed horizontal edge widths; omit it for ordinary sprites. Use `compact` for uniform horizontal centers, retaining one CSS pixel between the caps. `mask` keeps opacity only for runtime tinting; `trim` removes symmetric transparent padding without moving the sprite center. Use explicit crop bounds including any desired shadows. Fixtures render offline with transitions disabled; avoid time-dependent content.

Run `python3 scripts/build_ui_atlas.py --bake-css` to bake local CSS assets with installed Chrome/Chromium, then compile the atlas. Use `--chrome /path/to/chrome` if it is not on PATH. Chrome-generated PNGs and strip metadata are an ignored cache in `build/ui_atlas/css/`; never commit them. The cache is verified against authoring inputs and generated file hashes. Files under `design/ui_atlas/css/` and `resources/fonts/` are included automatically. List any other referenced local files (including original artwork used by CSS) in the manifest's optional `inputs` array, with paths relative to that JSON. If browser features or raster output vary, use the same Chrome version and review the result. Simple Lua/SVG shapes in `design/ui_atlas/sprites.lua` and direct PNG/SVG artwork remain supported. Keep single-ink geometry white and use `ui.Atlas` with Painter for tinting.

Run `python3 scripts/build_ui_atlas.py` for a normal browser-free build from a valid CSS cache (Python, CairoSVG, Pillow, Cairo and Lua/LuaJIT), or add `--check` to compare against the shipped atlas. A clean checkout or stale cache requires `--bake-css` before rebuilding. Track HTML/CSS fixtures, original PNG/SVG artwork, `resources/ui/atlas.png` and `ui/AtlasData.lua`; players and release packaging use only the compiled files. The compiler deduplicates geometry, extrudes edges by one pixel, crops the atlas and rejects oversized output. No browser, compiler or design source ships in the game.

## Pixel-native text and resize

Use `ui.Text` with Rubik Regular, Medium and Bold. Give positions, wrap widths and font sizes in design units. The viewport converts font sizes to whole physical pixels, with a 10 px readability floor at supported sizes; it snaps text anchors and draws glyphs unscaled.

```lua
local Text = require("ui.Text")
Text.print("Bold", 32, title, 20, 12)
Text.printf("Regular", 24, description, 20, 60, 480, "left")
local rows = Text.newBatch("Medium", 24)
```

Use retained text batches for static or repeated text, rebuilding when the actual viewport changes. Do not retain raw fonts across resizes. The viewport goes black while resizing, waits 150 ms after the final size or DPI event, and reloads fonts only when the observed framebuffer changes. Preserve the current screen.

## Verification

Run the actual `./ui-preview` on the fake game and inspect the changed screens. The Test screen shows native fonts and interactive controls. Check representative resolutions, including 1366×768 and 1600×900. Run the repository LuaLS checker on changed Lua files and `python3 scripts/build_ui_atlas.py --check` when editing the atlas. Preserve the engine, runtime and compiler tests; do not add tests just for application views. For atlas tooling changes run `python3 scripts/test_ui_atlas.py` and `python3 scripts/test_ui_atlas_css.py`.
