# Direct-Cast Controls and Overcharge Slot Ability Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Desktop abilities cast directly from `Q`/`E`/`R`, upgrade cards are picked with `1`–`4`, Mouse Aim is the default scheme, and Overcharge is a drafted slot ability instead of a passive with its own key.

**Architecture:** Keys live in two tables (`InputBindings` binds, `Prompts` shows); both mouse schemes move onto the direct-slot path Keyboard Only already uses. Overcharge becomes a catalogue entry marked by `meterAttribute` in place of `readyAttribute`, cast through the shared `UseAbility` remote into the existing `CombatOvercharge.activate`; the `Overcharge` remote, `HasOvercharge` and the passive card are deleted.

**Tech Stack:** Luau (`--!strict`), Rojo, React-Roblox, Charm, Lune test runner (`make test`, `make check`).

**Spec:** `docs/superpowers/specs/2026-12-30-direct-cast-controls-design.md`

## Global Constraints

- No commits: Ruben drives git. Each task ends at a green `make test`, not a commit.
- Ownership of Overcharge is the slot attributes only (`Attr.abilitySlot` / `Attr.abilityLevel`).
- Every attribute name goes through `shared/core/Attr`; no raw literals.
- `scripts/type-baseline.json` stays `{}`; `make check` green at the end.
- Gamepad and touch casting do not change.
- Base Overcharge numbers do not change (400 points, 8 s, 1.3× damage, 1.2× speed, 3 HP/s).
- GDD and `docs/` are updated in the same change.

## Review Focus

- Pressing `Q`/`E`/`R` on an empty slot, or on Overcharge with a part-filled meter: nothing happens, no request is sent.
- A client sending `UseAbility("overcharge")` without owning it, or with the meter not full: refused silently.
- Replacing Overcharge mid-burst: the burst finishes; the meter is empty afterwards.
- A level-up landing mid-meter: the fill already earned is kept; only later gains scale.
- A saved `movement` setting loads as `movement`; only a missing or invalid scheme becomes `mouseAim`.

---

### Task 1: Overcharge rules scale with level

**Files:** Modify `src/shared/core/Config/Style.luau`, `src/shared/features/style/Overcharge.luau`

**Interfaces — Produces:**
- `Config.OVERCHARGE_LEVEL_METER_STEP = 0.15`, `Config.OVERCHARGE_LEVEL_SECONDS_STEP = 1`
- `Overcharge.gain(points: number, rank: number, level: number): number`
- `Overcharge.seconds(level: number): number`

- [ ] Add to `Overcharge.selfTest`:
  `gain(100, 1, 2) == gain(100, 1, 1) * 1.15` (within 1e-9); `gain(…, level 0 or nil-like 1)` equals level 1;
  `seconds(1) == 8`, `seconds(4) == 11`.
- [ ] `make test ONLY=shared` fails on the new asserts.
- [ ] Implement both; `gain` multiplies by `1 + STEP * (max(level,1) - 1)`.
- [ ] `make test` passes.

### Task 2: Catalogue entry, pool and cards

**Files:** Modify `src/shared/core/Config/Abilities.luau`, `Config/Upgrades.luau`, `src/shared/features/combat/Abilities.luau`, `src/shared/features/upgrades/UpgradePool.luau`, `Cards.luau`, `src/shared/core/Attr.luau`, `Strings/{en,es}.luau`, `src/client/ui/theme/CardEmblems/init.luau`

**Interfaces — Produces:**
- `AbilityDef.readyAttribute: string?`, `AbilityDef.meterAttribute: string?` (exactly one set)
- `Config.ABILITIES.overcharge = { cooldown = 0, meterAttribute = "OverchargeMeter", color = Color3.fromRGB(90, 190, 255) }`
- `passive_overcharge`, `Attr.Player.HasOvercharge`, `PlayerBuild.hasOvercharge` no longer exist.

