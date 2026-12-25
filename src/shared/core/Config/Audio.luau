--!strict
-- Combat, enemy, boss, run, revive, and UI sound effects.
--
-- Each cue names a custom Vorbis file in `assets/` (uploaded by `make sync-assets` into
-- `Assets/AssetIds.json`) and a verified public Creator Store `fallbackId` so local Studio runs
-- are audible before Open Cloud upload is configured. Once `Assets.id(file)` is non-zero, the
-- custom file wins automatically.
--
-- Every SFX cue owns a dedicated mono 44.1 kHz `.ogg` file under `assets/` (no shared/recycled
-- audio files across distinct cues; enforced by `CombatAudio.selfTest`). Procedural cues can be
-- regenerated deterministically via `python scripts/generate-sfx.py`. See docs/combat.md.
local Config = {}

export type SfxSpec = {
	file: string,
	fallbackId: number,
	volume: number,
	pitch: number,
	pitchSpread: number?,
	stepPitch: number?,
	maxDistance: number?,
	-- Cuts long samples cleanly (e.g. a melee windup telegraph) before the strike lands.
	maxDuration: number?,
}

Config.SFX = {
	-- =========================================================================
	-- Player core combat & movement
	-- =========================================================================
	-- Basic combo hits 1..2; stepPitch lifts hit 2 slightly before the heavy finisher.
	playerAttack = {
		file = "player-attack.ogg",
		fallbackId = 7118966167,
		volume = 0.55,
		pitch = 1.05,
		pitchSpread = 0.06,
		stepPitch = 0.1,
		maxDistance = 65,
	},
	-- Heavy 3rd hit of the combo.
	playerAttackHeavy = {
		file = "player-attack-heavy.ogg",
		fallbackId = 140277245983305,
		volume = 0.7,
		pitch = 0.95,
		pitchSpread = 0.05,
		maxDistance = 75,
	},
	-- Rising power hum while holding Attack to charge the heavy attack.
	playerHeavyCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.45,
		pitch = 0.72,
		pitchSpread = 0.03,
		maxDistance = 75,
		maxDuration = 1.25,
	},
	-- Shockwave cleave unleashed at the end of a full charge.
	playerHeavyAttack = {
		file = "player-heavy-attack.ogg",
		fallbackId = 140277245983305,
		volume = 0.95,
		pitch = 0.75,
		pitchSpread = 0.04,
		maxDistance = 110,
	},
	-- Fast evasive dash burst.
	playerDash = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.7,
		pitch = 1.25,
		pitchSpread = 0.06,
		maxDistance = 65,
	},
	-- Mid-air Double Jump burst.
	doubleJump = {
		file = "player-double-jump.ogg",
		fallbackId = 130555831799989,
		volume = 0.62,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 55,
	},
	-- Confirmation impact when a player swing or ability connects with an enemy.
	playerHit = {
		file = "player-hit.ogg",
		fallbackId = 9119072660,
		volume = 0.5,
		pitch = 1.15,
		pitchSpread = 0.08,
		maxDistance = 70,
	},
	-- Metallic guard absorb when blocking an incoming hit or shot.
	playerBlock = {
		file = "player-block.ogg",
		fallbackId = 9119072674,
		volume = 0.7,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 75,
	},
	-- Bright resonant clang when landing a Parry or reflecting a projectile.
	playerParry = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.85,
		pitch = 1.1,
		pitchSpread = 0.04,
		maxDistance = 95,
	},
	-- Unblocked damage taken by the player.
	playerHurt = {
		file = "player-hurt.ogg",
		fallbackId = 9119072660,
		volume = 0.68,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 65,
	},
	-- Hard stagger / stun landed on the player (slam, rush, chain).
	playerStunned = {
		file = "player-stunned.ogg",
		fallbackId = 9116701240,
		volume = 0.7,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 70,
	},

	-- =========================================================================
	-- Player active abilities (9 drafted skills + Barrera hit/break)
	-- =========================================================================
	-- Torbellino (`spin`): 360-degree spin ability.
	playerSpin = {
		file = "player-spin.ogg",
		fallbackId = 74127269441035,
		volume = 0.8,
		pitch = 1.15,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	-- Estocada (`stinger`): piercing forward thrust.
	abilityStinger = {
		file = "ability-stinger.ogg",
		fallbackId = 140277245983305,
		volume = 0.84,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 90,
	},
	-- Corte Final (`overdrive`): brief lock-on channel before the 3 dimensional cuts.
	abilityOverdriveCharge = {
		file = "ability-overdrive-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.74,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 100,
	},
	-- Corte Final (`overdrive`): each of the 3 escalating dimensional cuts (`step = 1..3`).
	abilityOverdriveSlash = {
		file = "ability-overdrive-slash.ogg",
		fallbackId = 140277245983305,
		volume = 0.9,
		pitch = 0.96,
		pitchSpread = 0.03,
		stepPitch = 0.1,
		maxDistance = 115,
	},
	-- Rugido (`taunt`): primal acoustic war-cry stunning nearby enemies & granting +50% damage.
	abilityTaunt = {
		file = "ability-taunt.ogg",
		fallbackId = 9117060368,
		volume = 0.88,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 105,
	},
	-- Coraza (`bulwark`): tempered-bronze second skin activation.
	abilityBulwark = {
		file = "ability-bulwark.ogg",
		fallbackId = 9119072674,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 85,
	},
	-- Vórtice (`execute`): twin boomerang blades cast.
	abilityVortex = {
		file = "ability-vortex.ogg",
		fallbackId = 74127269441035,
		volume = 0.78,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 90,
	},
	-- Santuario (`healPulse`): persistent healing sanctuary cast.
	abilitySanctuary = {
		file = "ability-sanctuary.ogg",
		fallbackId = 7381723941,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 95,
	},
	-- Barrera (`protectField`): cathedral stained-glass dome cast.
	abilityBarrier = {
		file = "ability-barrier.ogg",
		fallbackId = 100288208393628,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 100,
	},
	-- Barrera absorbing an incoming blow or projectile on its stained-glass facets.
	abilityBarrierHit = {
		file = "ability-barrier-hit.ogg",
		fallbackId = 109675024264804,
		volume = 0.68,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 85,
	},
	-- Barrera shattering when its shield HP pool breaks.
	abilityBarrierBreak = {
		file = "ability-barrier-break.ogg",
		fallbackId = 9125415441,
		volume = 0.9,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 105,
	},
	-- Repulsión / Descarga (`shockwave`): thunderbolt & radial shove shockwave.
	abilityShockwave = {
		file = "ability-shockwave.ogg",
		fallbackId = 138533090376585,
		volume = 0.88,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 110,
	},
	-- Lanza de Luz (`lightLance`): bright bell-like throw.
	abilityLightLance = {
		file = "ability-light-lance.ogg",
		fallbackId = 74127269441035,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 100,
	},
	-- Sello de Escarcha (`frostSeal`): ice crackling across the floor, settling into a low hum.
	abilityFrostSeal = {
		file = "ability-frost-seal.ogg",
		fallbackId = 138533090376585,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 100,
	},
	-- Guadaña de Peste (`plagueScythe`): heavy wet swish.
	abilityPlagueScythe = {
		file = "ability-plague-scythe.ogg",
		fallbackId = 140277245983305,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 90,
	},

	-- =========================================================================
	-- Drops
	-- =========================================================================
	dropHeal = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.65,
		pitch = 1.15,
		pitchSpread = 0.05,
		maxDistance = 65,
	},
	dropBuff = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.7,
		pitch = 1.05,
		pitchSpread = 0.05,
		maxDistance = 70,
	},

	-- =========================================================================
	-- Enemy core attacks & weapon variants
	-- =========================================================================
	enemyMeleeWindup = {
		file = "enemy-melee-windup.ogg",
		fallbackId = 9118270242,
		volume = 0.4,
		pitch = 1.6,
		pitchSpread = 0.06,
		maxDistance = 75,
		maxDuration = 0.42,
	},
	enemyMeleeStrike = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.65,
		pitch = 0.95,
		pitchSpread = 0.08,
		maxDistance = 80,
	},
	-- Centinela Dual: active whirlwind spin.
	enemySpinActive = {
		file = "enemy-spin.ogg",
		fallbackId = 74127269441035,
		volume = 0.66,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	-- Centinela Espada: Paso Fantasma charge & dash-hops.
	enemyPhantomCharge = {
		file = "enemy-phantom-charge.ogg",
		fallbackId = 9118270242,
		volume = 0.58,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	enemyPhantomHop = {
		file = "enemy-phantom-hop.ogg",
		fallbackId = 130555831799989,
		volume = 0.6,
		pitch = 1.0,
		pitchSpread = 0.07,
		maxDistance = 80,
	},
	-- Centinela Maza: heavy overhead windup & seismic ground slam.
	enemySlamWindup = {
		file = "enemy-slam-windup.ogg",
		fallbackId = 9118270242,
		volume = 0.58,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 85,
	},
	enemySlamImpact = {
		file = "enemy-slam-impact.ogg",
		fallbackId = 138533090376585,
		volume = 0.84,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 115,
	},
	-- Centinela Hacha: battle-axe throw, ground embed, and pickup.
	enemyAxeThrow = {
		file = "enemy-axe-throw.ogg",
		fallbackId = 126976659766267,
		volume = 0.72,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 90,
	},
	enemyAxeEmbed = {
		file = "enemy-axe-embed.ogg",
		fallbackId = 9119072674,
		volume = 0.62,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 80,
	},
	enemyAxePickup = {
		file = "enemy-axe-pickup.ogg",
		fallbackId = 9119072674,
		volume = 0.54,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 70,
	},
	-- Cazador (Ranged): crossbow bolt, blunderbuss shotgun, arcane shard, organ minigun, beam & evade.
	enemyRangedFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.5,
		pitch = 1.05,
		pitchSpread = 0.08,
		maxDistance = 95,
	},
	enemyShotgunFire = {
		file = "enemy-shotgun-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.74,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 105,
	},
	enemyArcaneFire = {
		file = "enemy-arcane-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.58,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 95,
	},
	enemyMinigunFire = {
		file = "enemy-minigun-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.46,
		pitch = 1.0,
		pitchSpread = 0.08,
		maxDistance = 95,
	},
	enemyBeamCharge = {
		file = "enemy-beam-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.62,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 100,
	},
	enemyBeamFire = {
		file = "enemy-beam-fire.ogg",
		fallbackId = 140277245983305,
		volume = 0.86,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 120,
	},
	enemyEvade = {
		file = "enemy-evade.ogg",
		fallbackId = 130555831799989,
		volume = 0.54,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 75,
	},

	-- =========================================================================
	-- Specialist & Gothic enemies
	-- =========================================================================
	-- Portador de Pólvora (`exploder`)
	enemyExploderFuse = {
		file = "enemy-exploder-fuse.ogg",
		fallbackId = 9117060347,
		volume = 0.65,
		pitch = 1.1,
		pitchSpread = 0.05,
		maxDistance = 90,
		maxDuration = 0.8,
	},
	enemyExploderBlast = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.85,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 120,
	},
	-- Coloso (`grabber`)
	enemyGrabberWindup = {
		file = "enemy-grabber-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.65,
		pitch = 1.15,
		pitchSpread = 0.05,
		maxDistance = 85,
		maxDuration = 0.55,
	},
	enemyGrabberGrab = {
		file = "enemy-grabber-grab.ogg",
		fallbackId = 9116701240,
		volume = 0.75,
		pitch = 0.9,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	enemyGrabberEscape = {
		file = "enemy-grabber-escape.ogg",
		fallbackId = 9125415441,
		volume = 0.7,
		pitch = 1.15,
		pitchSpread = 0.05,
		maxDistance = 80,
		maxDuration = 0.45,
	},
	enemyRushImpact = {
		file = "enemy-rush-impact.ogg",
		fallbackId = 138533090376585,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 105,
	},
	-- Artillero (`area`)
	enemyAreaLaunch = {
		file = "enemy-area-launch.ogg",
		fallbackId = 71286443122760,
		volume = 0.66,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 105,
	},
	enemyAreaDetonate = {
		file = "enemy-area-detonate.ogg",
		fallbackId = 138533090376585,
		volume = 0.74,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 110,
	},
	-- Flagelante de Tormenta / Voltaico (`contact`)
	enemyContactSurge = {
		file = "enemy-contact-surge.ogg",
		fallbackId = 9117060347,
		volume = 0.62,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	enemyContactZap = {
		file = "enemy-contact-zap.ogg",
		fallbackId = 109675024264804,
		volume = 0.64,
		pitch = 1.0,
		pitchSpread = 0.08,
		maxDistance = 75,
	},
	-- Predicador de Reliquias (`preacher`)
	enemyPreacherCharge = {
		file = "enemy-preacher-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.58,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 95,
	},
	enemyPreacherBuff = {
		file = "enemy-preacher-buff.ogg",
		fallbackId = 7381723941,
		volume = 0.72,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 100,
	},
	enemyRelicShieldBreak = {
		file = "enemy-relic-shield-break.ogg",
		fallbackId = 109675024264804,
		volume = 0.7,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	-- Centinela Gárgola (`gargoyle`)
	enemyGargoyleDive = {
		file = "enemy-gargoyle-dive.ogg",
		fallbackId = 130555831799989,
		volume = 0.7,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 95,
	},
	enemyGargoyleImpact = {
		file = "enemy-gargoyle-impact.ogg",
		fallbackId = 126976659766267,
		volume = 0.76,
		pitch = 1.0,
		pitchSpread = 0.06,
		maxDistance = 95,
	},
	enemyGargoyleFire = {
		file = "enemy-gargoyle-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.54,
		pitch = 1.0,
		pitchSpread = 0.07,
		maxDistance = 95,
	},
	-- Carcelero de Cadenas (`jailer`)
	enemyJailerWindup = {
		file = "enemy-jailer-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.68,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 95,
	},
	enemyJailerThrow = {
		file = "enemy-jailer-throw.ogg",
		fallbackId = 126976659766267,
		volume = 0.72,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 95,
	},
	enemyJailerHook = {
		file = "enemy-jailer-hook.ogg",
		fallbackId = 9116701240,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 95,
	},
	-- Inquisidor Sombrío (`inquisitor`)
	enemyInquisitorVanish = {
		file = "enemy-inquisitor-vanish.ogg",
		fallbackId = 130555831799989,
		volume = 0.66,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 90,
	},
	enemyInquisitorSlash = {
		file = "enemy-inquisitor-slash.ogg",
		fallbackId = 126976659766267,
		volume = 0.68,
		pitch = 1.0,
		pitchSpread = 0.07,
		maxDistance = 85,
	},
	-- Sabueso Autómata (`hound`)
	enemyHoundBite = {
		file = "enemy-hound-bite.ogg",
		fallbackId = 126976659766267,
		volume = 0.64,
		pitch = 1.0,
		pitchSpread = 0.08,
		maxDistance = 75,
	},

	-- =========================================================================
	-- Bosses (Oh, My, Gon, OhMyGon)
	-- =========================================================================
	bossOhEntry = {
		file = "boss-oh-entry.ogg",
		fallbackId = 9116701240,
		volume = 0.92,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	bossMyEntry = {
		file = "boss-my-entry.ogg",
		fallbackId = 109675024264804,
		volume = 0.88,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	bossGonEntry = {
		file = "boss-gon-entry.ogg",
		fallbackId = 9117060347,
		volume = 0.9,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	bossOhMyGonEntry = {
		file = "boss-ohmygon-entry.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 150,
	},
	bossPhaseShift = {
		file = "boss-phase-shift.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 150,
	},
	bossOhVictory = {
		file = "run-victory.ogg",
		fallbackId = 100288208393628,
		volume = 0.88,
		pitch = 1.0,
		pitchSpread = 0.01,
		maxDistance = 140,
	},
	-- Boss Oh attacks
	bossOhConeWindup = {
		file = "boss-oh-cone-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.8,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 125,
	},
	bossOhConeSmash = {
		file = "boss-oh-cone-smash.ogg",
		fallbackId = 138533090376585,
		volume = 0.92,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 135,
	},
	bossOhLeapLaunch = {
		file = "boss-oh-leap-launch.ogg",
		fallbackId = 130555831799989,
		volume = 0.84,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 125,
	},
	bossOhLeapLand = {
		file = "boss-oh-leap-land.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 140,
	},
	bossOhNovaCharge = {
		file = "boss-oh-nova-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.76,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 130,
	},
	bossOhNovaFire = {
		file = "boss-oh-nova-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 135,
	},
	-- Boss My attacks
	bossMyDashWindup = {
		file = "boss-my-dash-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.76,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 125,
	},
	bossMyDash = {
		file = "boss-my-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 125,
	},
	bossMySweepCharge = {
		file = "boss-my-sweep-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.74,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 130,
	},
	bossMySweep = {
		file = "boss-my-sweep.ogg",
		fallbackId = 140277245983305,
		volume = 0.88,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 135,
	},
	bossMyBlades = {
		file = "boss-my-blades.ogg",
		fallbackId = 71286443122760,
		volume = 0.76,
		pitch = 1.0,
		pitchSpread = 0.05,
		maxDistance = 125,
	},
	-- Boss Gon attacks
	bossGonGravityCharge = {
		file = "boss-gon-gravity-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.76,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 130,
	},
	bossGonGravityStart = {
		file = "boss-gon-gravity-start.ogg",
		fallbackId = 9117060347,
		volume = 0.74,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 130,
	},
	bossGonGravityBlast = {
		file = "boss-gon-gravity-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.92,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 140,
	},
	bossGonShockRing = {
		file = "boss-gon-shock-ring.ogg",
		fallbackId = 138533090376585,
		volume = 0.84,
		pitch = 1.0,
		pitchSpread = 0.04,
		maxDistance = 140,
	},

	-- =========================================================================
	-- Run flow, Revive & UI
	-- =========================================================================
	-- North Blast Door / Cathedral Gate unlock when a room is cleared.
	doorOpen = {
		file = "door-open.ogg",
		fallbackId = 7381723941,
		volume = 0.82,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 120,
	},
	-- Squad wipe / defeat stinger.
	runDefeat = {
		file = "run-defeat.ogg",
		fallbackId = 9116701240,
		volume = 0.86,
		pitch = 1.0,
		pitchSpread = 0.01,
		maxDistance = 140,
	},
	-- Co-op Downed, channeling start, and 5 s Ally Revive cues.
	playerDowned = {
		file = "player-downed.ogg",
		fallbackId = 138533090376585,
		volume = 0.78,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 120,
	},
	reviveChannel = {
		file = "revive-channel.ogg",
		fallbackId = 7381723941,
		volume = 0.6,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 80,
	},
	playerRevived = {
		file = "player-revived.ogg",
		fallbackId = 100288208393628,
		volume = 0.85,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 120,
	},
	-- Upgrade card pick confirmation chime.
	upgradePick = {
		file = "ui-upgrade-pick.ogg",
		fallbackId = 100288208393628,
		volume = 0.68,
		pitch = 1.0,
		pitchSpread = 0.03,
		maxDistance = 60,
	},
	-- Subtle 2D UI interactions.
	uiClick = {
		file = "ui-click.ogg",
		fallbackId = 9119072674,
		volume = 0.42,
		pitch = 1.0,
		pitchSpread = 0.04,
	},
	uiOfferOpen = {
		file = "ui-offer-open.ogg",
		fallbackId = 7381723941,
		volume = 0.5,
		pitch = 1.0,
		pitchSpread = 0.02,
	},
	uiReplaceMode = {
		file = "ui-replace-mode.ogg",
		fallbackId = 109675024264804,
		volume = 0.52,
		pitch = 1.0,
		pitchSpread = 0.02,
	},
	uiInvite = {
		file = "ui-invite.ogg",
		fallbackId = 100288208393628,
		volume = 0.58,
		pitch = 1.0,
		pitchSpread = 0.02,
	},
} :: { [string]: SfxSpec }

local ExtraSfx = require(script.Parent.AudioExtra)
for cue, spec in pairs(ExtraSfx :: any) do
	Config.SFX[cue] = spec
end

-- Fallback lifetime for a temporary 3D sound anchor when `Sound.Ended` never fires (e.g. a muted
-- or slow-loading asset). Keeps Terrain from accumulating orphaned Attachments.
Config.SFX_MAX_CLEANUP_SECONDS = 4
Config.SFX_FADE_OUT_SECONDS = 0.08
-- Minimum interval between `playerHurt` cues per player so rapid DoT ticks do not stack audio.
Config.PLAYER_HURT_SFX_COOLDOWN = 0.22

-- Temporary looped combat soundtrack for playtesting. Uses `assets/bgm-complex.ogg` automatically
-- once uploaded into `Assets/AssetIds.json`, falling back to a public Creator Store combat track
-- in unpublished local Studio sessions.
Config.BGM = {
	file = "bgm-complex.mp3",
	fallbackId = 1839300971,
	volume = 0.28,
	pitch = 1.0,
} :: SfxSpec

return Config
