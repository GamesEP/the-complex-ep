# Containment Protocols and Weekly Trial (RP-33) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A group that has already won can make the run harder for more Cenizas, and everyone has one weekly pair of handicaps with its own prize.

**Architecture:** One pure module, `Protocols`, says which protocols a group may use, what they change and what they pay. The Lobby keeps the leader's choice in the party and publishes it; the launch carries it as a hint; the Run decides again from the saved profiles of who is there when the run starts, and hands one `Modifiers` table to the systems it changes.

**Tech Stack:** Luau `--!strict`, ProfileStore, React.

**Spec:** `plans/gdd/systems.md` (Protocolos de Contención), `plans/gdd/progression.md` (Reto semanal, extras), `plans/gdd/ui.md`, `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage C); roadmap `RP-33`.

## Global Constraints

- Ids, names, effects and bonuses, exact: `horde` Horda, 25% more enemies per wave, never more than `Config.MAX_ACTIVE_ENEMIES` at once, +10%. `steel` Acero, one more elite per wave from floor 1, +10%. `haste` Prisa, enemies move 15% faster, +10%. `blood` Sangre Cara, enemies deal 25% more damage, +10%. `drought` Sequía, healing drops restore half, +5%. `frailBond` Lazo Frágil, reviving a friend takes 3 s longer, +5%. All six add 50% (`CURRENCY_EXTRA_MAX.protocols`).
- They unlock after a player's first full clear, the leader turns them on, and **every** member must have them. They add to the difficulty.
- The weekly trial is a fixed pair for the UTC week, the same for everyone. It needs no unlock and counts on Normal or harder. It pays its two protocols' usual bonus, plus 300 Cenizas (`Config.WEEKLY_TRIAL_PAYOUT`, not multiplied by any extra) the first time each week that a player clears floor 3 in it.
- The trial is not a mode: it is on whenever the chosen protocols include the week's pair and the difficulty is Normal or harder.
- The Run checks saved profiles, never teleport data. A member whose profile is not ready counts as not having them.
- What a run uses is fixed when it starts: the week, the protocols and the bonus do not change until the next run.
- State goes to the client by attributes registered in `shared/core/Attr`. New remote `SetProtocols(string)`: comma-separated ids, contracted, leader only. Player text in Spanish. No cross-feature requires; `places/*.luau` wires. Files under ~1,000 lines, functions under ~100.

## Review Focus

- Someone without the unlock joins, is invited or returns while protocols are on: they turn off for everyone (or fall back to the week's pair), and the panel says why.
- The week changes while the group is in the Lobby, on the trip, or in the middle of a run.
- A forged launch asking for protocols, or a profile still loading at the start of the run.
- Horda with four players on Zona Muerta: never more than `MAX_ACTIVE_ENEMIES` alive, and Acero with a wave of only bosses.
- The 300 is paid once: rejoining, playing again in the same server, a wipe after floor 3, a payment that arrives late.

---

### Task 1: The rules

**Files:**
- Create: `src/shared/core/Config/Protocols.luau` (+ `init.luau` `PARTS`), `src/shared/features/run/Protocols.luau`, `src/shared/features/party/Reunion.luau`
- Modify: `src/shared/features/party/PartyRules.luau`, `src/shared/features/travel/TravelPlan.luau`, `src/shared/features/progression/{Progression,ProfileSchema}.luau`, `src/shared/features/run/RunFlow.luau`

**Interfaces (Produces):**
- `Config.PROTOCOL_ORDER`, `Config.PROTOCOLS: { [string]: { title: string, effect: string, bonus: number } }`, one constant per number, `Config.WEEKLY_TRIAL_PAYOUT = 300`, `Config.WEEKLY_TRIAL_FLOOR = 3`.
- `Protocols.weekOf(unixSeconds: number): number` (weeks change on Monday 00:00 UTC), `Protocols.weeklyPair(week: number): { string }`.
- `Protocols.parse(text: any): { string }` (known ids, once each, in `PROTOCOL_ORDER`), `Protocols.encode(ids: { string }): string`.
- `Protocols.allowed(ids: { string }, context: { week: number, difficulty: string, allUnlocked: boolean }): { string }`: everything if `allUnlocked`; else the week's pair if `ids` has both and the difficulty counts; else nothing.
- `Protocols.isWeeklyTrial(ids: { string }, week: number, difficulty: string): boolean`, `Protocols.bonus(ids: { string }): number`.
- `Protocols.modifiers(ids: { string }): Modifiers` with `{ countMult, extraElites, moveMult, damageMult, healDropMult, reviveExtraSeconds }`, neutral when empty.
- `Party.protocols: { string }`, `PartyRules.setProtocols(state, userId, ids): (boolean, string?)`, `LaunchPayload.protocols`, `TravelPlan.Launch.protocols` and `Arrival.protocols` (optional, string).
- `ProfileData.clears: number` (full clears; a new field, no version bump); `RunTotals` gains `protocols: number` (the bonus) and `won: boolean`.
- `Progression.weeklyOwed(floorsCleared: number, trialWeek: number?, lastPaidWeek: number): number`: 300 or 0.

- [ ] **Step 1:** Move the reunion out of `PartyRules.luau` (965 lines) into `Reunion.luau` with its tests and no change of behaviour; `PartyRules` keeps the state and what `leave`, `kick` and `lockForRun` need. Run `make test`: PASS.
- [ ] **Step 2: Failing tests** in `Protocols.selfTest`:

```lua
assert(math.abs(Protocols.bonus(Config.PROTOCOL_ORDER) - 0.5) < 1e-6, "all six pay half more")
local monday = 1766966400 -- 2025-12-29 00:00 UTC, a Monday
assert(Protocols.weekOf(monday) == Protocols.weekOf(monday - 1) + 1, "the week turns on Monday 00:00 UTC")
assert(Protocols.weekOf(monday + 7 * 86400 - 1) == Protocols.weekOf(monday), "and lasts until Sunday night")
-- 15 different pairs in 15 weeks in a row, each of two different known ids.
-- allowed: all unlocked keeps the list; locked keeps only the pair, only on Normal or harder; locked with half the pair gets nothing.
-- parse: unknown, repeated and wrongly typed values are dropped; encode(parse(x)) is stable.
-- modifiers({}) is neutral, and each id changes exactly its own field.
```

  and in `Progression.selfTest`: `payout` with `protocols = 0.2` raises the total by 20%; `weeklyOwed` is 0 below floor 3, without a trial, and for a week already paid. In `PartyRules.selfTest`: only the leader sets protocols, not while locked, and the launch carries them.
- [ ] **Step 3: Implement.** The pair goes through all 15 combinations before repeating (`week * 7 % 15`).
- [ ] **Step 4: Run** `make -j2 --output-sync=target check`. Expected: exit 0.

### Task 2: What they do in the Run

**Files:**
- Modify: `src/server/features/run/RunDirector/init.luau` (879 lines: put the new part in a sibling, `RunDirector/ActiveProtocols.luau`), `src/server/features/enemies/{WaveDirector,EnemyService/init,EnemyService/Spawn}.luau`, `src/shared/features/enemies/{DifficultyScaling,Elites}.luau`, `src/server/features/drops/DropService.luau` or where a heal drop is applied, `src/server/features/revive/ReviveService.luau`, `src/server/features/progression/ProgressionService.luau`, `src/server/features/travel/Travel.luau`, `src/server/features/debug/DebugService.luau`, `src/shared/features/debug/DebugCommands.luau`, `src/server/places/Run.luau`, `src/shared/core/Attr.luau`

**Interfaces:**
- Consumes: Task 1.
- Produces: `World.Protocols` (encoded ids in use), `World.ProtocolBonus` (0–0.5), `World.WeeklyTrial` (boolean), `Player.RunEarnedProtocols` (what the bonus added), `Player.RunEarnedTrial` (300 or absent), `Player.HasProtocols` (boolean; published in both places from `clears > 0`); admin command `setProtocols` with `{ ids: string }`, which skips the unlock.

- [ ] **Step 1:** At the start of every run (first, retry, vote) the requested protocols go through `Protocols.allowed` with who is there, their saved profiles, the difficulty and the current week; the result is published and fixed for the run.
- [ ] **Step 2:** Hand `modifiers` to the wave count (before `capWave`), the elites, move speed only (not attacks), every damage an enemy does to a player (one place: the `hurt` that `EnemyService` is given), the healing drop, and the revive channel (after the perk's reduction; `ReviveSeconds` shows it).
- [ ] **Step 3:** Pay: `payout` gets the bonus; `clears` goes up once per run won, for whoever is there; the 300 is written in the same profile update as the payment that crosses floor 3, with `weeklyTrial = week`.
- [ ] **Step 4: Run** the full check. Expected: exit 0. Tests for whatever rule is pure (`Elites.countForWave` with extra elites from floor 1, move speed without attack speed).

### Task 3: Choosing them, and seeing them

**Files:**
- Modify: `src/shared/core/Net/{Remotes,Contract}.luau`, `src/server/features/party/PartyService.luau`, `src/server/places/Lobby.luau`, `src/client/features/party/ui/HubPartyUi/{init,HubState,SquadPanel}.luau`, `src/client/features/run/ui/RunResult.luau`, `src/client/features/combat/ui/CombatHud/SectorHeader.luau`
- Create: `src/client/features/party/ui/HubPartyUi/ProtocolsPanel.luau`

**Interfaces:**
- Consumes: Tasks 1 and 2. Produces: `Player.PartyProtocols` (encoded, what the group will use) and `Player.PartyHasProtocols` (everyone has them).

- [ ] **Step 1:** `SetProtocols` in the Lobby: leader or solo player; the service publishes `Protocols.allowed(...)` again whenever members, difficulty, profiles or the week change, and tells the group once when something turned off.
- [ ] **Step 2:** Panel beside the difficulty: six toggles with name, effect and `+N%`, the total, and the weekly trial as one button with its two names and whether this week's 300 is still to be won. Members see the same without being able to touch it. Locked toggles say `COMPLETA UNA RUN PARA DESBLOQUEAR`, or whose first win is missing in a group.
- [ ] **Step 3:** The Run's header shows the protocols in use; the result screen adds one line for the bonus and one for the trial when there is any.
- [ ] **Step 4: Run** the full check. Expected: exit 0.

### Task 4: Checked and written down

- [ ] **Step 1: Studio, one player:** each protocol measured on and off (wave size, elites, walk speed, damage taken, heal drop, revive time), Horda on Zona Muerta with the live enemy count sampled through a wave, the bonus on the result screen, the 300 once and not twice, the panel at 844×390, 667×375, 390×844 and 1096×623.
- [ ] **Step 2: Docs:** `docs/{progression,hub-and-party,run,net-contract}.md`, a section on protocols in `docs/run.md`, GDD (built), roadmap `RP-33` with what remains.
