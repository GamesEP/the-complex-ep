# The net contract

Every client→server remote in this game is declared in `src/shared/core/Net/Contract.luau`, and
`src/server/core/Net/Dispatcher.luau` is the only thing that connects one. **The Dispatcher
errors on a remote with no contract entry**, so adding a remote means adding its contract line
or the server does not wire it.

## Why it is built this way

The failure being prevented is invisible. A remote without a rate limit works perfectly in
Studio, works perfectly in a playtest, and is the lever an exploiter pulls — a client looping it
at frame rate, and every one of those calls doing whatever the handler does, including writing
to a DataStore. Nothing about the game looks wrong until it is.

Every mitigation that relies on remembering fails eventually. Making the limit a *precondition
of connecting at all* turns "we forgot" into "it does not start", which is the only version of
this that survives a year of new features.

## The declaration

Entries live in `Contract.remotes`:

```lua
Attack = { place = RUN, rate = Config.ACTION_RATE, phase = { "fighting", "standing" }, args = { Validate.vector3 } },
```

| Field | Meaning |
|---|---|
| `rate` | Calls per second through the shared meter, or `"custom"` when the handler meters itself |
| `place` | `Place.RUN` or `Place.LOBBY` when only that place serves it; absent when both do (see below) |
| `phase` | One name from `Contract.PHASES`, or a list of them; every one must hold for the sender |
| `admin` | Studio, or a user id in `Config.ADMIN_USER_IDS` |
| `args` | Positional guards from `Validate` — extra arguments ignored, bad ones drop the call |

The Dispatcher checks them in that order — admin, rate, phase, args — and the first to fail
refuses the call. Any other field is an error (`Contract.selfTest`), so a typo such as `phases`
cannot sit in the file looking enforced.

## Places and phases

The game is two places in one universe ([places.md](places.md)), and the contract knows it. An
entry with `place = Place.RUN` or `Place.LOBBY` is served by that place only; an entry with no
`place` is served by both. "Is this the Lobby?" is therefore not a phase — which place file is
running answers it, through `Place.current()`.

Each place's wiring module (`src/server/places/Run.luau`, `Lobby.luau`) calls
`Dispatcher.init({ place, phases, isAdmin })`, then one `Dispatcher.connect` per remote it serves,
then `Dispatcher.seal()`:

- `init` takes the place it serves, the phase predicates and the admin test (`Admin.isAdmin`,
  [`server/core/Admin`](../src/server/core/Admin.luau)). The Lobby passes `phases = {}`.
- `connect` errors on a remote declared for the *other* place, so the Lobby cannot wire a combat
  remote.
- `seal()` is the last call of each wiring module and errors on any remote this place serves that
  was never connected — otherwise it would be a button that does nothing, in one place only, with
  no error anywhere.

A phase is a named question about the sender and the server, answered by the feature that owns
it. `Contract.PHASES` lists the names; the Run's wiring hands `Dispatcher.init` one
`(Player) -> boolean` per name:

| Phase | Holds when | Answered by |
|---|---|---|
| `fighting` | A run is live and not paused — not `preparing`, `victory`, `defeat` or a wipe offer | `not RunDirector.isPaused()` |
| `standing` | The sender is not `Downed` | `not ReviveService.isDowned(player)` |

Phases are about a run in progress, so they only exist in the Run: a remote that names a phase
must be `place = Place.RUN`, and `Contract.selfTest` asserts it.

Three things make a mistake here fail at start-up rather than in play:

