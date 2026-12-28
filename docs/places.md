# Places: the Lobby, the Run, and who owns what

The game is one universe with two places. The **Lobby** is the start place: players arrive,
form a party, pick a difficulty. The **Run** is where a party fights, on a reserved server of its
own. Each has its own wiring, its own controls and its own world, over one shared `src/`.

| | Lobby | Run |
|---|---|---|
| Project file | `lobby.project.json` | `run.project.json` |
| Studio-owned files | `places/lobby/` | `places/run/` |
| Server wiring | `src/server/places/Lobby.luau` | `src/server/places/Run.luau` |
| Client wiring | `src/client/places/Lobby.luau` | `src/client/places/Run.luau` |
| World | `Workspace.World`, authored in Studio | `Workspace.Maps` in Studio; `WorldBuilder` clones one per room |
| Controls | Roblox's default character controls, plus the party screen | `CombatInput` and the combat HUD |
| Mounts `assets/models/` | no | yes |

The in-fiction name for what happens in the Lobby is still "the hub" (`HubService`,
`HubPartyUi`, the `ReturnToHub` remote). *Lobby* and *Run* are the names of the places.

## How a place knows which one it is

Each project stamps a `Place` attribute on `ReplicatedStorage` (`Attr.Game.Place`), and
`shared/core/Place.current()` reads it. The two bootstraps do nothing else:

```lua
if Place.current() == Place.LOBBY then
	require(script.Parent.places.Lobby).start()
else
	require(script.Parent.places.Run).start()
end
```

Not `game.PlaceId`: a place id differs per universe and is `0` for a file opened in Studio, so
keying on it makes an unpublished place nothing at all. An unstamped place errors at boot rather
than starting neither.

The code is the same in both places — the Lobby ships `CombatService` and never requires it.
That is deliberate: one `src/`, one sourcemap, one type check, and a feature moves between places
by moving one line in a wiring module. What differs is which modules get started.

**The contract knows the place too.** An entry in `shared/core/Net/Contract` may declare
`place = Place.RUN` or `Place.LOBBY`; one with no `place` is served by both. `Dispatcher.init`
takes the place it is serving, refuses to connect a remote that belongs to the other one, and
`Dispatcher.seal()` — called at the end of each wiring module — errors if a remote this place
serves was never connected. Phases (`fighting`, `standing`) only exist in the Run, and the
contract's `selfTest` asserts a phased remote is a Run remote. See [net-contract.md](net-contract.md).

## Two authorities, travelling in opposite directions

| | Lives in | Authority | How it travels |
|---|---|---|---|
| Code | `src/`, `Packages/`, `ServerPackages/` | git | `make serve` pushes it into Studio |
| Models that code clones | `assets/models/` | their generators / Blender ([assets/README.md](../assets/README.md)) | built into the Run place |
| Blender kit assets | `blender/kits/*.blend` → `assets/kits/` | **Blender** ([kits.md](kits.md)) | `make kits`; built into both places at `ReplicatedStorage.Kits` |
| The world, lighting, anything else under a service | `places/<place>/` and the `$properties` in the project file | **Studio** | `make pull` brings a Studio save back |

A place project mounts every service from `places/<place>/<Service>/` and then the code on top
(`ReplicatedStorage.Shared → src/shared`, and so on). So whatever somebody adds in Studio — a
wall, a `ScreenGui` in `StarterGui`, a sound in `SoundService`, a changed `Lighting.Brightness` —
has a file to land in, and nobody has to register it first.

### The loop

```sh
make place PLACE=lobby        # build lobby.rbxl from places/lobby/ + src/
make serve PLACE=lobby        # live-sync code into it (leave running)
#   ... open the file in Studio, edit the world, Ctrl+S ...
make pull PLACE=lobby         # bring the save back into places/lobby/
git status --short places/lobby lobby.project.json
```

`make dev PLACE=…` is `place` then `serve`. `make places` builds both files.

