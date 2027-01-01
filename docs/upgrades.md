# Zero-pause 1-of-3 run upgrades

How Pillar 1 builds work during a run: everyone starts with `TestSword`, `100` HP, `28` walk speed, and 0 active abilities, plus the small permanent bonuses they own ([progression.md](progression.md#what-the-unlocks-do-in-a-run)), then drafts their build without ever pausing combat. Design rules live in [`plans/gdd/systems.md`](../plans/gdd/systems.md) and [`plans/gdd/ui.md`](../plans/gdd/ui.md).

## Modules

| Module | Realm | Responsibility |
|---|---|---|
| [`Config/Upgrades.luau`](../src/shared/core/Config/Upgrades.luau) | Shared | Catalog of all 13 active abilities (`UPGRADE_ABILITY_ORDER`), evolution ranks up to **Lv. 4** (`+25%` dmg / `-10%` cd per rank), 8 repeatable `STAT_UPGRADES` (Max HP, Damage, Speed, Cooldown Haste, Crit, Life-on-Kill, Heavy Charge Haste, Parry Counter), and 4 unique `PASSIVE_UPGRADES` (**Doble Salto**, **Doble Dash**, **Impulso Turbo**, **Reflejos Ágiles**). |
| [`UpgradePool.luau`](../src/shared/features/upgrades/UpgradePool.luau) | Shared (pure) | 1-of-3 starter & room-clear rolling, 3/3 slot-full conversion (level-up, replacement offer, or stat card), unbounded per-player offer queue, pick/replace validation, and floor-exit random auto-resolve. Tested offline by `make test`. What a level or the crit stat does in a fight is combat's (`Abilities.levelMultipliers`, `Abilities.critMultiplier`). |
| [`Cards.luau`](../src/shared/features/upgrades/Cards.luau) | Shared (pure) | The card makers, split out of `UpgradePool`: abilities, stats at a rarity, passives, infusions and Dúos, and `withRarity`. |
| [`Infusions.luau`](../src/shared/features/upgrades/Infusions.luau) | Shared (pure) | Infusiones y Dúos (`CD-09`): lookups, families in a loadout, which infusions and Dúos can be offered, whether an owned Dúo is live. |
| [`Rarity.luau`](../src/shared/features/upgrades/Rarity.luau) | Shared (pure) | Card rarities (`CD-06`): the per-floor roll from `Config.UPGRADE_RARITY_WEIGHTS`, a stat card's amount at a rarity (rounded to what the card shows), its text from the `{v}` template in `STAT_UPGRADES[].effect`, and an ability card's `levelGain`. |
| [`BannerPlan.luau`](../src/shared/features/upgrades/BannerPlan.luau) | Shared (pure) | How wide the cards are and where their row starts and ends. |
| [`UpgradeService.luau`](../src/server/features/upgrades/UpgradeService.luau) | Server | Owns per-player `PlayerBuild`, replicates build attributes, pushes `{ offer, pending, rerolls }` via `Remotes.UpgradeOffer`, and validates `PickUpgrade` / `ReplaceAbility` / `RerollUpgrade`. |
| [`UpgradeStore.luau`](../src/client/features/upgrades/stores/UpgradeStore.luau) | Client store | Pure Charm atoms (`offer`, `pending`, `rerolls`, `canReroll`, `replacingCardIndex`) tested offline by `make test ONLY=ui`. |
| [`UpgradeChoice.luau`](../src/client/features/upgrades/ui/UpgradeChoice.luau) | Client UI | The banner, built from [`design/upgrade-choice.html`](../ui-mockups/design/upgrade-choice.html): 3 or 4 `Kit.Card`s under the sector's plate, or the 3 slots while one is replaced, and the hotkeys. On the `BANNER` layer: no scrim and no focus. `UpgradeHeader` is the line over the cards (title, `+N`, reroll, back) and `UpgradeLayout` says where the cards go. |

## What the player owns

`UpgradeService` passes `RollOptions` to every roll, read when the offer is made:

| Field | From | |
|---|---|---|
| `abilities` | `Progression.abilityPoolFrom(OwnedAbilities)` | The only new abilities an offer may show |
| `choices` | `UPGRADE_CHOICES` + `upgradeChoices` | Cards in a room offer: 3, or 4 with *Visión Amplia*. A starter always has 3 |

**Rerolls** (`RerollUpgrade(offerId)`): `UpgradePool.reroll` replaces the open room offer in place and
leaves out the cards it had. It is refused for a starter offer, an old `offerId`, or when the run's
`rerolls` are used up. The new offer has a new id, so a pick sent just before never lands on a card
the player has not seen.

A late joiner is offered a starter at once, from the free abilities; when their profile arrives and
they own more, it is dealt again from their own pool.

## Replicated Player attributes

Written by `UpgradeService` and read directly by `CombatService`, `CombatInput`, and `CombatHud`. Six of them (max health, damage, speed, crit, life on kill, heavy charge) already include the permanent bonuses:

- `AbilitySlot1..3` (`string`): ability id in each active slot (empty string when empty)
- `AbilityLevel1..3` (`number`): `1..4` (0 when empty)
- `UpgradeMaxHealthBonus` (`number`): additive Max HP bonus
- `UpgradeDamageMult` (`number`): outgoing damage multiplier applied inside `hitEnemy` (`CombatService/CombatHits`)
- `UpgradeSpeedMult` (`number`): walk speed multiplier applied inside `refreshWalkSpeed` (`CombatService/CombatCommon`)
- `UpgradeCooldownMult` (`number`): multiplicative cooldown haste floored at `Config.MIN_COOLDOWN_MULTIPLIER` (`0.45`)
- `UpgradeCritChance` (`number`): critical strike chance (`×1.6`, capped at `0.75`)
- `UpgradeLifeOnKill` (`number`): HP restored whenever an enemy falls, whoever killed it (`CombatService.onEnemyKilled`)
- `UpgradeHeavyChargeMult` (`number`): heavy-attack hold duration multiplier (floored at `0.45`)
- `UpgradeParryBonus` (`number`): unlocks & scales radial counter-shockwave + extended stun on Parry
- `HasDoubleJump` (`boolean`): unlocks 1 mid-air jump (`UserInputService.JumpRequest`, `Config.DOUBLE_JUMP_POWER`) with air-ring VFX and `doubleJump` SFX
- `HasDoubleDash` (`boolean`): grants +1 permanent base dash charge (`DropBuffs.maxDashCharges`), stacking cleanly with Speed Buff drops
- `HasDashBoost` (`boolean`): boosts Dash distance by `+25%` (`Config.DASH_BOOST_DISTANCE_MULT`)
- `HasSwiftDash` (`boolean`): reduces Dash cooldown by `-25%` (`Config.SWIFT_DASH_COOLDOWN_MULT`)

## Input ergonomics (`1` / `2` / `3` / `4` & Gamepad D-Pad)

While `UpgradeChoice` has an active offer during `"fighting"` or `"transition"`:

- `1`, `2`, `3` (PC) and `DPadLeft`, `DPadUp`, `DPadRight` (Gamepad) are bound via `ContextActionService:BindActionAtPriority` at `High.Value + 50` (higher than `CombatInput`'s `High.Value`), picking cards 1 / 2 / 3 (or slots 1 / 2 / 3 in replace mode) and sinking those inputs so the D-pad does not also step the ability slots.
- `4` and `DPadDown` pick the fourth card, only while one is shown; `C` and `ButtonR3` reroll, only when a reroll is left. Otherwise they pass through.
- For the first `0.35 s` after a new offer or the replace view opens, gamepad shortcuts pass through so a mid-combat reflex press of the D-pad never picks a card accidentally. The number row is no combat key, so keys work at once, as clicking or tapping a ticket does.
- Every combat key (`LeftShift`, `LMB`, `RMB`, `WASD`, `Space`, and the slot keys `Q`/`E`/`R` or `U`/`I`/`O`) remains completely unobstructed mid-fight.
- While a text box has the focus (the chat), none of these keys is taken.
- `Backspace` / `ButtonB` / `DPadDown` cancels 3-slot replacement mode back to the 3 cards.
- Clicking or tapping any ticket works on desktop and touch; when no offer is open or the run is not active (`preparing` / `victory` / `defeat`), `UpgradeChoice` hides and returns `Pass` so combat controls work normally.
- When advancing through a multi-offer queue, `UpgradePool` refreshes any newly redundant card in the next offer (e.g. an already-acquired passive or maxed/replaced ability) into a fresh stat card so no queued pick is wasted.

### Where the cards go

`UpgradeLayout.place` puts every line, from `Theme.upgradeBanner` (heights, which the toasts read too) and the
pure [`BannerPlan`](../src/shared/features/upgrades/BannerPlan.luau) (widths). The header is always in the middle
of the room, under the sector's plate. The banner draws over the HUD, so a card over a HUD button would take its
press: the row starts 8 units right of the vitals column and ends 8 short of any touch button at its height,
which it reads from [`TouchArc`](../src/client/ui/TouchArc.luau), the same boxes the HUD draws.

| Screen | Cards | Lines of effect | Reroll or back |
|---|---|---|---|
| Wide | A row, each 240 to 288 wide, centred while it fits between the column and its mirror | 3 | Words in the header; on touch an icon, and the cards go 12 lower to clear its hit area |
| Phone, sideways | A row as wide as the room left, all of it in the upper half | 2 | An icon beside the sector's plate, left of the style rank |
| Phone, upright | Right of the column: one over another, or four in pairs | 1, or 2 in pairs | An icon at the end of the header |

A card under 200 wide has no emblem. One with little room for its words uses its brief ones
(`UpgradeStore.read`, `categoryLabel`): the name without its level, `….title.brief` or `….effect.brief` from the
strings when it has one, and a label with one thing in it (that it replaces something, else its rarity, else its
level or kind). On a phone an infusion that replaces another says so in the label and does not name the one it
replaces. A new title over 127 units wide, or an effect over two lines of them, needs a `.brief`: check
`four-long` and `four-en` in the design on a phone, also at `640x360` and `360x640`.

## Rarities (`CD-06`)

`UpgradePool.rollRoomOffer(build, options, rng, floor)` picks the cards, then remakes each
at a rolled rarity (`withRarity`); `UpgradeService` passes the floor from `RunDirector.getFloor`.
The card is the contract: `makeStatCard` formats the effect with `Rarity.statAmount`, and
`applyStatCard` applies `Rarity.statAmount` again with the same rarity, so the number shown is the
number applied — a Rara Filo Rúnico says `+26%` and adds `0.26`. An ability card carries
`levelGain` (2 at Épica/Legendaria): a new ability enters at that level, an owned one climbs by it,
always capped at `ABILITY_MAX_LEVEL`.

Two cards never get a rarity: **starter offers** (pillar 1: every run starts equal) and **passives**
(they are on or off). Queue sanitisation remakes a stale card with the rarity of the card it
replaces, because the player has already seen that frame colour. The offer replicates the
`rarity` key; `UpgradeStore.tone` / `categoryLabel` turn it into the outline colour and the
"ÉPICA · …" prefix (Legendaria leaves no room for the kind and stands alone), and Común keeps the plain look so colour means something when it appears.

## Infusions and Dúos (`CD-09`)

`PlayerBuild.infusions` holds one infusion id per slot and `PlayerBuild.duos` the owned Dúos.
`rollRoomOffer` adds `INFUSION_CARDS_PER_ROLL` offerable infusions and every offerable Dúo to the
candidate pool; picking an infusion fills or replaces its slot (the card says what it replaces), a
Dúo is owned once picked. Queue sanitisation turns a queued infusion that is now equipped, or a Dúo
that is owned or no longer backed by both families, into a fresh stat card. Neither has a rarity yet. Storm's colour is close to Épica's, so an
infusion's card has a second line inside its frame (`UpgradeStore.trim`), which no rarity has: a Dúo's is its second
family's colour.
The Sobrecarga (`CD-08`) is an active ability (`overcharge`), not a passive: see
[abilities.md](abilities.md#sobrecarga). `rollStarter` never offers it.

## Remotes

- Server -> Client: `UpgradeOffer({ offer, pending, rerolls })`
- Client -> Server (contracted in [`Contract.luau`](../src/shared/core/Net/Contract.luau)):
  - `PickUpgrade(offerId: number, cardIndex: number)`
  - `ReplaceAbility(offerId: number, cardIndex: number, slotIndex: number)`
  - `RerollUpgrade(offerId: number)`
