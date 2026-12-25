-- Medieval Armory / Weapon Shop catalog & tunables.
-- Pure data: consumed by `WeaponShopStore` and `HubWeaponShopUi` in the Lobby.

export type WeaponCategory = "espadas"

export type WeaponItemDef = {
	id: string,
	category: WeaponCategory,
	price: number,
}

local Config = {}

Config.WEAPON_SHOP_STARTING_COINS = 300

Config.WEAPON_SHOP_CATEGORIES = {
	{ id = "todas" },
	{ id = "espadas" },
}

Config.WEAPON_SHOP_ITEMS = {
	{
		id = "espada_hierro",
		category = "espadas",
		price = 80,
	},
	{
		id = "estoque_bronce",
		category = "espadas",
		price = 120,
	},
	{
		id = "mandoble_sepulcro",
		category = "espadas",
		price = 165,
	},
	{
		id = "hoja_albor",
		category = "espadas",
		price = 220,
	},
} :: { WeaponItemDef }

return Config
