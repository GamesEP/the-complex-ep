--!strict
--[[
	The second pane: what the selected item is, what it does, and what it costs against what the player
	has. Nothing here buys: that is the window's primary (`Offer`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local Items = require(script.Parent.Items)

local Theme = Kit.Theme

type Props = {
	item: Items.Item?,
	-- What to say with nothing selected.
	invite: string,
	-- Nil while the profile is not known.
	balance: number?,
	position: UDim2?,
	size: UDim2?,
}

-- The emblem, and beside it the name over its tags.
local function Head(props: { item: Items.Item })
	local metrics = Scaled.useLayout()
	local item = props.item
	local beside = Theme.ICON.CARD + Theme.SPACE.M
	local nameLine = Kit.textLine("PANEL_TITLE", metrics)
	return React.createElement(React.Fragment, nil, {
		Medallion = React.createElement(Kit.Medallion, {
			id = item.emblem,
			size = Theme.ICON.CARD,
			tone = item.tone or Theme.GOLD_OLD,
		}),
		Name = React.createElement(Kit.Text, {
			name = "Name",
			role = "PANEL_TITLE",
			text = item.title,
			color = Theme.GOLD_OLD,
			isUpper = true,
			isTruncated = true,
			position = UDim2.fromOffset(beside, Theme.SPACE.XS),
			size = UDim2.new(1, -beside, 0, nameLine),
		}),
		Tags = React.createElement(Kit.Stack, {
			isHorizontal = true,
			position = UDim2.fromOffset(beside, Theme.SPACE.XS + nameLine + Theme.SPACE.S),
		}, {
			Kind = React.createElement(Kit.Tag, { name = "KindTag", text = item.category, layoutOrder = 1 }),
			State = if item.state ~= "unknown"
				then React.createElement(Kit.Tag, {
					name = "StateTag",
					text = Items.WORDS[item.state],
					tone = Items.TONES[item.state],
					layoutOrder = 2,
				})
				else nil,
		}),
	})
end

-- The balance before the profile is known, as muted as the one in the header: a `Kit.Fact` has no such
-- amount, so its end is left empty and the coin is put there.
local function UnknownBalance()
	local metrics = Scaled.useLayout()
	return React.createElement("Frame", {
		Name = "BalanceFact",
		Size = UDim2.new(1, 0, 0, Kit.factHeight(metrics)),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		ZIndex = Kit.useLayer(),
	}, {
		Label = React.createElement(Kit.Fact, { label = Text.t("store.fact.balance"), value = "" }),
		Amount = React.createElement(Kit.Currency, {
			amount = Items.WORDS.unknown,
			isOff = true,
			anchorPoint = Vector2.xAxis,
			position = UDim2.fromScale(1, 0),
		}),
	})
end

local function facts(item: Items.Item, balance: number?): { [string]: any }
	local isFree = item.state == "free"
	return {
		Price = React.createElement(Kit.Fact, {
			name = "PriceFact",
			label = Text.t("store.fact.price"),
			value = if isFree then Items.WORDS.free else nil,
			amount = if isFree then nil else Text.number(item.cost),
			isShort = item.state == "poor",
			layoutOrder = 1,
		}),
		Balance = if balance
			then React.createElement(Kit.Fact, {
				name = "BalanceFact",
				label = Text.t("store.fact.balance"),
				amount = Text.number(balance),
				layoutOrder = 2,
			})
			else React.createElement(UnknownBalance),
	}
end

return function(props: Props)
	local metrics = Scaled.useLayout()
	local item = props.item
	local factsHeight = 2 * Kit.factHeight(metrics) + Theme.SPACE.XS
	local bodyTop = Theme.ICON.CARD + Theme.SPACE.M

	return React.createElement(
		Kit.Pane,
		{ name = "DetailPane", position = props.position, size = props.size },
		if not item
			then { Empty = React.createElement(Kit.Empty, { text = props.invite }) }
			else {
				Head = React.createElement(Head, { item = item }),
				Description = React.createElement(Kit.Text, {
					name = "Description",
					role = "BODY",
					text = item.effect,
					color = Theme.PARCHMENT,
					verticalAlignment = Enum.TextYAlignment.Top,
					isClipped = true,
					position = UDim2.fromOffset(0, bodyTop),
					size = UDim2.new(1, 0, 1, -(bodyTop + factsHeight + 2 * Theme.SPACE.M + Theme.HAIRLINE)),
				}),
				Divider = React.createElement(Kit.Divider, {
					anchorPoint = Vector2.yAxis,
					position = UDim2.new(0, 0, 1, -(factsHeight + Theme.SPACE.M)),
				}),
				Facts = React.createElement(Kit.Stack, {
					gap = Theme.SPACE.XS,
					anchorPoint = Vector2.yAxis,
					position = UDim2.fromScale(0, 1),
				}, facts(item, props.balance)),
			}
	)
end
