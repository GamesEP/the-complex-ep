--!strict
-- What the window's primary says and does for the selected item, and why it cannot be pressed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local ProgressionStore = require(script.Parent.Parent.stores.ProgressionStore)
local Items = require(script.Parent.Items)

local Theme = Kit.Theme

export type Options = {
	item: Items.Item?,
	standing: ProgressionStore.Standing,
	balance: number,
	-- Why there is no profile to buy with; nil once there is one.
	notLoaded: string?,
	-- Buying is switched off for everybody.
	paused: boolean,
	onBuy: (Items.Item) -> (),
}

local function refused(text: string, reason: string?, tone: Color3?): Kit.Footer
	return { primary = { text = text, isDisabled = true }, reason = reason, reasonTone = tone }
end

local function neededText(item: Items.Item): string
	local needed = item.requires[1] or ""
	for index = 2, #item.requires do
		needed = Text.t("list.or", { a = needed, b = item.requires[index] })
	end
	return Text.t("tree.reason.locked", { needed = needed })
end

-- Owned comes first: an answer that arrives after the purchase was given up still counts.
return function(options: Options): Kit.Footer
	local item, standing = options.item, options.standing
	if not item then
		return refused(Text.t("tree.buy.none"), Text.t("tree.reason.none"))
	end
	local buy = Text.t("tree.buy", { cost = Text.number(item.cost) })
	if item.state == "owned" then
		local isNew = standing == "bought"
		return refused(
			Items.WORDS.owned,
			if isNew then Text.t("tree.notice.bought", { name = item.title }) else Text.t("tree.reason.owned"),
			if isNew then Theme.VITAL else nil
		)
	elseif item.state == "free" then
		return refused(Items.WORDS.free, Text.t("tree.reason.free"))
	elseif item.state == "unknown" then
		return refused(buy, options.notLoaded)
	elseif standing == "busy" then
		return { primary = { text = Text.t("tree.buying"), isBusy = true } }
	elseif options.paused then
		return refused(buy, Text.t("tree.reason.paused"))
	elseif item.state == "locked" then
		return refused(Items.WORDS.locked, neededText(item))
	elseif item.state == "poor" then
		local short = { short = Text.number(item.cost - options.balance), currency = Text.t("currency.name") }
		return refused(buy, Text.t("tree.reason.poor", short))
	elseif standing == "waiting" then
		return refused(buy, Text.t("tree.reason.waiting"))
	end
	local hasFailed = standing == "failed"
	return {
		primary = {
			text = buy,
			onActivated = function()
				options.onBuy(item)
			end,
		},
		reason = if hasFailed then Text.t("tree.reason.failed") else nil,
		reasonTone = if hasFailed then Theme.DANGER else nil,
	}
end