**`make serve` never serves the place project.** It serves `.serve.<place>.project.json`, which
`scripts/serve-project.luau` writes: the same project with every `places/` mount and every
service `$properties` removed. Serving the place project would make the *files* the authority for
the world — Rojo would put a wall somebody had just moved back where the repo has it the moment
the plugin connected.

**`make pull` runs `rojo syncback` on a copy** under `temp/` (`scripts/pull.luau`), builds that copy,
compares the build with the save, and only then copies the changed files into the repo:

1. **A pull that fails changes nothing.** Syncback writes files as it goes, so run on the repo itself
   a failure halfway left `src/` holding Studio's old scripts.
2. **Unchanged files are left byte for byte.** Rojo stamps a fresh random `Rojo_Id` on every Model
   with a `PrimaryPart` each time, so files are compared with those ids normalised and
   `git status` lists what somebody actually changed.
3. **`src/` is never written.** A place file carries a copy of every script as of when it was built.
   Git owns code; `make pull CODE=1` pulls it for the case where a script really was edited in
   Studio.
4. **What did not come along is listed**, and the pull exits with an error (code 2): an instance or a
   property the repo does not hold afterwards, or a script whose text is in no commit. Until that is
   sorted out the place file is the only copy, and `make place` and `make dev` replace it.
5. **Terrain is saved as a model**, `places/<place>/Workspace/Terrain.rbxm`, once it is sculpted or
   its water is edited. Rojo 7.7 has no syncback for it but does build one from a file.
6. **The Run content manifest is rebuilt** (below), since a map edit can add a mesh.

It cannot see a value Lune cannot read (`Instance.Capabilities`, terrain colours) or a property newer
than Lune's list. A place file built before the project named a service can still be pulled: what the
file does not have is left as it is in the repo.

`make pull-dry` lists what a pull would write and leave behind. `INPUT=<file>` reads a file other
than the default. `make test ONLY=pull` checks all of this with real Rojo.

**A file older than the repo undoes what came after it.** The pull cannot tell a wall somebody removed
in Studio from one a teammate added since the file was built. Pull before you merge, and look for
deletions you did not make in the diff.

### What syncback is told to ignore

`syncbackRules` in each project file:

- `ignoreTrees`: `ReplicatedStorage/Packages` and `ServerScriptService/ServerPackages` (build
  outputs), `ReplicatedStorage/Models` in the Run (generator- and Blender-owned),
  `ReplicatedStorage/Kits` in both (Blender-owned, [kits.md](kits.md)), `Workspace/Terrain` (saved
  separately, above). A kit asset *copied into a map* is the map's and is pulled like any other part
  of it; the server swaps a stale copy for the current asset on boot.
- `ignoreProperties`: the properties Studio adds on every save that mean nothing in a repo
  (`UniqueId`, `HistoryId`, `SerializedOverrides`, `ScriptGuid`, …). Without these a pull of an
  untouched place writes a `.meta.json` next to nearly every script. Anything listed here is lost
  without a word, so a property a designer can set (`ModelStreamingMode`, `LevelOfDetail`,
  `ScaleFactor`) does not belong in it.

- `syncUnscriptable: true`. Without it syncback drops every property a script cannot write —
  `Lighting.Technology` among them — and the next build has no technology at all. Studio then
  "migrates" the place on open: it picks one, rescales `Brightness` (1.55 became 3.03) and zeroes
  `ExposureCompensation`, the place is dirty before anybody touches it, and the next pull writes
  those numbers into the project file. Found the hard way; do not turn it off.

With those, pulling a Studio save of an unedited place changes nothing, and pulling after an edit
changes the files for that edit — both measured, see "What has been verified".

Things syncback decides that are worth knowing before reading a diff:

- A Model with children becomes one `.rbxm`; a Folder becomes a directory; a service's own
  properties are written into the project file's `$properties`.
- A service the project does not name is ignored by syncback. Both projects name every service a
  designer works in; work in another one that can be edited by hand (`TestService`, Avatar Settings)
  is listed as left behind, and the rest is only mentioned. To pull one, add it to both project files
  with a `places/<place>/<Service>` folder holding a `.gitkeep`.
