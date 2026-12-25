--!strict
-- Enemy kinds, weapon variants, wave roster, and tactical AI tunables.
-- Every enemy composes reusable attack templates from `Config/EnemyAttacks.luau` with only the
-- overrides unique to that kind, weapon variant, or boss phase.
local Config = {}

export type LocomotionConfig = {
	mode: "chase" | "keepAway",
	keepAway: number?,
	tooClose: number?,
	chaseBeyond: number?,
	noTokenMove: ("flank" | "toward" | "hold")?,
}

export type AttackEntry = {
	ref: string?,
	id: string?,
	priority: number?,
	[string]: any,
}

export type BossPhaseConfig = {
	hpThreshold: number,
	shiftDuration: number?,
	telegraphColor: Color3?,
	burstColor: Color3?,
	sfx: string?,
	cadenceScale: number?,
	speedScale: number?,
	modifyAttacks: { [string]: { [string]: any } }?,
	unlockAttacks: { AttackEntry }?,
	disableAttacks: { string }?,
	resetCooldowns: { [string]: number }?,
}

export type EnemyVariant = {
	model: string,
	weapon: string,
	-- Optional relative spawn weight (default 1) so rare specialists like minigun appear occasionally.
	weight: number?,
	-- Overrides the kind's health, so a heavier weapon reads as a tougher enemy.
	health: number?,
	-- Extra attacks added to this variant (use `priority = 1` to insert ahead of basic attacks).
	attacks: { AttackEntry }?,
	-- Patches applied by attack id onto the kind's base attacks.
	modifyAttacks: { [string]: { [string]: any } }?,
}

export type EnemyKind = {
	-- The name a player reads (Spanish, as in plans/gdd/content.md). The table keys below (`melee`,
	-- `ranged`, ...) stay as internal ids: they name the role in code, Brain and the waves, and
	-- renaming them would touch every module for no visible change.
	displayName: string,
	bossTitle: string?,
	isBoss: boolean?,
	model: string?,
	variants: { EnemyVariant }?,
	health: number,
	speed: number,
	size: Vector3,
	color: Color3,
	recover: number?,
	hoverHeight: number?,
	grabDamagePerSecond: number?,
	passiveContactRadius: number?,
	passiveContactDamage: number?,
	passiveContactTickEvery: number?,
	locomotion: LocomotionConfig,
	attacks: { AttackEntry },
	phases: { [number]: BossPhaseConfig }?,
}

