--!strict
-- The abilities or the perks, one row each: emblem, name, effect, and price or state. Hook-free:
-- the root owns every hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local Items = require(script.Parent.Items)
local Parts = require(script.Parent.Parts)

local ListPane = {}

local GAP = Parts.TOUCH_GAP
local SCROLLBAR = 4
-- "BLOQUEADO" and "DISPONIBLE" at 14 units.
local STATE_WIDTH = 100

local function itemRow(props: {
	item: Items.Item,
	order: number,
	sizes: Parts.Sizes,
	selected: boolean,
	emblemVisible: any,
	ref: any?,
	onSelect: (string) -> (),
})
	local item = props.item
	local sizes = props.sizes
	local look = Items.LOOKS[item.state]
	local price = Items.priceText(item)
	local textX = sizes.row + 4
	local textWidth = UDim.new(1, -(textX + STATE_WIDTH + 2 * GAP))
	return React.createElement("TextButton", {
		ref = props.ref,
		LayoutOrder = props.order,
		Size = UDim2.new(1, -(SCROLLBAR + GAP), 0, sizes.row),
		BackgroundColor3 = if props.selected then ui.STEEL_TOP else ui.STONE_SLOT,
		BorderSizePixel = 0,
		Text = "",
		ZIndex = 6,
		[React.Event.Activated] = function()
			props.onSelect(item.id)
		end,
	}, {
		Corner = React.createElement(ui.Round),
		Edge = React.createElement(ui.Outline, { color = if props.selected then ui.HAZARD else ui.IRON_DARK }),
		Emblem = Parts.emblem({
			item = item,
			diameter = sizes.row - 10,
			position = UDim2.new(0, sizes.row / 2 + 2, 0.5, 0),
			visible = props.emblemVisible,
		}),
		Title = Parts.label({
			text = item.title,
			font = ui.TITLE_FONT,
			textSize = 16,
			color = if item.state == "locked" then ui.MUTED else ui.TEXT,
			anchorPoint = Vector2.new(0, 1),
			position = UDim2.new(0, textX, 0.5, 1),
			size = UDim2.new(textWidth, UDim.new(0, 20)),
		}),
		Effect = Parts.label({
			text = item.effect,
			color = ui.PARCHMENT,
			position = UDim2.new(0, textX, 0.5, 1),
			size = UDim2.new(textWidth, UDim.new(0, 18)),
		}),
		State = Parts.label({
			text = look.word,
			font = ui.MONO_FONT,
			textSize = sizes.small,
			color = look.wordColor,
			anchorPoint = Vector2.new(1, if price then 1 else 0.5),
			position = UDim2.new(1, -GAP, 0.5, 0),
			size = UDim2.fromOffset(STATE_WIDTH, sizes.smallLine),
			alignX = Enum.TextXAlignment.Right,
		}),
		Price = if price
			then Parts.label({
				text = price,
				font = ui.MONO_FONT,
				color = Items.priceColor(item),
				outlined = true,
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.new(1, -GAP, 0.5, 0),
				size = UDim2.fromOffset(STATE_WIDTH, 18),
				alignX = Enum.TextXAlignment.Right,
			})
			else nil,
	})
end

function ListPane.List(props: {
	rect: Parts.Rect,
	sizes: Parts.Sizes,
	items: { Items.Item },
	selected: string?,
	scroll: any,
	onScroll: (ScrollingFrame) -> (),
	firstItemRef: any,
	onSelect: (string) -> (),
})
	local rect = props.rect
	local rowHeight = props.sizes.row
	local children: { [string]: any } = {
		Pad = React.createElement(ui.Pad, { amount = GAP / 2 }),
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, item in ipairs(props.items) do
		local top = GAP / 2 + (index - 1) * (rowHeight + GAP)
		children[`Item_{item.id}`] = itemRow({
			item = item,
			order = index,
			sizes = props.sizes,
			selected = props.selected == item.id,
			emblemVisible = Parts.inView(props.scroll, top, top + rowHeight, rect.height),
			ref = if index == 1 then props.firstItemRef else nil,
			onSelect = props.onSelect,
		})
	end
	return React.createElement("ScrollingFrame", {
		Position = Parts.position(rect),
		Size = Parts.size(rect),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Active = true,
		Selectable = false,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = SCROLLBAR,
		ScrollBarImageColor3 = ui.BRONZE,
		CanvasSize = UDim2.fromOffset(0, #props.items * (rowHeight + GAP)),
		ZIndex = 5,
		[React.Change.CanvasPosition] = props.onScroll,
	}, children)
end

return ListPane
