# First Three New Abilities (RP-26) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lanza de Luz, Sello de Escarcha and Guadaña de Peste can be bought at the tree, drafted in a run and cast.

**Architecture:** All three go through the existing `UseAbility` remote and `ABILITY_HANDLERS`. The lance and the scythe are one-shot `applyAreaHit` sweeps; the seal is a zone stepped by the combat tick, like Santuario. The server broadcasts one `CombatVfx` kind for each and every client draws it.

**Tech Stack:** Luau `--!strict`, `client/core/Vfx`, `GroundAoE`, React emblems, numpy for the cast sounds.

**Spec:** `plans/gdd/unlocks.md` (Habilidades), `docs/superpowers/specs/2026-12-23-phase-3-design.md` (Stage C), `docs/abilities.md`; roadmap `RP-26`.

## Global Constraints

- Ids, names, prices, numbers, verbatim: `lightLance` Lanza de Luz 500, pierces everyone in a 40-stud line, 40 damage, cooldown 5 s. `frostSeal` Sello de Escarcha 500, 12-stud zone that slows to 35% for 5 s, cooldown 9 s. `plagueScythe` Guadaña de Peste 600, wide frontal cut, 20 damage and 8/s poison for 4 s, cooldown 6 s.
- An ability is listed for sale (`ABILITY_UNLOCKS`) and drafted (`UPGRADE_ABILITY_ORDER`) only once it is built: Task 3 lists them.
- `CombatVfx` kinds, exact: `("lightLance", caster: Player, origin: Vector3, facing: Vector3, range: number)`, `("frostSeal", floorPoint: Vector3, radius: number, seconds: number)`, `("plagueScythe", caster: Player, origin: Vector3, facing: Vector3, range: number)`.
- The same button casts them on keyboard, touch and gamepad: they aim with the existing `aim`, with no new input.
- Levels: damage and poison per second grow with `abilityDamageScale(level)`; the seal, which does no damage, grows in duration like Barrera (`abilityDuration`). *Eco Arcano* lengthens the seal, not the poison.
- Every attribute is registered in `shared/core/Attr`. No cross-feature requires. Files under ~1,000 lines, functions under ~100. Player text in Spanish. Pure rules have a `selfTest`.
- Never touch the user's `CLAUDE.md`, `.dev.project.json`, `.serena/`. Nothing is uploaded to Roblox: `make sync-assets` is CI's.

## Review Focus

- An enemy already slowed deeper (perfect dodge 0.3, Escarcha parry 0.15) steps into the seal: the deeper slow must end when it would have, not last as long as the zone.
- The room is cleared or the caster leaves, dies or is knocked down with a seal on the floor: no zone and no drawing outlives the room.
- Poison kills: whoever cast the scythe gets the kill, drop bonus, life on kill and title damage, also when they have left the game by then (nobody gets it, nothing errors).
- Casting with nobody in range: cooldown, sound and drawing still happen, no style is paid.
- A client without the uploaded sounds hears the fallback.

---

### Task 1: What the three abilities do

**Files:**
- Modify: `src/shared/core/Config/Abilities.luau`, `Animations.luau`, `Audio.luau` (or `AudioExtra.luau`), `src/shared/core/Attr.luau`
- Modify: `src/shared/features/combat/{Abilities,CombatAudio,CombatAnim}.luau`; Create: `src/shared/features/combat/AbilityPoses.luau`
- Modify: `src/server/features/combat/CombatService/{CombatAbilities,CombatInfusions,Types,init}.luau`
- Modify: `src/server/features/enemies/EnemyService/{Conditions,Common,Types,Spawn,init}.luau`, `src/server/places/Run.luau`
- Modify: `src/client/features/combat/CombatInput/AbilityInput.luau`, `src/client/features/combat/Effects/AbilityVfx.luau` (`sharedAbilityLocal` only)
- Modify: `scripts/lib/sfx_player.py`; Create: `assets/ability-{light-lance,frost-seal,plague-scythe}.ogg`

**Interfaces:**
- Produces: `Config.ABILITIES.{lightLance,frostSeal,plagueScythe}` (`readyAttribute` `LightLanceReadyAt`, `FrostSealReadyAt`, `PlagueScytheReadyAt`); `Config.LIGHT_LANCE_{RANGE=40,WIDTH=5,DAMAGE=40}`; `Config.FROST_SEAL_{RADIUS=12,SLOW=0.35,DURATION=5,TICK_SECONDS=0.25,LINGER_SECONDS=0.5}`; `Config.PLAGUE_SCYTHE_{RANGE=13,ARC=160,DAMAGE=20,POISON_DPS=8,POISON_SECONDS=4}`; the three `CombatVfx` kinds above.