-- Health ladder, starting values to tune by playing. Against the basic combo (40 damage in about
-- 0.9 s) the roles read as: fragile threats die to one or two hits (exploder 14, ranged 18–28),
-- the melee line takes a combo or so and grows with its weapon (24 sword up to 42 mace), and the
-- grabber is the wall of the wave at 90 — it holds a teammate hostage, so killing it has to be
-- a decision the group commits to, not a stray swing. Variants override `health` per weapon.
local ENEMY_KINDS: { [string]: EnemyKind } = {
	-- Telegraphs every swing with a windup, so a dash during it always works. Spawns across
	-- four rigged `.rbxmx` weapon variants, each adding its signature attack ahead of `meleeStrike`.
	melee = {
		displayName = "Centinela",
		model = "EnemyMelee",
		variants = {
			{
				model = "EnemyMelee",
				weapon = "sword",
				attacks = { { ref = "phantomStep", priority = 1 } },
			},
			{
				model = "EnemyMeleeDual",
				weapon = "dual",
				health = 30,
				attacks = {
					{ ref = "spin", priority = 1 },
					{ ref = "dualCrossSlash", priority = 2 },
				},
			},
			{
				model = "EnemyMeleeAxe",
				weapon = "axe",
				health = 34,
				attacks = { { ref = "axeThrow", priority = 1 } },
			},
			{
				model = "EnemyMeleeMace",
				weapon = "mace",
				health = 42,
				attacks = { { ref = "slam", priority = 1 } },
				modifyAttacks = {
					meleeStrike = {
						params = { guardBreak = 2.0 },
					},
				},
			},
		},
		health = 24,
		speed = 15,
		size = Vector3.new(4, 5, 4),
		color = Color3.fromRGB(200, 60, 60),
		recover = 0.75,
		locomotion = { mode = "chase", noTokenMove = "flank" },
		attacks = {
			{ ref = "meleeStrike" },
		},
	},

	-- Holds its distance and shoots across 4 medieval Gothic variants: Cazador de Brujas (heavy
	-- crossbow bolts), Inquisidor de Trabuco (4-pellet blunderbuss spread), Mago de Vitral
	-- (2-round arcane shard burst + charged beam), and Artillero de Órgano (6-round unparriable
	-- organ-gun hail). All ranged units backstep-leap away when a player closes within `evade`.
	ranged = {
		displayName = "Cazador",
		model = "EnemyRanged",
		variants = {
			{
				model = "EnemyRanged",
				weapon = "rifle",
				health = 18,
				weight = 4,
				modifyAttacks = {
					rangedFire = {
						params = {
							projectileStyle = "bolt",
							markerEvery = 3,
						},
					},
				},
			} :: EnemyVariant,
			{
				model = "EnemyRangedShotgun",
				weapon = "shotgun",
				health = 22,
				weight = 3,
				attacks = {
					{ ref = "shotgunButt", priority = 2 },
				},
				modifyAttacks = {
					rangedFire = {
						cooldown = 2.0,
						damage = 5,
						projectileSpeed = 56,
						params = {
							burstCount = 1,
							pelletCount = 4,
							pelletSpreadDeg = 36,
							projectileStyle = "buckshot",
							canParry = true,
						},
					},
				},
			} :: EnemyVariant,
			{
				model = "EnemyRangedCarbine",
				weapon = "plasma",
				health = 22,
				weight = 2,
				attacks = {
					{
						ref = "beam",
						priority = 2,
						maxRange = 50,
						windup = 1.4,
						recover = 0.95,
						cooldown = 6.2,
						damage = 20,
						params = { range = 50 },
					},
				},
				modifyAttacks = {
					rangedFire = {
						params = {
							burstCount = 2,
							burstInterval = 0.2,
							burstSpreadDeg = 2,
							projectileStyle = "shard",
						},
					},
				},
			} :: EnemyVariant,
			{
				model = "EnemyRangedMinigun",
				weapon = "minigun",
				health = 28,
				weight = 2,
				modifyAttacks = {
					rangedFire = {
						cooldown = 2.4,
						damage = 2.5,
						projectileSpeed = 64,
						params = {
							burstCount = 6,
							burstInterval = 0.12,
							burstSpreadDeg = 5,
							projectileStyle = "emberSlug",
							canParry = false,
							overheatRadius = 5,
							overheatDuration = 1.0,
							overheatDamage = 4,
						},
					},
				},
			} :: EnemyVariant,
		},
		health = 18,
		speed = 10.5,
		size = Vector3.new(3, 5, 3),
		color = Color3.fromRGB(70, 120, 220),
		recover = 0,
		locomotion = { mode = "keepAway", keepAway = 26, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = {
			{ ref = "evade" },
			{ ref = "rangedFire" },
		},
	},

	-- Fast, fragile suicide runner ("Portador de Pólvora") whose flattened oval blast also damages nearby enemies.
	exploder = {
		displayName = "Portador de Pólvora",
		model = "EnemyExploder",
		health = 14,
		speed = 19.5,
		size = Vector3.new(3.5, 4.0, 3.5),
		color = Color3.fromRGB(240, 150, 40),
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "explode" },
		},
	},

	-- Muscular juggernaut: grabs up close (draining 6 HP/s until freed), or bull-rushes players
	-- who stay outside grab reach. Grab precedes rush so close targets are always seized.
	grabber = {
		displayName = "Coloso",
		model = "EnemyGrabber",
		health = 90,
		speed = 13.5,
		size = Vector3.new(4.8, 6.2, 4.2),
		color = Color3.fromRGB(155, 45, 210),
		recover = 1.45,
		grabDamagePerSecond = 6,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "colossusStomp" },
			{ ref = "grab" },
			{ ref = "rush" },
		},
	},

	-- Area-denial & DoT specialist ("Alquimista de la Peste", replacing Artillero): sweeps wide
	-- toxic miasma clouds, lobs 3 corrosive vials that shred armor, drops tactical spore smoke to
	-- reposition, and chain-detonates on a direct back-hit to its green backpack flasks.
	area = {
		displayName = "Alquimista de la Peste",
		model = "EnemyArea",
		health = 30,
		speed = 11.5,
		size = Vector3.new(3.6, 5.2, 3.6),
		color = Color3.fromRGB(96, 232, 82),
		recover = 0.75,
		locomotion = { mode = "keepAway", keepAway = 24, tooClose = 0.65, chaseBeyond = 1.15 },
		attacks = {
			{ ref = "sporeCloud" },
			{ ref = "miasmaSpray" },
			{ ref = "areaMortar" },
		},
	},

	-- High-voltage contact hazard unit ("Flagelante de Tormenta"): fast spiral chaser with a
	-- passive shock aura and an active storm surge.
	contact = {
		displayName = "Flagelante de Tormenta",
		model = "EnemyContact",
		health = 28,
		speed = 17.5,
		size = Vector3.new(3.8, 4.8, 3.8),
		color = Color3.fromRGB(60, 235, 255),
		recover = 0.65,
		passiveContactRadius = 2.9,
		passiveContactDamage = 4,
		passiveContactTickEvery = 0.85,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "contactSurge" },
		},
	},

	-- Backline Gothic cleric ("Predicador de Reliquias"): stays behind the frontline and projects
	-- golden light beams to shield and haste up to 3 nearby allies, forcing players to dive the backline.
	preacher = {
		displayName = "Predicador de Reliquias",
		model = "EnemyPreacher",
		health = 24,
		speed = 11.5,
		size = Vector3.new(3.6, 5.6, 3.6),
		color = Color3.fromRGB(255, 215, 115),
		recover = 0.9,
		locomotion = { mode = "keepAway", keepAway = 30, tooClose = 0.72, chaseBeyond = 1.2 },
		attacks = {
			{ ref = "evade" },
			{ ref = "preacherFlash" },
			{ ref = "preacherBuff" },
		},
	},

	-- Winged aerial skirmisher ("Centinela Gárgola"): hovers above low cover, fires rapid bursts
	-- from the air, and executes parabolic dive-bomb slashes before rising back aloft.
	gargoyle = {
		displayName = "Centinela Gárgola",
		model = "EnemyGargoyle",
		health = 26,
		speed = 16.5,
		hoverHeight = 5.5,
		size = Vector3.new(4.4, 5.2, 4.4),
		color = Color3.fromRGB(165, 65, 72),
		recover = 0.85,
		locomotion = { mode = "keepAway", keepAway = 24, tooClose = 0.55, chaseBeyond = 1.15 },
		attacks = {
			{ ref = "gargoyleDive" },
			{ ref = "gargoyleBurst" },
		},
	},

	-- Crowd-control iron brute ("Carcelero de Cadenas"): launches fiery mid-range anchor chains
	-- that briefly root and yank the player toward it or into nearby Exploders/Colosos.
	jailer = {
		displayName = "Carcelero de Cadenas",
		model = "EnemyJailer",
		health = 62,
		speed = 12,
		size = Vector3.new(4.8, 5.8, 4.8),
		color = Color3.fromRGB(215, 95, 36),
		recover = 1.1,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "jailerChain" },
			{ ref = "meleeStrike", damage = 11, radius = 7.0, windup = 0.52 },
		},
	},

	-- Stealth flanker ("Inquisidor Sombrío"): vanishes in dark-violet smoke to blink behind the
	-- player's back for rapid dual-blade strikes, and blinks away when heavily damaged.
	inquisitor = {
		displayName = "Inquisidor Sombrío",
		model = "EnemyInquisitor",
		health = 26,
		speed = 18.5,
		size = Vector3.new(3.4, 5.2, 3.4),
		color = Color3.fromRGB(145, 58, 220),
		recover = 0.85,
		locomotion = { mode = "chase", noTokenMove = "flank" },
		attacks = {
			{ ref = "inquisitorVanish" },
			{ ref = "meleeStrike", damage = 7, windup = 0.36, cooldown = 1.2 },
		},
	},

	-- Fast pack swarmer ("Sabueso Autómata"): fragile mechanical hounds that rush in packs of
	-- 3-5 at high speed to surround players and flush them out of cover.
	hound = {
		displayName = "Sabueso Autómata",
		model = "EnemyHound",
		health = 12,
		speed = 21.5,
		size = Vector3.new(3.0, 3.4, 4.6),
		color = Color3.fromRGB(255, 118, 36),
		recover = 0.55,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "houndBite" },
		},
	},

	-- Crowd-control frost tank ("Caballero de la Ventisca"): slow, front-resistant mid-range
	-- anchor firing stacking frost cones, raising ice stalagmite walls, releasing a reactive frost
	-- nova under sustained melee pressure, and exposing a shatterable back crystal reliquary.
	frostKnight = {
		displayName = "Caballero de la Ventisca",
		model = "EnemyFrostKnight",
		health = 76,
		speed = 10.5,
		size = Vector3.new(4.8, 6.2, 4.4),
		color = Color3.fromRGB(115, 222, 255),
		recover = 1.05,
		locomotion = { mode = "keepAway", keepAway = 18, tooClose = 0.52, chaseBeyond = 1.08 },
		attacks = {
			{ ref = "frostNova" },
			{ ref = "iceWall" },
			{ ref = "frostBreath" },
		},
	},

	-- Backline summoner & support ("Nigromante del Osario"): holds max range behind allies,
	-- raises 2-3 fragile Esqueletos Despojos, casts slow homing necrotic bolts, channels floating
	-- bone shields onto allies, and dissolves in purple smoke via Paso Espectral when cornered.
	necromancer = {
		displayName = "Nigromante del Osario",
		model = "EnemyNecromancer",
		health = 28,
		speed = 11.0,
		size = Vector3.new(3.6, 5.6, 3.6),
		color = Color3.fromRGB(142, 74, 214),
		recover = 0.95,
		locomotion = { mode = "keepAway", keepAway = 34, tooClose = 0.72, chaseBeyond = 1.25 },
		attacks = {
			{ ref = "spectralStep" },
			{ ref = "necroSummon" },
			{ ref = "boneLink" },
			{ ref = "necroBolt" },
		},
	},

	-- Fragile 1-hit swarmer ("Esqueleto Despojo") raised by El Nigromante del Osario.
	skeleton = {
		displayName = "Esqueleto Despojo",
		model = "EnemySkeleton",
		health = 8,
		speed = 20.5,
		size = Vector3.new(2.8, 4.0, 2.8),
		color = Color3.fromRGB(214, 204, 178),
		recover = 0.55,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "meleeStrike", damage = 5, windup = 0.36, cooldown = 1.1, radius = 5.5 },
		},
	},

	-- Boss "Oh" (Floor 2 Room 5): heavy forge titan — ember nova, meteor leap, frontal cone smash.
	bossOh = {
		displayName = "Oh",
		bossTitle = "OH — TITÁN DE LA FORJA",
		isBoss = true,
		model = "BossOh",
		health = 650,
		speed = 13,
		size = Vector3.new(6.8, 11.0, 6.2),
		color = Color3.fromRGB(165, 42, 48),
		recover = 1.35,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "bossNova" },
			{ ref = "bossLeap" },
			{ ref = "bossCone" },
		},
	},

	-- Boss "My" (Floor 3 Room 5): agile spectral duelist — lunar sweep, chained dashes, crescent blades.
	bossMy = {
		displayName = "My",
		bossTitle = "MY — LA HOJA ESPECTRAL",
		isBoss = true,
		model = "BossMy",
		health = 700,
		speed = 16.5,
		size = Vector3.new(5.0, 9.0, 4.8),
		color = Color3.fromRGB(162, 74, 245),
		recover = 1.05,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "mySweep" },
			{ ref = "myDash" },
			{ ref = "myBlades" },
		},
	},

	-- Boss "Gon" (Floor 4 Room 5): plague colossus — curse vortex, caustic rain, seismic rings.
	bossGon = {
		displayName = "Gon",
		bossTitle = "GON — SEÑOR DE LA PLAGA",
		isBoss = true,
		model = "BossGon",
		health = 780,
		speed = 11.5,
		size = Vector3.new(6.6, 10.2, 6.2),
		color = Color3.fromRGB(64, 228, 128),
		recover = 1.25,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "gonGravity" },
			{ ref = "gonRain" },
			{ ref = "gonRings" },
		},
	},

	-- Final Boss "OhMyGon" (Floor 5 Room 5 — fused multi-phase encounter):
	-- Phase 1 recombines learned Oh/My/Gon attacks; Phase 2 (<= 50% HP) accelerates cadence by
	-- 25% and escalates dash, nova, blade, rain, and ring counts purely through `phases[2]`.
	bossOhMyGon = {
		displayName = "OhMyGon",
		bossTitle = "OHMYGON — SOBERANO PROFANO",
		isBoss = true,
		model = "BossOhMyGon",
		health = 1100,
		speed = 14.5,
		size = Vector3.new(7.4, 12.2, 6.8),
		color = Color3.fromRGB(220, 48, 68),
		recover = 1.2,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "gonGravity", windup = 0.85, activeDuration = 1.9, cooldown = 11.0 },
			{
				ref = "mySweep",
				maxRange = 44,
				windup = 0.8,
				activeDuration = 1.1,
				cooldown = 10.5,
				damage = 16,
				radius = 44,
			},
			{ ref = "bossNova", maxRange = 54, windup = 0.95, cooldown = 11.5, projectileSpeed = 34 },
			{
				ref = "myDash",
				windup = 0.65,
				activeDuration = 0.24,
				cooldown = 8.2,
				speed = 80,
				damage = 18,
				radius = 5.6,
			},
			{ ref = "gonRain", windup = 0.68, cooldown = 9.5, params = { telegraph = 1.1, duration = 3.8 } },
			{
				ref = "bossLeap",
				minRange = 18,
				maxRange = 56,
				windup = 0.65,
				activeDuration = 0.72,
				cooldown = 9.2,
				stunDuration = 1.1,
			},
			{ ref = "gonRings", windup = 0.7, cooldown = 9.0, damage = 17, params = { duration = 1.25 } },
			{ ref = "myBlades", windup = 0.55, cooldown = 7.8, projectileSpeed = 54, damage = 14 },
			{ ref = "bossCone", maxRange = 18, windup = 0.85, radius = 24 },
		},
		phases = {
			[2] = {
				hpThreshold = 0.5,
				shiftDuration = 1.5,
				telegraphColor = Color3.fromRGB(255, 42, 62),
				burstColor = Color3.fromRGB(255, 48, 68),
				sfx = "bossPhaseShift",
				cadenceScale = 0.75,
				modifyAttacks = {
					myDash = { steps = 4 },
					bossNova = { params = { waves = 3 } },
					myBlades = { params = { count = 6 } },
					gonRain = { params = { count = 5 } },
					gonRings = { params = { count = 3 } },
				},
				resetCooldowns = {
					myDash = 0.6,
					gonRings = 2.2,
					bossLeap = 3.8,
				},
			},
		},
	},
}
Config.ENEMY_KINDS = ENEMY_KINDS

