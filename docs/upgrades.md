# Zero-pause 1-of-3 run upgrades

How Pillar 1 builds work during a run: everyone starts identical with `TestSword`, `100` HP, `26` walk speed, and 0 active abilities, then drafts their build without ever pausing combat. Design rules live in [`plans/gdd/systems.md`](../plans/gdd/systems.md) and [`plans/gdd/ui.md`](../plans/gdd/ui.md).

## Modules

| Module | Realm | Responsibility |
|---|---|---|
| [`Config/Upgrades.luau`](../src/shared/core/Config/Upgrades.luau) | Shared | Catalog of all 9 active abilities (`UPGRADE_ABILITY_ORDER`), evolution ranks up to **Lv. 4** (`+25%` dmg / `-10%` cd per rank), 8 repeatable `STAT_UPGRADES` (Max HP, Damage, Speed, Cooldown Haste, Crit, Life-on-Kill, Heavy Charge Haste, Parry Counter), and 4 unique `PASSIVE_UPGRADES` (**Doble Salto**, **Doble Dash**, **Impulso Turbo**, **Reflejos Ágiles**). |
| [`UpgradePool.luau`](../src/shared/features/upgrades/UpgradePool.luau) | Shared (pure) | 1-of-3 starter & room-clear rolling, 3/3 slot-full conversion (level-up, replacement offer, or stat card), unbounded per-player offer queue, pick/replace validation, and floor-exit random auto-resolve. Tested offline by `make test`. What a level or the crit stat does in a fight is combat's (`Abilities.levelMultipliers`, `Abilities.critMultiplier`). |
| [`Cards.luau`](../src/shared/features/upgrades/Cards.luau) | Shared (pure) | The card makers, split out of `UpgradePool`: abilities, stats at a rarity, passives, infusions and Dúos, and `withRarity`. |
| [`Infusions.luau`](../src/shared/features/upgrades/Infusions.luau) | Shared (pure) | Infusiones y Dúos (`CD-09`): lookups, families in a loadout, which infusions and Dúos can be offered, whether an owned Dúo is live. |
| [`Rarity.luau`](../src/shared/features/upgrades/Rarity.luau) | Shared (pure) | Card rarities (`CD-06`): the per-floor roll from `Config.UPGRADE_RARITY_WEIGHTS`, a stat card's amount at a rarity (rounded to what the card shows), its text from the `{v}` template in `STAT_UPGRADES[].effect`, and an ability card's `levelGain`. |
| [`UpgradeService.luau`](../src/server/features/upgrades/UpgradeService.luau) | Server | Owns per-player `PlayerBuild`, replicates build attributes, pushes `{ offer, pending }` via `Remotes.UpgradeOffer`, and validates `PickUpgrade` / `ReplaceAbility`. |
| [`UpgradeStore.luau`](../src/client/features/upgrades/stores/UpgradeStore.luau) | Client store | Pure Charm atoms (`offer`, `pending`, `replacingCardIndex`) tested offline by `make test ONLY=ui`. |
| [`UpgradeChoice.luau`](../src/client/features/upgrades/ui/UpgradeChoice.luau) | Client UI | Zero-pause top-center 3-ticket Hazard Arc banner below `SectorBar`, `+N` queue chip, 3-slot replace view, and `Q` / `E` / `F` PC hotkeys bound above `CombatInput` only while an offer is open. |

## Replicated Player attributes

Written by `UpgradeService` and read directly by `CombatService`, `CombatInput`, and `CombatHud`:

- `AbilitySlot1..3` (`string`): ability id in each active slot (empty string when empty)
- `AbilityLevel1..3` (`number`): `1..4` (0 when empty)
- `UpgradeMaxHealthBonus` (`number`): additive Max HP bonus
- `UpgradeDamageMult` (`number`): outgoing damage multiplier applied inside `hitEnemy` (`CombatService/CombatHits`)
- `UpgradeSpeedMult` (`number`): walk speed multiplier applied inside `refreshWalkSpeed` (`CombatService/CombatCommon`)
- `UpgradeCooldownMult` (`number`): multiplicative cooldown haste floored at `Config.MIN_COOLDOWN_MULTIPLIER` (`0.45`)
- `UpgradeCritChance` (`number`): critical strike chance (`×1.6`, capped at `0.75`)
- `UpgradeLifeOnKill` (`number`): HP restored on enemy kills (`CombatService.onEnemyKilled`)
- `UpgradeHeavyChargeMult` (`number`): heavy-attack hold duration multiplier (floored at `0.45`)
- `UpgradeParryBonus` (`number`): unlocks & scales radial counter-shockwave + extended stun on Parry
- `HasDoubleJump` (`boolean`): unlocks 1 mid-air jump (`UserInputService.JumpRequest`, `Config.DOUBLE_JUMP_POWER`) with air-ring VFX and `doubleJump` SFX
- `HasDoubleDash` (`boolean`): grants +1 permanent base dash charge (`DropBuffs.maxDashCharges`), stacking cleanly with Speed Buff drops
- `HasDashBoost` (`boolean`): boosts Dash distance by `+25%` (`Config.DASH_BOOST_DISTANCE_MULT`)
- `HasSwiftDash` (`boolean`): reduces Dash cooldown by `-25%` (`Config.SWIFT_DASH_COOLDOWN_MULT`)

