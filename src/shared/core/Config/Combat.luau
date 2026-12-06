-- The player's kit: how fast they move, how the combo and the dash behave, the spin attack.
-- These are the numbers that decide whether the game feels "de alta velocidad" (plans/gdd/
-- loop.md), so they are the first thing to tune and they are all starting guesses.
local Config = {}

Config.PLAYER_MAX_HEALTH = 100
-- Short: in the slice a death resets the room, and waiting to try again is not the game.
Config.RESPAWN_SECONDS = 3
-- Roblox's default is 16. Movement is half of what makes the game fast, so it starts well above.
Config.MOVE_SPEED = 28
Config.JUMP_POWER = 55

-- The combo. Each press is one hit; a press inside COMBO_WINDOW of the last one continues the
-- chain, anything later starts it again. The last hit is the heavy one, so finishing a combo is
-- worth more than mashing the first hit. Every attack and ability has an active phase followed by
-- a recovery tail (see Config/Animations.luau `cancelAt`) that any other attack or ability can
-- cancel into, giving DMC-style deliberate rhythm and cancel chains.
Config.COMBO_HITS = 3
Config.COMBO_DAMAGE = { 10, 10, 20 }
Config.COMBO_WINDOW = 1.15
-- Fastest cancelable cadence for light hits (1 & 2) and the heavy combo finisher (hit 3),
-- matching `Config.ANIMATIONS.attack.cancelAt` and `attackHeavy.cancelAt`. The server accepts a
-- little under this (`ATTACK_TOLERANCE`) so network jitter never drops a clean recovery cancel.
Config.ATTACK_INTERVAL = 0.24
Config.ATTACK_FINISHER_INTERVAL = 0.34
Config.ATTACK_TOLERANCE = 0.75
-- Input buffer window (seconds) before an attack or ability reaches its recovery cancel point:
-- pressing the next attack/ability slightly early fires it on the first frame of recovery.
Config.COMBO_INPUT_BUFFER = 0.18
-- Studs in front of the player, and the width of the swing in degrees. Generous on purpose: the
-- server checks against a position ~100 ms old, and a hit that looked clean must land.
Config.ATTACK_RANGE = 8
Config.ATTACK_ARC = 120
-- Forward target-sticking and DMC-style soft lock for basic attacks and skills on every input
-- device (mouse, touch, gamepad): once locked onto an enemy, neutral input or steering in the
-- general direction of the target (`TARGET_LOCK_CONE`) keeps the lock and tracks its small
-- movement; steering in any other direction breaks the lock immediately to switch targets or leave.
Config.AIM_ASSIST_RANGE = 18
Config.AIM_ASSIST_CONE = 120
Config.TARGET_LOCK_CONE = 120
Config.TARGET_LOCK_BREAK_RANGE = 22
Config.TARGET_LOCK_DURATION = 2.4
-- Gentle close-range magnetic follow while locked and active in combo/recovery so a target's
-- slight hitstun recoil never nudges it out of the attack's sweet spot.
Config.TARGET_LOCK_MAGNET_RANGE = 5.5
Config.TARGET_LOCK_MAGNET_SPEED = 24
-- Weight of angular alignment vs distance (0..1) when ranking candidates inside the forward cone.
Config.AIM_ASSIST_ANGLE_WEIGHT = 0.65
-- Attack & skill lunge: closes up to MAX_DISTANCE at SPEED and brakes cleanly at STOP_DISTANCE
-- studs outside the target's radius (right in the middle of melee reach) with zero overshoot.
-- Steering beyond LUNGE_ABORT_ANGLE from the lunge heading aborts the lunge into the new direction.
Config.ATTACK_LUNGE_MAX_DISTANCE = 12
Config.ATTACK_LUNGE_STOP_DISTANCE = 1.1
Config.ATTACK_LUNGE_SPEED = 78
Config.SPIN_LUNGE_MAX_DISTANCE = 11
Config.LUNGE_ABORT_ANGLE = 120

