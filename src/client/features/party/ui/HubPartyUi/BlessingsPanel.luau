--!strict
--[[
	The blessings and the products (plans/gdd/ui.md, Bendiciones): what the player owns and what is for
	sale, and beside it what the selected one does and who fills each of the group's two slots. Buying
	and preparing are the window's buttons. Hook-free but for the layout: `BlessingChoice` decides what
	each part says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local BlessingChoice = require(script.Parent.Parent.Parent.stores.BlessingChoice)
local PartyMenu = require(script.Parent.Parent.Parent.stores.PartyMenu)
local Layout = require(script.Parent.Layout)

local Theme = Kit.Theme

local LIST_SHARE = 0.45
local PRICE_WIDTH = 64

local EMBLEMS: { [string]: string } = {
	groupRevive = "heart",
	edge = "attack",
	bulwark = "block",
	wind = "dash",
	fortune = "ash",
	ashBoost = "plus",
}

export type Props = {
	view: BlessingChoice.View,
	selected: BlessingChoice.Row?,
	focusRef: any,
	-- On a compact screen: an invitation over whatever it shows, and the button that prepares the blessing.
	top: any?,
	beside: Kit.ButtonProps?,
}

local function isArmed(row: BlessingChoice.Row): boolean
	return row.arm ~= nil and row.arm.isArmed
end

-- "×2 · Preparada", or where its purchase is.
local function labelOf(row: BlessingChoice.Row): string?
	if row.note or not isArmed(row) then
		return row.note or row.owned
	end
	return `{row.owned} · {Text.t("blessings.armed")}`
end

local function productRow(props: Props, row: BlessingChoice.Row, order: number): any
	local selected = props.selected
	local isSelected = selected ~= nil and selected.id == row.id
	local isFocused = if selected then isSelected else order == 1
	return React.createElement(Kit.Row, {
		key = row.id,
		name = `Product_{row.id}`,
		id = row.id,
		title = row.title,
		label = labelOf(row),
		icon = React.createElement(Kit.Emblem, { id = EMBLEMS[row.id], size = Theme.ICON.CHIP }),
		trailing = if row.price
			then React.createElement(
				Kit.Text,
				{ role = "DATA", text = Text.t("blessings.price", { price = row.price }), isFitted = true }
			)
			else nil,
		trailingWidth = PRICE_WIDTH,
		isSelected = isSelected,
		onActivated = PartyMenu.selectProduct,
		layoutOrder = order,
		buttonRef = if isFocused then props.focusRef else nil,
	})
end

-- Whose blessing each slot of the group has.
local function slots(view: BlessingChoice.View, place: { [string]: any }): any
	local lines = {}
	for index, slot in view.slots do
		lines[index] = React.createElement(Kit.Fact, {
			key = index,
			name = `Slot_{index}`,
			label = slot.title,
			value = slot.text,
			tone = if slot.isFilled then Theme.FOCUS else Theme.MUTED,
			layoutOrder = index,
		})
	end
	place.gap = Theme.SPACE.XS
	return React.createElement(Kit.Stack, place, lines)
end

-- The emblem, and beside it the name over what the player has of it.
local function head(row: BlessingChoice.Row, metrics: any): any
	local beside = Theme.ICON.CARD + Theme.SPACE.M
	local nameLine = Kit.textLine("PANEL_TITLE", metrics)
	return React.createElement(React.Fragment, nil, {
		Emblem = React.createElement(Kit.Emblem, { id = EMBLEMS[row.id], size = Theme.ICON.CARD }),
		Name = React.createElement(Kit.Text, {
			name = "Name",
			role = "PANEL_TITLE",
			text = row.title,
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
			Owned = if row.owned
				then React.createElement(Kit.Tag, {
					name = "OwnedTag",
					text = row.owned,
					tone = Theme.TEXT,
					layoutOrder = 1,
				})
				else nil,
			Armed = if isArmed(row)
				then React.createElement(Kit.Tag, {
					name = "ArmedTag",
					text = Text.t("blessings.armed"),
					tone = Theme.FOCUS,
					layoutOrder = 2,
				})
				else nil,
		}),
	})
end

-- The same in one column that scrolls: on a phone it shares the sheet with the invitation and the button.
local function compactDetail(props: Props, row: BlessingChoice.Row, metrics: any): any
	local beside: any = nil
	if props.beside then
		local given = table.clone(props.beside)
		given.isBlock = true
		given.layoutOrder = 4
		beside = React.createElement(Kit.Button, given)
	end
	return React.createElement(Kit.Pane, { name = "DetailPane", isScrolling = true, gap = Theme.SPACE.M }, {
		Top = props.top,
		-- Only to hold its height: its parts have places of their own.
		Head = React.createElement("Frame", {
			Name = "Head",
			Size = UDim2.new(1, 0, 0, Theme.ICON.CARD),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, { Parts = head(row, metrics) }),
		Words = React.createElement(Kit.Stack, { layoutOrder = 2 }, {
			Effect = Layout.words("Effect", table.concat(row.detail, "\n"), 1),
			Status = Layout.words("Status", props.view.status, 2, Theme.MUTED),
		}),
		Beside = beside,
		Divider = React.createElement(Kit.Divider, { layoutOrder = 5 }),
		Slots = slots(props.view, { layoutOrder = 6 }),
	})
end

local function detail(props: Props, place: Layout.Place, metrics: any): any
	local row, view = props.selected, props.view
	local slotsHeight = #view.slots * (Kit.factHeight(metrics) + Theme.SPACE.XS) - Theme.SPACE.XS
	-- The slots, and the hairline over them with its two gaps.
	local bottom = slotsHeight + 2 * Theme.SPACE.M + Theme.HAIRLINE
	local top = Theme.ICON.CARD + Theme.SPACE.M
	return React.createElement(Kit.Pane, {
		name = "DetailPane",
		position = place.position,
		size = place.size,
	}, {
		Head = if row then head(row, metrics) else nil,
		Words = if row
			then React.createElement(Kit.Stack, {
				position = UDim2.fromOffset(0, top),
				size = UDim2.new(1, 0, 1, -(top + bottom)),
			}, {
				Effect = Layout.words("Effect", table.concat(row.detail, "\n"), 1),
				Status = Layout.words("Status", view.status, 2, Theme.MUTED),
			})
			else React.createElement(Kit.Empty, {
				text = Text.t("blessings.detail.empty"),
				size = UDim2.new(1, 0, 1, -bottom),
			}),
		Divider = React.createElement(Kit.Divider, {
			anchorPoint = Vector2.yAxis,
			position = UDim2.new(0, 0, 1, -(slotsHeight + Theme.SPACE.M)),
		}),
		Slots = slots(view, { anchorPoint = Vector2.yAxis, position = UDim2.fromScale(0, 1) }),
	})
end

local function BlessingsPanel(props: Props)
	local metrics = Scaled.useLayout()
	local isCompact = metrics.compact
	-- A compact screen shows one pane: the list, then the detail of what was pressed.
	if isCompact and props.selected then
		return compactDetail(props, props.selected, metrics)
	end
	local rows = {}
	for order, row in props.view.rows do
		rows[order] = productRow(props, row, order)
	end
	local left, right = Layout.split(LIST_SHARE)
	return React.createElement(React.Fragment, nil, {
		List = React.createElement(Kit.Pane, {
			name = "ListPane",
			isScrolling = true,
			size = if isCompact then nil else left.size,
		}, {
			Top = props.top,
			Slots = if isCompact then slots(props.view, { layoutOrder = 0 }) else nil,
			Rows = React.createElement(React.Fragment, nil, rows),
		}),
		Detail = if isCompact then nil else detail(props, right, metrics),
	})
end

return BlessingsPanel