-- Grabber escape & damage tuning (plans/gdd/content.md).
Config.GRAB_ESCAPE_PRESSES = 10
Config.GRAB_DAMAGE_TICK_SECONDS = 0.5
-- Each ally hit on the grabber also contributes progress toward freeing the trapped player.
Config.GRAB_ALLY_HIT_PROGRESS = 2
-- Brief immunity after breaking free so two grabbers cannot chain-lock a player on the same frame.
Config.GRAB_IMMUNITY_SECONDS = 1.0
-- Studs in front of the muscular grabber's chest where the trapped player is clutched.
Config.GRAB_HOLD_DISTANCE = 3.8

-- Height above the floor (Y = 0) where ranged projectiles travel, and their 3D hit ellipsoid so
-- standing players are hit reliably while a jump clears the shot cleanly.
Config.PROJECTILE_HEIGHT = 2
Config.PROJECTILE_HIT_RADIUS = 3
Config.PROJECTILE_HIT_HEIGHT = 2.6
-- A shot stops at an arena prop when within this share of `PROJECTILE_HIT_RADIUS` of it, so a
-- shot grazing a pillar's edge still gets past.
Config.PROJECTILE_OBSTACLE_RADIUS_FACTOR = 0.45

-- A Cazador's shot leaves its gun at the shoulder and sinks onto PROJECTILE_HEIGHT by the time it
-- reaches the target, then flies level. The sink is spread over at least this many studs. Kept
-- short on purpose: at 6 a player a few studs from the barrel met the shot still at ~3.5 and could
-- not jump it; the level-out in stepProjectiles already stops a steep sink from reaching the floor.
Config.PROJECTILE_MUZZLE_DROP_MIN_REACH = 1.5

