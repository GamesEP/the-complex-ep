-- Medieval Hub Shop catalog & tunables (`plans/gdd/ui.md`).
-- Pure data: consumed by `ShopStore` and `HubShopUi` in the Lobby.

export type ShopCategory = "consumibles" | "reliquias" | "bendiciones"

export type ShopItemDef = {
	id: string,
	name: string,
	category: ShopCategory,
	price: number,
	description: string,
	badge: string,
}

local Config = {}

Config.SHOP_STARTING_COINS = 250

Config.SHOP_CATEGORIES = {
	{ id = "todas", label = "TODAS" },
	{ id = "consumibles", label = "CONSUMIBLES" },
	{ id = "reliquias", label = "RELIQUIAS" },
	{ id = "bendiciones", label = "BENDICIONES" },
}

Config.SHOP_ITEMS = {
	{
		id = "elixir_carmesi",
		name = "Elixir Carmesí",
		category = "consumibles",
		price = 45,
		badge = "POCIÓN",
		description = "Frasco sellado con cera de altar; restaura vigor entre salas del Abismo.",
	},
	{
		id = "piedra_runica",
		name = "Piedra de Afilar Rúnica",
		category = "consumibles",
		price = 60,
		badge = "FORJA",
		description = "Grava un filo dorado sobre tu hoja para castigar la guardia enemiga.",
	},
	{
		id = "sello_ceniza",
		name = "Sello de Ceniza",
		category = "reliquias",
		price = 110,
		badge = "RELIQUIA",
		description = "Medallón forjado en hierro negro que resguarda el espíritu en la oscuridad.",
	},
	{
		id = "tomo_relicario",
		name = "Tomo del Relicario",
		category = "reliquias",
		price = 140,
		badge = "RELIQUIA",
		description = "Códice encuadernado en bronce antiguo con cantos de la Primera Orden.",
	},
	{
		id = "bendicion_albor",
		name = "Bendición del Albor",
		category = "bendiciones",
		price = 95,
		badge = "ALTAR",
		description = "Consagra tu entrada al ascensor con llama dorada y temple inquebrantable.",
	},
	{
		id = "voto_centinela",
		name = "Voto del Centinela",
		category = "bendiciones",
		price = 175,
		badge = "ALTAR",
		description = "Juramento antiguo grabado en acero; templa el pulso frente a la horda.",
	},
} :: { ShopItemDef }

return Config