-- Attack movement & phase rules (see shared/features/combat/CombatState.luau and docs/combat.md):
-- During Startup, Active, Lunge, Hitstop, Ability, and Recovery (until recovery finishes or an
-- opposite/break direction triggers move-cancel with no buffered move), WalkSpeed is 0 and
-- AutoRotate is false so directional input never causes skating between combo hits.
Config.ATTACK_STARTUP_SECONDS = 0.045
Config.ATTACK_FINISHER_STARTUP_SECONDS = 0.065
Config.HEAVY_ATTACK_STARTUP_SECONDS = 0.11
-- Brief settle after a tracked approach lunge reaches the sweet-spot so the client's arrival
-- CFrame replicates to the server before `Attack` evaluates `Melee.inArc` (prevents first-hit whiffs).
Config.ATTACK_POST_LUNGE_SETTLE_SECONDS = 0.035
-- Lingering multi-frame active hitbox durations (seconds): each swing/skill stays live across
-- Heartbeat frames so multiple enemies entering the blade arc/radius/corridor are cleaved (at
-- most once per enemy per swing), while still keeping one soft-locked target.
Config.ATTACK_ACTIVE_SECONDS = 0.11
Config.ATTACK_FINISHER_ACTIVE_SECONDS = 0.15
Config.HEAVY_ATTACK_ACTIVE_SECONDS = 0.24
Config.SPIN_ACTIVE_SECONDS = 0.30
Config.STINGER_ACTIVE_SECONDS = 0.26
Config.ATTACK_STARTUP_MICRO_PIVOT_DEG = 35
Config.ATTACK_STEP_DISTANCE = 2.6
Config.ATTACK_FINISHER_STEP_DISTANCE = 3.8
Config.HEAVY_ATTACK_STEP_DISTANCE = 4.6
Config.ATTACK_STEP_SPEED = 26
-- Hitstop freeze (seconds) and subtle camera kick on confirmed enemy hits; whiffs skip hitstop
-- and carry a slight extra recovery commitment before the next offensive cancel.
Config.ATTACK_HITSTOP_LIGHT = 0.035
Config.ATTACK_HITSTOP_MEDIUM = 0.055
Config.ATTACK_HITSTOP_HEAVY = 0.075
Config.HITSTOP_CAMERA_SHAKE_LIGHT = 0.35
Config.HITSTOP_CAMERA_SHAKE_MEDIUM = 0.65
Config.HITSTOP_CAMERA_SHAKE_HEAVY = 1.05
Config.ATTACK_WHIFF_CANCEL_PENALTY = 0.03
Config.ATTACK_MOVE_CANCEL_OFFSET = 0.03
Config.PARRY_COUNTER_CANCEL_AT = 0.22
-- How long a melee hitbox with a `pushDistance` takes to shove each enemy it connects with.
Config.HITBOX_PUSH_SECONDS = 0.2
-- Gentle fall-speed clamp while swinging mid-air so aerial attacks stay level with nearby targets.
Config.AIR_ATTACK_MAX_FALL_SPEED = 8

-- Charged heavy attack: holding Attack continuously for HEAVY_CHARGE_SECONDS (0.8 s) charges a
-- devastating wide forward cleave that unleashes automatically at full charge. Normal taps still
-- swing immediately on Begin; holding past HEAVY_CHARGE_DELAY enters the visible charge stance.
Config.HEAVY_CHARGE_DELAY = 0.22
Config.HEAVY_CHARGE_SECONDS = 0.8
Config.HEAVY_CHARGE_SLACK = 0.15
Config.HEAVY_CHARGE_MOVE_MULTIPLIER = 0.60
Config.HEAVY_ATTACK_DAMAGE = 55

-- Golpe de Gracia (plans/gdd/systems.md "Combate", roadmap CD-07): a charged heavy on an enemy that
-- is fully dazed or nearly dead finishes it, makes the player briefly untouchable, and heals them
-- and their nearest ally. Bosses and armoured elites cannot be finished.
Config.COUP_HEALTH_FRACTION = 0.15
Config.COUP_DAZE_STACKS = 4
Config.COUP_HEAL = 5
Config.COUP_INVULN_SECONDS = 0.6
Config.HEAVY_ATTACK_RANGE = 13
Config.HEAVY_ATTACK_ARC = 160
Config.HEAVY_ATTACK_LUNGE_MAX_DISTANCE = 13
Config.HEAVY_ATTACK_COOLDOWN = 0.4

