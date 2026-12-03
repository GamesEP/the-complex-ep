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
	title: string,
	effect: string,
}

export type DuoDef = {
	id: string,
	families: { InfusionFamily },
	title: string,
	effect: string,
}

Config.INFUSION_SLOTS = { "attack", "dash", "parry" } :: { InfusionSlot }

Config.INFUSION_FAMILIES = {
	frost = { displayName = "ESCARCHA", color = Color3.fromRGB(120, 215, 255) },
	plague = { displayName = "PESTE", color = Color3.fromRGB(130, 235, 80) },
	storm = { displayName = "TORMENTA", color = Color3.fromRGB(170, 130, 255) },
	relic = { displayName = "RELIQUIA", color = Color3.fromRGB(255, 225, 150) },
} :: { [string]: { displayName: string, color: Color3 } }

Config.INFUSIONS = {
	{
		id = "inf_frost_attack",
		family = "frost",
		slot = "attack",
		title = "Filo Helado",
		effect = "Tus golpes ralentizan",
	},
	{
		id = "inf_frost_dash",
		family = "frost",
		slot = "dash",
		title = "Estela Gélida",
		effect = "El Dash ralentiza alrededor",
	},
	{
		id = "inf_frost_parry",
		family = "frost",
		slot = "parry",
		title = "Parry Congelante",
		effect = "El parry congela cerca",
	},
	{
		id = "inf_plague_attack",
		family = "plague",
		slot = "attack",
		title = "Hoja Infecta",
		effect = "Tus golpes envenenan",
	},
	{
		id = "inf_plague_dash",
		family = "plague",
		slot = "dash",
		title = "Rastro Corrosivo",
		effect = "El Dash envenena alrededor",
	},
	{
		id = "inf_plague_parry",
		family = "plague",
		slot = "parry",
		title = "Nube Tóxica",
		effect = "El parry envenena cerca",
	},
	{
		id = "inf_storm_attack",
		family = "storm",
		slot = "attack",
		title = "Filo de Tormenta",
		effect = "El remate encadena rayos",
	},
	{
		id = "inf_storm_dash",
		family = "storm",
		slot = "dash",
		title = "Paso Relámpago",
		effect = "El Dash electrocuta cerca",
	},
	{
		id = "inf_storm_parry",
		family = "storm",
		slot = "parry",
		title = "Parry Voltaico",
		effect = "El parry dispara 3 rayos",
	},
	{
		id = "inf_relic_attack",
		family = "relic",
		slot = "attack",
		title = "Golpe Consagrado",
		effect = "El remate te da defensa",
	},
	{
		id = "inf_relic_dash",
		family = "relic",
		slot = "dash",
		title = "Paso Bendito",
		effect = "El Dash protege a un aliado",
	},
	{
		id = "inf_relic_parry",
		family = "relic",
		slot = "parry",
		title = "Parry Sagrado",
		effect = "El parry cura al grupo",
	},
} :: { InfusionDef }

Config.INFUSION_DUOS = {
	{
		id = "duo_frost_storm",
		families = { "frost", "storm" },
		title = "Ventisca Eléctrica",
		effect = "Rayos ×2 a ralentizados",
	},
	{
		id = "duo_frost_plague",
		families = { "frost", "plague" },
		title = "Gangrena Helada",
		effect = "Veneno ×2 a ralentizados",
	},
	{
		id = "duo_frost_relic",
		families = { "frost", "relic" },
		title = "Santuario Glacial",
		effect = "Reliquia también ralentiza",
	},
	{
		id = "duo_plague_storm",
		families = { "plague", "storm" },
		title = "Descarga Pútrida",
		effect = "Tus rayos envenenan",
	},
	{ id = "duo_plague_relic", families = { "plague", "relic" }, title = "Diezmo", effect = "Envenenar te cura" },
	{
		id = "duo_storm_relic",
		families = { "storm", "relic" },
		title = "Égida Voltaica",
		effect = "Reliquia también fulmina",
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
