--!strict
--[[
	Where each purchase made from the party menu is, from the press until the server has it. What the
	player owns is the server's, in the attributes; this only knows how much there was before buying,
	so it can tell when it goes up. See docs/monetization.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local ProductPurchase = {}

-- "window": Roblox's is open. "paid": the player accepted, which is not having it. "late": the server
-- has said nothing for a while.
export type Phase = "window" | "paid" | "late"
export type Purchase = {
	id: number,
	phase: Phase,
	-- What the server said the player had when it began: charges, saved revives, or `BoostEndsAt`.
	before: number,
}
export type Purchases = { [string]: Purchase }

-- A receipt usually takes a second or two.
ProductPurchase.LATE_SECONDS = 20

-- By product; one with no purchase on its way is absent.
ProductPurchase.all = Charm.atom({} :: Purchases)

local lastId = 0

local function set(product: string, purchase: Purchase?)
	local after: { [string]: Purchase? } = table.clone(ProductPurchase.all()) :: any
	after[product] = purchase
	ProductPurchase.all(after :: Purchases)
end

local function find(id: number): (string?, Purchase?)
	for product, purchase in pairs(ProductPurchase.all()) do
		if purchase.id == id then
			return product, purchase
		end
	end
	return nil, nil
end

-- Roblox shows one window at a time, and drops the request for a second one.
local function isWindowOpen(purchases: Purchases): boolean
	for _, purchase in pairs(purchases) do
		if purchase.phase == "window" then
			return true
		end
	end
	return false
end

-- The id of the new purchase, or nil when it cannot begin: a window is open, or the last one of this
-- product has not arrived.
function ProductPurchase.begin(product: string, held: number): number?
	local purchases = ProductPurchase.all()
	if purchases[product] or isWindowOpen(purchases) then
		return nil
	end
	lastId += 1
	set(product, { id = lastId, phase = "window", before = held })
	return lastId
end

function ProductPurchase.finish(id: number, isAccepted: boolean)
	local product, purchase = find(id)
	if product and purchase then
		set(product, if isAccepted then { id = id, phase = "paid", before = purchase.before } else nil)
	end
end

-- `LATE_SECONDS` have passed. Does nothing to one that arrived, or to a newer one.
function ProductPurchase.expire(id: number)
	local product, purchase = find(id)
	if product and purchase and purchase.phase == "paid" then
		set(product, { id = id, phase = "late", before = purchase.before })
	end
end

-- What the server says the player has now, by product. The receipt can come before the window closes,
-- so the purchase waits for both.
function ProductPurchase.settle(held: { [string]: number })
	for product, purchase in pairs(ProductPurchase.all()) do
		if purchase.phase ~= "window" and (held[product] or 0) > purchase.before then
			set(product, nil)
		end
	end
end

local function phaseOf(product: string): string?
	local purchase = ProductPurchase.all()[product]
	return if purchase then purchase.phase else nil
end

local function testOnePurchase()
	local first = ProductPurchase.begin("edge", 1) :: number
	assert(phaseOf("edge") == "window", "the window is open")
	assert(ProductPurchase.begin("wind", 0) == nil, "one window at a time")
	ProductPurchase.finish(first, false)
	assert(phaseOf("edge") == nil, "cancelled: as if nothing had been pressed")

	local second = ProductPurchase.begin("edge", 1) :: number
	ProductPurchase.finish(second, true)
	ProductPurchase.settle({ edge = 1 })
	assert(phaseOf("edge") == "paid", "accepting it is not having it")
	assert(ProductPurchase.begin("edge", 1) == nil, "so it cannot be paid twice meanwhile")
	assert(ProductPurchase.begin("wind", 0) ~= nil, "but something else can be bought")
	ProductPurchase.settle({ edge = 2 })
	assert(phaseOf("edge") == nil and phaseOf("wind") == "window", "the server has it")
end

local function testOrder()
	local early = ProductPurchase.begin("ashBoost", 0) :: number
	ProductPurchase.settle({ ashBoost = 5000 })
	assert(phaseOf("ashBoost") == "window", "the receipt came first, and the window is still open")
	ProductPurchase.finish(early, true)
	ProductPurchase.settle({ ashBoost = 5000 })
	assert(phaseOf("ashBoost") == nil, "it does not wait for a second one")

	local slow = ProductPurchase.begin("edge", 0) :: number
	ProductPurchase.finish(slow, true)
	ProductPurchase.expire(slow)
	assert(phaseOf("edge") == "late" and ProductPurchase.begin("edge", 0) == nil, "late, and still not sold again")
	ProductPurchase.settle({ edge = 1 })
	assert(phaseOf("edge") == nil, "it can arrive after all")

	local newer = ProductPurchase.begin("edge", 1) :: number
	ProductPurchase.finish(newer, true)
	ProductPurchase.expire(slow)
	assert(phaseOf("edge") == "paid", "the wait of an earlier purchase does not end a newer one's")
end

function ProductPurchase.selfTest()
	ProductPurchase.all({})
	testOnePurchase()
	ProductPurchase.all({})
	testOrder()
	ProductPurchase.all({})
end

return ProductPurchase
