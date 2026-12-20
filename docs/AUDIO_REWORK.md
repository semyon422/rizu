# Real-time audio rework

## Goal

Keep music and keysounds playing through render stalls. Route all live audio through one application-owned mixer and one output device. Preserve chart timing, user calibration, pitch and rate controls, editor export, and headless operation.

## Starting point

- Gameplay and the editor call `audio.Engine:update()` from the game loop. SDL3 PipeWire mixes BASS decode channels into a bounded queue there. A 60 Hz update can arrive 16.7 ms apart, longer than the entire experimental 5 ms buffer.
- `bass.Source` keeps up to 500 ms of source PCM ready. This is separate from the final output queue. Apply interactive effects and mix live hits downstream of that read-ahead.
- Manual hits currently open a decoder and a resampling mixer per sound. Automatic keysounds are scheduled by `ChartAudio` and `SoftwareMixer`.
- Previews, UI samples and the editor metronome play directly through BASS even with SDL selected. Volume and focus mute are applied in several places.

Keep the BASS and FFmpeg bindings, frame-based decoders, chart scheduling, offline mixer, Wave export, fake provider and TimeEngine. Replace live playback in stages. Keep direct BASS playback available during migration.

## Target design

The game submits commands to a persistent LÖVE worker. Only the worker owns live streams, voices, effect state and the output device. Send prepared sound schedules and audio resources at load time, then small commands with session IDs. Discard stale commands and clock snapshots on unload or seek. Never invoke Lua from a native audio callback.

The worker sleeps until a command or refill deadline. Bound the final queue and avoid file access, decoder construction and unbounded allocation on the hit path. Use BASS in decode-only mode. Prefer float32 stereo at 48 kHz once the 44.1 kHz assumptions in sources and mixers have been removed. Account for the negotiated device rate separately.

| Bus | Routing and controls |
| --- | --- |
| Gameplay music | Music gain. Bypass DSP for mania, osu!, taiko and catch. Enable chart effects for SDVX. |
| Keysounds | Independent gain and overlapping voices. Pause with gameplay. |
| Preview | Music gain and independent transport. Preserve FFT access. |
| UI | UI gain and optional effects. Keep playing while gameplay is paused. |
| Metronome | Follow editor transport. Bypass DSP. |
| Master | Apply master volume and focus mute once, then submit to one device. |

Use the same bus implementation with an optional effect chain. Keep rate and pitch-preserving tempo controls separate from chart effects. Ramp gain changes without softening hit attacks.

## Milestones

### 1. Worker and clock

- [x] Calculate SDL queue duration in stream frames and device period in device frames. Test unequal rates and minimum queue sizing.
- [x] Exercise the worker with prepared music and sample commands, independent of game updates. Verify pause, seek, unload and shutdown.
- [ ] Publish bounded snapshots with position, monotonic timestamp, playback rate, transport state, generation, queue depth and estimated device delay. Interpolate in the game and preserve negative positions and offsets.
- [ ] Connect worker lifetime to the app. Report startup and device failures, fall back safely and join before freeing audio resources.

### 2. Mixer and voices

- [ ] Add independent buses and one master. Cache short PCM samples with a memory budget, stream long sounds, and reuse voices. Test simultaneous hits of the same sample and dense BMS/IIDX charts.

### 3. Gameplay migration

- [ ] Move live music and keysounds to the worker. Keep hit selection in the rules engine. Preserve auto keysounds, rate changes, pitch control, pause, restart and calibration. Test across all modes, including charts without music.

### 4. Remaining playback

- [ ] Move local and remote previews, UI, editor playback and metronome. Preserve cancellation, FFT, volume settings and focus mute. Keep offline rendering independent.

### 5. Device backends

- [ ] Support SDL3 default, PipeWire and shared WASAPI. Add opt-in exclusive WASAPI via a separate native backend. [SDL's WASAPI implementation](https://github.com/libsdl-org/SDL/blob/main/src/audio/wasapi/SDL_wasapi.c) uses shared mode.
- [ ] Handle unplug, unsupported formats, exclusive access failure and no device. Show actual format, period, queue depth, underruns, active voices and mixing CPU time.

### 6. DSP

- [ ] Preserve KSH effect definitions and changes. Schedule effects at audio frame boundaries. Start with filters and gate, then retrigger, bitcrusher, flanger, echo, wobble and tape stop. Test that effects leave chart timing unchanged.

### 7. Cutover

- [ ] Compare output at 44.1 and 48 kHz, several rates, every buffer preset and injected render stalls. Measure physical input-to-sound latency separately from queue estimates. Include Windows and Linux hardware checks.
- [ ] Verify replay timing, editor export and headless tests before removing legacy playback. Consider a native ring buffer only if measured worker scheduling jitter requires it.