- `Dispatcher.init` errors when the injected names and the phases this place's remotes name
  differ in either direction (the Lobby's set is empty), and `Contract.selfTest` runs before
  anything connects.
- `Dispatcher.connect` errors on an entry naming a phase that was not injected — the same "it
  does not start" property a missing entry has.
- `Contract.selfTest` (the `core` suite, `make test ONLY=core`) fails on an unknown phase, a
  repeated one, an unknown `place`, or a phase on an entry that is not a Run remote.

A declared phase is **not re-checked in the handler**. What stays in the handler is the game's
own state: cooldowns, `Grabbed`, `Blocking`, stun, charge state, ownership, which run state a
retry is allowed from, whether a wipe offer is open. A phase is about *where the game is*; those
are about *what this player may do there*.

### Which remotes declare what

| Remotes | Place | Phase | Why |
|---|---|---|---|
| `Attack`, `Dash`, `Spin`, `Stinger`, `OverDrive`, `UseAbility`, `Overcharge` | Run | `fighting`, `standing` | `Overcharge` (rate 2): whether the player owns the passive and the meter is full is the handler's |
| `Block`, `HeavyCharge`, `HeavyAttack` | Run | `standing` | Each carries a release; see below |
| `RetryRun`, `ReturnToHub` | Run | — | What they mean depends on the run state, and that is `RunDirector`'s: once the run is over they are the two answers to a vote ([run.md](run.md#playing-again)) |
| `CreateParty`, `SetPartyPrivacy`, `JoinParty`, `InvitePlayer`, `RespondInvite`, `LeaveParty`, `KickMember` | Lobby | — | |
| `SetProtocols` | Lobby | — | The whole choice as text, so rate 8: six toggles can be tapped in a second. Which ids exist, who may choose and what the group may use is `PartyService`'s ([hub-and-party.md](hub-and-party.md#protocols-in-the-lobby)) |
| `BuyTreeNode`, `BuyUnlockable`, `BuyPerk` | Lobby | — | Which ids exist, are open and can be afforded is `ProgressionService`'s ([progression.md](progression.md)) |
| `ArmBlessing` | both | — | The Lobby or the result screen; refused during a run, by `BlessingService` ([monetization.md](monetization.md#blessings)) |
| `ChooseDifficulty`, `StartRun` | both | — | Mean something in both: the Lobby wires them to the party, a Run to its start screen |
| `SurrenderWipe`, `PickUpgrade`, `ReplaceAbility`, `RerollUpgrade`, `GrabEscape` | Run | — | Gated by the feature's own state (wipe offer, open offer, being grabbed) |
| `ReviveWindow`, `UseGroupRevive` | Run | — | The first only stops the wipe countdown, up to a limit; the second spends what the saved profile has ([revive.md](revive.md#the-group-revive)) |
| `SetControlSettings`, `Diagnostic` | both | — | Settings are editable in the Lobby, on the start screen and mid-run; see [controls.md](controls.md) |
| `AdminCommand` | Run | — | `admin = true` |

**A remote that carries a release cannot take a phase that would refuse the release.**
`Block(false)` lowers a guard and `HeavyCharge(false)` / `HeavyAttack` end a charge, and nothing
cancels either when the run pauses. Declare `fighting` on them and a player holding guard as the
boss dies keeps guarding, slowed, behind the victory screen. So they declare only `standing`
(Downed already clears guard and charge, so refusing a Downed release loses nothing), and
`CombatService` refuses the *press* half while paused itself.

A phase refusal is counted by Telemetry as `phase:<name>`, naming the one that failed.

`rate = "custom"` is not an escape hatch, it is the honest answer for anything fired from a drag
or a held trigger: a flat per-second number cannot describe a burst, and pretending it can
produces a limit that is either useless or in the way. The handler then owns a real budget — a
token bucket, a cooldown clock — and the contract records that it does.

## What the contract checks, and what it does not

`args` is a **shape** check. Types, and the family of nonsense a client can put on the wire:
wrong types, NaN, infinities. `Validate.number` rejects NaN and both infinities, because NaN
survives most arithmetic and an infinity survives `.Unit` as a NaN and gets broadcast to every
client.

What it deliberately does not check is what a value *means*. Whether a string names a real
catalogue item, whether a number is in range for this player right now, whether they can afford
it — that is the handler's, because the handler is the only thing that knows. Range checks in
the contract mean editing the contract every time a feature's rules change, and a contract that
is edited constantly is one nobody reads.

So: the contract guarantees the handler is called with the right *kinds* of thing, or not called
at all. Everything past that is the feature's own judgment.

## Refusals

Silent to the sender, counted by `core/Net/Telemetry`. A cheat learns nothing from being told
which check said no, and a legitimate client that trips a limit is a client one frame out of
date — neither wants an error dialog. The first refusal of each kind gets a warning line; the
ten-thousandth gets its count, printed when the player leaves.

## Remotes versus replicated state

**A remote is for events. An attribute is for state.**

A remote says *something happened* — a button was pressed, a shot was fired. It has no current
value, so there is nothing to read back and nothing to get out of sync.

State the client displays should be an attribute on the player or on an instance. It replicates
on its own, needs no "send me the current value" remote, survives a client joining late, and
reaches *every* client rather than the one that asked. `hooks.useAttribute` turns one into React
state in a line. The `Dash` and `Spin` remotes answer by writing `DashReadyAt` / `SpinReadyAt`
attributes rather than replying to the client who fired them — that is the pattern to copy (see
[combat.md](combat.md)).

Getting this backwards produces the bug that is hardest to find: two sources of truth for one
value, agreeing in every test and disagreeing on a slow connection.

### A remote carries no sentences

What a player reads is sent as `Text.msg(id, args)` and written on the client, in that player's
language. See [localization.md](localization.md#the-server-sends-an-id).

### Attribute names come from the registry

An attribute is addressed by nothing but its name, and nothing ties the server's spelling to the
client's: `SetAttribute("Downed")` on one side and `GetAttribute("Dowend")` on the other is a
client that reads `nil` forever, and no error anywhere. So every name lives in
[`shared/core/Attr.luau`](../src/shared/core/Attr.luau), grouped by the instance that holds it —
`Attr.World.RunState`, `Attr.Player.Downed`, `Attr.Enemy.Phase`, and smaller groups for
characters, hazards, drops, weapons, maps and rig joints. Each value is the real attribute name,
so a constant can be renamed without renaming what replicates.

Two things hold it in place:

- **A miss throws.** Each group's metatable errors on an unknown key ("`Attr.Player.Dwoned` is
  not a registered attribute"), so a typo fails at first use instead of answering `nil`. Known
  keys are plain fields and never reach the metamethod, so a per-frame read costs what a string
  literal did.
- **The `attributes` suite** (`make test ONLY=attributes`) reads every file under `src/` and
  fails, with file and line, on a string literal passed to `SetAttribute`, `GetAttribute`,
  `GetAttributeChangedSignal` or `useAttribute`; a literal in a `useAttributes` name list or in a
  list a loop feeds to one of those calls; a literal compared with an `AttributeChanged`
  handler's name; a literal held or compared as an `…attribute` field outside Config; any
  `Attr.<Group>.<Name>` the registry does not have; and any `…Attribute` value in Config (such as
  an ability's `readyAttribute`) that no group registers.

Adding replicated state is therefore: a line in `Attr`, then the write and the read through it.
Names built at runtime stay dynamic — `Flags.attribute(name)` for feature flags,
`Attr.abilitySlot(slot)` / `Attr.abilityLevel(slot)` for the drafted slots — and a name that is
data (`Config.ABILITIES[id].readyAttribute`) stays a string in Config, checked by the suite.

A write nobody reads is replication paid for every frame by every client. Before adding a name
for "someone might want it", check that something reads it — a `useAttributes` list, a debug
panel, or Studio's Properties pane counts, and say which in the comment.

A server→client broadcast needs no contract entry. The contract is about what a *client* is
allowed to send.

## Adding a remote

1. A line in `shared/core/Net/Remotes.luau` — the name, created by the server, waited for by the
   client.
2. A line in `shared/core/Net/Contract.luau` — rate, its `place` (leave it out only if both
   places really serve it), its phases, and whatever else applies. A phase the game does not
   have yet is a name in `Contract.PHASES` plus its predicate in the Run's `Dispatcher.init`
   (`src/server/places/Run.luau`), both in the same change.
3. A `Dispatcher.connect("Name", Handler.fn)` in the wiring module of each place that serves it
   (`src/server/places/Run.luau`, `Lobby.luau`), before that module's `Dispatcher.seal()`.

Miss the second and the third throws at boot, by design.

## The client report channel

`Diagnostic` is the one remote whose payload outlives the session — it ends in a DataStore. So
it is validated twice: once here as a table, and once field by field by `ClientReport.parse`,
which `LogSink.onClientReport` calls.
A channel a client can write to persistent storage through is one an exploiter will try to fill,
and the identity on a report is stamped server-side rather than taken from the payload. See
[telemetry.md](telemetry.md).
