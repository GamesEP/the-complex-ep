--!strict
-- The modifiers every component puts on a frame, so a corner, a border or a stack is written one way.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.theme.Palette)

local Shapes = {}

function Shapes.corner(radius: number?): any
	return React.createElement("UICorner", { CornerRadius = UDim.new(0, radius or Theme.CORNER) })
end

-- A border drawn outside its frame, like `box-shadow: 0 0 0 w c`. Colour and transparency take bindings.
function Shapes.edge(color: any, thickness: number?, transparency: any?): any
	return React.createElement("UIStroke", {
		Color = color,
		Thickness = thickness or Theme.STROKE,
		Transparency = transparency,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Shapes.pad(horizontal: number, vertical: number?): any
	local x, y = UDim.new(0, horizontal), UDim.new(0, vertical or horizontal)
	return React.createElement("UIPadding", {
		PaddingLeft = x,
		PaddingRight = x,
		PaddingTop = y,
		PaddingBottom = y,
	})
end

-- A small diamond on the edge of something: a mark told by its shape, whatever colours are under it.
function Shapes.mark(color: Color3, position: UDim2, zIndex: number): any
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(Theme.COIN, Theme.COIN),
		Rotation = 45,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	}, { Rim = React.createElement("UIStroke", { Color = Theme.INK, Thickness = Theme.STROKE }) })
end

export type ListOptions = {
	isHorizontal: boolean?,
	gap: number?,
	horizontal: Enum.HorizontalAlignment?,
	vertical: Enum.VerticalAlignment?,
	wraps: boolean?,
}

function Shapes.list(options: ListOptions): any
	return React.createElement("UIListLayout", {
		FillDirection = if options.isHorizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, options.gap or 0),
		HorizontalAlignment = options.horizontal or Enum.HorizontalAlignment.Left,
		VerticalAlignment = options.vertical
			or (if options.isHorizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top),
		Wraps = options.wraps,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

-- Props somebody gave, with some of them decided here.
function Shapes.merge(given: any, over: { [any]: any }): any
	local merged = table.clone(given)
	for key, value in over do
		merged[key] = value
	end
	return merged
end

-- A value that is a plain one or a React binding.
function Shapes.map(value: any, read: (any) -> any): any
	return if type(value) == "table" and value.map then value:map(read) else read(value)
end

return Shapes
