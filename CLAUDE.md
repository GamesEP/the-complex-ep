# Working in this repo

**The Complex** — cooperative semi-roguelite hack & slash for Roblox. Two places in one universe (`Lobby` and `Run`, built from `src/` via `lobby.project.json` and `run.project.json`). Tunables live in `src/shared/core/Config/` (merged flat by `init.luau`; duplicate keys error at require time).

**Check [`plans/gdd/`](plans/gdd/) first.** If a requested feature is not in the GDD, stop and ask (or run `design-doc`) rather than guessing.

| Path | Role |
|---|---|
| [plans/gdd/](plans/gdd/) | **What the game is** (authoritative design) |
| [docs/](docs/) | **How subsystems work** (`combat.md` is the worked reference; see `docs/README.md`) |
| [docs/places.md](docs/places.md) | Lobby/Run ownership, `make pull`, teleporting |
| [docs/kits.md](docs/kits.md), [docs/kit-fit.md](docs/kit-fit.md) | Blender kits pipeline (`make kits`, `make kits-lint`, `make kits-check`) |
| [docs/net-contract.md](docs/net-contract.md), [docs/ui-architecture.md](docs/ui-architecture.md) | Remotes, React UI, scaling, hooks, MCP UI checks |
| [docs/testing.md](docs/testing.md), [docs/environments.md](docs/environments.md), [docs/telemetry.md](docs/telemetry.md), [docs/roblox-gotchas.md](docs/roblox-gotchas.md) | Offline tests, universes/flags, `LogSink`/`Diagnostics`, engine traps |
| [README.md](README.md), [CONTRIBUTING.md](CONTRIBUTING.md) | Orientation, setup, branches, Windows workflow |

## Tree & Structural Rules

```
src/
  first/                  ReplicatedFirst (loader, curtain)
  shared/{core,features}/ Replicated: Config, Net, Assets, Place, Attr; pure rules + selfTests
  server/                 Bootstrap.server.luau -> places/{Lobby,Run}.luau; core/Net/*; features/*
  client/                 Bootstrap.client.luau -> places/{Lobby,Run}.luau; core/; ui/; features/*/{stores,ui}
places/{lobby,run}/       Studio-owned place assets (maps, lobby room, lighting)
```

- **Wiring is wiring only:** `Bootstrap.*.luau` dispatches on `Place.current()` to `places/{Lobby,Run}.luau`; wiring files only require modules, call `start(deps)`, and hook lifecycle events.
- **No cross-feature requires:** Pass dependencies into `start(deps)`.
- **`core/` is multi-feature vocabulary only:** Single-feature modules stay inside their feature.
- **File/function size:** Keep files <~1,000 lines and functions <~100 lines. Split large modules into folder modules (`init.luau`, `Types.luau`, siblings sharing one `ctx` via `init(ctx)` with cached hot-loop locals). Only hook-bound React roots (e.g. `CombatHud`) may exceed ~100 lines; split children into hook-free modules.
- **Single source of truth:** Put shared gameplay/math rules once in `shared/features/` with a `selfTest`. Build client VFX via `client/core/Vfx` using typed spec tables (`RingSpec`, `BurstSpec`, `SilhouetteSpec`) and top-of-file constants. Keep helpers `local`; delete dead exports, `Config` keys, and write-only attributes. Never reintroduce retired `Class` attributes (abilities/passives come strictly from `Attr.abilitySlot` / `Attr.abilityLevel`).
- **Adding a feature (5 pieces as needed):** `Config/<Name>.luau` (+ `init.luau` `PARTS`) → pure `shared/features/` rule + `selfTest` → `server/features/` service (`start(deps)`) → `Net/Remotes.luau` + `Net/Contract.luau` + `Dispatcher.connect` → client `stores/` + `ui/`.

## Net Contract & Replicated State

- Every client→server remote must be in `shared/core/Net/Contract.luau` (rate, phases, arg shapes, optional `place = Place.RUN | Place.LOBBY`) and wired via `server/core/Net/Dispatcher`. `Dispatcher.init(place)` rejects other-place remotes; `Dispatcher.seal()` errors if any served remote wasn't connected.
- Phases (`Contract.PHASES`) are injected predicates; handlers don't re-check them. Release remotes (`Block(false)`, `HeavyCharge(false)`) must not declare phases that block release. `args` checks shapes only; semantic checks belong in handlers. Refusals are silent (`core/Net/Telemetry`). Server→client broadcasts need no contract entry.
- **Prefer attributes over request/reply remotes:** Register every attribute in `shared/core/Attr` (`Attr.<Group>.<Key>`, `Attr.abilitySlot`/`abilityLevel` — raw literals fail `attributes` suite). See [docs/net-contract.md](docs/net-contract.md).

## React UI & Scaling