-- The dash is a basic move, always available (plans/gdd/systems.md, Combate). Distance over
-- duration is its speed; IFRAMES is how long it ignores damage, slightly longer than the dash
-- itself so dashing *through* an attack is reliable rather than a coin flip.
Config.DASH_DISTANCE = 18
Config.DASH_DURATION = 0.20
Config.DASH_COOLDOWN = 0.42
Config.DASH_IFRAMES = 0.26
-- Esquiva perfecta (plans/gdd/systems.md "Combate", roadmap CD-05): a hit the Dash's i-frames
-- swallow within this long of the Dash starting is perfect. Measured on the server from when the
-- Dash arrived, which is already late by the network delay, so latency makes it more generous,
-- never stricter. The dodged attacker and enemies near it run slowed; the player gets the Dash back.
Config.PERFECT_DODGE_WINDOW = 0.15
Config.PERFECT_DODGE_RADIUS = 8
Config.PERFECT_DODGE_SLOW = 0.3
Config.PERFECT_DODGE_SLOW_SECONDS = 1.5
-- No upgrade stack (cooldown multiplier × Swift Dash) brings the dash cooldown under this.
Config.DASH_MIN_COOLDOWN = 0.28

-- A client one frame ahead of the server's clock is not cheating. Every server cooldown (dash,
-- block, heavy, abilities) is checked against this much slack, so a press the instant the HUD
-- says "ready" is never silently refused.
Config.COOLDOWN_SLACK = 0.1

-- Active ability kit (3 switchable slots via keys 1, 2, 3; cast with E / Y / R1 / touch):
Config.ABILITY_SLOTS = 3
-- No ability's cooldown drops below this, whatever its level and the build's upgrades.
Config.ABILITY_MIN_COOLDOWN = 0.35
-- Duration buffs (Coraza, Barrera) last this much longer per level above 1. The damage and
-- cooldown steps are `ABILITY_LEVEL_DAMAGE_STEP` / `ABILITY_LEVEL_COOLDOWN_STEP` in Upgrades.
Config.ABILITY_DURATION_LEVEL_STEP = 0.2

-- Slot 1 — Giro (Spin): 360-degree tornado cleave around the player.
Config.SPIN_DAMAGE = 25
Config.SPIN_RADIUS = 12
Config.SPIN_COOLDOWN = 3

-- Slot 2 — Stinger (DMC-style piercing thrust): explosive forward lunge skewering every enemy
-- along a narrow corridor ahead, stopping right in sweet-spot range before a locked target.
Config.STINGER_DAMAGE = 35
Config.STINGER_DISTANCE = 26
Config.STINGER_DURATION = 0.34
Config.STINGER_STOP_DISTANCE = 1.2
Config.STINGER_WIDTH = 6.5
Config.STINGER_COOLDOWN = 4.1

-- Slot 3 — Corte Final (Over Drive Ultimate): channels briefly while locking onto the 3 closest
-- living enemies in range, then unleashes 3 sequential precision dimensional slashes across them.
Config.OVERDRIVE_COOLDOWN = 10.5
Config.OVERDRIVE_CHARGE_SECONDS = 0.55
Config.OVERDRIVE_CHARGE_MOVE_MULTIPLIER = 0.35
Config.OVERDRIVE_WAVES = 3
Config.OVERDRIVE_WAVE_INTERVAL = 0.24
Config.OVERDRIVE_WAVE_DAMAGE = { 38, 42, 55 }
Config.OVERDRIVE_WAVE_RANGE = 56
Config.OVERDRIVE_SLASH_SPLASH_RADIUS = 4.5

-- Guard & Parry: holding Block cuts incoming damage by BLOCK_DAMAGE_REDUCTION while slowing
-- movement; raising Block right before impact (within PARRY_WINDOW) negates all damage,
-- staggers melee attackers, and reflects ranged projectiles back at enemies.
Config.BLOCK_DAMAGE_REDUCTION = 0.70
Config.BLOCK_MOVE_MULTIPLIER = 0.55
Config.BLOCK_COOLDOWN = 0.45
Config.PARRY_WINDOW = 0.25
Config.PARRY_STUN_SECONDS = 1.4
-- Contragolpe's counter-shockwave stuns for PARRY_STUN_SECONDS × (1 + parry bonus × this).
Config.PARRY_COUNTER_STUN_SCALE = 0.5
Config.PARRY_PROJECTILE_SPEED_MULTIPLIER = 1.6
Config.PARRY_PROJECTILE_DAMAGE = 25
Config.PARRY_PROJECTILE_LIFE = 2.0

-- Isometric camera: a fixed yaw and pitch, following the player at a fixed distance.
Config.CAMERA_DISTANCE = 70
Config.CAMERA_PITCH = 50
Config.CAMERA_YAW = 45
Config.CAMERA_FOV = 30

return Config
