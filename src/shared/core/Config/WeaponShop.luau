-- Medieval Armory / Weapon Shop catalog & tunables.
-- Pure data: consumed by `WeaponShopStore` and `HubWeaponShopUi` in the Lobby.

export type WeaponCategory = "espadas"

export type WeaponItemDef = {
	id: string,
	name: string,
	category: WeaponCategory,
	price: number,
	damageLabel: string,
	badge: string,
	description: string,
}

local Config = {}

Config.WEAPON_SHOP_STARTING_COINS = 300

Config.WEAPON_SHOP_CATEGORIES = {
	{ id = "todas", label = "TODAS" },
	{ id = "espadas", label = "ESPADAS" },
}

Config.WEAPON_SHOP_ITEMS = {
	{
		id = "espada_hierro",
		name = "Espada Larga de Hierro",
		category = "espadas",
		price = 80,
		damageLabel = "24 DAÑO · EQUILIBRADA",
		badge = "ESPADA",
		description = "Hoja templada de la Primera Guardia; firme y precisa en cada estocada.",
	},
	{
		id = "estoque_bronce",
		name = "Estoque de Bronce Antiguo",
		category = "espadas",
		price = 120,
		damageLabel = "20 DAÑO · VELOZ",
		badge = "ESPADA",
		description = "Hoja esbelta de filo ágil para encadenar golpes entre las columnas.",
	},
	{
		id = "mandoble_sepulcro",
		name = "Mandoble del Sepulcro",
		category = "espadas",
		price = 165,
		damageLabel = "34 DAÑO · PESADA",
		badge = "ESPADA",
		description = "Acero ancho forjado en ceniza; rompe la guardia enemiga con peso brutal.",
	},
	{
		id = "hoja_albor",
		name = "Hoja Jurada del Albor",
		category = "espadas",
		price = 220,
		damageLabel = "30 DAÑO · RÚNICA",
		badge = "ESPADA",
		description = "Filo grabado con runas doradas que canaliza el temple del santuario.",
	},
} :: { WeaponItemDef }

return Config