- What the project names inside a service must exist in the place file. That is why the lighting
  effects are files under `places/<place>/Lighting/` and not nodes in the project.
- Rojo keeps a `.gitkeep` in an empty mounted directory itself; do not remove them, a project
  with a missing `$path` does not build.
- Scripts inside a Studio-authored GUI or model stay inside that `.rbxm`. Code that should be
  reviewed belongs in `src/`.

### Where Studio can see the files

`PLACE_DIR` is where `make place` writes and `make pull` reads (default: the repo root). Under
Vinegar's Flatpak sandbox Studio only sees its own data directory, so on Linux:

```sh
export PLACE_DIR=$HOME/.var/app/org.vinegarhq.Vinegar/data/the-complex
```

and open `Z:\home\<you>\.var\app\org.vinegarhq.Vinegar\data\the-complex\lobby.rbxl`.

### Publishing replaces the place

A publish (`rojo upload`) replaces the published place with the repo's. If somebody saved or
published that place from Studio and nobody pulled it, the next publish removes their work, with
nothing in the way. So a by-hand publish is guarded:

- **Each clone remembers the live version of each place it has pulled or published.** The "live
  version" is the place asset's `revisionId` from Open Cloud (`GET /assets/v1/assets/{placeId}`,
  key scope `asset:read`): the newest revision *including unpublished saves*, which is what
  Studio's "Save to Roblox" leaves behind. `make pull` records it afterwards; `make publish-dev`
  and `make upload` record it right after the upload.
- **Before publishing, the live version is compared with the recorded one.** Newer live version:
  the publish **refuses** and says which place, which revision, and how to bring the work in
  (`make pull PLACE=…`). `FORCE=1` turns the refusal into a warning. `publish-dev` checks both
  places before it stamps or uploads anything, so a refusal never leaves one place new and the
  other old.
- **It degrades instead of blocking** where it cannot judge: no recorded version yet (the first
  publish from a clone: it warns, publishes, and records), or a key that cannot read the version
  (it warns and publishes unguarded). A guard that fails closed on a missing scope would just get
  switched off.
- **`make place-version ARGS="show"`** prints recorded against live for both places;
  `ARGS="record --place run"` says "I have looked at what is live" without `FORCE=1`.

Where the record lives: in the clone's git directory (`<git-common-dir>/the-complex-place-versions.json`,
shared by every worktree of the clone, keyed `universe/place`; `PLACE_STATE_FILE=` overrides). Not
tracked: it is a fact about the remote place as *this developer* last saw it, so committing it
would be wrong the moment anybody else published, and it would conflict on every publish. Not in
the working tree either, so `git clean` cannot lose it.

What it cannot do, honestly:

- **It cannot tell Studio from CI.** Open Cloud names the group, not the author, so a CI publish
  of a commit you already have also trips it. `make place-version ARGS="record --place run"` (or
  `FORCE=1`) is the answer once you know the new version is not Studio work.
- **`make pull` records the live version at pull time, not the version of the file you pulled.**
  Pulling a stale save while a newer one exists marks the place as seen. Pull from a fresh save.
- **A save by somebody else in the seconds between your upload and the record** is absorbed into
  your baseline.

**CI is not guarded, on purpose.** `publish.yml` publishes from git on `staging` and `main`: the
repo is the authority for those universes, the runner has no clone state to compare with, and a
guard there would either always pass (nothing recorded) or block every push after a Studio save.
Studio edits to a CI-published place are meant to arrive through `make pull` and a commit before
the next push; that is the discipline the guard enforces for hand publishes, not a thing CI can
check for you.

## The Lobby world

`places/lobby/Workspace/World/` is the whole Lobby: `ComplexHub` (the room, dressed) and `Spawn`.
`HubService.start` only checks that `Workspace.World` and a `SpawnLocation` exist and reports
`lobby/world-missing` / `lobby/spawn-missing` through the log sink if not. Lighting, atmosphere
and colour are the place's own properties. `HubAmbience` flickers the warm `PointLight`s;
`LobbyCollisions` lets players walk through each other.

