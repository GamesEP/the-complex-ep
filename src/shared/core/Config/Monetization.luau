--!strict
-- What is sold for Robux (plans/gdd/progression.md, roadmap RP-34). The ids are per universe, in
-- `Config.ENV_IDS`; no price is written here, because Roblox's differs by player.
-- See docs/monetization.md.
local Config = {}

-- `idKey` is the product's key in `Config.ENV_IDS`.
export type ProductDef = { idKey: string, title: string, effect: string }

-- `name` is what its title is cut to where there is little room.
export type BlessingDef = { name: string, slot: string, stats: { [string]: number } }

-- A group has one blessing of each kind per run.
Config.BLESSING_SLOTS = { "combat", "fortune" }

-- What each group blessing adds to everyone for one run. A combat one uses the stats of
-- `Config/Progression` and equals one Común card; `payout` is a fraction of the base payout.
local BLESSINGS: { [string]: BlessingDef } = {
	edge = { name = "Filo", slot = "combat", stats = { damage = 0.20 } },
	bulwark = { name = "Baluarte", slot = "combat", stats = { maxHealth = 25 } },
	wind = { name = "Viento", slot = "combat", stats = { speed = 0.12 } },
	fortune = { name = "Fortuna", slot = "fortune", stats = { payout = 0.5 } },
}
Config.BLESSINGS = BLESSINGS

Config.ASH_BOOST_SECONDS = 3600
-- A fraction of the base payout, for its buyer only.
Config.ASH_BOOST_PAYOUT = 1

local function percent(fraction: number): string
	return `+{math.round(fraction * 100)}%`
end

Config.PRODUCT_ORDER = { "groupRevive", "edge", "bulwark", "wind", "fortune", "ashBoost" }

-- A product that is also in `BLESSINGS` is saved as charges under its name here: renaming one takes
-- the charges away from whoever bought them. The numbers in the texts are the ones applied.
Config.PRODUCTS = {
	groupRevive = {
		idKey = "PRODUCT_GROUP_REVIVE",
		title = "Revivir al grupo",
		effect = "Levanta a todo el grupo",
	},
	edge = {
		idKey = "PRODUCT_BLESSING_EDGE",
		title = "Bendición del Filo",
		effect = `{percent(BLESSINGS.edge.stats.damage)} de daño a todo el grupo, una run`,
	},
	bulwark = {
		idKey = "PRODUCT_BLESSING_BULWARK",
		title = "Bendición del Baluarte",
		effect = `+{BLESSINGS.bulwark.stats.maxHealth} de vida máxima a todo el grupo, una run`,
	},
	wind = {
		idKey = "PRODUCT_BLESSING_WIND",
		title = "Bendición del Viento",
		effect = `{percent(BLESSINGS.wind.stats.speed)} de velocidad a todo el grupo, una run`,
	},
	fortune = {
		idKey = "PRODUCT_BLESSING_FORTUNE",
		title = "Bendición de la Fortuna",
		effect = `{percent(BLESSINGS.fortune.stats.payout)} de Cenizas a todo el grupo, una run`,
	},
	ashBoost = {
		idKey = "PRODUCT_ASH_BOOST",
		title = "Impulso de Cenizas",
		effect = `{percent(Config.ASH_BOOST_PAYOUT)} de Cenizas para ti, {Config.ASH_BOOST_SECONDS / 60} minutos`,
	},
} :: { [string]: ProductDef }

-- How many delivered purchase ids a profile remembers. Roblox can send one again long after.
Config.PURCHASE_IDS_KEPT = 200

return Config
