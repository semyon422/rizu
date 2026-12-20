# Gameplay Session Architecture (`rizu.gameplay`)

## Playing a chart

Mania is the only officially supported mode. Rizu also bundles [Taiko](../gamemodes/taiko/spec.md), osu!, Catch and SDVX for local play. They keep local replays and hit counts. They have no chartplays, score submission, competitive result screen or multiplayer. [Gamemodes.lua](Gamemodes.lua) registers all five built-in modes directly.

[Gameplay](Gameplay.lua) runs a decoded chart. The constructor takes shared settings, a clock and an optional playfield. The caller supplies resolved audio and image resources. This example assumes the chart is decoded on an absolute timeline.

```lua
local Gameplay = require("rizu.gameplay.Gameplay")
local Taiko = require("rizu.gamemodes.taiko.Gamemode")

local play = Gameplay(settings, clock)
play:load(Taiko, {chart = chart, chartmeta = meta}, {resources = resources})
play:play()

-- Each frame, advance the clock and deliver timestamped events before update.
play:receive(event)
play:update(dt)

-- On player actions
play:pause()
play:play()
play:retry()
-- At completion the result survives unloading.
play:finish()
play:unload()
local result = play.result
```

The [headless test](Gameplay_test.lua) runs this lifecycle without a database, network client or GameController. Pass a `Playfield(game)` as the third argument to enable drawing through `play:draw(width, height, transform)`. The playfield exposes the active engine to skins during rendering. Its UI draws the playfield and HUD layers separately. Some skins require the game API.

[GameplayInteractor](GameplayInteractor.lua) extends the runtime for Rizu. It coordinates file mounts, worker cancellation, library selection, resources, pause transitions, local replay files and the Mania score path. The UI reads `api.result:getResult()` after completion. All modes provide hit and miss counts. Mania retains the judging history for rescoring. The local result screen offers replay and retry without creating chartplays. Custom modes can supply their own UI or patch it. Database and server support require separate integration.

## Writing a mode

See the [Taiko descriptor](../gamemodes/taiko/Gamemode.lua) for a built-in mode and the [package manifest](../pkg/spec.md) for user plugins.

- `prepare(chart, base, meta, config)` runs on a decoded chart and returns a table with `start_time` and `duration` in seconds. Rizu runs it in a worker and restores the prepared chart on the main thread. A retry reuses that preparation. Mania also computes modifier and difficulty state. The optional fourth return value carries plain mode data to `restore(ctx, base, data)` on the main thread. Chart restoration and engine setup share a cooperative 4 ms budget.
- `configurePlay(settings, base, meta)` resolves settings for a new play. Replays keep their recorded settings. Mania resolves timings, score version and gauge in `rizu.gamemodes.mania.ScoringSettings`.
- `createEngine(base)` and `createInput(bindings, input_mode)` produce fresh instances for each attempt. The mode owns its rules and event mapping. `configureEngine(engine, base, settings, mode_settings)` receives shared and per-mode settings.
- A renderer module runs on the main thread. A mode can declare its own replay base for versioned local playback. The default base carries the playback rate without enabling replay storage.
- The mode can expose default `bindings` and `settings` tables. Rizu reads replacements from `userdata/gamemodes.lua` under the mode name. Supply a complete replacement table for each field you override. Mania keeps its existing per-key-count input config. The UI does not generate controls from these tables.

For example, this remaps Taiko's two don and two kat actions while keeping their replay IDs.

```lua
return {
	taiko = {bindings = {a = 1, l = 2, s = 3, k = 4}},
}
```

## Timing and audio-offset policy

Gameplay and replay judgement use the engine clock directly. Universal, per-format, and Chart-local audio offsets add together and shift only source playback. `AudioEngine:getPosition()` compensates the shift, so judgement, rendering, and replay time remain unchanged. Changes to audio settings apply immediately to the bound gameplay audio engine. Experimental envelopes persist the playback rate only.

## User Experience

