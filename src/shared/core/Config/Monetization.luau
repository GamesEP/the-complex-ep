--!strict
-- What is sold for Robux (plans/gdd/progression.md, roadmap RP-34). The ids are per universe, in
-- `Config.ENV_IDS`; no price is written here, because Roblox's differs by player.
-- See docs/monetization.md.
local Config = {}

-- `idKey` is the product's key in `Config.ENV_IDS`.
-- `shown` holds the numbers of its text (`product.<id>.effect`), from the ones applied.
export type ProductDef = { idKey: string, shown: { [string]: number }? }

export type BlessingDef = { slot: string, stats: { [string]: number } }

-- A group has one blessing of each kind per run.
Config.BLESSING_SLOTS = { "combat", "fortune" }

-- What each group blessing adds to everyone for one run. A combat one uses the stats of
-- `Config/Progression` and equals one Común card; `payout` is a fraction of the base payout.
local BLESSINGS: { [string]: BlessingDef } = {
	edge = { slot = "combat", stats = { damage = 0.20 } },
	bulwark = { slot = "combat", stats = { maxHealth = 25 } },
	wind = { slot = "combat", stats = { speed = 0.12 } },
	fortune = { slot = "fortune", stats = { payout = 0.5 } },
}
Config.BLESSINGS = BLESSINGS

Config.ASH_BOOST_SECONDS = 3600
-- A fraction of the base payout, for its buyer only.
Config.ASH_BOOST_PAYOUT = 1

local function percent(fraction: number): number
	return math.round(fraction * 100)
end

Config.PRODUCT_ORDER = { "groupRevive", "edge", "bulwark", "wind", "fortune", "ashBoost" }

-- A product that is also in `BLESSINGS` is saved as charges under its name here: renaming one takes
-- the charges away from whoever bought them.
Config.PRODUCTS = {
	groupRevive = {
		idKey = "PRODUCT_GROUP_REVIVE",
	},
	edge = {
		idKey = "PRODUCT_BLESSING_EDGE",
		shown = { v = percent(BLESSINGS.edge.stats.damage) },
	},
	bulwark = {
		idKey = "PRODUCT_BLESSING_BULWARK",
		shown = { v = BLESSINGS.bulwark.stats.maxHealth },
	},
	wind = {
		idKey = "PRODUCT_BLESSING_WIND",
		shown = { v = percent(BLESSINGS.wind.stats.speed) },
	},
	fortune = {
		idKey = "PRODUCT_BLESSING_FORTUNE",
		shown = { v = percent(BLESSINGS.fortune.stats.payout) },
	},
	ashBoost = {
		idKey = "PRODUCT_ASH_BOOST",
		shown = { v = percent(Config.ASH_BOOST_PAYOUT), minutes = Config.ASH_BOOST_SECONDS / 60 },
	},
} :: { [string]: ProductDef }

-- How many delivered purchase ids a profile remembers. Roblox can send one again long after.
Config.PURCHASE_IDS_KEPT = 200

return Config
