--!strict
--[[
	Client-owned reactive store for the Lobby's medieval Armory (`HubWeaponShopUi`), opened by
	interacting with `NorthWeaponRackW`. Pure Luau Charm atoms for offline `make test ONLY=ui`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local WeaponShopStore = {}

WeaponShopStore.open = Charm.atom(false)
WeaponShopStore.category = Charm.atom("todas")
WeaponShopStore.coins = Charm.atom(Config.WEAPON_SHOP_STARTING_COINS)
WeaponShopStore.owned = Charm.atom({} :: { [string]: boolean })
WeaponShopStore.equipped = Charm.atom(nil :: string?)
-- What the last press did. A refusal needs none: the primary says why before it is pressed.
WeaponShopStore.notice = Charm.atom(nil :: string?)
-- The weapon whose detail is showing. Pressing one only selects it: forging and equipping are the primary's.
WeaponShopStore.selected = Charm.atom(nil :: string?)
-- The one selected before going back: where the focus returns to in the list.
WeaponShopStore.last = Charm.atom(nil :: string?)

-- What the primary button can do with a weapon, and how many coins short the player is.
export type Offer = { state: "forge" | "poor" | "equip" | "equipped", missing: number }

function WeaponShopStore.offer(
	item: Config.WeaponItemDef,
	coins: number,
	owned: { [string]: boolean },
	equipped: string?
): Offer
	if owned[item.id] then
		return { state = if equipped == item.id then "equipped" else "equip", missing = 0 }
	elseif coins < item.price then
		return { state = "poor", missing = item.price - coins }
	end
	return { state = "forge", missing = 0 }
end

function WeaponShopStore.itemOf(id: string?): Config.WeaponItemDef?
	for _, item in Config.WEAPON_SHOP_ITEMS do
		if item.id == id then
			return item
		end
	end
	return nil
end

function WeaponShopStore.setOpen(isOpen: boolean)
	WeaponShopStore.open(isOpen)
	if not isOpen then
		WeaponShopStore.notice(nil)
		WeaponShopStore.selected(nil)
		WeaponShopStore.last(nil)
	end
end

function WeaponShopStore.select(id: string?)
	WeaponShopStore.selected(id)
	WeaponShopStore.last(id)
	WeaponShopStore.notice(nil)
end

-- Back to the list, where a screen shows one pane.
function WeaponShopStore.deselect()
	WeaponShopStore.selected(nil)
	WeaponShopStore.notice(nil)
end

function WeaponShopStore.selectCategory(categoryId: string)
	WeaponShopStore.category(categoryId)
	WeaponShopStore.last(WeaponShopStore.selected())
	-- A selection the list no longer shows would leave the primary acting on something unseen.
	local item = WeaponShopStore.itemOf(WeaponShopStore.selected())
	if item and categoryId ~= "todas" and item.category ~= categoryId then
		WeaponShopStore.select(nil)
	end
end

-- Forging a weapon also equips it.
function WeaponShopStore.purchaseOrEquip(item: Config.WeaponItemDef): boolean
	local owned = WeaponShopStore.owned()
	local balance = WeaponShopStore.coins()
	local state = WeaponShopStore.offer(item, balance, owned, WeaponShopStore.equipped()).state
	if state == "equip" then
		WeaponShopStore.equipped(item.id)
		WeaponShopStore.notice(Text.t("armory.notice.equipped"))
		return true
	elseif state ~= "forge" then
		return false
	end

	local nextOwned = table.clone(owned)
	nextOwned[item.id] = true
	WeaponShopStore.owned(nextOwned)
	WeaponShopStore.coins(balance - item.price)
	WeaponShopStore.equipped(item.id)
	WeaponShopStore.notice(Text.t("armory.notice.forged"))
	return true
end

function WeaponShopStore.reset()
	WeaponShopStore.open(false)
	WeaponShopStore.category("todas")
	WeaponShopStore.coins(Config.WEAPON_SHOP_STARTING_COINS)
	WeaponShopStore.owned({})
	WeaponShopStore.equipped(nil)
	WeaponShopStore.notice(nil)
	WeaponShopStore.selected(nil)
	WeaponShopStore.last(nil)
end

function WeaponShopStore.selfTest()
	WeaponShopStore.reset()
	assert(WeaponShopStore.open() == false, "weapon shop starts closed")
	assert(WeaponShopStore.coins() == Config.WEAPON_SHOP_STARTING_COINS, "starts with configured coins")

	WeaponShopStore.setOpen(true)
	assert(WeaponShopStore.open() == true, "opens weapon shop")
	WeaponShopStore.selectCategory("espadas")
	assert(WeaponShopStore.category() == "espadas", "filters by espadas")

	local first, second = Config.WEAPON_SHOP_ITEMS[1], Config.WEAPON_SHOP_ITEMS[2]
	assert(WeaponShopStore.purchaseOrEquip(first) == true, "purchases affordable sword")
	assert(WeaponShopStore.coins() == Config.WEAPON_SHOP_STARTING_COINS - first.price, "deducts sword price")
	assert(WeaponShopStore.owned()[first.id] == true, "marks sword owned")
	assert(WeaponShopStore.equipped() == first.id, "equips newly purchased sword")
	assert(WeaponShopStore.purchaseOrEquip(first) == false, "already equipped returns false")

	WeaponShopStore.equipped(second.id)
	local balance = WeaponShopStore.coins()
	assert(WeaponShopStore.purchaseOrEquip(first) == true, "equips an owned sword")
	assert(WeaponShopStore.equipped() == first.id and WeaponShopStore.coins() == balance, "equipping is free")

	local expensive = table.clone(second)
	expensive.price = 99999
	assert(WeaponShopStore.purchaseOrEquip(expensive) == false, "rejects unaffordable sword")

	local offer = WeaponShopStore.offer
	assert(offer(second, second.price, {}, nil).state == "forge", "an exact balance forges")
	local short = offer(second, second.price - 7, {}, nil)
	assert(short.state == "poor" and short.missing == 7, "says how many coins are missing")
	assert(offer(second, 0, { [second.id] = true }, nil).state == "equip", "owned wins over poor")

	WeaponShopStore.select(first.id)
	assert(WeaponShopStore.selected() == first.id and WeaponShopStore.notice() == nil, "selecting clears the notice")
	WeaponShopStore.selectCategory("todas")
	WeaponShopStore.selectCategory(first.category)
	assert(WeaponShopStore.selected() == first.id, "a selection its category shows stays")
	WeaponShopStore.selectCategory("another")
	assert(WeaponShopStore.selected() == nil, "a selection the list no longer shows is dropped")
	WeaponShopStore.select(first.id)
	WeaponShopStore.deselect()
	assert(
		WeaponShopStore.selected() == nil and WeaponShopStore.last() == first.id,
		"back remembers the row it came from"
	)
	WeaponShopStore.select(first.id)
	WeaponShopStore.setOpen(false)
	assert(WeaponShopStore.selected() == nil and WeaponShopStore.last() == nil, "closing drops the selection")

	WeaponShopStore.reset()
	assert(WeaponShopStore.open() == false, "reset closes weapon shop")
	assert(WeaponShopStore.equipped() == nil, "reset clears equipped sword")
end

return WeaponShopStore