-- Uniform 2D spatial grid cell size (studs) used by EnemyService for local neighborhood queries
-- (exploder blast damage and crowd separation) without scanning every enemy in the room.
Config.ENEMY_GRID_CELL_SIZE = 12

-- Wave pacing (plans/gdd/systems.md, "Ritmo"): lively groups that arrive from the outer walls
-- after the current wave is fully cleared, never popping in on top of a player mid-fight.
-- Every non-boss count in a room table is multiplied by this (Waves.scaleHorde).
Config.WAVE_SIZE_MULT = 1.25
-- Next wave waits until the whole current wave is defeated (0 stragglers remaining).
Config.WAVE_CHAIN_REMAINING = 0
-- Horda's enemies that do not fit under `MAX_ACTIVE_ENEMIES` enter in groups of this many, as others die.
Config.WAVE_RESERVE_GROUP = 4
-- Breather between consecutive waves once a horde is cleared.
Config.WAVE_GAP_SECONDS = 1.6
-- Minimum planar clearance (studs) kept between every living player and any newly spawned enemy
-- along the outer perimeter ring (Waves.spawnRingFar) in the 180x180 Gothic arenas.
Config.ENEMY_MIN_SPAWN_DISTANCE = 58

-- Enemies keep well apart so waves cannot easily be herded into one tight ball.
Config.ENEMY_SPACING = 9.5
Config.AI_RANGED_SPACING = 16
Config.AI_SEPARATION_WEIGHT = 1.45

