# RP-04 Saved Profiles Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each player has one saved profile that follows them Lobby → Run → Lobby, is never overwritten by a failed load, and tells the player when a session will not be saved.

**Architecture:** The session lock, retries, autosave and shutdown flush come from the ProfileStore library (`lm-loleris/profilestore@1.0.3`). `ProfileSchema` (pure, shared) decides what a profile looks like and whether a loaded one can be trusted. `ProfileService` (server, both places) is the only module that touches the library; everything else reads and changes profiles through it.

**Tech Stack:** Luau `--!strict`, Rojo, Wally server dependency, React (`UI.mount`), Lune self tests, Node smoke script.

**Spec:** `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage A), `plans/roadmap.md` (`RP-04`), `plans/gdd/progression.md` (Persistencia).

## Decisions

| Decision | Why |
|---|---|
| ProfileStore library, not our own lock | Same mechanism the roadmap describes (`UpdateAsync` lock, backoff, autosave, `BindToClose`), already proven, Apache-2.0. A trial copy of this repo builds both places and passes `types`, `globals` and `audit` with it |
| Our module is `ProfileService.luau`, not `ProfileStore.luau` as the roadmap says | The library already has that name |
| The profile is released when the player leaves, not before the teleport | A failed teleport then needs no repair. The cost is a possible 5 s wait in the Run if it asks before the Lobby lets go; Task 6 measures it |
| One load limit of 60 s in both places | After a server crash the library needs about 45 s to take over the old lock. A shorter limit would tell a player with a healthy profile that nothing will be saved |
| Control settings stay in their own store | `ControlSettingsService` already saves them. `RP-10` decides whether to move them; adding a field later needs no migration |
| No kick when a session is lost | The player keeps playing with the friends they are with; the session becomes "unsaved" and says so |

## Global Constraints

- Work on `develop`. **Never commit, push, publish or open a PR**: each task ends with files changed and checks passing, and the developer drives git. Leave `CLAUDE.md` and `.dev.project.json` alone.
- `--!strict` in every new file; `scripts/type-baseline.json` stays `{}`.
- Data store `Profiles_v1`, key `player_{UserId}` (a fixed pattern, so Roblox can automate erasure requests).
- Only permanent state is saved. Nothing earned inside a run.
- "A Run never starts combat with a profile that is still loading."
- "If it cannot load, the player plays without bonuses, is told nothing will be saved, and nothing is overwritten."
- Attribute names come from `shared/core/Attr`; tunables from `Config`. Player-facing text is Spanish. `Makefile` and `make.ps1` stay in step.
- Run the check targets side by side: `make -j4 --output-sync=target check`.

## Review Focus

1. **A server running older code opens a profile written by newer code** (rollback, or one place published before the other): refused, left untouched, session unsaved. → Task 2 test.
2. **A saved field has the wrong type:** refused, not reset to zero. → Task 2 test.
3. **The data store never answers:** the player is playing within 60 s, and a late answer is released, not adopted. → Task 3 probe.
4. **A save silently fails:** `saveAsync` returns `false` after 30 s instead of hanging. → Task 3 probe.
5. **Someone presses INICIAR RUN while a teammate's profile is loading:** the run waits, then starts once. → Task 5 probe.

---

### Task 1: Install the library as a server-only package

**Files:**
- Modify: `wally.toml`, `wally.lock` (by `wally install`), `.gitignore`, `lobby.project.json`, `run.project.json`, `Makefile:114-127,162`, `make.ps1:264-290`, `.github/workflows/ci.yml:40`, `.github/workflows/publish.yml:58` (comments only: `wally install` already fetches both folders), `docs/places.md:52,98`, `README.md:33`

**Interfaces:**
- Produces: `ServerScriptService.ServerPackages.profilestore`, present in both places, never replicated to clients.

- [ ] **Step 1:** In `wally.toml` add:

```toml
[server-dependencies]
# Session-locked player saves. Server realm, so it lands in ServerPackages/ and never reaches a
# client. See docs/persistence.md.
profilestore = "lm-loleris/profilestore@1.0.3"
```

- [ ] **Step 2:** In both project files mount `"ServerPackages": { "$path": "ServerPackages" }` beside `Server` under `ServerScriptService`, and add `"ServerScriptService/ServerPackages"` to `syncbackRules.ignoreTrees`. Add `/ServerPackages/` to `.gitignore`.
- [ ] **Step 3:** `Makefile`, `Packages` rule: also run `wally-package-types --sourcemap $(SOURCEMAP) ServerPackages/`. Give `test` the `Packages` prerequisite: today `make -j4 check` fails on a fresh checkout because the `layout` and `ui` suites start before the packages exist. Mirror both in `make.ps1` (`Invoke-PackagesTarget`, `Invoke-TestTarget`).
- [ ] **Step 4:** Update the two docs lines and the two workflow comments to name `ServerPackages/`.
- [ ] **Step 5:** Run `make packages && make -j4 --output-sync=target check`. Expected: ends with `OK — both places build.`, `wally.lock` lists `lm-loleris/profilestore` `1.0.3`, and `git status` does not list `ServerPackages/`.

### Task 2: What a profile is, and when to refuse one

**Files:**
- Create: `src/shared/features/progression/ProfileSchema.luau` (beside `Progression`, whose type it holds), `src/shared/core/Config/Persistence.luau`
- Modify: `src/shared/core/Config/init.luau` (`PARTS`)
- Test: `ProfileSchema.selfTest` (found automatically by the `shared` suite)

**Interfaces:**
- Consumes: `Progression.Profile`, `Progression.emptyProfile()`.
- Produces:

```luau
export type ProfileData = {
	version: number,
	revision: number, -- raised by saveAsync and the smoke test; proves which copy a server loaded
	progression: Progression.Profile, -- nested, so Progression.buy can replace it whole
	blessings: { charges: { [string]: number }, armed: { [string]: string } }, -- armed: slot -> blessing id
	boostEndsAt: number, -- os.time(), 0 = none
	groupRevives: number,
	feats: { [string]: boolean },
	weeklyTrial: number, -- last week paid, 0 = none
	purchaseIds: { string },
}
export type Fault = "newer" | "malformed"
ProfileSchema.VERSION = 1
ProfileSchema.empty(): ProfileData
ProfileSchema.copy(data: ProfileData): ProfileData -- deep
-- The usable copy of a loaded profile, or why it cannot be used. Never changes `raw`.
ProfileSchema.prepare(raw: any, version: number?, steps: { [number]: (any) -> () }?): (ProfileData?, Fault?)
```

  `Config.PROFILE_STORE = "Profiles_v1"`, `PROFILE_LOAD_SECONDS = 60`, `PROFILE_SAVE_CONFIRM_SECONDS = 30`, `PROFILE_NOTICE_DELAY = 4`, `PROFILE_NOTICE_SECONDS = 10`.

- [ ] **Step 1: Write the failing test.** `version` and `steps` default to `VERSION` and the real step table; the test injects its own to exercise migration while version 1 has none.

```luau
local fresh = ProfileSchema.prepare(ProfileSchema.empty())
assert(fresh and fresh.progression.currency == 0 and fresh.version == ProfileSchema.VERSION, "an empty profile is valid")

