# In-Game Admin Dev & Debug Toolset

How the admin playtesting and debugging panel works across all three realms, how production stays zero-footprint, and which module owns each piece of state.

## Modules

| Module | Realm | Responsibility |
|---|---|---|
| [`Config/Debug.luau`](../src/shared/core/Config/Debug.luau) | Shared | `DEBUG_ALLOW_IN_PRODUCTION = false`, `DEBUG_ADMIN_RATE = 15`, `DEBUG_TOGGLE_KEY = F4`, `DEBUG_RECORDER_CAPACITY = 180`, `DEBUG_RECORDER_FREEZE_KEY = F7`, `DEBUG_RECORDER_DUMP_KEY = F8`, frame budgets (`p95 = 18 ms`, `p99 = 22 ms`), damage multiplier & spawn batch lists, `DEBUG_DUMMY_HEALTH = 9999`, log caps, and hitbox wireframe colors. |
| [`DebugCommands.luau`](../src/shared/features/debug/DebugCommands.luau) | Shared (pure) | Permission rule `canUse()`, dynamic `enemyCatalog()` derived from `Config.ENEMY_KINDS`, payload validator for every admin action (including `dumpCombatTrace`), all 5 declarative presets, and immutable `appendLog`. Tested offline by `make test`. |
| [`FrameRingBuffer.luau`](../src/shared/features/debug/FrameRingBuffer.luau) | Shared (pure) | Zero-allocation 180-frame circular telemetry buffer (dt ms, combat phase, anim, Layer 1.5, WalkSpeed, velMask/velCount, vertical velocity, anomaly flags) with `p50`/`p95`/`p99`/`max` percentile summaries and JSON serialization. Tested offline by `make test`. |
| [`DebugService.luau`](../src/server/features/debug/DebugService.luau) | Server | Admin command dispatcher (`onCommand`), `IsAdmin` player attribute replication, `LogSink` audit recording, `emitCombatLog`, and `runPreset` orchestrator. Receives gameplay services via `start(deps)` (`runDirector`, `waveDirector`, `enemyService`, …, and `spawnPoint = Waves.spawnPoint`) so no gameplay feature requires `debug` and `debug` requires no other feature. |
| [`DebugStore.luau`](../src/client/features/debug/stores/DebugStore.luau) | Client store | Pure Charm atoms (`isOpen`, `activeTab`, `quickBarVisible`, `overlays`, `hitboxLayers`, `themeOverride`, `tonemapperOverride`, `combatLog`, `lastCommandStatus`) tested offline by `make test ONLY=ui`. |
| [`DevPanel.luau`](../src/client/features/debug/ui/DevPanel.luau) + [`tabs/`](../src/client/features/debug/ui/tabs/) | Client UI | Collapsible 6-tab drawer, in two rows of three and always clear of the touch arc (`Run`, `Enem`, `Build`, `Cheats`, `Preset`, `Capas`), the `DEV [F4]` / `QUICK` launcher with the quick bar beside it, and the `F4` hotkey. The launcher is in the strip of Roblox's own bar, at the right end (the build stamp has the left); the quick bar scrolls sideways when it has less room than its chips need, and then shows its scroll bar; it is away while a toast is in that strip, and on a phone held upright it goes over the boss's plate. Mounted via `UI.mount` in the `DEV` layer. Designed in `ui-mockups/design/dev-panel.html`. |
| [`DevPrimitives.luau`](../src/client/features/debug/ui/DevPrimitives.luau), [`DevLayout.luau`](../src/client/features/debug/ui/DevLayout.luau) | Client UI | The parts of the panel in the `DEV_*` tokens, with the kit's states, type and layers, and `send(action, payload)`, its one way to the server; and where each part goes on each device. |
| [`DebugMetrics.luau`](../src/client/features/debug/ui/DebugMetrics.luau) | Client UI | The first of the overlays (top right; on a compact screen, beside the vitals and only while the drawer is closed): FPS / `p95`/`p99` frame ms / entity count / live combat telemetry line / player stat & window indicator strip driven by `React.useBinding` at ~10 Hz (zero 60 FPS reconciler wakeups). |
| [`CombatRecorder.luau`](../src/client/features/debug/CombatRecorder.luau) | Client | Zero-alloc 60 FPS ring-buffer sampler (active only while `metrics` or `recorder` overlay or Studio probe capture is enabled), binding `F7` (freeze/resume) and `F8` (JSON dump to `Attr.Player.DebugFrameDump`, Output, and `AdminCommand("dumpCombatTrace")`). Receives `CombatInput.writeTelemetry` and `PlayerAnimator.writeTelemetry` via `Bootstrap.client.luau` -> `DevPanel.start`. |
| [`RecorderStrip.luau`](../src/client/features/debug/ui/RecorderStrip.luau) | Client UI | Compact 60-bar phase/dt timeline strip (`overlays.recorder`, toggled in the `Capas` tab) with `p50`/`p95`/`p99`, leak/velocity/pose anomaly counters, and Freeze/Dump/Clear chips, updating at 10 Hz via `React.useBinding`. |
| [`CombatLogPanel.luau`](../src/client/features/debug/ui/CombatLogPanel.luau) | Client UI | Rolling combat math log, the last of the overlays, with as many lines as fit over the action arc, populated by `Remotes.DebugEvent`. |
| [`EnemyInspector.luau`](../src/client/features/debug/EnemyInspector.luau) | Client | Plain Luau overhead `BillboardGui` inspector showing `kind:weapon`, `HP/MaxHP`, `Phase`, and `Daze` stacks; tears down via `AncestryChanged` (see [roblox-gotchas.md](roblox-gotchas.md)). |
| [`HitboxVisualizer.luau`](../src/client/features/debug/HitboxVisualizer.luau) | Client | Plain Luau pooled wireframe overlay under `workspace.CurrentCamera` with per-layer toggles (`playerAim`, `enemyReach`, `pillars`, `doorZone`) for the player `120°` aim-assist cone & soft-lock line, live enemy/boss radii, `Config.ARENA_PILLARS`, and the North Blast Door zone. Requires `shared/features/enemies/EnemySpecs` by path to read each kind's reach: the one documented exception to "a feature never requires another by path" (debug is a leaf, the use is read-only, and `DevPanel` rather than the bootstrap starts it, so there is no `start` seam to inject through). |

