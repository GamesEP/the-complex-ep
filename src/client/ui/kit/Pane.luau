--!strict
--[[
	The well inside a window: `.k-pane` and `.k-list` in ui-mockups/shared/kit.css. Dark, recessed,
	with the bronze hairline the stone has. It clips what it holds.

	Instances: 7, +1 scrolling.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.theme.Palette)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Shapes = require(script.Parent.Shapes)
local Stack = require(script.Parent.Stack)

local create = React.createElement

local Pane = {}

export type Props = Marks.Place & {
	size: UDim2?,
	-- A list that can outgrow the pane: it scrolls, and its children are stacked a gap apart.
	isScrolling: boolean?,
	gap: number?,
	scrollRef: any?,
	children: any?,
}

local function inside(props: Props, zIndex: number): any
	local pad = Shapes.pad(Theme.SPACE.M)
	if not props.isScrolling then
		return create("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = zIndex,
		}, { Pad = pad, Content = Layer.at(zIndex + 1, props.children) })
	end
	return create("ScrollingFrame", {
		ref = props.scrollRef,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		-- A drag on the list never turns the camera.
		Active = true,
		-- The rows are what is selected, and never the list around them.
		Selectable = false,
		ScrollBarThickness = Theme.SPACE.XS,
		ScrollBarImageColor3 = Theme.BRONZE,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = zIndex,
	}, {
		Pad = pad,
		Stack = Shapes.list({ gap = props.gap or Theme.SPACE.S }),
		Rows = Layer.at(zIndex + 1, props.children),
	})
end

function Pane.Pane(props: Props)
	local zIndex = Layer.use(props.zIndex)
	return create("Frame", {
		Name = props.name or "Pane",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = props.size or UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.OBSIDIAN,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(Theme.IRON_DARK),
		Rim = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -2 * Theme.ACCENT_WIDTH, 1, -2 * Theme.ACCENT_WIDTH),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
		}, { Line = Shapes.edge(Theme.BRONZE_DARK, Theme.HAIRLINE, 1 - Theme.OPACITY.RIM) }),
		Inside = inside(props, zIndex + 1),
	})
end

export type ListProps = Props & {
	-- What to draw instead of the rows: nothing yet, still loading, or an error and its retry.
	status: Stack.EmptyProps?,
}

-- A pane that always has something to say: its rows, or why there are none.
function Pane.List(props: ListProps)
	local status = props.status
	local given = Shapes.merge(props, { isScrolling = status == nil })
	given.status = nil
	if status then
		given.children = { Empty = create(Stack.Empty, status) }
	end
	return create(Pane.Pane, given)
end

return Pane
