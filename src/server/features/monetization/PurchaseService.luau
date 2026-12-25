--!strict
--[[
	The one path every Robux purchase goes through: a receipt changes the saved profile and is
	confirmed only once that save is. What a product gives is `Purchases`' rule. See
	docs/monetization.md.
]]

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)
local Purchases = require(Shared.features.monetization.Purchases)

local PurchaseService = {}

type ProfileData = ProfileSchema.ProfileData

export type Dependencies = {
	-- False while the player's profile is still loading.
	isSettled: (Player) -> boolean,
	-- Nil when the player has no profile that can be saved.
	readProfile: (Player) -> ProfileData?,
	updateProfile: (Player, (ProfileData) -> ()) -> boolean,
	-- Yields. True once everything changed so far is confirmed saved.
	saveAsync: (Player) -> boolean,
	-- Runs once per purchase, after it is in the profile and before the save, so what it spends is
	-- saved with it.
	onGranted: ((Player, string) -> ())?,
	record: (string, string, string, { [string]: any }?) -> (),
}

-- The fields used here of what Roblox passes to `ProcessReceipt`.
type Receipt = { PlayerId: number, ProductId: number, PurchaseId: string }

local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
local NOT_YET = Enum.ProductPurchaseDecision.NotProcessedYet

local deps: Dependencies

-- Every `NOT_YET` is safe: Roblox sends the receipt again when the buyer rejoins or buys again, and
-- the saved id stops a second grant.
local function deliver(receipt: Receipt, idOf: (string) -> number?): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return NOT_YET
	end
	while not deps.isSettled(player) do
		if not player.Parent then
			return NOT_YET
		end
		task.wait()
	end
	if not deps.readProfile(player) then
		return NOT_YET
	end

	local fields = { userId = receipt.PlayerId, productId = receipt.ProductId, purchaseId = receipt.PurchaseId }
	local product = Purchases.productFor(receipt.ProductId, idOf)
	if not product then
		-- Never confirmed: a newer build may know it.
		deps.record("monetization", "unknown-product", "a receipt for a product this build does not know", fields)
		return NOT_YET
	end

	local outcome: Purchases.Outcome? = nil
	local applied = deps.updateProfile(player, function(data)
		outcome = Purchases.apply(data, receipt.PurchaseId, product, os.time())
	end)
	if not applied then
		return NOT_YET
	end
	local onGranted = deps.onGranted
	if outcome == "granted" and onGranted then
		-- The purchase is already in the profile, so an error here must not stop its save.
		local ok, err = pcall(function()
			onGranted(player, product)
		end)
		if not ok then
			deps.record("monetization", "on-granted-error", tostring(err), fields)
		end
	end

	-- A repeated receipt waits too: the first delivery's save may have failed.
	if not deps.saveAsync(player) then
		return NOT_YET
	end
	deps.record("monetization", "delivered", `{product} ({outcome})`, fields)
	return GRANTED
end

-- The admin command: a made-up receipt through `deliver`. The products have no ids until they are
-- created in Creator Hub, so each one's place in PRODUCT_ORDER stands in for its id.
function PurchaseService.simulate(player: Player, product: string, purchaseId: string?): (boolean, string?)
	if Environment.isProduction() then
		return false, "not in production"
	end
	local ids: { [string]: number } = {}
	for index, name in ipairs(Config.PRODUCT_ORDER) do
		ids[Config.PRODUCTS[name].idKey] = index
	end
	local decision = deliver({
		PlayerId = player.UserId,
		ProductId = table.find(Config.PRODUCT_ORDER, product) or 0,
		PurchaseId = purchaseId or `simulated-{HttpService:GenerateGUID(false)}`,
	}, function(key)
		return ids[key]
	end)
	return decision == GRANTED, `{product}: {decision.Name}`
end

function PurchaseService.start(dependencies: Dependencies)
	deps = dependencies
	MarketplaceService.ProcessReceipt = function(receipt)
		return deliver(receipt :: any, Environment.id)
	end
end

return PurchaseService
