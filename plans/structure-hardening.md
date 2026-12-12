# The Complex — Structure Hardening Plan

Status: implemented on `refactor/structure-hardening` (rebased/merged onto `develop` at `7671823`); Studio checks outstanding (see [Status](#status))

The feature work is tracked in [`roadmap.md`](roadmap.md). This file tracks the structural debt a
repo scan found on `develop` at `265a5ef` (2026-11-28): things that are not features, that no
roadmap task covers, and that get more expensive with every Phase 3 task landed on top of them.

Written before the split into a Lobby place and a Run place ([`docs/places.md`](../docs/places.md)):
the modules it names `RunTeleport` and `ServerMode`, and the single-place hub mode they served, no
longer exist, and the work they describe is recorded here as it was.

Every number below was measured on that commit. Re-measure before starting a task — several of
them shrink as a side effect of an earlier one.

Out of scope, on purpose: the Run place publish pipeline, localization and analytics
(`RP-22`–`RP-24` in the roadmap), and a soft shutdown on publish (deferred).

## Order

The order is by what protects or shrinks the work after it, not by size.

| | Task | Size | Needs Studio |
|---|---|---|---|
| `SH-01` | CI on `develop`, globals gate in publish | Small | No |
| `SH-02` | Format gate | Small | No |
| `SH-03` | Type-error ratchet | Medium | No |
| `SH-04` | Remove the retired class system | Medium | Yes |
| `SH-05` | Names and homes: `RunDirector`, `Difficulty`, `Waves` | Small | Yes |
| `SH-06` | Attribute-name registry | Medium | Yes |
| `SH-07` | Real phases in the net contract | Medium | Yes |
| `SH-08` | Tests for decisions that live in server modules | Small | No |
| `SH-09` | Split the five largest modules | Large | Yes |
| `SH-10` | Model generator workflow | Small | No |
| `SH-11` | Doc drift and roadmap checkbox meaning | Small | No |
| `SH-12` | Reconcile the Maza and Doble hoja Blender scripts with the shipped rigs | Medium | Yes |
| `SH-13` | Long functions outside the split modules | Medium | Yes |

`SH-01`–`SH-03` go first because they are what catches a mistake in everything after them.
`SH-04`–`SH-07` go before `SH-09` because each one removes or rewrites lines inside the files
`SH-09` splits; doing the split first means moving code that is about to be deleted.

Conventions are the roadmap's: work on `develop`, `make check` before calling anything done, docs
in the same change, and `Makefile` and `make.ps1` edited together. Where a task says "Needs
Studio", `make check` passing is not the verification — follow the sync-trap order in `CLAUDE.md`.

## Status

The checkboxes use the roadmap's three states: `[x]` done and verified, `[~]` done and verified
offline (`make check`) but still needing a check this branch could not run — Studio, a live GitHub
Actions run, or a commit the developer makes — named in its **Result** note, `[ ]` not done.

| | State | | State |
|---|---|---|---|
| `SH-01` | `[~]` | `SH-07` | `[~]` |
| `SH-02` | `[~]` | `SH-08` | `[~]` |
| `SH-03` | `[x]` | `SH-09` | `[~]` |
| `SH-04` | `[~]` | `SH-10` | `[x]` |
| `SH-05` | `[~]` | `SH-11` | `[x]` |
| `SH-06` | `[~]` | `SH-12` | `[ ]` |
| | | `SH-13` | `[~]` |

**Roblox Studio was not reachable for this whole branch** — its MCP server failed to connect — so
nothing here has been run in Studio. Every `[~]` task needs the Studio checks its own **Result**
note lists before it becomes `[x]`. Doing them in one session is cheaper: a run through Floor 1
and a boss fight covers most of `SH-04`–`SH-09`.

Follow-ups, none of them started:

1. **`SH-02`:** commit the StyLua reformat on its own, then add that commit's SHA to
   `.git-blame-ignore-revs`.
2. **`SH-04`:** decide whether `WeaponGreatsword` stays. Nothing in `src/` references it; only
   `scripts/models/weapons.luau` still generates it.
3. **`SH-07`:** cancel a held guard and a heavy charge when the run pauses, then declare `fighting`
   on `Block`, `HeavyCharge` and `HeavyAttack` and drop their handlers' pause check.
4. **`SH-09`:** the server Heartbeat with 25 enemies has not been measured against `VS-23`. The
   37 functions still over 100 lines are now their own task, `SH-13`.
5. **`SH-11`:** code-side drift for the developer to decide: `Config.WAVES` and
   `Config.ROOM_RESTART_SECONDS` are read by nothing since the run replaced the single test room,
   (the stale `Config.WAVES` mention in the `Waves.luau` header has been fixed).
6. **`SH-08`:** the Studio walker (`shared/core/SelfTests`) and the offline runner select the same 38
   modules today (including `Facing` and `GothicRig`), but by different rules, so they can diverge: a `selfTest` in an `init.luau` runs
   in Studio only (the runner skips `init` files); one in a part of a core folder module such as
   `Config/Combat.luau` runs offline only; one written `X.selfTest = …` inside a core folder is
   missed offline. Worth a check that asserts the two sets are equal.
7. **Found, not caused by this branch:** the HUD's dash cooldown ring
   (`CombatHud/Clock.luau`) uses `max(DASH_COOLDOWN × cdMult, 0.35)` with no Swift Dash factor,
   while the real cooldown floor is `Config.DASH_MIN_COOLDOWN` (0.28) and does apply Swift Dash, so
   with those upgrades the ring fills slower than the cooldown. The pre-refactor file did the same.

---

## SH-01 · CI on `develop`, and the globals gate in publish

- [~] **Problem.** `.github/workflows/ci.yml` runs on pull requests and on pushes to `main` and
  `staging`. Day-to-day work is pushed straight to `develop` (6 merge commits in 54), so most
  commits are checked by nothing until they are merged up. Separately, `publish.yml` runs
  `lune run scripts/run-tests.luau` but not `make globals` — the one gate `CLAUDE.md` singles out
  as catching a require that takes a whole realm's bootstrap down. A `workflow_dispatch` publish,
  or a direct push to `staging`, ships without it.
- **Fix.**
  1. Add `develop` to `on.push.branches` in `ci.yml`. The concurrency group is already keyed by
     ref, so it cannot cancel a `main` or `staging` run.
  2. In `publish.yml`, after "Run tests" and before "Sync assets", add the same
     `make lsp-defs && make globals` step `ci.yml` has. It must stay ahead of anything with a side
     effect, for the reason the comment on "Run tests" already gives.
- **Done when.** A push to `develop` starts a CI run; a branch with a deliberately unbound global
  fails the publish job before the asset sync.
- **Result.** `ci.yml` now runs on pushes to `develop` as well as `main`, `staging` and pull
  requests; `publish.yml` runs `make lsp-defs` + `make globals` after "Run tests" and before "Sync
  assets". CI also gained steps for formatting, `make models-check` and `make types` (from `SH-02`,
  `SH-10` and `SH-03`). The live half of **Done when** (a push to `develop` starts a run) can only
  be seen once this branch reaches `develop`; it needs GitHub, not Studio.


## SH-02 · Format gate

- [~] **Problem.** `stylua --check src scripts` reports 49 files it would reformat. `stylua.toml`
  and the pinned StyLua exist and `make style-check` exists, but nothing runs it, so every diff
  mixes the author's change with whatever their editor reformatted.
- **Fix.**
  1. Run `make style` and commit the result **alone** — no other change in that commit.
  2. Add a `.git-blame-ignore-revs` file listing that commit, and mention
     `git config blame.ignoreRevsFile .git-blame-ignore-revs` in `CONTRIBUTING.md`.
  3. Add `style-check` to the `check` target in `Makefile` and in `make.ps1`, and a step in
     `ci.yml`.
- **Watch for.** Land it when no long-lived branch is open (`refactor/data-driven-enemy-attacks`
  exists locally) — a mass reformat conflicts with everything in flight. Do it before `SH-09` so
  the split diffs are moves and nothing else.
- **Done when.** `make check` fails on an unformatted file on both Linux and Windows.
- **Result.** `make style` was applied to `src/` and `scripts/`: 49 files, formatting only.
  `style-check` is in `check` in both build files and is a CI step. `.git-blame-ignore-revs` exists
  and `CONTRIBUTING.md` explains `git config blame.ignoreRevsFile`. Deviation: the file has no SHA
  yet, because the reformat has not been committed. It must go in as a commit of its own, and its
  SHA is added afterwards.


## SH-03 · Type-error ratchet

- [x] **Problem.** `luau-lsp analyze` reports 268 type errors (plus 3 `DeprecatedApi` and 2
  `ImplicitReturn` lints). `make analyze` is deliberately outside `make check` because it cannot
  reach zero, so nothing stops the count rising. Only 35 of ~120 source files are `--!strict`. The
  errors are concentrated:

  | File | Errors |
  |---|---|
  | `shared/features/combat/CombatAnim.luau` | 70 |
  | `shared/features/enemies/Brain.luau` | 57 |
  | `shared/features/upgrades/UpgradePool.luau` | 48 |
  | `client/features/debug/HitboxVisualizer.luau` | 24 |
  | `shared/features/enemies/Difficulty.luau` | 21 |
  | 15 other files | 48 |

  Much of the output is one message repeated ("Not all union options are compatible", against a
  14-way string union), which suggests a handful of annotations rather than 268 separate defects.
- **Fix.**
  1. Add `scripts/check-types.luau` (Lune): run the same `luau-lsp analyze` command as
     `make analyze`, count `TypeError` per file, and compare against a committed baseline
     (`scripts/type-baseline.json`). Fail when any file exceeds its baseline or a file absent from
     the baseline has an error; print a reminder when a file is now below its baseline so the
     number gets lowered.
  2. Add a `types` target that calls it, in both build files, and add it to `check` and to CI. One
     implementation, called by `Makefile`, `make.ps1` and CI alike.
  3. Burn down the five files in the table, lowering the baseline in the same commit as each fix.
     Mark a file `--!strict` once it reaches zero so it cannot regress silently.
- **Watch for.** The counts depend on the pinned `luau-lsp` (1.69.0 in `rokit.toml`). A toolchain
  bump re-baselines in the same commit, with the diff of the baseline as the review.
- **Done when.** A change that adds a type error to any file fails `make check`, and the five
  files in the table are at zero.
- **Result.** `scripts/check-types.luau` + `scripts/type-baseline.json`, wired as `make types`
  into `check`, `make.ps1` and CI. `--update` only ever lowers the baseline; `--rebaseline` is for a
  `luau-lsp` bump. Deviation: the ratchet counts **distinct error sites** (line, column, message),
  not output lines, because `luau-lsp` repeats each error a filesystem-order-dependent number of
  times (268 / 241 / 200 for the same code). All 12 remaining baseline files, plus `GothicRig`,
  all 12 Gothic clip files, `Tonemapper`, and `client/core/Vfx`, are now at **0** errors; the
  baseline is `{}` (`0` distinct errors across all of `src/`).


## SH-04 · Remove the retired class system

- [~] **Problem.** `VS-01` retired the three test classes, but only the entry point was removed:
  - `server/features/classes/ClassService.luau` is required by nothing. It was the only writer of
    the `Class` attribute, so that attribute is never set.
  - Three modules still read it and branch on the answer, which is now always "no class":
    `CombatService.classIdOf` (line 182), `CombatInput.classId` (line 381), and
    `PlayerAnimator` (line 249).
  - `CombatService.applyClass` has no caller. `supportTick` (the Support regen aura) can never
    match a player. The per-class heavy-attack VFX in `Effects.luau` (`tankHeavyVfx`,
    `dpsHeavyVfx`, `supportHeavyVfx`) are selected by class id.
  - Names describe a system that is gone: `CombatInput.isChoosingClass` is the run-state input
    gate; `client/features/classes/ui/ClassSelect` is the difficulty and start-run screen;
    `Config/Classes.luau` and `shared/features/classes/Classes.luau` are the ability catalogue and
    its maths; a comment in `EnemyService` (line 232) attributes the pause to `ClassService`.
  - `docs/classes.md` still lists `ClassService` and a `ChooseClass` remote that is not in the
    contract.
- **Fix.**
  1. Delete `ClassService.luau`.
  2. For every `Classes.*` call that takes a class id (`get`, `isRanged`, `abilityAt`,
     `hasAbility`, `incomingMultiplier`, `outgoingMultiplier`), work out what it returns for `nil`
     and replace the call with that constant — or keep the function if upgrades now feed it. Do
     this call by call; several of these multipliers may have been re-used for upgrade synergies
     and must not be removed on the assumption that they were not.
  3. Delete `applyClass`, `supportTick`, the three class readers, and whichever of
     `Config.CLASSES`, `CLASS_ORDER`, `TANK_*`, `DPS_*`, `SUPPORT_*` and `STAFF_*` step 2 leaves
     unreferenced. Check whether `WeaponDagger`, `WeaponStaff`, `WeaponShield` and
     `WeaponSpikedMace` are still equipped by anything before removing the models.
  4. Rename what is left for what it is: `Config/Classes` → `Config/Abilities`,
     `features/classes/Classes` → `features/abilities/Abilities`, `ClassSelect` → a start screen
     under `client/features/run/ui/`, `isChoosingClass` → an input-gate name,
     `docs/classes.md` → `docs/abilities.md` (and its row in `docs/README.md`).
- **Watch for.** `CombatService.startSupportTick` is not only the support aura — it is also the
  call that connects `stepCombat` to `Heartbeat`. Deleting it as dead class code stops the whole
  server combat tick. Keep the `Heartbeat` connection, drop the one-second loop, and rename the
  function (and its line in `Bootstrap.server.luau`).
- **Done when.** Nothing reads or writes a `Class` attribute; `make check` passes; a Studio run
  through Floor 1 shows the same combat numbers as before (the heavy attack, block pose and
  walk speed all pass through code this task touches).
- **Result.** `ClassService` is deleted, and so are the `Class` attribute readers,
  `applyClass`, `supportTick`, the per-class heavy VFX and the staff-only player-bolt system.
  `startSupportTick` became `startCombatTick` and keeps the `Heartbeat` combat step. Renames:
  `Config/Classes` → `Config/Abilities`; `features/classes/Classes` → `shared/features/combat/
  Abilities` (via `features/abilities` first, then moved by `SH-05`); `ClassSelect` →
  `client/features/run/ui/StartScreen`; `isChoosingClass` → `isInputGated`; `docs/classes.md` →
  `docs/abilities.md`. The four class weapon models are gone (29 models now). Open question:
  `WeaponGreatsword` is unreferenced too and was kept.
  **Studio:** a run through Floor 1 showing the heavy attack, block pose and walk speed unchanged.


## SH-05 · Names and homes: `RunDirector`, `Difficulty`, `Waves`

- [~] **Problem.**
  - `server/features/run/RunService.luau` has the name of the engine service. The server bootstrap
    already imports it as `RunDirector`, and `RunTeleport` imports the real one as
    `RunServiceEngine` to tell them apart.
  - `shared/features/enemies/Difficulty` is required by path from four other features (party,
    run, the start screen, the combat HUD), including the shared `PartyRules`. They only use the
    tier lookup (`isValid`, `get`); the scaling functions (`scaleCount`, `scaleWave`,
    `scaleResolvedSpec`) are used inside `enemies` alone.
  - `shared/features/enemies/Waves` is two modules in one file. `expand` and `spawnPoint` are
    about waves. `clamp`, `avoidObstacles`, `hitsObstacle` and the `Obstacle` type are arena
    geometry, used by combat on both realms, by drops, and by debug.

  The repo's own rule is that a feature does not require another feature by path, and that
  `core/` is what more than one feature uses.
- **Fix.**
  1. Rename the module and its table to `RunDirector`; rename the `runService` dependency key in
     `DebugService.start`; drop both aliases; update `docs/run.md` and any doc path.
  2. Split `Difficulty`: the tier lookup (`isValid`, `get`) moves to
     `shared/core/Difficulty.luau` (the `core` test suite discovers a `selfTest` there on its
     own); the three scaling functions and the co-op multipliers only they use stay in `enemies`.
  3. Move the geometry half of `Waves` to `shared/core/Arena.luau` with its share of the
     `selfTest`; `Waves` keeps `expand` and `spawnPoint`.
- **Watch for.** A renamed file is a renamed instance under Rojo. Confirm the Edit datamodel has
  the new names before pressing Play, or the old module is what runs.
- **Done when.** No file under `features/` requires another feature's shared module by path
  (`grep` for `features.` in requires, per feature); `make check` passes; one Studio run starts.
- **Result.** `RunDirector`, `shared/core/Difficulty` + `enemies/DifficultyScaling`, and
  `shared/core/Arena` as planned. Beyond the plan, every other cross-feature require was resolved:
  `Abilities` moved into combat; the level and crit multipliers moved from `UpgradePool` into
  `combat/Abilities`; the drop buff maths became `combat/DropBuffs`, with the `DropKind` type in
  `Config`; `FloorGenerator.capWave` became `Waves.capWave`; `Melee.inArc` and `Waves.spawnPoint`
  reach `EnemyService` through `start`. The one remaining cross-feature require, a documented
  exception, is the debug hitbox overlay's read-only use of `enemies/EnemySpecs`.
  **Studio:** confirm the Edit datamodel has the renamed modules, then start one run.


## SH-06 · Attribute-name registry

- [~] **Problem.** Replicated state is the preferred channel here, and it is addressed entirely by
  string literal: 129 distinct names passed to `SetAttribute` and 104 to
  `GetAttribute` / `useAttribute` / `GetAttributeChangedSignal`, spread across players
  (~170 write sites), enemy models (~60) and `workspace.World` (~70). Nothing ties the server's
  spelling to the client's, and a mismatch is a silent `nil`, not an error. 26 names are written
  and never read back as a literal (`BossHealth`, `RunElapsed`, `WaveCount`, `SpinReadyAt`, …);
  some are read through `Config` (`ability.readyAttribute`) or a `useAttributes` list, and the
  rest are replication nobody consumes.
- **Fix.**
  1. Add `shared/core/Attr.luau`: plain name constants grouped by holder (`Attr.World.RunState`,
     `Attr.Player.Downed`, `Attr.Enemy.Phase`), no services. Give each group a metatable whose
     `__index` errors on an unknown key, so a misspelt constant fails loudly on first use instead
     of yielding `nil`.
  2. Add an `attributes` suite to `scripts/run-tests.luau` that scans `src/` for a string literal
     in those four calls. From day one it fails on a literal that is not in the registry (which
     catches typos immediately); once migration is finished, tighten it to fail on any literal.
     Have the suite also check that every attribute name stored in `Config` is in the registry.
  3. Migrate by holder, smallest and most shared first: `World`, then `Player`, then enemy models.
  4. Audit the 26 write-only names and delete the writes nobody reads.
  5. Point at the registry from the "prefer replicated state" section of
     `docs/net-contract.md`.
- **Done when.** The suite passes in its strict form; a misspelt attribute name cannot build.
- **Result.** `shared/core/Attr.luau` holds 143 names in 10 groups (including `BoneScale` and
  `SkinnedRig` from `develop`), with a strict `__index` and
  `abilitySlot` / `abilityLevel` helpers. The `attributes` suite runs in its strict form from the
  start: no literal names in `src/`, every `Attr.X.Y` checked statically against the registry, and
  the attribute names stored in `Config` checked too. Six write-only attributes were deleted
  (`AttackId`, `DropKind`, `FloorName`, `HubMaxPlayers`, `ReviveHelpers`, `Role`); the other 17 the
  scan flagged were kept because something reads them.
  **Studio:** Hub, a run with a boss and a revive, watching for a strict-`__index` error or a HUD
  value that stays empty.


## SH-07 · Real phases in the net contract

- [~] **Problem.** `Contract.luau` supports `role` and `phase`, and `Dispatcher` enforces them —
  against a `Round` object the bootstrap stubs to "no role, always playing, always in round". No
  contract entry uses either field. The phases this game does have are enforced by hand inside
  the handlers, about 34 checks across `CombatService`, `RunService`, `PartyService` and
  `ReviveService`: Hub or Run (`isHubMode`), paused or fighting (`isPaused`), and per player
  `Downed`. `RP-14` (the exploit audit) will have to find and read every one of them.
- **Fix.**
  1. Replace the `Round` dependency with a table of named predicates,
     `phases: { [string]: (Player) -> boolean }`, injected from the bootstrap: for example `hub`,
     `run`, `fighting`, `standing`. `Dispatcher.connect` errors on a contract entry naming a phase
     that was not injected — the same "it does not start" property the contract already has for a
     missing entry.
  2. Let `phase` be one name or a list. Declare each remote's phases in `Contract.luau`: the party
     remotes are `hub`; the combat remotes are `fighting` and `standing`; `RetryRun` and
     `ReturnToHub` are `run`.
  3. Remove the duplicated checks from the handlers. Keep what is a game rule rather than a phase
     — cooldowns, `Grabbed`, `Blocking`, stun, charge state — because that is still the handler's
     (`docs/net-contract.md`: `args` is shape, meaning is the handler's).
  4. Remove `role`, which nothing uses. Record the phase name in the Telemetry rejection.
  5. Update the field table in `docs/net-contract.md` and the contract summary in `CLAUDE.md`.
- **Watch for.** Writing the table down will show where handlers disagree today. One example:
  `CombatService.heavyAttack` (line 1277) checks paused, `Grabbed`, `Blocking` and stun but not
  `Downed`, unlike the other combat handlers — it appears to rely on `heavyCharge` having refused
  first. Decide each such case on purpose; declaring `standing` for it changes behaviour.
- **Done when.** Every remote's phase is readable from `Contract.luau` alone; firing a combat
  remote in the Hub, and a party remote in a Run, are both refused and counted by Telemetry in
  Studio; a full run still plays.
- **Result.** The phases `hub`, `run`, `fighting` and `standing` are predicates injected from the
  bootstrap. `Contract.PHASES`, `Contract.remotes` and `Contract.selfTest` (run by the `core`
  suite) declare them, and the Dispatcher refuses a mismatch at start-up. `role` is gone; phase
  refusals are counted by Telemetry. One small behaviour change: because the three declare
  `standing`, a Downed player's *release* (`Block(false)`, `HeavyCharge(false)`) is now refused
  before the handler, where `Block(false)` used to still set `BlockReadyAt`. `onPlayerDowned`
  already clears the guard and the charge, so nothing a player sees should differ.
  Deviation: `Block`, `HeavyCharge` and `HeavyAttack` declare `standing` but not `fighting`, and
  keep a pause check in the handler for the *press* only. The release has to get through a pause,
  because nothing cancels a guard or a charge when a run pauses. Follow-up: cancel both on pause,
  then declare `fighting` on all three.
  **Studio:** a combat remote fired in the Hub and a party remote fired in a run are both refused
  and counted; a full run still plays.


## SH-08 · Tests for decisions that live in server modules

- [~] **Problem.** `scripts/run-tests.luau` discovers a `selfTest` under `shared/features/`, at
  the top of `shared/core/`, in `ScreenMetrics`, and in client stores. Nothing under `src/server/`
  is loaded by any suite, so a pure decision written inside a server module is untested however
  simple it is. Confirmed cases:
  - `RunTeleport.resolveServerMode(placeId, privateServerId, hubPlaceId, runPlaceId, isStudio)` —
    pure, five inputs, decides whether a published server is the Hub or a Run. `RP-18` and `RP-22`
    change exactly the inputs it branches on.
  - `RateLimiter.allow` — pure apart from `os.clock()`, and the defence every remote depends on.

  Related: `Bootstrap.server.luau` lists 19 `selfTest` calls by hand while the runner discovers 22
  modules (`CombatState`, `SpatialGrid` and `Hitbox` are missing from the list), so the Studio
  start-up check has already drifted from `make test`.
- **Fix.**
  1. Move `resolveServerMode` to a shared module with a `selfTest` (for example
     `shared/features/hub/ServerMode.luau`), covering: the Run place, a reserved server with no
     ids registered, the Hub place, Studio with and without `STUDIO_START_IN_HUB`, and an
     unregistered universe. The walker picks it up with no registration.
  2. Give `RateLimiter.allow` an injectable clock and a `selfTest`, and add a `server-core` suite
     that loads `src/server/core/Net/` under the sandbox — or move the counting rule to
     `shared/core/Net/` and leave the per-player table on the server.
  3. Read the remaining server modules for the same shape — a function whose result depends only
     on its arguments. Likely places: the field-by-field validation in `LogSink.onClientReport`,
     offer-id and slot validation in `UpgradeService`, and launch eligibility in `PartyService`.
     Extract what qualifies; leave what needs a DataModel.
  4. Replace the hand-written `selfTest` list in the bootstrap with one call that walks
     `Shared.features` for modules carrying a `selfTest`, so the two lists cannot diverge.
  5. Note the new suite and the rule in `docs/testing.md`.
- **Done when.** `make test` exercises `resolveServerMode` and the rate limiter; the bootstrap
  names no shared module for the sake of its `selfTest`.
- **Result.** New `shared/features/hub/ServerMode` (with `selfTest`); `LogSink`'s client report
  validation moved to `shared/features/telemetry/ClientReport` (with `selfTest`); `RateLimiter` has
  an injectable clock and a `selfTest`, run by a new `server-core` suite. `shared/core/SelfTests`
  replaces the bootstrap's hand list (19 calls at `265a5ef`) by walking `Shared` the way the
  offline runner does: 38 modules carry a `selfTest` today (including `Facing` and `GothicRig`),
  and the `core` suite guards its skip
  list. Found on the way and fixed: `RunTeleport` passed its fields table as `LogSink.record`'s
  `detail`. `UpgradeService` and `PartyService` were read and left, because their rules already
  live in `UpgradePool` and `PartyRules`.
  **Studio:** the server starts and `SelfTests.run` completes.


## SH-09 · Split the five largest modules

- [~] **Problem.** Five files hold about 12,100 of the ~47,500 lines in `src/` and `scripts/`:

  | File | Lines | Functions | Module-level locals |
  |---|---|---|---|
  | `server/features/enemies/EnemyService.luau` | 3,601 | 85 | 50 |
  | `client/features/enemies/EnemyAnimator.luau` | 2,325 | 40 | 21 |
  | `client/features/combat/CombatInput.luau` | 2,309 | 75 | 61 |
  | `server/features/combat/CombatService.luau` | 2,062 | 79 | 31 |
  | `client/features/combat/Effects.luau` | 1,836 | 41 | 23 |

  Individual functions run long too: `EnemyService.spawn` is 199 lines and `step` 159;
  `CombatInput.stepCombatFrame` is 171; `EnemyAnimator.updateVoltaicArcs` is 172. `EnemyAnimator`
  and `Effects` each carry roughly 350 inline numeric literals. Phase 3 wires progression into
  `CombatService` and `EnemyService` (`RP-06`), which is the wrong moment for them to be this size.

  The earlier decomposition commits (`4852c83`, `668103a`) reorganised these files internally.
  This task moves code out of them.
- **Seams**, from the current function layout. A submodule lives in the same feature folder, so
  requiring it by path is allowed.

  | From | Extract | What moves |
  |---|---|---|
  | `EnemyService` | `EnemyProjectiles` | `fire`, reflection and parry, `finishProjectile`, `stepProjectiles` |
  | | `EnemyHazards` | shock rings, mortar launch and ground zones, contact damage |
  | | `EnemyGrab` | `releaseGrab`, `stepHeldGrab`, `latchGrab`, `tryGrabCatch`, `onGrabEscape` |
  | | `EnemyActions` | `onPhaseChanged` and the `ACTION_HANDLERS` table (lines 1373–2105, the largest single block), axe throw and retrieve |
  | | `EnemyMotion` | the per-state steppers (`stepHitstun` … `stepAxeRetrieve`), steering, `stepMovement` |
  | | `EnemyBoss` | `syncBossHud`, `clearBossEffects`, `tryTriggerPhaseShift` |
  | | `EnemyDebug` | the `debug*` functions |
  | `CombatService` | `CombatModifiers` | the upgrade-modifier readers (lines 187–267) — pure, so a shared module with a `selfTest` |
  | | `CombatDefense` | `hurt`, `stun`, `canGrab`, `setGrabbed`, `block` |
  | | `CombatAbilities` | `useAbility` and the ability implementations (lines 1673–1853) |
  | | `CombatDebug` | the `debug*` functions |
  | `CombatInput` | `CombatMotion` | wall casts, lunge/step/dash velocity handling, `stepWallGuard` |
  | | `Targeting` | `enemyTargets`, `selectTarget` — a candidate pure rule with a `selfTest` |
  | | `AbilityInput` | ability casting and slot selection |
  | | `InputBindings` | `bindInputs`, `bindStatusListeners`, double-jump setup |
  | `EnemyAnimator` | `EnemyVfx` | the one-shot spawners (explosion, toxic splash, phantom slash, slam shockwave, beam blast, death collapse) |
  | | `EnemyTelegraphs` | the per-frame telegraph updaters (lines 1368–1917) |
  | `Effects` | `AbilityVfx` | the per-ability effects (lines 1295–1705) |
  | | `client/core/Vfx` | the part and ring primitives — `Effects` and `EnemyAnimator` each have their own (`smoothPart`/`smoothHollowRing`, `makeVfxPart`/`spawnSmoothShockRing`), and two features using one is what `core/` is for |

- **How.**
  1. The obstacle is shared module-level state, not line count. For each file, first gather the
     locals several groups touch into one context table the main module owns and hands to each
     submodule's `init`. That commit changes no behaviour and is the hard part; the moves after it
     are mechanical.
  2. Extract leaf-first — projectiles, hazards and VFX spawners have the narrowest interfaces.
  3. One extraction per commit, and a move is only a move: no logic change, no rename, no
     retuning in the same commit.
  4. As each block moves, lift its literals: a number that must agree with gameplay (a radius, a
     duration that mirrors a server timing) goes to `Config`; a purely cosmetic one becomes a
     named constant at the top of the new module.
  5. Keep hot loops reading locals. A per-frame stepper that now indexes a context table on every
     enemy is slower than what it replaced.
- **Watch for.** None of this is verifiable offline. Each extraction needs a Studio run, and the
  module-state gotcha in `CLAUDE.md` applies directly: teardown tokens and `start` resets must
  keep working when the state they guard has moved to another file.
- **Done when.** No file in `src/` is over ~1,000 lines and no function over ~100; `make check`
  passes; a Studio run through Floor 1 and a boss fight shows the same behaviour; server
  Heartbeat with 25 enemies is no worse than the `VS-23` measurement (16.7 ms average); and
  `docs/combat.md` names the new modules.
- **Result.** `client/core/Vfx` was extracted. `EnemyService`, `CombatService`, `CombatInput`,
  `Effects`, `EnemyAnimator` and `CombatHud` are now folder modules (`init.luau` plus parts sharing
  a context table), and `Brain` is split into sibling `Brain*.luau` files. `CombatHud` and `Brain`
  were added to the plan because they were also over 1,000 lines. New pure modules with
  `selfTest`s: `combat/CombatModifiers` and `combat/Targeting`. About 40 gameplay numbers moved
  into `Config/Enemies` and `Config/Combat` with unchanged values; cosmetic numbers became named
  constants. `Brain` was checked against the original over about 513k randomised calls, and all
  140 of its assertions were kept. No file in `src/` is over about 1,000 lines (`HubPartyUi`,
  1,062, is the largest).
  "No function over ~100 lines" is met inside the split modules except for three, and the rest of
  `src/` moved to `SH-13`. Measured from each `function` to its matching `end`, 37 remain overall.
  Inside the split modules: the `CombatHud` root component (152, hook-bound),
  `CombatMotion.startTrackedLunge` (110) and `MeleeInput.releaseHeavyAttack` (101). The rest are
  outside `SH-09`'s seams:
  - React components: `DevPanelApp` (231); the debug tabs `OverlaysTab` (205), `EnemiesTab` (183),
    `BuildTab` (182), `RunTab` (142) and `CheatsTab` (107); `DebugMetrics` (156); `UpgradeChoice`
    (197); `WipeReviveModal` (187); `RunResult` (181); `Widgets.Actuator` (176); `HubPartyUi`'s
    `SquadPanel` (173), root (116) and `HubRosterRow` (110); `StartScreen`'s root (147).
  - `selfTest` bodies: `Melee` (293), `EnemySpecs` (158), `CombatState` (150), `UpgradePool`
    (148), `CombatAnim` (143), `EnemyAnim` (138), `Defense` (129), `Flags` (124), `UpgradeStore`
    (118), `Tactics` (104).
  - Other: `HitboxVisualizer.stepDynamic` (182), `DebugService.start` (169),
    `EnemySpecs.resolveRaw` (156), `DebugCommands.validate` (146), `UpgradePool.applyPick` (116),
    `EnemyAnim.walkPose` (104).

  **Studio:** a run through Floor 1 and a boss fight behaving as before, and server Heartbeat with
  25 enemies against `VS-23`'s 16.7 ms average.


## SH-10 · Model generator workflow

- [x] **Problem.** All 33 `.rbxmx` files under `assets/models/` come from three Lune scripts
  (`generate-models`, `generate-arena`, `generate-hub`), but the only way to learn how to run them
  is a sentence in `docs/combat.md`: there is no make target, and nothing checks that a tracked
  model still matches its generator. `generate-models.luau` is 3,863 lines covering every enemy,
  boss, weapon and drop. The output directory is a hard-coded relative path, so a script only
  works from the repo root.

  Measured on this commit: running the three generators twice into a scratch directory produced
  byte-identical output both times, and all 33 files matched the tracked ones. The generators are
  deterministic and currently in sync — which is what makes a drift gate cheap.
- **Fix.**
  1. Give each generator an `--out <dir>` argument, defaulting to `assets/models`.
  2. Add `models` (run the three generators) and `models-check` (generate into a temporary
     directory, diff against `assets/models/`, fail on any difference or any tracked model no
     generator produced) to `Makefile` and `make.ps1`; add `models-check` to `check` and CI.
  3. Split `generate-models.luau` into one file per model family under `scripts/models/`, with
     the shared rig, joint and pivot helpers in `scripts/lib/`. `models-check` proves the split
     changed no output.
  4. Document in `docs/testing.md` or `assets/README.md` that these models are generator-owned:
     an edit made in Studio is overwritten by the next `make models`, the same rule `CLAUDE.md`
     already states for anything `WorldBuilder` rebuilds.
- **Done when.** Editing a generator without regenerating fails `make check`, and so does editing
  a generated `.rbxmx` by hand.
- **Result.** All three generators take `--out`. `scripts/build-models.luau` backs `make models`
  and `make models-check`, which is in `check` and CI. `generate-models.luau` is split into
  `scripts/models/*` (one file per model family) plus `scripts/lib/model-parts` and
  `scripts/lib/model-output`. After merging `develop`'s Gothic skinned rigs (`7671823`), the 12
  Blender-authored enemy rigs are declared as `BLENDER_OWNED` in `scripts/build-models.luau` and no
  longer written by `generate-models.luau`; `make models-check` proves all 17 Lune-generated models
  match byte-for-byte, all 12 Blender-authored rigs are present and untouched, and no unlisted
  `.rbxmx` sits in `assets/models/`. `assets/README.md` documents both ownership tables.


## SH-11 · Doc drift and roadmap checkbox meaning

- [x] **Problem.**
  - `README.md` "Current state" still describes Phase 1: four archetypes, one floor, Boss Oh, and
    "only `bgm-complex.ogg` is uploaded" — while the roadmap records all 20 `.ogg` files uploaded
    (`VS-07`) and Phase 2 implemented.
  - `plans/gdd/scope.md` lists the "Run en solitario" milestone as pending the `HS-21` balance
    pass, which the roadmap has ticked.
  - `docs/classes.md` is covered by `SH-04`.
  - In the roadmap, seven rows between `HS-22` and `HS-30` (`HS-22`, `23`, `25`, `26`, `27`, `29`,
    `30`) are ticked `[x]` while their own notes end "Studio check pending" or "multi-client
    Studio check pending". A ticked box therefore means "implemented" in some rows and
    "implemented and verified" in others, and the only open item carrying all of that
    verification is `HS-32`.
- **Fix.**
  1. Rewrite the README's current-state section from the roadmap, and keep it short enough to
     stay true: a one-paragraph summary and a link, not a second copy of the feature list.
  2. Bring `scope.md`'s milestone table in line.
  3. Give the roadmap a third state for "implemented, not yet verified in Studio" (for example
     `[~]`), define the three states once under "Team Conventions", and re-mark those seven rows.
  4. Run the `doc-drift` skill and fix what it reports. `RP-17` repeats this before release; the
     point of doing it now is that agents read these files before every task.
- **Done when.** `doc-drift` reports nothing; no ticked roadmap row contains the word "pending".
- **Result.** The README's current state is a short summary of the roadmap plus links. `scope.md`'s
  milestones match the roadmap, and the retired classes are recorded as retired in `VS-01`. The
  roadmap defines `[x]` / `[~]` / `[ ]` under Team Conventions. `HS-22`, `HS-23`, `HS-25`,
  `HS-26`, `HS-27`, `HS-29` and `HS-30` are now `[~]`. `VS-09` and `HS-32` stay `[ ]`, because
  their work *is* the outstanding Studio check. The `doc-drift` checks were run by hand: every
  relative link resolves, `docs/README.md` lists every doc, and the stale names in `docs/` and
  `plans/gdd/` are fixed.
  Left for the developer: the code-side items in [Status](#status) item 5. Also, `HS-31` is `[x]`
  with no note recording its 2–4 player Studio check; nothing says it is pending, so it was not
  re-marked. Three ticked rows (`VS-16`, `VS-17`, `HS-13`) contain "pending", but in the sense of
  queued upgrade choices, not a pending check.

## SH-12 · Reconcile the Maza and Doble hoja Blender scripts with the shipped rigs

- [ ] **Problem.** Found at `c0ef3a5` (2026-11-29) while opening the melee weapons' carry arm. The
  Gothic skinned rigs are generated from `blender/animations/build_gothic_*.py`, but two of them no
  longer rebuild into what the game ships:
  - **Maza.** `build_gothic_mace.py` builds a mesh with 56 fewer `Mace` vertices (2,222 against
    2,278) and a skeleton 0.39 studs lower than `EnemyMeleeMace.rbxmx` and the local
    `EnemyGothicMace_Detailed.blend` (the in-game mesh is 7.258 tall, the rebuild 6.868).
  - **Doble hoja.** `build_gothic_dual.py` rebuilds the same mesh, but its `Tornado_Spin` differs
    from the shipped `DualClips` by up to 22° on `Root`, the thighs and `Cloak_Tail` — most likely
    from the `gothic_rig_lib` changes in `4c6dbea`, which landed after that clip was exported.

  `28cfe6c`'s clips were taken from rebuilds with only the arm and weapon bones changed (checked
  clip by clip) and the shipped `Tornado_Spin` was kept, so the game is consistent. But the next
  person to rebuild either rig and re-import its `.glb` silently changes the model or the spin.
  `docs/combat.md` ("Weapon clearance") records it meanwhile.
- **Fix.**
  1. Decide which side is right for each: the shipped Maza mesh or the script's (the commit
     `bd54640` says the mace was lowered so the boots rest on the floor — check which one does);
     the shipped spin or the rebuilt one (render both).
  2. Make the script reproduce the chosen one, or re-import the rebuilt `.glb` through the import
     procedure in `docs/combat.md` and re-export every clip.
  3. Re-run `probe_weapon_clearance.py` and `export_gothic_clips.py`; the clip diff must show only
     what step 1 decided.
- **Done when.** Rebuilding both rigs from their scripts gives the shipped rest hash and clips that
  `export_gothic_clips.py` reproduces byte for byte, and the note in `docs/combat.md` is removed.

## SH-13 · Long functions outside the split modules

- [~] **Problem.** `SH-09` met its size targets inside the modules it split, but 37 functions in
  `src/` are still over 100 lines, measured from each `function` to its matching `end`; they are
  listed in `SH-09`'s **Result**. Most are React screens (the debug panel and its tabs,
  `UpgradeChoice`, `WipeReviveModal`, `RunResult`, `StartScreen`, `HubPartyUi`, `Widgets.Actuator`)
  and `selfTest` bodies; the rest are `HitboxVisualizer.stepDynamic`, `DebugService.start`,
  `EnemySpecs.resolveRaw`, `DebugCommands.validate`, `UpgradePool.applyPick` and
  `EnemyAnim.walkPose`. `HubPartyUi.luau` is also just over 1,000 lines (1,062).
