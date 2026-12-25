---
name: luals
description: Check changed Lua code with the pinned headless Lua Language Server for type errors, undefined fields and globals, wrong arguments, and other diagnostics. Use after editing Lua files and during reviews of Lua changes in Rizu.
---

# LuaLS diagnostics

Run from the Rizu repository root. No editor, globally installed skill, LuaJIT, or compiler is required. Install Git and Python 3.10+ first. On Windows, use `py -3` rather than `python3` if needed.

```sh
python3 .agents/skills/luals/scripts/luals.py
python3 .agents/skills/luals/scripts/luals.py check-changes --base origin/master
python3 .agents/skills/luals/scripts/luals.py check path/to/file.lua
```

The first invocation containing files automatically downloads the official pinned LuaLS 3.19.4 archive for the current machine, verifies its SHA-256, and caches the executable and bundled libraries in this skill's ignored `server/` directory. Run the same script with `install` to prepare the cache explicitly. No source build or system install. Supports published Linux and macOS x64/arm64 and Windows x64/ia32 assets; upstream does not publish a native Windows arm64 archive for this version.

`check-changes` checks all existing changed Lua files in the Git worktree (staged, unstaged, and untracked nonignored files). The default command is `check-changes`; use `--base <target-ref>` for committed branch changes too, relative to their merge base. Fetch the target ref first if missing. Use `--list --format json` to see selected paths without running LuaLS. Each check uses current working-tree contents, not the staged blob, and diagnoses the entire changed file in the project's `.luarc.json` workspace. Initialize the Aqua submodule before checking. Check changes inside submodules independently.

One foreground language server is used for the entire batch. The default waits for workspace diagnostic stability. `--fast` only waits for indexing, and is suitable for a preliminary pass; the final result may differ while inference settles. Use `--level Error` to filter to errors only, or `--format json` for machine-readable diagnostics. Exit 0: no diagnostics at the selected level; 1: diagnostics; 2: setup, Git or server failure.

Fix diagnostics introduced by the change; compare against the base to distinguish preexisting diagnostics, even within the same file. Do not silence warnings by weakening annotations. The checker reports whole changed files, not only touched lines; deletions can affect untouched callers. Run project tests too.

Run `python3 .agents/skills/luals/scripts/test_luals.py` to exercise platform mapping, archive handling, Git selection, and actual diagnostics in a temporary worktree.
