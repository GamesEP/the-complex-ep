# Run loop (5-floor Horizontal Slice)

How a 5-floor × 5-room run moves from the start screen through randomized encounters, dynamic arena swaps, Bosses **Oh / My / Gon / OhMyGon**, Victory/Defeat, and Retry — and which module owns each piece of state. Design rules live in [`plans/gdd/loop.md`](../plans/gdd/loop.md) and [`plans/gdd/overview.md`](../plans/gdd/overview.md).

A run happens in the **Run place**, on a reserved server a party travels to from the Lobby ([places.md](places.md)). The modules below are started by `src/server/places/Run.luau`; nothing here runs in the Lobby.

## Modules

| Module | Realm | Responsibility |
|---|---|---|
| [`Config/Run.luau`](../src/shared/core/Config/Run.luau) | Shared | `ROOMS_PER_FLOOR = 5`, `FLOORS_PER_RUN = 5`, `REPLAY_VOTE_SECONDS = 30`, `REPLAY_DEPART_SECONDS = 20`, `BLAST_DOOR_TRIGGER_Z = -80`, `BLAST_DOOR_TRIGGER_HALF_X = 13`. |
| [`Config/Floors.luau`](../src/shared/core/Config/Floors.luau) | Shared | `MAX_ACTIVE_ENEMIES = 32` and the 5-floor encounter pools (`Config.FLOORS[1..5]`): Floor 1 warm-up (no boss), Floors 2–5 randomized rooms + Room 5 Boss (**Oh**, **My**, **Gon**, **OhMyGon**). |
| [`FloorGenerator.luau`](../src/shared/features/run/FloorGenerator.luau) | Shared (pure) | Generates randomized 5×5 `RunPlan` with zero back-to-back duplicate rooms/arenas. Tested offline by `make test`. |
| [`RunFlow.luau`](../src/shared/features/run/RunFlow.luau) | Shared (pure) | Multi-floor immutable state machine (`preparing` -> `fighting` -> `transition` -> `victory` / `defeat`), `isFloorBoundary`, kill counter (summoned enemies are left out), cleared floors and bosses, `totals` for the payout, summary metrics, and `inDoorZone(pos)`. Tested offline by `make test`. |
| [`WorldBuilder.luau`](../src/server/features/world/WorldBuilder.luau) | Server | Moves the Studio-owned maps (`Workspace.Maps`: `ComplexArena`, `ComplexArenaCross`, `ComplexArenaReactor`, `ComplexArenaCorridor`, `ComplexArenaVault`) into `ServerStorage` at boot, then clones and swaps the room's arena safely via `swapArena` without dropping players ([places.md](places.md#the-run-world)). |
| [`RunDirector/`](../src/server/features/run/RunDirector/init.luau) | Server | Owns active `RunFlow` + `RunPlan`, Difficulty, `StartRun` / `RetryRun`, arena swapping, floor-exit upgrade auto-resolve, generation tokens, wipe detection, and `workspace.World` attributes. Its [`BlastDoor`](../src/server/features/run/RunDirector/BlastDoor.luau) sibling tweens the North Blast Door and remembers when it opened; [`ReplayBoard`](../src/server/features/run/RunDirector/ReplayBoard.luau) runs the vote after the run ([below](#playing-again)); [`ActiveProtocols`](../src/server/features/run/RunDirector/ActiveProtocols.luau) keeps the run's protocols ([below](#containment-protocols)). |
| [`Config/Protocols.luau`](../src/shared/core/Config/Protocols.luau) / [`Protocols.luau`](../src/shared/features/run/Protocols.luau) | Shared (pure) | The Containment Protocols: numbers and texts, and the rules: which ones a group may use, what they change and pay, and the week's pair. |
| [`ReplayVote.luau`](../src/shared/features/run/ReplayVote.luau) | Shared (pure) | The vote's rules: who is asked, what a second press means, when it is decided, how long the leavers are waited for. |
| [`RunTitles.luau`](../src/shared/features/run/RunTitles.luau) / [`RunTally.luau`](../src/server/features/run/RunTally.luau) | Shared (pure) / Server | One title per player at the end, and the counters behind it ([below](#titles)). |
| [`WaveDirector.luau`](../src/server/features/enemies/WaveDirector.luau) | Server | Executes the waves for the current room (`runRoom(waves, onRoomCleared)`), enforces `MAX_ACTIVE_ENEMIES` (`Waves.capWave`), lets in what Horda adds beyond it as others die (`Waves.splitReserve`), uses active arena obstacles, and aborts cleanly via generation tokens (`stop()`). |
| [`StartScreen.luau`](../src/client/features/run/ui/StartScreen.luau) | Client UI | Pre-run Difficulty + Start Run screen (visible only when `World.RunState == "preparing"`). |
| [`RunResult.luau`](../src/client/features/run/ui/RunResult.luau) | Client UI | End-of-run Victory / Defeat moment: floor progress (`PLANTA 01..05`), total rooms (`0..25`), time, kills, the Cenizas earned ([progression.md](progression.md#the-result-screen)), the titles, and the vote. [`ReplayStore`](../src/client/features/run/stores/ReplayStore.luau) decides what each state says, and [`ReplayPanel`](../src/client/features/run/ui/ReplayPanel.luau) draws the group's rows; [`ResultPlan`](../src/shared/features/run/ResultPlan.luau) says how tall each part is ([below](#what-fits-on-the-result)). |
| [`ArenaTheme.luau`](../src/client/features/world/ArenaTheme.luau) | Client | Rebinds automatically on arena swaps and tweens lighting/neons across `Config.FLOOR_THEMES[1..5]` (with boss-room intensification and emerald cleared state). |

## Replicated `workspace.World` attributes

- `Floor` (`1..5`), `FloorCount` (`5`), `Room` (`1..5`), `RoomCount` (`5`), `TotalRoomCount` (`25`), `RoomName` (the encounter's id; its name is `room.<id>.name`), `IsBossRoom` (`boolean`), `ArenaModel` (`string`)
- `RunState` (`"preparing" | "fighting" | "transition" | "victory" | "defeat"`)
- `DoorOpen` (`boolean`): `true` when the North Blast Door has slid open after a room clear
- `Difficulty` (`"easy" | "normal" | "hard" | "deadzone"`)
- `RunStartedAt`, `RunElapsed`, `RunKills`, `RoomsCleared`
- `ReplayEndsAt`: server time at which the vote closes; `0` with no vote or no deadline
- `Protocols` (ids as text, read with `Protocols.parse`), `ProtocolBonus` (`0..0.5`), `WeeklyTrial` (`boolean`): what this run is played with; empty, `0` and `false` outside a run
- `ProtocolNotice`: why the run is not played with the protocols that were asked for, as a message in JSON ([localization.md](localization.md#the-server-sends-an-id)); `""` when it is
- `BlessingCombat`, `BlessingCombatBy`, `BlessingFortune`, `BlessingFortuneBy`: the group's blessings in
  this run and who brought each ([monetization.md](monetization.md#attributes))

On each `Player`: `ReplayChoice` (`""`, `"again"`, `"leave"`), `ReturnTrip` ([places.md](places.md#the-way-back)) and `RunTitle` (a `RunTitles` id, absent until the run ends).

## Room transitions & retry invariants

1. Clearing all waves in any room but the last of Floor 5 transitions `RunState` to `"transition"`, opens `ComplexArena.BlastDoor` (`DoorLeft` / `DoorRight` slide apart `8.4` studs, `DoorStatusBar` turns `#44F098`), plays `doorOpen`, and enqueues a zero-pause 1-of-3 upgrade offer for every player.
2. After the door slide finishes (`BLAST_DOOR_ANIM_SECONDS`, preventing accidental instant transitions when finishing the last enemy near the North wall), stepping into the open North Blast Door doorway (`Z <= -80`, `|X| <= 13`) clears leftover drops, projectiles, and active `Santuario` VFX zones, repositions all players to `SPAWN_OFFSET`, closes the door, and launches the next room.
3. Clearing the last room of Floor 5 (OhMyGon) auto-resolves any pending upgrades, plays `bossOhVictory`, and sets `RunState = "victory"`. Entering a boss room plays the boss-specific cue from `CombatAudio.bossEntryCue` (`bossOhEntry`, `bossMyEntry`, `bossGonEntry`, `bossOhMyGonEntry`). Crossing any other floor boundary (`RunFlow.isFloorBoundary`) also auto-resolves pending upgrades, so nobody carries a queue across floors. If every player dies during combat/transition, `UpgradeService.resetAll()` clears open offers, `runDefeat` plays, and `RunState` switches to `"defeat"`.
4. A new run after the vote increments `runGeneration`, stops active wave loops, clears enemies/drops/projectiles/zones, resets player upgrades, health, and client predicted cooldowns/selected slot (`UpgradeService.resetAll`, `CombatService.resetPlayerForRun`, `RunStartedAt` signal), closes the door, and starts a fresh Room 1 with a new starter 1-of-3 offer.

## Remotes

Declared in [`Remotes.luau`](../src/shared/core/Net/Remotes.luau) and validated in [`Contract.luau`](../src/shared/core/Net/Contract.luau):

- `ChooseDifficulty(diffId: string)` — allowed while `RunState == "preparing"`.
- `StartRun()` — transitions `preparing` -> Room 1 `fighting`, once every profile has settled (below). In a Run reached by teleport this happens on its own once the party has arrived (`RUN_ARRIVAL_MIN_SECONDS` / `RUN_ARRIVAL_MAX_SECONDS`), using the difficulty of the leader's arrival (below); the start button is only needed when there is no arrival data (Studio, direct join). The start screen itself shows whenever `RunState` is `preparing`, so a teleported party can see it during that wait, and for longer if a profile is slow to load. In the Lobby the same remote goes to the party instead ([hub-and-party.md](hub-and-party.md)).
- `RetryRun()` — the answer "play again" once the run is over; ignored before that.
- `ReturnToHub()` — once the run is over, the answer "back to the Lobby". Before that it takes the sender there at once. They are paid first (below).

## Playing again

After `victory` or `defeat` each player chooses between another run and the Lobby (`plans/gdd/systems.md`, Seguir juntos). `ReplayBoard` opens with `RunState` and closes when a run starts or resets; it only asks `RunDirector` to launch.

- **It is decided** when everyone has answered, or after `REPLAY_VOTE_SECONDS`. No answer means the Lobby. An answer can be changed until then.
- **Alone there is no deadline**, and an answer acts at once.
- **A second `leave` goes home alone, at once**, without waiting for the result.
- **Who votes** is whoever is here and not on their way home, read again every step. A late join is asked too.
- **The leavers go in one trip, and the others wait for them to be gone**, up to `REPLAY_DEPART_SECONDS` each: enemy counts and boss health read the number of players in the server.
- **A player whose trip fails is back in the vote** with no answer. If the others already chose to stay, that player is in their next run, and so is one whose trip outlasts the wait, until it takes them out ([places.md](places.md#the-way-back)). If nobody stayed, the group is asked again.
- **With no Lobby to go to** (a place file in Studio), the run restarts for everyone if anybody chose to stay, and otherwise resets to the start screen.

The screen shows only what the attributes say, never what a press hoped for:

- **The leave button ignores presses for `ReplayStore.LEAVE_HOLD_SECONDS` (1)** after the server has the first one, and then reads `Salir ya`. Otherwise a double click would send the player home alone.
- **Enter plays again only alone**, and never after `leave` (`isEnterBound`); in a group it does nothing. The gamepad's A presses what has the focus, which starts on that same button.
- **Nothing on it can be pressed for the first 0.6 s** (`armSeconds = Config.UI_ARM_SECONDS`, the wipe screen's too): whoever was jumping as the boss died would press the focused `Reintentar run` and never see the Cenizas.
- **A second of the countdown renders the moment and its button only** (`TimedMoment`), not the facts nor the squad.

### What fits on the result

[`ResultPlan`](../src/shared/features/run/ResultPlan.luau) is pure and has a `selfTest`: `RunResult` gives it the height of each line and what `Kit.momentRoom` leaves. The squad and the buttons are always whole.

- **The facts scroll when they do not fit**, with their bar, and are cut through the middle of a line. `Cenizas ganadas` then stands under them, outside what scrolls.
- **When the squad, or a fact and a half, does not fit**, these go in order: the subtitle; the line under the blessings; and then the blessings themselves move to the end of what scrolls, with that line.
- **The blessings to prepare go in one row**, with their heading at its left on a phone held sideways, and two to a row on one held upright.
- **Under them, whoever prepared a slot that somebody else fills reads that their charge is not spent** ([monetization.md](monetization.md#attributes)). It is not there together with the vote's note, which goes first.

[`RunNotice`](../src/client/features/run/ui/RunNotice.luau) draws the toasts of a run, over the fight and over the result, one at a time: the trip home, and then the news `RunNews` holds (a revive that was only saved, protocols that are off, a Hazaña earned), `RUN_NEWS_SECONDS` (8) each. It waits while the notice about saved progress has the same place, and while the wipe offer is open. Its layer is `NOTICE`, over the result and under the settings window.

- **Over the fight it goes right under the sector's plate**, and under the upgrade cards only while there are any (`isOfferOpen`, from `places/Run.luau`). On a phone held sideways those leave it no room, and it goes in the strip of Roblox's bar; held upright it stays right of the vitals. `client/ui/Toasts.luau` has every place, for this and the saved progress's notice ([ui-design-system.md](ui-design-system.md#toast)).
- **The one that asks again has a button**, which takes no press until it has been up for `UI_ARM_SECONDS`. So on a phone or with a gamepad it waits until no card is left to pick, and then has its whole `RETURN_NOTICE_SECONDS`. A gamepad presses it with the D-pad's down.
- **Over a result it keeps clear of the headline**: at the top; in the band of Roblox's buttons on a phone held sideways; under the headline on one held upright, where it covers the first lines meanwhile.

## Containment Protocols

Optional handicaps that raise the payout, and the weekly trial, a pair of them that changes every week
(`plans/gdd/systems.md`, Protocolos de Contención). `ActiveProtocols` decides them and everything else
reads the result.

- **They are decided when a run starts**, after everyone's profile has settled, and stay as they are
  until it ends, even if the week turns or somebody leaves. Each new run decides again, with whoever is
  there then.
- **The leader chooses them in the Lobby** ([hub-and-party.md](hub-and-party.md#protocols-in-the-lobby)).
- **What was asked for comes in the teleport data**, with the difficulty: the one of the leader most
  arrivals name, or of the first arrival that has any until that leader is here (`TravelPlan.launchArrival`).
  It is taken again only when it comes from another arrival, so a companion who arrives later does not undo a
  change made on the start screen, and an admin's choice is never replaced. The vote to play again keeps it. A client can forge it, so `Protocols.allowed` has the last word: with one player who has not
  won a run (or has no ready profile) only the week's pair is left, and only if the run is the trial.
  A player whose trip home has not left yet still counts.
- **If the run starts with fewer than were asked for, everyone reads why, once**: whose progress did not load,
  or who has not won yet, in the Lobby's words (`ProtocolNotice.runText`, `World.ProtocolNotice`). A profile
  can load in the Lobby and fail here.
- **The week** comes from the server's clock and turns on Monday 00:00 UTC. `Protocols.weeklyPair` works
  the pair out from the week's number and nothing is stored, so **reordering `PROTOCOL_ORDER`, or adding
  to it, changes every week's pair**.
- **Each effect is one number of `RunDirector.getModifiers()`**, passed through `start(deps)`, and
  neutral without protocols:

  | Field | Read by |
  |---|---|
  | `countMult`, `extraElites` | `WaveDirector` ([combat.md](combat.md#waves)) |
  | `moveMult` | `EnemyService/Spawn`, for every enemy, bosses and summoned ones included |
  | `damageMult` | `RunDirector.raiseEnemyDamage`, around the `hurt` that `EnemyService` gets |
  | `healDropMult` | `CombatService.applyDrop` |
  | `reviveExtraSeconds` | `ReviveService` ([revive.md](revive.md)) |

**On screen**, `SectorHeader` names them on a second line of the top bar (`RETO SEMANAL · Horda · Prisa ·
+20%`), read from `World.Protocols`, `ProtocolBonus` and `WeeklyTrial`. On a compact screen more than three
are counted instead (`4 PROTOCOLOS`), or more than two in the weekly trial, whose name takes the room of one; on a
phone held upright, more than one, and the line leaves out `RETO SEMANAL`. That line takes the plate down to where the upgrade cards begin (`Theme.upgradeBanner`), so
there is no room for a third. Without protocols the bar does not change.

What they pay is in [progression.md](progression.md#protocols-and-the-weekly-trial).

## Blessings

`BlessingService` owns them ([monetization.md](monetization.md#blessings)). `RunDirector` gets it as
`blessings` in `start(deps)` and only says when:

- `beginRun()`, in `launchFreshRun`, before the players' builds and health are reset.
- `onRoomCleared()`, in `finishRoom`, before the payment: Fortuna pays only once it is charged.
- `clearRun()`, when a run is abandoned for the start screen. A victory or a defeat keeps them, for the
  result screen.

A member whose profile turns ready after the start can still fill an empty slot until the first clear;
`BlessingService` sees to that by itself.

## Titles

`RunTally` counts, per player: damage, kills, parries, revives, the best style reached above D, and damage to bosses. The features that see each one report it through `start(deps)`. When the run ends, `RunTitles.pick` gives each player the title of the counter they had the largest share of, with no repeats; whoever is left gets a neutral one. It ranks nobody and pays nothing.

- Damage is the health an enemy actually lost. Poison counts for whoever cast it. A parried shot sent back counts for nobody.
- A player who leaves is dropped from the tally before the titles are given.
- An admin command that jumps to another room after the run ended leaves the old titles on until the next run.

## Paying for the run

`RunDirector` decides when a run pays and knows nothing about how. These functions reach it through
`start(deps)`, all from `ProgressionService` ([progression.md](progression.md)):

- `beginRun()`, from `launchFreshRun` and when a run is abandoned for the start screen: nobody has
  been paid for this run yet.
- `payRun(totals, final, trialWeek)`, with `RunFlow.totals`: everyone, after a cleared room and at the
  end of the run, always before `RunState` changes. `final` is `true` when the run is over. `trialWeek`
  is the week whose trial the run is, or `nil`.
- `payLeaver(player, totals, trialWeek)`: one player, before each attempt to teleport them to the Lobby.
- `hasProtocols(player)`: whether they have unlocked the protocols.

It also tells `feats` (`FeatService`) when a run and a room begin, a boss dies, a floor is cleared and a run is won
or lost. What that earns is [progression.md](progression.md#hazañas).

And it tells `events` (`EventReporter`) when a run starts, a room is cleared and a run is lost, for
[analytics.md](analytics.md).

## Waiting for saved profiles

A run never starts combat while someone's saved profile is still loading. `StartRun`, `RetryRun`
and the automatic start after a teleport all go through `launchOnceSettled` in `RunDirector`:

- It waits until everyone in the server is settled: their profile is ready, or has failed to load
  ([persistence.md](persistence.md)). With everyone settled already, the run starts at once.
- Someone who joins during the wait is waited for too. Someone who leaves no longer counts, and if
  everyone leaves, nothing starts. After a vote it is `ReplayBoard` that waits, because meanwhile the
  last player who wanted the run may leave.
- `RunState` does not change while it waits, so the start screen stays up, for a party that
  teleported in too, and the difficulty can still be changed. A second `StartRun` or `RetryRun` does nothing.
- If the run changes in the meantime (an admin jumps to a room, or resets it), the wait ends and
  starts nothing.
- It has no time limit of its own. `ProfileService` settles every player within
  `PROFILE_LOAD_SECONDS`.

Admin commands do not wait. A teammate who joins a run already in progress does not pause it.
