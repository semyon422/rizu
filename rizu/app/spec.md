## Goal

The `rizu/app/` module owns runtime application wrappers around LÖVE window, audio device, screenshots, cursor setup, and Discord presence.

## User Experience

- Window, cursor, screenshot, audio device, and Discord behavior should follow persisted settings and remain responsive during gameplay and selection.
- Screenshots should save to the user screenshots directory and optionally open in the platform file manager.

## Architecture Decisions

- `App` composes small runtime models and is owned by `GameController`.
- `AudioModel` resolves restart-applied latency presets to device period/buffer pairs and publishes the process-wide gameplay output configuration. The System preset preserves the platform defaults or existing advanced numeric values; lower-latency presets trade output stability for faster live keysounds. All platforms offer BASS Default and SDL3 Default. Linux adds BASS through the PipeWire ALSA endpoint and SDL3 Native PipeWire. Windows adds SDL3 WASAPI shared and BASSWASAPI exclusive. Unavailable or failed explicit backends fall back to BASS Default and retain a visible startup diagnostic.
- `WindowModel` is the central place for window mode, fullscreen, vsync, cursor, icon, and loop FPS policy synchronization.
- `DiscordModel` gates all Discord RPC work behind the persisted presence setting.
- `UserInterface` bridges the game controller and package mount path into the reusable `gui.UserInterface` lifecycle.
- `UserInterfaceManager` discovers built-in and packaged UI factories, resolves the selected UI setting, and installs the resulting instance on `GameController`. UI selection belongs here rather than in the generic GUI module because it depends on game settings and `rizu.pkg.PackageManager`.

## Invariants

- `WindowModel` is also used during update startup before the full game controller is loaded.
- Cursor creation depends on an active LÖVE graphics context.
- The built-in UI is always registered as the fallback when a configured package is unavailable.
- Audio backend selection must preserve `rizu.audio.Engine` and its background/foreground mixer split; output transport changes must not reintroduce direct sample playback as a separate keysound architecture.
- `love.audio` is disabled in `conf.lua`; runtime playback is owned by BASS, so LÖVE must not initialize a second OpenAL output stream. The prebuilt LÖVE runtime still links and packages OpenAL Soft and cannot drop that binary dependency without a custom LÖVE build.
- For SDL3 or exclusive WASAPI, BASS initializes its no-sound device for decoding. The playback worker owns the output and mixes music, live keysounds, previews and UI. Failed startup falls back to BASS Default. The selected setting remains unchanged for the next launch.
- Windows builds fetch the x64 BASSWASAPI DLL from Un4seen with the other BASS dependencies. Only the exclusive backend loads it. Exclusive output can prevent other applications from using the endpoint.

## Future Work and Open Questions

Measure physical input-to-sound latency on Windows and Linux. Verify hot unplug and recovery during gameplay. Restarting a failed output worker currently loses its live streams. Consider a native PCM ring buffer only if measured SDL scheduling jitter warrants one.

Future device selection should persist stable endpoint IDs and apply changes on restart. ASIO remains a possible expert option requiring driver enumeration, channel selection, buffer negotiation and handling of single-client drivers.
