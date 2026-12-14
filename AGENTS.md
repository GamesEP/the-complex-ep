# Agent instructions

**The guide is [CLAUDE.md](CLAUDE.md). Read it before changing anything in `src/` or `assets/`.**

It is one file rather than multiple copies on purpose. This repo used to carry `AGENTS.md` and
`CLAUDE.md` as near-identical copies, and they had already drifted apart by the time anybody
noticed — so the content lives in one place and every tool is pointed at it:

- **Claude Code** reads `CLAUDE.md` directly.
- **Gemini** (Gemini CLI, Antigravity, Gemini Code Assist) reads [GEMINI.md](GEMINI.md) and/or
  this file, both pointing to `CLAUDE.md`.
- **opencode** reads this file, and `opencode.json` additionally lists `CLAUDE.md` under
  `instructions`, so it is loaded either way.
- **Codex, Cursor, Copilot, and anything else**: read this file and follow `CLAUDE.md`.

A symlink would have been tidier and is deliberately not used — git checks symlinks out as
plain text files containing the target's path on Windows without `core.symlinks`, which would
hand a Windows contributor's agent the string "CLAUDE.md" as its entire instruction set.

## The short version

- **Work only on the `develop` branch.** Never commit to, push to, or modify `main` (or any other
  branch) unless the user explicitly asks to switch.
- **Check `plans/gdd/` first.** It is the design document, and it is what features are built
  from. If it does not describe what you have been asked to build, ask rather than guess — the
  `design-doc` skill interviews the user and writes it.
- Structure is realm first, then feature: `src/<realm>/features/<feature>/`. The game is two
  places (Lobby and Run, `docs/places.md`); the bootstraps only dispatch on the place and the
  wiring lives in `src/<realm>/places/<Place>.luau`. Wiring is wiring only; a feature never
  requires another feature by path.
- **Create new 3D models as `.rbxmx` under `assets/models/`, never at runtime.** `run.project.json`
  mounts them; `:Clone()` them in code; generate them with Lune (`@lune/roblox`), never by
  hand-editing XML, with explicit `PrimaryPart` and pivot. Only use `.fbx` for highly complex
  objects when the developer explicitly asks for `.fbx`.
- **Props and map pieces from Blender are kits** (`blender/kits/<Kit>.blend`, `docs/kits.md`):
  after a save, `make kits-lint KIT=<Kit>` then `make kits KIT=<Kit>` writes `assets/kits/`. Never hand-edit `assets/kits/`.
- **A repeated prop is one kit asset placed many times**, never copied parts: the maps' props are
  the `Cathedral` kit. Split an asset's parts only where material, colour or collision differ.
- **The world and lighting are Studio-owned** (`places/lobby/`, `places/run/`): edit them in
  Studio and bring the save back with `make pull PLACE=…`. Never hand-edit files under `places/`.
- Every client→server remote needs a line in `shared/core/Net/Contract.luau` or the server
  refuses to connect it; connect it in the wiring of the place that serves it.
- Tunables live in `src/shared/core/Config/`, never inline in logic.
- **Typecheck & format cleanly:** New or edited `src/` modules use `--!strict` with 0 type errors
  (`scripts/type-baseline.json` stays `{}`), 0 non-deprecation `luau-lsp` lints, and pass
  `stylua --check`.
- **Keep files and functions small:** Aim for `< ~1,000` lines per file and `<= ~100` lines per
  function (split large modules into `<Name>/init.luau` + `Types.luau` + siblings with a shared
  context table and cached hot-loop locals; keep React hooks in the root and extract hook-free
  children).
- **Single source of truth:** Never use raw attribute string literals (register and read them via
  `shared/core/Attr`), never duplicate gameplay formulas across realms (put pure rules in
  `shared/features/` with a `selfTest`), and build client VFX through `client/core/Vfx` with
  typed spec tables.
- **Keep public surfaces lean:** Leave internal helpers `local`, prune dead exports/Config
  keys/write-only attributes, and do not reintroduce the retired class system.
- `make check` before claiming something works. If only Studio can confirm it, say so (use `[~]`
  in plans/roadmaps until Studio/CI checks finish).
- **Three homes for a fact**: `plans/gdd/` for what the game is, `docs/` for how a subsystem
  works, a comment for why *this line* is the way it is. Docs change in the same commit as the
  feature; comments link to the docs rather than repeating them, so no thirty-line blocks.
- **`Makefile` and `make.ps1` stay in step.** A target changed in one is changed in the other,
  in the same commit — a Windows contributor's green run has to mean what CI's means.

## Skills

| | |
|---|---|
| `design-doc` | Interview the user and write `plans/gdd/`. The first thing a new game does. |
| `doc-drift` | Check `docs/` and `plans/gdd/` against the code, and report what disagrees. |
