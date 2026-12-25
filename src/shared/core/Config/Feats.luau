--!strict
-- The Hazañas: goals met once, each paying a fixed amount of Cenizas (plans/gdd/progression.md, roadmap
-- RP-32). When one is met is shared/features/progression/Feats.luau.
local Config = {}

export type FeatDef = {
	-- Saved in every profile. Renaming one lets everybody earn it again.
	id: string,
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
	{ id = "first_descent", reward = 50 },
	{ id = "fall_oh", reward = 75 },
	{ id = "fall_my", reward = 100 },
	{ id = "fall_gon", reward = 125 },
	{
		id = "fortress_purged",
		reward = 200,
		badgeKey = "BADGE_FORTRESS_PURGED",
	},
	{
		id = "dead_zone",
		reward = 300,
		badgeKey = "BADGE_DEAD_ZONE",
	},
	{ id = "helping_hand", reward = 50 },
	{
		id = "nobody_left_behind",
		reward = 100,
		target = 25,
	},
	{
		id = "together_again",
		reward = 100,
		target = 3,
	},
	{
		id = "united_edge",
		reward = 100,
	},
	{
		id = "full_company",
		reward = 150,
		badgeKey = "BADGE_FULL_COMPANY",
	},
	{
		id = "unbroken_oath",
		reward = 150,
		badgeKey = "BADGE_UNBROKEN_OATH",
	},
} :: { FeatDef }

return Config