local old: any = { version = 1, progression = { currency = 90, nodes = { vitality_1 = true } }, later = { 7 } }
local filled = ProfileSchema.prepare(old)
assert(filled and filled.progression.currency == 90 and filled.progression.nodes.vitality_1, "saved values survive")
assert(filled.groupRevives == 0 and next(filled.progression.perks) == nil, "a field added later starts empty")
assert((filled :: any).later[1] == 7, "a field this build does not know is kept")
assert(old.groupRevives == nil and filled.progression ~= old.progression, "the loaded table is never changed")

local function fault(change: (any) -> ()): string?
	local data: any = ProfileSchema.empty()
	change(data)
	return select(2, ProfileSchema.prepare(data))
end
assert(fault(function(d) d.version = ProfileSchema.VERSION + 1 end) == "newer", "an older server refuses a newer profile")
assert(fault(function(d) d.version = "1" end) == "malformed", "a version must be a whole number")
assert(fault(function(d) d.progression.currency = "90" end) == "malformed", "currency is a number")
assert(fault(function(d) d.progression.currency = -1 end) == "malformed", "currency is never negative")
assert(fault(function(d) d.progression.nodes = { vitality_1 = 1 } end) == "malformed", "owned means true")
assert(fault(function(d) d.blessings.charges = { edge = 0.5 } end) == "malformed", "charges are whole")
assert(fault(function(d) d.purchaseIds = { 5 } end) == "malformed", "purchase ids are strings")
assert(select(2, ProfileSchema.prepare("x")) == "malformed", "a profile is a table")