- [ ] **Step 1: Failing tests.** In `Abilities.selfTest`, for a new pure rule `Abilities.holdSlow(currentFactor: number, currentUntil: number, factor: number, untilAt: number, now: number): (number, number)`, the slow a zone keeps refreshing:

```lua
local f, u = Abilities.holdSlow(1, 0, 0.35, 10.5, 10)
assert(f == 0.35 and u == 10.5, "an enemy at full speed is slowed until the zone's next refresh")
f, u = Abilities.holdSlow(0.35, 10.5, 0.35, 10.75, 10.25)
assert(f == 0.35 and u == 10.75, "staying inside keeps it slowed")
f, u = Abilities.holdSlow(0.15, 11.2, 0.35, 10.75, 10.25)
assert(f == 0.15 and u == 11.2, "a deeper slow is left alone and ends when it would have")
f, u = Abilities.holdSlow(0.55, 12, 0.35, 10.75, 10.25)
assert(f == 0.35 and u == 12, "a lighter one deepens and keeps the later end")
```

  The existing tests over `Config.ABILITIES` (own cooldown and ready attribute, cast cue in `Config.SFX`, unique file) and the pose lists in `CombatAnim.selfTest` cover the rest: add the three keys to both pose lists.
- [ ] **Step 2: Run** `make test`. Expected: FAIL on `holdSlow`.
- [ ] **Step 3: Config and attributes.** Colours: lance `(255, 236, 170)` glyph `"L"`, seal `(120, 205, 255)` glyph `"*"`, scythe `(150, 215, 70)` glyph `"P"`. Animation specs: `lightLance` 0.50/0.28, `frostSeal` 0.54/0.30, `plagueScythe` 0.56/0.32 (duration/`cancelAt`), priority 4, blends like their neighbours.
- [ ] **Step 4: Poses.** `CombatAnim.luau` is already over 1,000 lines: move the five drafted-ability evaluators (`evaluateTaunt`, `evaluateBulwark`, `evaluateHealPulse`, `evaluateProtectField`, `evaluateShockwave`) as they are into `AbilityPoses.luau` as `AbilityPoses.evaluate(action: string, u: number): { [string]: CFrame }?`, and add three: a one-armed overhead throw forward (lance), both palms driven to the floor (seal), a full-waist horizontal sweep from right to left (scythe). `IMPACT_PEAK_U` keeps one home that both modules read, without a require cycle. `CombatInvariants` must still hold.
- [ ] **Step 5: Handlers.** `lightLance`: `applyAreaHit` over a corridor (`halfWidth = WIDTH / 2`), tier `heavy`, move `lightLance`. `plagueScythe`: `applyAreaHit` over an arc, tier `medium`, move `plagueScythe`; `afterHit` poisons with `POISON_DPS * abilityDamageScale(level)` for `POISON_SECONDS`. Both damages go through `buffed` and `abilityDamageScale`; both broadcast animation, sound and drawing in `afterSweep`. `frostSeal`: a zone at the caster's feet in `ctx.frostSeals` (`{ position, radius, untilAt, nextTickAt }`), slows at once on cast and every `TICK_SECONDS` through a new `ctx.enemies.holdSlow(enemy, factor, untilAt)` with `untilAt = t + LINGER_SECONDS`; pays the `ability` style once if anyone was inside on cast. Stepped by the combat tick beside `stepHealZones`, cleared in `CombatService.clear`.
- [ ] **Step 6: Whose poison it is.** `Conditions.poison(enemy, dps, untilAt, by: Player?)` remembers the player whose poison is the strongest one running; `stepPoison` deals its tick in that player's name. `onKill`'s table gains `by: Player?` and `onDamaged` a third `by: Player?`; `Run.luau` uses `CombatService.currentAttacker() or by`. A player who has left counts as nobody. `CombatInfusions` passes its player. Life on kill follows the same killer. Update the line in `docs/progression.md` that says a poison kill has no killer.
- [ ] **Step 7: Sounds.** Three recipes in `sfx_player.py` in the style of their neighbours (a bright bell-like throw, an ice crackle settling into a low hum, a heavy wet swish), under 1 s, generated with `uv run --with numpy … python scripts/generate-sfx.py` (check its real options; regenerate only these three, no other `.ogg` may change). Fallback ids: reuse the ones of `abilityVortex`, `enemyFrostNova` and `playerAttackHeavy`.
- [ ] **Step 8: Client cast.** Add the three to `SHARED_ABILITY_ANIM`; `sharedAbilityLocal` plays the pose of any ability that has a spec in `Config.ANIMATIONS` instead of naming each one.
- [ ] **Step 9: Run** `make -j2 --output-sync=target check`. Expected: exit 0.