- ScreenGuis use `react` / `react-roblox` in `features/*/ui/`. Per-frame/input loops stay plain Luau writing to plain-Luau Charm `stores/` (tested offline via `make test ONLY=ui`). Never mirror replicated attributes in a store.
- **Mount via `UI.mount` directly into `ScreenGui`, never a `Folder`** (Folders lack `ResetOnSpawn` and wipe HUDs on respawn). `Scaled.Provider` wraps above `ScreenGui`; `Scaled.Frame` consumes it.
- Per-frame values use `useBinding` (`hooks.useAtomBinding`), never `setState`. External hooks (`useAttribute`, `useAttributes`, `useAtom`) re-read in effects (React 17). Never call hooks in loops (`useAttributes`). Keep all hooks in fixed top-level order in the root component.
- **`ScreenMetrics.luau`:** `UIScale` scales its parent (`DesignScale.Frame` sizes in design units `room`/`safe`). Offsets are already design units (don't multiply by `scale()`). All ScreenGuis use `IgnoreGuiInset = true` (add `Layout.inset()` at top). Use `GuiButton` (not `Frame`) for sliders and `Active = true` on scroll panels. See [docs/ui-architecture.md](docs/ui-architecture.md).
- **Design in HTML first:** a new or redesigned screen starts as `ui-mockups/design/<screen>.html` built from `shared/kit.css`, then is built in Luau from the matching `src/client/ui/kit/` modules. Tokens come from `ui-mockups/tokens.json` (`make ui-tokens`; never hand-edit the `<ui-tokens>` block of `Palette.luau` or `tokens.css`); `make ui-lint` keeps designs to what Roblox can draw. See [docs/ui-design-system.md](docs/ui-design-system.md#designing-a-screen).

## Verification, Types & Studio MCP

- `make test` (`ONLY=<suite>`, `make test-list`); **`make check`** runs `test` + `style-check` + `models-check` + `kits-check` + `globals` + `types` + build. Run `make style` to format; `make lsp-defs` once per machine.
- **`--!strict` & zero type debt:** New/edited `src/` files use `--!strict`. Keep `scripts/type-baseline.json` at `{}` (0 type errors) and 0 non-deprecation `luau-lsp` lints.
- **Auto-discovered `selfTest`s:** Define `function Module.selfTest()` on non-`init` modules under `Shared` (`SelfTests.run` and `scripts/run-tests.luau` auto-discover them — never register manually). Keep tests pure (injectable clock); don't stub DataModel/physics.
- **Rojo sync trap (exact order):** (1) Edit → (2) `start_stop_play(false)` → (3) verify Edit datamodel has change (`script_grep`/`.Source` with `datamodel_type: "Edit"`) → (4) `start_stop_play(true)`.
- **MCP VM is separate & caches `require`:** Verify via live instances, physics, attributes, and measured numbers (don't eyeball screenshots). See [docs/testing.md](docs/testing.md).

## Four World & Asset Kinds

1. **Code-built (`WorldBuilder`):** World coordinates in `Config`.
2. **Tracked models (`assets/models/` → `ReplicatedStorage.Models` in Run only):** Author as `.rbxmx` via Lune (`@lune/roblox`, `roblox.serializeModel`), never hand-edited XML or runtime `Instance.new`, with explicit `PrimaryPart` + pivot (`WorldPivot` & `WorldPivotData` written identically; offsets resolved on use via `pivot * offset`). `scripts/build-models.luau` enforces two groups: 24 Lune generator-owned (`scripts/models/*`, `make models` / `make models-check`) and 20 `BLENDER_OWNED` enemy rigs (never overwritten by Lune). Only use `.fbx` if explicitly requested.
3. **Studio-owned places (`places/{lobby,run}/`):** Studio is the authority (`make dev PLACE=…`, save, `make pull PLACE=…`). Never hand-edit `places/` (`make serve` never syncs them and `make pull` overwrites). `WorldBuilder` clones arenas from `Workspace.Maps` (moved to `ServerStorage` at boot) — edit the source map, never rebuilt clones.
4. **Blender kits (`blender/kits/<Kit>.blend` → `assets/kits/<Kit>/<Asset>.rbxmx` → `ReplicatedStorage.Kits`):** Blender owns geometry; Studio owns placement; `KitResolver` swaps stale copies on boot. Repeated props must be one kit asset (`scripts/kitify-maps.luau`). After Blender edits: `make kits-lint KIT=X` → `make kits KIT=X` → `make kits-check` (never hand-edit `assets/kits/`). `Place is not open` means open a place in Studio.

## Environments, Telemetry & Gotchas

- **Universes = environments** (`staging` → develop, `main` → production). Resolve via `shared/core/Environment` (`game.GameId` at runtime; unregistered defaults to production). Store universe-scoped IDs in `Config.ENV_IDS` (`Environment.id(key)`). Guard with `Environment.isProduction()`/`isStudio()`, not `RunService:IsStudio()`. CI stamps commit into `shared/core/Build`. Feature flags (`shared/core/Flags` + `FlagService`) publish as player attributes (priority: override > staff > rollout > default). See [docs/environments.md](docs/environments.md).
- **Telemetry:** Server ring buffer `server/features/telemetry/LogSink` (read with `make logs`). Route silent client failures through `client/core/Diagnostics.fault(area, code, detail, fields)` (curve-throttled kebab-case codes). See [docs/telemetry.md](docs/telemetry.md).
- **Key Roblox gotchas** (full list: [docs/roblox-gotchas.md](docs/roblox-gotchas.md)): `Destroying` doesn't fire on client for server-destroyed instances (use `AncestryChanged`/`IsDescendantOf(workspace)`); gate module teardown with a token; Models replicate before children (yield + monotonic stamp); Editable assets return `nil` on OOM (never allocate per respawn or cache failure); `Content` refs are strong.

## Docs, Build Parity & Agent Rules

- **Branch:** Work only on `develop`. Never commit/push/modify `main` unless explicitly asked.
- **Docs & comments:** Update `plans/gdd/` (player experience), `docs/` (subsystems + `docs/README.md`), and `Makefile` + `make.ps1` (keep targets/flags in step; shell-backed targets call the same script via Git Bash) in the same change. Comments explain *why* briefly and link `docs/`. Checkboxes: `[x]` = verified everywhere incl. Studio, `[~]` = offline `make check` only (state what remains), `[ ]` = not started. Run `doc-drift` skill after major refactors.
- **Tokensave:** Use `tokensave_*` MCP tools when `.tokensave/` exists.
- **Be honest about verification:** Run `make check` before claiming work is done; explicitly state anything requiring Studio verification.
