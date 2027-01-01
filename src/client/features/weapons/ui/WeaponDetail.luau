--!strict
--[[
	The armory's second pane: what the selected weapon is, how it strikes and what it costs against what
	the player has; of one that is already theirs, only how it strikes. Nothing here forges or equips: that is the window's primary button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local WeaponShopStore = require(script.Parent.Parent.stores.WeaponShopStore)
local WeaponEmblems = require(script.Parent.WeaponEmblems)

local Theme = Kit.Theme

local WeaponDetail = {}

local function isOwned(offer: WeaponShopStore.Offer): boolean
	return offer.state == "equip" or offer.state == "equipped"
end

-- Whether the player has it, for its row and its detail. Nothing for a weapon still to be forged.
function WeaponDetail.ownedTag(offer: WeaponShopStore.Offer, name: string?): any
	if not isOwned(offer) then
		return nil
	end
	local isEquipped = offer.state == "equipped"
	return React.createElement(Kit.Tag, {
		name = name,
		text = Text.t(if isEquipped then "armory.equipped" else "armory.stored"),
		tone = if isEquipped then Theme.TEXT else nil,
		-- After the kind, in the detail; a row gives it its place.
		layoutOrder = 2,
	})
end

-- The emblem, and beside it the name over its tags.
local function Head(props: { item: Config.WeaponItemDef, offer: WeaponShopStore.Offer })
	local metrics = Scaled.useLayout()
	local item = props.item
	local beside = Theme.ICON.CARD + Theme.SPACE.M
	local nameLine = Kit.textLine("PANEL_TITLE", metrics)
	return React.createElement(React.Fragment, nil, {
		Emblem = React.createElement(Kit.Emblem, {
			parts = WeaponEmblems.parts(item.id),
			size = Theme.ICON.CARD,
		}),
		Name = React.createElement(Kit.Text, {
			name = "Name",
			role = "PANEL_TITLE",
			text = Text.t(`weapon.{item.id}.name`),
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
				text = Text.t(`weapon.{item.id}.badge`),
				layoutOrder = 1,
			}),
			Owned = WeaponDetail.ownedTag(props.offer, "OwnedTag"),
		}),
	})
end

local function facts(item: Config.WeaponItemDef, offer: WeaponShopStore.Offer, coins: number): { [string]: any }
	local isForSale = not isOwned(offer)
	return {
		Attack = React.createElement(Kit.Fact, {
			name = "AttackFact",
			label = Text.t("armory.fact.attack"),
			value = Text.t(`weapon.{item.id}.damage`),
			layoutOrder = 1,
		}),
		Price = if isForSale
			then React.createElement(Kit.Fact, {
				name = "PriceFact",
				label = Text.t("store.fact.price"),
				amount = Text.number(item.price),
				isShort = offer.state == "poor",
				layoutOrder = 2,
			})
			else nil,
		Balance = if isForSale
			then React.createElement(Kit.Fact, {
				name = "BalanceFact",
				label = Text.t("store.fact.balance"),
				amount = Text.number(coins),
				layoutOrder = 3,
			})
			else nil,
	}
end

type Props = {
	-- Both, or neither while nothing is selected.
	item: Config.WeaponItemDef?,
	offer: WeaponShopStore.Offer?,
	coins: number,
	position: UDim2?,
	size: UDim2?,
}

function WeaponDetail.Pane(props: Props)
	local metrics = Scaled.useLayout()
	local item, offer = props.item, props.offer
	local count = if offer and isOwned(offer) then 1 else 3
	local factsHeight = count * Kit.factHeight(metrics) + (count - 1) * Theme.SPACE.XS
	local bodyTop = Theme.ICON.CARD + Theme.SPACE.M

	return React.createElement(
		Kit.Pane,
		{ name = "DetailPane", position = props.position, size = props.size },
		if not item or not offer
			then { Empty = React.createElement(Kit.Empty, { text = Text.t("armory.detail.empty") }) }
			else {
				Head = React.createElement(Head, { item = item, offer = offer }),
				Description = React.createElement(Kit.Text, {
					name = "Description",
					role = "BODY",
					text = Text.t(`weapon.{item.id}.description`),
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
				}, facts(item, offer, props.coins)),
			}
	)
end

return WeaponDetail
