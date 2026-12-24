# Run loop (5-floor Horizontal Slice)

How a 5-floor × 5-room run moves from the start screen through randomized encounters, dynamic arena swaps, Bosses **Oh / My / Gon / OhMyGon**, Victory/Defeat, and Retry — and which module owns each piece of state. Design rules live in [`plans/gdd/loop.md`](../plans/gdd/loop.md) and [`plans/gdd/overview.md`](../plans/gdd/overview.md).

A run happens in the **Run place**, on a reserved server a party travels to from the Lobby ([places.md](places.md)). The modules below are started by `src/server/places/Run.luau`; nothing here runs in the Lobby.

## Modules

| Module | Realm | Responsibility |
|---|---|---|
| [`Config/Run.luau`](../src/shared/core/Config/Run.luau) | Shared | `ROOMS_PER_FLOOR = 5`, `FLOORS_PER_RUN = 5`, `BLAST_DOOR_TRIGGER_Z = -60`, `BLAST_DOOR_TRIGGER_HALF_X = 12`. |
| [`Config/Floors.luau`](../src/shared/core/Config/Floors.luau) | Shared | `MAX_ACTIVE_ENEMIES = 25` and the 5-floor encounter pools (`Config.FLOORS[1..5]`): Floor 1 warm-up (no boss), Floors 2–5 randomized rooms + Room 5 Boss (**Oh**, **My**, **Gon**, **OhMyGon**). |
| [`FloorGenerator.luau`](../src/shared/features/run/FloorGenerator.luau) | Shared (pure) | Generates randomized 5×5 `RunPlan` with zero back-to-back duplicate rooms/arenas. Tested offline by `make test`. |
| [`RunFlow.luau`](../src/shared/features/run/RunFlow.luau) | Shared (pure) | Multi-floor immutable state machine (`preparing` -> `fighting` -> `transition` -> `victory` / `defeat`), `isFloorBoundary`, kill counter (summoned enemies are left out), cleared floors and bosses, `totals` for the payout, summary metrics, and `inDoorZone(pos)`. Tested offline by `make test`. |
| [`WorldBuilder.luau`](../src/server/features/world/WorldBuilder.luau) | Server | Moves the Studio-owned maps (`Workspace.Maps`: `ComplexArena`, `ComplexArenaCross`, `ComplexArenaReactor`, `ComplexArenaCorridor`, `ComplexArenaVault`) into `ServerStorage` at boot, then clones and swaps the room's arena safely via `swapArena` without dropping players ([places.md](places.md#the-run-world)). |
| [`RunDirector/`](../src/server/features/run/RunDirector/init.luau) | Server | Owns active `RunFlow` + `RunPlan`, Difficulty, `StartRun` / `RetryRun`, arena swapping, floor-exit upgrade auto-resolve, generation tokens, wipe detection, and `workspace.World` attributes. Its [`BlastDoor`](../src/server/features/run/RunDirector/BlastDoor.luau) sibling tweens the North Blast Door and remembers when it opened. |
| [`WaveDirector.luau`](../src/server/features/enemies/WaveDirector.luau) | Server | Executes the waves for the current room (`runRoom(waves, onRoomCleared)`), enforces `MAX_ACTIVE_ENEMIES` (`Waves.capWave`), uses active arena obstacles, and aborts cleanly via generation tokens (`stop()`). |
| [`StartScreen.luau`](../src/client/features/run/ui/StartScreen.luau) | Client UI | Pre-run Difficulty + Start Run screen (visible only when `World.RunState == "preparing"`). |
| [`RunResult.luau`](../src/client/features/run/ui/RunResult.luau) | Client UI | End-of-run Victory / Defeat summary plate displaying floor progress (`PISO 01..05`), total rooms (`0..25`), time, kills, the Cenizas earned ([progression.md](progression.md#the-result-screen)), and `REINTENTAR RUN`. |
| [`ArenaTheme.luau`](../src/client/features/world/ArenaTheme.luau) | Client | Rebinds automatically on arena swaps and tweens lighting/neons across `Config.FLOOR_THEMES[1..5]` (with boss-room intensification and emerald cleared state). |

## Replicated `workspace.World` attributes

- `Floor` (`1..5`), `FloorCount` (`5`), `Room` (`1..5`), `RoomCount` (`5`), `TotalRoomCount` (`25`), `RoomName` (`string`), `IsBossRoom` (`boolean`), `ArenaModel` (`string`)
- `RunState` (`"preparing" | "fighting" | "transition" | "victory" | "defeat"`)
- `DoorOpen` (`boolean`): `true` when the North Blast Door has slid open after a room clear
- `Difficulty` (`"easy" | "normal" | "hard" | "deadzone"`)
- `RunStartedAt`, `RunElapsed`, `RunKills`, `RoomsCleared`

## Room transitions & retry invariants

1. Clearing all waves in any room but the last of Floor 5 transitions `RunState` to `"transition"`, opens `ComplexArena.BlastDoor` (`DoorLeft` / `DoorRight` slide apart `8.4` studs, `DoorStatusBar` turns `#44F098`), plays `doorOpen`, and enqueues a zero-pause 1-of-3 upgrade offer for every player.
2. After the door slide finishes (`BLAST_DOOR_ANIM_SECONDS`, preventing accidental instant transitions when finishing the last enemy near the North wall), stepping into the open North Blast Door doorway (`Z <= -60`, `|X| <= 12`) clears leftover drops, projectiles, and active `Santuario` VFX zones, repositions all players to `SPAWN_OFFSET`, closes the door, and launches the next room.
3. Clearing the last room of Floor 5 (OhMyGon) auto-resolves any pending upgrades, plays `bossOhVictory`, and sets `RunState = "victory"`. Entering a boss room plays the boss-specific cue from `CombatAudio.bossEntryCue` (`bossOhEntry`, `bossMyEntry`, `bossGonEntry`, `bossOhMyGonEntry`). Crossing any other floor boundary (`RunFlow.isFloorBoundary`) also auto-resolves pending upgrades, so nobody carries a queue across floors. If every player dies during combat/transition, `UpgradeService.resetAll()` clears open offers, `runDefeat` plays, and `RunState` switches to `"defeat"`.
4. `RetryRun` increments `runGeneration`, stops active wave loops, clears enemies/drops/projectiles/zones, resets player upgrades, health, and client predicted cooldowns/selected slot (`UpgradeService.resetAll`, `CombatService.resetPlayerForRun`, `RunStartedAt` signal), closes the door, and starts a fresh Room 1 with a new starter 1-of-3 offer.

## Remotes

Declared in [`Remotes.luau`](../src/shared/core/Net/Remotes.luau) and validated in [`Contract.luau`](../src/shared/core/Net/Contract.luau):

- `ChooseDifficulty(diffId: string)` — allowed while `RunState == "preparing"`.
- `StartRun()` — transitions `preparing` -> Room 1 `fighting`, once every profile has settled (below). In a Run reached by teleport this happens on its own once the party has arrived (`RUN_ARRIVAL_MIN_SECONDS` / `RUN_ARRIVAL_MAX_SECONDS`), using the arrival data's difficulty; the start button is only needed when there is no arrival data (Studio, direct join). The start screen itself shows whenever `RunState` is `preparing`, so a teleported party can see it during that wait, and for longer if a profile is slow to load. In the Lobby the same remote goes to the party instead ([hub-and-party.md](hub-and-party.md)).
- `RetryRun()` — restarts from `victory` or `defeat` back to Room 1 `fighting`, with the same wait.

- `ReturnToHub()` — takes the sender to the Lobby, mid-run or from the result screen. They are paid first (below).

## Paying for the run

`RunDirector` decides when a run pays and knows nothing about how. Three functions reach it through
`start(deps)`, both from `ProgressionService` ([progression.md](progression.md)):

- `beginRun()`, from `launchFreshRun` and when a run is abandoned for the start screen: nobody has
  been paid for this run yet.
- `payRun(totals, final)`, with `RunFlow.totals`: everyone, after a cleared room and at the end of the
  run, always before `RunState` changes. `final` is `true` when the run is over.
- `payLeaver(player, totals)`: one player, before `ReturnToHub` teleports them.

## Waiting for saved profiles

A run never starts combat while someone's saved profile is still loading. `StartRun`, `RetryRun`
and the automatic start after a teleport all go through `launchOnceSettled` in `RunDirector`:

- It waits until everyone in the server is settled: their profile is ready, or has failed to load
  ([persistence.md](persistence.md)). With everyone settled already, the run starts at once.
- Someone who joins during the wait is waited for too. Someone who leaves no longer counts, and if
  everyone leaves, nothing starts.
- `RunState` does not change while it waits, so the start screen stays up, for a party that
  teleported in too, and the difficulty can still be changed. A second `StartRun` or `RetryRun` does nothing.
- If the run changes in the meantime (an admin jumps to a room, or resets it), the wait ends and
  starts nothing.
- It has no time limit of its own. `ProfileService` settles every player within
  `PROFILE_LOAD_SECONDS`.

Admin commands do not wait. A teammate who joins a run already in progress does not pause it.
