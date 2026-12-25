# Analytics: what players do

`LogSink` answers what broke ([telemetry.md](telemetry.md)). This answers what players do, through Roblox's
analytics events. The questions are design: [`plans/gdd/progression.md`](../plans/gdd/progression.md#qué-se-mide).

| Piece | Does |
|---|---|
| `shared/core/Config/Analytics.luau` | The names the dashboards show: funnels, steps, events, transaction types |
| `shared/features/analytics/PlayEvents.luau` | Which event each moment is, and its fields. Pure, with a `selfTest` that also checks Roblox's limits |
| `server/features/analytics/EventReporter.luau` | Sends them. Started first in both places, right after `LogSink` |

No feature requires `EventReporter`. The place wiring hands its functions to whoever decides each moment:
`RunDirector` (`events`), `ReviveService`, `ProgressionService`, `FeatService`, `UpgradeService`, `Travel`,
`PurchaseService` and `DebugService`.

## Which event answers which question

In Creator Hub, open the experience and its Analytics. The develop and the production experience each have
their own.

### Where runs end

| Look at | Event | Fields |
|---|---|---|
| **Funnel** page, `Lobby` | `Lobby joined` → `Run launched` | `From - A run` or `From - Outside` |
| **Funnel** page, `Run` | `Run started` → `Room 1 cleared` → `Floor 1 cleared` … `Floor 4 cleared` → `Victory` | `Difficulty`, `Size` (1 is solo), `Start` |
| **Explore** page | `RunLost`, one per player who lost | `Place - F2 R3`, `Difficulty`, `Enemy` |

- `Start` is `From the Lobby` or `Play again` (staying in the same server).
- `Enemy` is the kind that downed the last player to fall, a key of `Config.ENEMY_KINDS`. `none` is a death
  no enemy caused, like resetting the character, even if they reset after an enemy had downed them.
- Clearing floor 5 is the victory, so it has no step of its own.
- Leaving a run on purpose is no event. It is a player who stops advancing in the funnel and has no `RunLost`.

### Who plays again

| Look at | Event | Fields |
|---|---|---|
| **Explore**, counting unique users | `RunStarted`, one per player and run | The same as the first step of `Run` |
| **Explore**, counting unique users | `RunRepeated`, one per player who starts another run without leaving the game | `Start`, `Group`, `Difficulty` |

The users of `RunRepeated` over the users of `RunStarted` is the share who play a second run. `Group` is
`Alone` (solo both times), `Same` (exactly the players of the last run) or `Changed`.

**It is per sitting.** Coming back tomorrow is not a `RunRepeated`: that would need a new field in the saved
profile, and Roblox's own retention charts already cover it.

### What they buy

| Look at | Event | Fields |
|---|---|---|
| **Explore** | `ProductBought`, one per Robux purchase delivered | `Product` (a key of `Config.PRODUCTS`), `Place - lobby` or `Place - run` |
| **Economy** page, sources of `Cenizas` | `RunPayout`, `Feat`, `WeeklyTrial` | The item is the feat, or `run` / `weekly_trial` |
| **Economy** page, sinks of `Cenizas` | `TreeNode`, `Ability`, `Perk` | The item is the id of what was bought |

A run pays room by room ([progression.md](progression.md#when-a-run-pays)), so it is several `RunPayout`: add
them up, do not count them.

### Which cards they take

`CardOffered`, on **Explore**: one per card of an offer the player answered, with `Card`, `Rarity` and
`Choice - Taken` or `Choice - Passed`. Both halves are needed: rarities weigh what is offered, so times taken
says little without times offered. An ability is one card, new or a level up. Cards the server picks by
itself are not sent.

## Why two funnels

A trip from the Lobby to the Run crosses two servers, and one funnel would need its session id to cross too.
It could travel in the teleport data, but the numbers would come out wrong:

- Playing again starts a run with no Lobby step. **Roblox counts a skipped step as completed**, so each
  replay would add a Lobby conversion that never happened.
- **A funnel is only broken down by the fields of its first step.** At `Lobby joined` nobody has chosen a
  difficulty or a group, so the floors could not be broken down by either.

So a session of `Lobby` is one stay in the Lobby, and one of `Run` is one run. Neither id leaves its server.
Players lost on the trip are the gap between `Run launched` and the `Run started` with
`Start - From the Lobby`. The reason is in `make logs ARGS="--area travel"`.

`Run launched` means Roblox accepted the teleport. A trip that then fails and is launched again from the same
visit counts once.

Somebody who joins a run already going gets `Run started` then. Their next step marks the ones between as
completed, which is the same rule at work: read the first steps with that in mind.

## What does not count

- **Studio.** Nothing is sent: Roblox takes events from published servers only.
- **A run an admin has touched.** The first admin command stops the runs of that server from counting, before
  it acts and until the server closes, because what it changes can outlast the run. The two that change
  nothing in the run are exempt (`DebugCommands.touchesRun`): `dumpCombatTrace` and `simulatePurchase`.
  Purchases keep counting. In production admin commands are off.
- **Players on their way back to the Lobby**, who are no longer in the run.

In the develop experience, a simulated purchase does count as `ProductBought`, and each `make smoke-teleport`
leaves a run started and abandoned.

**No personal data.** The API takes the `Player`, and no field says who they are: no names, no user ids.

## It cannot break a run

No handler yields, and every one runs protected. The first failure in a server is recorded as
`analytics/send-failed` in `make logs`; later ones are silent, because whatever makes one event fail makes
them all fail.

The flag `ANALYTICS` switches everything off without publishing
([kill switches](environments.md#kill-switches)). It is read at each send. A run that was going when it was
switched back on shows its later steps with the ones between filled in.

## The limits

Checked against Roblox's documentation on 2026-12-25. Over a limit, Roblox groups what is left as "Other" or
drops it, with no error. `PlayEvents.selfTest` fails first for those marked *tested*.

| Limit, per experience | Roblox | We use |
|---|---|---|
| Requests per minute | 120 + 20 per player online | About 6 per player and room |
| Funnels | 10 | 2 |
| Steps in a funnel (*tested*) | 100 | 7 |
| Custom event names | 100 | 5 |
| Fields per event (*tested*) | 3 | 3 |
| Values of the fields, all together (*tested*) | 8,000 | 2,314 at most, counted as combinations |
| Currencies | 5 or 10, depending on the page | 1 |
| Transaction types (*tested*) | 20 | 6 |
| Items (SKUs) (*tested*) | 100 | 69 |

Charts take up to 24 hours. The **View Events** button on each page lists the latest events almost at once,
which is what to use for a test. An event leaves the dashboards 90 days after its last data.

## Adding an event

1. Its name in `Config/Analytics.luau`. Do not rename one that is live: it starts a new series.
2. The moment in `PlayEvents`, with values that are ids and never player-facing text, which can be translated.
   Count them in `testLimits`.
3. A handler in `EventReporter`, wrapped in `guarded`, passed by the place wiring to whoever decides the moment.
4. Its row above.

## Verifying

`make test ONLY=shared` covers the names, the order of the steps, the group rule and the limits. That Roblox
receives them needs a published server: play a run from the Lobby to the end and look for each step, once, under
**View Events**.
