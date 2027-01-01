# Combat

How the combat slice works: the player's kit, the enemies, the waves, and who decides what. The
design (what the player experiences and why) is [plans/gdd/systems.md](../plans/gdd/systems.md)
and [plans/gdd/scope.md](../plans/gdd/scope.md); this is how it is built.

| | |
|---|---|
| `shared/features/combat/CombatAnim` | Pure: procedural player poses (combo, block/parry, jump/land, dash, spin) and interrupt priorities. The peak ratios are `Config.ANIM_IMPACT_PEAK_U`. |
| `shared/features/combat/AbilityPoses` | Pure: the cast poses of the drafted abilities, which `CombatAnim.evaluate` falls through to. |
| `shared/features/combat/CombatInvariants` | Pure: cross-config timing invariants (`startup + active <= cancelAt < duration`, `motionDuration <= cancelAt`, `ANIM_IMPACT_PEAK_U` alignment within 16 ms, `Contract.remotes` rate headroom `>= 1.25x`, and the 128-state `CombatState.canPerformAction` hypercube). |
| `shared/features/combat/RigLayers` | Pure: 3-layer player rig arbiter (`Layer 1` action > `Layer 1.5` guard/charge > `Layer 2` jump/land/fall) preventing landing/locomotion clips from clobbering active upper-body guard/charge joints. |
| `shared/features/combat/CombatAudio` | Pure: combo, ability (`abilityCastCue`), boss-entry (`bossEntryCue`) and ranged-weapon (`rangedFireCue`) cue selection, uploaded-vs-fallback id resolution, pitch variation. |
| `shared/features/combat/CombatModifiers` | Pure: what a run-upgrade attribute means once read — a missing or nonsense value is no bonus (a multiplier is 1, never 0), how far a cooldown multiplier may shrink, and how the dash and ability cooldowns combine their factors. The reads are `CombatService/CombatModifiers`. |
| `shared/features/combat/CombatState` | Pure: player combat state machine, movement policy (`WalkSpeed=0`/`AutoRotate=false` during Startup/Active/Lunge/Hitstop/Ability, opposite-direction lunge abort, Startup ±35° micro-pivot, hitstop/whiff cancel timing, Recovery move-cancel, heavy-only HeavyCharge interruption), and shared client/server action gates (`canPerformAction`, `blockCooldown`). |
| `shared/features/combat/Defense` | Pure: what nothing goes through (`immunity`), hit resolution priority (`invulnerable > parry > block > hit`), 50% defense buff stacking, and WalkSpeed calculation (including `attackLocked`). |
| `shared/features/combat/Targeting` | Pure: the soft target lock — whether a lock is still alive, how big an enemy body is for targeting, and which enemy an attack snaps onto (scored by `Melee.pickTarget`). The client half that reads the bodies is `CombatInput/TargetLock`. |
| `shared/features/combat/Melee` | Pure: the combo, the swing arc, the spin radius, forward target selection and attack lunge math. Both realms call it. `EnemyService` gets `Melee.inArc` through `start` for the boss heavy arc. |
| `shared/features/combat/DropBuffs` | Pure: what a picked-up drop does — heal clamp, damage/speed/defense buff windows, HUD remaining fraction, and the extra Dash charge a Speed Buff grants. |
| `shared/features/drops/Drops` | Pure: 30% drop roll and weighted kind selection. The kinds themselves are `Config.DropKind`. |
| `shared/core/Arena` | Pure: keeping a point inside the room (`clamp`) and clear of the active layout's solid props (`avoidObstacles`, `hitsObstacle`, the `Obstacle` type). Used by combat, drops, enemies and debug. |
| `shared/core/Difficulty` | Pure: the 4 difficulty tiers (`easy`, `normal`, `hard`, `deadzone`): `isValid` and `get`. Used by party, run, the start screen and the HUD. |
| `shared/features/enemies/Brain` + `Brain*` | Pure: data-driven multi-phase state machine deciding what an enemy or boss does each frame from its pre-resolved `EnemySpecs`. `Brain` is the name the server requires; `BrainState`, `BrainMachine`, `BrainAttacks`, `BrainBossPhases`, `BrainHooks`, `BrainHitstun`, `BrainMechanics` and `BrainFixtures` beside it are the parts ([layout](#brain)). |
| `shared/features/enemies/DifficultyScaling` | Pure: how a difficulty tier and the party size scale wave counts (bosses stay at 1), health, damage, and speed across every resolved phase. |
| `shared/features/enemies/EnemyAnim` | Pure: procedural enemy limb poses for walking, weapon-specific melee windup/strike (`sword`, `dual`, `axe`, `mace`), Boss Oh attacks, and death collapse. |
| `shared/features/enemies/EnemySpecs` | Pure: compiles `Config.ENEMY_KINDS` + `Config.ENEMY_ATTACKS` + weapon variants + multi-phase `phases[2..N]` overrides + `Difficulty` scaling once at spawn time. |
| `shared/features/enemies/GothicRig` | Pure: keyframe sampler for every skinned Gothic enemy (all non-boss kinds), picked by the model's `SkinnedRig` attribute. A per-rig profile maps server phases onto clip slices: locomotion, the generic windup/strike split at `impact`, specials (`phantomStep`, `slamWindup`, `spin`, `axeThrowWindup`, `fuse`, `lunge`, `holding`, `rushWindup`, `rush`, `areaWindup`, `contactWindup`, `contactActive`, `beamCharge`, `evade`), the strike tail after a special windup, the gun recoil tail on `fire`/`beamFire`, hitstun, stun and death; a Cazador's profile also carries the barrel tip its shots leave from (`muzzleWorld`). See [Gothic skinned rigs](#gothic-skinned-rigs). |
| `shared/features/enemies/gothic/*Clips` | Generated clip data (one module per rig) from `blender/animations/export_gothic_clips.py`. Never edited by hand. |
| `shared/features/enemies/Facing` | Pure: eased, speed-capped body turning and the fire-time aim clamp. See [Enemies](#enemies), "Turning". |
| `shared/features/enemies/Hitbox` | Pure: 3D ellipsoid hit checks for projectiles, melee strikes and oval explosions. |
| `shared/features/enemies/SpatialGrid` | Pure: uniform 2D spatial hash grid for local enemy lookups without full-list scans. |
| `shared/features/enemies/Tactics` | Pure: squad AI coordination (melee attack tokens, flanking orbit, ranged stagger/strafe, exploder intercept lead, grabber flank bias, co-op spread). |
| `shared/features/enemies/Waves` | Pure: what a wave contains, the `MAX_ACTIVE_ENEMIES` cap on it (`capWave`), and where it spawns. |
| `server/features/combat/CombatService/` | The player's stats, test sword equipping, drop buff application, the combat remotes, and `hurt`. `init` is the character lifecycle, the melee remotes and the combat Heartbeat; `CombatModifiers`, `CombatCommon`, `CombatHits`, `CombatDefense`, `CombatAbilities` and `CombatDebug` are the parts ([layout](#combatservice)). |
| `server/features/drops/DropService` | Spawns `.rbxmx` combat drops on enemy kills, handles pickup radius, expiration and room reset. |
| `server/features/enemies/EnemyService/` | Spawns, moves and damages enemies; carries out what `Brain` decides. `init` is the public API, the Heartbeat step and the board; `Spawn`, `Motion`, `Actions` + `BossActions`, `Projectiles`, `Axe`, `Hazards`, `Grab`, `Boss`, `Debug` and `Common` are the parts ([layout](#enemyservice)). |
| `server/features/enemies/WaveDirector` | Runs the waves of the room `RunDirector` hands it (`runRoom`), scaled (`Waves.scaleHorde`, `DifficultyScaling.scaleWave`), capped (`Waves.capWave`), and placed around the far perimeter (`Waves.spawnRingFar`), and reports the clear. |
| `client/core/SoundPlayer` | Shared 3D spatial & 2D UI audio player, preloading, and `CombatSfx` listener (used by combat, UI screens, and revive visuals). |
| `client/core/Vfx/` | Shared effect primitives `Effects`, `EnemyAnimator`, `ReviveVisuals`, and `DoorGuide` build on: smooth Beam rings (`ring`, `circle`), particle bursts (`burst`), pooled light flashes (`flash`), dynamic `lightning`/`pillar`/`tether`/`debris`, typed inert/smooth VFX parts (`part`, `smoothPart`, `spawnTweenedPart`), `silhouette`, `getModelTemplate`, shared easing curves (`ease`), and `resolveTexture`. `init` owns the single lazy Heartbeat; `Types`, `Parts`, `PartBatch`, `Rings`, and `Dynamic` are the parts. See [Effect primitives](#effect-primitives). |
| `client/features/camera/IsoCamera` | The isometric camera. |
| `client/features/combat/CombatInput/` | Attack, dash, block and the ability slots on every input device, predicted before the server confirms. `init` is the public API, telemetry snapshot (`writeTelemetry`), and shared `Context`; `Status`, `TargetLock`, `CombatMotion`, `ActionState`, `MeleeInput`, `DefensiveInput`, `AbilityInput`, `CombatFrame`, `InputBindings`, and Studio-only `StudioDriver` are the parts ([layout](#combatinput)). |
| `client/features/combat/Effects/` | The local player's predicted combat visuals (combo, dash and double jump, heavy charge and cleave, lock ring, the three original abilities), the drafted abilities' broadcast visuals, local SFX and local animation triggers. `init` is the public surface and the `CombatVfx` listener; `ComboVfx`, `MovementVfx`, `HeavyVfx`, `LockIndicator`, `OriginalAbilityVfx`, `AbilityVfx`, `BulwarkVfx`, `BarrierVfx` and `Common` are the parts ([layout](#effects)). |
| `client/features/combat/PlayerAnimator` | Procedural `Stepped` joint animator for every player's character (`AnimationConstraint` and `Motor6D`). |
| `client/features/combat/ui/BuffEmblems` | The emblems of what enemies leave on the player, as data for `Kit.Emblem`. An ability's is the one on its card (`ui/theme/CardEmblems`). |
| `client/features/combat/stores/BuffStore` | Which timed buffs and debuffs are running, and the stun: what the HUD mounts. |
| `client/features/combat/ui/CombatHud/` | Health, squad vitals, cooldowns, active buff timers, wave, boss bar, urgent plates. `init` is the root component and calls the hooks; `VitalsPanel`, `SectorHeader`, `StyleBadge`, `BossHealthBar`, `UrgentOverlays` and `HazardArc` are the zones. How it is put together and how to add a zone or a buff: [ui-architecture.md](ui-architecture.md#a-screen-with-zones-combathud). |
| `client/features/drops/DropVisuals` | Client-only bobbing and rotation for drops in `workspace.World.Drops`. |
| `client/features/enemies/EnemyAnimator/` | Client-side 60 FPS `Motor6D.C0` & skinned `Bone.Transform` animator for rigged `.rbxmx` enemies (walking, weapon attacks, Gothic skinned-rig clips via `GothicRig`, axe throw/retrieve, ranged recoil, and client-side death collapses), plus every enemy telegraph and one-shot effect. `init` owns the rig state and the frame; `RigPose`, `EnemyTelegraphs`, `VoltaicCage`, `EnemyOverlays`, `EnemyVfx`, `EnemyBossVfx`, `EnemyExpandedVfx`, `EnemyDeaths`, `EnemyShadows` and `ToxicPools` are the parts ([layout](#enemyanimator)). |
| `client/features/world/ArenaTheme` | Smoothly tweens the active arena's neon accents, PointLights, and `Lighting` ambient to the floor's palette (`Config.FLOOR_THEMES`, normal or boss room), and `Config.CLEARED_THEME` on a clear (Run place only; the Lobby's lighting is the place's own). `Config.WAVE_THEMES` is the fallback and the debug override. |

Every number is in `Config/Combat.luau`, `Config/Drops.luau`, `Config/Enemies.luau`, `Config/EnemyAttacks.luau`, `Config/Difficulty.luau`, `Config/World.luau`, `Config/Audio.luau` and `Config/Animations.luau` — except the purely cosmetic numbers of `Effects` and `EnemyAnimator`, which are named constants at the top of the part that draws them (see [Module layout](#module-layout)).

## Who decides what

**The client moves; the server judges.** Roblox gives each client network ownership of its own
character, so movement — including the dash — is the client's. Everything that decides an
outcome is the server's: what a swing hit, whether a cooldown allowed it, and the dash's
invulnerability window.

Each action is predicted on the client and confirmed by the server:

| Action | Client, at once | Server, on the remote |
|---|---|---|
| Attack | Resolves lock/forward target (`AIM_ASSIST_RANGE`), tracks a zero-overshoot lunge stopping at sweet-spot range (`radius + ATTACK_LUNGE_STOP_DISTANCE`), plays 3-phase swing+recovery anim/SFX (cancelable from `cancelAt`), fires `Attack(aim)` | Checks light/finisher swing interval (`Melee.attackInterval`), advances the combo; damages & applies hitstun/daze (`light` / `medium`) to every enemy in the melee arc |
| Heavy Attack (hold Attack 0.8 s) | Tap still attacks immediately; holding past `HEAVY_CHARGE_DELAY` starts the charge ring/SFX and fires `HeavyCharge(true)`. At `HEAVY_CHARGE_SECONDS` (0.8 s) triggers the heavy cleave VFX/SFX and fires `HeavyAttack(aim)`. Letting go before 0.8 s cancels the charge; letting go after it, during the lunge or windup, does not (`ctx.heavyInFlight`), while a dash or guard still does | Tracks server-side charge clock (`ChargingHeavy`, `HeavyChargeStart`), slows `WalkSpeed`, verifies full charge (`Melee.isChargeReady`), then sweeps a wide crescent cleave (`HEAVY_ATTACK_RANGE` × `HEAVY_ATTACK_ARC`); enemies hit take heavy hitstun |
| Dash | Immediately cancels active/recovery combat animations & lunges, applies dash velocity, fires `Dash()`; keeps `comboStep` | Checks the cooldown, sets `DashReadyAt`, grants `InvulnerableUntil`; leaves `swings[player]` alone, so the next press inside `COMBO_WINDOW` continues the chain (dodge offset, `CD-01`; `CombatState.selfTest` asserts the window outlasts a Dash plus a hit gap) |
| Spin (its slot's key) | Lunges up to `SPIN_LUNGE_MAX_DISTANCE` stopping at sweet-spot range, draws the ring, plays 3-phase spin+recovery anim (cancelable at `cancelAt`), fires `Spin()` | Checks `SpinReadyAt`, damages & medium-hitstuns everything in `SPIN_RADIUS` |
| Stinger (its slot's key) | Applies high-speed forward thrust `LinearVelocity` stopping right at sweet-spot range (`radius + STINGER_STOP_DISTANCE`) before a locked target (or full `STINGER_DISTANCE` with no target), draws lance streak & recovery anim, fires `Stinger(aim)` | Checks `StingerReadyAt`, pierces & heavy-hitstuns every enemy along `Melee.inCorridor` (`STINGER_DISTANCE` × `STINGER_WIDTH`) |
| Over Drive (its slot's key, Ult) | Faces target, fires `OverDrive(aim)` | Checks `OverDriveReadyAt` (`10.5 s`), locks onto the 3 nearest living enemies in `OVERDRIVE_WAVE_RANGE` (`Abilities.pickNearestTargets`, cycling if fewer than 3), enters `OverDriveCharging` (`0.55 s`) marking them on clients, then unleashes 3 sequential precision dimensional slashes (`OVERDRIVE_WAVE_INTERVAL = 0.24 s`, heavy hitstun + `OVERDRIVE_SLASH_SPLASH_RADIUS` cleave), synced via `CombatVfx`/`CombatAnim`/`CombatSfx` |

**The attack sends its aim.** The server could read the character's facing instead, but that
facing arrives by physics replication, which is not ordered with remotes — the remote announcing
a swing can arrive before the turn that aimed it. Sending the direction makes the swing go where
the player saw it go. The contract shape-checks it as a finite `Vector3`; `CombatService` flattens
it and falls back to the character's facing if it is degenerate.

**Cooldowns are attributes in server time.** `DashReadyAt` and `SpinReadyAt` are
`workspace:GetServerTimeNow()` values on the player, which both realms read on the same clock.
The HUD turns them into bars with a binding (they move every frame). The client also keeps its own
predicted ready time, so a double press cannot fire twice before the attribute replicates.
The server accepts a press up to 0.1 s early, so a dash pressed the instant the bar fills is
never silently refused.

**The combo is judged on the server's own clock** (`os.clock`), which a client cannot move.
`Melee.attackInterval` selects `ATTACK_INTERVAL` (0.24 s) for light combo steps and
`ATTACK_FINISHER_INTERVAL` (0.34 s) after the heavy 3rd hit, matching `Config.ANIMATIONS.attack.cancelAt`
and `attackHeavy.cancelAt`, while `ATTACK_TOLERANCE` lets recovery-cancels arrive a little closer than
the exact interval so network jitter never drops a chain.

**Enemy hitstun and progressive suppression (`Brain.applyHitstun` + `Brain.dazeSpeedFactor`).**
Every player attack and skill goes through `hitEnemy` (`CombatService/CombatHits`) (so the upgrade damage
multiplier and crit roll always apply) and passes a hit tier (`light`, `medium`, `heavy`) and
attacker origin into `EnemyService.damage`; the drafted abilities on `UseAbility` default to
`light`. Hits interrupt normal enemy windups, ranged bursts, rail-beam charges,
mace slam windups, and dual spins, putting the target into the `hitstun` phase (flinching via
`EnemyAnim.hitstunPose` driven by `HitCount`), pushing back its next attack/evade cooldowns by
`ENEMY_HIT_ACTION_DELAY`, applying a short damped recoil away from the attacker (clamped inside
room walls with dampened crowd separation so nearby enemies do not shove the target out of combo
range), and stacking a lingering daze slowdown (`ENEMY_DAZE_SPEED_FACTORS` for
`ENEMY_DAZE_SECONDS`) so each consecutive hit leaves the enemy less able to act or move. A hit never shortens the
recovery an enemy was already in: the hitstun lasts at least as long. Grabbers
currently `holding` a player, spent exploders, active Paso Fantasma dashes, and anything mid-flight
(a grabber `rush`, a boss `bossLeap`, an axe enemy in `axeRetrieve`) are excluded. So is a windup
whose attack has `hitstunPolicy = "hold"`: the Caballero de la Ventisca's `frostNova`, which answers a
combo and has to survive that combo's next hit. Hitstun is
skipped entirely while a hard stun (`EnemyService.stun`, `stunUntil`) holds the enemy — writing
`hitstun` over the `stunned` Phase would stop the stun's exit from clearing its telegraph and
resuming an axe retrieve — and bosses (`spec.isBoss`) have super armour against it, or any
combo would chain-lock the only boss in the room.

**All damage to a player goes through `CombatService.hurt`.** `EnemyService` receives it as a
dependency and never touches a Humanoid. That is what makes the dash's invulnerability apply to
every source — a melee strike, an explosion, a projectile — without any of them knowing about it.
`hurt` returns whether the hit landed, so a projectile passes through a dashing player instead of
disappearing on them. In a run with the Sangre Cara protocol, the `hurt` given to `EnemyService` is
wrapped to raise the damage ([run.md](run.md#containment-protocols)), so an enemy attack that got its
`hurt` from anywhere else would escape it.

## Enemies

Each kind has a player-facing name, `enemy.<kind>.name` ([localization.md](localization.md)); the key in
`Config.ENEMY_KINDS` is the internal id used by `Brain`, `Tactics`, `Config.FLOORS` and the asset names,
and is deliberately not renamed. A boss also has `enemy.<kind>.title`, for its health bar.

| Internal id | Name | Role |
|---|---|---|
| `melee` | Centinela | Melee line, four weapon variants |
| `ranged` | Cazador | Ranged, four weapon variants |
| `area` | Artillero | Mid-range mortar unit dropping telegraphed 3.5 s ground hazard zones |
| `contact` | Voltaico | Fast spiral chaser with a 5.5-stud high-voltage contact aura |
| `exploder` | Detonante | Fast suicide runner |
| `grabber` | Coloso | Juggernaut that grabs and rushes |
| `bossOh` | Oh | Floor 2 Room 5 heavy mechanical titan boss (cone smash, seismic leap, 360° plasma nova) |
| `bossMy` | My | Floor 3 Room 5 agile photonic assassin boss (3× lightning dash, 140° sweeping laser, parriable cross blades) |
| `bossGon` | Gon | Floor 4 Room 5 bio-containment boss (mortar containment rain, pulling gravity well, jumpable dual seismic rings) |
| `bossOhMyGon` | OhMyGon | Floor 5 Room 5 fused 2-phase final boss (Phase 1 mixes Oh/My/Gon attacks; Phase 2 at ≤50% HP accelerates cadence 25% and escalates patterns) |

**Anchored parts, not rigs.** An enemy is a Model with one anchored part (`Body`), moved by the
server every Heartbeat. A Humanoid rig per enemy brings physics, pathfinding and a network owner
that a flat room does not need, at a cost paid per enemy — the number a horde game wants large.
Players pass through enemies (`CanCollide = false`); hits are judged by distance, not contact.

**`Brain` + `Tactics` decide, `EnemyService` carries it out.** Each frame `EnemyService` assigns
targets across living players via `Tactics.chooseTarget` (applying `Config.AI_COOP_CROWD_PENALTY`
in co-op), distributes 360-degree angular sectors via `Tactics.assignSectors` (separately for
close-quarters units and `ranged` crossfire units, with per-enemy unpredictable jitter and periodic
flank/radius shifts), and budgets up to `Config.AI_MAX_MELEE_ATTACKERS` simultaneous melee
attackers per player via `Tactics.assignMeleeTokens`. Attackers curve in from opposing sectors
(`Tactics.pincerApproach`), flankers peel away to their assigned sectors (`Tactics.steerToSector`),
and quadratic repulsion (`Tactics.antiClumpPush` over `SpatialGrid`, with `ENEMY_SPACING = 9.5` and
`AI_RANGED_SPACING = 16`) actively breaks up clumping so waves cannot easily be herded into one
ball. Ranged enemies spread into crossfire corners and stagger volleys (`Tactics.canFireStaggered`),
exploders curve-intercept moving players (`Tactics.interceptPoint`), and grabbers circle toward a
player's blindspot (`Tactics.grabberApproach`) before launching their lunge. Keeping all of that
pure lets `make test` assert timings, sector dispersion, and anti-clump repulsion offline.

**The telegraph is a crisp Highlight outline.** During a windup, ability charge, or fuse the enemy
gains a color-coded `Highlight` (`FillTransparency = 0.72`, `OutlineTransparency = 0.08`) instead of
turning its body Neon, keeping armor silhouettes sharp with controlled glow. A strike checks
reach again at the moment it lands, so dashing out during the windup always works (except the
single-sword Paso Fantasma parry-only finisher).

**Turning.** Every body turn goes through `Facing.turnToward`: an ease-out of
`1 - exp(-rate * dt)` of the remaining angle (frame-rate independent), capped at a top angular
speed, in three modes: `travel` (`Config.ENEMY_TURN_RATE` / `ENEMY_MAX_TURN_DEG`) while walking,
`aim` (`ENEMY_AIM_*`) while pre-aiming or firing, and `windup` (`ENEMY_WINDUP_*`, 900°/s) during a
melee or boss windup — those hits are judged by reach, not facing, so a slow turn let a strike land
while the body still faced away. The old blend took `dt * rate` with no cap, which covered ~90% of
any turn in a tenth of a second, so a Cazador walking away spun round in one or two replicated
frames to shoot. Four rules keep the Cazadores from snapping or sliding:

- They start turning `Config.AI_RANGED_PREAIM_SECONDS` (0.6 s) before a shot is ready — long enough
  for a half turn at the aim cap — and plant their feet for it: strafe speed drops to
  `AI_RANGED_PREAIM_SPEED_FACTOR`, or they slid sideways with the walk cycle striding forward
  (measured: 1.3 studs/s in the lead-up to a volley against 3.6 otherwise).
- `fire` no longer snaps the body onto the target. If the turn has not finished, it forces the
  heading only down to `Config.ENEMY_FIRE_MAX_AIM_ERROR_DEG` (5°) off, and the aim hold finishes it
  through the recoil. Measured in Studio over 10 s with 11 shots (at an earlier 12° limit): the
  worst single step was 8°.
- The shot is aimed from the barrel, not the body centre, whenever the target is clearly ahead of
  the barrel, so it leaves along the gun (measured 0.2–0.9° off it).
- The rail-beam charge swings into its brace at the aim rate instead of snapping to `BeamDir` on
  its first frame.

Attack moves that teleport or leap (Paso Fantasma, the evade leap, boss dashes) still face their
target directly: they are fast enough that a turn would read as lag.

**Vertical hitboxes (`Hitbox.inEllipsoid`)** check height (`Y`) as well as horizontal distance so
jumping has a defensive role: ranged shots travel at `Config.PROJECTILE_HEIGHT` (`Y = 2`) and pass
under a jumping player (a skinned Cazador's shot leaves its barrel at the shoulder and sinks onto
that lane by the target — see [Where a Cazador's shot leaves from](#where-a-cazadors-shot-leaves-from));
melee strikes check `strikeHeight`; and exploder detonations use a
flattened oval (`blastHeight < blastRadius`, rendered with a `SpecialMesh` sphere to match) so
jumping near the outer rim clears the dome more easily than at dead centre.

**Spatial grid (`SpatialGrid`) and exploder splash damage.** Living enemies are indexed into
`Config.ENEMY_GRID_CELL_SIZE` cells on `(X, Z)`. When an exploder detonates, `EnemyService` queries
only the local cells overlapping its blast radius instead of scanning every enemy in the room,
applying `Config.ENEMY_KINDS.exploder.enemyDamage` to any other living enemy inside the oval
(`Hitbox.inEllipsoid`), turning kiting an exploder into a crowd into a tactical advantage. Enemies
killed by the blast still go through `EnemyService.damage` -> `kill` and roll drops; the
self-destructing exploder itself does not. Crowd separation (`ENEMY_SPACING`) uses the same spatial
grid to push nearby enemies apart in `O(local)` rather than `O(N^2)`.

**Enemy Combo Synergies (`shared/features/enemies/Synergies` + `EnemyService/SynergyDirector`).**
Nine paired combos across Displacement (*El Gancho Suicida*, *La Pinza*, *Congelar y Romper*),
Containment (*Suelo Lava y Láser*, *Asfixia Eléctrica*, *Fuego Cruzado Vertical*), and Parry
Overload (*Doble Espalda*, *El Trompo Blindado*, *Muralla de Carne*) coordinate partner windups,
biased hook pulls, behind-player Ice Walls, skeleton screening lines, and Preacher target priority
under global + per-pair cooldowns (`Config.SYNERGY_*`). `WaveDirector` queries
`Synergies.preferredWeaponsForWave` so waves carrying a synergy lead guarantee its matching weapon
variant partner. Every triggered combo broadcasts `synergyLink` (curved glowing tether + foot rings
in `EnemyExpandedVfx`) and `enemySynergyLink` audio so players can read and counter-play each link.

**Grabbers telegraph, immobilise, and drain 6 HP/s.** Modeled as `assets/models/EnemyGrabber.rbxmx`
(the Gothic Coloso skinned rig, mounted at `ReplicatedStorage.Models.EnemyGrabber`), a grabber enters
`windup` (`0.55 s`) showing its `TelegraphHighlight`, playing `enemyGrabberWindup`, and displaying
the overhead `!` (`AlertIcon`). If the player does not
escape reach, Dash i-frames or the immunity after a revive (`CombatService.canGrab`), the grabber enters `holding`, locks
movement (`Grabbed = true`), and ticks 6 HP/s (`Config.GRAB_DAMAGE_TICK_SECONDS`). While trapped,
pressing Attack (mouse/gamepad/touch) fires the contracted `GrabEscape` remote (10 presses,
`Config.GRAB_ESCAPE_PRESSES`); teammates attacking the grabber also contribute
`Config.GRAB_ALLY_HIT_PROGRESS` per hit and killing it frees the player immediately. While a player
is `Grabbed`, `EnemyService`'s `targets()` skips them so every other enemy (and in-flight
projectiles/explosions) ignores the trapped player: in co-op they keep chasing free teammates, and
when no free target exists (solo or full-party grab) they keep prowling the room via
`Brain.wanderDirection` while steering outside `Config.ENEMY_GRAB_AVOID_RADIUS` instead of
freezing, and any active enemy windup resets cleanly. Grabbers appear in room wave tables under
`Config.FLOORS`.

**Grabber rush (embestida).** When the target is beyond grab reach (`grab.maxRange`) and inside
`rush`'s `minRange..maxRange` off cooldown, `Brain` puts the grabber into
`rushWindup` (red telegraph, `AlertIcon`, `EnemyAnim.rushWindupPose`), then `rush`: `EnemyService`
locks the heading at `rushLaunch` and drives the body at `rush.speed` for `rush.activeDuration`,
checking `Hitbox.inEllipsoid` after each frame's step so the charge cannot tunnel past anyone.
Each player is hit at most once per rush (`enemy.rushHit`); a wall ends the rush early through
`Brain.endRush`. A hit goes through `CombatService.hurt` (`canBlock = true, canParry = false`, so
Dash i-frames dodge it), then `CombatService.stun` and a **`Remotes.Knockback`** to that one
client. The knockback is applied by `client/features/combat/Knockback`, not the server: the client
owns its character's physics, so a velocity set on the server would be overwritten by the next
client physics update. It holds a horizontal `LinearVelocity` for `rush.params.knockbackSeconds` and kicks
`rush.params.knockbackUp` upward; a block halves the fling and scales the stun to 45%. The cooldown is
counted from the start of the windup (`cooldownOn = "start"`). Measured in Studio from 25 studs:
0.72 s windup, contact 0.33 s into the charge, 1.27 s stun, player flung 19.5 studs.

**Data-driven attacks & multi-phase bosses (`Config/EnemyAttacks.luau` + `EnemySpecs`).** Reusable
attack templates (range, token gating, windup/active/recover timings, cooldown trigger, emitted
`Phase`/actions, hitstun immunity, telegraph colors, SFX cues, alert/HUD flags, limb pose keys,
and standardized numeric tunables) live in `Config/EnemyAttacks.luau`. `EnemyService` reads
telegraphs, alerts, and SFX directly from the active resolved attack and replicates `AttackPose`
alongside `Phase` so `EnemyAnimator` dispatches attack poses via
`EnemyAnim.evaluateAttackPose` without hardcoded phase switches. Each entry in `Config.ENEMY_KINDS`
declares a `locomotion` policy, an ordered `attacks` array referencing templates with only its own
overrides, optional `variants` (which override `health` and add/patch attacks), and optional
`phases[2..N]` entries for multi-phase encounters. Each phase entry can scale cadence/speed, modify
existing attacks (`modifyAttacks`), unlock new attacks (`unlockAttacks`), retire obsolete attacks
(`disableAttacks`), and schedule opening `resetCooldowns`. At spawn time `EnemySpecs.resolve`
compiles all phases and applies `DifficultyScaling.scaleResolvedSpec` once, so `Brain.step` and
`EnemyService` read the active phase's pre-resolved attacks with zero per-frame merging. For 3+
phase bosses, `Boss.tryTriggerPhaseShift` (`EnemyService/Boss`) advances sequentially one phase at a time (clamping HP just
above the following threshold if a single burst would otherwise skip a phase) and mirrors
`enemy.state.bossPhase` onto `BossPhase`.

**Difficulty scaling (`Config/Difficulty.luau` + `shared/core/Difficulty` + `shared/features/enemies/DifficultyScaling`).** Players
select one of 4 tiers (`easy`, `normal`, `hard`, `deadzone` — *Fácil*, *Normal*, *Difícil*, *Zona
Muerta*) via the contracted `ChooseDifficulty` remote in `StartScreen`, stored on
`workspace.World:GetAttribute("Difficulty")`. `WaveDirector` scales non-boss wave counts with
`DifficultyScaling.scaleWave` (reserving bosses at `1`, then capped by `Waves.capWave`), and
`EnemySpecs.resolve` runs `DifficultyScaling.scaleResolvedSpec` on every enemy's resolved spec to scale `health`, movement speeds,
and every phase's attack damage and speed fields uniformly. The Prisa protocol is not part of that:
`Spawn` applies `DifficultyScaling.scaleMovement`, which changes walking speed and no attack's timing or
damage. Two attacks move at a fraction of walking speed (`spin`, `contactSurge`), so those travel faster too. Changing difficulty while the room is
paused resets the queued wave cleanly.

**Boss "Oh" (Floor 2, Room 5, `assets/models/BossOh.rbxmx`).** An 11-stud rigged mechanical titan spawning
near the North Blast Door with `650` base HP (scaled by difficulty) and 50% stun duration
resistance. `Brain` cycles three telegraphed attacks:
- **Frontal Cone Smash (`bossConeWindup` -> `bossConeSmash`):** 0.85 s ground fan warning (`115°`,
  `24` studs), followed by an overhead maul sweep dealing `damage` (`26`) and a `stunDuration` (`0.9 s`) stun —
  the `bossCone` entry in `Config.ENEMY_ATTACKS`.
- **Seismic Meteor Leap (`bossLeapWindup` -> `bossLeap`):** triggered at `16–55` studs on cooldown;
  locks a red ground impact ring (`18` studs), arcs `16` studs high over `0.72 s`, and slams the
  landing zone for `damage` (`32`) + `stunDuration` (`1.2 s`) — the `bossLeap` entry. A stun or a
  phase shift that cuts it short puts the boss back on the floor (`Common.settleOnGround`).
- **360° Plasma Nova (`bossNovaWindup` -> `bossNovaFire`):** 1.0 s reactor overcharge ring, then
  fires 2 staggered rings of 10 plasma orbs (blocked by the 4 reactor pillars or reflectable via
  Parry).
`EnemyService` mirrors the active boss onto `workspace.World` attributes (`BossName`, which is its kind, `BossHealth`,
`BossMaxHealth`), which `CombatHud` renders as the bottom-center `BossBar`.

## Waves

A room's waves come from its entry in `Config.FLOORS` (see [run.md](run.md)). `RunDirector` hands
them to `WaveDirector.runRoom(waves, onRoomCleared)`, which runs them in order (`plans/gdd/systems.md`,
"Ritmo"):

- **Size.** `Waves.scaleHorde` multiplies every non-boss count by `Config.WAVE_SIZE_MULT` (`1.25`)
  before difficulty and live party-size scaling (`DifficultyScaling.scaleWave`). It is then capped
  strictly at `MAX_ACTIVE_ENEMIES` (`Waves.capWave`) as each wave spawns so a teammate leaving mid-run
  rescales the next wave.
- **Horda.** The protocol multiplies the capped wave by `1.25` (`Waves.splitReserve`). What does not fit
  under the cap waits and enters in groups of `Config.WAVE_RESERVE_GROUP` (`4`) as others die
  (`Waves.reserveEntry`), never as elites, since the wave's elites are picked from its first enemies.
  `EnemiesLeft` counts those waiting, and the wave is not cleared before they are dead too.
- **Where.** `Waves.spawnRingFar` distributes the wave around the outer perimeter ring (`SPAWN_INSET`
  inside the walls, rotated each wave), filtering out any slot within `Config.ENEMY_MIN_SPAWN_DISTANCE`
  (`48` studs) of any living player (falling back to the farthest perimeter arc if players cover the
  whole ring) and pushed clear of the active layout's props (`Arena.avoidObstacles`). Bosses still
  enter from the North Blast Door bay.
- **When.** Every wave must be fully cleared (`Config.WAVE_CHAIN_REMAINING = 0`) before the next
  wave spawns after a `Config.WAVE_GAP_SECONDS` (`1.6 s`) breather; clearing the last wave sets
  `RoomState = "cleared"` and calls `onRoomCleared` to open the room door.

The spawn has no ForceField (`SpawnLocation.Duration = 0` in `WorldBuilder`). Roblox's default
10-second shield made the whole first wave harmless.

A `generation` counter makes stopping safe: `stop()` and every new `runRoom` bump it, and the old
loop sees that its generation is no longer current at its next check and exits, so it can never
spawn into the next room or a retried run. A full-squad wipe is the run's, not the room's:
`RunDirector` switches to `defeat` (see [revive.md](revive.md)).

The HUD reads the room from attributes on `workspace.World`: `Wave`, `WaveCount`, `EnemiesLeft`,
`RoomState` (`waiting` | `fighting` | `cleared`).

### Telegraph palette (`CD-03`)

`Config/Telegraphs` holds the reserved pair: `TELEGRAPH_PARRY_COLOR` (gold) and
`TELEGRAPH_DODGE_COLOR` (red); both attack catalogues require it directly. An attack a parry
answers carries `parryable = true` and telegraphs its **parry moment** in parry gold — the
finisher windup when it has a `finisherAction` (Paso Fantasma, the Inquisidor's flurry), otherwise
the windup. `Actions.onPhaseChanged` plays `enemyParryCue` at that moment. Everything else may keep
an elemental colour, but `EnemySpecs.selfTest` fails on any gold-ish (`R > 190, G > 140, B < 130`)
telegraph on an attack that is not `parryable`, so the colour cannot drift back to meaning "attack
coming". A new parryable attack needs the flag *and* the gold, or the test says which is missing.

Each enemy publishes `TargetUserId` (only when its assigned target changes); the targeted player's
`EnemyMarkers` draws a red ▼ billboard. A billboard rather than a `Highlight`:
up to 25 enemies can target one player and Roblox draws 31 Highlights in total.

### Perfect dodge (`CD-05`)

`CombatService.dash` stamps `ctx.dashStartedAt` through `CombatDodge.onDash`; when
`CombatDefense.hurt` returns `"invulnerable"` for a dodge-able hit, `CombatDodge.onDodged` asks
`Defense.isPerfectDodge`. The window (`PERFECT_DODGE_WINDOW` plus the player's `perfectDodgeWindow`) is measured from the
Dash's *arrival* at the server, which is already late by the network delay, so lag widens it and
never narrows it. A perfect dodge slows the movement of enemies within `PERFECT_DODGE_RADIUS` of
the attack's `origin` (or the player) through `EnemyService.slow`, refunds the Dash
(`dashStates` and the `DashCharges` / `DashReadyAt` attributes; `CombatVfx "perfectDodge"` makes
the dodging client refund its own predicted charges), and awards `perfectDodge` style. The slow is
movement only: Brain timers run on real time.

### Sobrecarga (`CD-08`)

A slot ability (`overcharge`, [abilities.md](abilities.md#sobrecarga)). The meter is style's:
`StyleService.award` adds `Overcharge.gain(points, letter, level)` to `OverchargeMeter` while a slot
holds the ability and no burst is live. `UseAbility("overcharge")` (`CombatService.useAbility` →
`CombatOvercharge.activate`) passes the same `canPerform` gate as any ability, spends a full meter
through the injected `consumeOvercharge`, which answers the owned level, and sets `OverchargeUntil`
`Overcharge.seconds(level)` ahead. The burst is read where each effect already
lives: `CombatHits.hitEnemy` (damage, plus `OverchargeBonus` for the Sincronizada), 
`CombatCommon.refreshWalkSpeed` (speed), `CombatDefense.stun` (immune) and `CombatOvercharge.step`
(regen, per combat tick). The end clears `OverchargeUntil` to 0 rather than leaving it in the
past. Client: the slot's own key, button or touch actuator (`AbilityInput.useActiveAbility`), and
`CombatHud/Clock` fills the slot's tile with the meter.

### Infusions (`CD-09`)

`UpgradeService` replicates the loadout (`InfusionAttack` / `InfusionDash` / `InfusionParry`) and
the owned Dúos (`InfusionDuos`, csv). `CombatInfusions` reads them per event:

- `CombatHits.evaluateActiveHitbox` calls `ctx.onComboHit` per enemy a **combo** hitbox
  (`move = "comboN"`) hits, and `ctx.onComboConnect` once on its first connect. They are context
  callbacks because `CombatInfusions` requires `CombatHits` for `hitEnemy`.
- `CombatService.dash` calls `onDash`; the parry branch of `CombatDefense.hurt` calls `onParry`.

Storm zaps go through `hitEnemy` (so kills, drops and style see them), which never calls back into
infusions. Poison is `EnemyService.poison`, ticked by `EnemyService/Conditions.stepPoison` every
`INFUSION_POISON_TICK` as `damage(..., { noStagger = true })`: damage over time takes health but
never staggers and never wears elite armour. An enemy has one poison (`Abilities.mergePoison`): a
stronger one replaces it, a weaker one does nothing while it runs, and an equal one lengthens it. It
belongs to whoever cast it, and an equal one keeps the first: each tick carries that player as
`HitInfo.by`, which `onDamaged` and `onKill` pass on, so the damage, the kill and the drop bonus
are theirs. A caster who has left counts as nobody. A tick does not go through
`hitEnemy`: no crit, no style, no `lastHitBy`. A Dúo applies only while
`Infusions.hasLiveDuo` says both its families are still equipped.

### Golpe de Gracia

Design: `plans/gdd/systems.md` "Combate" (`CD-07`). `EnemyService/Finisher.step` applies
`shared/features/combat/CoupDeGrace.isFinishable` each step — live daze stacks (stacks past
`dazeUntil` count as zero, because the record keeps them) at `COUP_DAZE_STACKS`, or health at or
under `COUP_HEALTH_FRACTION`; never a boss or an elite with armour up — and writes
`Attr.Enemy.Finishable` only when it changes. The client's `EnemyOverlays.updateFinishGlow` reads
just that attribute; the replicated `DazeStacks` is not cleared when a daze lapses, so it cannot
answer the question by itself.

`CombatService.heavyAttack` calls `CombatCoup.tryFinish` before spawning the cleave: the closest
finishable enemy in the heavy arc takes its remaining health plus one through `hitEnemy` (so the
kill, drop, kill count and style all see a normal kill), the player gets `COUP_INVULN_SECONDS` of
`InvulnerableUntil`, and they and their nearest standing ally heal `COUP_HEAL`. The cleave still
runs for everything else in the arc. The finisher has its own look rather than a body animation:
`CombatVfx "coupDeGrace"` (a white-gold burst and wide ring, for everyone) and `"coupConfirm"` (a
heavier shake and a short hitstop, for the finisher's client).

### Elites

Design and numbers: `plans/gdd/systems.md` "Élites" (`CD-02`). `spawnWave` asks
`Elites.countForWave(floor, wave, waveCount, difficulty, extra)` how many elites the wave gets (floor
from `World.Floor`, `extra` from the Acero protocol, which counts on every floor) and `Elites.pick(kinds, count, math.random)` which spawns become elite and with
which affix, then passes `elite = affix` in the spawn options. `Spawn` applies
`Elites.applyAffix` to the resolved spec (health ×`ELITE_HEALTH_MULT`; Veloz scales movement and
divides recovery and cooldowns but **never windups**, so the telegraph keeps its length) and
`EnemyService/Elite.stamp` gives the enemy its armour, the bar above its health bar and the aura
`Highlight`. Both are instances on the model: they replicate on their own, so there is no
attribute and no remote.

The armour has three entry points, all in `EnemyService`:

- **`damage`** calls `Elite.absorbHit` with the hit's tier. While the armour holds, the hit takes
  health but skips `applyHitstun`. The breaking hit stuns for `ELITE_ARMOR_BREAK_STUN` instead.
- **`stun`** is now a gate in front of the old body (`hardStun`): on armour, `Elite.absorbStun`
  chips `ELITE_ARMOR_STUN_FRACTION` of the maximum and swallows the stun, unless the chip breaks
  it. Every outside stun (parry, Rugido, Repulsión, parried enemy attacks, the Frost Knight's
  reliquary) goes through it, which is the point: one rule, no stun that ignores armour.
- **`step`** calls `Elite.step`, which refills the armour once nobody has hit it for
  `ELITE_ARMOR_REGEN_DELAY`.

`CombatHits.hitEnemy` reads `EnemyService.isArmored` **before** applying damage, so the hit that
breaks the armour still gets the armoured spark and hitstop.

## Input

`ContextActionService` binds each action once for keyboard/mouse and gamepad (`createTouchButton =
false`), while touch devices drive the exact same `CombatInput` entry points (`beginAttack`,
`endAttack`, `dash`, `spin`, `stinger`, `overDrive`, `beginBlock`, `endBlock`) from the
circular actuators in `CombatHud`'s lower-right radial arc (see
[ui-design-system.md](ui-design-system.md)). `client/ui/TouchArc` says where each one is, for whatever opens
over the fight to keep off them, and a dialog that puts Roblox's touch controls away takes the arc with them. Moving and jumping stay Roblox's own controls, which
move relative to the camera — so WASD, the thumbstick and the gamepad stick all mean "up the
screen" with no code, and the touch arc wraps cleanly around Roblox's built-in bottom-right jump
button.

| Action | Keyboard / mouse | Gamepad | Touch |
|---|---|---|---|
| Attack (tap) / Heavy Attack (hold 0.8 s) | Left click | X, R2 | Attack actuator |
| Dash | Left Shift | B, L2 | Dash actuator |
| Active Ability (the drafted slots `1` / `2` / `3`, see [abilities.md](abilities.md)) | `Q` / `E` / `R` cast slot 1 / 2 / 3 | D-Pad select, Y / R1 cast | Direct radial ability actuators |
| Block / Parry (hold) | Right click, F | L1 | Block actuator |

The table is the two mouse schemes (`mouseAim`, the default, and `movement`). Desktop players can
also switch to Keyboard Only (J/K/L, U/I/O); key maps and aim sources per scheme are in [controls.md](controls.md).

Every input device — mouse, gamepad and touch — uses the same DMC-style soft target lock,
tracked sweet-spot lunge, and recovery-cancel system (`Melee.pickTarget`, `Melee.shouldKeepLock`,
`Melee.lungeDistance`, and `CombatAnim.canInterrupt`). Aim comes from movement direction unless
the player picked Mouse Aim, where the cursor replaces it (`CombatInput/AimResolver`). Pressing any
basic attack or melee skill (Spin, Stinger, Heavy Attack) locks onto the best enemy within
`AIM_ASSIST_RANGE` inside the forward `AIM_ASSIST_CONE` weighted toward angular alignment
(`AIM_ASSIST_ANGLE_WEIGHT`), renders a ground lock ring via `Effects.updateLockIndicator`, and
tracks a horizontal `LinearVelocity` impulse toward the live target on `RenderStepped`. The lunge
brakes and zeros horizontal `AssemblyLinearVelocity` the instant the player reaches sweet-spot
range (`radius + ATTACK_LUNGE_STOP_DISTANCE`, or `radius + STINGER_STOP_DISTANCE` for Stinger),
eliminating physics overshoot so every swing lands cleanly in the middle of melee reach.

Once locked onto an enemy, the lock persists (`TARGET_LOCK_DURATION`) as long as the target stays
alive inside `TARGET_LOCK_BREAK_RANGE` and the player either presses **no movement direction** or
steers in the **general direction of the target** (`TARGET_LOCK_CONE = 120°`, ±60°). While locked
during active swings or recovery, a gentle wall-safe magnetic follow (`TARGET_LOCK_MAGNET_RANGE`)
tracks the target's slight hitstun recoil to keep the player glued in range. The moment the player
inputs **any other direction** outside `TARGET_LOCK_CONE`, the lock breaks immediately — letting
them walk away freely or attack/skill directly onto a different target in the new direction.

Every attack and ability carries a longer, deliberate animation (`Config.ANIMATIONS` durations
scaled ~1.5x–2.4x) driven by the shared state machine in `shared/features/combat/CombatState.luau`:

- **Committed attack movement (zero sideways/backward skating or jitter between hits):** During
  the approach lunge (stopping close at `targetRadius + ATTACK_LUNGE_STOP_DISTANCE` = `1.1` studs with
  a `0.035 s` `ATTACK_POST_LUNGE_SETTLE_SECONDS` arrival-replication beat so the first hit always
  connects on the server), `Startup`, `Active`, `Hitstop`, a committed ability, `Dash`, `ParryCounter`,
  and `Recovery`, `CombatInput` keeps `Humanoid.WalkSpeed = 0` and `Humanoid.AutoRotate = false` so
  **only the attack or ability's own motion** moves the player. While locked onto a target (neutral
  or general-direction input inside `TARGET_LOCK_CONE`), the player continuously rotates to face the
  target across `Startup`, `Active`, `Hitstop`, and `Recovery`, and never obeys `WalkSpeed` between
  buffered/chained combo hits.
- **Opposite-direction lunge abort (`LUNGE_ABORT_ANGLE = 120°`):** Steering more than 120° away
  from an active melee lunge aborts the lunge immediately, drops the old lock, searches
  `MoveDir` for a new target, and fires the swing/step along the new direction.
- **Lingering multi-frame active hitboxes (`CombatService` + `Melee.inHitbox`):** Basic combo
  swings (`ATTACK_ACTIVE_SECONDS = 0.16 s` light / `ATTACK_FINISHER_ACTIVE_SECONDS = 0.22 s`
  finisher), Heavy Attack (`HEAVY_ATTACK_ACTIVE_SECONDS = 0.24 s`), Spin (`SPIN_ACTIVE_SECONDS =
  0.30 s`), and Stinger (`STINGER_ACTIVE_SECONDS = 0.26 s`) spawn a server-authoritative
  `ActiveHitbox` stepped on every `Heartbeat` rather than a 1-frame snapshot. Soft-lock still
  picks a single active target for lunge/rotation, while the lingering hitbox follows the player's
  live root and cleaves any and multiple enemies entering the active sector/radius/corridor (each
  enemy hit at most once per swing via `hitSet`). Dash, Block, Stun, Grab, or starting a new swing
  cancels any lingering hitbox immediately. The server broadcasts `CombatVfx("hitboxActive", ...)`
  and `"hitboxEnd"` so the Debug `HitboxVisualizer` (`Ataque Activo` layer) renders the exact live
  hitbox even when swinging into empty air (flashing green on `"hitConfirm"`).
- **Hitstop & hit-confirm vs. whiff:** When `CombatService` confirms ≥ 1 enemy hit, it fires
  `CombatVfx("hitConfirm", tier, hitPos, anyKilled, allArmored)` back to the attacker, triggering a
  tactile `PlayerAnimator.hitstop` pose freeze (`35–75 ms`), impact sparks, subtle `IsoCamera.shake`,
  immediate dead-target lock clear, and faster `cancelAt` than a whiff (`ATTACK_WHIFF_CANCEL_PENALTY = 0.04 s`).
  On the first confirmed hit of an action, `ActionState.onCombatVfx` also shifts `baseCancelAt`,
  `cancelAt`, `moveCancelAt`, and `endsAt` forward by `+duration` so the `CombatInput` timeline stays
  1:1 with `PlayerAnimator`'s `startedAt += dt` pose freeze (preventing premature cancel cutoffs).
- **Recovery cancels & opposite-direction move-cancel:** Pressing **any attack or any of the 12
  drafted abilities** once `elapsed >= cancelAt` (or within `COMBO_INPUT_BUFFER = 0.18 s`) fires
  before `Recovery` can unlock locomotion, preventing any single-frame movement leak between attacks.
  `Recovery` only restores `WalkSpeed` & `AutoRotate = true` early when the player steers in an
  **opposite/break direction** (`CombatState.isSteeringAway`, outside `TARGET_LOCK_CONE`) past
  `moveCancelAt` with no buffered move, or once `Recovery` finishes completely (`endsAt`) without a
  buffered/canceling move. `Dash` and `Block` cancel immediately at any point.
- **Heavy-only charge interruption & single velocity owner:** Normal/light enemy hits deal damage
  without interrupting an active `HeavyCharge`; only `heavy = true` enemy attacks (Exploder blast,
  Mace slam, Rifle/Plasma rail-beam, Paso Fantasma ambush, Artillero mortar impact, Boss Oh
  cone/leap, Boss My dash/sweeping laser, Boss Gon seismic rings/gravity slam, Coloso rush) and CC
  (Stun, Knockback, Grab, Downed, Death) cancel it (`CombatState.shouldCancelHeavyCharge`). `Knockback`
  notifies `CombatInput.beginKnockback` so at most one `LinearVelocity` owns `HumanoidRootPart` at
  any time, and `StunnedUntil`/`Grabbed`/`Downed` tear down Dash, Lunge, Step, and Startup together
  while keeping `WalkSpeed = 0` and `AutoRotate = false`. In co-op, `Downed` keeps `Humanoid.Health = 1`
  to avoid Roblox's one-way `Dead` respawn sequence (while `CombatHud` renders `0` HP), outranks
  `Grabbed`/`Knockback`/`Stun` (releasing active grabbers, cancelling knockback/stun timers, and
  clearing `PlayerAnimator` actions), and restores full combat state cleanly upon revive.

Shift lock is turned off per player (`DevEnableMouseLock = false`): it toggles on Left Shift,
which is the dash.

## Audio

Sound effects live in `Config/Audio.luau` (`Config.SFX`) and are played by
`client/core/SoundPlayer` (promoted to `client/core/` so combat, UI screens, and revive visuals all
share one player without cross-feature requires):

- **Local prediction vs observer broadcast:** local player attacks, dash, double jump, spin,
  stinger, heavy attack, and all nine `UseAbility` skills play immediately on input via
  `CombatAudio.abilityCastCue(abilityId)` / `Effects.*` as non-spatial 2D cues with zero round-trip
  delay, while `CombatService` broadcasts the exact same semantic cue in 3D via `broadcastOthers`
  so teammates hear it without double-playing for the caster. Hit confirmation (`playerHit`),
  unblocked player damage (`playerHurt`, throttled by `Config.PLAYER_HURT_SFX_COOLDOWN`), player
  stuns (`playerStunned`), and Barrera hits/shatters (`abilityBarrierHit`, `abilityBarrierBreak`)
  broadcast from the server.
- **Isometric audio listener:** because `IsoCamera` sits `Config.CAMERA_DISTANCE` (70) studs
  away, `SoundPlayer.start` attaches `SoundService:SetListener(Enum.ListenerType.ObjectPosition,
  root)` to the local character's `HumanoidRootPart`. Stereo panning still matches the camera,
  while 3D distance rolloff is measured from the player so nearby combat is never muffled by
  camera height.
- **Semantic cue separation:** every ability, ranged weapon variant (`CombatAudio.rangedFireCue`),
  Gothic enemy archetype, boss entrance (`CombatAudio.bossEntryCue`), boss attack/phase shift, run
  outcome (`bossOhVictory`, `runDefeat`), revive transition (`playerDowned`, `reviveChannel`,
  `playerRevived`), and UI interaction (`uiClick`, `uiOfferOpen`, `uiReplaceMode`, `uiInvite`) has
  its own key and dedicated mono 44.1 kHz Ogg Vorbis file under `assets/` (1-to-1 uniqueness
  enforced by `CombatAudio.selfTest`; procedural cues generated deterministically by
  `python scripts/generate-sfx.py`, ready for `make sync-assets`).
- **Staged files with no cue yet:** the `depth` group of `generate-sfx.py`
  (`scripts/lib/sfx_depth.py`) writes nine files for proposals that are not built: `style-rank-up`,
  `style-rank-sss`, `perfect-dodge`, `elite-spawn`, `armor-break`, `parry-cue`, `coup-de-grace`,
  and the 24 s seamless ambience loops `amb-cathedral-loop` / `amb-crypt-loop` (see
  `plans/research/referencias-hack-and-slash.md`). They get uploaded and an id like any other
  file, but no `Config.SFX` key names them until the feature that plays one lands, in that same
  change.
- **3D spatial anchors live on `workspace.Terrain`**, not inside enemy models: an exploder
  destroys its `Model` on the frame it detonates, which would cut off the blast tail if the
  `Sound` were parented to its `Body`. Each temporary `Attachment` cleans up on `Sound.Ended`,
  after `maxDuration` (with a short fade), or at `Config.SFX_MAX_CLEANUP_SECONDS`.
- **Custom `.ogg` files vs Studio fallbacks:** `CombatAudio.resolveId` prefers
  `Assets.id(spec.file)` once uploaded via `make sync-assets`, and falls back to a verified
  public Creator Store `fallbackId` so unpublished local Studio sessions are audible immediately.
- **Looped playtest soundtrack (`Config.BGM`):** `SoundPlayer.start` loops a non-spatial 2D
  `Sound` (`ComplexBgm`) under `SoundService` backed by `assets/bgm-complex.mp3` once synced into
  `Assets/AssetIds.json`, falling back to `Config.BGM.fallbackId` until uploaded.

## Player animations

Player combat and jump animations live in `Config/Animations.luau` + `shared/features/combat/CombatAnim`
and are applied on the client by `client/features/combat/PlayerAnimator`:

- **Procedural `Transform` layering on `RunService.Stepped`:** Roblox's default `Animator` writes
  locomotion transforms before `Stepped`, and the renderer reads them after. Lerping joint
  `.Transform` inside `Stepped` lets upper-body combo attacks (hits 1 and 2) layer over running
  and jumping without replacing Roblox's `Animate` script, while heavy step 3, dash and 360-degree
  spin take over full-body pose smoothly and blend back out.
- **Supports both `AnimationConstraint` and `Motor6D`:** modern R15 rigs under Avatar Joint
  Upgrade spawn with `AnimationConstraint` joints rather than `Motor6D`. `PlayerAnimator` accepts
  both (plus R6 joint aliases) and watches `DescendantAdded` for late-replicating joints.
- **No external `AnimationId` ownership lock:** because poses are computed in Luau from
  `Config/Animations.luau`, they work identically in unpublished place-file sessions (`run.rbxl`), `staging`
  and `main` without asset-ownership failures.
- **Local immediate + co-op broadcast:** `Effects` calls `PlayerAnimator.playLocal` on input for
  zero-latency attack, dash and spin feedback; `CombatService` broadcasts `Remotes.CombatAnim`
  (server→client, no `Contract.luau` entry) only to *other* players so teammates animate in co-op.
  Jump and landing squash are driven directly from each character's replicated `HumanoidStateType`
  and root vertical velocity, requiring no remote.

## Test sword, enemy drops, periodic defense buff, and Block / Parry

The combat 3D models (`TestSword`, `DropHeal`, `DropDamage`, `DropSpeed`, `DropDefense`, the
enemies and the bosses) are tracked `.rbxmx` assets under `assets/models/`, mounted at
`ReplicatedStorage.Models` by `run.project.json` (never built part-by-part at runtime, per
`CLAUDE.md`). The arenas are not among them: they are Studio-owned maps under
`places/run/Workspace/Maps/` ([places.md](places.md#the-run-world)). The props, weapons, drops and
bosses are generated by `scripts/generate-models.luau` (regenerate with `make models`,
checked by `make models-check`; see `assets/README.md`). Every non-boss enemy (`EnemyMelee*`,
`EnemyRanged*`, `EnemyExploder`, `EnemyGrabber`, `EnemyArea`, `EnemyContact`) is a Gothic skinned
rig assembled from a Blender export — see [Gothic skinned rigs](#gothic-skinned-rigs);
`generate-models.luau` no longer writes them and `make models-check` verifies they stay intact. The
bosses still anchor only an invisible `Body` root and rig every visible part
(including `TorsoCore`) via `Group`-tagged `Motor6D` pivots so `EnemyService` updates `Body.CFrame`
while `EnemyAnimator` drives hierarchical 60 FPS limb poses (head and arms inherit `torso`
crouches/twists/recoil, and dual-blade `spinPose` rotates the whole connected body around `Body`'s
center via `pose.root` rather than spinning individual limbs in place): walk/strafe/sprint,
weapon-specific melee strikes, single-sword Paso Fantasma (`phantomStep`) multi-directional ambush
dashes
(`phantomStepPose` + neon afterimage silhouettes in `_EnemyCorpses`, 3+ hops via
`Tactics.phantomStepWaypoint` into an unavoidable parry-only finisher slash that shadows the player
and passes `canDodge = false, canBlock = false, canParry = true` to `CombatService.hurt`
(only the immunity after a revive stops it as well: [revive.md](revive.md)),
telegraphed by an overhead orange `!` on a disc + pulsing `PhantomStepParryGlint`),
dual-blade DPS tornado spin (`spinPose` + danger disc), heavy axe throw (`axeThrowWindupPose` ->
spinning `ThrownAxe` projectile; on miss embeds `DroppedEnemyAxe` on the floor and transitions
into `axeRetrieve` / `axeRetrievePose` until picked back up, hiding in-hand axe parts via
`AxeThrown`), heavy mace seismic ground slam (`slamWindupPose` + filling floor warning ring +
`slamImpact` shockwave & debris checked via `Hitbox.inEllipsoid`, staggering and stunning grounded
players via `CombatService.stun` / `StunnedUntil` + `CombatAnim.staggerPose`), pronounced ranged
gun recoil (`firePose` across rifle, plasma, 4-way diverging shotgun tracer fan, and 6-round
minigun tracer bursts), rifle/plasma charged cylindrical rail-beam (`beamChargePose` +
cylindrical laser guide that locks `0.4 s` before `beamFire`, checked via `Hitbox.inBeam`),
ranged parabolic backstep evade leaps (`evadeJumpPose`, 8 s cooldown), exploder fuse shake,
muscular grabber windup/lunge/hold (overhead orange `!` on a disc), and client death collapses at 60
FPS without Humanoids.

- **Arena (`ComplexArena*`, Studio-owned models in `Workspace.Maps`):** Gothic cathedral fortress
  rooms (`180×180` studs, floor top at `y = 0`, 5 tactical layouts) cloned by `WorldBuilder.build()`
  and swapped per room, with
  `SpawnLocation` placed from the arena's pivot (`pivot * Config.SPAWN_OFFSET`). North (`-Z`) and
  West (`-X`) are full-height Gothic cathedral hero walls (crenellated battlements, stained-glass
  lancets, crimson banners, flaming iron sconces, animated Grand Gothic North Gate `BlastDoor`
  with rising `PortcullisTooth_*` bars, 98° hinged `DoorLeft`/`DoorRight`, and `DoorGuide` client
  floor chevrons + portal beam); South (`+Z`) and East (`+X`) use low cutaway stone parapets +
  invisible containment bounds so `IsoCamera` (at `+X/+Z`) is never obstructed. Inside each layout
  sit **buttressed cathedral reliquary pillars** (SE kept short for camera sightline) plus
  **climbable chest-high stone altar cover bunkers** (`Config.ARENA_LAYOUTS`). `Arena.avoidObstacles`
  and `Arena.hitsObstacle` keep enemy movement, spawns, drops, and custom `.rbxmx` ranged
  projectiles (`assets/models/Projectile*.rbxmx`)
  respecting every pillar and bunker as real tactical cover. Every standing structure and perimeter
  prop except the cover bunkers carries a full-height invisible anti-climb collision hull paired
  with a 4-wall + ceiling containment shell. Client horizontal impulses (Dash, Estocada, Attack
  Lunge, and `Knockback`) use bounded finite `MaxForce` + per-frame `RespectCanCollide` spherecast
  wall-stops and an out-of-bounds clamp in `CombatInput/CombatMotion`.
- **Modular Gothic Prop Dressing & Destructibles (`ArenaDressing.luau`):** Every mounted combat
  arena (`ComplexArena*`) is dressed on mount (the Lobby room is Studio-owned and not dressed by
  code) from the 42
  Blender-authored `.rbxmx` models in `assets/models/GothicProps/` (`ReplicatedStorage.Models.GothicProps`):
  elevated stepped crypts with sarcophagi and wrought-iron fences, pointed arches, ruined broken
  columns, statues on Gothic pedestals, wall ossuary niches, arched bar gates, banners, hanging
  chains, ritual cross rugs, floor grates, cracked slabs, rubble mounds, candelabras/candles,
  flaming stone braziers, hinged `Loot_Chest_Complete` chests, and destructible wooden barrels,
  crates, and clay amphorae. `CombatService` invokes `ArenaDressing.tryBreakInVolume` via a
  callback injected by the Run's wiring (`src/server/places/Run.luau`) on melee swings and ability sweeps to shatter destructibles into
  their `*_Broken` + `*_Fragments` variants (`CanCollide = false`) or swing open hinged chests.

- **Test sword:** `CombatService` clones `ReplicatedStorage.Models.TestSword` on `CharacterAdded`
  and `CharacterAppearanceLoaded`, welding its `PrimaryPart` (`Grip`) to `RightHand`
  (`RightGripAttachment`) with a `WeldConstraint`, pitched forward by `Config.SWORD_GRIP_PITCH`
  (70°). That attachment's `-Z` runs *down* the forearm, so the old 25° pitch with the full-size
  blade planted the tip ~2 studs under the floor whenever the arm relaxed. The model is generated
  at `SWORD_SCALE = 0.8` (`scripts/models/weapons.luau`); measured in Studio, the tip now stays
  above the floor at rest, walking and through the combo. **`CombatAnim.blockPose` is solved
  against that pitch** — the guard holds the blade level across the chest only while the mount
  angle is unchanged, so re-solve the guard if the pitch moves.
- **Enemy drops (30% chance):** `EnemyService` invokes `DropService.maybeSpawn` on player kills
  (`heal`, `damage`, `speed` via `Config.DROP_WEIGHTS`). With the Sequía protocol `heal` gives half.
- **Periodic defense buff (50% reduction):** while `RoomState == "fighting"`, `DropService` spawns
  a `DropDefense` shield at a random inset room position every `Config.DEFENSE_SPAWN_INTERVAL`
  seconds (at most one active on the floor). Picking it up sets `DefenseBuffUntil` for
  `Config.BUFF_DEFENSE_DURATION` seconds, halving incoming damage from every source (including
  grabber drain) and stacking with Block.
- **Block and Parry:** holding Block fires the contracted `Block(true)` / `Block(false)` remote.
  `CombatService.block` sets `Blocking = true` and opens `ParryUntil = now + Config.PARRY_WINDOW` (plus the player's `parryWindow`),
  slowing `WalkSpeed` via `Defense.walkSpeed`; releasing starts `Config.BLOCK_COOLDOWN`.
  `CombatService.hurt` returns `(hitLanded, outcome)` via `Defense.resolveHit`:
  - `parry` deals 0 damage, triggers `playerParry` SFX + `parry` animation, staggers melee
    attackers (`Config.PARRY_STUN_SECONDS`), and **reflects parriable ranged projectiles** back at
    the shooter (or nearest living enemy) at `Config.PARRY_PROJECTILE_SPEED_MULTIPLIER` speed for
    `Config.PARRY_PROJECTILE_DAMAGE` damage. Minigun tracers (`EnemyRangedMinigun`, `canParry =
    false`) cannot be parried — holding Block reduces their damage by 70%, while Dash, Jump, and
    arena cover avoid them cleanly.
  - `block` reduces damage by `Config.BLOCK_DAMAGE_REDUCTION` (70%), stacks with the 50% defense
    buff, and plays `playerBlock`.
- **Visuals and HUD:** `DropVisuals` bobs/spins pickups on `RenderStepped`, `PlayerAnimator`
  renders the continuous `blockPose` whenever `Blocking == true` (plus the one-shot `parry` sweep),
  and `CombatHud` draws each running buff as a chip under the health: its emblem, its seconds and a border
  that empties.

## Effect primitives

`client/core/Vfx` is what both `combat/Effects` and `enemies/EnemyAnimator` draw rings, sparks,
light, and inert parts with:

- **`Vfx.ring`** — a smooth floor ring expanding over its life: four Beams, one per quarter, curved
  into a circle with Bezier handles (`0.5523 × r`). It replaces the loops of 12–14 ellipsoid parts
  that every shockwave, roar, splash and explosion used, which read as a jagged polygon from the
  isometric camera however many segments they had. One `Heartbeat` connection drives every live
  ring and flash and disconnects when none are left. A wide faint halo ring under the core is on by
  default.
- **`Vfx.circle`** — the same ring, persistent and driven by the caller (the toxic pool's edge).
- **`Vfx.burst`** — a one-shot `ParticleEmitter:Emit`, optionally coned along a direction.
- **`Vfx.flash`** — a `PointLight` that decays over a fraction of a second, so an effect lights the
  floor and whoever stands in it. Every hit flashes, so at most `Config.VFX_MAX_LIVE_FLASHES` (8) are
  alive at once; past that a new flash re-arms the nearest live one (measured: 30 requested at once,
  8 lights, 0 left 1.2 s later).
- **Every count and every flash goes through `VfxBudget`**, which draws fewer with lighter effects
  ([controls.md](controls.md#sound-and-picture)). A new `:Emit(` asks `VfxBudget.count`; a telegraph never does.
- **`Vfx.pillar` / `Vfx.lightning` / `Vfx.tether` / `Vfx.debris`** — vertical energy columns,
  re-seeded branching electric arcs, curved `Beam` tethers (with optional scrolling `VfxTextures`
  keys such as `"beamEnergy"` or `"chainLinks"`), and gravity-stepped tumbling debris chunks, all
  stepped by the same single shared `Heartbeat` loop.
- **`Vfx/PartBatch`** — a fixed group of parts redrawn every frame. It writes only the sizes, colours and
  transparencies that changed and moves every part with one `BulkMoveTo`, which costs less than half of a `CFrame` write
  per part.
- **Part and line helpers** (`part`, `smoothPart`, `spawnTweenedPart`, `getModelTemplate`, `flatUnit`,
  `positionSegment`, `silhouette`, `destroyPartList`, `ease`, `resolveTexture`, `resolveTextureUri`) —
  typed anchored, collision-free, query-free neon/smooth parts, bone-preserving skinned silhouettes,
  diagnostic-reporting `.rbxmx` prefab lookup, shared easing curves, and texture resolution shared
  by the pooled players below.

### Layered greyscale textured VFX pipeline

High-impact telegraphs, blade slashes, hit/parry flares, and arcane beams run through four pooled
client players backed by greyscale+alpha `.png` assets (`assets/vfx-*.png`) and Lune-generated
`.rbxmx` prefabs (`scripts/generate-vfx-prefabs.luau` -> `ReplicatedStorage.Models.Vfx*`):

- **`shared/core/VfxTextures` + `server/core/VfxAssetResolver` + `shared/core/Config/Vfx`**:
  every greyscale texture is registered in `VfxTextures`, resolved on the server into full-res
  `rbxassetid://` URIs stamped onto `ReplicatedStorage` via `Attr.vfxImage(key)`, and tinted /
  timed strictly from presets in `Config/Vfx.luau`.
- **`client/core/GroundAoE`** (`VfxGroundAoE.rbxmx`): 5-layer pooled ground AoE (soft under-glow,
  scrolling `Texture` fill clipped by circular mask, optional per-preset rotating seal via
  `runeTextureKey` / `useTelegraphRune` / `useActiveRune`, radial-fill telegraph, shockwave + 4×4
  smoke/dust flipbook + flat `VelocityPerpendicular` splatter) driving Artillero organic acid pools,
  Mace seismic slams, Voltaico's electric arc crown, Preacher relic seals,
  Gargoyle dives, Inquisitor shadow vortices, Necromancer summoning rituals, and Santuario rose-window
  heal zones, and Sello de Escarcha. When a custom seal PNG has not been uploaded to `AssetIds.json` yet (local Studio runs
  before `staging` runs `make sync-assets`), `client/core/GroundSigilFallback` draws a matching
  rotating procedural vector seal inside the pooled `SurfaceGui` and steps aside automatically once
  the uploaded texture resolves.
- **`client/core/SlashVfx`** (`VfxSlashArc.rbxmx`): 3-layer pooled crescent / spiral cyclone arcs
  driving light combos (`light1`/`light2`/`finisher`), heavy cleaves (`defaultHeavy`), and
  `Torbellino` (`playFollow` with `spinWhirlwind`), and Guadaña de Peste. The crescent
  textures are drawn at the plane's left, and `SlashVfx` turns them: a sweep of 0 is straight ahead.
- **`client/core/ImpactVfx`** (`VfxImpactFlash.rbxmx`): pooled camera-facing cross-flare + shock
  ring + sparks + 4×4 smoke driving hit sparks (`hitLight`/`hitMedium`/`hitHeavy`/`hitArmored`),
  parry deflects (`parryDeflect`), exploder cores, beam muzzles, chain snaps, and shadow poofs.
- **`client/core/BeamVfx`** (`VfxBeamLance.rbxmx`): pooled 3-layer scrolling `Beam` lance driving
  Mago de Vitral's `arcaneLance` and Lanza de Luz.
- **`client/features/combat/Effects/BarrierVfx` + `BulwarkVfx`** (`VfxProtectBarrier.rbxmx`, `VfxBulwarkArmor.rbxmx`):
  defensive ability prefabs cloned per cast — Barrera wraps each living player in a translucent
  cathedral stained-glass cut icosahedron (`PROTECT_BARRIER_RADIUS = 6.2`, 25 dark wrought-iron
  lead edges + 15 dual-layer specular `SmoothPlastic` and `ForceField` facets driven by real-time
  camera Fresnel, a traveling crystalline light sweep, a sealed floor disc/ring, interior crystal
  motes, and progressive facet shattering as `ProtectShieldHP` drops from hits), while Coraza wraps
  the caster's full body (every limb without altering shoulder silhouette) in a translucent
  tempered-bronze `ForceField` second skin with an occluded bronze `Highlight` rim and slow rising
  embers tuned by `Config.VFX_BULWARK_ARMOR`.

Particle textures are Roblox's built-in `rbxasset://textures/particles/*` (sparkles, fire, smoke):
they ship with every client, so nothing is uploaded and nothing is universe-scoped. Everything is
parented to `workspace.Terrain` attachments and removed when it ends — checked in Studio after a
wave of shots, explosions and pools: 0 attachments and 0 beams left behind.

## Being hurt

`CombatDefense.hurt` is the one way anything hurts a player, and every caller passes `origin`, where the
hit came from: the attacker, or the centre of the blast, ring or pool. When damage lands it sends
`CombatVfx "hurt"` to that player only, with the share of maximum health lost and the origin.

`client/features/combat/ui/HurtOverlay` turns it into red edges, strongest on the side of the hit, and an
arc round the character towards it. `stores/HurtStore` holds the rule (which side, how strong, what
merges into one arc) and its `selfTest`; the numbers are `Config.HURT_*`. A new attack that leaves
`origin` out lights every edge and points nowhere.

## Module layout

The large combat and enemy modules are **folder modules**: a folder whose `init.luau` is the
ModuleScript, with its parts beside it as children. Rojo turns `EnemyService/init.luau` into a
ModuleScript named `EnemyService`, so every `require` of it reads exactly as it would for a single
file and no caller knows the parts exist. Nothing outside a folder requires one
of its parts; a part reaches a sibling through `script.Parent.<Name>`.

**A part never requires `init`.** `init` requires every part while it loads, so a part requiring
it back is a cycle. Where a part needs the public API, it goes through the context
(`EnemyService`'s parts call `ctx.api.damage`, `ctx.api.count`, …), late-bound the same way the
public function would be.

**One context table, created once and only ever cleared.** `EnemyService`, `CombatService`,
`CombatInput` and `EnemyAnimator` each build a single table of the state more than one part
touches (`Types.Context`, or `CombatInput/Context`) at require time and hand it to every part's
`init` before anything can step a frame. The tables in it are never replaced —
a reset is `table.clear` — so a part caches the table it needs in a module local inside `init`,
and its hot loop reads that local rather than indexing the context per enemy per frame. Replace one
of those tables instead of clearing it and every part that cached the old one goes on stepping a
list nobody writes to any more, with no error. What does change after require — the dependencies
`start` hands in, `folder`, `worldRef`, `maxEnemyRadius`, the debug AI mode — is read through `ctx`
at call time, never cached. State only one part uses stays a local in that part.

`Effects` and `EnemyAnimator` draw with `client/core/Vfx` (above). Their cosmetic numbers
(colours, sizes, fade times) are named constants at the top of the part that draws them rather than
in `Config`, because no gameplay rule depends on them.

### EnemyService

`init` is the public API, the Heartbeat `step` and the board (`enemies`, `projectiles`,
`hazardZones`, `shockRings`, the spatial grid and the per-player stagger clocks). Beside it:

| Part | Owns |
|---|---|
| `Spawn` | Choosing the weapon variant, resolving the spec once, cloning the model, and the enemy record every other part steps. |
| `Motion` | The per-state steppers (hitstun recoil, Paso Fantasma dashes, leaps, charges, beam and sweep aim, gravity well), `Tactics` steering, crowd separation, prowling. The hot path — one call per living enemy per frame — so everything it reads repeatedly is a local. |
| `Actions` | `onPhaseChanged` (telegraph, alert icon, windup SFX, HUD warnings) and the `HANDLERS` table keyed by `Brain.Intent.action`. A handler returning `true` ends that enemy's step. |
| `BossActions` | What each boss primes when a windup starts, and its action handlers. `Actions` merges them into its own table and asserts no action is handled twice. |
| `Projectiles` | Every shot, orb and blade, parry reflection, and the thrown axe's flight. |
| `Axe` | The throw, the axe embedded in the floor, the retrieve. |
| `Hazards` | Boss shock rings, mortar zones, the Voltaico contact aura, and the heavy stun hits slams and smashes share. |
| `Grab` | Catching, holding and releasing a player. |
| `Boss` | The boss bar on `workspace.World` and `tryTriggerPhaseShift`. |
| `Elite` | An elite's armour state, bar and aura, applying `shared/features/enemies/Elites` on hit, stun and step. |
| `Finisher` | Golpe de Gracia eligibility, published as `Finishable`. |
| `Conditions` | Timed movement slows, the slow of the floor zone an enemy stands in (`holdSlow`), how the two combine (`moveFactor`: the deeper one, each with its own end), and poison, with the poison tick. |
| `Debug` | The admin hooks `DebugService` calls. |
| `Common` | Moving an enemy, keeping it in the room, phase replication, the telegraph highlight, clearing the fields an interrupt leaves behind. A leaf: it requires no other part. |

`step` reuses one scratch `StepContext` for every enemy so a Heartbeat allocates no table per
enemy. That is only safe because `stepEnemy` is synchronous: a `task.delay` callback must never
capture it, or it fires reading whichever enemy was stepped last. Numbers that must agree with
gameplay but belong to no single attack template (boss stun resistance, blocked-stun share, reach
scale, squad-AI jitter, the boss moves' ring and pull tunables) are in `Config/Enemies.luau`.

### CombatService

`init` is the character lifecycle (spawn, weapon, reset, upgrades, drops), the melee remotes
(`Attack`, `HeavyCharge`, `HeavyAttack`, `Dash`) and the combat Heartbeat. Its context holds the
`start` dependencies (`enemies`, `isPaused`, `onLethalDamage`, always read through the table), the
per-player `heavyCharges`, `overDriveTokens` and `dashStates`, and the live `activeHitboxes`,
`boomerangs`, `healZones` and `frostSeals` lists.

| Part | Owns |
|---|---|
| `CombatModifiers` | Reading the run-upgrade attributes. Stateless; each read hands the raw value to the pure rule in `shared/features/combat/CombatModifiers`, which is what `make test` asserts. Also `ownedAbilityLevel`, the ability damage and cooldown scaling, and the drop-buff damage reduction. |
| `CombatCommon` | The server clock, the living root, teammate broadcasts, `isStunned`, `refreshWalkSpeed`, and cancelling a heavy charge or an Over Drive channel. |
| `CombatHits` | `hitEnemy` — every player hit goes through it, so the upgrade multiplier and crit roll always apply — the lingering melee hitboxes, and the one-shot `applyAreaHit` the abilities use. |
| `CombatDefense` | `hurt`, the grab gate and lock, `stun`, the HUD warnings, and the `Block` remote. |
| `CombatAbilities` | The shared cast gate (`tryBeginAbilityCast`), Spin, Stinger, Over Drive, `UseAbility` and its `ABILITY_HANDLERS`, and the boomerang and heal-zone steps. |
| `CombatDebug` | The admin hooks and the combat log the Dev Panel reads. |

The public names (`CombatService.hurt`, `.stun`, `.block`, `.useAbility`, the debug hooks, …) are
assigned on `init` from the parts, so callers and the Run's wiring never name a part. Each
Heartbeat steps the hitboxes, then the boomerangs, then the heal zones.

Damage, kills and parries also count towards the titles at the end of the run ([run.md](run.md#titles)),
through callbacks the Run's wiring injects.

### CombatInput

`init` is the public API (`beginAttack`, `dash`, `castSlot`, `beginKnockback`, …) and owns one
`Context` (`CombatInput/Context.luau`) handed to every part. Unlike the server contexts this one is
mostly scalars — predicted ready times, the action in flight, the lock — and the parts read and
write its fields directly. It exists for the generation tokens (`lungeToken`, `stepToken`,
`dashToken`, `startupToken`, `chargeToken`): a dash, block, knockback or stun cancels in-flight
motion by bumping one, and the single-velocity-owner rule on `HumanoidRootPart` only holds while
every part bumps and compares the *same* counter. A copy in one file would let a dash cancel a lunge
another file still thinks is live.

| Part | Owns |
|---|---|
| `Status` | The gate checks (stunned, downed, input gated), the combat phase, and the WalkSpeed / AutoRotate / JumpPower that phase allows (`syncMovementPolicy`). |
| `TargetLock` | Reading the living enemy bodies; the lock rule itself is the pure, self-tested `shared/features/combat/Targeting`. |
| `CombatMotion` | Every velocity on the root: the lunge, the cleave step, the dash's bounded `LinearVelocity`, and the per-Heartbeat wall guard and arena clamp. |
| `ActionState` | The action in flight and its cancel window, the input buffer, interrupts, and the server's `CombatVfx` confirmations. |
| `MeleeInput`, `DefensiveInput`, `AbilityInput` | The predicted actions: combo and Heavy Attack; dash and guard; slot selection and every ability cast. |
| `CombatFrame` | The per-frame `RenderStepped` loop. |
| `InputBindings` | The `ContextActionService` bindings, the attribute listeners that interrupt combat on a grab, stun or downing, and Double Jump. |

**`CombatFrame`'s step order is its behaviour.** A buffered move fires *before* the finished action
expires, so a combo never leaks a frame of locomotion between hits; then the lock is kept or
broken, the recovery move-cancel is resolved, and only then is the movement policy written.
Reordering those calls changes what the player feels with nothing failing.

### Effects

`init` is the public surface — each `Effects.*` function is assigned from a part — and owns the
`CombatVfx` listener that draws teammates' Stinger and heavy cleave, every Over Drive charge and
wave, and the drafted abilities' broadcasts. Each effect family is a part that owns its own state:

| Part | Owns |
|---|---|
| `ComboVfx` | The swing crescent, the windup, the hit spark. |
| `MovementVfx` | Dash afterimages and wind ribbon, the double jump's air ring. |
| `HeavyVfx` | The charge aura and the crescent cleave. Holds the one charge in flight, so starting a charge always ends the last. |
| `LockIndicator` | The ground lock ring, called every frame by `CombatFrame`; built once and then only moved. |
| `OriginalAbilityVfx` | Torbellino, Estocada, and Corte Final's channel and waves. |
| `AbilityVfx` | Rugido, Vórtice, Santuario (including `clearHealZones`), Repulsión, and local cast pose/SFX. |
| `LightLanceVfx`, `FrostSealVfx`, `PlagueScytheVfx` | The ability each is named after. |
| `BulwarkVfx` | Coraza's tempered-bronze second skin (`VfxBulwarkArmor.rbxmx`) and active rig tracking. |
| `BarrierVfx` | Barrera's stained-glass icosahedron dome (`VfxProtectBarrier.rbxmx`), Fresnel shimmer, facet shattering, hit ripples, and break shards. |
| `Common` | `rootOfPlayer` and `spawnCharacterEcho`, the two stateless helpers more than one family needs. |

### EnemyAnimator

`init` owns the state — the rigs, toxic pools, in-flight ballistics, death clones and the
`_EnemyCorpses` folder — and the frame. Its context carries those tables plus the rig-part helpers
(`makeVfxPart`, `ensureRigPart`, `clearRigPart`, `clearRigPartList`); each part copies what it
uses into module locals in its `init`, so per-frame code never looks a table up per enemy.

| Part | Owns |
|---|---|
| `RigPose` | Finding `Group`-tagged joints and skinned `Bone`s, resolving and applying Motor6D and Gothic skinned-rig poses (`GothicRig`). Stateless. |
| `EnemyTelegraphs` | The per-frame attack telegraphs: beam aim and orb (anchored to Gothic barrel muzzles), slam zone, spin trails, the bosses' guides. |
| `VoltaicCage` | The lightning cage around a surging Voltaico, redrawn every frame through `Vfx/PartBatch`. |
| `EnemyMarkers` | The interface over the head: the alert, the target mark, and the colours of the health and armour bars, which the server builds and moves. [Design](../ui-mockups/design/world-markers.html). |
| `EnemyOverlays` | The per-frame stun halo, Golpe de Gracia glow, in-hand axe hiding, parry glint, and the Paso Fantasma ribbons and afterimages. |
| `EnemyVfx` | One-shot enemy effects spawned by server `EnemyAnim` events, plus `stepBallistics` for in-flight debris. |
| `EnemyBossVfx` | One-shot boss effects for Oh, My, Gon, and OhMyGon (cone smash, nova, phase shift, blade flare, gravity burst, shock rings). |
| `EnemyExpandedVfx` | Dispatch table of one-shot effects for Frost Knight, Necromancer, Plague Alchemist, upgraded mechanics, and enemy combo synergies. |
| `EnemyDeaths` | Client-side death clone spawning (`spawn`) and per-frame collapse stepping (`step`) for both Motor6D and Gothic skinned rigs. |
| `EnemyShadows` | Whether enemies and death clones cast shadows, a player's setting ([controls.md](controls.md#sound-and-picture)). |
| `ToxicPools` | Pooled layered `GroundAoE` prefabs over every server hazard zone. |

Each `RenderStepped` steps every rig — `RigPose.resolveTargetPose`, then the telegraph and overlay
updaters, then blend and `applyPose`, then the Paso Fantasma trails, which must run *after* the
pose so an afterimage captures this frame's limbs — and then the pools, the ballistics and the
death clones.

**What keeps a crowd cheap** (measured in RP-16 of `plans/roadmap.md`):

- **Every skinned enemy, afterimage and death clone goes through `client/core/MeshBatch.isolate`.** The engine merges
  skinned meshes into shared batches and rebuilds a whole batch when one member appears, disappears, fades or gains a
  `Highlight`: about 10 ms of a frame with 64 enemies. An inert, client-only `Humanoid` gives a model a batch of
  its own. A new effect that clones a skinned enemy must do the same.
- **A skinned enemy outside the view does not pose its bones** (`POSE_VIEW_MARGIN` in `init` keeps a margin around the
  screen), unless it is drawing a trail or afterimages, which copy its limbs. Its telegraphs and overlays always run,
  because those can reach into view.
- **Per-frame code reads `rig.attrs`, not `GetAttribute`.** `init` keeps that copy current from `AttributeChanged`.

**Every per-rig effect must be listed in `RIG_SINGLE_VFX_FIELDS` or `RIG_LIST_VFX_FIELDS`** in
`init`, which is what `detachEnemy` clears. Effect parts live in `_EnemyCorpses`, never under the
enemy model (target-locking walks `World.Enemies` and must never latch onto one), so the enemy's
own destruction does not take them with it: a field missing from those lists outlives its enemy.
The few instances that must ride on the rig — the alert billboard, Voltaico's point light, the
Paso Fantasma ribbons and their attachments — are parented to its own parts, and are listed too.

### Brain

`shared/features/enemies/Brain` is the module the server requires. It re-exports the state
machine's types and assigns its functions from the `Brain*` siblings, none of which requires
`Brain` back.

| Part | Owns |
|---|---|
| `BrainState` | The `State` / `Intent` types and the constructors every transition builds with. |
| `BrainMachine` | `step`, the per-frame dispatch. Resolves the locks itself (hitstun, holding, spent, axe retrieve, boss phase shift, recovery), hands a running attack to `BrainAttacks.advance` and an idle enemy to `BrainAttacks.choose`. |
| `BrainAttacks` | One attack's lifecycle — windup → active → finisher → recover from its `ResolvedAttack` fields — and choosing the next attack from chase. Names no specific enemy. |
| `BrainBossPhases` | Entering and leaving the `bossPhaseShift` lock. |
| `BrainHooks` | Transitions that need a world event `EnemyService` observes: a grab connecting, a rush hitting a wall, an axe picked up. |
| `BrainHitstun` | What a player hit does to the State. |
| `BrainMechanics` | Blast reach, wander steering, daze slowdown, grab-escape progress. |
| `BrainFixtures` | The specs more than one selfTest needs, defined once. Test-only. |

`Brain`, `BrainMachine`, `BrainHitstun` and `BrainMechanics` each carry a `selfTest` for their
own concern; `BrainMachine`'s walks every archetype through a full attack cycle against real
`EnemySpecs`. `BrainState`, `BrainAttacks`, `BrainBossPhases` and `BrainHooks` have none of their
own and are exercised through those.

### CombatHud

The HUD's root component calls the hooks, and the zones take props. The rule, its one exception and how
to add a zone or a buff are in [ui-architecture.md](ui-architecture.md#a-screen-with-zones-combathud).

## What is not verified offline

`make test` covers `Abilities`, `CombatAnim`, `CombatAudio`, `CombatModifiers`, `CombatState`, `Defense`, `DropBuffs`, `Drops`, `Melee`, `Targeting`, `Brain` (with `BrainMachine`, `BrainHitstun` and `BrainMechanics`), `DifficultyScaling`, `EnemyAnim`, `EnemySpecs`, `Facing`, `GothicRig`, `Hitbox`, `SpatialGrid`, `Tactics`, `Waves`, and in `core/` `Arena` and `Difficulty`. Everything that needs a DataModel — the camera,
the dash's feel, the touch buttons' placement, enemies moving, 3D audio playback and volume balance, animation silhouettes and feel, sword grip alignment, drop pickup feel, the HUD — only shows up in Studio.
The touch buttons in particular sit where `ContextActionService` puts them by default; check them
with phone emulation before relying on them.

## Gothic skinned rigs

Every non-boss enemy is one skinned `MeshPart` (12 to 15 `Bone`s) welded to an anchored invisible
`Body` by a `Joint_<mesh>` `Motor6D`. The model carries two attributes: `SkinnedRig` (which
`GothicRig` profile drives it) and `BoneScale` (how much the `MeshPart` was resized after import —
`1.3` for `EnemyMelee`, `1` for every other rig, which were authored at game scale).

| Model | `SkinnedRig` | Build script | Phases with a clip of their own |
|---|---|---|---|
| `EnemyMelee` | `GothicSentinel` | `build_gothic_sentinel_detailed_anim.py` | `windup`, `phantomStep` |
| `EnemyMeleeMace` | `GothicMace` | `build_gothic_mace.py` | `windup`, `slamWindup` |
| `EnemyMeleeDual` | `GothicDual` | `build_gothic_dual.py` | `windup`, `spin` |
| `EnemyMeleeAxe` | `GothicAxe` | `build_gothic_axe.py` | `windup`, `axeThrowWindup`, `axeRetrieve` (sprint) |
| `EnemyRanged` | `GothicRifle` | `build_gothic_rifle.py` | `beamCharge`, `evade`, recoil |
| `EnemyRangedShotgun` | `GothicShotgun` | `build_gothic_shotgun.py` | `evade`, recoil |
| `EnemyRangedCarbine` | `GothicCannon` | `build_gothic_cannon.py` | `beamCharge`, `evade`, recoil |
| `EnemyRangedMinigun` | `GothicMinigun` | `build_gothic_minigun.py` | `evade`, recoil (0.7 s burst buzz) |
| `EnemyExploder` | `GothicDetonante` | `build_gothic_detonante.py` | `fuse` |
| `EnemyGrabber` | `GothicColoso` | `build_gothic_coloso.py` | `windup`, `lunge`, `holding`, `rushWindup`, `rush` |
| `EnemyArea` | `GothicArtillero` | `build_gothic_artillero.py` | `areaWindup`, `recover` (launch recoil) |
| `EnemyContact` | `GothicVoltaico` | `build_gothic_voltaico.py` | `contactWindup`, `contactActive` |

Every rig also has idle, walk, hitstun (plus the stun sway) and death. The Cazadores' recoil is not a
phase — they fire inline while walking — so `GothicRig` plays a profile's `fire` slice for
`fireSeconds` after each `fire`/`beamFire` event (`State.fireElapsed`, from `rig.fireStartedAt`). `EnemyAnimator` writes `Bone.Transform` every frame as
`restRot:Inverse() * delta * restRot`, where `delta` is the bone's own pose delta in mesh axes about
its head and `restRot` is walked from the static `Bone.CFrame` chain.

#### Where a Cazador's shot leaves from

The server never animates bones, so it cannot read the barrel off the skeleton. Each Cazador profile
instead carries `muzzle` (the barrel tip at the aim key the fire slice starts from) and, for the rifle
and cannon, `beamMuzzle` (the rail-beam brace), both in the body Part's space, and
`GothicRig.muzzleWorld(profile, body.CFrame, beam)` resolves them:

- **Shots** spawn at the muzzle — after `fire` turns the body to the target — and sink onto
  `Config.PROJECTILE_HEIGHT` by the target's distance (spread over at least
  `Config.PROJECTILE_MUZZLE_DROP_MIN_REACH`, 1.5 studs), then fly level (`Projectile.laneY`). So a
  shot is hit, blocked and jumped exactly where it was when it spawned on the lane, at any range;
  only the first stretch moves. (At a 6-stud minimum a player a few studs from the barrel met the
  shot still at ~3.5 and could not jump it.)
  That first stretch is not skipped: on its first step the shot sweeps the lane from the body to
  the barrel (`Projectile.pointBlankFrom`, samples half a hit radius apart, stopped by cover), so a
  player pressed against the Cazador's flank is hit as before. Without it, spawning 2.5–3.6 studs
  ahead spared them; in Studio a player pinned 2.5 studs to the side took 7 of 7 shots with it.
- **The rail-beam** still *hits* along the old band from the body (`Y = 2.4`): starting the hit at the
  muzzle would spare anyone hugging the Cazador. Only the blast (`beamFire`) and the charge guide and
  orb are drawn from the barrel.
- Part-built rigs and bosses have no profile muzzle and keep the old lane spawn.

The numbers come from the `.blend`, not from a guess:
`blender/animations/probe_gothic_muzzle.py` prints both for a rig, and they must be re-run after
rebuilding a Cazador. Measured in Studio against the animated barrel (FK through the
`Bone.CFrame * Bone.Transform` chain), the profile muzzle lands within 0.2–0.7 studs of it across
the recoil. When checking that by hand: a Bone's `WorldCFrame` already includes its animation, so
it cannot stand in for the rest pose.

**The clips are generated, not hand-ported.** `blender/animations/export_gothic_clips.py` reads the
evaluated pose of each action in the `*_Detailed.blend` (every 2 frames plus every authored key, with
extra samples wherever a bone turns more than 22° between two, so fast breakdown arcs, Bezier ease-in/out curves,
and the dual spin stay silky smooth in-game) and writes `shared/features/enemies/gothic/<Rig>Clips.luau`. The four
All 20 non-boss Gothic rigs' fluid overlapping-action clips can be rebuilt directly onto their existing `.blend` armatures without
modifying meshes via `blender --background --python blender/animations/reanimate_centinelas.py`, `reanimate_cazadores.py`, `reanimate_pesados.py`, `reanimate_agiles.py`, and `reanimate_apoyo.py`. The previous hand port read
the authoring tables as if they were in character space; for down-pointing bones that flipped the
roll, which put the Sentinel's arms up to 92° off what Blender shows. To change an animation, edit
the build script, rebuild the `.blend`, and re-run the exporter:

```
blender --background blender/animations/EnemyGothicMace_Detailed.blend --python blender/animations/export_gothic_clips.py -- Mace src/shared/features/enemies/gothic/MaceClips.luau
```

Axis map (glTF import, mesh faces `-Z`): Blender `(x, y, z)` → Roblox `(-x, z, y)`.

#### Weapon clearance

The Maza, Hacha and Doble hoja carried their weapons hanging inside the thigh in idle, walk and
hitstun. `blender/animations/probe_weapon_clearance.py` counts, frame by frame, the weapon triangles
that intersect the legs and torso; `gothic_rig_lib.carry_clearance` adds an offset to every key of
the carry clips *and* to every key that is the rig's `guard` pose in any other clip, so attacks
still start and end where the idle stands. Average cutting triangles per frame, before → after:

| Rig | Offset | Before | After |
|---|---|---|---|
| Maza | `UpperArm_R` roll +20°, `Mace` pitch −10° | 36 | ~2 |
| Hacha | `UpperArm_R` roll +20° | 18 | ~1 |
| Doble hoja | `UpperArm_R` +20°, `UpperArm_L` −20° | 32 | ~4 |

The Espada already carries its blade forward (0 cuts). Each offset is a single number in its build
script if a weapon should sit further out.

**The Maza and Doble hoja `.blend` files do not match their build scripts.** Rebuilding the Maza
gives a mesh with 56 fewer weapon vertices and a skeleton 0.39 studs lower than the one in the game;
rebuilding the Doble hoja gives a `Tornado_Spin` up to 22° off the shipped one. Their new clips were
therefore taken from a rebuild with only the intended bones changed (verified clip by clip: only
the arms and the mace differ, by the offset), and the shipped `Tornado_Spin` was kept. The local
`.blend` files were left as they were. Until the scripts are reconciled with those models, rebuild
either rig only knowing that.

**Palette.** `gothic_rig_lib` bakes one 4×4 colour grid per model. The 12 shared colours always
keep their cells, and `reset_scene(ACCENTS)` adds up to four per-model accents (rust orange, violet,
toxic green, electric blue, cobalt...), so a model with no accents exports exactly what it did before.

**Bone conventions in the build scripts.** Arm and leg bones point down, so `-pitch` swings them
forward and the left arm opens outward on `-roll` (the right on `+roll`); up bones lean forward on
`+pitch`. Get a pose wrong and Blender shows it wrong too — the dual spin's arms stayed closed for
exactly that reason. When a pose has to hit a direction, solve it on the rig rather than guessing
Euler values.

**Two-handed guns (`gothic_ranged_kit.py`).** A Cazador's gun is modelled in *held* space and carried
back to rest on `Forearm_R` (`bone_hold_frame` + `attach_held_prop`). These rigs' arms are too short
for the left hand to reach a gun at the right hip, so the trigger arm is twisted 60° to bring the gun
in front of the chest. With that twist, forearm pitch no longer maps simply onto barrel angle, so each
key states the barrel elevation it wants and `level_gun` sweeps the forearm until the posed rig
delivers it (within 0.6°); `grip_left_hand` then puts the left hand on the foregrip by analytic
two-bone IK in every key (0 miss). Run a build with `-- --probe` to print both numbers without
rendering.

**Importing a rig.** Export the `*_Roblox.glb`, import it into Studio, and assemble the model from
the kind's existing model: keep its `Body` (size and collision belong to the kind), delete every
other part and every `Motor6D`, and add the imported mesh. Place it so the `Root` bone sits over
`Body` in X/Z and the soles touch `Body.Y - size.Y / 2`, where `size` is
`Config.ENEMY_KINDS[kind].size` (the server spawns `Body` at that half-height): the mesh's `C0` is
`(-root.X, -size.Y / 2 + mesh.Size.Y / 2, -root.Z)` when the bounding box bottoms out at the soles.
Build the `Motor6D` with the mesh not yet jointed (setting a jointed part's `CFrame` moves the whole
assembly, `Body` included), set `SkinnedRig`/`BoneScale`, then save the place and serialise the model
into `assets/models/` with Lune. **Then delete the imported `Workspace.Scene`** and save again: the
importer leaves it unanchored with collisions on, so on Play it drops onto the lobby floor as a
lifeless enemy body that nothing owns or cleans up, and it stays there through the run (Rojo does
not manage `Workspace`, so only the place file carries it). The mace and axe meshes sit 0.71 and 0.28 studs lower than their
bounding box because the weapon hangs below the boots in the rest pose; every later rig was checked
to bottom out at the soles.

**The thrown axe.** The axe is part of the one skinned mesh, so it cannot be hidden by
transparency. The `GothicAxe` profile declares `stow = { attribute = "AxeThrown", bone = "Axe" }`,
and while that attribute is set the animator parks the `Axe` bone `GothicRig.STOW_OFFSET` (400 studs)
under the floor. Every axe vertex is weighted to that bone alone, so it moves rigidly and nothing
stretches. (`blender/animations/export_gothic_axe_split.py` can instead export the axe as its own
`AxeWeapon` mesh, which the old `Axe*` transparency rule would hide.)

### Expanded specialist mechanics, weakpoints, and debuffs

- **Player debuffs (`shared/features/combat/Defense.luau` + `CombatService`):** `Defense.resolveHit`
  handles Armor Shred (`ArmorShredUntil`/`ArmorShredFactor`) and Mace `Rompeguardias`
  (`guardBreakMultiplier = 2.0`), while `Defense.walkSpeed` and `Defense.attackSpeedMultiplier`
  compute stacking **Escarcha** (`FrostStacks`/`FrostUntil`, slowing both movement and attack
  cadence) and Jailer **Grillete de Lastre** (`SlowUntil`/`SlowFactor`). All timed debuffs surface
  as chips in `CombatHud/Buffs.luau` (`FrostDebuff`, `SlowDebuff`, `ArmorShredDebuff`,
  `IceSlipDebuff`, `SmokeBlindDebuff`).
- **Expanded server mechanics (`EnemyService/ExpandedActions.luau`):** owns **Caballero de la
  Ventisca** (`frostBreath`, solid `IceWallSegment` walls that block movement & projectiles,
  reactive `frostNova` on its own clock, `frostNovaReadyAt`, because flinches push back the Brain's,
  `-35%` front DR, and shatterable back reliquary weakpoint), **Nigromante del
  Osario** (`necroSummon` raising `skeleton`, homing `necroBolt`, `boneLink` floating bone shield,
  `spectralStep` smoke warp), **Alquimista de la Peste** (`miasmaSpray`, 3-vial corrosive
  `areaMortar`, `sporeCloud`, and back-flask instant chain-reaction explosion), and upgraded
  behaviors on Jailer, Gargoyle, Inquisitor (`SmokeDecoy`), Preacher, Contact, Colossus, Hound,
  Exploder, Dual, Axe, Mace, Rifle, Shotgun, and Minigun.
- **Client visuals (`EnemyAnimator/EnemyExpandedVfx.luau` + `EnemyOverlays.luau`):** renders all
  new VFX via pooled `client/core/Vfx`, `GroundAoE`, and `ImpactVfx` primitives and displays enemy
  status overlays for `BoneShield`, `Petrified`, `ReliquaryBroken`, `Overheating`, and
  `SmokeCloaked`.
- **Blender rigs & clips:** `blender/animations/build_gothic_{frost_knight,necromancer,skeleton,artillero}.py`
  author the 4 Blender models (`*_Roblox.glb`) and export `src/shared/features/enemies/gothic/{FrostKnight,Necromancer,Skeleton,Artillero}Clips.luau`,
  registered in `GothicRig.luau`.
