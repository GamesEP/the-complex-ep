# Hub, Parties & Private Run Servers

How the Lobby's Hub, open/private co-op parties, and the hand-off to a private Run server work (`plans/gdd/systems.md`, `plans/roadmap.md HS-22..HS-27`).

The Hub is the **Lobby place**: players arrive there, form a party and pick a difficulty, and the party then travels to the **Run place** on a reserved server of its own. The two places, who owns what and how travel works are described in **[places.md](places.md)**; this file covers the party itself. "Hub" is still the in-fiction name (`HubService`, `HubPartyUi`, the `ReturnToHub` remote); *Lobby* and *Run* are the places.

## The Hub room & Tunables

- **World:** the Hub room is Studio-owned: `places/lobby/Workspace/World/` (`ComplexHub` and `Spawn`), authored in Studio and brought back with `make pull PLACE=lobby` ([places.md](places.md#the-lobby-world)). It is no longer a Lune-generated model in `assets/models/`, and the Lobby does not mount `assets/models/`. Lighting and atmosphere are the place's own properties.
- **Config:** [`src/shared/core/Config/Hub.luau`](../src/shared/core/Config/Hub.luau) (`HUB_MAX_PLAYERS = 24`, `PARTY_MAX_PLAYERS = 4`, `PARTY_INVITE_SECONDS = 20`, `TELEPORT_RETRY_COOLDOWN`, `RUN_ARRIVAL_MIN_SECONDS`, `RUN_ARRIVAL_MAX_SECONDS`).
- **Place IDs:** `LOBBY_PLACE_ID` and `RUN_PLACE_ID` live per universe under `Config.ENV_IDS` in [`src/shared/core/Config/Environments.luau`](../src/shared/core/Config/Environments.luau) and resolve via `Environment.id(...)`. Both are `0` today: the second place has not been created in either universe.

## Visual Hub Isolation

- **Server (`HubService.luau`):** Only checks the place against what the code needs: `Workspace.World` and a `SpawnLocation` inside it. A missing one is reported through the log sink (`lobby/world-missing`, `lobby/spawn-missing`) and warned. It does not build, mount or position anything, and there is no hub-versus-run mode: the Lobby is its own place, and its wiring ([`src/server/places/Lobby.luau`](../src/server/places/Lobby.luau)) never starts combat or the run director.
- **Client (`HubIsolation.luau`):** Started only by the Lobby's client wiring. Hides every other player's character locally (`LocalTransparencyModifier = 1`, disabled decals/billboards/lights/emitters, hidden overhead nameplates) so each player sees an empty staging bay while still receiving replicated `Player` attributes for the server player list. A Run is another place with another client, so there is nothing to restore. [`HubAmbience`](../src/client/features/hub/HubAmbience.luau) flickers the room's warm point lights.
- **Controls:** the Lobby uses Roblox's default character controls plus the party screen. That is a placeholder; Lobby controls are not designed yet ([places.md](places.md#not-done)).

## Party State Machine & Remotes

- **Pure rules:** [`src/shared/features/party/PartyRules.luau`](../src/shared/features/party/PartyRules.luau) (`selfTest` verified by `make test`). Handles open/private creation, open join (capped at 4), private invitations with `20 s` TTL, accept/decline, leader-only kick & difficulty/privacy changes, automatic leader transfer to the longest-standing remaining member on leave/disconnect, and run-launch locking.
- **Server (`PartyService.luau`):** Replicates `PartyId`, `PartyRole`, `PartyPrivacy`, `PartyDifficulty`, `PartyLocked`, and `PartyOrder` onto each `Player`, sweeps expired invites, pushes private invite toasts and error notices over `Remotes.PartyEvent`, and cleans up in `onPlayerRemoving`.
- **Contracted remotes (`Contract.luau`):** `CreateParty`, `SetPartyPrivacy`, `JoinParty`, `InvitePlayer`, `RespondInvite`, `LeaveParty`, `KickMember` (all declared `place = Place.LOBBY`, so the Dispatcher refuses to connect them in the Run), `ChooseDifficulty` and `StartRun` (no `place`: the Lobby wires them to the party, a Run wires them to its start screen), and `ReturnToHub` (`place = Place.RUN`). See [net-contract.md](net-contract.md#places-and-phases).
- **Client UI:** [`PartyStore.luau`](../src/client/features/party/stores/PartyStore.luau) (tested offline under `make test ONLY=ui`) and [`HubPartyUi/`](../src/client/features/party/ui/HubPartyUi/init.luau) (`init.luau`, `HubState`, `HubHeader`, `SquadPanel`, `HubRosterPanel` — unified Reliquia Gótica window containing its close button, compact `ESCUADRÓN` / `AGENTES` tabs, squad roster, difficulty selector, scrollable `Active = true` Hub player list, and countdown invite toast).

## Travel

Teleporting is [`Travel`](../src/server/features/travel/Travel.luau) (pure half: [`TravelPlan`](../src/shared/features/travel/TravelPlan.luau)); how a trip works and what keeps it short is in [places.md](places.md#travelling-between-places). From the party's side:

- `StartRun` reaches `PartyService.requestLaunch`, which locks the party and hands the launch (`{ partyId, leaderId, difficulty, members }`) to `Travel.launchParty`. The party travels into one fresh reserved Run server, with the launch plus a send stamp as teleport data.
- When there is nowhere to go (`RUN_PLACE_ID == 0`, an unpublished universe, or this place itself) or the teleport fails, the party is unlocked and the leader gets a `launchFailed` notice over `PartyEvent`. A repeat attempt inside `TELEPORT_RETRY_COOLDOWN` is refused.
- The Run reads the arrival data and starts by itself once the party is in, so nobody sees a second start screen; a Run opened with no arrival data (Studio, direct join) shows its start screen. **Volver al hub** (`ReturnToHub`) on `RunResult` calls `Travel.returnToLobby`, and falls back to resetting to the Run's own start screen where there is no Lobby to go to.

## Not Yet Verified

- **No teleport between the places has been run.** Studio Play was checked for each place separately only ([places.md](places.md#what-has-been-verified)): the Lobby answers `StartRun` with `launchFailed / unavailable`.
- Multi-client Studio Play (2–4 clients) confirming visual avatar isolation in the Lobby, private invite acceptance, kick, and leader disconnect transfer.
- A published two-place staging test confirming real reserved-server isolation across concurrent squads.
