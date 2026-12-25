-- Zero-pause 1-of-3 run upgrades (plans/gdd/systems.md, "Mejoras de run", plans/roadmap.md VS-15).
-- Everyone starts equal with the base sword and 0 active abilities (Pillar 1); every starter and
-- room-clear choice draws 3 distinct cards from this catalog.
local Config = {}

export type StatUpgradeDef = {
	id: string,
	title: string,
	-- `{v}` is replaced by the amount the card's rarity gives (`Rarity.statAmount`).
	effect: string,
	-- The amount is a fraction shown as a whole percent (0.2 -> "20").
	percent: boolean,
	stat: "maxHealth" | "damage" | "speed" | "cooldown" | "crit" | "lifeOnKill" | "heavyHaste" | "parryBonus",
	amount: number,
}

export type PassiveUpgradeDef = {
	id: string,
	title: string,
	effect: string,
	attribute: "HasDoubleJump" | "HasDoubleDash" | "HasDashBoost" | "HasSwiftDash" | "HasOvercharge",
}

Config.UPGRADE_CHOICES = 3

-- Card rarities (plans/gdd/systems.md "Mejoras de run", roadmap CD-06). `mult` scales a stat card's
-- amount; `levelGain` is how many levels an ability card adds (a new Épica/Legendaria ability enters
-- at level 2). Passive cards are binary and always Común. Starter offers are always Común too, so
-- every run still starts equal (pillar 1).
export type RarityDef = { displayName: string, color: Color3, mult: number, levelGain: number }
Config.UPGRADE_RARITY_ORDER = { "common", "rare", "epic", "legendary" }
Config.UPGRADE_RARITIES = {
	common = { displayName = "COMÚN", color = Color3.fromRGB(150, 154, 166), mult = 1, levelGain = 1 },
	rare = { displayName = "RARA", color = Color3.fromRGB(70, 146, 255), mult = 1.3, levelGain = 1 },
	epic = { displayName = "ÉPICA", color = Color3.fromRGB(176, 96, 255), mult = 1.6, levelGain = 2 },
	legendary = { displayName = "LEGENDARIA", color = Color3.fromRGB(255, 196, 60), mult = 2, levelGain = 2 },
} :: { [string]: RarityDef }
-- Percent weights per floor, in `UPGRADE_RARITY_ORDER`. Higher floors lean rarer.
Config.UPGRADE_RARITY_WEIGHTS = {
	[1] = { 70, 22, 7, 1 },
	[2] = { 62, 26, 10, 2 },
	[3] = { 55, 28, 13, 4 },
	[4] = { 48, 30, 16, 6 },
	[5] = { 40, 32, 20, 8 },
} :: { [number]: { number } }
Config.START_ABILITY_CHOICES = 3
Config.ABILITY_MAX_LEVEL = 4

-- Per-level active ability scaling (Lv.1 = 1.0x, Lv.2 = 1.25x, Lv.3 = 1.50x, Lv.4 = 1.75x dmg / 0.70x cd).
Config.ABILITY_LEVEL_DAMAGE_STEP = 0.25
Config.ABILITY_LEVEL_COOLDOWN_STEP = 0.10
-- Floor on cumulative cooldown multiplier so haste upgrades stay fast without zero-second spam.
Config.MIN_COOLDOWN_MULTIPLIER = 0.45

-- Build-defining synergy caps & movement passive multipliers (`HS-14`).
Config.CRIT_DAMAGE_MULTIPLIER = 1.6
Config.MAX_CRIT_CHANCE = 0.75
Config.MIN_HEAVY_CHARGE_MULT = 0.45
Config.PARRY_COUNTER_RADIUS = 12
Config.PARRY_COUNTER_BASE_DAMAGE = 24
Config.DASH_BOOST_DISTANCE_MULT = 1.25
Config.SWIFT_DASH_COOLDOWN_MULT = 0.75

-- Mid-air jump velocity for the Double Jump movement passive (matches Roblox JumpPower scale).
Config.DOUBLE_JUMP_POWER = 54

