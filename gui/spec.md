# GUI Library Spec

A retained-mode UI library for LÖVE. One node type, `gui.View`, forms a tree per `gui.Screen`. Per-frame work runs over flat cached arrays. Application code explicitly places views. Keep the framework independent of its callers.

## 1. Principles

- **One rectangle per view.** The parent-relative fields `x`, `y`, `width` and `height` are immediately available to callers.
- **Separate visual transforms.** Placement preserves offsets, pivots, rotation, scale and opacity.
- **Layout is cold, the frame is flat.** A rebuild happens on tree change, resize or explicit invalidation. `update`, `draw` and input iterate flat arrays built by that rebuild.
- **Animate the visual channel**, never `x/y/width/height`.

## 2. View

### 2.1 State

| Group | Fields | Written by |
|---|---|---|
| Resolved rect | `x`, `y`, `width`, `height` (logical units, parent-relative, size ≥ 0) | `setRect` |
| Visual | `offset_x`, `offset_y`, `pivot`, `rotation`, `scale_x`, `scale_y`, `opacity` | setters and transforms |
| Flags | `visible`, `enabled`, `clip` | setters |
| Composed | `world_transform`, `clip_rect`, `effective_visible`, `effective_enabled`, `effective_opacity`, `render_opacity`, `present`, `cull_mask` | compose |
| Flat cache | `flat_index`, `flat_subtree_end` | the Screen's rebuild |
| Tree | `parent`, `children` (order is draw order), `screen` | tree mutation |

### 2.2 Placement

`view:setRect(x, y, width, height)` or `view:setRect(rect)` copies finite coordinates and non-negative dimensions into the view. A change marks the screen's transform and traversal caches dirty. The screen never calculates child positions. Call the relevant helpers again when content or available space changes.

Visual setters (`setOffset`, `setRotation`, `setScale`, `setPivot`, `setOpacity`) and `setVisible` / `setEnabled` recompose the subtree. Changing `setClip` schedules a rebuild.

### 2.3 Tree mutation

```lua
parent:add(child)             -- append; adding an own child moves it to the end
parent:insert(index, child)
parent:remove(child)
parent:move(child, index)
parent:clear()                -- remove every direct child
```

Adding a view that has a parent removes it from that parent first. Cycles, bad indices and removing a non-child are errors. `clear()` is shallow: each removed child keeps its own subtree, unloads as a unit and can be added again.

### 2.4 Visibility, enabled, presence

| State | Draw | Input | `update(dt)` | Layout space |
|---|---|---|---|---|
| `visible = false` | skipped | skipped | skipped | reserved |
| `enabled = false` | drawn | skipped | runs | reserved |
| not present | skipped | skipped | runs | reserved |

`visible` and `enabled` inherit down the tree as `effective_visible` and `effective_enabled`. A view is *present* unless its `effective_opacity` is ≤ 0.001, its own scale is zero, or its parent is not present; a view faded to nothing stops taking input without anyone hiding it. Toggling these never invalidates layout.

Because visibility and presence are inherited, the renderer and `Screen:acceptInputs` leave a hidden subtree in one jump. Culling (§8.3) is per view and never skips descendants.

## 3. Resolution

Everything in a tree is in logical units. `Screen.ui_scale` is baked into the root's transform; the root's rect is `window / ui_scale`. Convert a window point into a view's space with `view.world_transform:inverseTransformPoint`.

## 4. Composition

`compose` builds, per view:

- the local transform: translate to `x + offset_x`, `y + offset_y`, then rotate and scale about `pivot * size`;
- `world_transform = parent.world_transform * local`;
- `clip_rect`: the intersection of every clipping ancestor's world rect, or nil. A clipping view's world transform must be axis-aligned;
- `effective_opacity`, `render_opacity` (opacity relative to the nearest composite boundary, §7.3), effective flags, presence, and the `CULL_CLIP_EMPTY` bit.

A rebuild composes every view. A visual change recomposes only that view's flat range through `composeSubtree()`. A change that touches only opacity, visibility or enabled state uses `composeSubtree(true)`, which keeps matrices and clip rects.

World-space queries: `getWorldPosition()`, `getWorldBounds()`, `isMouseOver(x, y)` (overridable hit shape) and `isPointerOver(x, y)` (hit shape plus the clip rect).

## 5. Layout helpers

All rectangles passed to a helper use the coordinate system of the views being placed. Children start at their parent's local origin regardless of the parent’s position.