- [ ] Tests in `UpgradePool.selfTest`: 200 starter rolls with a pool that includes `overcharge` never offer it; the level-up card text for `overcharge` contains `carga`. In `Abilities.selfTest`: every ability has exactly one of the two attributes.
- [ ] Run, see them fail.
- [ ] Implement: `rollStarter` filters ids whose def has `meterAttribute`; `Cards` gets a level line `card.levelOvercharge` ("+15% carga · +1 s" / "+15% charge · +1 s"); strings `ability.overcharge.*` replace `upgrade.passive_overcharge.*`; emblem map points `overcharge` at `overchargeBolt`. Nil-guard the readers of `readyAttribute`.
- [ ] `make test` passes.

### Task 3: Server — meter, cast and replacement

**Files:** Modify `src/server/features/style/StyleService.luau`, `src/server/features/combat/CombatService/{init,CombatOvercharge,Types}.luau`, `src/server/features/upgrades/UpgradeService.luau`, `src/server/places/Run.luau`, `src/shared/core/Net/{Remotes,Contract}.luau`

**Interfaces:**
- Consumes Task 1 and 2.
- Produces: `StyleService.consumeOvercharge(player): number?` — the owned level when the meter was full and is now spent, else `nil`. `CombatService.useAbility` routes `"overcharge"` to `CombatOvercharge.activate(player)`. The `Overcharge` remote and contract entry are gone.

- [ ] StyleService: a local `overchargeLevel(player): number?` reading the slot attributes; meter gain gated on it and scaled by it.
- [ ] `CombatOvercharge.activate`: burst length `Overcharge.seconds(level)` for both `OverchargeUntil` and the clearing delay.
- [ ] `UpgradeService`: where it wrote `HasOvercharge`, set `OverchargeMeter` to 0 when no slot holds `overcharge`.
- [ ] `make test` passes (contract and attribute suites included).

### Task 4: Keys

**Files:** Modify `src/shared/core/Config/Controls.luau`, `src/shared/features/controls/{ControlSchemes,Prompts}.luau`, `src/client/features/combat/CombatInput/{InputBindings,AbilityInput,init}.luau`, `src/client/features/upgrades/ui/UpgradeChoice.luau`

**Interfaces — Produces:** `Prompts.Action` without `"overcharge"`; `Prompts.slot` returns the slot's own key in keyboard mode for every scheme.

- [ ] Tests: `ControlSchemes.selfTest` expects `mouseAim` as the default and as the fallback of an invalid scheme, and `sanitize({ scheme = "movement" }).scheme == "movement"`. `Prompts.selfTest`: slots 1/2/3 show `Q`/`E`/`R` in `movement` and `mouseAim`, `U`/`I`/`O` in `keyboardOnly`; `card1..4` show `1`..`4`; dash shows `SH`.
- [ ] Run, see them fail.
- [ ] Implement: `DEFAULT_CONTROL_SCHEME = "mouseAim"`; mouse `Dash = { LeftShift, ButtonB, ButtonL2 }`; `Ability` keeps only gamepad inputs; direct-slot bindings per scheme, always bound; number-row select bindings and the `Overcharge` action removed; `AbilityInput.useActiveAbility` gains an `overcharge` branch that fires `UseAbility` only when the meter is full; upgrade hotkeys `One`..`Four`, grace applied to gamepad input only.
- [ ] `make test` passes.

### Task 5: HUD

**Files:** Modify `src/client/features/combat/ui/CombatHud/{init,HazardArc,StyleBadge,Clock}.luau`

- [ ] A slot holding a meter-charged ability shows the meter fill, lit when full, active during the burst.
- [ ] Selected-slot highlight only in gamepad mode.
- [ ] Remove the `StyleBadge` Overcharge bar, the touch actuator and their strings.
- [ ] `make test ONLY=ui` passes.

### Task 6: Docs and full check

**Files:** Modify `plans/gdd/{systems,ui}.md`, `docs/{controls,upgrades,abilities,combat}.md`

- [ ] Update key tables and the Overcharge section; mark the 2026-12-03 passive decision reversed on 2026-12-30.
- [ ] `make style`, then `make check` green.
- [ ] List what still needs Studio.
