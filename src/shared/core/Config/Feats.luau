--!strict
-- The Hazañas: goals met once, each paying a fixed amount of Cenizas (plans/gdd/progression.md, roadmap
-- RP-32). When one is met is shared/features/progression/Feats.luau.
local Config = {}

export type FeatDef = {
	-- Saved in every profile. Renaming one lets everybody earn it again.
	id: string,
	title: string,
	ask: string,
	-- In Cenizas. No extra multiplies it.
	reward: number,
	-- The key of its Roblox badge in `Config.ENV_IDS`.
	badgeKey: string?,
	-- How many times, for those that take more than one.
	target: number?,
}

-- "En grupo" is this many players taking part in the run at that moment.
Config.FEAT_GROUP_MIN = 2

-- In the order the screen shows them.
Config.FEATS = {
	{ id = "first_descent", title = "Primer Descenso", ask = "Superar la planta 1", reward = 50 },
	{ id = "fall_oh", title = "Caída de Oh", ask = "Derrotar a Oh", reward = 75 },
	{ id = "fall_my", title = "Caída de My", ask = "Derrotar a My", reward = 100 },
	{ id = "fall_gon", title = "Caída de Gon", ask = "Derrotar a Gon", reward = 125 },
	{
		id = "fortress_purged",
		title = "Fortaleza Purgada",
		ask = "Derrotar a OhMyGon",
		reward = 200,
		badgeKey = "BADGE_FORTRESS_PURGED",
	},
	{
		id = "dead_zone",
		title = "Zona Muerta",
		ask = "Completar una run en Zona Muerta",
		reward = 300,
		badgeKey = "BADGE_DEAD_ZONE",
	},
	{ id = "helping_hand", title = "Mano Amiga", ask = "Revivir a un compañero", reward = 50 },
	{
		id = "nobody_left_behind",
		title = "Nadie se Queda Atrás",
		ask = "Revivir a 25 compañeros en total",
		reward = 100,
		target = 25,
	},
	{
		id = "together_again",
		title = "Otra Vez Juntos",
		ask = "Jugar 3 runs seguidas con el mismo grupo",
		reward = 100,
		target = 3,
	},
	{
		id = "united_edge",
		title = "Filo Unido",
		ask = "Vencer a un jefe en grupo sin que nadie caiga",
		reward = 100,
	},
	{
		id = "full_company",
		title = "Compañía Completa",
		ask = "Completar una run en grupo de 4",
		reward = 150,
		badgeKey = "BADGE_FULL_COMPANY",
	},
	{
		id = "unbroken_oath",
		title = "Juramento Inquebrantable",
		ask = "Completar una run en grupo sin que nadie caiga",
		reward = 150,
		badgeKey = "BADGE_UNBROKEN_OATH",
	},
} :: { FeatDef }

return Config
