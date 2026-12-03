--!strict
-- Elite enemies: armour that holds off hitstun, plus one affix (plans/gdd/systems.md "Élites",
-- roadmap CD-02). The pure rules that read these are shared/features/enemies/Elites.luau.
local Config = {}

export type EliteAffixDef = {
	displayName: string,
	color: Color3,
	armorMult: number,
	speedMult: number,
	cadenceMult: number,
}

-- Elites per wave, by floor. Floor 1 is the warm-up and has none; Floor 2 gets one per room (in
-- its last wave), so the first elite a player meets is announced by the room's final push.
Config.ELITES_PER_FLOOR = {
	[1] = { perWave = 0, lastWaveOnly = false },
	[2] = { perWave = 1, lastWaveOnly = true },
	[3] = { perWave = 1, lastWaveOnly = false },
	[4] = { perWave = 1, lastWaveOnly = false },
	[5] = { perWave = 2, lastWaveOnly = false },
} :: { [number]: { perWave: number, lastWaveOnly: boolean } }

-- Extra elites per wave on these tiers, on any floor that already has elites.
Config.ELITE_HARD_BONUS = { hard = 1, deadzone = 1 } :: { [string]: number }

-- Swarm and one-shot kinds never roll elite: armour on a 12 HP Sabueso or a suicide runner is
-- either invisible or unfair. Bosses are excluded by `isBoss`, not by this list.
Config.ELITE_EXCLUDED_KINDS = { exploder = true, skeleton = true, hound = true } :: { [string]: boolean }

Config.ELITE_HEALTH_MULT = 1.8
-- Armour is this fraction of the elite's (already multiplied) health.
Config.ELITE_ARMOR_FRACTION = 0.6
-- How much armour a hit removes, as a multiple of its damage, by hit tier. Light combo hits chip;
-- the finisher and most abilities are "medium"; the charged heavy and the big abilities "heavy".
Config.ELITE_ARMOR_DAMAGE_MULT = { light = 1, medium = 2, heavy = 3 } :: { [string]: number }
-- A hard stun (parry, Rugido, Repulsión) on armour does not stun: it removes this fraction of the
-- maximum armour instead, and only stuns if that breaks it.
Config.ELITE_ARMOR_STUN_FRACTION = 0.5
Config.ELITE_ARMOR_BREAK_STUN = 2.5
-- Untouched for this long, the armour refills completely.
Config.ELITE_ARMOR_REGEN_DELAY = 4

Config.ELITE_AFFIXES = {
	armored = {
		displayName = "Blindado",
		color = Color3.fromRGB(255, 196, 72),
		armorMult = 2,
		speedMult = 1,
		cadenceMult = 1,
	},
	swift = {
		displayName = "Veloz",
		color = Color3.fromRGB(80, 220, 255),
		armorMult = 1,
		speedMult = 1.3,
		-- Recovery and cooldowns shrink; windups do not, so the telegraph stays readable (pillar 2).
		cadenceMult = 1.3,
	},
} :: { [string]: EliteAffixDef }
Config.ELITE_AFFIX_ORDER = { "armored", "swift" }

return Config
