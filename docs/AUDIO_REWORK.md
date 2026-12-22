# Real-time audio rework

## Goal

Keep music and keysounds playing through render stalls. Route gameplay, preview and UI audio through one application-owned mixer and one output device. Preserve chart timing, user calibration, pitch and rate controls, and headless operation.

Leave editor playback and the metronome unchanged. Defer DSP work and exclude SDVX effects.

## Starting point before migration

- Gameplay and the editor call `audio.Engine:update()` from the game loop. SDL3 PipeWire mixes BASS decode channels into a bounded queue there. A 60 Hz update can arrive 16.7 ms apart, longer than the entire experimental 5 ms buffer.
- `bass.Source` keeps up to 500 ms of source PCM ready. This is separate from the final output queue. Mix live hits downstream of that read-ahead.
- Manual hits currently open a decoder and a resampling mixer per sound. Automatic keysounds are scheduled by `ChartAudio` and `SoftwareMixer`.
- Previews, UI samples and the editor metronome play directly through BASS even with SDL selected. Volume and focus mute are applied in several places.

Keep the BASS and FFmpeg bindings, frame-based decoders, chart scheduling, offline mixer, Wave export, fake provider and TimeEngine. Replace live playback in stages. Keep direct BASS playback available during migration.

## Target design

The game submits commands to a persistent LÖVE worker. Only the worker owns live streams, voices and the output device. Send prepared sound schedules and audio resources at load time, then small commands with session IDs. Discard stale commands and clock snapshots on unload or seek. Never invoke Lua from a native audio callback.

The worker sleeps until a command or refill deadline. Bound the final queue and avoid file access, decoder construction and unbounded allocation on the hit path. Use BASS in decode-only mode. Prefer float32 stereo at 48 kHz once the 44.1 kHz assumptions in sources and mixers have been removed. Account for the negotiated device rate separately.

| Bus | Routing and controls |
| --- | --- |
| Gameplay music | Music gain for every mode. |
| Keysounds | Independent gain and overlapping voices. Pause with gameplay. |
| Preview | Music gain and independent transport. Preserve FFT access. |
| UI | Set volume once on the UI mixer. Keep playing while gameplay is paused. |
| Master | Apply master volume and focus mute once, then submit to one device. |

Ramp gain changes without softening hit attacks.

## Milestones

### 1. Worker and clock

- [x] Calculate SDL queue duration in stream frames and device period in device frames. Test unequal rates and minimum queue sizing.
- [x] Exercise the worker with prepared music and sample commands, independent of game updates. Verify pause, seek, unload and shutdown.
- [x] Publish bounded snapshots with position, monotonic timestamp, playback rate, transport state, generation, queue depth and estimated device delay. Interpolate in the game and preserve negative positions and offsets.
- [x] Connect worker lifetime to the app. Report startup and device failures, fall back safely and join before freeing audio resources.

### 2. Mixer and voices

- [x] Mix independent music, keysound, preview and UI channels into one master on both BASS and SDL3.
- [x] Cache up to 32 MiB of decoded PCM per one-shot mixer. Prepare manual keysounds during chart loading and UI sounds on first use. Prioritize frequent manual hits and allow up to two seconds per use, capped at eight seconds per sound. Stream longer sounds and cache misses.
- [x] Premix dense scheduled tracks at load time within 96 MiB. Keep manual hits live and preserve overlapping tails.
- [x] Reuse up to 64 idle voices per mixer. Verify overlapping playback and recycling with repeated 96-hit bursts from BMS and IIDX fixtures.

### 3. Gameplay migration

- [x] Move live music and keysounds to the worker.
- [ ] Verify on hardware across all modes. Keep hit selection in the rules engine. Preserve auto keysounds, rate changes, pitch control, pause, restart and calibration. Include charts without music.

### 4. Previews and UI

- [x] Move local and remote previews and UI sounds. Preserve cancellation, FFT, volume settings and focus mute.
- [x] Apply master × UI gain to the worker’s UI mixer. Direct BASS fallback still needs per-sample gain.

### 5. Device backends

- [x] Support SDL3 default, PipeWire and shared WASAPI. Use [BASSWASAPI](https://www.un4seen.com/doc/basswasapi/BASS_WASAPI_Init.html) for opt-in event-driven exclusive output. [SDL's WASAPI implementation](https://github.com/libsdl-org/SDL/blob/main/src/audio/wasapi/SDL_wasapi.c) uses shared mode.
- [x] Warn and fall back to BASS Default on startup failure, unsupported stereo formats or rejected exclusive access. Use the no-sound device if no output starts.
- [ ] Verify exclusive playback on physical Windows devices and recover live streams after unplug. Show actual format, period, queue depth, underruns, active voices and mixing CPU time.

### 6. Cutover

- [ ] Compare output at 44.1 and 48 kHz, several rates, every buffer preset and injected render stalls. Measure physical input-to-sound latency separately from queue estimates. Include Windows and Linux hardware checks.
- [ ] Verify replay timing and headless tests before removing legacy playback. Consider a native ring buffer only if measured worker scheduling jitter requires it.