-- Roaming motion when every living player is currently grabbed (solo play or full-party grab):
-- enemies keep prowling the room while steering clear of grabbed players instead of freezing.
Config.ENEMY_WANDER_SPEED_FACTOR = 0.65
Config.ENEMY_WANDER_INTERVAL = 2.0
Config.ENEMY_GRAB_AVOID_RADIUS = 12

-- Tactical squad AI: limits simultaneous attackers per player and assigns spread-out 360-degree
-- angular sectors so every enemy approaches from a different angle instead of clumping together.
Config.AI_MAX_MELEE_ATTACKERS = 2
Config.AI_FLANK_RADIUS = 14.5
Config.AI_FLANK_BAND = 2.5
Config.AI_FLANK_SPEED_FACTOR = 0.85
Config.AI_ATTACKER_PINCER_WEIGHT = 0.65
Config.AI_RECOVER_BACKSTEP_FACTOR = 0.42
Config.AI_RANGED_STRAFE_FACTOR = 0.62
Config.AI_RANGED_STAGGER_SECONDS = 0.85
-- How early a Cazador starts turning to its target before a shot is ready. Long enough for a
-- half turn at ENEMY_AIM_MAX_TURN_DEG, so the shot does not have to force the rest of it.
Config.AI_RANGED_PREAIM_SECONDS = 0.6
-- Strafe speed kept while pre-aiming. A Cazador faces its target for the whole lead, so at full
-- strafe speed it slid sideways with its legs striding forward; it plants its feet instead.
Config.AI_RANGED_PREAIM_SPEED_FACTOR = 0.3

