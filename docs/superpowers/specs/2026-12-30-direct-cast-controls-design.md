# Direct-cast controls and Overcharge as a slot ability

Date: 2026-12-30 · Status: awaiting approval

## Intent

On desktop, casting an ability takes two presses today: `1`/`2`/`3` selects a slot and `E` casts it.
Ruben wants each ability on its own key, cast the moment it is pressed, with Mouse Aim as the scheme
a new player starts on. Freeing `1`/`2`/`3` from slot selection lets them pick upgrade cards, which
is where a number row reads naturally.

Overcharge was the only activated thing outside the three slots, with its own key (`R`). Ruben's
rule: **if it has to be activated, it is an active ability.** It becomes a slot ability, so every
activated thing goes through the same three keys.

## Goals

- A new desktop player starts on Mouse Aim.
- `Q` / `E` / `R` cast slots 1 / 2 / 3 directly in the two mouse schemes.
- `1` / `2` / `3` / `4` pick upgrade cards; `1` / `2` / `3` pick the slot to replace.
- Overcharge is drafted, levelled, replaced and cast like any other slot ability.
- No combat action has a key outside attack, block, dash and the three slots.

## Non-goals

- Rebindable keys.
- Any change to gamepad or touch casting (D-pad select + `Y`/`R1`; tap the slot).
- Retuning Overcharge's base numbers (400 points, 8 s, +30% damage, +20% speed, 3 HP/s).
- Migrating saved settings: a player who saved Movement keeps Movement.

## Anti-goals

- Two records of who owns Overcharge. Ownership is the slot attributes, like every ability; the
  `HasOvercharge` attribute and the passive card are deleted, not kept alongside.
- A slot key that does something different from "cast this slot".

## Part 1 — Keys

### Desktop combat keys

| Action | `movement` and `mouseAim` | `keyboardOnly` |
|---|---|---|
| Attack / heavy | LMB | `J` |
| Block | RMB, `F` | `K` |
| Dash | `Shift` | `L`, `Shift` |
| Cast slot 1 / 2 / 3 | `Q` / `E` / `R` | `U` / `I` / `O` |

- `Q` no longer dashes. Ruben: Shift is the only dash key "for now".
  *My call:* that applies to the mouse schemes. Keyboard Only keeps `L` as well, because `L` is its
  home-row dash and Shift alone would move the right hand off `J`/`K`.
- The "cast the selected slot" key (`E`) and the slot-select keys (`1`/`2`/`3`) are gone on keyboard.
  Slot selection survives only for gamepad, which has no three free buttons.
- The Overcharge action and its bindings (`R`, `H`, `L3`, the touch actuator) are deleted.

### Default scheme

`Config.DEFAULT_CONTROL_SCHEME = "mouseAim"`. It is read only when a player has no saved settings
and as the fallback of `ControlSchemes.sanitize`. The other mouse defaults stay (aim assist on,
dash-to-cursor off, reticle on). Touch and gamepad ignore the scheme, as today.

### Upgrade cards

| Action | Keyboard (all schemes) | Gamepad (unchanged) |
|---|---|---|
| Card 1 / 2 / 3 / 4 | `1` / `2` / `3` / `4` | D-pad left / up / right / down |
| Slot 1 / 2 / 3 in the replace view | `1` / `2` / `3` | D-pad left / up / right |
| Reroll | `C` | `R3` |
| Leave the replace view | `Esc` | `B`, D-pad down |

Cards were on `Q` / `E` / `F` / `G`. Those keys are no longer taken by the banner, so abilities stay
castable while an offer is open.

*My call:* the 0.35 s grace after an offer opens stays for gamepad only. It exists so a reflex
combat press does not pick a card; the number row is no longer a combat key, but the D-pad still
steps slots on gamepad.

### HUD and prompts

- Each slot tile shows its own key (`Q`/`E`/`R`, or `U`/`I`/`O`) in keyboard mode.
- The selected-slot highlight shows only in gamepad mode.
- The controls list in AJUSTES, the upgrade tickets and the replace view show the new keys. They all
  read `shared/features/controls/Prompts`, so the key tables there are the one place to change.

## Part 2 — Overcharge as a slot ability

### Rules

- A thirteenth active ability, id `overcharge` (not `overdrive`, which is Corte Final).
- Drafted from room-clear offers like any ability; rarities and level-up cards apply.
- **Not offered in the starter 1-of-3** (*my call*): a first room with an empty meter as the only
  ability is a bad start.
- The meter fills from style points only while a slot holds the ability, and not while the burst is
  active. Unchanged otherwise.
- Cast from its slot when the meter is full. It stays instant: no aim, no animation lock, and it does
  not cancel the current swing. It passes the same cast gate as other abilities (fighting, standing,
  owned, not grabbed / blocking / stunned / charging), with "meter full" in place of "off cooldown".
