--!strict
-- Combat, enemy, boss, run, revive, and UI sound effects.
--
-- Each cue names a custom Vorbis file in `assets/` (uploaded by `make sync-assets` into
-- `Assets/AssetIds.json`) and a verified public Creator Store `fallbackId` so local Studio runs
-- are audible before Open Cloud upload is configured. Once `Assets.id(file)` is non-zero, the
-- custom file wins automatically.
--
-- Cues marked `-- Target: <name>.ogg` currently share one of the 19 uploaded base `.ogg` files
-- with differentiated pitch/volume/duration so every event is already semantically decoupled in
-- code; dropping a dedicated `.ogg` later is a one-line `file` swap here. See docs/combat.md.
local Config = {}

export type SfxSpec = {
	file: string,
	fallbackId: number,
	volume: number,
	pitch: number,
	pitchSpread: number?,
	stepPitch: number?,
	maxDistance: number?,
	-- Cuts long fallback samples cleanly (e.g. a melee windup telegraph) before the strike lands.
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
	-- Target: player-double-jump.ogg
	doubleJump = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.55,
		pitch = 1.55,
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
	-- Target: player-hurt.ogg
	playerHurt = {
		file = "player-hit.ogg",
		fallbackId = 9119072660,
		volume = 0.62,
		pitch = 0.72,
		pitchSpread = 0.05,
		maxDistance = 65,
		maxDuration = 0.3,
	},
	-- Hard stagger / stun landed on the player (slam, rush, chain).
	-- Target: player-stunned.ogg
	playerStunned = {
		file = "enemy-grabber-grab.ogg",
		fallbackId = 9116701240,
		volume = 0.65,
		pitch = 1.35,
		pitchSpread = 0.04,
		maxDistance = 70,
		maxDuration = 0.4,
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
	-- Target: ability-stinger.ogg
	abilityStinger = {
		file = "player-attack-heavy.ogg",
		fallbackId = 140277245983305,
		volume = 0.82,
		pitch = 1.28,
		pitchSpread = 0.04,
		maxDistance = 90,
	},
	-- Corte Final (`overdrive`): brief lock-on channel before the 3 dimensional cuts.
	-- Target: ability-overdrive-charge.ogg
	abilityOverdriveCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.68,
		pitch = 1.24,
		pitchSpread = 0.02,
		maxDistance = 100,
		maxDuration = 0.65,
	},
	-- Corte Final (`overdrive`): each of the 3 escalating dimensional cuts (`step = 1..3`).
	-- Target: ability-overdrive-slash.ogg
	abilityOverdriveSlash = {
		file = "player-heavy-attack.ogg",
		fallbackId = 140277245983305,
		volume = 0.9,
		pitch = 1.05,
		pitchSpread = 0.03,
		stepPitch = 0.14,
		maxDistance = 115,
	},
	-- Rugido (`taunt`): primal acoustic war-cry stunning nearby enemies & granting +50% damage.
	-- Target: ability-taunt.ogg
	abilityTaunt = {
		file = "enemy-grabber-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.82,
		pitch = 0.78,
		pitchSpread = 0.03,
		maxDistance = 105,
		maxDuration = 0.6,
	},
	-- Coraza (`bulwark`): tempered-bronze second skin activation.
	-- Target: ability-bulwark.ogg
	abilityBulwark = {
		file = "player-block.ogg",
		fallbackId = 9119072674,
		volume = 0.82,
		pitch = 0.78,
		pitchSpread = 0.03,
		maxDistance = 85,
	},
	-- Vórtice (`execute`): twin boomerang blades cast.
	-- Target: ability-vortex.ogg
	abilityVortex = {
		file = "player-spin.ogg",
		fallbackId = 74127269441035,
		volume = 0.72,
		pitch = 1.42,
		pitchSpread = 0.04,
		maxDistance = 90,
		maxDuration = 0.45,
	},
	-- Santuario (`healPulse`): persistent healing sanctuary cast.
	-- Target: ability-sanctuary.ogg
	abilitySanctuary = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.78,
		pitch = 0.94,
		pitchSpread = 0.03,
		maxDistance = 95,
	},
	-- Barrera (`protectField`): cathedral stained-glass dome cast.
	-- Target: ability-barrier.ogg
	abilityBarrier = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.78,
		pitch = 1.32,
		pitchSpread = 0.03,
		maxDistance = 100,
	},
	-- Barrera absorbing an incoming blow or projectile on its stained-glass facets.
	-- Target: ability-barrier-hit.ogg
	abilityBarrierHit = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.62,
		pitch = 1.48,
		pitchSpread = 0.06,
		maxDistance = 85,
		maxDuration = 0.32,
	},
	-- Barrera shattering when its shield HP pool breaks.
	-- Target: ability-barrier-break.ogg
	abilityBarrierBreak = {
		file = "enemy-grabber-escape.ogg",
		fallbackId = 9125415441,
		volume = 0.88,
		pitch = 0.76,
		pitchSpread = 0.04,
		maxDistance = 105,
	},
	-- Repulsión / Descarga (`shockwave`): thunderbolt & radial shove shockwave.
	-- Target: ability-shockwave.ogg
	abilityShockwave = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.85,
		pitch = 1.32,
		pitchSpread = 0.04,
		maxDistance = 110,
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
	-- Target: enemy-spin.ogg
	enemySpinActive = {
		file = "player-spin.ogg",
		fallbackId = 74127269441035,
		volume = 0.62,
		pitch = 0.86,
		pitchSpread = 0.05,
		maxDistance = 85,
	},
	-- Centinela Espada: Paso Fantasma charge & dash-hops.
	-- Target: enemy-phantom-charge.ogg
	enemyPhantomCharge = {
		file = "enemy-melee-windup.ogg",
		fallbackId = 9118270242,
		volume = 0.52,
		pitch = 1.95,
		pitchSpread = 0.05,
		maxDistance = 85,
		maxDuration = 0.45,
	},
	-- Target: enemy-phantom-hop.ogg
	enemyPhantomHop = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.58,
		pitch = 1.55,
		pitchSpread = 0.07,
		maxDistance = 80,
	},
	-- Centinela Maza: heavy overhead windup & seismic ground slam.
	-- Target: enemy-slam-windup.ogg
	enemySlamWindup = {
		file = "enemy-melee-windup.ogg",
		fallbackId = 9118270242,
		volume = 0.52,
		pitch = 1.05,
		pitchSpread = 0.04,
		maxDistance = 85,
		maxDuration = 0.55,
	},
	-- Target: enemy-slam-impact.ogg
	enemySlamImpact = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.82,
		pitch = 0.78,
		pitchSpread = 0.05,
		maxDistance = 115,
	},
	-- Centinela Hacha: battle-axe throw, ground embed, and pickup.
	-- Target: enemy-axe-throw.ogg
	enemyAxeThrow = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.7,
		pitch = 0.78,
		pitchSpread = 0.06,
		maxDistance = 90,
	},
	-- Target: enemy-axe-embed.ogg
	enemyAxeEmbed = {
		file = "player-block.ogg",
		fallbackId = 9119072674,
		volume = 0.55,
		pitch = 0.68,
		pitchSpread = 0.05,
		maxDistance = 80,
	},
	-- Target: enemy-axe-pickup.ogg
	enemyAxePickup = {
		file = "player-block.ogg",
		fallbackId = 9119072674,
		volume = 0.48,
		pitch = 1.25,
		pitchSpread = 0.04,
		maxDistance = 70,
		maxDuration = 0.25,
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
	-- Target: enemy-shotgun-fire.ogg
	enemyShotgunFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.72,
		pitch = 0.68,
		pitchSpread = 0.06,
		maxDistance = 105,
	},
	-- Target: enemy-arcane-fire.ogg
	enemyArcaneFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.54,
		pitch = 1.38,
		pitchSpread = 0.06,
		maxDistance = 95,
	},
	-- Target: enemy-minigun-fire.ogg
	enemyMinigunFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.42,
		pitch = 1.62,
		pitchSpread = 0.08,
		maxDistance = 95,
		maxDuration = 0.22,
	},
	-- Target: enemy-beam-charge.ogg
	enemyBeamCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.55,
		pitch = 1.12,
		pitchSpread = 0.03,
		maxDistance = 100,
		maxDuration = 1.2,
	},
	-- Target: enemy-beam-fire.ogg
	enemyBeamFire = {
		file = "player-heavy-attack.ogg",
		fallbackId = 140277245983305,
		volume = 0.85,
		pitch = 1.35,
		pitchSpread = 0.04,
		maxDistance = 120,
	},
	-- Target: enemy-evade.ogg
	enemyEvade = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.48,
		pitch = 0.92,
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
	-- Target: enemy-rush-impact.ogg
	enemyRushImpact = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.8,
		pitch = 0.72,
		pitchSpread = 0.05,
		maxDistance = 105,
		maxDuration = 0.55,
	},
	-- Artillero (`area`)
	-- Target: enemy-area-launch.ogg
	enemyAreaLaunch = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.6,
		pitch = 0.72,
		pitchSpread = 0.06,
		maxDistance = 105,
	},
	-- Target: enemy-area-detonate.ogg
	enemyAreaDetonate = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.7,
		pitch = 1.18,
		pitchSpread = 0.06,
		maxDistance = 110,
	},
	-- Flagelante de Tormenta / Voltaico (`contact`)
	-- Target: enemy-contact-surge.ogg
	enemyContactSurge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.55,
		pitch = 1.42,
		pitchSpread = 0.05,
		maxDistance = 85,
		maxDuration = 0.55,
	},
	-- Target: enemy-contact-zap.ogg
	enemyContactZap = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.6,
		pitch = 1.55,
		pitchSpread = 0.08,
		maxDistance = 75,
		maxDuration = 0.28,
	},
	-- Predicador de Reliquias (`preacher`)
	-- Target: enemy-preacher-charge.ogg
	enemyPreacherCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.5,
		pitch = 1.62,
		pitchSpread = 0.03,
		maxDistance = 95,
		maxDuration = 0.8,
	},
	-- Target: enemy-preacher-buff.ogg
	enemyPreacherBuff = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.68,
		pitch = 0.74,
		pitchSpread = 0.04,
		maxDistance = 100,
	},
	-- Target: enemy-relic-shield-break.ogg
	enemyRelicShieldBreak = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.65,
		pitch = 1.35,
		pitchSpread = 0.05,
		maxDistance = 85,
		maxDuration = 0.35,
	},
	-- Centinela Gárgola (`gargoyle`)
	-- Target: enemy-gargoyle-dive.ogg
	enemyGargoyleDive = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.65,
		pitch = 0.76,
		pitchSpread = 0.05,
		maxDistance = 95,
	},
	-- Target: enemy-gargoyle-impact.ogg
	enemyGargoyleImpact = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.75,
		pitch = 0.82,
		pitchSpread = 0.06,
		maxDistance = 95,
	},
	-- Target: enemy-gargoyle-fire.ogg
	enemyGargoyleFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.48,
		pitch = 1.48,
		pitchSpread = 0.07,
		maxDistance = 95,
		maxDuration = 0.28,
	},
	-- Carcelero de Cadenas (`jailer`)
	-- Target: enemy-jailer-windup.ogg
	enemyJailerWindup = {
		file = "enemy-grabber-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.62,
		pitch = 1.42,
		pitchSpread = 0.04,
		maxDistance = 95,
		maxDuration = 0.55,
	},
	-- Target: enemy-jailer-throw.ogg
	enemyJailerThrow = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.68,
		pitch = 1.32,
		pitchSpread = 0.05,
		maxDistance = 95,
	},
	-- Target: enemy-jailer-hook.ogg
	enemyJailerHook = {
		file = "enemy-grabber-grab.ogg",
		fallbackId = 9116701240,
		volume = 0.78,
		pitch = 1.28,
		pitchSpread = 0.04,
		maxDistance = 95,
	},
	-- Inquisidor Sombrío (`inquisitor`)
	-- Target: enemy-inquisitor-vanish.ogg
	enemyInquisitorVanish = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.6,
		pitch = 0.66,
		pitchSpread = 0.05,
		maxDistance = 90,
	},
	-- Target: enemy-inquisitor-slash.ogg
	enemyInquisitorSlash = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.64,
		pitch = 1.42,
		pitchSpread = 0.07,
		maxDistance = 85,
	},
	-- Sabueso Autómata (`hound`)
	-- Target: enemy-hound-bite.ogg
	enemyHoundBite = {
		file = "enemy-melee-strike.ogg",
		fallbackId = 126976659766267,
		volume = 0.58,
		pitch = 1.55,
		pitchSpread = 0.08,
		maxDistance = 75,
		maxDuration = 0.28,
	},

	-- =========================================================================
	-- Bosses (Oh, My, Gon, OhMyGon)
	-- =========================================================================
	-- Target: boss-oh-entry.ogg
	bossOhEntry = {
		file = "enemy-grabber-grab.ogg",
		fallbackId = 9116701240,
		volume = 0.9,
		pitch = 0.62,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	-- Target: boss-my-entry.ogg
	bossMyEntry = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.85,
		pitch = 0.64,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	-- Target: boss-gon-entry.ogg
	bossGonEntry = {
		file = "enemy-exploder-fuse.ogg",
		fallbackId = 9117060347,
		volume = 0.88,
		pitch = 0.56,
		pitchSpread = 0.02,
		maxDistance = 140,
		maxDuration = 0.95,
	},
	-- Target: boss-ohmygon-entry.ogg
	bossOhMyGonEntry = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 0.52,
		pitchSpread = 0.02,
		maxDistance = 150,
	},
	-- Target: boss-phase-shift.ogg
	bossPhaseShift = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 0.6,
		pitchSpread = 0.02,
		maxDistance = 150,
	},
	-- Target: run-victory.ogg
	bossOhVictory = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.85,
		pitch = 1.0,
		pitchSpread = 0.02,
		maxDistance = 140,
	},
	-- Boss Oh attacks
	-- Target: boss-oh-cone-windup.ogg
	bossOhConeWindup = {
		file = "enemy-grabber-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.78,
		pitch = 0.72,
		pitchSpread = 0.03,
		maxDistance = 125,
		maxDuration = 0.75,
	},
	-- Target: boss-oh-cone-smash.ogg
	bossOhConeSmash = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.92,
		pitch = 0.66,
		pitchSpread = 0.03,
		maxDistance = 135,
	},
	-- Target: boss-oh-leap-launch.ogg
	bossOhLeapLaunch = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.82,
		pitch = 0.62,
		pitchSpread = 0.03,
		maxDistance = 125,
	},
	-- Target: boss-oh-leap-land.ogg
	bossOhLeapLand = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.95,
		pitch = 0.58,
		pitchSpread = 0.03,
		maxDistance = 140,
	},
	-- Target: boss-oh-nova-charge.ogg
	bossOhNovaCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.72,
		pitch = 0.64,
		pitchSpread = 0.02,
		maxDistance = 130,
		maxDuration = 0.95,
	},
	-- Target: boss-oh-nova-fire.ogg
	bossOhNovaFire = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.78,
		pitch = 0.64,
		pitchSpread = 0.04,
		maxDistance = 135,
	},
	-- Boss My attacks
	-- Target: boss-my-dash-windup.ogg
	bossMyDashWindup = {
		file = "enemy-grabber-windup.ogg",
		fallbackId = 9117060368,
		volume = 0.72,
		pitch = 1.55,
		pitchSpread = 0.03,
		maxDistance = 125,
		maxDuration = 0.55,
	},
	-- Target: boss-my-dash.ogg
	bossMyDash = {
		file = "player-dash.ogg",
		fallbackId = 130555831799989,
		volume = 0.8,
		pitch = 1.65,
		pitchSpread = 0.05,
		maxDistance = 125,
	},
	-- Target: boss-my-sweep-charge.ogg
	bossMySweepCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.68,
		pitch = 1.48,
		pitchSpread = 0.03,
		maxDistance = 130,
		maxDuration = 0.8,
	},
	-- Target: boss-my-sweep.ogg
	bossMySweep = {
		file = "player-heavy-attack.ogg",
		fallbackId = 140277245983305,
		volume = 0.88,
		pitch = 1.42,
		pitchSpread = 0.04,
		maxDistance = 135,
	},
	-- Target: boss-my-blades.ogg
	bossMyBlades = {
		file = "enemy-ranged-fire.ogg",
		fallbackId = 71286443122760,
		volume = 0.72,
		pitch = 1.52,
		pitchSpread = 0.05,
		maxDistance = 125,
	},
	-- Boss Gon attacks
	-- Target: boss-gon-gravity-charge.ogg
	bossGonGravityCharge = {
		file = "player-heavy-charge.ogg",
		fallbackId = 9117060347,
		volume = 0.72,
		pitch = 0.56,
		pitchSpread = 0.02,
		maxDistance = 130,
		maxDuration = 0.85,
	},
	-- Target: boss-gon-gravity-start.ogg
	bossGonGravityStart = {
		file = "enemy-exploder-fuse.ogg",
		fallbackId = 9117060347,
		volume = 0.7,
		pitch = 0.62,
		pitchSpread = 0.03,
		maxDistance = 130,
		maxDuration = 1.1,
	},
	-- Target: boss-gon-gravity-blast.ogg
	bossGonGravityBlast = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.92,
		pitch = 0.62,
		pitchSpread = 0.03,
		maxDistance = 140,
	},
	-- Target: boss-gon-shock-ring.ogg
	bossGonShockRing = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.82,
		pitch = 0.86,
		pitchSpread = 0.04,
		maxDistance = 140,
	},

	-- =========================================================================
	-- Run flow, Revive & UI
	-- =========================================================================
	-- North Blast Door / Cathedral Gate unlock when a room is cleared.
	-- Target: door-open.ogg
	doorOpen = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.75,
		pitch = 0.92,
		pitchSpread = 0.02,
		maxDistance = 120,
	},
	-- Squad wipe / defeat stinger.
	-- Target: run-defeat.ogg
	runDefeat = {
		file = "enemy-grabber-grab.ogg",
		fallbackId = 9116701240,
		volume = 0.82,
		pitch = 0.52,
		pitchSpread = 0.01,
		maxDistance = 140,
	},
	-- Co-op Downed, channeling start, and 5 s Ally Revive cues.
	-- Target: player-downed.ogg
	playerDowned = {
		file = "enemy-exploder-blast.ogg",
		fallbackId = 138533090376585,
		volume = 0.72,
		pitch = 0.65,
		pitchSpread = 0.03,
		maxDistance = 120,
		maxDuration = 0.6,
	},
	-- Target: revive-channel.ogg
	reviveChannel = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.52,
		pitch = 1.38,
		pitchSpread = 0.02,
		maxDistance = 80,
		maxDuration = 0.45,
	},
	-- Target: player-revived.ogg
	playerRevived = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.85,
		pitch = 1.18,
		pitchSpread = 0.03,
		maxDistance = 120,
	},
	-- Upgrade card pick confirmation chime.
	-- Target: ui-upgrade-pick.ogg
	upgradePick = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.65,
		pitch = 1.28,
		pitchSpread = 0.03,
		maxDistance = 60,
	},
	-- Subtle 2D UI interactions.
	-- Target: ui-click.ogg
	uiClick = {
		file = "player-block.ogg",
		fallbackId = 9119072674,
		volume = 0.28,
		pitch = 1.65,
		pitchSpread = 0.04,
		maxDuration = 0.14,
	},
	-- Target: ui-offer-open.ogg
	uiOfferOpen = {
		file = "drop-heal.ogg",
		fallbackId = 7381723941,
		volume = 0.36,
		pitch = 1.48,
		pitchSpread = 0.02,
		maxDuration = 0.28,
	},
	-- Target: ui-replace-mode.ogg
	uiReplaceMode = {
		file = "player-parry.ogg",
		fallbackId = 109675024264804,
		volume = 0.35,
		pitch = 1.6,
		pitchSpread = 0.02,
		maxDuration = 0.2,
	},
	-- Target: ui-invite.ogg
	uiInvite = {
		file = "drop-buff.ogg",
		fallbackId = 100288208393628,
		volume = 0.45,
		pitch = 1.45,
		pitchSpread = 0.02,
		maxDuration = 0.35,
	},
} :: { [string]: SfxSpec }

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
	file = "bgm-complex.ogg",
	fallbackId = 1839300971,
	volume = 0.28,
	pitch = 1.0,
} :: SfxSpec

return Config
