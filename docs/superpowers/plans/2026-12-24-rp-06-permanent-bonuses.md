# Permanent Bonuses in the Run (RP-06) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Everything bought in the Lobby (42 tree nodes, unlocked abilities, 4 run perks) takes effect in the next run.

**Architecture:** One shared module, `PermanentStats.of(player)`, turns the replicated `OwnedNodes` / `OwnedPerks` attributes into the table `Progression.bonuses` returns. Server rules and client prediction both read it, so they cannot disagree, and a client cannot change the server's copy of an attribute. Six stats that already have a run-upgrade attribute are added into it by `UpgradeService`; the rest are read where they act.

**Tech Stack:** Luau `--!strict`, Lune self tests, React-Luau, Charm.

**Spec:** `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage A), `plans/gdd/unlocks.md`

## Global Constraints

- Amounts come from `Config/Progression.luau` through `PermanentStats`; never write a number from the tree in another file.
- A player with no ready profile has no `Owned*` attributes: every bonus is 0, the ability pool is `Config.FREE_ABILITIES`, and nothing errors.
- The tree never touches the Dash's cooldown or its invulnerability, nor `UpgradeParryBonus` (any amount above 0 switches on the whole Represalia Sagrada wave).
- Reductions multiply (`x * (1 - amount)`) and keep the existing floors; flat amounts and additive fractions add.
- Reroll and the fourth card never affect the starter offer.
- A client's prediction and HUD must use the same number as the server's check, for every cooldown and duration both know.
- Pure rules in `shared/` get their case in the module's `selfTest`. Player-facing text in Spanish.
- Server features take each other through `start(deps)`, never by path. `shared/features/*` may be required from anywhere.
- Offline check: `make test ONLY=<suite>`; full: `make -j2 --output-sync=target check` (needs `export PATH="$HOME/.rokit/bin:$PATH"`).

## Review Focus

- A profile that turns ready after the run began (someone joining late): max health, pool and rerolls catch up without a respawn, once. Task 1.
- A player who leaves while their Santuario zone still heals others: the zone keeps their "healing given" and never errors. Task 3.
- An offer rerolled while a second one waits in the queue, or while the player is choosing which slot to replace: only the visible offer changes, and the replace view closes. Tasks 1 and 4.
- Two rescuers with different perks on one downed player: the faster one's time counts, and the ring's countdown shows it. Task 3.
- `C`, `G`, D-pad down and right stick pressed with no offer open, or with only three cards: nothing happens and the key still reaches whatever else uses it. Task 4.

---

### Task 1: The stats, the six that merge, the pool and the reroll

**Files:**
- Create: `src/shared/features/progression/PermanentStats.luau`
- Modify: `src/shared/features/upgrades/UpgradePool.luau`, `src/server/features/upgrades/UpgradeService.luau`, `src/shared/core/Net/Remotes.luau`, `src/shared/core/Net/Contract.luau`, `src/server/places/Run.luau` (wiring), `docs/net-contract.md` (row)

**Interfaces — produces:**
- `PermanentStats.from(nodes: any, perks: any): { [string]: number }` (pure; attribute values in, `Progression.bonuses` result out)
- `PermanentStats.of(player: Instance): { [string]: number }`: the same from the instance's attributes, cached per instance (weak keys) and recomputed only when either string changed. Safe in a per-frame loop. The result is shared: callers never write to it.
- `UpgradePool.RollOptions = { abilities: { string }, choices: number }`; `rollStarter(build, options, rng?)`, `rollRoomOffer(build, options, rng?, floor?)`
- `UpgradePool.reroll(build, offerId: number, options, limit: number, rng?, floor?): boolean`
- `PlayerBuild.rerollsUsed: number` (0 in `initial()`)
- Remote `RerollUpgrade(offerId: number)`: `place = RUN`, `rate = 4`
- `Remotes.UpgradeOffer` payload gains `rerolls: number`, how many the player may still use on the shown offer (0 for a starter)

- [ ] **Step 1: tests.** In `PermanentStats.selfTest`: `from(nil, nil).damage == 0`; `from("offense_1,offense_a1", nil).damage` is 0.06; `from(nil, "fast_revive").reviveSeconds == 1.5`; two reads of an unchanged stub instance (`{ GetAttribute = ... }`) return the same table, and a changed string returns a new one. In `UpgradePool.selfTest`: a starter from the three free abilities holds exactly those three; a room offer with `choices = 4` has 4 cards with distinct ids; over many seeded rolls with the free pool, no card names an ability outside it; `reroll` replaces the head's cards and gives it a new `offerId`, shows none of the card ids it replaced, leaves the queued offer behind it untouched, raises `rerollsUsed`, and returns `false` (changing nothing) for a starter, a stale `offerId`, an empty queue, or `rerollsUsed >= limit`.
- [ ] **Step 2:** `make test` fails on them.
- [ ] **Step 3: implement.** `rollRoomOffer` draws unowned abilities from `options.abilities`; owned ones still level up even if they are not in it (admin commands can equip any). The reroll leaves out the replaced ids while enough other candidates remain. `UpgradeService`:
  - options per player: `abilities` = `Progression.abilityPool` of the profile's `OwnedAbilities` (decode the attribute; add a small pure `Progression.abilityPoolFrom(text: any)` if that avoids building a fake profile), `choices` = `Config.UPGRADE_CHOICES + stats.upgradeChoices`.
  - `syncAttributes` adds: `UpgradeMaxHealthBonus` + `maxHealth`; `UpgradeDamageMult` + `damage`; `UpgradeSpeedMult` + `speed`; `UpgradeCritChance` + `crit`, at most `Config.MAX_CRIT_CHANCE`; `UpgradeLifeOnKill` + `lifeOnKill`; `UpgradeHeavyChargeMult` × (1 − `heavyCharge`), at least `Config.MIN_HEAVY_CHARGE_MULT`. Put that sum in a pure function with a test.
  - when `OwnedNodes` or `OwnedPerks` changes on a player: sync, push the offer again, and call `onUpgradesChanged(player, gained)` where `gained` is how much the max-health bonus rose (0 if it did not).
  - `onRerollUpgrade(player, offerId)`: refused rerolls push the current offer again, like a refused pick.
- [ ] **Step 4:** full check green. Stage.

### Task 2: Combat, defence and movement

**Files:** Modify `src/server/features/combat/CombatService/{init,CombatHits,CombatDefense,CombatDodge,CombatModifiers,CombatAbilities,Types}.luau`, `src/server/features/enemies/EnemyService/{init,Elite,Projectiles,Actions,ExpandedActions,Motion}.luau`, `src/shared/features/combat/{CombatModifiers,Defense,CombatInvariants}.luau`, `src/shared/features/enemies/Elites.luau`, `src/client/features/combat/CombatInput/{Status,DefensiveInput}.luau`, `src/client/features/combat/ui/CombatHud/Clock.luau`

**Interfaces — consumes:** `PermanentStats.of(player)` from Task 1. `maxHealth`, `damage`, `speed`, `crit`, `lifeOnKill`, `heavyCharge` already act through the `Upgrade*` attributes: do not apply them again.

| Stat | Where it acts | Rule |
|---|---|---|
| `heavyFinisherDamage` | server `attack` on the last combo step, and `heavyAttack` | damage × (1 + v). Not the Golpe de Gracia's lethal hit |
| `eliteArmorDamage` | the armour an elite loses to a hit by this player | armour damage × (1 + v); health damage unchanged. Carry it in `HitInfo` as `armorMult: number?` |
| `abilityCooldown` | server `CombatModifiers.abilityCooldown`, client `Status.effectiveCooldown`, HUD `Clock.slotTimes` | cooldown multiplier × (1 − v), still ≥ `Config.MIN_COOLDOWN_MULTIPLIER`, then the ability floor. One pure function in shared `CombatModifiers`, used by all three. The Dash keeps the old multiplier |
| `abilityDuration` | Rugido's damage buff, Coraza, Barrera, Santuario's zone (and the duration sent to its effect) | duration × (1 + v), after the level step |
| `dashDistance` | client `DefensiveInput` | `DASH_DISTANCE × (boost multiplier + v)` |
| `blockReduction` | `CombatDefense.hurt` | `BLOCK_DAMAGE_REDUCTION + v` |
| `parryWindow` | `CombatDefense.block` | `PARRY_WINDOW + v` |
| `blockCooldown` | `CombatDefense.block`, client `Status.blockCooldown`, HUD `Clock` | `BLOCK_COOLDOWN × (1 − v)`. `CombatInvariants` must assert the `Block` rate limit has headroom at the full tree's value |
| `parryStunSeconds` | every `stun(enemy, Config.PARRY_STUN_SECONDS)` in `EnemyService`, and the Represalia Sagrada wave | seconds + v of the player who parried. One helper in `EnemyService`, no repeated sums |
| `parryProjectileDamage` | `Projectiles.applyProjectileParry` | `PARRY_PROJECTILE_DAMAGE × (1 + v)` of the player who parried |
| `perfectDodgeWindow` | `Defense.isPerfectDodge` | window + v, passed in |
| `perfectDodgeSlowSeconds` | `CombatDodge.onDodged` | seconds + v |

- [ ] **Step 1: tests.** `Defense.isPerfectDodge`: a hit 0.16 s after the Dash is not perfect with 0 extra and is with 0.02. The shared cooldown function: 12% off a multiplier of 1 is 0.88, and at the floor it stays at the floor. `Elites.hit` (or the function you add): `armorMult` 1.15 takes 15% more armour. `CombatInvariants`: block headroom at the full tree.
- [ ] **Step 2:** they fail. **Step 3:** implement the table. **Step 4:** full check green. Stage.

### Task 3: Healing, reviving, drops and style

**Files:** Modify `src/server/features/combat/CombatService/{init,CombatAbilities,CombatCoup,CombatInfusions,CombatOvercharge,CombatCommon,Types}.luau`, `src/shared/features/combat/CombatModifiers.luau`, `src/server/features/revive/ReviveService.luau`, `src/shared/features/revive/ReviveRules.luau`, `src/client/features/revive/ReviveVisuals.luau`, `src/shared/core/Attr.luau` (or its folder), `src/server/features/run/RunDirector/init.luau`, `src/server/features/style/StyleService.luau`, `src/shared/features/style/StyleRank.luau`, `src/server/features/progression/ProgressionService.luau`, `src/server/places/Run.luau`

| Stat | Where it acts | Rule |
|---|---|---|
| `healingTaken`, `healingGiven` | every heal: the health drop, life on kill, Santuario (first burst and ticks), Golpe de Gracia, the two infusion heals, Sobrecarga's regeneration | `amount × (1 + taken of whoever is healed) × (1 + given of the healer, only when healing someone else)`. One `CombatCommon.heal(target, amount, healer?)` replaces the four copies of "min(health + amount, max)"; the arithmetic is a pure function in shared `CombatModifiers`. Not a max-health card's heal, nor the health someone revives with |
| `coupHeal` | `CombatCoup`, the finisher's own heal and the ally's | `COUP_HEAL + v` of the finisher |
| `buffDuration` | `applyDrop`: damage, defense, speed (and the timer that restores the speed) | duration × (1 + v) of whoever picks it up |
| `reviveHealth` | whoever **gets up**: `completeRevive`, and `RunDirector`'s respawn of a dead player between rooms | `ALLY_REVIVE_HEALTH_FRACTION + v` |
| `reviveImmunitySeconds` | given **by the rescuer** in `completeRevive`; with several, the largest | seconds + v. A revive with no rescuer (a cleared room) keeps the base |
| `reviveSeconds` | the rescuers in range; the shortest time wins | `ALLY_REVIVE_SECONDS − v`. The extra-helper bonus is unchanged |
| `dropChance` | the kill's drop roll, for the killer | `ProgressionService.dropBonus(player: Player?): number`, added to `StyleService.dropBonus` in `Run.luau`'s `onKill` |
| `styleGain` | `StyleService.award` | points × (1 + v), passed to `StyleRank.award` as an optional multiplier. Sobrecarga's meter fills from the same points |

- A `HealZone` keeps its owner, so an owner who left still counts.
- The downed player's ring shows seconds left from `Config.ALLY_REVIVE_SECONDS`. Publish the channel's real length, extra helpers included, in a new attribute `Attr.Player.ReviveSeconds` and use it there.

- [ ] **Step 1: tests.** Heal rule: 10 with taken 0.2 and given 0.1 is 13.2 for someone else and 12 for oneself. `ReviveRules.stepChannel` at 3.5 s completes in 3.5 s. `StyleRank.award` with 1.08 gains 8% more. **Step 2:** they fail. **Step 3:** implement. **Step 4:** full check green. Stage.

### Task 4: Fourth card and reroll on screen

**Files:** Modify `src/client/features/upgrades/ui/UpgradeChoice.luau`, `src/client/features/upgrades/stores/UpgradeStore.luau`, its `ui` test; `src/client/ui/theme/Widgets.luau` only if the banner's height changes

**Interfaces — consumes:** payload `rerolls: number`; remote `RerollUpgrade(offerId)`.

| | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Fourth card | `G` | D-pad down, only while a fourth card is shown and not choosing a slot | Tap the card |
| Reroll | `C` | Right stick click (`ButtonR3`) | Button in the offer panel |

- `UpgradeStore.rerolls` atom, set by `setServerState(offer, pending, rerolls)`; pure `UpgradeStore.canReroll()`: an offer that is not a starter, `rerolls > 0`, not choosing a slot. `UpgradeStore.isCardShown(index)` for the hotkeys.
- The button sits in the header row beside the queue chip: `VOLVER A TIRAR (n)`, with ` [C]` when not on touch, shown only while `canReroll()`. At least 44 design units tall to the finger on touch (a transparent hit area is fine), without pushing the cards down.
- The key hint in the title reads `[Q / E / F / G]` when there are four cards.
- With four cards the row may be wider than today's: up to 1000 design units, or 600 when compact, never wider than the room minus its margins. Three cards keep today's size exactly.
- Every hotkey keeps the 0.35 s grace, and passes the key on when it does nothing.

- [ ] **Step 1: tests** (`make test ONLY=ui`): `canReroll` false for a starter, for 0 rerolls and while replacing, true otherwise; a new `offerId` closes the replace view; `isCardShown(4)` false with three cards. **Step 2:** they fail. **Step 3:** implement. **Step 4:** full check green. Stage.

### Task 5: Studio check and docs (controller)

**Files:** `docs/{progression,upgrades,combat,revive,style}.md`, `plans/roadmap.md`, `plans/gdd/unlocks.md`

- [ ] **Step 1:** Studio, one player, a profile owning everything and one owning nothing: measure max health, walk speed, a hit's damage, an ability's cooldown on both sides, dash distance, parry window, four cards, a reroll by key and by button, the free pool.
- [ ] **Step 2:** `progression.md` (docs) gets the table of where each stat acts; `upgrades.md` the options, the reroll and the keys. GDD: who "revives con" and "a quien revives" mean (whoever gets up; the rescuer), and that a reroll never shows the cards it replaced.
- [ ] **Step 3:** roadmap `RP-06` to `[~]` with what was checked and what is left. Full check, commit.
