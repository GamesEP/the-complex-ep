--!strict
-- Infusiones y Dúos (plans/gdd/systems.md "Infusiones", roadmap CD-09). An infusion changes how one
-- basic action behaves (attack, dash or parry); a Dúo modifies two families the player already
-- carries. The pure rules are shared/features/upgrades/Infusions.luau; the effects are
-- server/features/combat/CombatService/CombatInfusions.luau.
local Config = {}

export type InfusionSlot = "attack" | "dash" | "parry"
export type InfusionFamily = "frost" | "plague" | "storm" | "relic"

export type InfusionDef = {
	id: string,
	family: InfusionFamily,
	slot: InfusionSlot,
}

export type DuoDef = {
	id: string,
	families: { InfusionFamily },
}

Config.INFUSION_SLOTS = { "attack", "dash", "parry" } :: { InfusionSlot }

Config.INFUSION_FAMILIES = {
	frost = { color = Color3.fromRGB(120, 215, 255) },
	plague = { color = Color3.fromRGB(130, 235, 80) },
	storm = { color = Color3.fromRGB(170, 130, 255) },
	relic = { color = Color3.fromRGB(255, 225, 150) },
} :: { [string]: { color: Color3 } }

Config.INFUSIONS = {
	{
		id = "inf_frost_attack",
		family = "frost",
		slot = "attack",
	},
	{
		id = "inf_frost_dash",
		family = "frost",
		slot = "dash",
	},
	{
		id = "inf_frost_parry",
		family = "frost",
		slot = "parry",
	},
	{
		id = "inf_plague_attack",
		family = "plague",
		slot = "attack",
	},
	{
		id = "inf_plague_dash",
		family = "plague",
		slot = "dash",
	},
	{
		id = "inf_plague_parry",
		family = "plague",
		slot = "parry",
	},
	{
		id = "inf_storm_attack",
		family = "storm",
		slot = "attack",
	},
	{
		id = "inf_storm_dash",
		family = "storm",
		slot = "dash",
	},
	{
		id = "inf_storm_parry",
		family = "storm",
		slot = "parry",
	},
	{
		id = "inf_relic_attack",
		family = "relic",
		slot = "attack",
	},
	{
		id = "inf_relic_dash",
		family = "relic",
		slot = "dash",
	},
	{
		id = "inf_relic_parry",
		family = "relic",
		slot = "parry",
	},
} :: { InfusionDef }

Config.INFUSION_DUOS = {
	{
		id = "duo_frost_storm",
		families = { "frost", "storm" },
	},
	{
		id = "duo_frost_plague",
		families = { "frost", "plague" },
	},
	{
		id = "duo_frost_relic",
		families = { "frost", "relic" },
	},
	{
		id = "duo_plague_storm",
		families = { "plague", "storm" },
	},
	{ id = "duo_plague_relic", families = { "plague", "relic" } },
	{
		id = "duo_storm_relic",
		families = { "storm", "relic" },
	},
} :: { DuoDef }

-- How many infusion cards (and eligible Dúos) join a room offer's candidate pool, so infusions are
-- common without crowding out abilities and stats.
Config.INFUSION_CARDS_PER_ROLL = 2

-- Effect numbers (proposed, tune by playing).
Config.INFUSION_FROST_SLOW = 0.55
Config.INFUSION_FROST_SLOW_SECONDS = 1.6
Config.INFUSION_FROST_PARRY_SLOW = 0.15
Config.INFUSION_FROST_PARRY_SECONDS = 1.2
Config.INFUSION_POISON_DPS = 4
Config.INFUSION_POISON_SECONDS = 3
Config.INFUSION_POISON_TICK = 0.5
Config.INFUSION_STORM_CHAIN_TARGETS = 2
Config.INFUSION_STORM_CHAIN_RANGE = 12
Config.INFUSION_STORM_DAMAGE = 9
Config.INFUSION_STORM_PARRY_TARGETS = 3
Config.INFUSION_STORM_PARRY_DAMAGE = 15
Config.INFUSION_DASH_RADIUS = 7
Config.INFUSION_PARRY_RADIUS = 9
Config.INFUSION_RELIC_DEFENSE_SECONDS = 1.5
Config.INFUSION_RELIC_PARRY_HEAL = 6
Config.INFUSION_RELIC_SQUAD_RADIUS = 24
Config.INFUSION_DUO_MULT = 2
Config.INFUSION_DUO_RELIC_RADIUS = 8
Config.INFUSION_DUO_ZAP_DAMAGE = 15
Config.INFUSION_DUO_LEECH_HEAL = 1

return Config