- **Fix.**
  1. React screens: move whole child components into their own modules, the way `CombatHud/` is
     laid out (see `docs/ui-architecture.md`). Never split one component's hooks across files.
  2. `selfTest` bodies: split by topic into helper functions next to the code each part tests,
     the way `Brain*` did; keep every assertion.
  3. The rest: extract named steps, keeping call order.
- **Watch for.** A root component that owns many hooks can legitimately stay over 100 lines;
  say so rather than splitting its hooks.
- **Done when.** No function in `src/` is over ~100 lines except a hook-bound root component, each
  named in this section with its reason; `make check` passes; the screens touched still render and
  survive a respawn in Studio.
- **Result.** `HubPartyUi.luau` (1,062 lines) is now a 5-file folder module under
  `client/features/party/ui/HubPartyUi/` (`init`, `HubState`, `HubHeader`, `SquadPanel`,
  `HubRosterPanel`; largest part 374 lines). Every other long `selfTest` body, logic function
  (including `GothicRig.selfTest` and `OriginalAbilityVfx.spin`), debug panel/tab, and UI screen
  (`UpgradeChoice`, `WipeReviveModal`, `RunResult`, `StartScreen`, `Widgets.Actuator`) was
  decomposed into named steps or hook-free child components/builders without splitting any
  component's hooks. Every function in `src/` is now `<= 100` lines except one documented
  hook-bound root component:
  - `src/client/features/combat/ui/CombatHud/init.luau` — `CombatHud` (152 lines): owns all root
    React hooks (`useLayout`, `useAttributes`, `useAtomBinding`, `useEffect`) and distributes props
    to its 10 hook-free zone children (`docs/ui-architecture.md`).
  **Studio:** verify the refactored UI screens (`HubPartyUi`, `DevPanel` + tabs, `DebugMetrics`,
  `UpgradeChoice`, `WipeReviveModal`, `RunResult`, `StartScreen`, and `Widgets.Actuator`) render
  and survive a respawn, and `HitboxVisualizer` + `DebugService` commands behave as before.
