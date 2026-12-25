--!strict
--[[
	What a paid receipt changes in the saved profile, and which product an id is. Pure: receiving
	the receipt and confirming the save are PurchaseService's. See docs/monetization.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Text = require(script.Parent.Parent.Parent.core.Text)
local ProfileSchema = require(script.Parent.Parent.progression.ProfileSchema)

local Purchases = {}

type ProfileData = ProfileSchema.ProfileData
export type Outcome = "granted" | "repeated"

-- Nil for an id this build does not know. An id of 0 means "not created yet", so it matches nothing.
function Purchases.productFor(productId: number, idOf: (string) -> number?): string?
	if productId == 0 then
		return nil
	end
	for _, product in ipairs(Config.PRODUCT_ORDER) do
		if idOf(Config.PRODUCTS[product].idKey) == productId then
			return product
		end
	end
	return nil
end

-- Gives what `product` buys and remembers the receipt, in the same change, so a saved profile never
-- holds one without the other. `now` is os.time().
function Purchases.apply(data: ProfileData, purchaseId: string, product: string, now: number): Outcome
	assert(Config.PRODUCTS[product], `no product "{product}"`)
	local ids = data.purchaseIds
	if table.find(ids, purchaseId) then
		return "repeated"
	end
	if product == "groupRevive" then
		data.groupRevives += 1
	elseif product == "ashBoost" then
		data.boostEndsAt = math.max(data.boostEndsAt, now) + Config.ASH_BOOST_SECONDS
	elseif Config.BLESSINGS[product] then
		local charges = data.blessings.charges
		charges[product] = (charges[product] or 0) + 1
	else
		-- Not confirmed to Roblox, so a build that does know what it gives can still deliver it.
		error(`nothing says what "{product}" gives`)
	end
	table.insert(ids, purchaseId)
	while #ids > Config.PURCHASE_IDS_KEPT do
		table.remove(ids, 1)
	end
	return "granted"
end

--=============================================================================
-- Self test
--=============================================================================

local function testCatalogue()
	local listed = 0
	local seen: { [string]: { [number]: string } } = {
		[Config.ENV_PRODUCTION] = {},
		[Config.ENV_DEVELOPMENT] = {},
	}
	for _, product in ipairs(Config.PRODUCT_ORDER) do
		local def = Config.PRODUCTS[product]
		assert(def, `PRODUCT_ORDER names "{product}", which is not in PRODUCTS`)
		assert(Purchases.apply(ProfileSchema.empty(), "a", product, 100) == "granted", `"{product}" gives something`)
		for environment, products in pairs(seen) do
			local id = Config.ENV_IDS[environment][def.idKey]
			assert(id, `ENV_IDS.{environment} has no {def.idKey}`)
			if id ~= 0 then
				assert(not products[id], `{environment}: "{product}" and "{products[id]}" have the same id`)
				products[id] = product
			end
		end
		listed += 1
	end
	for _ in pairs(Config.PRODUCTS) do
		listed -= 1
	end
	assert(listed == 0, "every product is listed once in PRODUCT_ORDER")
	local function says(id: string): string
		return Text.t(`product.{id}.effect`, Config.PRODUCTS[id].shown)
	end
	assert(says("edge") == "+20% de daño a todo el grupo, una run", "a text carries the number applied")
	assert(says("ashBoost") == "+100% de Cenizas para ti, 60 minutos", "the boost's too")
end

local function testProductFor()
	local ids: { [string]: number } = { PRODUCT_BLESSING_EDGE = 11, PRODUCT_BLESSING_WIND = 0 }
	local function idOf(key: string): number?
		return ids[key]
	end
	assert(Purchases.productFor(11, idOf) == "edge", "an id finds its product")
	assert(Purchases.productFor(0, idOf) == nil, "a product not created yet has id 0, which matches nothing")
	assert(Purchases.productFor(99, idOf) == nil, "an id this build does not know matches nothing")
end

local function testApply()
	local data = ProfileSchema.empty()
	assert(Purchases.apply(data, "a", "edge", 100) == "granted" and data.blessings.charges.edge == 1)
	assert(
		Purchases.apply(data, "a", "edge", 100) == "repeated" and data.blessings.charges.edge == 1,
		"the same receipt gives nothing more"
	)
	assert(Purchases.apply(data, "b", "edge", 100) == "granted" and data.blessings.charges.edge == 2, "charges add up")
	assert(Purchases.apply(data, "c", "groupRevive", 100) == "granted" and data.groupRevives == 1)
	assert(data.blessings.charges.groupRevive == nil, "a revive is not a blessing")
	assert(ProfileSchema.isValid(data), "what a purchase writes can be saved")
	assert(not pcall(Purchases.apply, data, "d", "sword", 100), "a product that does not exist is an error")
end

local function testBoost()
	local data = ProfileSchema.empty()
	Purchases.apply(data, "a", "ashBoost", 100)
	assert(data.boostEndsAt == 3700, "the boost starts when it is bought")
	Purchases.apply(data, "b", "ashBoost", 200)
	assert(data.boostEndsAt == 7300, "a second one adds its time")
	Purchases.apply(data, "c", "ashBoost", 9000)
	assert(data.boostEndsAt == 12600, "one bought after the last ended starts now")
end

local function testIdsKept()
	local data = ProfileSchema.empty()
	for index = 1, Config.PURCHASE_IDS_KEPT + 1 do
		Purchases.apply(data, `p{index}`, "groupRevive", 100)
	end
	local ids = data.purchaseIds
	assert(#ids == Config.PURCHASE_IDS_KEPT, "the list of ids stops growing")
	assert(ids[1] == "p2" and ids[#ids] == `p{Config.PURCHASE_IDS_KEPT + 1}`, "the oldest id is the one dropped")
end

function Purchases.selfTest()
	testApply()
	testBoost()
	testIdsKept()
	testProductFor()
	testCatalogue()
end

return Purchases