local steps = { [1] = function(d: any) d.groupRevives = 3 end }
local moved = ProfileSchema.prepare(ProfileSchema.empty(), 2, steps)
assert(moved and moved.version == 2 and moved.groupRevives == 3, "each step runs once, then the version moves")
local broken = { [1] = function() error("x") end }
assert(select(2, ProfileSchema.prepare(ProfileSchema.empty(), 2, broken)) == "malformed", "a failed step refuses")
```

- [ ] **Step 2:** Run `make test ONLY=shared`. Expected: FAIL, `ProfileSchema` functions missing.
- [ ] **Step 3:** Implement. Order inside `prepare`: deep copy → version check → steps `version .. current-1` in `pcall` → fill fields missing against `empty()` → validate. Numbers other than `version` must be finite, whole and `>= 0`. Comment on `VERSION`: **raise it only when the meaning of an existing field changes**; a new field needs no bump, and a bump locks out every server still on the old build.
- [ ] **Step 4:** Run `make test ONLY=shared` and `make test ONLY=core` side by side. Expected: both `OK`, with `features/progression/ProfileSchema` listed.

### Task 3: The service both places share

**Files:**
- Create: `src/server/features/persistence/ProfileService.luau`, `docs/persistence.md`
- Modify: `src/shared/core/Attr.luau` (`Attr.Player.ProfileStatus`), `src/server/places/Lobby.luau`, `src/server/places/Run.luau`, `docs/README.md`

**Interfaces:**
- Consumes: Tasks 1 and 2; `LogSink.record`.
- Produces:

```luau
ProfileService.start(deps: { record: Record })
ProfileService.forget(player: Player)
ProfileService.isSettled(player: Player): boolean -- false while loading, and before we have seen them
ProfileService.read(player: Player): ProfileSchema.ProfileData? -- nil unless ready; do not change it
-- All or nothing. False when the profile is not ready or `change` errored. `change` must not yield.
ProfileService.update(player: Player, change: (ProfileSchema.ProfileData) -> ()): boolean
-- True once a save holding everything changed so far is confirmed. Yields; false after
-- PROFILE_SAVE_CONFIRM_SECONDS.
ProfileService.saveAsync(player: Player): boolean
```

  `Attr.Player.ProfileStatus`: `"loading" | "ready" | "unsaved"`. Log area `persistence`: `loaded` (`userId`, `loadMs`, `revision`), `load-failed` (`userId`, `reason` = `timeout | refused | newer | malformed | error`), `session-lost`, `update-failed`, `save-unconfirmed`.

- [ ] **Step 1:** Implement loading.
  - Set `loading`, then start our own 60 s timer. The library's `Cancel` is only read between requests, so a request that never returns would otherwise hold the player forever.
  - Call `store:StartSessionAsync(key, { Cancel = ... })` in `pcall`. `Cancel` is true once this load is no longer the current one, or is no longer `loading`.
  - If a session arrives after that, `EndSession()` it and stop.
  - Run `ProfileSchema.prepare(session.Data)`. On a fault, `EndSession()` **without assigning `session.Data`**: ending a session writes `Data` back, so an untouched table is what keeps the saved profile intact. On success assign the copy, call `AddUserId`, set `ready`.
- [ ] **Step 2:** Implement the rest.
  - `update` runs `change` on `ProfileSchema.copy(session.Data)` and swaps it in; if `session.Data` is no longer the table it copied, `change` yielded: throw it away, record `update-failed`, return `false`.
  - `saveAsync` raises `revision`, calls `Save()`, and waits until `LastSavedData.revision` reaches it, checking on every `OnAfterSave` and at the deadline. Never `OnAfterSave:Wait()`: a failed save does not fire it.
  - `OnSessionEnd` on a current, ready player sets `unsaved` and records `session-lost`, except while `ProfileStore.IsClosing`.
  - `forget` drops the player's entry **before** `EndSession()`, so leaving never looks like a lost session.
  - The library's generic types fail `--!strict`. Declare a local `Session` type with only the members used here and hold the store as `any`; this file is the only place that does so.
- [ ] **Step 3:** Wire it. Call `ProfileService.start` right after `SelfTests` in both places. Call `ProfileService.forget(player)` **last** in both `PlayerRemoving` handlers, with the comment that a feature may still write to the profile on the way out (`RP-05` pays early leavers there).
- [ ] **Step 4:** Write `docs/persistence.md`: the API above, the lock and how it crosses the teleport, the three statuses, the version rule, reading `make logs ARGS="--area persistence"`, and the manual erasure template (`Profiles_v1`, `player_{UserId}`, set per universe in Creator Hub). Add its row to `docs/README.md`.
- [ ] **Step 5:** Run `make -j4 --output-sync=target check`. Expected: exit 0.
- [ ] **Step 6: Probe in Studio**, in throwaway copies built into the scratchpad, never the saved places. Set `PROFILE_LOAD_SECONDS = 5` and `PROFILE_SAVE_CONFIRM_SECONDS = 5` in each copy, and add a server `Script` that requires `ProfileService` and prints results (the MCP's own `require` gets a separate copy of the module).

| Copy | Change to the library in that copy | Expected |
|---|---|---|
| A | none (an unpublished file uses in-memory data) | `ready`; `update` adding 60 Cenizas is `true` and `read` shows 60; an `update` that errors is `false` and still shows 60; `saveAsync` is `true` |
| B | `StartSessionAsync` starts with `task.wait(8)` and then `params = nil`, so it answers late and ignores `Cancel` | `unsaved` at 5 s; `update` is `false`; still `unsaved` at 10 s; the session that arrived late is not active |
| C | `Profile:Save` does nothing | `saveAsync` is `false` after 5 s |

### Task 4: Tell the player

**Files:**
- Create: `src/client/features/persistence/ui/ProfileNotice.luau`
- Modify: `src/client/places/Lobby.luau`, `src/client/places/Run.luau`, `plans/gdd/ui.md`, `docs/ui-design-system.md` (Toast)

**Interfaces:**
- Consumes: `Attr.Player.ProfileStatus` through `hooks.useAttribute`.
- Produces: `ProfileNotice.start()`, called in both client places after `Layout.start()`.

- [ ] **Step 1:** Build it on the Toast rules (one line, `ui.Panel` with a left accent, `BODY_FONT`), `displayOrder = 56`, top centre at 24% of the room height so it clears the upgrade banner, which may use the top 22%. It is a `Frame`, so it takes no input.

| Status | Shown | Accent | Text |
|---|---|---|---|
| `loading` | after `PROFILE_NOTICE_DELAY`, until it settles | `KINETIC` | `Cargando tu progreso…` |
| `unsaved` | for `PROFILE_NOTICE_SECONDS` | `EMBER` | `No pudimos cargar tu progreso. Lo que ganes en esta sesión no se guardará.` |
| `ready` | nothing | | |

- [ ] **Step 2:** Add the notice to `plans/gdd/ui.md` (Spanish) and the 10 s exception to the Toast section.
- [ ] **Step 3:** Run `make -j4 --output-sync=target check`, then open copy B from Task 3 in both places at 1920×1080 and 667×375. Expected: loading text at 4 s, warning at 5 s, gone at 15 s, and no overlap with the starter cards.

### Task 5: A run waits for every profile

**Files:**
- Modify: `src/server/features/run/RunDirector.luau:607-621,835-859,889-928`, `src/server/places/Run.luau`, `docs/run.md:42`, `docs/places.md`

**Interfaces:**
- Consumes: `ProfileService.isSettled`.
- Produces: `RunDirector.start` dependency `isProfileSettled: ((Player) -> boolean)?` (absent means settled); local `launchOnceSettled()`.

- [ ] **Step 1:** Add `launchOnceSettled()`: remember `runGeneration` and `flow.status`, wait in 0.2 s steps until every player in `Players:GetPlayers()` is settled, then call `launchFreshRun()` only if both are unchanged. A second call while one is waiting does nothing. It needs no limit of its own: `ProfileService` settles everyone within 60 s.
- [ ] **Step 2:** Use it in place of `launchFreshRun()` in `startRun`, `retryRun` and `scheduleArrivalStart`. The admin debug path stays direct.
- [ ] **Step 3:** Update both docs, then run `make -j4 --output-sync=target check`. Expected: exit 0.
- [ ] **Step 4: Probe in Studio** with copy B of the Run. Fire `StartRun` twice at 1 s. Expected: `RunState` stays `preparing` until 5 s, becomes `fighting` once, and floor 1 room 1 is built once. In copy A it starts within 0.5 s. After a defeat, `RetryRun` starts at once.

### Task 6: Prove it crosses the two places

**Files:**
- Modify: `src/server/features/travel/SmokeService.luau`, `src/server/places/Lobby.luau`, `src/server/places/Run.luau`, `scripts/smoke-teleport.mjs`, `docs/places.md` (The smoke test), `plans/roadmap.md` (`RP-04`)

**Interfaces:**
- Consumes: `ProfileService.update`, `persistence/loaded`.
- Produces: `updateProfile: (Player, (any) -> ()) -> boolean` in the deps of `SmokeService.startLobby` and `startRun`.

- [ ] **Step 1:** Just before the launch and just before the return, the smoke test raises `revision` by 1 through `updateProfile` **without saving**. Only the save made on leaving can carry it, so this tests the handover itself. It grants nothing, and `SmokePlan` already refuses in production.
- [ ] **Step 2:** The script also reads the final Lobby's records, and checks: `persistence/loaded` in Lobby, Run and Lobby with `revision` `n`, `n+1`, `n+2`; no `load-failed` or `session-lost`; and it prints the three `loadMs`.
- [ ] **Step 3:** Run `make -j4 --output-sync=target check` and `node --check scripts/smoke-teleport.mjs`. Expected: exit 0.
- [ ] **Step 4: Ask the developer before this step: it publishes to the develop experience.** `make publish-dev`, then `make smoke-teleport` twice (`ENV_FILE` points at the main checkout's `.env`). Expected: both pass, and the second run's first `revision` equals the first run's last. That covers saving on leave, server shutdown and rejoining.
- [ ] **Step 5:** If the Run's `loadMs` is over 2000 in either run, it lost the race with the Lobby's release: call `ProfileStore.SetConstant("FIRST_LOAD_REPEAT", 1)` in `ProfileService.start`, say why in a comment, and repeat Step 4.
- [ ] **Step 6:** In the roadmap, rename the file, record the measured `loadMs`, and tick `RP-04` only if Step 4 passed; otherwise mark it `[~]` and say what is missing. The "purchase in between" check needs something to buy, so move it to `RP-05` (tree) and `RP-34` (Robux).

## Not in this plan

Earning or spending Cenizas (`RP-05`), applying bonuses (`RP-06`), receipts (`RP-34`), a write kill switch (`RP-19`).
