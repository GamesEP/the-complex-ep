--!strict
-- What is sold for Robux (plans/gdd/progression.md, roadmap RP-34). The ids are per universe, in
-- `Config.ENV_IDS`; no price is written here, because Roblox's differs by player.
-- See docs/monetization.md.
local Config = {}

-- `idKey` is the product's key in `Config.ENV_IDS`.
export type ProductDef = { idKey: string, title: string, effect: string }

Config.PRODUCT_ORDER = { "groupRevive", "edge", "bulwark", "wind", "fortune", "ashBoost" }

-- Every product but `groupRevive` and `ashBoost` is a group blessing, saved as charges under its
-- name here: renaming one takes the charges away from whoever bought them.
Config.PRODUCTS = {
	groupRevive = {
		idKey = "PRODUCT_GROUP_REVIVE",
		title = "Revivir al grupo",
		effect = "Levanta a todo el grupo",
	},
	edge = {
		idKey = "PRODUCT_BLESSING_EDGE",
		title = "Bendición del Filo",
		effect = "+20% de daño a todo el grupo, una run",
	},
	bulwark = {
		idKey = "PRODUCT_BLESSING_BULWARK",
		title = "Bendición del Baluarte",
		effect = "+25 de vida máxima a todo el grupo, una run",
	},
	wind = {
		idKey = "PRODUCT_BLESSING_WIND",
		title = "Bendición del Viento",
		effect = "+12% de velocidad a todo el grupo, una run",
	},
	fortune = {
		idKey = "PRODUCT_BLESSING_FORTUNE",
		title = "Bendición de la Fortuna",
		effect = "+50% de Cenizas a todo el grupo, una run",
	},
	ashBoost = {
		idKey = "PRODUCT_ASH_BOOST",
		title = "Impulso de Cenizas",
		effect = "+100% de Cenizas para ti, 60 minutos",
	},
} :: { [string]: ProductDef }

-- How many delivered purchase ids a profile remembers. Roblox can send one again long after.
Config.PURCHASE_IDS_KEPT = 200

Config.ASH_BOOST_SECONDS = 3600

return Config
