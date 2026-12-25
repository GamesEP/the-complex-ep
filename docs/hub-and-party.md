# Hub, Parties & Private Run Servers

How the Lobby's Hub, open/private co-op parties, and the hand-off to a private Run server work (`plans/gdd/systems.md`, `plans/roadmap.md HS-22..HS-27`).

The Hub is the **Lobby place**: players arrive there, form a party and pick a difficulty, and the party then travels to the **Run place** on a reserved server of its own. The two places, who owns what and how travel works are described in **[places.md](places.md)**; this file covers the party itself. "Hub" is still the in-fiction name (`HubService`, `HubPartyUi`, the `ReturnToHub` remote); *Lobby* and *Run* are the places.

## The Hub room & Tunables

- **World:** the Hub room is Studio-owned: `places/lobby/Workspace/World/` (`ComplexHub` and `Spawn`), authored in Studio and brought back with `make pull PLACE=lobby` ([places.md](places.md#the-lobby-world)). It is no longer a Lune-generated model in `assets/models/`, and the Lobby does not mount `assets/models/`. Lighting and atmosphere are the place's own properties.
- **Config:** [`src/shared/core/Config/Hub.luau`](../src/shared/core/Config/Hub.luau) (`HUB_MAX_PLAYERS = 24`, `PARTY_MAX_PLAYERS = 4`, `PARTY_INVITE_SECONDS = 20`, `TELEPORT_RETRY_COOLDOWN`, `RUN_ARRIVAL_MIN_SECONDS`, `RUN_ARRIVAL_MAX_SECONDS`, and `RETURN_ATTEMPTS`, `RETURN_BATCH_SECONDS`, `RETURN_SILENT_SECONDS`, `REUNION_SETTLE_SECONDS` for the way back).
- **Place IDs:** `LOBBY_PLACE_ID` and `RUN_PLACE_ID` live per universe under `Config.ENV_IDS` in [`src/shared/core/Config/Environments.luau`](../src/shared/core/Config/Environments.luau) and resolve via `Environment.id(...)`. Both are set for the develop universe and `0` for production.

## The Shared Lobby

- **Server (`HubService.luau`):** Only checks the place against what the code needs: `Workspace.World` and a `SpawnLocation` inside it. A missing one is reported through the log sink (`lobby/world-missing`, `lobby/spawn-missing`) and warned. It does not build, mount or position anything, and there is no hub-versus-run mode: the Lobby is its own place, and its wiring ([`src/server/places/Lobby.luau`](../src/server/places/Lobby.luau)) never starts combat or the run director.
- **Everyone is visible.** Players on the same Lobby server see each other's avatars and names; nothing hides them.
- **Nobody blocks anybody ([`LobbyCollisions`](../src/server/features/hub/LobbyCollisions.luau)):** the server puts every character part in the `LobbyPlayers` collision group, which does not collide with itself, so a player cannot stand in front of a stand to close it off. They still collide with the room. Only the Lobby's wiring starts it; a Run is unaffected.
- **Stands ([`HubZones`](../src/client/features/hub/HubZones.luau)):** a stand is a model in the room with a `Trigger` part and a `ProximityPrompt` inside it. Walking into the trigger opens its screen and stepping out closes it. Closing the screen by hand keeps it closed until the player steps out or uses the prompt. The prompt reaches further than the trigger, so a stand opened from out there closes when the player walks 4 studs past the prompt's reach. Opening one screen closes the others ([`Lobby.luau`](../src/client/places/Lobby.luau)).

  | Model | Where | Opens |
  |---|---|---|
  | `ElevatorRunZone` | North | the party menu |
  | `LobbyShopZone` | South wall | the merchant (behind `LOBBY_SHOPS`) |
  | `LobbyTreeZone` | East wall | the permanent unlocks ([progression.md](progression.md#the-unlocks-screen)) |

  A stand has to read from the Lobby camera, which looks at the south and east walls from behind: anything tall at the wall hides what is in front of it.
- **The two shops are behind a flag ([`HubZones`](../src/client/features/hub/HubZones.luau)):** the merchant and the weapon rack are mock shops, open only where `LOBBY_SHOPS` is on (Studio, the develop universe, staff). While it is off their prompts are disabled, walking up to the merchant opens nothing, and a shop that was open closes. The props stay as decoration. See [environments.md](environments.md#feature-flags).
- **Roblox's player list is hidden here** (`HubPartyUi.start`). It sits in the top right corner, over the `≡` button and over the close button of every window, and takes their clicks. The `AGENTES` tab replaces it. Studio's screen captures do not show it, so a button that ignores the mouse in that corner is worth checking against `CoreGui`.
- **Ambience:** [`HubAmbience`](../src/client/features/hub/HubAmbience.luau) flickers the room's warm point lights, and hands its flames to [`VfxBudget`](controls.md#sound-and-picture), which puts them out with lighter effects.
- **Settings:** the `≡` in the top right corner opens the [settings window](controls.md#the-settings-window) on every input mode. It replaced the music button.
- **Controls:** the Lobby uses Roblox's default character controls plus the party screen. That is a placeholder; Lobby controls are not designed yet ([places.md](places.md#not-done)).

## Party State Machine & Remotes

- **Pure rules:** [`src/shared/features/party/PartyRules.luau`](../src/shared/features/party/PartyRules.luau) (`selfTest` verified by `make test`). Handles open/private creation, open join (capped at 4), private invitations with `20 s` TTL, accept/decline (the same player cannot invite the same one again in that time, whatever party they are in), leader-only kick & difficulty/privacy changes, automatic leader transfer to the longest-standing remaining member on leave/disconnect, and run-launch locking. `setProtocols` keeps the [protocols](run.md#containment-protocols) the leader asks for, whether or not the group may use them ([below](#protocols-in-the-lobby)). Regrouping after a run is [`Reunion.luau`](../src/shared/features/party/Reunion.luau), on top of these rules and with its own `selfTest` ([below](#back-from-a-run)). Inviting without a party opens a private one (`inviteWithParty`) and undoes it if the invitation cannot be sent. A new party starts with the difficulty and the protocols its leader had chosen alone.
- **Server (`PartyService.luau`):** Replicates `PartyId`, `PartyRole`, `PartyPrivacy`, `PartyDifficulty`, `PartyLocked`, and `PartyOrder` onto each `Player`, sweeps expired invites, pushes private invite toasts and error notices over `Remotes.PartyEvent`, and cleans up in `onPlayerRemoving`.
- **Contracted remotes (`Contract.luau`):** `CreateParty`, `SetPartyPrivacy`, `JoinParty`, `InvitePlayer`, `RespondInvite`, `LeaveParty`, `KickMember`, `SetProtocols` (all declared `place = Place.LOBBY`, so the Dispatcher refuses to connect them in the Run), `ChooseDifficulty` and `StartRun` (no `place`: the Lobby wires them to the party, a Run wires them to its start screen), and `ReturnToHub` (`place = Place.RUN`). See [net-contract.md](net-contract.md#places-and-phases).
- **Client UI:** [`PartyStore.luau`](../src/client/features/party/stores/PartyStore.luau) (tested offline under `make test ONLY=ui`) and [`HubPartyUi/`](../src/client/features/party/ui/HubPartyUi/init.luau) (`init.luau`, `HubState`, `HubHeader`, `SquadPanel`, `ProtocolsPanel`, `BlessingsPanel`, `HubRosterPanel`, `GamepadFocus`, and `Iron` for the small buttons — unified Reliquia Gótica window containing its close button, compact `ESCUADRÓN` / `PROTOCOLOS` / `BENDICIONES` / `AGENTES` tabs, squad roster, difficulty selector, scrollable `Active = true` Hub player list, and countdown invite toast).

- **With a gamepad** ([`GamepadFocus`](../src/client/features/party/ui/HubPartyUi/GamepadFocus.luau)) something in the open menu always has the focus, and B closes it. With no focus A starts the run (`HubStartRunConfirm`), so the focus goes back to the launch button, or to the open tab, when the button that had it goes away. While the settings window is open over the menu, the focus and B are that
  window's ([controls.md](controls.md#the-settings-window)): the wiring passes `isCovered`, and neither A nor
  Enter starts the run behind it.

## Protocols in the Lobby

What the [protocols](run.md#containment-protocols) do is the Run's; here they are chosen. The leader, or a
player without a party, sends the whole choice with `SetProtocols`.

- **What was asked for and what will be used are two things.** `PartyService` keeps the first.
  [`GroupProtocols`](../src/server/features/party/GroupProtocols.luau) works out the second with
  `Protocols.allowed` and publishes it, so a choice the group may not use comes back by itself when the
  member without the unlock leaves.
- **It is worked out again** when the members, the choice, the difficulty, a `ProfileStatus` or the week
  change. The week is checked every 2 s. If something in use went off, everyone in the group gets one
  notice with the reason. [`ProtocolNotice`](../src/shared/features/party/ProtocolNotice.luau) decides
  it, with its own `selfTest`. The Run says it with the same words if it has to start without some of them
  ([run.md](run.md#containment-protocols)).
- **"Has not won", "loading" and "could not be loaded" are three things** (`ProtocolNotice.standing`), for
  a teammate too, and the panel and the notice name whoever it is. A loading profile keeps the protocols
  off, but the group hears nothing until it settles, and nothing at all if they come back on. That is
  every companion who returns from a run. If somebody else is already known to lack the unlock, the
  notice does not wait.
- **A party just formed is compared with what its leader had alone**: a party has a new key, so without
  that the change would have nothing to be measured against and nobody would be told.
- **The greeting goes before the notice** (`Te uniste al grupo.`, `Tu grupo sigue junto.`): a client shows
  one notice at a time, the last one. It is at least 12 real pixels and wraps inside the screen.
- **In a group without the unlock, pressing the trial replaces the choice that was kept.** A press starts
  from what the panel shows, which is what the group uses, so from then on the choice is the week's pair
  alone (or none, if it was turned off). The protocols from before do not come back when the member
  without the unlock leaves; the leader turns them on again.
- **The choice survives** a new leader, new members and a launch that fails.
- **A malformed choice is refused whole** (`PartyRules.readProtocols`) and the one before it stays. `""`
  is a choice of none.
- **The launch carries what the panel shows**, not all that was asked for. Otherwise somebody's first win
  would turn the rest on, unannounced, in the next run of the vote.

| Attribute | On | Holds |
|---|---|---|
| `PartyProtocols` | each `Player` | What the group will use, as text; read it with `Protocols.parse` |
| `PartyHasProtocols` | each `Player` | Whether everyone in the group has the unlock |
| `TrialWeek` | `workspace.World` | The week whose trial is on. Whether it has paid: `TrialPaidWeek` ([progression.md](progression.md#attributes)) |

[`ProtocolChoice`](../src/client/features/party/stores/ProtocolChoice.luau) decides every text of the panel
and is tested offline. It also keeps the choices sent and not yet answered (`waiting`) and shows the last one,
for 2 s at most: each press sends the whole choice, so a quick second one has to start from the first. An
answer is a **change** of `PartyProtocols` to one of them. A choice that equals the attribute as it already
was (on and off again) has not been answered yet: taking it as answered made the panel flicker and left on
what the player had turned off.
[`ProtocolsPanel`](../src/client/features/party/ui/HubPartyUi/ProtocolsPanel.luau) draws it: over the player
list when the window has two columns, opened with **PROTOCOLOS** beside the difficulty, and on its own tab
when it has one. A toggle that cannot be pressed still takes the gamepad's focus, so a member can read them
all.

## Blessings in the Lobby

What the blessings and the products do is in [monetization.md](monetization.md); here they are prepared and
bought. [`BlessingsPanel`](../src/client/features/party/ui/HubPartyUi/BlessingsPanel.luau) goes where the
protocols go: over the player list with two columns, opened with **BENDICIONES** above the launch button, and
on its own tab with one.

- **It is there only if there is something in it:** a product for sale, or something already bought. If that
  ends while it is open, the squad takes its place.
- **The two slots are worked out here.** `Blessings.resolve` gets the members' own attributes, the same rule
  the Run applies, so the panel says who would fill each if the run started now.
- **A player whose slot somebody else fills is told that their charge is not spent** (`Blessings.coveredText`,
  which the result screen uses too).
- **Pressing a blessing sends `ArmBlessing`** and changes nothing on screen until the attribute does.
- **A buy button that opens nothing says why** (`CARGANDO…`, `SIN PRECIO`, `CONFIRMANDO…`) and keeps the
  gamepad's focus.
- **Nothing here hurries a purchase:** no offer window, no countdown to buy. The only time shown is what is
  left of a boost the player has, in minutes.

[`BlessingChoice`](../src/client/features/party/stores/BlessingChoice.luau) decides every text and is tested
offline. With four tabs, one narrower than 130 units drops its count (`ESCUADRÓN (2/4)` → `ESCUADRÓN`)
rather than shrinking its text.

## Travel

Teleporting is [`Travel`](../src/server/features/travel/Travel.luau) (pure half: [`TravelPlan`](../src/shared/features/travel/TravelPlan.luau)); how a trip works and what keeps it short is in [places.md](places.md#travelling-between-places). From the party's side:

- With `PARTY_TELEPORT` off ([kill switches](environments.md#kill-switches)) `StartRun` is answered with a notice and nothing else happens.
- `StartRun` reaches `PartyService.requestLaunch`, which locks the party and hands the launch (`{ partyId, leaderId, difficulty, members, privacy, protocols }`) to `Travel.launchParty`. The party travels into one fresh reserved Run server, with the launch plus a send stamp as teleport data.
- When there is nowhere to go (`RUN_PLACE_ID == 0`, an unpublished universe, or this place itself) or the teleport fails, the party is unlocked and the leader gets a `launchFailed` notice over `PartyEvent`. A repeat attempt inside `TELEPORT_RETRY_COOLDOWN` is refused.
- The Run reads the arrival data and starts by itself once the party is in, so nobody has to press start again. They can see the start screen while the Run waits for the rest of the party or for a saved profile to load ([run.md](run.md#waiting-for-saved-profiles)); a Run opened with no arrival data (Studio, direct join) shows its start screen. `ReturnToHub` leaves for the Lobby at once mid-run; once the run is over it is an answer to the vote ([run.md](run.md#playing-again)). Where there is no Lobby to go to, the Run resets to its own start screen.

## Back from a run

A group that comes back from a run is still a party (`plans/gdd/systems.md`, Seguir juntos). Each player arrives with a ticket in the teleport data ([places.md](places.md#the-way-back)), and `Travel.watchTickets` hands it to `PartyService.reunite`. The rules are `Reunion.reunite`:

- **Only players whose tickets name the same run and list each other are joined.** Teleport data passes through the client, so one ticket alone proves nothing, and everyone in a newly formed party must list everyone.
- **The first one back waits without a party**, with the run's difficulty as their own. The second one forms it, and all its members get `Tu grupo sigue junto.`
- **Leader, order, privacy and difficulty are what most of the tickets say.** Two that disagree decide nothing: the party is private, on the default difficulty, and the lower user id leads.
- **The original leader leads if they are back within `REUNION_SETTLE_SECONDS` (20) of the party forming**; until then, the oldest one present. After that the lead stays where it is.
- **A late one follows a companion only into a party that companion leads**, never into a stranger's, and only if there is room and it has not launched. That party keeps the leader and settings it has.
- **Whoever left that group, or was kicked, is not brought back** by sending the ticket again (`State.departed`); an invitation still works. Losing the connection does not count as leaving, but only a teleport from the run brings a ticket: whoever rejoins by hand needs an invitation.
- **Whom the leader kicked cannot walk back into an open party** (`Party.kicked`); an invitation lifts it. It lasts as long as the party.
- A launch whose teleport fails keeps all this. Known gap: a companion who returns while the party is locked for that launch is not added when it unlocks, and needs an invitation.

## Not Yet Verified

- The protocols panel in Studio: at 844x390 with touch, at 1920x1080 and with a gamepad, alone, as a leader and as a member. Its sizes come from measuring the texts offline.
- The blessings panel in Studio, at the same sizes and with a gamepad. No product has an id yet, so its prices,
  Roblox's window and the wait for a receipt need one in `Config.ENV_IDS`.
- Regrouping after a run, with two real accounts on a published server: the rules are only covered by `Reunion.selfTest`.

- **The teleport between the places has only been run with one player** ([places.md](places.md#what-has-been-verified)). A party of 2+ landing on the same reserved server is not recorded.
- Multi-client Studio Play (2–4 clients) confirming players see and walk through each other in the Lobby, private invite acceptance, kick, and leader disconnect transfer.
- Frame rate on a phone with a full Lobby (`HUB_MAX_PLAYERS = 24`), now that every avatar is drawn. If it misses 30 FPS, lower the cap.
- A published two-place staging test confirming real reserved-server isolation across concurrent squads.