-- All 12 active abilities available in the roguelite 1-of-3 pool (with concise card copy).
Config.UPGRADE_ABILITY_ORDER = {
	"spin",
	"taunt",
	"bulwark",
	"stinger",
	"execute",
	"overdrive",
	"healPulse",
	"protectField",
	"shockwave",
	"lightLance",
	"frostSeal",
	"plagueScythe",
}

Config.UPGRADE_ABILITY_COPY = {
	spin = "Giro 360° cortante en área",
	taunt = "Rugido aturdidor y +50% daño",
	bulwark = "Coraza de bronce (-50% daño)",
	stinger = "Embestida perforante veloz",
	execute = "Dagas giratorias ida y vuelta",
	overdrive = "Corta a los 3 enemigos más cercanos",
	healPulse = "Santuario curativo de 10 s",
	protectField = "Barrera de vitral (100% escudo absorbente)",
	shockwave = "Empuje y rayos de tormenta (×6)",
	lightLance = "Lanza que atraviesa a todos en línea",
	frostSeal = "Sello que ralentiza a quien lo pisa",
	plagueScythe = "Corte ancho que envenena",
} :: { [string]: string }

-- Repeatable stat upgrades in the 1-of-3 pool.
Config.STAT_UPGRADES = {
	{
		id = "stat_hp",
		title = "Coraza Templada",
		effect = "+{v} Vida Máx. y cura",
		percent = false,
		stat = "maxHealth",
		amount = 25,
	},
	{
		id = "stat_dmg",
		title = "Filo Rúnico",
		effect = "+{v}% Daño total",
		percent = true,
		stat = "damage",
		amount = 0.20,
	},
	{
		id = "stat_spd",
		title = "Paso Alado",
		effect = "+{v}% Velocidad",
		percent = true,
		stat = "speed",
		amount = 0.12,
	},
	{
		id = "stat_cdr",
		title = "Ritmo Arcano",
		effect = "-{v}% Recargas",
		percent = true,
		stat = "cooldown",
		amount = 0.15,
	},
	{
		id = "stat_crit",
		title = "Estocada Letal",
		effect = "+{v}% Crítico (×1,6)",
		percent = true,
		stat = "crit",
		amount = 0.15,
	},
	{
		id = "stat_lifesteal",
		title = "Cáliz de Sangre",
		effect = "+{v} HP al eliminar",
		percent = false,
		stat = "lifeOnKill",
		amount = 8,
	},
	{
		id = "stat_heavy_haste",
		title = "Temple del Acero",
		effect = "-{v}% carga Pesado",
		percent = true,
		stat = "heavyHaste",
		amount = 0.20,
	},
	{
		id = "stat_parry",
		title = "Represalia Sagrada",
		effect = "Parry desata onda +{v}%",
		percent = true,
		stat = "parryBonus",
		amount = 0.40,
	},
} :: { StatUpgradeDef }

-- Unique movement passives (always active once picked; combine together and do not use an ability slot).
Config.PASSIVE_UPGRADES = {
	{
		id = "passive_double_jump",
		title = "Doble Salto",
		effect = "Salto giratorio en el aire",
		attribute = "HasDoubleJump",
	},
	{
		id = "passive_double_dash",
		title = "Doble Dash",
		effect = "2 cargas de Dash",
		attribute = "HasDoubleDash",
	},
	{
		id = "passive_dash_boost",
		title = "Zancada Sombría",
		effect = "+25% distancia Dash",
		attribute = "HasDashBoost",
	},
	{
		id = "passive_swift_dash",
		title = "Reflejos Ágiles",
		effect = "-25% recarga Dash",
		attribute = "HasSwiftDash",
	},
	-- CD-08: a passive, so it never competes with the 3 ability slots (plans/gdd/systems.md).
	{
		id = "passive_overcharge",
		title = "Sobrecarga",
		effect = "Se activa al llenar su medidor",
		attribute = "HasOvercharge",
	},
} :: { PassiveUpgradeDef }

return Config
