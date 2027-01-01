# Progression: earning and spending Cenizas

A run pays Cenizas into the saved profile, and the Lobby sells permanent unlocks for them. What a
run is worth and what things cost is design: [`plans/gdd/progression.md`](../plans/gdd/progression.md)
and [`plans/gdd/unlocks.md`](../plans/gdd/unlocks.md).

| Piece | Does |
|---|---|
| `shared/core/Config/Progression.luau` | The amounts, the difficulty multipliers and the catalogue |
| `shared/features/progression/Progression.luau` | The rules: `payout`, `due` (what one payment still owes), `weeklyOwed`, `refusal`, `buy`, `encodeIds`. Pure, with a `selfTest` |
| `shared/features/progression/PermanentStats.luau` | What the owned nodes and perks, and the run's combat blessing, add; read by the server's rules and the client's prediction |
| `shared/features/run/RunFlow.luau` | Counts what a run is paid for; `totals` hands it over |
| `server/features/progression/ProgressionService.luau` | Pays, sells, and publishes the attributes. Started in both places |
| `shared/core/Config/Feats.luau`, `shared/features/progression/Feats.luau` | The 12 Hazañas, and when each is met. Pure, with a `selfTest` ([below](#hazañas)) |
| `server/features/progression/FeatService.luau`, `FeatBadges.luau` | Grant them in the Run, and give their Roblox badges in both places |
| `client/features/progression/` | The unlocks screen in the Lobby: `ProgressionStore` and `ui/SkillTree` |
| `server/features/run/RunDirector/` | Decides when to pay. It gets `beginRun`, `payRun`, `payLeaver` and `hasProtocols` through `start(deps)` |

The profile itself, and what `update` promises, is in [persistence.md](persistence.md).

## When a run pays

| Moment | Who | Final |
|---|---|---|
| A room is cleared | Everyone in the server | Only if it wins the run |
| Defeat | Everyone in the server | Yes |
| A trip to the Lobby, unless the run has not started | Each player leaving, before every teleport attempt | Yes |
| A profile turns `ready` after one of these | That player, with the totals of the last payment made to everyone | Same as that payment |

- **Payment comes before `RunState` changes**, so the result screen never opens on a payment that
  has not arrived.
- **The run is paid before the vote to play again opens**, so the next run never starts with the last one
  owed ([run.md](run.md#playing-again)).
- **A teleport is paid before it starts.** Afterwards the next server may hold the profile, and
  `update` refuses. For the same reason nothing is paid from a `forget`.
- "Final" only decides whether `run-paid` is recorded. A player whose teleport fails keeps playing
  and keeps being paid.
- The admin commands that clear a room or force a victory or defeat pay like the real thing, into
  the real profile, the weekly trial included. A forced victory is not a run won (below); clearing the
  last room by command is.

## The ledger

Every payment is for the whole run so far. `ProgressionService` remembers what the run already paid
each user id and adds only the difference (`Progression.due`), so paying twice for the same
progress adds nothing.

- It goes up only when `ProfileService.update` answered `true`. A payment that was refused is still
  owed, and the next one covers it. A profile that turns `ready` late, or after its player
  reconnects, is paid at once for what the last payment to everyone covered.
- It is keyed by user id, not by `Player`: someone who drops and reconnects to the same run is not
  paid again. That is why the service has no `forget`.
- `beginRun` empties it, with the marks of the trial and the win, and clears the last run's breakdown. `RunDirector` calls it on every fresh
  start and retry, and when a run is abandoned for the start screen.

## Protocols and the weekly trial

Which protocols a run has is [run.md](run.md#containment-protocols). They pay in three ways:

- **The bonus** goes into `Progression.payout` as `RunTotals.protocols`, a fraction of the base, and is
  owed and paid like the rest.
- **The weekly trial** pays 300 (`WEEKLY_TRIAL_PAYOUT`) once a week to each player, with the payment that
  covers floor 3. The Cenizas and the week (`weeklyTrial`) are written in the same `update`, so they
  cannot be saved apart, and the saved week is what stops a second payment in any run or server.
  A run from an older week than the saved one owes nothing: writing the older week back would let the
  newer one be paid again.
- **`clears` goes up once per run won**, for everyone paid for the victory, on any difficulty. The first
  one unlocks the protocols. `RunTotals.won` is false for a victory forced by an admin
  (`RunFlow.State.forced`).

## The blessing and the boost

`extrasFor(player)`, from `BlessingService`, gives `Progression.payout` the two extras that belong to the
players: `blessing`, the same for the whole group, and `boost`, their own
([monetization.md](monetization.md#blessings)). They add to the protocols and never multiply, up to
`CURRENCY_EXTRA_MAX`. Neither goes down during a run, so a payment never has to be taken back. Fortuna
starts at the first cleared room, and that payment covers what was paid without it.

## Hazañas

Twelve goals met once, each paying a fixed amount ([the design](../plans/gdd/progression.md#hazañas)).
`FeatService` knows who is in the run and who fell, and `Feats` says which ones a moment meets.

| Told by | When | For |
|---|---|---|
| `RunDirector` | A boss really dies, floor 1 is cleared, a run is won or lost | Everyone present, downed or not. Not somebody on their way home (`ReturnTrip` = `going`) or leaving |
| `ReviveService.onRescue` | A proximity revive is completed | Each rescuer |
| `ReviveService.onFall` | Somebody is downed, or dies without being downed (the void, a reset) | Nobody: it breaks *Filo Unido* until the next room and *Juramento Inquebrantable* until the next run |

- **The mark and its Cenizas are one `update`**, and what is already marked is never earned again, so
  neither rejoining nor replaying pays twice.
- **They are apart from the run's payment:** no extra multiplies them, and they are not in the ledger, the
  `RunEarned…` attributes or `run-paid`. The balance on the result screen does include them.
- **A profile that is not `ready` earns nothing, and nothing is kept for later.** Unlike the run's payment.
- **Rescues are saved** (`featRevives`) and stop counting at the target. **Runs in a row are not:** they live
  in the Run's server, so in the Lobby an unfinished *Otra Vez Juntos* always reads 0/3, which is true, because
  the next trip starts them again.
- **Admin commands:** a victory or defeat that is forced reports nothing. Clearing a room by command counts, as
  it does for `clears`, but kills no boss.
- **The notice** is a line of `RunNotice` ([run.md](run.md#playing-again)), sent once it is saved.

**Badges.** Four have a `badgeKey`, looked up with `Environment.id`; `0` awards nothing
([environments.md](environments.md#what-must-be-environment-scoped)). `FeatBadges` works after the feat is
paid and never affects it. It also runs when a profile turns `ready`, in both places, for every feat already
saved: that covers feats earned before the badge existed and awards that failed. A player who deletes a badge
from their Roblox profile gets it back the same way. Studio never awards a badge: `AwardBadgeAsync` answers
`false` there, so a `badge-failed` line in Studio is expected.

To add a feat: an entry in `Config.FEATS`, with an id that will never change, and its rule in `Feats`. The
`selfTest` fixes how many there are and what they pay in all, and fails if an entry can never be met or a badge
key is missing in a row of `ENV_IDS`.

## Purchases

| Remote (Lobby only) | Buys |
|---|---|
| `BuyTreeNode(id)` | A node of the skill tree |
| `BuyUnlockable(id)` | An ability for the run's upgrade pool |
| `BuyPerk(id)` | A run perk |

The server decides everything from the saved profile; the client only names an id. A refusal is
silent to the client, changes nothing, and is counted by `core/Net/Telemetry` under the remote's
name:

| Reason | Means |
|---|---|
| `unknown` | The catalogue has no such id |
| `owned` | Already bought. The second press of a double click ends here |
| `locked` | None of the nodes or perks that open it is owned |
| `poor` | Not enough Cenizas |
| `unsaved` | No ready profile, or its session is ending |
| `paused` | Buying is switched off ([kill switches](environments.md#kill-switches)). The screen says so on the button |

The refusal is checked before `update`, not inside it: an error in there is recorded as
`persistence/update-failed`, which means a bug.

A purchase is not a confirmed save. It goes out with the next autosave or when the player leaves,
together with the Cenizas it cost, so the two can never be saved apart.

## Attributes

On the `Player`, registered in `Attr.Player`:

| Attribute | Holds |
|---|---|
| `Currency` | The balance |
| `OwnedNodes`, `OwnedAbilities`, `OwnedPerks` | Owned ids as text; read them with `Progression.decodeIds` |
| `RunEarnedEnemies`, `RunEarnedRooms`, `RunEarnedFloors`, `RunEarnedBosses` | The lines of this run's payment |
| `RunEarnedProtocols`, `RunEarnedBlessing`, `RunEarnedBoost` | What each extra added to it; 0 without any. With the four above and the trial they add up to the total |
| `RunEarnedTrial` | 300 in the run that paid the weekly trial, absent in any other |
| `RunEarnedTotal` | What this run has paid, the trial included |
| `Feats`, `FeatRevives` | The Hazañas done, as text like the owned ids, and the rescues counted so far |
| `HasProtocols` | Whether they have won a run. `false`, not absent, without a ready profile |
| `TrialPaidWeek` | The last week whose trial paid them (`profile.weeklyTrial`), 0 for none. This week's is paid if it is not below `World.TrialWeek`, so a new week needs no write |

The first four, `Feats`, `FeatRevives` and `TrialPaidWeek` are written when `ProfileStatus` turns `ready`, after a payment,
after a purchase and after a Hazaña.
Without a ready profile only `HasProtocols` is, so an absent `Currency` means "not known", not 0.

The `RunEarned…` ones are absent until the run has paid this player. A run worth nothing writes
zeros; a run that could not be saved writes nothing, and that is how the two are told apart. If the
profile stops being `ready` during the run they keep the last payment, so read them together with
`ProfileStatus`.

## What the unlocks do in a run

`PermanentStats.of(player)` sums what the player owns, one number per `MetaStat`
(`Config/Progression.luau` says which are fractions, points or flat amounts). It reads the replicated
`OwnedNodes`, `OwnedPerks` and `Blessing`, so the server and that player's client get the same numbers from the
same call. A server rule and its prediction must both use it, or the HUD and the server disagree.

- The table is frozen and cached until an attribute changes: cheap in a hot path, so nobody copies
  it.
- Before the profile is `ready` every stat is 0. A profile that arrives mid-run applies from then on.
- An unknown stat name throws.

| Stat | Acts in |
|---|---|
| `maxHealth`, `damage`, `speed`, `crit`, `lifeOnKill`, `heavyCharge` | Merged with the run's cards in the `Upgrade*` attributes (`PermanentStats.mergedAttributes`, called by `UpgradeService`) |
| `heavyFinisherDamage` | `CombatService`: third combo hit and charged heavy |
| `eliteArmorDamage` | `CombatHits`, as `HitInfo.armorMult`; also a shot returned by a parry |
| `abilityCooldown` | `CombatModifiers` and the client's `Status` and `Clock`. Abilities only, never the Dash |
| `abilityDuration` | `CombatAbilities` |
| `healingTaken`, `healingGiven` | `CombatCommon.heal`, the only way combat heals |
| `coupHeal` | `CombatCoup` |
| `dashDistance` | The client's `DefensiveInput`: the client moves the character |
| `perfectDodgeWindow`, `perfectDodgeSlowSeconds` | `CombatDodge` |
| `parryWindow`, `blockReduction`, `blockCooldown`, `parryStunSeconds` | `CombatDefense` (the cooldown also in the client's `Status` and `Clock`, the stun also in `EnemyService/Common`) |
| `parryProjectileDamage` | `EnemyService/Projectiles` |
| `reviveHealth`, `reviveSeconds`, `reviveImmunitySeconds` | [revive.md](revive.md) |
| `styleGain`, `dropChance` | [style.md](style.md) |
| `buffDuration` | `CombatService.applyDrop`, and `Clock` for the HUD's bars |
| `rerolls`, `upgradeChoices` | [upgrades.md](upgrades.md) |

Permanent damage and speed **add** to the run's cards (`1 + 0.20 + 0.10`); reductions **multiply**
(`0.8 × 0.9`). The run's own caps cover both together. `CombatInvariants` checks that a full tree
keeps the timings sound.

What the player owns also decides their pool: `Progression.abilityPoolFrom` gives the free abilities
plus `OwnedAbilities`.

## The unlocks screen

`SkillTree` opens at the tree stand of the Lobby ([hub-and-party.md](hub-and-party.md#the-shared-lobby)).
It has a tab for each kind of unlock, and the tree tab shows one branch at a time. The fourth, **Hazañas**, sells
nothing.

- **`ProgressionStore` holds only what the player is doing:** the tab, the branch, the selection, and
  the purchase in flight. The balance and what is owned are read from the attributes and never copied.
- **The screen asks the same rule as the server.** `Progression.refusal` gives the state of each item,
  and `Progression.missing` names what would open a locked one.
- **Select, then buy.** A press selects. The window's primary button buys, or is disabled with the
  reason next to it; `Offer` decides which. On a compact screen the selection is a second step:
  `deselect` goes back, `last` is where the gamepad's focus returns to, and `lastScroll` how far down
  the list was (`useKeptScroll`).
- **The server never answers a purchase.** The item turning up in its attribute is the answer. If it
  does not in `PURCHASE_TIMEOUT_SECONDS` (4), the button comes back and says the purchase did not go
  through. That notice belongs to its item, so it is not seen while another one is selected, and the
  same goes for the one that says it did (`ProgressionStore.bought`).
- **Without a ready profile** it shows prices and dashes, and sells nothing.
- **It has no list of its own.** A new entry in `TREE_NODES`, `ABILITY_UNLOCKS` or `RUN_PERKS` appears
  by itself. It needs its texts ([localization.md](localization.md)), and an ability also needs
  its emblem in `ABILITY_MAP` (`client/ui/theme/CardEmblems`), or it gets the generic one.
- **The Hazañas have no detail pane.** `CardPane.Feats` takes the whole width and each card says
  everything. A card is in a `Frame` with nothing to press, `Selectable` so that a gamepad can scroll
  the list.
- **The focus is told how to walk the fork.** In `TreePane`, right from the second node takes the A path
  and down the B path (`LINKS`); from there up and down cross over.
- **The branches move on a phone.** They are a line over the tree on a wide screen, two lines of three on
  a phone held upright, and a scrolling rail at the left (`BranchRail`) on one held sideways, where a line
  would leave no room for two lanes of nodes. `TreePane` keeps the lanes a tile and `SPACE.M` apart: a name
  drops to one line where they do not fit, and then the pane scrolls.
- **The whole tile presses,** name and price included, not only the disc.
- It is built from [the kit](ui-design-system.md#designing-a-screen), from
  `ui-mockups/design/skill-tree.html`. `SkillTree` reads the store and the attributes and lays out the
  window; `BranchRail`, `TreePane`, `CardPane` and `DetailPane` draw what it gives them. `Items` turns the config and
  the profile into what they draw.

## The result screen

`RunResult` reads the attributes and `RunEarnings` draws them (both in `client/features/run/ui/`).
The breakdown shows only when `ProfileStatus` is `ready` and `RunEarnedTotal` is set, zeros included.
Otherwise one line says the run was not saved, and it gives way to the breakdown if the profile turns
`ready` while the screen is open. Amounts are written by `Text.number`.

`PROTOCOLOS` and `RETO SEMANAL` have a line only when they paid something.

Every line on the screen has a known height, so `ResultPlan` knows what fits before drawing. The facts
take what the squad, the blessings and the buttons leave, and scroll when that is not enough, with the total
fixed under them ([run.md](run.md#what-fits-on-the-result)).

| Layout | When | Shape |
|---|---|---|
| Wide | The layout is not compact | Summary and Cenizas side by side, and the squad beside them in a group |
| Phone held sideways | Compact | Alone, side by side. In a group, one under the other beside the squad |
| Phone held upright | Compact, taller than wide | Summary, Cenizas, then the squad |

A new line of Cenizas is a row of `RunEarnings`'s `SOURCES`; a new one of the summary also changes
`ResultPlan.STAT_LINES`.

## Reading what happened

```
make logs ARGS="--area progression"
```

| Code | Fields | Means |
|---|---|---|
| `run-paid` | `userId`, `amount`, `total`, `trial` | A run ended for this player. `total` is what the whole run paid, `amount` the part added by this last payment, and `trial` the part of `total` from the weekly trial, absent if none |
| `feat-earned` | `userId`, `amount` | A Hazaña was saved and paid. The detail is its id |
| `badge-failed` | `userId`, `badge` | Its Roblox badge was not awarded, and the detail says why. It is tried again when they join |
| `bought` | `userId`, `kind`, `id`, `cost` | A purchase went through. `kind` is `node`, `ability` or `perk` |

How much everybody earns and spends, in charts, is in [analytics.md](analytics.md#what-they-buy).

Rooms cleared along the way are not recorded. Leaving from the result screen does not record the
run a second time.

## Known limits

- **A dropped connection loses the enemies of the room in progress.** Everything up to the last
  cleared room is already paid.
- **A player who joins mid-run, or on the result screen, is paid for the whole run**, from its first
  room. Only the party that travelled together can join.
- The HUD bars of Rugido, Coraza and Barrera do not know `abilityDuration` (nor the ability's level):
  the bar stays full a little longer. The seconds shown are right.
- A kill by a poison tick counts for whoever cast the poison. If they have left the game it has no
  killer, so no `dropChance` counts for it.

## Verifying

`make test ONLY=shared` covers the rules and `make test ONLY=ui` the store. The service, its wiring,
the attributes and both screens need Studio. In a Studio session, setting `Currency` on the server's
`Player` changes only what the client sees: the server then refuses the purchase, which is how to see
the 4 s notice.