- Starting a song should create a fresh gameplay session with deterministic timing and clean state.
- Retrying a chart should behave like a brand-new attempt rather than reusing mutable state from the previous play.
- The retry binding defaults to the backtick/tilde (`~`) key. Retry and play-to-pause require holding the key for their configured duration; early release cancels the transition. Resume uses a countdown (no hold required), cancelled by pressing pause again, matching the legacy UI. Zero duration executes immediately. `GameplayInteractor:advance()` consumes `PauseModel.needRetry` by starting a fresh attempt; reloading the pause model clears the request and stops its tween. Multiplayer rooms continue to disallow local transitions.
- The Gameplay settings section exposes preparation time and separate play-to-pause, pause-to-play, play-to-retry, and pause-to-retry durations. `PauseModel` now receives the modern settings store and reads `gameplay.time.*`, not legacy `settings.gameplay.time`; legacy Lua values are not automatically migrated.
- Manual play, autoplay, and replay should all feel like the same session flow from the player's perspective, differing only in the source of input events.
- Gameplay input bindings follow the computed chart input mode after modifiers, so converted charts use bindings for their effective key count.

## Experimental Game Modes

The [original prototype plan](modes/spec.md) records the first implementations.

The command palette’s **Open Chart** command opens an individual `.osu` or `.ksh` file through `api.play:start({path = path}, callback)`. The chart folder stays mounted through retries and is released on close or load failure. The decoder chooses the mode. These plays skip library import, score saving and submission. Modes with local replays keep their normal replay behavior.

- `rizu.gameplay.Playfield` requests the registered mode’s renderer from the skin registry. Renderers are not `gui.View`s; their `draw(width, height, transform)` contract uses drawable-pixel viewport dimensions plus a `love.Transform` which maps viewport coordinates to drawable pixels and may include translation, rotation, scale, or skew. The application UI owns the `gui.View` bridge, cancels its UI scale, and supplies the configured gameplay viewport. Renderers use only Love2D drawing primitives, so they do not depend on `ui.Resources` or screen implementation details.

## Core Components

- `rizu.GameplaySession`: coordinates `RhythmEngine`, manual or automated players, and replay recording for one attempt.
- `rizu.gameplay.GameplayInteractor`: bridges the gameplay session to the surrounding UI or controller layer and handles peripheral integrations such as presence updates.

## Architecture Decisions

### ADR: One Session Per Attempt
- A `GameplaySession` instance must be created for each play or retry.
- Do not reuse the same session across retries.
- Session-scoped state such as recorders, autoplay mode, and result lifecycle belongs to the session instance.

### ADR: Play Type Is Session-Level Policy
- Choose the active input source with `setPlayType(type)`, where `type` is `"manual"`, `"auto"`, or `"replay"`.
- Autoplay and replay behavior should remain session-level concerns rather than adding mode-specific branches deep inside core engine timing logic.

### ADR: Engine Result Validity Stays In Engine Contracts
- `RhythmEngine:hasResult()` is the gate for whether a play can produce a score.
- `GameplaySession:hasResult()` rejects scores in every mode if audio synchronization slows the judgement clock by at least 100 ms for 250 ms, allowing 0.1% device clock drift at the selected rate. Measurement starts after 500 ms of settling and restarts on pause, seek or rate change. Once detected, the slowdown invalidates the entire attempt. Exiting manual gameplay posts a warning to raise audio latency and restart.
- Session code may coordinate around this, but should not replace or bypass the engine's result validity rules.

