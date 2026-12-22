# Engine And Audio Architecture (`rizu.engine`)

## Goal
The engine module provides the low-level runtime systems for rhythm processing, audio playback, rendering support, and input plumbing. It should remain modular, backend-friendly, and efficient enough for real-time gameplay.

## User Experience
- Timing and judgment should feel consistent and precise.
- Audio should remain synchronized with gameplay across supported backends and playback rates.
- Engine-level changes should not introduce frame drops, audio desync, or hidden state carried across sessions.

## Module Areas

- `RhythmEngine`: core note processing and timing logic.
- `ScoreEngine`: scoring systems, judge counters, accuracy, combo, health, and score source interfaces.
- `audio/`: provider-based audio backend system.
- `visual/`: low-level rendering and playfield support.
- `input/`: physical and virtual input event handling.

## Architecture Decisions

### ADR: Provider-Based Audio Backends
- Audio backends implement interface-based contracts instead of hard-coding a single implementation.
- Core interfaces:
  - `rizu.audio.IProvider`
  - `rizu.audio.IDecoder`
  - `rizu.audio.ISource`
- Current backends:
  - `rizu.audio.bass.*` for the primary BASS implementation, with BASS_FFMPEG plugin decoding
  - `rizu.audio.fake.*` for testing or disabled-audio scenarios
- The worker plays short UI effects on a separate mixer. The editor metronome and direct UI fallback use `rizu.audio.bass.Sample`.

### ADR: Central Audio Engine Coordination
- `App` starts and joins one `PlaybackWorker`. Gameplay uses `ThreadedEngine`, song select uses `ThreadedPlayer`, and UI sounds have their own mixer. The worker feeds one master mixer with independent music, keysound, preview and UI sources. BASS plays the master on the selected device or decodes its output for SDL3 or BASSWASAPI.
- `Playback` sends commands and consumes the latest clock snapshot. Gameplay rejects stale chart generations and seek serials, then interpolates the audible position by elapsed monotonic time and rate. Charts without music use the game clock.
- `rizu.audio.Engine` coordinates background playback and foreground hitsounds in the worker. The editor and offline tools still use it locally. Disabled audio and direct playback fallback work without a worker.
- `rizu.audio.SoftwareMixer` is used when multiple streams need software-level combination, such as waveform rendering or preview workflows.

### ADR: Exclusive WASAPI
- The Windows worker loads Aqua’s `bass.wasapi` binding on demand, selects the default playback endpoint and checks stereo support at 44.1 kHz, 48 kHz and the device mix rate. BASSmix resamples the sources at the master.
- [BASSWASAPI](https://www.un4seen.com/doc/basswasapi/BASS_WASAPI_Init.html) pulls the float master through `WASAPIPROC_BASS`. Two event buffers split the selected latency target subject to the endpoint minimum. The clock subtracts buffered frames reported by `BASS_WASAPI_GetData`, scaled by gameplay rate.
- Reset the buffers on seek. Mute the decode mixer with `BASS_ATTRIB_VOLDSP` and leave the device volume alone. Release WASAPI before freeing its mixer.

### ADR: SDL3 Native Output
- LÖVE 12 ships SDL3. Aqua’s `sdl3.audio` binding resolves Windows symbols through `ffi.load("SDL3")` and uses `ffi.C` on other platforms.
- The `sdl3_default` backend lets SDL choose its driver. The `sdl3_pipewire` and `sdl3_wasapi` backends request the matching native driver and check the active driver. All three open a float32 stereo `SDL_AudioStream`. Lua pushes bounded PCM blocks; no Lua callback runs on SDL's audio thread.
- Gameplay background audio and foreground keysounds remain separate BASS decode sources, then feed one non-stop BASS decode mixer. Only that master stream is submitted to SDL.
- The selected buffer preset is the target combined SDL queue plus one device period. SDL device sample frames come from the period preset; at least one period is kept queued. Runtime timing subtracts queued stream frames and one device period from the decoded source position.
- The worker waits for commands or half a device period between refills. Empty queue observations count as underruns. Gameplay pause detaches its sources while preview and UI channels remain independent.

### ADR: Streaming Decode Stays In BASS Channels
- Music and automatic chart sounds stream through the existing frame-based decoders. Manual keysounds and UI effects share the one-shot playback implementation.
- The BASS_FFMPEG plugin lets BASS streams decode through FFmpeg while preserving BASS mixer, tempo, seeking, and keysound behavior.
- `IDecoder` positions, durations, and reads are frame-based (`getFrames`, `getFramePosition`, `setFramePosition`, `getFrameDuration`). A frame contains one sample per channel and is independent of channel count and sample representation. Byte-oriented helpers remain compatibility boundary methods and must not be used as internal timeline state.
- Decoder buffer representation is explicit through `rizu.audio.SampleFormat` (`"int16"` or `"float32"`) rather than boolean flags.
- `SoftwareMixer` accepts int16 decoders internally. Runtime preview and gameplay background playback request normalized `"float32"` output from the mixer. Offline `Engine:renderWave()` explicitly converts that float output back to the int16 `Wave` format.
- `MixerSource` caches PCM by encoded content. The chart and UI mixers each have a 32 MiB PCM budget. Manual keysounds are prepared most frequent first at chart load. The cache allows two seconds per use up to eight seconds per sound. UI samples get two seconds on first use. Longer or over-budget sounds stream.
- For schedules with at least 128 events and an average of at least 32 overlapping voices, the engine can mix the scheduled track into a stereo float buffer during loading. Each asset is decoded once and added at all its start frames. Tracks exceeding 96 MiB use the streaming mixer. Manual hits remain independent.
- Each cached hit gets its own BASS decoding stream with independent position and gain. Up to 64 finished voices per mixer stay available for reuse. Concurrent hits can exceed that limit. A repeated UI sound restarts its named voice. Releasing the mixer frees its samples and voices.

### ADR: Session-Level Policy Outside Core Timing
- Flags such as autoplay or promode should be coordinated by higher-level gameplay/session code where possible, even if legacy paths still exist elsewhere.

### Empty WAV Hitsounds

Some charts intentionally ship header-only RIFF/WAVE files with an empty data chunk as silent samples. `EmptyWave` recognizes a complete bounded chunk structure; BASS decoders expose zero frames/duration without opening a stream, and `MixerSource` releases these without attaching a nonexistent channel. Nonempty/truncated files still use normal decoder validation; this is not a blanket audio-error suppression.

## Performance Notes

- Treat gameplay and audio code as performance-sensitive by default.
- When optimizing core loops, use focused benchmarks with `luajit` where a normal test run would not show timing regressions clearly.
- Prefer simple data flow and avoid unnecessary allocation in per-frame or per-note paths.

## Verification

- Run focused tests in `rizu/engine` or adjacent modules after changes.
- If an engine change affects gameplay semantics, also run the relevant gameplay tests.