-- Body turning (shared/features/enemies/Facing): an ease-out at `RATE` (1/s) toward the wanted
-- heading, capped at `MAX_TURN_DEG` per second. Walking turns are lazier than aiming ones, and a
-- melee or boss windup turns fastest: its hit is judged by reach, not facing, so a slow turn let
-- the strike land while the body still faced away.
Config.ENEMY_TURN_RATE = 7
Config.ENEMY_MAX_TURN_DEG = 300
Config.ENEMY_AIM_TURN_RATE = 11
Config.ENEMY_AIM_MAX_TURN_DEG = 420
Config.ENEMY_WINDUP_TURN_RATE = 18
Config.ENEMY_WINDUP_MAX_TURN_DEG = 900
-- A shot that leaves mid-turn swings the body to at most this far off the target, so it never
-- leaves the barrel visibly askew; with the pre-aim lead above it rarely has anything left to do.
Config.ENEMY_FIRE_MAX_AIM_ERROR_DEG = 5
Config.AI_EXPLODER_LEAD_SECONDS = 0.40
Config.AI_EXPLODER_CURVE_WEIGHT = 0.55
Config.AI_GRABBER_FLANK_WEIGHT = 0.65
-- Interval range (seconds) between unpredictable individual flank/sector shifts.
Config.AI_SHIFT_MIN_SECONDS = 2.4
Config.AI_SHIFT_MAX_SECONDS = 5.2
-- Effective distance penalty (studs) per enemy already targeting a player so co-op squads split
-- pressure across teammates instead of forming a single conga line.
Config.AI_COOP_CROWD_PENALTY = 6

-- DMC-style hitstun & progressive stagger suppression: every player hit flinches the enemy,
-- interrupts active windups, pushes back its next attack/evade, and stacks a lingering daze
-- slowdown so sustained combos lock targets down without launching them out of melee reach.
Config.ENEMY_HITSTUN_LIGHT = 0.62
Config.ENEMY_HITSTUN_MEDIUM = 0.82
Config.ENEMY_HITSTUN_HEAVY = 1.05
Config.ENEMY_HITSTUN_STACK_BONUS = 0.10
Config.ENEMY_HITSTUN_MAX_STACKS = 4
Config.ENEMY_HIT_ACTION_DELAY = 0.35
Config.ENEMY_DAZE_SECONDS = 1.8
Config.ENEMY_DAZE_SPEED_FACTORS = { 0.60, 0.40, 0.25, 0.15 }
Config.ENEMY_KNOCKBACK_LIGHT = 1.1
Config.ENEMY_KNOCKBACK_MEDIUM = 1.7
Config.ENEMY_KNOCKBACK_HEAVY = 2.4
Config.ENEMY_KNOCKBACK_DURATION = 0.12
-- Dampens crowd separation while an enemy is in hitstun so nearby enemies never shove your
-- combo target sideways out of the sweet spot.
Config.ENEMY_HITSTUN_SEPARATION_SCALE = 0.15

-- Enemy action numbers that belong to no single attack template (those are in
-- `Config/EnemyAttacks.luau`). Read by `server/features/enemies/EnemyService/`.