- Sobrecarga Sincronizada is unchanged.

### Levels (Ruben's choice)

Each level above 1 fills the meter faster and lengthens the burst. Proposed starting numbers, new
tunables in `Config/Style.luau`:

| Level | Meter fill | Burst |
|---|---|---|
| 1 | 1.00× | 8 s |
| 2 | 1.15× | 9 s |
| 3 | 1.30× | 10 s |
| 4 | 1.45× | 11 s |

`OVERCHARGE_LEVEL_METER_STEP = 0.15`, `OVERCHARGE_LEVEL_SECONDS_STEP = 1`. The generic level text
(`+25% daño · -10% recarga`) does not apply; its level-up card says what it gives, as Sello de
Escarcha already does for an ability whose level lengthens it.

### Being replaced (*my call*)

Replacing Overcharge with another ability empties the meter. A burst already running finishes
normally. Drafting it again later starts from an empty meter.

### HUD

- Its slot tile shows the meter filling where other tiles show a cooldown, lights up when full, and
  shows the burst as active while it runs.
- *My call:* the Overcharge bar under the style letter (`StyleBadge`) is removed, since the tile now
  carries it. One place to look.
- The touch button that appeared only when full is removed; the slot is tapped like any other.

## Approaches

**Overcharge**

1. **A real entry in the ability catalogue** (chosen). `Config.ABILITIES.overcharge`, marked as
   meter-charged (a meter attribute in place of a ready-at time). Cast through the shared
   `UseAbility` remote with a handler that calls the existing `CombatOvercharge.activate`. The
   `Overcharge` remote, its contract entry, `HasOvercharge`, the passive card and `build.hasOvercharge`
   are deleted. One ownership record, one cast path.
2. **A slot ability that only flips `HasOvercharge`.** Smaller diff, but ownership lives in two
   places and the dedicated remote stays. Rejected: it is the anti-goal above, and the repo's rule
   that abilities come strictly from the slot attributes.
3. **Give it a cooldown and drop the meter.** Fits the catalogue with no special case, but it stops
   being a reward for playing well. Rejected: changes what Overcharge is.

**Keys**

One sensible way: the schemes already keep their keys in two tables (`InputBindings` for the
bindings, `Prompts` for what is shown), and Keyboard Only already has a direct-cast path
(`DIRECT_SLOT_BINDINGS`). The mouse schemes move onto that same path with `Q`/`E`/`R`.

## What this touches

| Area | Change |
|---|---|
| `shared/core/Config/Controls`, `Style`, `Abilities`, `Upgrades` | Default scheme; level tunables; catalogue entry; passive removed |
| `shared/features/controls/ControlSchemes`, `Prompts` | Default in `selfTest`; key tables; `overcharge` action removed |
| `shared/features/style/Overcharge` | Level-scaled gain and burst length, with `selfTest` |
| `shared/features/upgrades/UpgradePool` | Starter exclusion; passive and `hasOvercharge` removed |
| `shared/core/Attr`, `Net/Remotes`, `Net/Contract` | `HasOvercharge` and the `Overcharge` remote removed |
| `server/features/style/StyleService` | Meter gated on the slot, scaled by level, emptied on replace |
| `server/features/combat/CombatService` | `UseAbility` handler; burst length by level |
| `server/features/upgrades/UpgradeService` | Stops writing `HasOvercharge` |
| `client/features/combat/CombatInput` | Bindings; direct cast for mouse schemes; Overcharge input folded into the slot cast |
| `client/features/combat/ui/CombatHud` | Meter tile; key per tile; highlight gamepad-only; `StyleBadge` bar and touch actuator removed |
| `client/features/upgrades/ui/UpgradeChoice` | `1`–`4` hotkeys; grace gamepad-only |
| `shared/core/Strings/{en,es}` | Ability name, description, level text |
| `plans/gdd/systems.md`, `ui.md`; `docs/controls.md`, `upgrades.md`, `abilities.md`, `combat.md` | Updated in the same change; the 2026-12-03 "passive card" decision is marked reversed on 2026-12-30 |

## Left to the builder

- How the catalogue marks a meter-charged ability and how the tile reads it.
- Whether the mouse schemes reuse `DIRECT_SLOT_BINDINGS` as-is or the table becomes per-scheme.
- The emblem: reuse the passive card's Overcharge emblem for the ability.

## Verification

- `make check` green, type baseline `{}`.
- `selfTest`s: default scheme, prompt keys per scheme, level-scaled meter and burst, starter never
  offers Overcharge, replacing it empties the meter.
- In Studio (cannot be checked offline): `Q`/`E`/`R` cast on press in both mouse schemes; `1`–`4`
  pick cards and slots while abilities still cast; the meter tile fills, lights and casts; gamepad
  and touch still cast.
