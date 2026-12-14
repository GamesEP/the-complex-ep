--!strict
--[[
	Client-owned reactive store for the Lobby's medieval Sanctuary Merchant (`HubShopUi`).
	Pure Luau Charm atoms so `make test ONLY=ui` exercises filtering, purchases, and resets offline.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local ShopStore = {}

export type ShopNotice = {
	tone: "info" | "warn" | "error",
	text: string,
}

ShopStore.open = Charm.atom(false)
ShopStore.category = Charm.atom("todas")
ShopStore.coins = Charm.atom(Config.SHOP_STARTING_COINS)
ShopStore.owned = Charm.atom({} :: { [string]: boolean })
ShopStore.notice = Charm.atom(nil :: ShopNotice?)

function ShopStore.setOpen(isOpen: boolean)
	ShopStore.open(isOpen)
	if not isOpen then
		ShopStore.notice(nil)
	end
end

function ShopStore.selectCategory(categoryId: string)
	ShopStore.category(categoryId)
end

function ShopStore.purchaseItem(item: Config.ShopItemDef): boolean
	local owned = ShopStore.owned()
	if owned[item.id] then
		ShopStore.notice({ tone = "warn", text = `Ya posees {item.name}.` })
		return false
	end
	local balance = ShopStore.coins()
	if balance < item.price then
		ShopStore.notice({ tone = "error", text = `Faltan monedas para adquirir {item.name}.` })
		return false
	end
	local nextOwned = table.clone(owned)
	nextOwned[item.id] = true
	ShopStore.owned(nextOwned)
	ShopStore.coins(balance - item.price)
	ShopStore.notice({ tone = "info", text = `{item.name} guardado en tu relicario.` })
	return true
end

function ShopStore.reset()
	ShopStore.open(false)
	ShopStore.category("todas")
	ShopStore.coins(Config.SHOP_STARTING_COINS)
	ShopStore.owned({})
	ShopStore.notice(nil)
end

function ShopStore.selfTest()
	ShopStore.reset()
	assert(ShopStore.open() == false, "shop starts closed")
	assert(ShopStore.category() == "todas", "shop starts on all category")
	assert(ShopStore.coins() == Config.SHOP_STARTING_COINS, "starts with configured coins")

	ShopStore.setOpen(true)
	assert(ShopStore.open() == true, "opens shop")
	ShopStore.selectCategory("reliquias")
	assert(ShopStore.category() == "reliquias", "updates category filter")

	local first = Config.SHOP_ITEMS[1]
	local ok = ShopStore.purchaseItem(first)
	assert(ok == true, "purchases affordable item")
	assert(ShopStore.coins() == Config.SHOP_STARTING_COINS - first.price, "deducts item price")
	assert(ShopStore.owned()[first.id] == true, "marks item owned")

	local dup = ShopStore.purchaseItem(first)
	assert(dup == false, "prevents duplicate purchase")

	local expensive = {
		id = "test_expensive",
		name = "Reliquia Inalcanzable",
		category = "reliquias" :: Config.ShopCategory,
		price = 99999,
		description = "Prueba",
		badge = "TEST",
	}
	assert(ShopStore.purchaseItem(expensive) == false, "rejects purchase when coins insufficient")

	ShopStore.reset()
	assert(ShopStore.open() == false, "reset closes shop")
	assert(ShopStore.coins() == Config.SHOP_STARTING_COINS, "reset restores coins")
end

return ShopStore
