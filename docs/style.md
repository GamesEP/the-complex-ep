# Style Rank

Design and numbers: `plans/gdd/systems.md` "Rango de Estilo" (roadmap `CD-04`). Tunables:
`src/shared/core/Config/Style.luau`.

| Module | Realm | Owns |
|---|---|---|
| `shared/features/style/StyleRank` | Shared, pure | Points per event, the repeat penalty, decay, the two-letter drop on a hit, the time-weighted average, the squad letter, the drop bonus. `selfTest` covers all of it. |
| `server/features/style/StyleService` | Server | One `StyleRank.State` per player, the 0.25 s tick, and the player attributes. |
| `client/features/combat/ui/CombatHud/StyleBadge` | Client | The top-right letter, meter and squad letter (hook-free; `CombatHud` reads the attributes). The colours are `Config.STYLE_LETTER_COLORS`. |
| `client/features/run/ui/RunResult` | Client | The "Estilo (media · mejor)" line (`RunSummary`). |

## Where the points come from

Nothing here has a remote: every event is something the server already decided, so
`CombatService` reports it through the `onStyle(player, event, key)` / `onStyleHurt(player)`
callbacks the Run's wiring injects (`StyleService.award` / `StyleService.onHurt`). Combat never
requires the style feature by path.

- **An action, once, on its first connect.** A hitbox or area hit carries `styleEvent` and
  `move` (`HitboxSpec`, `AreaHitSpec`); `CombatHits.awardAction` fires the first frame it hits
  anything. Combo hits are `hit` / `finisher` with `move = "combo1".."combo3"`, the charged heavy is
  `heavy`, abilities are `ability` with their id. Over Drive and Vórtice, which call `hitEnemy`
  directly, award on their first connect themselves.
- **The repeat penalty keys on `move`.** Hit 1 and hit 2 of the combo are different actions; two
  Torbellinos in a row are the same one. Repeating any of the last `STYLE_REPEAT_MEMORY` actions
  earns `STYLE_REPEAT_FACTOR` of its points. The player's permanent `styleGain` multiplies
  the result.
- **Inside `hitEnemy`:** `armorBreak` when an elite's armour was up before the hit and is down
  after it (and the elite lived), and `teamCombo` when the enemy is in `hitstun` and another
  player hit it within `STYLE_TEAM_COMBO_WINDOW`. Both are bonuses on top of the action's award.
- **`parry`** from `CombatDefense.hurt`'s parry branch; **`coupDeGrace`** from `CombatCoup`.
- **A landed hit** (`resolvedOutcome == "hit"` with damage) calls `onStyleHurt`. Blocked,
  parried, dodged and barrier-absorbed hits do not: they were the right answer.
- **`perfectDodge`** from `CombatDodge.onDodged` (`CD-05`).

The best score of the run, above letter D, also counts towards the result titles ([run.md](run.md#titles)).

## Live, reset and decay

`StyleService.start({ isInRun, isPaused })` takes RunDirector's two predicates. Outside a fought
run nothing is awarded, and the tick keeps the clocks current without decaying or integrating, so
a pause or a result screen does not drain the meter or skew the average. `RunDirector` calls
`resetStyleAll` at the same three points it calls `resetReviveAll` (new run, retry, back to
preparing), which puts everyone at D with an empty average.

## Attributes

On the player, written only when they change:

| | |
|---|---|
| `StyleRank` | Letter index, 1 (D) .. 7 (SSS). Also read by teammates' HUDs for the squad letter. |
| `StyleMeter` | 0..1 progress to the next letter, rounded to hundredths so decay does not replicate every tick for nothing. |
| `StyleBest` | Highest letter this run. |
| `StyleAverage` | Time-weighted average letter index, one decimal. |

A climb plays `styleRankUp` (or `styleRankTop` at SSS) for that player only, through
`CombatSfx:FireClient`: four players' rank-ups in one cue would be noise.

## Balance

Retuned after the first playtest (letters climbed too slowly and fell too fast): thresholds
`0 / 50 / 130 / 240 / 380 / 560 / 780`, repeats remembered for 3 actions at 50%, and idle decay
12 points/s after 4 s (was 40/s after 2 s). `StyleRank.selfTest` asserts the intent rather than the
numbers: a clean combo plus a heavy reaches C.

## Sobrecarga meter

The same award that moves the letter fills `OverchargeMeter` while one of their slots holds Sobrecarga
(`Overcharge.gain`, faster at higher letters, not during a burst). `consumeOvercharge` is what
`CombatService` calls to spend it; the burst itself is combat's (see `docs/combat.md`).

## The drop bonus

`EnemyService` reports a kill synchronously from inside `damage`, so `CombatHits.hitEnemy` sets
`ctx.currentAttacker` around the damage call and `CombatService.currentAttacker()` names the
killer while `onKill` runs. The Run's wiring passes `StyleService.dropBonus(killer)` plus the killer's
permanent `dropChance` (`ProgressionService.dropBonus`) to `DropService.maybeSpawn`. A kill by a poison
tick has no current attacker; its killer is the poison's caster (`kill.by`). A kill nobody caused (a
Detonante's friendly fire, a hazard) has no killer and no bonus.

## Not verified offline

The points, decay and averages are asserted by `StyleRank.selfTest`. That the right events reach
it — and the HUD plate's look — need Studio.
