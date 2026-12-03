-- The nine active abilities a player drafts and levels through the run's 1-of-3 upgrade choices
-- (plans/gdd/systems.md), and the tunables of each. Every number here is a starting value to tune
-- by playing. See docs/abilities.md.
local Combat = require(script.Parent.Combat)

local Config = {}

export type AbilityDef = {
	name: string,
	cooldown: number,
	-- The player attribute holding the server-time this ability is ready again. The three original
	-- abilities keep the names they already had, so nothing that reads them had to change.
	readyAttribute: string,
	color: Color3,
	-- Letter drawn on the HUD tile for abilities that have no bespoke emblem yet.
	glyph: string?,
}

Config.ABILITIES = {
	spin = {
		name = "Torbellino",
		cooldown = Combat.SPIN_COOLDOWN,
		readyAttribute = "SpinReadyAt",
		color = Color3.fromRGB(255, 210, 65),
	},
	stinger = {
		name = "Estocada",
		cooldown = Combat.STINGER_COOLDOWN,
		readyAttribute = "StingerReadyAt",
		color = Color3.fromRGB(255, 110, 70),
	},
	overdrive = {
		name = "Corte Final",
		cooldown = Combat.OVERDRIVE_COOLDOWN,
		readyAttribute = "OverDriveReadyAt",
		color = Color3.fromRGB(215, 110, 255),
	},
	taunt = {
		name = "Rugido",
		cooldown = 7.5,
		readyAttribute = "TauntReadyAt",
		color = Color3.fromRGB(255, 145, 45),
		glyph = "!",
	},
	bulwark = {
		name = "Coraza",
		cooldown = 9,
		readyAttribute = "BulwarkReadyAt",
		color = Color3.fromRGB(85, 200, 255),
		glyph = "C",
	},
	execute = {
		name = "Vórtice",
		cooldown = 4.9,
		readyAttribute = "ExecuteReadyAt",
		color = Color3.fromRGB(255, 65, 130),
		glyph = "V",
	},
	healPulse = {
		name = "Santuario",
		cooldown = 10.5,
		readyAttribute = "HealPulseReadyAt",
		color = Color3.fromRGB(70, 245, 145),
		glyph = "+",
	},
	protectField = {
		name = "Barrera",
		cooldown = 10.5,
		readyAttribute = "ProtectFieldReadyAt",
		color = Color3.fromRGB(75, 225, 255),
		glyph = "B",
	},
	shockwave = {
		name = "Repulsión",
		cooldown = 6.75,
		readyAttribute = "ShockwaveReadyAt",
		color = Color3.fromRGB(205, 165, 255),
		glyph = "~",
	},
} :: { [string]: AbilityDef }

-- Rugido (taunt): primal war cry that stuns every enemy in radius (interrupting windups/grabs)
-- and grants the caster a +50% damage buff (`DamageBuffUntil`, scaled by ability level).
Config.TAUNT_RADIUS = 22
Config.TAUNT_DAMAGE_BUFF_DURATION = 6.0
Config.TAUNT_STUN_DURATION = 2.6
Config.TAUNT_DAMAGE = 8

-- Coraza (bulwark): personal tempered-bronze armor buff cutting ALL incoming damage by 50%.
Config.BULWARK_DURATION = 5.5
Config.BULWARK_REDUCTION = 0.50

-- Vórtice (execute): throws twin spinning daggers out and curves them back to
-- the player's live position, slicing enemies on both the outbound and return passes.
Config.BOOMERANG_RANGE = 30
Config.BOOMERANG_OUT_SECONDS = 0.42
Config.BOOMERANG_RETURN_SECONDS = 0.45
Config.BOOMERANG_HIT_RADIUS = 3.2
Config.BOOMERANG_OUT_DAMAGE = 24
Config.BOOMERANG_RETURN_DAMAGE = 28
Config.EXECUTE_THRESHOLD = 0.35
Config.EXECUTE_MULTIPLIER = 1.6

-- Santuario (healPulse): persistent 10 s floor zone healing every player inside.
Config.HEAL_ZONE_DURATION = 10
Config.HEAL_ZONE_RADIUS = 13
Config.HEAL_ZONE_TICK_SECONDS = 0.5
Config.HEAL_ZONE_HEAL_PER_SECOND = 14
Config.HEAL_ZONE_INITIAL_BURST = 12

-- Barrera (protectField): team-wide 100%-absorbing stained-glass barrier with its own HP pool
-- (`PROTECT_BARRIER_HP`, scaled by ability level) that keeps enemies outside `PROTECT_BARRIER_RADIUS`.
Config.PROTECT_BUFF_DURATION = 8
Config.PROTECT_BUFF_REDUCTION = 1.0
Config.PROTECT_BARRIER_HP = 70
Config.PROTECT_BARRIER_RADIUS = 6.2

-- Repulsión (shockwave): damages, pushes back, and stuns every enemy around the caster.
Config.SHOCKWAVE_RADIUS = 15
Config.SHOCKWAVE_DAMAGE = 16
Config.SHOCKWAVE_PUSH_DISTANCE = 11
Config.SHOCKWAVE_PUSH_SECONDS = 0.25
Config.SHOCKWAVE_STUN_DURATION = 2.4
Config.SHOCKWAVE_SLOW_FACTOR = 0.55
Config.SHOCKWAVE_SLOW_SECONDS = 4.0

return Config
