--!strict
--[[
	The line over the upgrade cards (`UpgradeChoice.luau`): what is being chosen, how many choices wait
	behind it, and the way to deal it again or to leave the view that replaces an ability. On a phone that
	button is not in the line: `UpgradeLayout` gives it a place where its hit area fits.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)
local Scaled = require(Client.ui.DesignScale)

local UpgradeLayout = require(script.Parent.UpgradeLayout)

local create = React.createElement
local Theme = Kit.Theme

-- Over the button it is on the corner of.
local OVER_BUTTON = 6

export type Props = {
	title: string,
	place: UpgradeLayout.Place,
	isReplacing: boolean,
	-- Choices waiting behind this one.
	pending: number,
	-- 0 while this offer cannot be dealt again.
	rerolls: number,
	onReroll: () -> (),
	onBack: () -> (),
}

type Action = {
	name: string,
	icon: string,
	text: string,
	glyph: Prompts.Action,
	-- On its corner, when it is an icon: the words say it otherwise.
	count: number?,
	onActivated: () -> (),
}

local function actionOf(props: Props): Action?
	if props.isReplacing then
		return {
			name = "Back",
			icon = "back",
			text = Text.t("upgrades.back"),
			glyph = "back",
			onActivated = props.onBack,
		}
	elseif props.rerolls > 0 then
		return {
			name = "Reroll",
			icon = "reroll",
			text = Text.t("upgrades.reroll", { n = props.rerolls }),
			glyph = "reroll",
			count = props.rerolls,
			onActivated = props.onReroll,
		}
	end
	return nil
end

-- Under a finger, or where there is no room for the words.
local function iconButton(action: Action, isTouch: boolean, position: UDim2?): any
	local hit = if isTouch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer
	local corner = Theme.ICON_FACE / 2
	return create("Frame", {
		Name = `{action.name}Place`,
		LayoutOrder = 4,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(hit, hit),
		BackgroundTransparency = 1,
	}, {
		Button = create(Kit.IconButton, {
			name = `{action.name}Icon`,
			icon = action.icon,
			glyph = action.glyph,
			onActivated = action.onActivated,
		}),
		Count = if action.count
			then create(Kit.Badge, {
				name = "RerollsLeft",
				text = tostring(action.count),
				tone = Theme.GOLD_OLD,
				anchorPoint = Vector2.new(0.5, 0.5),
				-- The lower left one: the input hangs from the other, and the sector's plate may end over them.
				position = UDim2.new(0.5, -corner, 0.5, corner),
				zIndex = OVER_BUTTON,
			})
			else nil,
	})
end

local function wordsButton(action: Action): any
	return create(Kit.Button, {
		name = action.name,
		text = action.text,
		glyph = action.glyph,
		isInline = true,
		layoutOrder = 4,
		onActivated = action.onActivated,
	})
end

local function UpgradeHeader(props: Props)
	local isTouch = Scaled.useLayout().touch
	local place = props.place
	local action = actionOf(props)
	local apart = place.action
	local inLine: any = nil
	if action and not apart then
		inLine = if isTouch then iconButton(action, true) else wordsButton(action)
	end
	return create(React.Fragment, nil, {
		Line = create("Frame", {
			Name = "HeaderRow",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(place.centre, place.top),
			Size = UDim2.fromOffset(0, place.header),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
		}, {
			List = create("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, Theme.SPACE.S),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Title = create(Kit.Pill, {
				name = "BannerTitle",
				text = props.title,
				-- Replacing loses an ability, and there is no way back from it.
				tone = if props.isReplacing then Theme.DANGER else Theme.GOLD_OLD,
				layoutOrder = 2,
			}),
			Queue = if props.pending > 0
				then create(Kit.Badge, { name = "Queue", text = `+{props.pending}`, layoutOrder = 3 })
				else nil,
			Action = inLine,
		}),
		Apart = if action and apart then iconButton(action, isTouch, UDim2.fromOffset(apart.X, apart.Y)) else nil,
	})
end

return UpgradeHeader
