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
| Code | `src/`, `Packages/` | git | `make serve` pushes it into Studio |
| Models that code clones | `assets/models/` | their generators / Blender ([assets/README.md](../assets/README.md)) | built into the Run place |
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

**`make pull` is `rojo syncback` plus three corrections** (`scripts/pull.luau`):

1. **Unchanged models are put back byte for byte.** Rojo stamps a fresh random `Rojo_Id` on every
   Model with a `PrimaryPart` each time it runs, so a bare syncback rewrites every map on every
   pull. The script compares old and new with those ids normalised and restores any file that is
   otherwise identical — `git status` then lists what somebody actually changed.
2. **`src/` is put back.** A place file carries a copy of every script as of when it was built;
   syncback would write those over the repo and silently revert whatever was committed since.
   Git owns code. The script says how many files differed, and `make pull CODE=1` pulls them for
   the case where a script really was edited in Studio.
3. **The Run content manifest is rebuilt** (below), since a map edit can add a mesh.

`make pull-dry` lists what a pull would write. `INPUT=<file>` reads a file other than the default.

### What syncback is told to ignore

`syncbackRules` in each project file:

- `ignoreTrees`: `ReplicatedStorage/Packages` (a build output), `ReplicatedStorage/Models` in the
  Run (generator- and Blender-owned), `Workspace/Terrain` (a value type Rojo 7.7 cannot write).
- `ignoreProperties`: the properties Studio adds on every save that mean nothing in a repo
  (`UniqueId`, `HistoryId`, `SerializedOverrides`, `Capabilities`, …). Without these a pull of an
  untouched place writes a `.meta.json` next to nearly every script.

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
- A service named in the project must exist in the place file, and a service not named is
  ignored. That is why the lighting effects are files under `places/<place>/Lighting/` and not
  nodes in the project.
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

CI builds each place from the repo and uploads it. If somebody edited the *published* place in
Studio and nobody pulled it, the next publish removes their work — save it to a file
(File → Save to File) and `make pull INPUT=…` first. Nothing guards this yet; see "Not done".

## The Lobby world

`places/lobby/Workspace/World/` is the whole Lobby: `ComplexHub` (the room, dressed) and `Spawn`.
`HubService.start` only checks that `Workspace.World` and a `SpawnLocation` exist and reports
`lobby/world-missing` / `lobby/spawn-missing` through the log sink if not. Lighting, atmosphere
and colour are the place's own properties. `HubAmbience` flickers the warm `PointLight`s;
`HubIsolation` hides other players' avatars.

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

`server/features/travel/Travel` is the only module that teleports; the pure half is
`shared/features/travel/TravelPlan` (with a `selfTest`).

- **Lobby → Run.** `StartRun` reaches `PartyService.requestLaunch`, which calls
  `Travel.launchParty`. It teleports the party to `Environment.id("RUN_PLACE_ID")` with a fresh
  `ReservedServerId` and the launch as teleport data.
- **Arriving.** `Travel.arrival(player)` parses `GetJoinData().TeleportData` through
  `TravelPlan.parseArrival`, which trusts nothing about its shape — teleport data passes through
  the client. `RunDirector` uses it for the difficulty and starts the run by itself once the
  party is in (`Config.RUN_ARRIVAL_MIN_SECONDS` / `RUN_ARRIVAL_MAX_SECONDS`), so nobody sees a
  second start screen. With no arrival data — Studio, or a direct join — the start screen shows.
- **Run → Lobby.** `ReturnToHub` calls `Travel.returnToLobby` (`LOBBY_PLACE_ID`).
- **No destination.** `TravelPlan.canTeleport` is false when the universe is unpublished
  (`GameId == 0`), the id is unregistered (`0`) or it is this place. The Lobby then answers
  `launchFailed / unavailable`; the Run falls back to resetting to its own start screen, so a
  Run opened alone in Studio is fully playable.

Both ids are per universe and live in `Config.ENV_IDS` ([environments.md](environments.md)).
The develop universe has both (`87370482122621` Lobby, `110709537241356` Run). **Production's
are still `0`: its second place has not been created.**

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
data) through the log sink, so the number can be read with `make logs ARGS="--all"`. The one
sample so far is 3.9 s (below).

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

## Not done

- **The teleport is verified for one player only.** A party of 2+ landing on the same reserved
  server, the member list a Run waits for, and a teleport that fails for one member are
  unexercised. So are the party-screen button on a published server, and whether
  `RunPreloader` and the curtain hand-off do what they are for: nobody watched the screen
  across the trip, and no trip was timed without them.
- **Production has no Run place.** `RUN_PLACE_ID` and `LOBBY_PLACE_ID` are `0` there.
- **CI publishes two places only once their ids are configured** (`.github/workflows/publish.yml`).
- **Nothing stops a publish from overwriting unpulled Studio edits** to a published place.
- **Lobby controls are a placeholder.** The GDD does not describe them; the Lobby uses Roblox's
  default character controls and a plain avatar (no sword, no combat animator).
- **Terrain is not round-tripped**, and `ARENA_LAYOUTS` / `ArenaDressing` are still code (above).
