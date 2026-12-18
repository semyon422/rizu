## Goal

The `rizu/pkg/` module owns local package discovery, mounting, Lua path injection, package-required module loading, and package download helpers.

## User Experience

- Bundled packages live in `pkg/<name>/` and ship inside `game.love`. User packages and downloads live in `userdata/pkg/`. A user copy with the same package name is skipped.
- Packages that expose Lua modules should be available in the main thread and worker threads.

## Architecture Decisions

- `PackageManager` composes mounting, metadata loading, dependency-free Lua requiring, and package downloads.
- `PackageLoader` reads `pkg.json` metadata from mounted package roots and indexes packages by name and type.
- `PackageRequire` runs package-declared require entry points after package Lua paths are exported.
- `PackageDownloader` receives the shared `rizu.net.NetworkService` from `PackageManager`; package downloads use the main-thread cosocket scheduler instead of the legacy `fs_util.downloadAsync` HTTP path.

## Invariants

- Thread initialization in `main.lua` must use the same `PackageLoader`/`PackageRequire` classes as the main thread.
- Package metadata version and dependency parsing remain lightweight and local to this module.

## Gamemode packages

Set `types.gamemode` in `pkg.json` to a module such as `my_plugin.Gamemode`. It returns a [Gamemode](../gameplay/Gamemode.lua) subclass. See [Taiko](../../pkg/rizu_taiko/rizu_taiko/Gamemode.lua) for an example.

- By default the descriptor's `name` matches the decoded chart mode. Each name has one provider. Bundled packages register first, followed by user packages, in name order within each group. The game can start with an empty registry.
- For a new mode, use a unique name and implement `function Mode:matchesFile(filename, meta)` to recognize your charts by filename or decoded metadata. This runs only for disk plays after native chart validation. Return true to select your mode. Multiple matches produce an error. The chart keeps its native mode, while the engine uses your mode's name.
- Chart workers load the descriptor and run `prepare`. Keep graphics imports inside the module named by `renderer`, which runs on the main thread. Its constructor takes the game and an optional skin.
- Set `osu_skin_key` to opt into imported osu! skins. Set `hitsounds` to a directory relative to the package root for fallback samples.
- The core reserves `mania` for the official `rizu_mania` package and handles score saving and submission for it. Only Mania has official game integration. Other packages can implement their own rules and keep local state. A replay base with a `directory` enables local replay storage.

Both test runners load only the bundled packages. Add the Lua path of a new bundled package to `.luarc.json` for editor resolution. Server replay verification uses the Mania package directly.

Restart after adding or removing a package. A chart whose mode is missing stays in the library and reports the missing mode when opened.