## The Run world

`places/run/Workspace/Maps/` holds one Model per arena layout, laid out side by side so they can
be edited together. At boot `WorldBuilder.build()` moves `Workspace.Maps` into `ServerStorage` —
clients never receive the unused ones — and clones the room's arena into `Workspace.World` as
before. `Config.FLOORS` still names arenas (`arena = "ComplexArenaCross"`), so a new map is a new
Model in `Maps` plus the rows that use it.

Two things are still code and will disagree with a map edited in Studio until somebody updates
them:

- **`Config.ARENA_LAYOUTS`** lists each arena's obstacles for spawn placement and enemy pathing.
  Move a pillar in Studio and the enemies still path around where it was.
- **`ArenaDressing`** places the Gothic props into each arena at runtime, so a map looks bare in
  Edit mode and dressed in Play.

## Travelling between places

`server/features/travel/Travel` is the only module that teleports. Its pure half is in
`shared/features/travel/`, both with a `selfTest`: `TravelPlan` (where a teleport may go and what its
data may be believed about) and `ReturnTrips` (who is on the way home, and what comes after a failure).

- **Lobby → Run.** `StartRun` reaches `PartyService.requestLaunch`, which calls
  `Travel.launchParty`. It teleports the party to `Environment.id("RUN_PLACE_ID")` with a fresh
  `ReservedServerId` and the launch as teleport data, with this Lobby's server id and the party's
  privacy, for the way back.