### ADR: Gameplay Resource Loading Is Threaded
- Gameplay startup loads chart audio, images, and packed sample resources through `ResourceLoader:loadAsync()` so the chart-loading screen can continue updating while filesystem reads and archive unpacking run in a worker thread.
- Video resources keep their resolved virtual paths instead of being copied into the resource snapshot. Gameplay BGA opens and decodes them through `AsyncVideoEngine` in a dedicated LÖVE thread, using the same bounded frame queue and main-thread GPU upload path as select preview.
- The async path returns resource and chart snapshots that are applied on the main thread. Chart snapshots use packed primitive arrays, interned note columns/types, numeric visual-point references, and sparse dynamic note data instead of one transfer table per note or visual point. This keeps LÖVE Channel result handling bounded for dense charts. The main thread restores ordinary runtime chart objects incrementally with a 4 ms work budget and yields between chunks, so dense charts do not monopolize one frame.
- Rhythm engine setup and `play()` happen only after both snapshots are installed.
- Editor resource loading stays synchronous for now, because editor startup has different UI/state expectations and was not part of the gameplay-start lag fix.

### ADR: Durable Score Submission Diagnostics
- Every manual submission attempt writes a bounded structured entry to `userdata/logs/score_submissions.log` and mirrors the same entry to the console, including the replay/chart identity and whether submission was skipped, accepted, rejected, or raised an exception.
- Accepted entries include the durable server job and chartplay identifiers plus the initial compute state so reports can be correlated with server queue records. While connected, the client polls accepted jobs for up to ten minutes and logs state/attempt changes, terminal failures, and successful side-effect completion.
- Rejected submissions retain the score-engine event dump under `userdata/logs/score_submission_<replay_hash>.events`; event data is not dumped for accepted asynchronous jobs.
- The diagnostic log is capped at 1 MiB and retains its newest complete entries.

## Testing Patterns

- Advance time with `GameplaySession:update(global_time)`.
- Initialize timing in the correct order: set global time before calling `re:play()` or `re:update()` on the underlying engine/session objects.
- Use `sea.chart.TestChartFactory` to create test charts programmatically instead of relying on file parsing for gameplay tests.

Example:

```lua
local TestChartFactory = require("sea.chart.TestChartFactory")
local tcf = TestChartFactory()
local res = tcf:create("4key", {
	{time = 1, column = 1},
	{time = 2, column = 2, end_time = 3},
	{time = 4, velocity = {0.5}},
})
```

## Invariants

- Each mode creates its input adapter in `Gameplay:load()`. Paused input continues to update engine captures, button state, and replay frames at frozen chart time; note input is deferred by `InputPauser` until resume.
- While paused, a press first tries to recapture an unmatched note held at pause time, before normal note priorities. Otherwise a following clear note can steal the press from the held LN, causing a false release on resume. Recapture must also work when rebinding assigns a new event ID.
- Resume reconciles final button state: newly held buttons press notes, released buttons release notes, and a released/repressed LN remains held without an extra note input.

- Deferred play/resume clock resynchronization must wait for a fresh global frame timestamp. A gameplay update in the same frame as loading must not consume it: the next frame includes loading time, which must not advance chart time or its monotonic floor.
- Gameplay video decoding must not run from `BgaView:draw()` or any other main-thread render path. The draw path may request/present an already decoded frame and upload it to the GPU.
- Gameplay chart worker results must remain channel-friendly: do not reintroduce per-note or per-visual-point transfer tables into `ChartSnapshot`. Optional data belongs in sparse arrays/maps, and repeated strings should stay interned.
- Restored charts must remain ordinary mutable `chart.Chart` instances; the packed snapshot is only a worker-transfer representation and must preserve chart data, resources, timing points, visual properties, note data, and mode-specific payloads. Snapshot construction accepts only an already computed and validated chart. Restoration may therefore copy derived point/visual state and rebuild note links without re-sorting and re-validating the same arrays on the main thread.
- Incremental restoration must abort before publishing its chart when `GameplayInteractor.load_generation` changes. An obsolete load must never overwrite `ComputeContext` after a newer load or unload starts.
- Gameplay resource snapshots retain resolved video paths but not full video file contents, so large BGA files are not duplicated across the resource-loading thread boundary.

## Implementation Notes

- Keep replay, autoplay, and scoring boundaries explicit.
- If a change affects user-facing gameplay lifecycle, document it here and in lower-level specs if engine behavior also changes.