```lua
local Layout = require("gui.layout.Layout")
local area = {x = 0, y = 0, width = panel.width, height = panel.height}
local bands = Layout.split("column", Layout.inset(area, 12), {48, "*"}, 8)
Layout.row(bands[1], {icon, title}, 6, 0.5)
body:setRect(bands[2])
```

- `inset(rect, padding)` returns the inner rectangle. Padding is a number or `{left, top, right, bottom}`.
- `place(rect, width, height, ax, ay)` returns an aligned rectangle. Alignment ranges from 0 (start) to 1 (end) and defaults to 0.
- `row(rect, views, gap, align)` and `column(rect, views, gap, align)` position the supplied views at their current sizes and return packed width and height. Gap and cross-axis alignment default to 0. Rows also accept `"baseline"` and return the shared baseline as a third result for nested text groups. Views without a baseline stay at the top.
- `split(axis, rect, sizes, gap)` returns an array of rectangles. A number reserves a fixed size. Each `"*"` takes an equal share of the remaining pixels, clamped to zero when fixed sizes and gaps overflow.

## 6. Screen

`gui.Screen` owns one tree: `root`, the flat caches, the renderer, the pending-unload queue and the set of animating views.

### 6.1 Rebuild

Layout-affecting calls set `screen.dirty`. `screen:flush()` removes expired views, unloads removed subtrees and, if dirty, rebuilds:

1. **Compose** transforms top-down using the existing rectangles.
2. **Flatten** in DFS pre-order: `views` (all), `input_views` (override `onHandleInputs`), `update_views` (override `update`), the render command stream, and each view's `flat_index`/`flat_subtree_end`.
3. **`afterLayout()`** on every view that defines it. `ScrollView` uses it to re-clamp and re-cull.

`flush()` clears the flag before rebuilding, so an invalidation made during a rebuild is kept and handled by the next flush. `flush()` runs at the start of `update`, `draw`, `acceptInputs` and `handleInputs`; `resize()` flushes synchronously.

Class-level `update`/`draw` overrides are found automatically. Per-instance callbacks must go through `setUpdate(fn)`/`setDraw(fn)`.

### 6.2 Frame

- `acceptInputs(inputs)`: pointer target collection over `views`, front-most first.
- `handleInputs(inputs)`: `onHandleInputs` on `input_views`, front-most first, then `Screen:onHandleInputs`.
- `update(dt)`: step animations (§9), then `update(dt)` on effectively visible `update_views`. View code always sees this frame's animation state.
- `draw()`: run the renderer.

`gui.UserInterface` owns the shared `Inputs` and the event queue and delegates screen policy to a `gui.IScreenManager`. Events are queued when they arrive and dispatched at the start of the next update, after the manager has flushed and collected targets. The queue reuses raw event and modifier tables after dispatch. Handlers that need values later must copy them during `receive`.

### 6.3 Lifecycle

- `load()` and `unload()` run once per attach to a loaded screen; constructors do no resource work.
- `remove` marks the subtree `detached` at once (every loop skips it) and queues its unload for the next flush. Adding it back to the same screen before that flush cancels the unload. Moving to another screen unloads, then loads.


## 7. Rendering

### 7.1 Renderer

The rebuild compiles a packed command stream:

```
DRAW_ITEM, view, next          view overrides draw
BEGIN_COMPOSITE, view, next    opens a CompositeView boundary
END_COMPOSITE
```

`next` is the index after the view's whole subtree. A detached, invisible or absent view jumps there. A culled view is skipped alone.

Each drawn view gets `love.graphics.replaceTransform(world_transform)`, its scissor from `clip_rect`, alpha blending and `Painter.begin(render_opacity)`, then `draw()` in local space `[0, width] × [0, height]`. A `draw()` that changes shader, canvas, blend mode, font, scissor or transform must restore it.

### 7.2 Painter

`gui.Painter` owns color state so inherited opacity cannot be lost: `setColorRgb`, `setColorTable` and `setOpacity` multiply into the opacity the renderer passed to `begin`. Views do not call `love.graphics.setColor` directly.

### 7.3 CompositeView

A `CompositeView` blends its subtree as one layer: descendants' `render_opacity` restarts at the boundary, the content is drawn into a canvas, and the canvas is drawn once with the composite's opacity. The composite's own `draw()` is part of that content.

- The canvas exists only while it is needed. The renderer creates it (sized `rect × ui_scale`, revalidated on every use) when the composite is visible and either translucent or post-processed. It is released when the composite is hidden, unloaded, or opaque again.
- An opaque composite without hooks draws its children straight into the parent target. They are then not cut off at the composite's rect, so a composite whose children overflow should set `clip`.
- A translucent composite with an empty rect draws nothing.
- Subclass hooks: `postProcess(restore_canvas)` runs once the content is finished, `drawUnderlay(opacity)` draws beneath it in local space. Overriding either keeps the canvas at full opacity. `ShadowCompositeView` uses both for a blurred drop shadow.

