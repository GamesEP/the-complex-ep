-- Medieval Hub Shop catalog & tunables (`plans/gdd/ui.md`).
-- Pure data: consumed by `ShopStore` and `HubShopUi` in the Lobby.

export type ShopCategory = "consumibles" | "reliquias" | "bendiciones"

export type ShopItemDef = {
	id: string,
	category: ShopCategory,
	price: number,
}

local Config = {}

Config.SHOP_STARTING_COINS = 250

Config.SHOP_CATEGORIES = {
	{ id = "todas" },
	{ id = "consumibles" },
	{ id = "reliquias" },
	{ id = "bendiciones" },
}

Config.SHOP_ITEMS = {
	{
		id = "elixir_carmesi",
		category = "consumibles",
		price = 45,
	},
	{
		id = "piedra_runica",
		category = "consumibles",
		price = 60,
	},
	{
		id = "sello_ceniza",
		category = "reliquias",
		price = 110,
	},
	{
		id = "tomo_relicario",
		category = "reliquias",
		price = 140,
	},
	{
		id = "bendicion_albor",
		category = "bendiciones",
		price = 95,
	},
	{
		id = "voto_centinela",
		category = "bendiciones",
		price = 175,
	},
} :: { ShopItemDef }

return Config
