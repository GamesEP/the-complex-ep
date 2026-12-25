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

export type WeaponNotice = {
	tone: "info" | "warn" | "error",
	text: string,
}

WeaponShopStore.open = Charm.atom(false)
WeaponShopStore.category = Charm.atom("todas")
WeaponShopStore.coins = Charm.atom(Config.WEAPON_SHOP_STARTING_COINS)
WeaponShopStore.owned = Charm.atom({} :: { [string]: boolean })
WeaponShopStore.equipped = Charm.atom(nil :: string?)
WeaponShopStore.notice = Charm.atom(nil :: WeaponNotice?)

function WeaponShopStore.setOpen(isOpen: boolean)
	WeaponShopStore.open(isOpen)
	if not isOpen then
		WeaponShopStore.notice(nil)
	end
end

function WeaponShopStore.selectCategory(categoryId: string)
	WeaponShopStore.category(categoryId)
end

function WeaponShopStore.purchaseOrEquip(item: Config.WeaponItemDef): boolean
	local name = Text.t(`weapon.{item.id}.name`)
	local owned = WeaponShopStore.owned()
	if owned[item.id] then
		if WeaponShopStore.equipped() == item.id then
			WeaponShopStore.notice({ tone = "warn", text = Text.t("armory.notice.alreadyEquipped", { item = name }) })
			return false
		end
		WeaponShopStore.equipped(item.id)
		WeaponShopStore.notice({ tone = "info", text = Text.t("armory.notice.equipped", { item = name }) })
		return true
	end

	local balance = WeaponShopStore.coins()
	if balance < item.price then
		WeaponShopStore.notice({ tone = "error", text = Text.t("armory.notice.poor", { item = name }) })
		return false
	end

	local nextOwned = table.clone(owned)
	nextOwned[item.id] = true
	WeaponShopStore.owned(nextOwned)
	WeaponShopStore.coins(balance - item.price)
	WeaponShopStore.equipped(item.id)
	WeaponShopStore.notice({ tone = "info", text = Text.t("armory.notice.forged", { item = name }) })
	return true
end

function WeaponShopStore.reset()
	WeaponShopStore.open(false)
	WeaponShopStore.category("todas")
	WeaponShopStore.coins(Config.WEAPON_SHOP_STARTING_COINS)
	WeaponShopStore.owned({})
	WeaponShopStore.equipped(nil)
	WeaponShopStore.notice(nil)
end

function WeaponShopStore.selfTest()
	WeaponShopStore.reset()
	assert(WeaponShopStore.open() == false, "weapon shop starts closed")
	assert(WeaponShopStore.coins() == Config.WEAPON_SHOP_STARTING_COINS, "starts with configured coins")

	WeaponShopStore.setOpen(true)
	assert(WeaponShopStore.open() == true, "opens weapon shop")
	WeaponShopStore.selectCategory("espadas")
	assert(WeaponShopStore.category() == "espadas", "filters by espadas")

	local first = Config.WEAPON_SHOP_ITEMS[1]
	assert(WeaponShopStore.purchaseOrEquip(first) == true, "purchases affordable sword")
	assert(WeaponShopStore.coins() == Config.WEAPON_SHOP_STARTING_COINS - first.price, "deducts sword price")
	assert(WeaponShopStore.owned()[first.id] == true, "marks sword owned")
	assert(WeaponShopStore.equipped() == first.id, "equips newly purchased sword")

	assert(WeaponShopStore.purchaseOrEquip(first) == false, "already equipped returns false")

	local expensive = table.clone(Config.WEAPON_SHOP_ITEMS[2])
	expensive.price = 99999
	assert(WeaponShopStore.purchaseOrEquip(expensive) == false, "rejects unaffordable sword")

	WeaponShopStore.reset()
	assert(WeaponShopStore.open() == false, "reset closes weapon shop")
	assert(WeaponShopStore.equipped() == nil, "reset clears equipped sword")
end

return WeaponShopStore
