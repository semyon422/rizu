# Rizu UI2

UI2 uses retained `gui.Screen` and `gui.View` trees, rounded LÖVE rectangles and pixel-native Rubik fonts. Pink marks the selection against a dark background.

The game and `./ui-preview` open the main menu. Use the arrow keys and Enter or click a screen. Escape returns to the main menu and quits from there. Test screen opens the font showcase.

## Screens

Each screen has a module under `ui2/screens/`. The main menu lists the other 13 screens. The persistent overlay sits above the navigation screens and receives input first. The destination screens are placeholders while the UI is being rebuilt.

`ui:load()` constructs and registers each screen once. Call `ui:setScreen(ui.song_select)` to switch. The current screen can veto navigation by returning false from `exit()`. The next screen gets `enter()` and exclusive navigation input. Pass true as the second argument to keep the previous screen visible until its animations finish. Unloading the UI releases every registered screen.

## Viewport

Place views in a **1920 × 1080** design space. The screen manager centers the canvas and scales both drawing and input uniformly to fit. The physical scale is `min(pixelWidth / 1920, pixelHeight / 1080)`. Font sizes round to whole physical pixels with a 10 px floor that shrinks when 32 design units occupy fewer than 10 pixels. Every positive framebuffer size is supported. Minimized windows and zero-sized framebuffers pause rendering.

The viewport stays black until 150 ms after the last resize or DPI change. An unchanged framebuffer and DPI reuse the layout. Resizing preserves the current screen.

## Text

The shared `ui2.Text` module owns the Rubik Regular, Medium and Bold faces. Pass positions, sizes and wrap widths in design units. The view transform places the anchor. The renderer snaps it to a physical pixel and draws upright glyphs at their native raster size. Painter colors and clipping still apply.

For direct text, use `print` or `printf`.

```lua
local Text = require("ui2.Text")
Text.print("Bold", 32, title, 20, 12)
Text.printf("Regular", 24, description, 20, 60, 480, "left")
```

Create a batch once per face and size. For content that changes every frame, reuse the same batch and strings. The arguments to `addf` follow LÖVE's order.

```lua
-- During construction
local rows = Text.newBatch("Medium", 24)

-- During drawing
rows:clear()
for i, title in ipairs(visible_titles) do
    rows:addf(title, 480, "left", 0, (i - 1) * 32)
end
rows:draw(20, 60)
```

For retained content, supply a function that fills an empty batch. It runs when the batch is created with a ready viewport and again after each actual size or DPI rebuild. If constructed before the first valid viewport, it first runs when that viewport is ready.

```lua
local help = Text.newBatch("Medium", 24, function(batch)
    batch:add("Enter to open", 0, 0)
    batch:add("Esc to return", 0, 32)
end)

-- During drawing
help:draw(120, 854)
```

Keep the batch handle across resizes. Raw fonts from `Text.font(face, size)` belong to the current viewport and report measurements in physical pixels. Divide by `Text.scale` for design units. Fonts are cached by face and rounded pixel size. Prepare frequently used sizes before a busy draw loop and reuse colored-text tables and formatted strings.

## Checks

- `./test-love '^ui2/'` checks navigation, transitions, input, viewport geometry, resize timing, font sizing, text pixels, batch reloads and Lua heap growth. The allocation check runs with the LuaCov hook and garbage collector paused after warmup. It excludes native and GPU memory.