-- How far inside the walls an enemy (or a grab hold point) is kept.
Config.ENEMY_WALL_MARGIN = 3
-- Bosses shrug off half of every hard stun (plans/gdd/content.md: "resistencia del 50%").
Config.ENEMY_BOSS_STUN_FACTOR = 0.5
-- A blocked heavy hit (mace slam, cone smash, leap, grabber charge) still stuns, for this share of
-- the full stun: the mace's 1.6 s becomes the GDD's 0.7 s when blocked.
Config.ENEMY_BLOCKED_STUN_FACTOR = 0.45
-- A blocked grabber charge flings the player at this share of the full knockback.
Config.ENEMY_RUSH_BLOCKED_KNOCKBACK_SHARE = 0.5
-- A melee strike or grab connects within (attack reach + enemy radius) times this, so a player
-- standing at the edge of the windup's reach is still caught.
Config.ENEMY_REACH_SCALE = 1.2
-- Paso Fantasma: studs behind the player where the finisher lands and locks on.
Config.PHANTOM_FINISHER_OFFSET = 4.4
-- Recovery after an axe retrieve: when the dropped axe is already gone, and on picking it up.
Config.AXE_RETRIEVE_EMPTY_RECOVER = 0.2
Config.AXE_RETRIEVE_PICKUP_RECOVER = 0.45
-- Height a charged beam and a boss sweep are fired from; the client draws from the same origin.
Config.ENEMY_BEAM_ORIGIN_HEIGHT = 2.4
-- Artillero mortar: a landing this close to a grabbed player is refused (`Tactics.isGrabSafeZone`),
-- and the landing is kept this share of its radius inside the walls.
Config.AREA_HAZARD_GRAB_SAFE_MARGIN = 2.5
Config.AREA_HAZARD_WALL_FACTOR = 0.45

-- Squad AI jitter. Seconds between Artillero launches at one player across the whole squad; the
-- chance a periodic shift also flips orbit direction; the spans sector jitter and standoff bias are
-- drawn from (centred on zero); the wall-bounce orbit flip delay; and the slow drift of the
-- assigned sectors (ranged sectors drift the other way, scaled).
Config.AI_AREA_STAGGER_SECONDS = 1.35
Config.AI_SHIFT_FLIP_CHANCE = 0.7
Config.AI_SECTOR_JITTER_SPAN = 0.6
Config.AI_RADIUS_BIAS_SPAN = 5
Config.AI_WALL_FLIP_MIN_SECONDS = 3.5
Config.AI_WALL_FLIP_SPREAD_SECONDS = 2.5
Config.AI_SECTOR_DRIFT_RATE = 0.32
Config.AI_SECTOR_DRIFT_AMPLITUDE = 0.45
Config.AI_RANGED_DRIFT_SCALE = 0.7

-- Boss moves. Shock rings grow from a start radius and hit a band either side of the front; staggered
-- waves (rings, nova) fire this many seconds apart; projectile lifetimes; the dash's hit height; the
-- sweep's beam radius and per-player re-hit interval; the rain's ring of extra zones around the
-- player; and the gravity well's wall margin, pull and closing blast.
Config.BOSS_SHOCK_RING_START_RADIUS = 2
Config.BOSS_SHOCK_RING_BAND = 2.6
Config.BOSS_RINGS_WAVE_DELAY = 0.45
Config.BOSS_NOVA_WAVE_DELAY = 0.35
Config.BOSS_NOVA_ORB_LIFE = 3.2
Config.BOSS_BLADES_LIFE = 2.6
Config.BOSS_DASH_HIT_HEIGHT = 5.2
Config.BOSS_SWEEP_BEAM_RADIUS = 2.4
Config.BOSS_SWEEP_REHIT_SECONDS = 0.45
Config.BOSS_RAIN_RING_MIN = 16
Config.BOSS_RAIN_RING_SPREAD = 14
Config.BOSS_GRAVITY_WALL_MARGIN = 14
Config.BOSS_GRAVITY_PULL_INTERVAL = 0.25
Config.BOSS_GRAVITY_PULL_DEADZONE = 2.5
Config.BOSS_GRAVITY_PULL_SPEED = 22
Config.BOSS_GRAVITY_PULL_SECONDS = 0.18
Config.BOSS_GRAVITY_BLAST_HEIGHT = 5.5
Config.BOSS_GRAVITY_BLAST_STUN = 0.85
Config.BOSS_GRAVITY_BLAST_BLOCKED_STUN = 0.4

