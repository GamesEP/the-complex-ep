--!strict
--[[
	Client-owned reactive store for the Lobby's medieval Sanctuary Merchant (`HubShopUi`).
	Pure Luau Charm atoms so `make test ONLY=ui` exercises filtering, purchases, and resets offline.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local ShopStore = {}

ShopStore.open = Charm.atom(false)
ShopStore.category = Charm.atom("todas")
ShopStore.coins = Charm.atom(Config.SHOP_STARTING_COINS)
ShopStore.owned = Charm.atom({} :: { [string]: boolean })
-- What the last purchase did. A refusal needs none: the primary says why before it is pressed.
ShopStore.notice = Charm.atom(nil :: string?)
-- The item whose detail is showing. Pressing an item only selects it: buying is the primary's.
ShopStore.selected = Charm.atom(nil :: string?)
-- The one selected before going back: where the focus returns to in the list.
ShopStore.last = Charm.atom(nil :: string?)

-- What the primary button can do with an item, and how many coins short the player is.
export type Offer = { state: "buy" | "owned" | "poor", missing: number }

function ShopStore.offer(item: Config.ShopItemDef, coins: number, owned: { [string]: boolean }): Offer
	if owned[item.id] then
		return { state = "owned", missing = 0 }
	elseif coins < item.price then
		return { state = "poor", missing = item.price - coins }
	end
	return { state = "buy", missing = 0 }
end

function ShopStore.itemOf(id: string?): Config.ShopItemDef?
	for _, item in Config.SHOP_ITEMS do
		if item.id == id then
			return item
		end
	end
	return nil
end

function ShopStore.setOpen(isOpen: boolean)
	ShopStore.open(isOpen)
	if not isOpen then
		ShopStore.notice(nil)
		ShopStore.selected(nil)
		ShopStore.last(nil)
	end
end

function ShopStore.select(id: string?)
	ShopStore.selected(id)
	ShopStore.last(id)
	ShopStore.notice(nil)
end

-- Back to the list, where a screen shows one pane.
function ShopStore.deselect()
	ShopStore.selected(nil)
	ShopStore.notice(nil)
end

function ShopStore.selectCategory(categoryId: string)
	ShopStore.category(categoryId)
	ShopStore.last(ShopStore.selected())
	-- A selection the list no longer shows would leave the primary acting on something unseen.
	local item = ShopStore.itemOf(ShopStore.selected())
	if item and categoryId ~= "todas" and item.category ~= categoryId then
		ShopStore.select(nil)
	end
end

function ShopStore.purchaseItem(item: Config.ShopItemDef): boolean
	local owned = ShopStore.owned()
	local balance = ShopStore.coins()
	if ShopStore.offer(item, balance, owned).state ~= "buy" then
		return false
	end
	local nextOwned = table.clone(owned)
	nextOwned[item.id] = true
	ShopStore.owned(nextOwned)
	ShopStore.coins(balance - item.price)
	ShopStore.notice(Text.t("store.notice.bought", { item = Text.t(`shop.{item.id}.name`) }))
	return true
end

function ShopStore.reset()
	ShopStore.open(false)
	ShopStore.category("todas")
	ShopStore.coins(Config.SHOP_STARTING_COINS)
	ShopStore.owned({})
	ShopStore.notice(nil)
	ShopStore.selected(nil)
	ShopStore.last(nil)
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

	local expensive = table.clone(Config.SHOP_ITEMS[2])
	expensive.price = 99999
	assert(ShopStore.purchaseItem(expensive) == false, "rejects purchase when coins insufficient")

	local second = Config.SHOP_ITEMS[2]
	assert(ShopStore.offer(second, second.price, {}).state == "buy", "an exact balance buys")
	local short = ShopStore.offer(second, second.price - 7, {})
	assert(short.state == "poor" and short.missing == 7, "says how many coins are missing")
	assert(ShopStore.offer(second, 0, { [second.id] = true }).state == "owned", "owned wins over poor")

	ShopStore.selectCategory("todas")
	ShopStore.select(first.id)
	assert(ShopStore.selected() == first.id and ShopStore.notice() == nil, "selecting clears the notice")
	ShopStore.selectCategory(first.category)
	assert(ShopStore.selected() == first.id, "a selection its category shows stays")
	ShopStore.selectCategory(if first.category == "reliquias" then "bendiciones" else "reliquias")
	assert(ShopStore.selected() == nil, "a selection the list no longer shows is dropped")
	ShopStore.select(first.id)
	ShopStore.deselect()
	assert(ShopStore.selected() == nil and ShopStore.last() == first.id, "back remembers the row it came from")
	ShopStore.select(first.id)
	ShopStore.setOpen(false)
	assert(ShopStore.selected() == nil and ShopStore.last() == nil, "closing drops the selection")

	ShopStore.reset()
	assert(ShopStore.open() == false, "reset closes shop")
	assert(ShopStore.coins() == Config.SHOP_STARTING_COINS, "reset restores coins")
end

return ShopStore
