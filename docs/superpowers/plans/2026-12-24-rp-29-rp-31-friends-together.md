# Friends Stay Together (RP-29, RP-30, RP-31) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A party plays several runs in a row without having to form itself again.

**Architecture:** The launch tells the Run which Lobby server the party left. The Run sends people back there with one teleport and a *return ticket* (who was in this Run), and the Lobby puts together those whose tickets agree. At the end of a run each player votes between another run and the Lobby; the vote is a pure module, driven by one server module beside `RunDirector` and shown through attributes. Titles are picked by a pure function from counters the server keeps.

**Tech Stack:** Luau `--!strict`, `TeleportService`, React + Charm.

**Spec:** `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage B), `plans/gdd/systems.md` (Seguir juntos después de la run), `docs/places.md`, `docs/hub-and-party.md`, `docs/run.md`; roadmap `RP-29`, `RP-30`, `RP-31`.

## Global Constraints

- Teleport data passes through the client: it is a hint. A ticket only ever joins players **whose tickets name the same run and who list each other**. No other power comes from it.
- A run still starts from a place file in Studio, and `ReturnToHub` with no Lobby to go to still resets to the Run's own start screen.
- What a run owes is paid **before** a teleport starts (`payLeaver`), as today.
- `Config.REPLAY_VOTE_SECONDS = 30`. Party size `Config.PARTY_MAX_PLAYERS` (4).
- Solo, both buttons act at once and there is no countdown.
- State goes to the client by attributes registered in `shared/core/Attr`. No new client→server remote: `RetryRun` and `ReturnToHub` are the two answers.
- Player-facing text in Spanish. No cross-feature requires; `places/*.luau` wires. Files under ~1,000 lines, functions under ~100. Pure rules have a `selfTest` with an injected clock.

## Review Focus

- A forged ticket (someone else's run id, a list with strangers) joins nobody, and does not stop the real group from finding each other.
- The home Lobby is full or closed: the group goes to a public one in **one** teleport, not one each; and a trip that keeps failing ends in a message, not in a silent button.
- Somebody presses nothing, leaves the game mid-vote, or presses *Volver* twice.
- Nobody who chose the Lobby is carried into the next run, and the next run is scaled to who stayed.
- The party leader returns last, after a launch, or never.

---

### Task 1: The return ticket and regrouping, as pure rules (`RP-29`)

**Files:** Modify `src/shared/features/travel/TravelPlan.luau`, `src/shared/features/party/PartyRules.luau`, `src/shared/core/Config/Hub.luau`

**Interfaces — produces:**
- `TravelPlan.Launch` and `PartyRules.LaunchPayload` gain `privacy: string?`; `lockForRun` fills it for a party.
- `TravelPlan.launchData(launch, sentAtMs, smoke, lobbyJobId: string?)`; `Arrival` gains `lobbyJobId: string?`, `leaderId: number?`, `privacy: string?`. A job id is only accepted as a string of at most 64 characters of `[%w%-]`.
- `TravelPlan.Ticket = { runId: string, leaderId: number, privacy: string, difficulty: string, members: { number } }`, `members` oldest first.
- `TravelPlan.ticketFor(runId: string, arrivals: { { userId: number, arrival: Arrival } }, difficulty: string): Ticket?`: from the players the Run itself saw, in the order of the launch roster and then of arrival. Leader and privacy come from the first arrival whose `leaderId` is among them, else the first player leads and the group is `private`. `nil` for fewer than 2 players.
- `TravelPlan.homeServer(arrivals): string?`: the leader's `lobbyJobId`, else the first one present.
- `TravelPlan.returnData(ticket: Ticket?, sentAtMs: number): { [string]: any }` under the key `returned`; `TravelPlan.parseTicket(teleportData: any): Ticket?`: `nil` unless every field has its type, there are 2 to `PARTY_MAX_PLAYERS` distinct members, and `leaderId` is one of them.
- `TravelPlan.nextAttempt(result: string, attempt: number, toHome: boolean): { toHome: boolean, delay: number }?`: `GameFull`, `GameEnded`, `GameNotFound`, `Unauthorized` go to a public server at once (`nil` if already public, except `GameFull`, which tries again); `Flooded` waits 15 s and `Failure` 1 s, same target, and the second `Failure` at home gives up on home; `IsTeleporting` is `nil`; never more than `Config.RETURN_ATTEMPTS = 4`.
- `PartyRules.reunite(state, userId: number, ticket: Ticket, now: number): (Party?, string?)` (define the ticket type in `PartyRules` with the same shape). `State` gains `returns: { [userId]: { ticket, at } }` and `Party` gains `reunion: { runId: string, order: { number }, leaderId: number, settlesAt: number }?`.
  - Refuses `not_listed` when `userId` is not in the ticket, `in_party` when they already have one.
  - *Allies*: others in `returns` with the same `runId` who list `userId` and whom `userId`'s ticket lists.
  - Joins the party of an ally if an ally **leads** it, it is not locked and has room (`party_full` otherwise). Else, with allies who have no party, creates one with them in ticket order. Else waits: returns `nil, "waiting"`.
  - Difficulty and privacy of a new party are the ticket's, validated.
  - Until `settlesAt` (first two + `Config.REUNION_SETTLE_SECONDS = 20`) the members keep the ticket's order and the ticket's leader leads as soon as they are in. After it, newcomers go last and leadership does not move.
  - `returns[userId]` is cleared when they leave or are kicked from a party, leave the server, or launch.

- [ ] **Step 1:** `TravelPlan.selfTest`: a ticket survives the round trip; forged ones are `nil` (wrong types, 1 or 5 members, duplicates, leader not listed, a 65-character or punctuated job id dropped); `ticketFor` with a leader who left before the end, and solo; every row of `nextAttempt`, including that attempt 4 is the last. RED, then implement.
- [ ] **Step 2:** `PartyRules.selfTest`: two return, a party forms with the ticket's leader, difficulty and privacy; the leader arrives third inside 20 s and leads; arrives after 20 s and does not; one alone waits without a party; a forged ticket with the right run id joins nobody and the real pair still meets; a ticket listing someone who does not list back; an ally in a stranger's party is not followed; an ally who opened their own party is; the party is full; the party has launched (locked) and the next two to return make their own; kicked, then another returns: not paired. RED, then implement.
- [ ] **Step 3:** `make test ONLY=shared`, `make types`; stage.

### Task 2: The trip back (`RP-29`)

**Files:** Modify `src/server/features/travel/Travel.luau`, `src/server/features/party/PartyService.luau`, `src/server/places/{Lobby,Run}.luau`, `src/server/features/run/RunDirector/init.luau`, `src/shared/core/Attr.luau`; split `Travel` into a folder module if the return makes it unwieldy

**Interfaces — produces:**
- `Travel.launchParty` sends `game.JobId` as `lobbyJobId`.
- `Travel.returnToLobby(players: { Player }): (boolean, string?)`: one teleport with `ServerInstanceId` = home when known, and the ticket as data. `"unavailable"` as today.
- Failures (a `TeleportAsync` error, or `TeleportInitFailed` per player) go through `TravelPlan.nextAttempt`. Failures of the same trip within 1 s are retried in **one** teleport. A player whose trip is over for good gets `Attr.Player.ReturnTrip = "failed"`; it is `"going"` from the first attempt and `""` once a new run starts.
- `PartyService.reunite(player: Player, ticket)`, called by the Lobby's wiring for each player who joins with a ticket (`Travel.ticket(player)`), after `PartyService.start`. A player who waits alone gets the ticket's difficulty as their solo difficulty. A party that forms notifies its members once: `Tu grupo sigue junto.`
- `RunDirector`'s `onReturnLobbyRequest` takes `{ Player }`.

- [ ] **Step 1:** implement. `TeleportInitFailed` gives `(player, result, message, placeId, options)`; the launch's failures and the return's must not be confused (the Lobby only launches, the Run only returns).
- [ ] **Step 2:** records through `LogSink`: `travel/returned` (server id, count, home or public), `travel/return-failed`, `party/reunited` (run id, count).
- [ ] **Step 3:** the smoke test still passes its offline parts; its final Lobby may now be the same server. `make check`; stage.

### Task 3: The vote (`RP-30`)

**Files:** Create `src/shared/features/run/ReplayVote.luau`, `src/server/features/run/RunDirector/ReplayBoard.luau`; modify `RunDirector/init.luau`, `src/shared/core/Attr.luau`, `src/shared/core/Config/` (where the run's tunables are), `src/server/places/Run.luau`

**Interfaces — produces:**
- `ReplayVote.open(userIds, now): State`, `choose(state, userId, "again" | "leave"): (State, "leaveNow"?)`, `remove(state, userId): State`, `resolve(state, now): { again: { number }, leave: { number } }?`. `resolve` answers once everyone has chosen or the time is over; whoever did not answer is in `leave`. With one player there is no deadline. A second `leave` is `leaveNow`; `again` after `leave` changes the vote back.
- `ReplayBoard` (gets `ctx` like `BlastDoor`): opens when the run ends, closes when it starts or resets, and on the result: sends `leave` back in one trip, waits until they are gone (at most `Config.REPLAY_DEPART_SECONDS = 20`, and no longer than their trips are being tried), then launches with those who stayed. With nobody staying it only sends them.
- `Attr.World.ReplayEndsAt` (server time, 0 for none), `Attr.Player.ReplayChoice` (`""`, `"again"`, `"leave"`).
- `RetryRun` and `ReturnToHub` are votes while the run is over. Mid-run and while preparing, `ReturnToHub` leaves at once, as today.

- [ ] **Step 1:** `ReplayVote.selfTest`: everyone stays; a split; nobody answers; one leaves the game mid-vote and that completes it; the last one leaves; second press; changing one's mind; solo acts at once and has no deadline; 29.9 s against 30 s. RED, then implement.
- [ ] **Step 2:** `ReplayBoard` and the wiring. The finished run is paid before the vote opens (`payRun`), and the next one only starts through `launchOnceSettled`. A late join during the vote is part of it.
- [ ] **Step 3:** `make check`; stage.

### Task 4: Titles (`RP-31`)

**Files:** Create `src/shared/features/run/RunTitles.luau`, `src/server/features/run/RunTally.luau`; modify the services that report (`CombatService`, `ReviveService`, `StyleService`) only by calling an injected function, `src/server/places/Run.luau`, `src/shared/core/Attr.luau`

**Interfaces — produces:**
- `RunTitles.Counters = { damage: number, kills: number, parries: number, revives: number, style: number, bossDamage: number }`.
- `RunTitles.pick(counters: { [number]: Counters }): { [number]: string }` → title ids. Greedy on each player's **share** of the group's total for a counter, highest first; ties by the order of the list, then the lower user id. Nobody gets a title for a counter at 0. Whoever is left gets one of the neutral ones, in order.
- `RunTitles.text(id): (string, string)` → name and line:

| id | From | Name | Line |
|---|---|---|---|
| `revives` | revives | **Mano Tendida** | Quien más compañeros levantó |
| `parries` | parries | **Muro Vivo** | Quien más golpes desvió |
| `bossDamage` | bossDamage | **Azote de Jefes** | Quien más castigó a los jefes |
| `style` | style | **Danza de Acero** | El estilo más alto |
| `kills` | kills | **Segador** | Quien más enemigos derribó |
| `damage` | damage | **Filo Incansable** | Quien más daño hizo |
| `steady` | — | **Paso Firme** | Llegó hasta el final |
| `loyal` | — | **Lealtad de Hierro** | No soltó al grupo |
| `witness` | — | **Testigo de la Purga** | Lo vio todo de cerca |
| `ember` | — | **Brasa Encendida** | Mantuvo vivo el fuego |

- `RunTally`: `add(player, counter, amount)`, `reset()`, `forget(player)`, `publish()` sets `Attr.Player.RunTitle` when the run ends. Damage counts what an enemy really lost, never overkill.

- [ ] **Step 1:** `RunTitles.selfTest`: 1 to 4 players, everybody gets one and none repeats; ties; all zeros give the neutral ones; the best at two things leaves the second for the next. RED, then implement.
- [ ] **Step 2:** the counters, each from the one place that already decides the event. Reset with the run.
- [ ] **Step 3:** `make check`; stage.

### Task 5: The result screen (`RP-30`, `RP-31`)

**Files:** Modify `src/client/features/run/ui/RunResult.luau`; create `src/client/features/run/ui/ReplayPanel.luau` (hook-free)

- [ ] **Step 1:** in a group, a panel between the stats and the buttons with one row per player: name, title, and `ELIGIENDO…` / `LISTO` / `VUELVE AL LOBBY` (never colour alone). Solo, only the player's own title, on the plate's header. Buttons in a group: `OTRA VEZ JUNTOS` with the seconds left, and `VOLVER AL LOBBY`, which after being chosen reads `SALIR YA`. Solo they keep `REINTENTAR RUN` and `VOLVER AL LOBBY`.
- [ ] **Step 2:** `ReturnTrip`: `going` disables both buttons with `VIAJANDO…`; `failed` says `No se pudo volver al Lobby. Inténtalo de nuevo.` next to the button and enables it.
- [ ] **Step 3:** the plate's height rules hold (`plateLayout`): the buttons are always in view, the middle scrolls. Rows of 4 with 20-character names at 667×375 and 390×844. The countdown is a binding. `make check`; stage.

### Task 6: Studio check and docs (controller)

- [ ] **Step 1:** Studio, one player: solo buttons, `ReturnTrip` failed and going (attributes), a pretend group of 4 for the layout at six sizes, a run restarted twice in a row and paid each time. With a local server of 2 players if the machine allows: vote together, split, nobody answers.
- [ ] **Step 2:** `docs/places.md`, `docs/hub-and-party.md`, `docs/run.md`, `docs/net-contract.md` if it lists the remotes' meaning, `plans/gdd/systems.md` (built, titles), `plans/gdd/ui.md`, roadmap to `[~]`.
- [ ] **Step 3:** `make check`, commit, final whole-branch review. A published check with 2 accounts remains and says so.