## 8. Input, clipping, scrolling

### 8.1 Input

`Inputs` is shared by all screens. Target collection calls `inputs:processView(view)` for visible, enabled, present, unculled views that set `handles_mouse_input`; the hit test is `isPointerOver`. Events go to hit views front-most first; a handler returning `true` stops dispatch. A press captures the pointer; a drag starts after `DRAG_START_THRESHOLD` (4 px) on a view with `onDragStart` and suppresses the click. Key and text events go to the focused view, then to views that set `handles_keyboard_input`.

`pushFocusScope(root)`/`popFocusScope(root)` restrict keyboard eligibility to a subtree (modals, popups). When a view is detached or stops being visible, enabled, present or unculled, every `Inputs` reference into its subtree is cleared.

Semantic actions come from `gui.input.ActionMap`; `consumeActionJustPressed` claims an edge for the frame.

### 8.2 Clipping

`clip = true` clips the view's own drawing and its descendants to its rect.

### 8.3 ScrollView and culling

`ScrollView` is a clipping view with one `content` child. Scrolling writes `content`'s visual offset; layout is not involved. State is `(scroll_target, scroll_current)` with frame-rate-independent exponential approach, drag, fling and bounded overscroll; it sleeps at rest. After every rebuild it re-clamps.

`cull_mask` is a bitmask of independent causes: `CULL_CLIP_EMPTY` (set by compose) and `CULL_VIEWPORT` (set by the ScrollView for each content view whose world bounds leave the viewport). Culled views are not drawn and take no input; they still update.

`VirtualizedList` is the alternative for huge lists: one view that computes the visible row range and draws rows itself. Both implement `gui.IScrollModel` for scrollbars.

## 9. Animation

### 9.1 Transforms

A transform tweens one visual target (`offset_x`, `offset_y`, `pivot_x`, `pivot_y`, `rotation`, `scale_x`, `scale_y`, `opacity`) from its current value.

```lua
view:transformTo(target, to, duration, easing, on_complete)
view:fadeTo(a, d, e)   view:fadeIn(d, e)   view:fadeOut(d, e)
view:moveTo(x, y, d, e)   view:moveToX(x, d, e)   view:moveToY(y, d, e)
view:scaleTo(sx, sy, d, e)   view:pivotTo(px, py, d, e)   view:rotateTo(r, d, e)
view:finishTransforms(target?)    -- jump to the end values, run completions
view:clearTransforms(target?)     -- drop without applying or completing
view:hasTransforms()
```

- Starting a transform replaces the running one on that target and drops delayed ones for it. Duration 0 applies at once.
- `on_complete` runs once, after the frame's recomposition.
- The registry lives in `gui.view.Animation`; `View` keeps the public methods.

### 9.2 Delay

`view:delay(d)` returns a chain object with the same animation methods. Calls on it start `d` seconds after everything already scheduled on the view has ended; `:delay()` on the chain pushes later calls further.

```lua
view:fadeIn(0.2):delay(1):fadeOut(0.2)    -- fade in, hold one second, fade out
view:delay(0.5):fadeIn(0.7):moveTo(0, 0, 0.7)
```

A delayed transform leaves the running one on its target alone until its start time and reads its start value then. The view keeps no delay mode: a later call on the view itself starts immediately.

### 9.3 Stepping

A Screen tracks the attached views that have a transform and steps only those, in tree order, at the start of `update`. Each affected subtree is then recomposed once (a view inside an already recomposed subtree is skipped), completions run, and finished views leave the set. Detached views do not step and resume when attached again. `Screen:isTransitionActive()` reads the same set.

`view:expire()` removes the view through the normal `remove` path at the first flush after its last transform ends: `view:fadeOut(0.2):expire()`.

`gui.anim.SpringValue` and `TweenValue` are standalone value animators for code that drives its own state.

## 10. Invariants

1. Placement preserves visual state.
2. Rebuilding the screen preserves child rectangles.
3. Setters are idempotent: an unchanged value does no work.
4. Removal detaches immediately and unloads at the next flush; a detached view is never updated, drawn, stepped or given input.
5. Unchanged frames skip the screen rebuild.
6. Animations settle before any `update(dt)`.
7. Hidden subtrees cost one jump in draw and pointer collection; culling is per view.
8. A composite holds a canvas only while it is visible and translucent or post-processed.
9. Padding is `{left, top, right, bottom}`.