## Security boundary

1. **Contract enforcement:** `AdminCommand` is declared with `place = Place.RUN` and `admin = true` in [`Contract.luau`](../src/shared/core/Net/Contract.luau). [`Dispatcher.luau`](../src/server/core/Net/Dispatcher.luau) rejects non-admins silently before `DebugService` runs and counts rejections in `Telemetry`.
2. **Production kill switch:** `DebugCommands.canUse(Environment.name(), isAdmin(player), Config.DEBUG_ALLOW_IN_PRODUCTION)` blocks every command in production while `DEBUG_ALLOW_IN_PRODUCTION` is `false` (asserted in `DebugCommands.selfTest()`).
3. **Client mount gate:** The Run's client wiring ([`src/client/places/Run.luau`](../src/client/places/Run.luau)) mounts `DevPanel` (the Lobby does not) only when `not Environment.isProduction()` (matching `BuildStamp`), and `DevPanelApp` additionally checks `LocalPlayer:GetAttribute("IsAdmin")` (or `Environment.isStudio()`).

## Replicated attributes

- **Player:** `IsAdmin` (`boolean`), `DebugGodMode` (`boolean`), `DebugNoCooldowns` (`boolean`), `DebugDamageMult` (`number`), `DebugFrameDump` (`string` JSON ring-buffer dump written by `F8` / Studio probes)
- **World:** `DebugSandbox` (`boolean`), `DebugAiMode` (`"normal" | "noAttack" | "frozen"`)
- **Enemy Model:** `Health`, `MaxHealth`, `Phase`, `DazeStacks`, `Weapon`, `DebugDummy`

## Remotes

- **Client → Server (contracted):** `AdminCommand(action: string, payload: table)`
- **Server → Admin Client:** `DebugEvent(kind: "commandResult" | "combatLog" | "openOverlay", data: table)`

`setProtocols { ids }` takes a comma-separated list (`"horde,blood"`, or `""` for none) and plays with
those [protocols](run.md#containment-protocols) from that moment, unlocked or not, in later runs too. On
the result screen it changes only the next run. If
they make the weekly trial at the current difficulty, it pays like the real one. Enemies already alive
keep their speed. The panel has no button for it.

## Commands and analytics

The first command that acts on the run stops that server's runs from counting in the
[analytics](analytics.md#what-does-not-count), until the server closes. A new command counts as one of
those unless `DebugCommands.touchesRun` says otherwise.

## Simulated purchases

`AdminCommand("simulatePurchase", { product, purchaseId? })` delivers a made-up Robux receipt through the
same path as a paid one, into the admin's saved profile. `product` is a key of `Config.PRODUCTS`; without
a `purchaseId` it invents a new one, and repeating one tests a second delivery. It answers once the save
is confirmed or has failed. It has no button in the panel. `PurchaseService` refuses it in production,
even with `DEBUG_ALLOW_IN_PRODUCTION` on. See [monetization.md](monetization.md).

## One-click playtest presets

- **`boss_oh_practice`** — Jump to Floor 2 Room 5 (`BossOh`), equip Lv.2 `spin` / `stinger` / `overdrive`, enable `HasDoubleDash`, full heal.
- **`parry_gym`** — Sandbox ON, God Mode ON, clear enemies, spawn 1 Sword Centinela (`Paso Fantasma`) and 1 Rifle Cazador in front of the player.
- **`perf_25_enemies`** — Sandbox ON, spawn 25 mixed enemies (all 4 archetypes) for `VS-23` FPS stress testing, auto-open Metrics Bar.
- **`upgrade_queue_test`** — Fill all 3 active ability slots and push 3 queued 1-of-3 offers (`+2` queue depth) to exercise replacement & queue UX.
- **`clean_reset`** — Disable all cheats/sandbox/AI overrides, reset build to Pillar 1 baseline, jump to Room 1 at full HP.
