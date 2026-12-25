--!strict
--[[
	The sizes every pane of the skill tree screen shares, and the two things they all draw: a line of
	text and an item's emblem. Pure layout: rectangles in design units from the screen's metrics.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Layout = require(Client.ui.ScreenMetrics)
local CardEmblems = require(Client.ui.theme.CardEmblems)
local ui = require(Client.ui.theme.Widgets)

local Items = require(script.Parent.Items)

local Parts = {}

export type Sizes = {
	touch: boolean,
	compact: boolean,
	pad: number,
	gap: number,
	-- The smallest text this screen may use, and the line it needs.
	small: number,
	smallLine: number,
	-- Heights of what is pressed.
	button: number,
	row: number,
}

export type Rect = { x: number, y: number, width: number, height: number }

export type Window = {
	width: number,
	height: number,
	tabs: Rect,
	-- The branch selector, on the tree tab only.
	branches: Rect?,
	branchColumns: number,
	items: Rect,
	detail: Rect,
	-- The two together, for a tab with no detail.
	whole: Rect,
}

Parts.HEADER_HEIGHT = 48
Parts.TOUCH_GAP = 8

local MAX_WIDTH = 1040
local MAX_HEIGHT = 600
local TWO_PANES_FROM = 760
-- The longest branch name at 14 units, with room around it.
local MIN_BRANCH_WIDTH = 104
local MAX_STACKED_DETAIL = 260

function Parts.sizes(metrics: Layout.Metrics): Sizes
	local small = if metrics.compact or metrics.touch then 14 else 12
	return {
		touch = metrics.touch,
		compact = metrics.compact,
		pad = if metrics.compact then 12 else 16,
		gap = if metrics.compact then 8 else 12,
		small = small,
		smallLine = small + 4,
		button = if metrics.touch then 60 else 40,
		row = if metrics.touch then 60 else 44,
	}
end

-- `inset` is the height Roblox's bar takes off the top. Everything inside is measured from the
-- window's padding.
function Parts.window(metrics: Layout.Metrics, sizes: Sizes, inset: number, showsTree: boolean): Window
	local margin = if metrics.compact then 12 else ui.MARGIN
	local width = metrics.room.X - 2 * margin
	local height = metrics.room.Y - inset - 2 * margin
	if not metrics.compact then
		width = math.min(width, MAX_WIDTH)
		height = math.min(height, MAX_HEIGHT)
	end
	width, height = math.floor(width), math.floor(height)
	local innerWidth = width - 2 * sizes.pad
	local innerHeight = height - 2 * sizes.pad

	local tabs = { x = 0, y = Parts.HEADER_HEIGHT + sizes.gap, width = innerWidth, height = sizes.button }
	local top = tabs.y + tabs.height + sizes.gap

	-- Across the whole window and not only over the tree: in 60% of a phone the six names do not fit.
	local count = #Config.TREE_BRANCHES
	local columns = count
	if innerWidth < columns * MIN_BRANCH_WIDTH + (columns - 1) * Parts.TOUCH_GAP then
		columns = 3
	end
	local branches: Rect? = nil
	if showsTree then
		local rows = math.ceil(count / columns)
		local branchHeight = rows * sizes.row + (rows - 1) * Parts.TOUCH_GAP
		branches = { x = 0, y = top, width = innerWidth, height = branchHeight }
		top += branchHeight + sizes.gap
	end

	local paneHeight = innerHeight - top
	local items: Rect
	local detail: Rect
	if width >= TWO_PANES_FROM then
		local itemsWidth = math.floor((innerWidth - sizes.gap) * 0.6)
		local detailX = itemsWidth + sizes.gap
		items = { x = 0, y = top, width = itemsWidth, height = paneHeight }
		detail = { x = detailX, y = top, width = innerWidth - detailX, height = paneHeight }
	else
		local detailHeight = math.min(MAX_STACKED_DETAIL, math.floor(paneHeight * 0.45))
		items = { x = 0, y = top, width = innerWidth, height = paneHeight - detailHeight - sizes.gap }
		detail = { x = 0, y = innerHeight - detailHeight, width = innerWidth, height = detailHeight }
	end
	return {
		width = width,
		height = height,
		tabs = tabs,
		branches = branches,
		branchColumns = columns,
		items = items,
		detail = detail,
		whole = { x = 0, y = top, width = innerWidth, height = paneHeight },
	}
end

function Parts.position(rect: Rect): UDim2
	return UDim2.fromOffset(rect.x, rect.y)
end

function Parts.size(rect: Rect): UDim2
	return UDim2.fromOffset(rect.width, rect.height)
end

function Parts.label(
	props: {
		text: string,
		font: Enum.Font?,
		textSize: number?,
		color: Color3?,
		size: UDim2?,
		position: UDim2?,
		anchorPoint: Vector2?,
		order: number?,
		alignX: Enum.TextXAlignment?,
		alignY: Enum.TextYAlignment?,
		-- Grows downwards with its text instead of keeping its height.
		grows: boolean?,
		wrapped: boolean?,
		-- For a bright colour on stone.
		outlined: boolean?,
	}
)
	local wrapped = props.wrapped == true or props.grows == true
	return React.createElement("TextLabel", {
		LayoutOrder = props.order,
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		Size = props.size or UDim2.fromScale(1, 0),
		AutomaticSize = if props.grows then Enum.AutomaticSize.Y else Enum.AutomaticSize.None,
		BackgroundTransparency = 1,
		Font = props.font or ui.BODY_FONT,
		TextSize = props.textSize or 14,
		TextColor3 = props.color or ui.TEXT,
		TextStrokeColor3 = ui.INK,
		TextStrokeTransparency = if props.outlined then 0.3 else 1,
		TextXAlignment = props.alignX or Enum.TextXAlignment.Left,
		TextYAlignment = props.alignY or Enum.TextYAlignment.Center,
		TextWrapped = wrapped,
		TextTruncate = if wrapped then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd,
		Text = props.text,
		ZIndex = 9,
	})
end

type Sealed = { state: Items.State, emblem: CardEmblems.EmblemKind, color: Color3 }

-- Centred on `position`. `visible` may be a binding.
function Parts.emblem(props: { item: Sealed, diameter: number, position: UDim2, visible: any? })
	local item = props.item
	local dim = item.state == "locked" or item.state == "unknown"
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = props.position,
		Size = UDim2.fromOffset(props.diameter, props.diameter),
		BackgroundTransparency = 1,
		Visible = props.visible,
		ZIndex = 1,
	}, {
		Emblem = React.createElement(CardEmblems.Emblem, {
			kind = item.emblem,
			color = if dim then ui.MUTED else item.color,
			anchorPoint = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			scale = props.diameter / 56,
			zIndex = 9,
		}),
	})
end

-- Whether something at `top`..`bottom` of a scrolled canvas is wholly in view, as a binding. An
-- emblem is built from rotated pieces, and whether a ScrollingFrame clips those is a setting of the
-- place, so one that would cross the edge is hidden instead.
function Parts.inView(scroll: any, top: number, bottom: number, height: number): any
	return scroll:map(function(y: number)
		return top >= y - 1 and bottom <= y + height + 1
	end)
end

return Parts
