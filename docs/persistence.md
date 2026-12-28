# Persistence: the saved profile

Each player has one saved profile: Cenizas, the skill tree, unlocked abilities and everything else
that outlives a run. It follows them Lobby → Run → Lobby. Nothing earned inside a run is in it.

| Piece | Does |
|---|---|
| `shared/features/progression/ProfileSchema.luau` | What a profile holds, and when a loaded one is refused. Pure, with a `selfTest` |
| `server/features/persistence/ProfileService.luau` | Loads, changes and saves it, in both places. The only module that touches the library |
| ProfileStore (`lm-loleris/profilestore`, `ServerScriptService.ServerPackages`) | The lock, retries, autosave every 5 minutes, and the save at shutdown |
| `shared/core/Config/Persistence.luau` | The store's name and the time limits |

What puts Cenizas and unlocks in it is `ProgressionService` ([progression.md](progression.md)). It also
writes `clears` (runs won) and `weeklyTrial` (the last week whose trial was paid, 0 for none). `FeatService`
writes `feats` (the Hazañas done, by id; one this build does not know is kept) and `featRevives`.

Desktop control settings are not in it: they have their own store ([controls.md](controls.md)).

## The API

| Call | Answers |
|---|---|
| `isSettled(player)` | `false` while loading, and before the server has seen the player |
| `read(player)` | The profile, or `nil` unless it is `ready`. Never change what it returns |
| `update(player, change)` | `true` when `change` was applied whole; `false` when the profile is not ready, the server is closing, or `change` errored, yielded or wrote something invalid |
| `saveAsync(player)` | Yields. `true` once a save holding everything changed so far is confirmed |
| `start(deps)`, `forget(player)` | The place's wiring only |

```lua
local paid = ProfileService.update(player, function(data)
	data.progression.currency += 60
end)
```

- **`update` works on a copy** and swaps it in at the end, so an error halfway leaves the profile
  as it was. `change` must not yield: if the profile was written meanwhile, the copy is stale and
  is thrown away.
- **`update` refuses what the next load would refuse** (`ProfileSchema.isValid`), such as a
  negative or fractional amount. Saved, it would lock the player out of their own profile.
- **`update` returning `true` is not a confirmed save.** The change goes out with the next
  autosave, or when the player leaves. Use `saveAsync` when something must not be handed over
  before it is safe, such as a Robux purchase ([monetization.md](monetization.md)).