### Task 2: How they look

**Files:**
- Create: `src/client/features/combat/Effects/{LightLanceVfx,FrostSealVfx,PlagueScytheVfx}.luau`
- Modify: `src/client/features/combat/Effects/init.luau`, `src/shared/core/Config/Vfx.luau` (one `VFX_GROUND_AOE` preset, `frostSeal`), `src/client/core/GroundSigilFallback.luau` if a preset needs a fallback drawing
- Modify: `src/client/features/combat/ui/AbilityEmblems.luau`, `src/client/ui/theme/CardEmblems/{init,AbilityEmblems}.luau`

**Interfaces:**
- Consumes: the three `CombatVfx` kinds in Global Constraints. Nothing from Task 1's config: colours are constants at the top of each module (lance `(255, 236, 170)`, seal `(120, 205, 255)`, scythe `(150, 215, 70)`).
- Produces: `LightLanceVfx.play(caster, origin, facing, range)`, `FrostSealVfx.play(position, radius, seconds)`, `FrostSealVfx.clear()`, `PlagueScytheVfx.play(caster, origin, facing, range)`; card emblems `lightLance = "sunLance"`, `frostSeal = "frostSigil"`, `plagueScythe = "plagueScythe"`; HUD emblems under the three ability ids.

- [ ] **Step 1: Lance.** A bright beam from the chest along `facing` for `range` studs that thins and fades in ~0.3 s, a flash at the hand, sparks along the line. The drawn length is the hit length.
- [ ] **Step 2: Seal.** `GroundAoE.acquire("frostSeal", …)` with the texture `runeCircle`, stepped, pulsed and released like Santuario's zone, fading in its last ~0.5 s, with a short burst of ice on cast. `clearZones` clears it. The drawn radius is the hit radius.
- [ ] **Step 3: Scythe.** One sweep of `Config.VFX_TEXTURES.slashArc` 160° wide to `range` studs, sickly green, with a few drops falling behind it.
- [ ] **Step 4: Emblems.** HUD (`AbilityEmblems.build`) and card medallions, readable at the smallest size their neighbours use and different from `lance`, `frostCrystal` and `plagueFlask`. Update the counts in the header comments.
- [ ] **Step 5: Run** `make -j2 --output-sync=target check`. Expected: exit 0. No new test: rendering is checked in Studio by Task 3.

### Task 3: For sale, checked and written down

**Files:**
- Modify: `src/shared/core/Config/{Progression,Upgrades}.luau`, `src/shared/features/upgrades/{Cards,UpgradePool}.luau`, `docs/{abilities,combat,progression,upgrades}.md`, `plans/gdd/unlocks.md`, `plans/roadmap.md`

- [ ] **Step 1: Failing test** in `UpgradePool.selfTest`: `string.find(makeAbilityCard("frostSeal", "upgradeAbility", 2).effect, "duración") ~= nil`.
- [ ] **Step 2: List them** in `ABILITY_UNLOCKS` (500, 500, 600) and `UPGRADE_ABILITY_ORDER`, with copy: `lightLance` "Lanza que atraviesa a todos en línea", `frostSeal` "Sello que ralentiza a quien lo pisa", `plagueScythe` "Corte ancho que envenena".
- [ ] **Step 3: Run** `make check`. Expected: exit 0.
- [ ] **Step 4: Studio, one player:** with a still dummy, the damage of each at levels 1 and 3, cooldown, the lance at 39 and beyond 40 studs, the scythe behind the caster, the slow inside and after leaving, poison ticks and their total, a poison kill credited to the caster, `clearRoom` with a seal down, casts from the touch button, emblems in the HUD, the draft card and the tree at a phone's size. No script errors.
- [ ] **Step 5: Docs.** `docs/abilities.md` counts and table, GDD wording (built), roadmap `RP-26` with what remains (real gamepad and phone).