- **Arriving.** `Travel.arrival(player)` parses `GetJoinData().TeleportData` through
  `TravelPlan.parseArrival`, which trusts nothing about its shape — teleport data passes through
  the client. `RunDirector` uses it for the difficulty and for the protocols the group asked for, which
  are only a request ([run.md](run.md#containment-protocols)), and starts the run by itself once the
  party is in (`Config.RUN_ARRIVAL_MIN_SECONDS` / `RUN_ARRIVAL_MAX_SECONDS`); the start button is
  only needed with no arrival data (Studio, or a direct join). The start screen shows whenever
  `RunState` is `preparing`, so an arriving party can see it during that wait, and for longer if a
  saved profile is slow to load ([run.md](run.md#waiting-for-saved-profiles)).
- **Run → Lobby.** `Travel.returnToLobby(players)` (`LOBBY_PLACE_ID`), one teleport for everyone who
  leaves together. See [the way back](#the-way-back).
- **No destination.** `TravelPlan.canTeleport` is false when the universe is unpublished
  (`GameId == 0`), the id is unregistered (`0`) or it is this place. The Lobby then answers
  `launchFailed / unavailable`; the Run falls back to resetting to its own start screen, so a
  Run opened alone in Studio is fully playable.

Both ids are per universe and live in `Config.ENV_IDS` ([environments.md](environments.md)).
The develop universe has both (`87370482122621` Lobby, `110709537241356` Run). **Production's
are still `0`: its second place has not been created.**

### The way back

A group goes back to the Lobby server it left, and is put back together there
([hub-and-party.md](hub-and-party.md#back-from-a-run)).

- **Home** is the server the leader left from (`TeleportOptions.ServerInstanceId`), or the first one
  known. The leader is whoever most arrivals name: each client could have written its own.
- **Home is looked up before anybody is sent there** (`OpenLobbies`). A Lobby everybody has left closes,
  which is every solo run and every group that emptied its server, and a teleport to it fails with
  `GameEnded` after Roblox has shown the player an error. Each Lobby keeps its server id in a MemoryStore
  while it is open and takes it out as it closes; a Run that does not find it goes straight to a public
  Lobby and records `travel/home-closed`. If the list cannot be read, home is tried as before.
- **The ticket** is the teleport data home: the Run's server id, the leader, the privacy, the
  difficulty, and everyone this Run saw. That includes players who left earlier, so that early and late
  returners list each other. The protocols are not in it.
- **`Attr.Player.ReturnTrip`** is `"going"` from the request, `"failed"` when the trip is over for good
  and the player can ask again. A `"failed"` is cleared when the player answers "play again", or when
  the next vote opens.
- **Failures are retried**, up to `Config.RETURN_ATTEMPTS` (4) teleports. Failures of one group within
  `RETURN_BATCH_SECONDS` share the next one.

  | Result | Next |
  |---|---|
  | Home is full, gone or refuses | A public Lobby, with everybody of the trip who is still here |
  | A public Lobby is full | Another one, also with everybody |
  | `Flooded` | The same again after 15 s |
  | `Failure`, or an error from the call | The same again after 1 s; from the second attempt on, a public Lobby |
  | `IsTeleporting` | Nothing: another teleport is under way. If that was the one home and it fails too, a public Lobby |
  | Neither gone nor failed in `RETURN_SILENT_SECONDS` (30) | `"failed"` |

- **The group stays together while home is looked up.** The lookup waits for an answer, and a player
  being sent again can be overtaken by it: if another member's failure moves the group on meanwhile,
  that player waits and goes with them. The same when a retry finds home closed while others are still
  on their way there. A teleport that was never made costs no attempt.
- **A player is paid before every attempt**, retries included ([progression.md](progression.md)).
- **A new run does not stop a trip.** The others wait `REPLAY_DEPART_SECONDS` (20) and a trip can take
  longer, so somebody who chose the Lobby can be in the next run for a while: retries go on and take them
  out of it. `RunNotice` tells them, and if the trip fails for good it offers another for
  `RETURN_NOTICE_SECONDS` (15).

Roblox does not document whether a full or closed server fails once per player or once for the group,
nor that `ServerInstanceId` always lands there. The rules are written to work either way; only a
published server can show which one it is.

### What makes the trip short

A teleport is two waits — Roblox starting the destination server, and the client loading what it
shows. Only the second is ours:

- **A fresh GUID as `ReservedServerId`**, not `ReserveServer`: no web call before the teleport.
- **`RunPreloader`** (Lobby client) warms the Run's content while the party forms: every mesh and
  texture id in `assets/models/` and `places/run/` (`src/shared/core/Assets/RunContent.json`,
  written by `make run-content`, checked by `make check`) plus the uploaded sounds and images.
  Each id is preloaded through an instance of the right class — a bare string is fetched as an
  image and fails for everything else.
- **One curtain across the trip.** `src/first/Loader` (ReplicatedFirst) puts the curtain up
  before anything else loads and removes Roblox's default loading screen; `TravelCurtain` hands
  the same curtain to `SetTeleportGui`, and the destination adopts it through
  `GetArrivingTeleportGui`, so the screen does not flash between places.
- **The Lobby does not mount `assets/models/`**, and the Run moves its unused maps out of
  `Workspace` before any client joins.
- **The run starts on arrival**, without a second confirmation.

`Travel` records `travel/arrived` with the trip time (`tripMs`, from a stamp in the teleport
data) through the log sink, so the number can be read with `make logs ARGS="--area travel"`.
Every `make smoke-teleport` run measures one (3.7-3.9 s so far, below).

### The smoke test

Studio cannot teleport, so the only proof the place split still works is a real client on a
published server. `make smoke-teleport` makes that one command (Linux only: it drives Sober, the
Roblox client for Linux, see `scripts/smoke-teleport.mjs`):

```sh
make publish-dev        # the Run, then the Lobby, to the develop universe (below)
make smoke-teleport     # Lobby -> Run -> Lobby with one real client and its saved profile, then PASS/FAIL
```

Run it twice in a row: the second run usually lands in the Lobby server whose client was just killed,
which is a real crash and rejoin. That is how a refused rejoin was found and fixed on 2026-12-23.

How it works, and why it is safe to have in the game:

- **A launch-data hook, not a code patch.** The deep link carries
  `&launchData=smoke-teleport`. The Lobby reads it with `player:GetJoinData().LaunchData`
  (the documented field; launch data is capped at 200 bytes and is user-editable, so it is only
  ever matched exactly), waits `Config.SMOKE_LAUNCH_DELAY` and calls `PartyService.requestLaunch`:
  the real launch path, solo party included. `Travel.launchParty` puts `smoke = true` in the
  teleport data. The Run reads it from the arrival and, `Config.SMOKE_RETURN_DELAY` seconds after
  the player arrives, calls `RunDirector.returnToHub`: the same path as the result screen's
  button. A player who comes back from the Run does not start a second trip.
- **It checks that the saved profile crosses too.** Just before the launch, and again just before
  the return, `SmokeService` raises the profile's `revision` by 1 **without saving**. Only the save
  made on leaving can carry that to the next server, so the three loads must read `n`, `n+1` and
  `n+2` ([persistence.md](persistence.md)). It grants nothing. If the profile is still loading when
  the delay ends, the trip waits for it, up to `PROFILE_LOAD_SECONDS` after the join. If the profile
  cannot be changed, the trip goes on and the script fails.
- **Production refuses, in both places, independently.** The rule is
  `shared/features/travel/SmokePlan` (with a `selfTest` asserting the refusal): the Lobby half
  because a join link is editable by anyone, the Run half because teleport data passes through
  the client. A refusal is recorded as `travel/smoke-refused`. In the develop universe a forged
  flag costs somebody a ride back to the Lobby.
- **Wiring only.** `server/features/travel/SmokeService` reads the live values and sets the two
  timers; the wiring modules only pass it what it calls. It records `travel/smoke-armed`,
  `smoke-launch`, `smoke-run-armed`, `smoke-return`, and `smoke-raised` or `smoke-not-raised` through
  `LogSink`, beside `Travel`'s own `arrived` (with `tripMs`) and the `*-failed` codes.
- **The script** launches Sober at the dev Lobby, reads its stdout for the five events (Lobby
  join, teleport, Run join, teleport, Lobby join) with a timeout per stage. It then reads the
  `travel/*` and `persistence/*` records of exactly those server job ids back from the diagnostics
  DataStore (`scripts/fetch-logs.sh --key`), ignoring records older than the run (Lobby servers are
  reused). The client stays in the final Lobby during that, because leaving would cancel a load
  still running. Sober is always killed, Ctrl+C included. It exits non-zero on any failed check or
  timeout. `SMOKE_TIMEOUT_SCALE=0.1` shrinks the timeouts to watch the failure path.
- **What it says about the profile** (`scripts/lib/smoke-profile.mjs`). It follows one player, the
  one the Run was armed for, so other people in the Lobby do not count. It fails on a `load-failed`,
  a change that was refused, or a `revision` that did not go up by exactly 1, and names the leg that
  lost it. It prints the three `loadMs`. A `session-lost` recorded after `smoke-launch` or
  `smoke-return` is only a note beside them ("released on request") when the next server loaded the
  change: it asked before the old one saw the player leave, which is a normal handover. A
  `session-lost` fails the test before that point, when the change did not arrive, or in the final
  Lobby.
- **It tests what is published.** Run `make publish-dev` first; a Lobby without `SmokeService`
  fails the "launched the party" check with that hint.
- **Needs** `ROBLOX_API_KEY` with `universe-datastores:read` (to read the records) and a graphical
  session. If Sober raises an OS permission prompt (KDE "Remote Control") nobody is there to approve
  it: the first stage times out and says so. A person has to approve it once.
- **Windows:** `make.ps1 smoke-teleport` only says it is Linux only. To do it by hand, publish,
  open the deep link with `launchData=smoke-teleport`, and read
  `make logs ARGS="--area travel --since 10"`, and
  `--all --area persistence --since 10` for the revisions.

### Publishing to the develop universe by hand

`make publish-dev` does what `publish.yml` does on `staging`, for when a change has to be on a
real server now: both places' Studio-edit guard first, then `scripts/stamp-build.sh`, `rojo
upload` of the Run and then the Lobby (four attempts, 45 s apart, as in CI), the stamped
`BuildInfo.json` written back byte for byte afterwards, and each place's new live version recorded.
It refuses anything but the development row of `Config.ENV_IDS` (a production id left in the shell
cannot reach it; `make upload PLACE=lobby|run` is the tool for other universes, takes the same two
variables, and refuses an id that belongs to the other place) and reads the ids from the
environment (`ROBLOX_UNIVERSE_ID`, `ROBLOX_PLACE_ID` for the Lobby, `ROBLOX_RUN_PLACE_ID`) or, when
absent, from that row. The key needs `universe-places:write` to publish and `asset:read` for the
guard. `ENV_FILE=<path>` names a credentials file other than `.env` (a worktree has none).

## What has been verified

In Studio, from local files, one place at a time:

- **Lobby**: boots with no script errors; the character stands on the floor at the spawn; the
  party screen mounts; `StartRun` answers `launchFailed / unavailable`.
- **Run**: boots with no script errors; `Workspace.Maps` (5) is in `ServerStorage`;
  `Workspace.World` is built; `StartRun` reaches `fighting` with enemies spawned.
- **Round trip**: a part added to a map, a Folder under `Workspace`, a `ScreenGui` in
  `StarterGui` and a `Lighting.Brightness` change were saved in Studio, pulled, and landed in
  exactly those files; removing them and pulling again removed them. Pulling an unchanged save
  twice changes no file, and neither does build → open → Play → stop → save → pull.

In the develop universe, published, with one real client (2026-12-12):

- **Lobby → Run → Lobby, one player.** A solo launch from the Lobby landed in a Run on a
  private server (`PrivateServerId` set) with the difficulty from the teleport data; the run
  was `fighting` with 17 enemies eight seconds after the join, without a second confirmation;
  `ReturnToHub` put the player back in a Lobby, which saw `SourcePlaceId` = the Run.
- **Trip time.** `travel/arrived` recorded `tripMs=3888` — Lobby send to Run server join, with
  the reserved server cold. The return leg was about 3 s between the two server-side records.
  One sample each; nothing here says what a warm server or a slow connection costs.

Both launches were fired by a temporary server hook rather than the button (no input device was
available to the test), so `StartRun` arriving from the party screen was not part of it.

That hook is now permanent and dev-only ([the smoke test](#the-smoke-test)), and
`make smoke-teleport` repeats the trip with a real client (Sober), reading both servers' records
back. Two consecutive passes on 2026-12-12, each Lobby -> Run -> Lobby with every check green:
`tripMs` 3671 and 3652 (Lobby send to Run join, cold reserved server); the Run sent the player back
20.8 s after arrival and the client was in a Lobby again right after. Still one player, and
still the button was not pressed.

## Not done

- **The way back as a group has never run on a published server**: landing in the same Lobby, what a
  full one reports, and the regrouping. It needs two accounts. (A closed one reports `GameEnded`, seen in six
  solo returns on 2026-12-25.) `make smoke-teleport` reads any
  `travel/*failed*` record as a failure, so a return that worked on its second attempt fails there.
- **The group trip is confirmed by play, not measured.** The developer played a full game with 2 or
  more players on the published version (reported 2026-12-23), so a party does land in one Run. Only
  the one-player trip has records and timings. A teleport that fails for one member is still
  unexercised, and no trip was timed without `RunPreloader` and the curtain hand-off.
- **Production has no Run place.** `RUN_PLACE_ID` and `LOBBY_PLACE_ID` are `0` there.
- **CI publishes two places only once their ids are configured** (`.github/workflows/publish.yml`).
- **The Studio-edit guard has limits** ([above](#publishing-replaces-the-place)): it cannot tell
  a CI publish from a Studio save, CI itself is unguarded by design, and it has only been
  exercised against the develop universe's two places.
- **Lobby controls are a placeholder.** The GDD does not describe them; the Lobby uses Roblox's
  default character controls and a plain avatar (no sword, no combat animator).
- **Terrain is not round-tripped**, and `ARENA_LAYOUTS` / `ArenaDressing` are still code (above).
