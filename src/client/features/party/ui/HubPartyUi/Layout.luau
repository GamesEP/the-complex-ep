--!strict
--[[
	How the tabs of the party window divide their body, with the same numbers as the page's own CSS in
	ui-mockups/design/hub-party.html.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

local Layout = {}

export type Place = { position: UDim2, size: UDim2 }

-- The two panes of a wide body, the first with `share` of it.
function Layout.split(share: number): (Place, Place)
	local gap = Theme.SPACE.L
	local first = UDim2.new(share, -gap * share, 1, 0)
	local second = UDim2.new(1 - share, -gap * (1 - share), 1, 0)
	return { position = UDim2.new(), size = first }, {
		position = UDim2.fromScale(1, 0) - UDim2.new(second.X, UDim.new()),
		size = second,
	}
end

-- Beside a row: `EXPULSAR` with its padding.
local BESIDE_WIDTH = 136

-- A phone held upright: one thing to a line.
function Layout.isPortrait(metrics: any): boolean
	return metrics.compact and metrics.room.X < metrics.room.Y
end

-- How many choices of a few words fit on one line of a pane.
function Layout.choiceColumns(metrics: any): number
	return if metrics.compact and not Layout.isPortrait(metrics) then 4 else 2
end

-- Rows two by two, or one by one on a phone held upright. `count` is how many it is given.
function Layout.Grid(props: { name: string, count: number, layoutOrder: number?, children: any? })
	local metrics = Scaled.useLayout()
	local gap = Theme.SPACE.S
	local height = Kit.rowHeight(metrics.touch)
	local columns = if Layout.isPortrait(metrics) then 1 else 2
	local lines = math.ceil(props.count / columns)
	return React.createElement("Frame", {
		Name = props.name,
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, math.max(lines * (height + gap) - gap, 0)),
		BackgroundTransparency = 1,
		ZIndex = Kit.useLayer(),
	}, {
		Cells = React.createElement("UIGridLayout", {
			CellSize = UDim2.new(1 / columns, -gap * (columns - 1) / columns, 0, height),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Rows = React.createElement(React.Fragment, nil, props.children),
	})
end

-- A cell of the grid on a compact screen: a row, and beside it what the selected one can be done with.
-- There, and not on a second line of the footer, which would leave a phone's sheet no list. The frame is
-- there without a button too, or the row would be a new one, without the focus, when it gets it.
function Layout.Cell(props: { row: any, button: Kit.ButtonProps?, layoutOrder: number }): any
	local button = props.button
	local taken = if button then BESIDE_WIDTH + Theme.SPACE.S else 0
	local beside: any = nil
	if button then
		local given = table.clone(button)
		given.anchorPoint = Vector2.xAxis
		given.position = UDim2.fromScale(1, 0)
		given.size = UDim2.new(0, BESIDE_WIDTH, 1, 0)
		beside = React.createElement(Kit.Button, given)
	end
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		BackgroundTransparency = 1,
		ZIndex = Kit.useLayer(),
	}, {
		Row = React.cloneElement(props.row, { size = UDim2.new(1, -taken, 1, 0) }),
		Beside = beside,
	})
end

-- Words as tall as they need, for a column.
function Layout.words(name: string, text: string, layoutOrder: number, color: Color3?): any
	return React.createElement(Kit.Text, {
		name = name,
		role = "BODY",
		text = text,
		color = color or Theme.PARCHMENT,
		size = UDim2.fromScale(1, 0),
		automaticSize = Enum.AutomaticSize.Y,
		layoutOrder = layoutOrder,
	})
end

return Layout
