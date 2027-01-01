# Abilities

Thirteen active abilities, drafted and levelled through the run's 1-of-3 upgrade choices
(`docs/upgrades.md`). Every player starts the run with the test sword, the same stats and no
abilities (Pillar 1, `plans/gdd/pillars.md`); what they can cast is whatever they have drafted into
their three slots.

| | |
|---|---|
| `shared/core/Config/Abilities` | The catalogue (`Config.ABILITIES`: name, cooldown, ready attribute, colour, HUD glyph) and every ability's tunables. |
| `shared/features/combat/Abilities` | Pure maths both realms share: the Coraza and Barrera damage cuts, the execute bonus, the boomerang's flight path, level scaling (`levelMultipliers`) and the crit roll (`critMultiplier`), how an enemy's slows combine (`moveFactor`) and what a new poison does to the old one (`mergePoison`). Combat is its only user, so it lives in combat. |
| `server/features/upgrades/UpgradeService` | Drafting: writes `AbilitySlot1..3` / `AbilityLevel1..3` on the player. |
| `server/features/combat/CombatService/` | Ownership and cooldown checks, and what each ability does: the cast gate and handlers in `CombatAbilities`, the slot and level reads in `CombatModifiers` (see [combat.md](combat.md#combatservice)). |
| `server/features/enemies/EnemyService` | Taunt targeting, the hard stun, and the shockwave's push and slow. |
| `client/features/combat/CombatInput`, `ui/CombatHud`, `Effects` | Firing, drawing and showing whatever the player drafted into each slot. |

## Ownership is the slot attributes

`AbilitySlot1..3` (the ability id, `""` when empty) and `AbilityLevel1..3` (`1..4`) on the Player
are the whole record of what a player owns. `ownedAbilityLevel` (`CombatService/CombatModifiers`)
reads them, and `tryBeginAbilityCast` (`CombatService/CombatAbilities`) refuses any ability no slot
holds — so a client cannot fire an ability it never drafted by sending its id. The level scales
damage and cooldown through `Abilities.levelMultipliers`.

## Casting

The three original abilities (`Torbellino`/`spin`, `Estocada`/`stinger`, `Corte Final`/`overdrive`)
keep their own remotes (`Spin`, `Stinger`, `OverDrive`) and attribute names. The other nine share one
contracted remote, `UseAbility(id, aim)`, dispatched by `CombatService.useAbility` through
`ABILITY_HANDLERS` (both in `CombatAbilities`) after the same checks (the contract's `fighting` and `standing` phases, then
owned, not grabbed/blocking/stunned/charging, off cooldown). Every cooldown is `Config.ABILITIES[id].readyAttribute` in server time,
which is how the HUD draws any slot without knowing which ability is in it.

| Ability | What the server does |
|---|---|
| Rugido (`taunt`) | Primal war cry: stuns every enemy in `TAUNT_RADIUS` (`TAUNT_STUN_DURATION`, canceling windups/fuses/grabs), deals light shock damage, and grants the caster the `+50%` damage buff (`DamageBuffUntil`, `TAUNT_DAMAGE_BUFF_DURATION` scaled by level). |
| Coraza (`bulwark`) | Sets `BulwarkUntil` (`BULWARK_DURATION`): self-buff cutting all incoming damage by `BULWARK_REDUCTION` (`50%`), shown as a HUD chip and a full-body translucent tempered-bronze second skin (`VfxBulwarkArmor.rbxmx`). |
| Vórtice (`execute`) | Launches a server-stepped boomerang along `Abilities.boomerangPosition` (`BOOMERANG_RANGE` out, homing back to the caster's live position), slicing enemies on both passes, with the `Abilities.executeDamage` bonus below `EXECUTE_THRESHOLD`. |
| Santuario (`healPulse`) | Immediate `HEAL_ZONE_INITIAL_BURST` heal plus a persistent `HEAL_ZONE_DURATION` ground zone (`healZones`) ticking `HEAL_ZONE_HEAL_PER_SECOND` to every player inside. |
| Barrera (`protectField`) | Sets `ProtectBuffUntil` (`PROTECT_BUFF_DURATION`) and a destructible shield HP pool (`ProtectShieldHP` / `ProtectShieldMaxHP`, base `PROTECT_BARRIER_HP` scaled by ability level) on every living player in the squad: grants `100%` damage/stun/grab invulnerability while intact, excludes enemies outside `PROTECT_BARRIER_RADIUS`, intercepts projectiles and melee blows on the outer dome, and progressively fractures/shatters its stained-glass facets (`VfxProtectBarrier.rbxmx`) as it absorbs hits. |
| Repulsión (`shockwave`) | Damages, shoves (`EnemyService.shove`), slows, and hard-stuns (`EnemyService.stun`, `SHOCKWAVE_STUN_DURATION`) every enemy around the caster. |
| Lanza de Luz (`lightLance`) | One hit on everyone in a corridor `LIGHT_LANCE_RANGE` long and `LIGHT_LANCE_WIDTH` wide along the aim. Its ends are round, like Estocada's, so it reaches half a width further, plus the enemy's own radius. |
| Sello de Escarcha (`frostSeal`) | A zone of `FROST_SEAL_RADIUS` at the caster's feet (`frostSeals`, `stepFrostSeals`). Enemies inside run at `FROST_SEAL_SLOW` of real time through `EnemyService.holdSlow`, refreshed every `FROST_SEAL_TICK_SECONDS` and lasting `FROST_SEAL_LINGER_SECONDS` after the last refresh. It does no damage, so its level lengthens it. |
| Guadaña de Peste (`plagueScythe`) | A frontal arc (`PLAGUE_SCYTHE_RANGE`, `PLAGUE_SCYTHE_ARC`) that hits and poisons (`EnemyService.poison`) in the caster's name. The level scales the hit and the poison. |

Every hit on a player goes through `CombatService.hurt`: Dash i-frames dodge first, an intact
Barrera (`Abilities.isBarrierActive`) absorbs `100%` of the hit into `ProtectShieldHP`
(`Abilities.absorbBarrierHit`), and otherwise `Abilities.bulwarkMultiplier` cuts damage by `50%`.

The server's combat tick (`stepCombat`, connected to `Heartbeat` by
`CombatService.startCombatTick`) advances the lingering melee hitboxes, the boomerangs, the
healing zones and the frost seals. It is the whole server side of player combat, not only the abilities: without it no
swing lands.

Visuals for the nine shared abilities come from a `CombatVfx` broadcast to every client, the caster
included, so nobody draws them twice; the caster's own pose and cast audio
(`Effects.sharedAbilityLocal`, resolved from `CombatAudio.abilityCastCue`) play locally while the
server broadcasts the same semantic cue to observers via `broadcastOthers`.

## Sobrecarga

`overcharge` is the one ability charged by a meter. Its catalogue entry has `meterAttribute`
(`OverchargeMeter`, 0..1) where the others have `readyAttribute`, and no cooldown; `Abilities.selfTest`
holds every ability to exactly one of the two. What follows from that:

- **Drafting.** It is one of `Config.FREE_ABILITIES`, so every player's room offers can draw it, but
  `UpgradePool.rollStarter` leaves meter abilities out: it would be the only ability, and empty.
- **Meter.** `StyleService` fills it from style points only while a slot holds the ability
  (`Overcharge.gain`, faster per letter and per level). `UpgradeService` empties it when the build no
  longer holds the ability; a burst already running finishes.
- **Cast.** `UseAbility("overcharge")` goes to `CombatOvercharge.activate`, not `ABILITY_HANDLERS`: it
  is instant, with no aim, no cooldown and nothing to cancel. The burst is in
  [combat.md](combat.md#sobrecarga-cd-08).
- **Level.** No damage or cooldown to scale: each level above 1 fills the meter
  `OVERCHARGE_LEVEL_METER_STEP` faster and lasts `OVERCHARGE_LEVEL_SECONDS_STEP` longer, and its
  level-up card says so (`card.levelOvercharge`).
- **HUD.** `CombatHud/Clock.slotTimer` fills the actuator with the meter, undimmed, so its level reads while it charges.
  While the burst runs the ring and the fill stay whole and the emblem dims under the seconds left.

## Not verified

Multi-player co-op testing of squad-wide `Barrera` and `Santuario` healing ticks across 2–4 live
clients; solo Studio tests verify exact HP deltas with Roblox's default `Health` script disabled.

`[~]` Sobrecarga as a slot ability and the direct-cast keys (2026-12-30). Checked in Studio with real
key presses on a keyboard and mouse: `Q`/`E`/`R` cast their slots, `1`/`2`/`3` pick cards and the
slot to replace while abilities still cast, the Sobrecarga tile fills with the meter, lights and counts
the burst down (8 s at level 1, 11 s at level 4), the meter fills only while a slot holds it, and
replacing it empties the meter while a running burst finishes. Not checked: a gamepad and a touch
screen, a fourth card on `4`, and the faster fill per level other than by `Overcharge.selfTest`.
