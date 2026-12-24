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
1–4 form in the Lobby place, travel to a Run place on a private server of their own,
and revive each other when downed. The game is split into those two places in one universe
([`docs/places.md`](docs/places.md)); both exist in the develop universe, where a one-player
Lobby → Run → Lobby teleport has been run (3.9 s out); production has no Run place yet. All 20 `.ogg` files in `assets/` are uploaded (`src/shared/core/Assets/AssetIds.json`).

Not done yet: several Phase 2 rows are implemented but not yet verified in Studio (`[~]` in the
roadmap), including the multi-client co-op QA pass (`HS-32`) and a physical gamepad check
(`VS-09`); Phase 3 (saved progression, playing again together, reasons to return, simple Robux and
release readiness) has its design agreed, its pure progression rules written and saved profiles in
both places; nothing earns or spends Cenizas yet. The roadmap is the authoritative list; the design is in
[`plans/gdd/`](plans/gdd/scope.md), and how each subsystem is built is in [`docs/`](docs/README.md).
Structural clean-up that is not a feature is tracked in
[`plans/structure-hardening.md`](plans/structure-hardening.md).

## Stack & toolchain

| | |
|---|---|
| **Rojo 7** | The repo is the source of truth for code. A `.rbxl` is a build output; the world is authored in Studio and brought back with `make pull` ([`docs/places.md`](docs/places.md)). |
| **Wally** | Dependencies pinned in `wally.toml` / `wally.lock`; `Packages/` and `ServerPackages/` are generated. |
| **Rokit** | The whole toolchain pinned in `rokit.toml`, so CI and every machine agree. |
| **Lune** | Runs the offline test suites and generates `.rbxmx` 3D model assets (`@lune/roblox`). |
| **luau-lsp** | Autocomplete, type-checking, and the `make globals` and `make types` gates. |
| **StyLua** | One house format, configured in `stylua.toml`. |
| **React** (`react-roblox`) | Every screen, backed by the UI kit (`Mount`, `DesignScale`, `ScreenMetrics`, hooks, theme). |
| **Charm** | Atoms behind the client stores React reads — testable offline with no DataModel. |
| **SignalPlus** | Signals, for events that have no current value to store. |
| **GitHub Actions** | Build + test on every PR and every push to `develop`, `staging` and `main`; publish to Roblox on push to `staging`/`main`. |
| **Studio MCP** | Lets agents inspect Studio, run Luau, and capture screenshots. |
| **Blender MCP** | Lets agents inspect and edit the scene open in Blender. Needs `uv` and the add-on. |

Plus three operational safeguards built in from day one:

- **Offline verification.** `make test` runs every pure rule in milliseconds without Studio;
  `make globals` catches undefined globals that build cleanly and crash on the first server frame.
- **Readable published servers.** Roblox provides no server log file. `features/telemetry/LogSink`
  keeps a ring buffer in a DataStore and `make logs` reads it from the terminal.
- **A repeatable teleport check.** `make publish-dev` then `make smoke-teleport` drive a real
  client Lobby -> Run -> Lobby on the develop universe and report the trip time
  ([`docs/places.md`](docs/places.md#the-smoke-test)).

## Getting started

Work happens on the **`develop`** branch.

```bash
make setup      # install the pinned toolchain and the Wally packages
make plugin     # install the Rojo Studio plugin on Linux/Vinegar (Windows/macOS: make plugin-win)
make lsp-defs   # download Roblox type definitions for luau-lsp (once per machine)
make dev        # build the Run place's file (lobby.rbxl / run.rbxl) and start live sync
```

The game is two places, and every single-place target takes `PLACE=lobby|run` (default `run`):
`make dev PLACE=lobby`. Open the built `run.rbxl` (or `lobby.rbxl`) in Roblox Studio and connect
the Rojo plugin to `localhost:34872`. Code edits on disk sync into Studio live; the world does
not — edit it in Studio, save, and bring it back with `make pull PLACE=…`. Under Vinegar's
Flatpak sandbox Studio only sees its own data directory, so set `PLACE_DIR` first; see
[`docs/places.md`](docs/places.md#where-studio-can-see-the-files).

Props and map pieces made in Blender are **kits** (`blender/kits/*.blend`): save in Blender and
run `make kits`, or keep `make kits-watch` running. See [`docs/kits.md`](docs/kits.md).

Before pushing, run:

```bash
make check      # offline tests, style, models, kits, globals gate, type ratchet, and a full Rojo build
```

Run `make` on its own to list every target. On Windows, `.\make.ps1 <target>` exposes the same
targets — see [`CONTRIBUTING.md`](CONTRIBUTING.md#windows).

## Project structure

```
src/shared/     replicated to both realms: Config, Net contract, Assets, pure game rules
src/server/     Bootstrap + places/ (Lobby, Run wiring) + core/ + one folder per feature
src/client/     Bootstrap + places/ + core/ + ui/ (React UI kit) + one folder per feature
src/first/      ReplicatedFirst: the loader and the loading curtain
places/         Studio-owned files per place (world, lighting), brought back with `make pull`
lobby.project.json, run.project.json    the two places, built from the one src/
assets/         audio (.ogg) and .rbxmx 3D models; the Run mounts them via run.project.json
assets/kits/    Blender kit assets written by `make kits`, mounted in both places
blender/        Blender sources: kits/ (props and map pieces), plus the rig and prop build scripts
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
  [places](docs/places.md), [environments](docs/environments.md), [telemetry](docs/telemetry.md), [testing](docs/testing.md),
  and [roblox-gotchas](docs/roblox-gotchas.md).
- **[`CONTRIBUTING.md`](CONTRIBUTING.md)** — Setup, daily workflow, branches and places, editors,
  and Windows notes.