## Input ergonomics (`Q` / `E` / `F` & Gamepad D-Pad)

While `UpgradeChoice` has an active offer during `"fighting"` or `"transition"`:

- `Q`, `E`, `F` (PC) and `DPadLeft`, `DPadUp`, `DPadRight` (Gamepad) are bound via `ContextActionService:BindActionAtPriority` at `High.Value + 50` (higher than `CombatInput`'s `High.Value`), picking cards 1 / 2 / 3 (or slots 1 / 2 / 3 in replace mode) and sinking those keys so they do not trigger Dash/Ability/Block.
- For the first `0.35 s` after a new offer opens, keyboard/gamepad shortcuts pass through so a mid-combat reflex press of `E` or `F` never picks a card accidentally (clicking or tapping a ticket works immediately).
- `LeftShift` (Dash), `LMB` (Attack), `RMB` (Block), `WASD`, `Space`, and `1`/`2`/`3` remain completely unobstructed mid-fight.
- `Escape` / `ButtonB` / `DPadDown` cancels 3-slot replacement mode back to the 3 cards.
- Clicking or tapping any ticket works on desktop and touch; when no offer is open or the run is not active (`preparing` / `victory` / `defeat`), `UpgradeChoice` hides and returns `Pass` so combat controls work normally.
- When advancing through a multi-offer queue, `UpgradePool` refreshes any newly redundant card in the next offer (e.g. an already-acquired passive or maxed/replaced ability) into a fresh stat card so no queued pick is wasted.

## Rarities (`CD-06`)

`UpgradePool.rollRoomOffer(build, rng, floor)` picks the three cards as before, then remakes each
at a rolled rarity (`withRarity`); `UpgradeService` passes the floor from `RunDirector.getFloor`.
The card is the contract: `makeStatCard` formats the effect with `Rarity.statAmount`, and
`applyStatCard` applies `Rarity.statAmount` again with the same rarity, so the number shown is the
number applied — a Rara Filo Rúnico says `+26%` and adds `0.26`. An ability card carries
`levelGain` (2 at Épica/Legendaria): a new ability enters at that level, an owned one climbs by it,
always capped at `ABILITY_MAX_LEVEL`.

Two cards never get a rarity: **starter offers** (pillar 1: every run starts equal) and **passives**
(they are on or off). Queue sanitisation remakes a stale card with the rarity of the card it
replaces, because the player has already seen that frame colour. The offer replicates the
`rarity` key; `UpgradeStore.rarityColor` / `categoryLabel` turn it into the outline colour and the
"ÉPICA · …" prefix, and Común keeps the plain look so colour means something when it appears.

## Infusions and Dúos (`CD-09`)

`PlayerBuild.infusions` holds one infusion id per slot and `PlayerBuild.duos` the owned Dúos.
`rollRoomOffer` adds `INFUSION_CARDS_PER_ROLL` offerable infusions and every offerable Dúo to the
candidate pool; picking an infusion fills or replaces its slot (the card says what it replaces), a
Dúo is owned once picked. Queue sanitisation turns a queued infusion that is now equipped, or a Dúo
that is owned or no longer backed by both families, into a fresh stat card. Neither has a rarity yet.
The Sobrecarga (`CD-08`) is the fifth movement-style passive, `HasOvercharge`.

## Remotes

- Server -> Client: `UpgradeOffer({ offer, pending })`
- Client -> Server (contracted in [`Contract.luau`](../src/shared/core/Net/Contract.luau)):
  - `PickUpgrade(offerId: number, cardIndex: number)`
  - `ReplaceAbility(offerId: number, cardIndex: number, slotIndex: number)`
