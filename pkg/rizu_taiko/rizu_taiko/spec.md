## Goal

Implement a native Mode=1 Taiko prototype, preserving four actions and compound objects without competitive scoring.

## User Experience

F/J play left/right don and D/K play left/right kat. The HUD shows score, recent point gain and accuracy at the upper right, with combo on the drum. Score and combo use the selected skin’s bitmap fonts with the bundled osu! font as fallback. Play, autoplay and local replay use the same scoring rules.

## Architecture Decisions

- `chart.osu.TaikoDecoder` reads native Mode=1 data directly. It retains simultaneous source-order notes, sound-mask color (whistle/clap = kat), finish-mask size, rolls and spinners. No Mode=0 conversion.
- Each object scrolls at its head BPM divided by 120, multiplied by inherited slider velocity. At 120 BPM and 1× velocity the approach takes 1.5 seconds. Roll heads and tails share a speed.
- Stable ScoreV1 timing windows use OD. Great gives 300 points and full accuracy credit, Good gives 150 and half credit. Wrong colour, an outer-window hit or a timeout gives zero and breaks combo. Accuracy starts at zero.
- HP starts empty and has no passive drain. Great and Good fill the gauge based on HP difficulty and note count. Simultaneous hands count once for HP, while a later valid second strike repeats the gain. Roll ticks give a tiny gain. Missed notes and unfinished spinners cost HP. Clearing requires more than 50% HP after all objects resolve.
- Combo bonuses increase every ten notes up to 100 combo, using the map’s HP, CS, OD and object density excluding breaks. Kiai multiplies note and roll points by 1.2.
- A large note scores on the first hand. A distinct same-colour second hand less than 30 ms later while the first is held repeats the points without adding another judgement.
- Roll ticks use the head tempo and tick rate, with one hit per tick. Spinners require alternating colours and impose a 30 ms cooldown on duplicate colours. Both award bonus points without changing combo or accuracy.
- Pending second hands have priority, then ordinary notes, then the earliest active interval. Older replay inputs are judged under the current rules.
- Deadlines are resolved chronologically and strictly after the boundary. Paused/column-2 transitions update held state without hits. Autoplay emits ordinary ordered press/release events; overlapping objects may prevent perfect autoplay under the priority rules.
- Limits: 100000 source objects, 10000 required actions per interval, and 200000 generated autoplay press/release actions per chart.
- Mode identity changes for newly decoded native Taiko from legacy `2key` to `1taiko`. Taiko objects use `Note.data`, shared parameters use `Chart.data`, and distinct visual points preserve coincident notes through RefChart workers. Old library rows are not silently migrated: they remain searchable as `2key`, but ordinary loading re-decodes the source and uses Taiko rules. Reimport/reindex is needed for `1taiko` search and the experimental label. Legacy 2K competitive replays are not a Taiko replay format and are not migrated.
- The shared experimental plumbing retains historical Aim names; Taiko selects its own input/rules/store. `rizu-taiko-1` envelopes live in `userdata/replays/taiko/<hash>_<index>.json`, with rate, using the existing binary action payload. Stores reject cross-mode envelopes, positions and non-boolean action values. Column 1 is live input, column 2 paused state-only. No persistence or remote protocol format for competitive scores changes.
- Gameplay judgement and replay use the engine clock directly. Universal, per-format, and Chart-local audio offsets adjust only source playback, with clock compensation in `AudioEngine`, so they cannot alter judgement or replay timestamps.
- Playback restores the recorded rate independently of current user settings. Native Taiko skips mania difficulty generation and rejects modifiers/reordering, multiplayer and competitive score saving. Supported playback rates are 0.25x–4x. Audio uses resolved chart object samples; no skin or new sound assets are required.

## Invariants

- Four distinct IDs (1/2 don, 3/4 kat) preserve hand identity through replay.
- Rendering does not advance rules. Judgement events are invariant to update partitioning for identical timestamped inputs.
- No competitive result or submission is enabled. Existing Aim/Catch replay envelopes retain their contracts.

## Verification

Headless tests cover native decoding, simultaneous objects, roll BPM/SV duration, worker/refchart preservation, invalid source rejection, wrong colors, second hands across updates, released/late second hands, repeated-key rejection, roll edges, spinner alternation, paused state, replay isolation, no-score guards and autoplay/replay update partitions at supported rates.

Earlier prototype runtime checks used native **T-T-Techno [Muzukashii]** (`8a1e02a17f6473f029596cbc4a0cc0b7`, index 1): autoplay 535/0, 37 doubles, one completed spinner; and **China Dress [Shiro's Muzukashii]** (`bd2ea911463a77ad9e6e97132d67e0a6`, index 1): autoplay 452/0, 41 doubles, two completed rolls. Primitive rendering was inspected at 1920×1080. Injected ordinary UI key events 20 ms apart produced one double hit; the saved manual attempt replayed after process restart with identical 1/451 and one double. Timeline completion was accelerated, not a full physical-device playthrough. Runtime paused F/J presses produced no hits; retry cleared buttons, counters and recorder. Regression checks after restart: Aim China Dress autoplay 346/0, Catch Monster autoplay 538/0, and Stepper 7key1scratch loaded its skin without Taiko rules. Physical feel, exact historical timing/SV behavior and dense overlapping autoplay remain unverified.

## Future Work and Open Questions

- Stable’s roll input resynchronization and spinner completion during mid-object kiai changes. Roll duration uses shared slider timing.
- Configurable keys, drum-specific hitsound fallback and hit judgement sprites.
- Extract generic experimental orchestration from Aim-named helpers, and make library mode migration an explicit separate workflow.
