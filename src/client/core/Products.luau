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

-- "off": the flag, or no id. "waiting": the player's profile is not ready, so a purchase could not be
-- saved. "loading", "failed": Roblox has not given the price yet, or did not answer and is asked again.
-- "unavailable": it is not for sale.
export type Status = "off" | "waiting" | "loading" | "failed" | "unavailable" | "offered"
-- `isOffered` is "offered", the only one with a price to pay.
export type Offer = { price: number?, isOffered: boolean, status: Status }
type Info = { price: number?, isForSale: boolean }

local FLAG = "ROBUX_PRODUCTS"
-- After Roblox did not answer.
local RETRY_SECONDS = 15

-- What Roblox answered, kept for the session, and what it did not answer the last time it was asked.
local infos: { [string]: Info } = {}
local failures: { [string]: boolean } = {}

local function idOf(product: string): number
	return Environment.id(Config.PRODUCTS[product].idKey)
end

-- Yields. Asked from the client because the price depends on the player's country.
local function fetch(product: string): Info?
	local ok, result = pcall(function()
		return MarketplaceService:GetProductInfoAsync(idOf(product), Enum.InfoType.Product)
	end)
	failures[product] = not ok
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

local function offerOf(product: string, isOn: boolean, isReady: boolean): Offer
	local info = infos[product]
	local status: Status = "offered"
	if not isOn or idOf(product) == 0 then
		status = "off"
	elseif not isReady then
		status = "waiting"
	elseif not info then
		status = if failures[product] then "failed" else "loading"
	elseif not info.isForSale or info.price == nil then
		status = "unavailable"
	end
	return { price = if info then info.price else nil, isOffered = status == "offered", status = status }
end

-- A hook, for however many products: a hook per product could not go in a loop. Nothing is offered
-- until everything is known: the flag, an id, a profile the purchase can be saved in, and that it is
-- for sale. Every other status is for a screen that says why not.
function Products.useOffers(products: { string }): { [string]: Offer }
	local player = Players.LocalPlayer
	local isOn = hooks.useAttribute(player, Flags.attribute(FLAG)) == true
	local isReady = hooks.useAttribute(player, Attr.Player.ProfileStatus) == "ready"
	-- Only to draw again: the answers are in `infos` and `failures`.
	local _, setAnswers = React.useState(0)

	React.useEffect(function(): (() -> ())?
		if not isOn or not isReady then
			return nil
		end
		local active = true
		local function ask(product: string)
			while active do
				local found = infos[product] or fetch(product)
				if active then
					setAnswers(function(count: number)
						return count + 1
					end)
				end
				if found then
					return
				end
				task.wait(RETRY_SECONDS)
			end
		end
		for _, product in ipairs(products) do
			if idOf(product) ~= 0 then
				task.spawn(ask, product)
			end
		end
		return function()
			active = false
		end
		-- By content: a caller may build the list on every render.
	end, { isOn :: any, isReady, table.concat(products, ",") })

	local offers: { [string]: Offer } = {}
	for _, product in ipairs(products) do
		offers[product] = offerOf(product, isOn, isReady)
	end
	return offers
end

-- The same for one product.
function Products.useOffer(product: string): Offer
	return Products.useOffers({ product })[product]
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