-- Weakpoint, passive, and new-specialist tunables (Caballero de la Ventisca, Nigromante del
-- Osario, Alquimista de la Peste, and upgraded Gothic/weapon identities).
Config.BACK_HIT_DOT_THRESHOLD = -0.35

-- Caballero de la Ventisca (`frostKnight`)
Config.FROST_FRONT_DR = 0.35
Config.FROST_MAX_STACKS = 5
Config.FROST_STACK_DURATION = 4.0
Config.FROST_MOVE_SLOW_PER_STACK = 0.10
Config.FROST_ATTACK_SLOW_PER_STACK = 0.08
Config.FROST_NOVA_DAMAGE_THRESHOLD = 28
Config.FROST_NOVA_WINDOW = 3.2
Config.FROST_RELIQUARY_STUN = 3.0
Config.FROST_ICE_SLIP_DURATION = 2.2
Config.FROST_ICE_WALL_DURATION = 5.5
Config.FROST_ICE_WALL_SEGMENTS = 3
Config.FROST_ICE_WALL_SPACING = 4.2

-- Nigromante del Osario (`necromancer`)
Config.NECRO_MAX_SUMMONS_PER_CASTER = 4
Config.NECRO_BONE_SHIELD_ABSORB = 35
Config.NECRO_SMOKE_BLIND_DURATION = 2.0

-- Alquimista de la Peste (`area`)
Config.ALCHEMIST_CHAIN_BLAST_RADIUS = 14
Config.ALCHEMIST_CHAIN_BLAST_ENEMY_DAMAGE = 34
Config.ALCHEMIST_CHAIN_POOL_DURATION = 6.0
Config.ALCHEMIST_CORROSIVE_ARMOR_SHRED = 0.25
Config.ALCHEMIST_ARMOR_SHRED_DURATION = 4.0
Config.ALCHEMIST_SPORE_CLOAK_DURATION = 2.6

-- Existing Gothic & weapon-variant upgrades
Config.JAILER_SHACKLE_SLOW = 0.25
Config.JAILER_SHACKLE_DURATION = 2.5
Config.GARGOYLE_PETRIFY_HP_RATIO = 0.40
Config.GARGOYLE_PETRIFY_DURATION = 2.0
Config.GARGOYLE_PETRIFY_DR = 0.60
Config.GARGOYLE_PETRIFY_HEAL = 8
Config.INQUISITOR_DECOY_DURATION = 1.5
Config.CONTACT_DEATH_ARC_RADIUS = 6.0
Config.CONTACT_DEATH_ARC_STUN = 0.5
Config.CONTACT_DEATH_ARC_DAMAGE = 5
Config.CONTACT_DEATH_RECHARGE_RADIUS = 22.0
Config.HOUND_PACK_RADIUS = 20.0
Config.HOUND_PACK_BONUS_PER_ALLY = 0.15
Config.HOUND_PACK_MAX_STACKS = 4
Config.EXPLODER_UNSTABLE_FUSE_SECONDS = 0.6
Config.AXE_UNARMED_PUNCH_DAMAGE = 5
Config.AXE_UNARMED_PUNCH_RANGE = 5.5
Config.AXE_UNARMED_PUNCH_COOLDOWN = 0.55
Config.RIFLE_MARKER_ARMOR_SHRED = 0.15
Config.RIFLE_MARKER_DURATION = 4.0

-- Enemy Combo Synergies (9 coordinated pairs across Displacement, Containment & Parry Overload).
Config.SYNERGY_GLOBAL_COOLDOWN = 3.5
Config.SYNERGY_PAIR_COOLDOWN = 8.5
Config.SYNERGY_MAX_RANGE = 46.0
Config.SYNERGY_HOOK_EXPLODER_RANGE = 26.0
Config.SYNERGY_HOOK_COLOSSUS_RANGE = 36.0
Config.SYNERGY_FROST_MACE_RANGE = 28.0
Config.SYNERGY_ICE_WALL_BEHIND_DIST = 6.5
Config.SYNERGY_LAVA_LASER_RANGE = 52.0
Config.SYNERGY_HOUND_CONTACT_RANGE = 24.0
Config.SYNERGY_MINIGUN_GARGOYLE_RANGE = 40.0
Config.SYNERGY_BACKSTAB_RANGE = 32.0
Config.SYNERGY_BACKSTAB_STAGGER_SECONDS = 0.55
Config.SYNERGY_PREACHER_DUAL_PRIORITY = 80
Config.SYNERGY_NECRO_RIFLE_RANGE = 44.0
Config.SYNERGY_SKELETON_WALL_OFFSET = 9.0
Config.SYNERGY_SKELETON_WALL_SPACING = 3.6

return Config
