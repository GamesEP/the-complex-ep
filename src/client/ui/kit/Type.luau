--!strict
--[[
	Text by role (docs/ui-design-system.md, "Typography"): one TextLabel. A screen names what the text is, and the
	font and the size follow, larger where a unit is fewer real pixels. `.t-*` in the designs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage:WaitForChild("Shared").core.Text)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Layout = require(script.Parent.Parent.ScreenMetrics)
local Theme = require(script.Parent.Parent.theme.Palette)
local Layer = require(script.Parent.Layer)
local Shapes = require(script.Parent.Shapes)
local memo = require(script.Parent.Memo)

export type Role = "HERO" | "SCREEN_TITLE" | "PANEL_TITLE" | "TITLE" | "BODY" | "LABEL" | "DATA_L" | "DATA" | "KEY"

-- How much of the `INK` outline shows, on text over the world or over a bar.
local OUTLINE_TRANSPARENCY = 0.4

local Type = {}

function Type.font(role: Role): Enum.Font
	return (Theme.TYPE :: any)[role].font
end

function Type.size(role: Role, metrics: Layout.Metrics): number
	local entry = (Theme.TYPE :: any)[role]
	return if metrics.compact or metrics.touch then entry.compact else entry.wide
end

-- The height of one line of it, for a box that holds exactly one.
function Type.line(role: Role, metrics: Layout.Metrics): number
	local entry = (Theme.TYPE :: any)[role]
	return if metrics.compact or metrics.touch then entry.compactLine else entry.wideLine
end

-- For a label as tall as its words: what makes n lines of it n times the line of its role, as in the
-- designs. Roblox multiplies `LineHeight` by the letters' own height, which is the text size in whole
-- pixels, and puts it between lines only, so the first line lacks its share: that goes in the padding,
-- which takes whole units.
function Type.leading(role: Role, metrics: Layout.Metrics): (number, number, number)
	local line, scale = Type.line(role, metrics), metrics.scale
	local letters = math.max(math.round(Type.size(role, metrics) * scale), 1) / scale
	local missing = math.max(math.round(line - letters), 0)
	local above = missing // 2
	return math.max(line / letters, 1), above, missing - above
end

export type Props = {
	role: Role,
	-- A string, or a binding of one.
	text: any,
	-- A colour, or a binding of one.
	color: any?,
	alignment: Enum.TextXAlignment?,
	verticalAlignment: Enum.TextYAlignment?,
	-- One line, cut with an ellipsis. Otherwise it wraps.
	isTruncated: boolean?,
	-- It wraps, and what does not fit its height is cut with an ellipsis.
	isClipped: boolean?,
	-- In capitals, accents included: `.upper`.
	isUpper: boolean?,
	-- Over the world or over a fill: an `INK` outline.
	isOutlined: boolean?,
	-- As wide as the words, for a line of a `Kit.Stack`.
	isFitted: boolean?,
	size: UDim2?,
	position: any?,
	anchorPoint: Vector2?,
	automaticSize: Enum.AutomaticSize?,
	transparency: any?,
	layoutOrder: number?,
	zIndex: number?,
	name: string?,
	-- No `UIPadding` in one that wraps and sizes its own height: that one has the kit's.
	children: any?,
}

local function LabelView(props: Props)
	local metrics = Scaled.useLayout()
	local line = Type.line(props.role, metrics)
	local automaticSize = props.automaticSize
	local size = props.size
	local isWrapped = not (props.isTruncated or props.isFitted)
	local lineHeight = if isWrapped then line / Type.size(props.role, metrics) else 1
	local children = props.children
	if isWrapped and automaticSize and automaticSize ~= Enum.AutomaticSize.X then
		local above, below
		lineHeight, above, below = Type.leading(props.role, metrics)
		children = {
			Leading = React.createElement("UIPadding", {
				PaddingTop = UDim.new(0, above),
				PaddingBottom = UDim.new(0, below),
			}),
			Inside = React.createElement(React.Fragment, nil, props.children),
		}
	end
	if props.isFitted then
		automaticSize = automaticSize or Enum.AutomaticSize.X
		size = size or UDim2.fromOffset(0, line)
	elseif size and automaticSize and automaticSize ~= Enum.AutomaticSize.X then
		-- Roblox makes a label that sizes itself no taller than its letters: one line of it is a line here.
		size = UDim2.new(size.X.Scale, size.X.Offset, size.Y.Scale, math.max(size.Y.Offset, line))
	end
	return React.createElement("TextLabel", {
		Name = props.name or "Text",
		Size = size or UDim2.new(1, 0, 0, line),
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		AutomaticSize = automaticSize,
		BackgroundTransparency = 1,
		Font = Type.font(props.role),
		TextSize = Type.size(props.role, metrics),
		LineHeight = lineHeight,
		TextColor3 = props.color or Theme.TEXT,
		TextTransparency = props.transparency,
		TextStrokeColor3 = Theme.INK,
		TextStrokeTransparency = if props.isOutlined then OUTLINE_TRANSPARENCY else 1,
		TextXAlignment = props.alignment or Enum.TextXAlignment.Left,
		TextYAlignment = props.verticalAlignment or Enum.TextYAlignment.Center,
		TextWrapped = isWrapped,
		TextTruncate = if props.isTruncated or props.isClipped then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
		Text = if props.isUpper then Shapes.map(props.text, Text.upper) else props.text,
		LayoutOrder = props.layoutOrder,
		ZIndex = Layer.use(props.zIndex),
	}, children)
end
Type.Label = memo(LabelView)

return Type
