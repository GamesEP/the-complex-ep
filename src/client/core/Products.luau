--!strict
--[[
	The only client code that talks to Roblox about products: whether one can be offered and at what
	price, and its purchase window. What a purchase gives is the server's, from the receipt.
	See docs/monetization.md.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local Flags = require(Shared.core.Flags)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Diagnostics = require(Client.core.Diagnostics)
local hooks = require(Client.ui.hooks)

local Products = {}

export type Offer = { price: number?, isOffered: boolean }
type Info = { price: number?, isForSale: boolean }

local FLAG = "ROBUX_PRODUCTS"
-- After Roblox did not answer.
local RETRY_SECONDS = 15

-- What Roblox answered, kept for the session. A failure is not kept.
local infos: { [string]: Info } = {}

local function idOf(product: string): number
	return Environment.id(Config.PRODUCTS[product].idKey)
end

-- Yields. Asked from the client because the price depends on the player's country.
local function fetch(product: string): Info?
	local ok, result = pcall(function()
		return MarketplaceService:GetProductInfoAsync(idOf(product), Enum.InfoType.Product)
	end)
	if not ok then
		Diagnostics.fault("monetization", "product-info-failed", tostring(result), { product = product })
		return nil
	end
	local raw = result :: any
	local info: Info = {
		price = if type(raw.PriceInRobux) == "number" then raw.PriceInRobux else nil,
		isForSale = raw.IsForSale == true,
	}
	infos[product] = info
	return info
end

-- A hook. `product` must not change between renders. Not offered until everything is known: the flag,
-- an id, a profile the purchase can be saved in, and that it is for sale.
function Products.useOffer(product: string): Offer
	local player = Players.LocalPlayer
	local isOn = hooks.useAttribute(player, Flags.attribute(FLAG)) == true
	local isReady = hooks.useAttribute(player, Attr.Player.ProfileStatus) == "ready"
	local canOffer = isOn and isReady and idOf(product) ~= 0
	local info: Info?, setInfo = React.useState(infos[product] :: Info?)

	React.useEffect(function(): (() -> ())?
		if not canOffer or info then
			return nil
		end
		local active = true
		task.spawn(function()
			while active do
				local found = infos[product] or fetch(product)
				if found then
					if active then
						setInfo(found)
					end
					return
				end
				task.wait(RETRY_SECONDS)
			end
		end)
		return function()
			active = false
		end
	end, { canOffer :: any, info })

	return {
		price = if info then info.price else nil,
		isOffered = canOffer and info ~= nil and info.isForSale and info.price ~= nil,
	}
end

-- Opens Roblox's purchase window and yields until it closes. True when the player accepted, which
-- does not mean they have it: the receipt may arrive later, or never.
function Products.prompt(product: string): boolean
	local player = Players.LocalPlayer
	local id = idOf(product)
	if id == 0 then
		return false
	end
	local accepted: boolean? = nil
	local connection = MarketplaceService.PromptProductPurchaseFinished:Connect(
		function(userId: number, productId: number, isPurchased: boolean)
			if userId == player.UserId and productId == id then
				accepted = isPurchased
			end
		end
	)
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, id)
	end)
	if not ok then
		accepted = false
		Diagnostics.fault("monetization", "prompt-failed", tostring(err), { product = product })
	end
	while accepted == nil do
		task.wait()
	end
	connection:Disconnect()
	return accepted == true
end

return Products
