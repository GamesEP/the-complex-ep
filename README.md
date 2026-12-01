# The Complex

A high-speed cooperative semi-roguelite hack & slash for Roblox (1–4 players, isometric camera,
PC / mobile / console). Players fight through the floors of The Complex, clearing waves of enemies
and earning permanent progression between runs.

The game design lives in [`plans/gdd/`](plans/gdd/).

## Current state

**Phases 1 and 2 of [`plans/roadmap.md`](plans/roadmap.md) are implemented on `develop`; Phase 3
has not started.** A run is 5 floors of 5 randomized rooms across 5 arena layouts, against all 6
enemy archetypes and the bosses Oh, My, Gon and the two-phase OhMyGon. Everyone starts with the
same sword and builds up to 3 of the 9 abilities through zero-pause 1-of-3 upgrades. Parties of
1–4 form in an isolated Hub, travel to a private Run server, and revive each other when downed.
All 20 `.ogg` files in `assets/` are uploaded (`src/shared/core/Assets/AssetIds.json`).

Not done yet: several Phase 2 rows are implemented but not yet verified in Studio (`[~]` in the
roadmap), including the multi-client co-op QA pass (`HS-32`) and a physical gamepad check
(`VS-09`); Phase 3 (permanent progression and DataStore saves, settings, hardening and release
readiness) has not begun. The roadmap is the authoritative list; the design is in
[`plans/gdd/`](plans/gdd/scope.md), and how each subsystem is built is in [`docs/`](docs/README.md).
Structural clean-up that is not a feature is tracked in
[`plans/structure-hardening.md`](plans/structure-hardening.md).

## Stack & toolchain

| | |
|---|---|
| **Rojo 7** | The repo is the source of truth. A `.rbxl` is a build output, never a workspace. |
| **Wally** | Dependencies pinned in `wally.toml` / `wally.lock`; `Packages/` is generated. |
| **Rokit** | The whole toolchain pinned in `rokit.toml`, so CI and every machine agree. |
| **Lune** | Runs the offline test suites and generates `.rbxmx` 3D model assets (`@lune/roblox`). |
| **luau-lsp** | Autocomplete, type-checking, and the `make globals` and `make types` gates. |
| **StyLua** | One house format, configured in `stylua.toml`. |
| **React** (`react-roblox`) | Every screen, backed by the UI kit (`Mount`, `DesignScale`, `ScreenMetrics`, hooks, theme). |
| **Charm** | Atoms behind the client stores React reads — testable offline with no DataModel. |
| **SignalPlus** | Signals, for events that have no current value to store. |
| **GitHub Actions** | Build + test on every PR and every push to `develop`, `staging` and `main`; publish to Roblox on push to `staging`/`main`. |
| **Studio MCP** | Lets agents inspect Studio, run Luau, and capture screenshots. |

Plus two operational safeguards built in from day one:

- **Offline verification.** `make test` runs every pure rule in milliseconds without Studio;
  `make globals` catches undefined globals that build cleanly and crash on the first server frame.
- **Readable published servers.** Roblox provides no server log file. `features/telemetry/LogSink`
  keeps a ring buffer in a DataStore and `make logs` reads it from the terminal.

## Getting started

Work happens on the **`develop`** branch.

```bash
make setup      # install the pinned toolchain and the Wally packages
make plugin     # install the Rojo Studio plugin on Linux/Vinegar (Windows/macOS: make plugin-win)
make lsp-defs   # download Roblox type definitions for luau-lsp (once per machine)
make dev        # build the local scratch place and start live sync
```

Open `local.rbxlx` in Roblox Studio and connect the Rojo plugin to `localhost:34872`. Edits on
disk sync into Studio live.

Before pushing, run:

```bash
make check      # offline tests, style, models, globals gate, type ratchet, and a full Rojo build
```

Run `make` on its own to list every target. On Windows, `.\make.ps1 <target>` exposes the same
targets — see [`CONTRIBUTING.md`](CONTRIBUTING.md#windows).

## Project structure

```
src/shared/     replicated to both realms: Config, Net contract, Assets, pure game rules
src/server/     Bootstrap + core/ + one folder per feature
src/client/     Bootstrap + core/ + ui/ (React UI kit) + one folder per feature
assets/         audio (.ogg) and .rbxmx 3D models mounted via default.project.json
plans/gdd/      game design document (what The Complex is)
docs/           subsystem architecture docs (how it is built)
scripts/        test runner, sandbox, type ratchet, model generators, asset sync, logs, Studio MCP helpers
```

Code is organized **realm first, then feature**: a file's path tells you which side of the network
it runs on and which feature owns it before you open it.

## Where to read next

- **[`plans/gdd/`](plans/gdd/overview.md)** — Game design document (*what the game is*).
- **[`CLAUDE.md`](CLAUDE.md)** — Architecture rules, conventions, net contract, React UI rules,
  3D model policy (`.rbxmx`), and verification steps. [`GEMINI.md`](GEMINI.md) and
  [`AGENTS.md`](AGENTS.md) point Gemini and other agents at this same file.
- **[`docs/`](docs/README.md)** — Subsystem deep-dives: [combat](docs/combat.md),
  [net-contract](docs/net-contract.md), [ui-architecture](docs/ui-architecture.md),
  [environments](docs/environments.md), [telemetry](docs/telemetry.md), [testing](docs/testing.md),
  and [roblox-gotchas](docs/roblox-gotchas.md).
- **[`CONTRIBUTING.md`](CONTRIBUTING.md)** — Setup, daily workflow, branches and places, editors,
  and Windows notes.
