--!strict
--[[
	The merchant's second pane: what the selected item is and what it costs against what the player
	has. What is already theirs has no price any more. Nothing here buys: that is the window's primary button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local ShopEmblems = require(script.Parent.ShopEmblems)

local Theme = Kit.Theme

type Props = {
	item: Config.ShopItemDef?,
	isOwned: boolean,
	coins: number,
	position: UDim2?,
	size: UDim2?,
}

-- The emblem, and beside it the name over its tags.
local function Head(props: { item: Config.ShopItemDef, isOwned: boolean })
	local metrics = Scaled.useLayout()
	local item = props.item
	local beside = Theme.ICON.CARD + Theme.SPACE.M
	local nameLine = Kit.textLine("PANEL_TITLE", metrics)
	return React.createElement(React.Fragment, nil, {
		Emblem = React.createElement(Kit.Emblem, {
			parts = ShopEmblems.parts(item.category),
			size = Theme.ICON.CARD,
		}),
		Name = React.createElement(Kit.Text, {
			name = "Name",
			role = "PANEL_TITLE",
			text = Text.t(`shop.{item.id}.name`),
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
			Kind = React.createElement(Kit.Tag, {
				name = "KindTag",
				text = Text.t(`shop.{item.id}.badge`),
				layoutOrder = 1,
			}),
			Owned = if props.isOwned
				then React.createElement(Kit.Tag, {
					name = "OwnedTag",
					text = Text.t("store.owned"),
					tone = Theme.TEXT,
					layoutOrder = 2,
				})
				else nil,
		}),
	})
end

local function ShopDetail(props: Props)
	local metrics = Scaled.useLayout()
	local item = props.item
	local isOwned = props.isOwned
	local factsHeight = 2 * Kit.factHeight(metrics) + Theme.SPACE.XS
	local under = if isOwned then 0 else factsHeight + 2 * Theme.SPACE.M + Theme.HAIRLINE
	local bodyTop = Theme.ICON.CARD + Theme.SPACE.M

	return React.createElement(
		Kit.Pane,
		{ name = "DetailPane", position = props.position, size = props.size },
		if not item
			then { Empty = React.createElement(Kit.Empty, { text = Text.t("store.detail.empty") }) }
			else {
				Head = React.createElement(Head, { item = item, isOwned = props.isOwned }),
				Description = React.createElement(Kit.Text, {
					name = "Description",
					role = "BODY",
					text = Text.t(`shop.{item.id}.description`),
					color = Theme.PARCHMENT,
					verticalAlignment = Enum.TextYAlignment.Top,
					isClipped = true,
					position = UDim2.fromOffset(0, bodyTop),
					size = UDim2.new(1, 0, 1, -(bodyTop + under)),
				}),
				Divider = if isOwned
					then nil
					else React.createElement(Kit.Divider, {
						anchorPoint = Vector2.yAxis,
						position = UDim2.new(0, 0, 1, -(factsHeight + Theme.SPACE.M)),
					}),
				Facts = if isOwned
					then nil
					else React.createElement(Kit.Stack, {
						gap = Theme.SPACE.XS,
						anchorPoint = Vector2.yAxis,
						position = UDim2.fromScale(0, 1),
					}, {
						Price = React.createElement(Kit.Fact, {
							name = "PriceFact",
							label = Text.t("store.fact.price"),
							amount = Text.number(item.price),
							isShort = props.coins < item.price,
							layoutOrder = 1,
						}),
						Balance = React.createElement(Kit.Fact, {
							name = "BalanceFact",
							label = Text.t("store.fact.balance"),
							amount = Text.number(props.coins),
							layoutOrder = 2,
						}),
					}),
			}
	)
end

return ShopDetail
