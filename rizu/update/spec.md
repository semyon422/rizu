## Goal

The `rizu/update/` module owns startup-time file update checks and update IO.

## User Experience

- Auto-update should run before the main game controller loads when enabled.
- If files changed, the app should request a restart after update threads are unloaded.

## Architecture Decisions

- `UpdateController` wires persisted config, update IO, and a minimal update draw loop.
- `Updater` contains deterministic file-list diffing and action selection.
- `UpdaterIO` receives a `rizu.net.NetworkService` for downloads and keeps filesystem writes, remove, and CRC operations behind async filesystem helpers.

## Invariants

- Auto-update is skipped when disabled, when the update URL is empty, when `RIZU_DISABLE_UPDATE=1`, or when running from a git checkout. Development launchers set the environment flag because an external LÖVE app cannot see the checkout's `.git` directory through its virtual filesystem.
- The updater writes the refreshed files config only after a successful update pass.

## Background updates

Click Skip or press Esc during the check or download to start playing. The game continues pumping the same network service and worker callbacks. The startup screen is a centered panel with plain LÖVE text and rectangles over a shader checkerboard with vignette (plain-rectangle checker fallback), using the website's dark palette, with a scrolling tip strip along the bottom. It uses LÖVE's built-in font so it never depends on files the update may replace. Progress counts verified files.

Downloads go to `userdata/update/`. After Skip, the updater saves `userdata/update.json` only when all downloads verify and posts a restart notification. On the next enabled launch it verifies the staged files again and installs them without a network request. Skip is unavailable once installation starts. An uninterrupted foreground update installs immediately and restarts as before.