- **`saveAsync` returning `false` means "not confirmed", not "not saved".** It raises the
  profile's `revision` and waits until the library's last saved copy has reached it. The library does
  not repeat a save that fails while the session is open, so `saveAsync` saves again
  `PROFILE_SAVE_RETRY_SECONDS` (3) after a request for that profile fails (the library's `OnError`).
  A slow save alone is not a reason: the library queues them, and they would delay the player's last
  one. An autosave of the same profile that fails meanwhile does cause one more. After `PROFILE_SAVE_CONFIRM_SECONDS` (30) it gives up, and it gives
  up at once if the session ends, so whatever calls it must be safe to repeat.
- `forget` is the first line of each `PlayerRemoving` handler, through `task.defer`. It runs after
  the rest of the handler, so a feature's own `forget` can still write to the profile, **but only
  if it does not yield first, and only if no other server, or a new connection of the same account,
  has taken the profile already** (below).
  An error in one of them cannot skip it, which would leave the profile locked by this server.
- **Anything owed for leaving through a teleport must be written before the teleport starts, not in
  `forget`.** By then the next server may have asked for the profile, and `update` returns `false`.
- **The same when the server closes:** the library may already have ended the sessions, and then
  `update` returns `false`.

## The three statuses

`Attr.Player.ProfileStatus`, on the player:

| Status | Means |
|---|---|
| `loading` | Asked for, no answer yet |
| `ready` | Loaded and locked by this server. Changes will be saved |
| `unsaved` | Final for this session. The player plays without their profile and nothing more is saved |

A profile ends up `unsaved` when it did not load within `PROFILE_LOAD_SECONDS`, when it was
refused, when another server took the lock later, or when the same account joined this server
again. The limit is our own timer, because the library only checks whether to stop between requests
and one that never returns would hold the player forever. An answer that arrives after the limit,
or after the player left, is released and never used.

A feature that needs the profile can watch the attribute: when it turns `ready`, `read` already
answers.

## The lock, and how it crosses the teleport

Only one server at a time may hold a profile. Without that, the Lobby's late save could overwrite
what the Run just wrote.

1. The Lobby keeps the lock until the player leaves or the Run asks for it, whichever is first. A
   teleport that fails needs no repair.
2. Usually the player leaves first. `PlayerRemoving` → `forget`: the last save and the release are
   one write.
3. The Run asks for the profile when the player arrives. If the Lobby has not let go yet, the
   library asks it to and looks again after 5 s, then every 10 s. The Lobby then saves and releases
   at once, and records `session-lost`. **This is a normal handover:** that save carries every change
   made so far. But from then on `update` returns `false` there, also inside a feature's `forget`.
4. If the other server crashed and never answers, the Run takes the lock after about 45 s. That is
   why the load limit is 60 s: a shorter one would turn away a healthy profile.

Rejoining the same server works the same way. The old session's last save comes before the new load
(below), and a load still running for the player who left finishes before the new one starts.

The server may not have noticed yet that the old connection died, for example when the game was
killed. So the new connection takes over as soon as it joins: the old one becomes `unsaved`, its
session ends with a last save, and only then does the new load start. From then on `update` is
`false` for the old player, including in a feature's `forget` when the server finally removes them.

A player whose game crashed can rejoin before the old server notices they left. The new server asks
for the profile in the same way, so a `forget` that had something to write cannot.

**A load on the same server waits for the last save to land.** The library repeats a last save that
fails, but gives it up once this server loads the profile again, and everything since the last good
save would be lost. So `ProfileService` holds the new load until the saved copy equals what the old
session ended with. It also asks every 2 s who holds the profile, because a save turned away by
another server's lock, or whose profile was erased, never lands. During a data store outage the
rejoining player ends up `unsaved` after `PROFILE_LOAD_SECONDS`, and the save goes on being repeated.

**The limit:** the repeats stop when the server does. If the data stores are still down by then,
whatever changed since the last good save is lost.

## A profile that cannot be used

`ProfileSchema.prepare` refuses a profile written by a newer build (`newer`) and one whose fields
have the wrong type (`malformed`). Neither is reset. Ending a session writes the profile back, so
`ProfileService` ends it with the loaded table unchanged, and what was saved stays saved.

A player with a `malformed` profile stays `unsaved` every session until someone repairs or removes
that key by hand. Nothing resets it by itself.

**The version rule.** Raise `ProfileSchema.VERSION` only when the meaning of an existing field
changes, and add the step that converts the old one. A new field needs no bump: it starts at its
default. A bump makes every server still on the old build refuse the profiles the new one has
saved, so publish both places together and do not roll back across it.

## Reading what happened

```
make logs ARGS="--area persistence"
```

| Code | Fields | Means |
|---|---|---|
| `loaded` | `userId`, `loadMs`, `revision` | Normal. A `loadMs` over 5000 usually means it waited for another server's lock |
| `load-failed` | `userId`, `reason` | `timeout` (also what a data store outage looks like: the library retries until we stop it), `refused` (another server asked for it later), `newer`, `malformed`, or `error` (the request itself threw) |
| `session-lost` | `userId` | Another server asked for the profile or took it. Normal during a teleport or a quick rejoin (above). At any other time, the rest of that session is not saved |
| `update-failed` | `userId` | A `change` errored, yielded or wrote something invalid. This is a bug in the caller |
| `save-unconfirmed` | `userId`, `revision` | `saveAsync` answered `false` for a profile that was ready. One that was not ready records nothing |

The library's own errors are warnings, which the log sink keeps too. `--area` hides those, so
leave it out to see them ([telemetry.md](telemetry.md)).

**In Studio without API access, and in any unpublished file, profiles live in memory** and are
gone when the playtest stops. With API access on, Studio reads and writes the real profiles of the
universe the place belongs to.

## Erasure requests

When a player asks Roblox to delete their data, Roblox can delete the profile itself, but only
once it has been told where to look. This is set by hand, **once per universe** (develop and
production), in Creator Hub → Data Stores Manager → RTBF Deletion:

| | |
|---|---|
| Data store | `Profiles_v1` |
| Scope | `global` |
| Key template | `player_{UserId}` |

Renaming the store or the key abandons every saved profile and this template with it.

## Verifying

`make test ONLY=shared` covers `ProfileSchema`. The service needs Studio, and the lock between two
servers needs a published experience: `make smoke-teleport` changes the profile before each
teleport without saving it, and fails if the next server does not load the change
([places.md](places.md#the-smoke-test)). It passed on
the develop universe on 2026-12-23, twice in a row. Not tested: a server closing with a player still
inside.
