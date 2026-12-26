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

Author reusable shapes in `design/ui_atlas/sprites.lua`; original PNG/SVG artwork can live in its `png/` and `svg/` subdirectories. Keep flat geometry white, tint with Painter, and only bake colors for truly multi-color artwork. Use `ui.Atlas` to access compiled strips and sprites. For raster artwork, `design/ui_atlas/png/strips.json` declares fixed-height horizontal cap widths (source pixels). Keep any offline authoring scripts alongside the PNG sources; running them is not required for normal atlas builds.
Build from the root with `python3 scripts/build_ui_atlas.py` (developer dependencies: Python, CairoSVG, Pillow, Cairo and Lua/LuaJIT). Keep `resources/ui/atlas.png` and `ui/AtlasData.lua` together with source changes. The compiler deduplicates geometry, extrudes edges by one pixel, crops the atlas and rejects oversized output. No compiler or design source ships in the game.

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

Run the actual `./ui-preview` on the fake game and inspect the changed screens. The Test screen shows native fonts and interactive controls. Check representative resolutions, including 1366×768 and 1600×900. Run the repository LuaLS checker on changed Lua files and `python3 scripts/build_ui_atlas.py --check` when editing the atlas. Preserve the engine, runtime and compiler tests; do not add tests just for application views.
