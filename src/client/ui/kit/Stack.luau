--!strict
--[[
	What lays things out and what stands between them: `.k-stack`, `.k-facts`, `.k-divider`,
	`.k-section`, `.k-steps` and `.k-empty` in ui-mockups/shared/kit.css.

	Instances: Stack 2, Fact 5 (8 with an amount of currency), Divider 1, Section 3, Steps 1 + 3 each,
	Empty 1, and 2 more with a button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Theme = require(script.Parent.Parent.theme.Palette)
local Button = require(script.Parent.Button)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Stack = {}

export type StackProps = Marks.Place & Shapes.ListOptions & {
	-- Without one it is as large as what it holds: across a line, or down a column as wide as its container.
	size: UDim2?,
	-- This wide and as tall as what it holds: what a line that wraps needs.
	width: UDim?,
	children: any?,
}

-- A line or a column of things a gap apart.
function Stack.Stack(props: StackProps)
	local zIndex = Layer.use(props.zIndex)
	local isHorizontal = props.isHorizontal == true
	local width = props.width or (if isHorizontal then nil else UDim.new(1, 0))
	return create("Frame", {
		Name = props.name or "Stack",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = props.size or (if width then UDim2.new(width, UDim.new()) else UDim2.new()),
		AutomaticSize = if props.size then nil elseif width then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Line = Shapes.list({
			isHorizontal = isHorizontal,
			gap = props.gap or Theme.SPACE.S,
			horizontal = props.horizontal,
			vertical = props.vertical,
			wraps = props.wraps,
		}),
		Inside = Layer.at(zIndex, props.children),
	})
end

export type GridProps = Marks.Place & {
	-- How many to a line.
	columns: number,
	-- Of each one: a card's, unless it says so. Its own `size` is not read in here.
	cellHeight: number?,
	gap: number?,
	width: UDim?,
	children: any?,
}

-- Cards in lines of `columns`, as tall as they need: for a pane that scrolls. Ordered by `layoutOrder`.
function Stack.Grid(props: GridProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local gap = props.gap or Theme.SPACE.M
	local columns = math.max(props.columns, 1)
	local height = props.cellHeight or (if metrics.compact then Theme.CARD_HEIGHT_COMPACT else Theme.CARD_HEIGHT)
	return create("Frame", {
		Name = props.name or "Grid",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.new(props.width or UDim.new(1, 0), UDim.new()),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Cells = create("UIGridLayout", {
			-- Rounded up, or the last of a line would not fit it by a fraction of a pixel.
			CellSize = UDim2.new(1 / columns, -math.ceil(gap * (columns - 1) / columns), 0, height),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Inside = Layer.at(zIndex, props.children),
	})
end

export type FactProps = Marks.Place & {
	label: string,
	-- What it is, as text (or a binding of it), or an amount of the currency.
	value: any?,
	amount: any?,
	-- An amount the player cannot pay.
	isShort: boolean?,
	tone: any?,
}

function Stack.factHeight(metrics: any): number
	return Type.line("DATA", metrics)
end

-- One pair of a label and its number, at the two ends of the line. The label is cut where the number starts.
local function FactView(props: FactProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	return create(
		"Frame",
		{
			Name = props.name or "Fact",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = UDim2.new(1, 0, 0, Stack.factHeight(metrics)),
			BackgroundTransparency = 1,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {
			Line = Shapes.list({ isHorizontal = true, gap = Theme.SPACE.M }),
			Label = create(Type.Label, {
				role = "LABEL",
				text = props.label,
				color = Theme.MUTED,
				isUpper = true,
				isTruncated = true,
				size = UDim2.fromScale(1, 1),
				layoutOrder = 1,
				children = { Flex = create("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }) },
			}),
			Value = if props.amount ~= nil
				then create(Marks.Currency, {
					amount = props.amount,
					isShort = props.isShort,
					layoutOrder = 2,
				})
				else create(Type.Label, {
					role = "DATA",
					text = props.value,
					color = Theme.textTone(props.tone),
					isFitted = true,
					alignment = Enum.TextXAlignment.Right,
					layoutOrder = 2,
				}),
		})
	)
end
Stack.Fact = memo(FactView)

-- A hairline across what holds it.
function Stack.Divider(props: Marks.Place & { size: UDim2? })
	return create("Frame", {
		Name = props.name or "Divider",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = props.size or UDim2.new(1, 0, 0, Theme.HAIRLINE),
		BackgroundColor3 = Theme.IRON_DARK,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = Layer.use(props.zIndex),
	})
end

-- The head of a group inside a pane: its name over a hairline, and a count or a status at the end.
local function SectionView(props: Marks.Place & { title: string, detail: any? })
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local line = Type.line("LABEL", metrics)
	return create(
		"Frame",
		{
			Name = props.name or "Section",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = UDim2.new(1, 0, 0, line + Theme.SPACE.XS + Theme.HAIRLINE),
			BackgroundTransparency = 1,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Title = create(Type.Label, {
				role = "LABEL",
				text = props.title,
				color = Theme.GOLD_OLD,
				isUpper = true,
				isTruncated = true,
				size = UDim2.new(if props.detail then 0.7 else 1, 0, 0, line),
			}),
			Detail = if props.detail
				then create(Type.Label, {
					role = "LABEL",
					text = props.detail,
					color = Theme.MUTED,
					alignment = Enum.TextXAlignment.Right,
					isTruncated = true,
					position = UDim2.fromScale(0.7, 0),
					size = UDim2.new(0.3, 0, 0, line),
				})
				else nil,
			Line = create(Stack.Divider, { anchorPoint = Vector2.yAxis, position = UDim2.fromScale(0, 1) }),
		})
	)
end
Stack.Section = memo(SectionView)

-- Where a flow of a few steps is: done, here, to come. Told by the fill and the ring, and by the words.
local function StepsView(props: Marks.Place & { steps: { string }, current: number })
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local line = Type.line("LABEL", metrics)
	local count = math.max(#props.steps, 1)
	local children: { [string]: any } = {}
	for index, label in props.steps do
		local isPast, isHere = index < props.current, index == props.current
		children[`Step{index}`] = create("Frame", {
			Position = UDim2.fromScale((index - 1) / count, 0),
			Size = UDim2.new(1 / count, if index < count then -Theme.SPACE.XS else 0, 0, Theme.ACCENT_WIDTH),
			BackgroundColor3 = if isHere then Theme.FOCUS elseif isPast then Theme.BRONZE else Theme.IRON_DARK,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}, {
			Label = create(Type.Label, {
				role = "LABEL",
				text = `{index} · {label}`,
				color = if isHere then Theme.TEXT else Theme.MUTED,
				isUpper = true,
				isTruncated = true,
				position = UDim2.new(0, 0, 1, Theme.SPACE.XS),
			}),
		})
	end
	return create("Frame", {
		Name = props.name or "Steps",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.new(1, 0, 0, Theme.ACCENT_WIDTH + Theme.SPACE.XS + line),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, Layer.at(zIndex, children))
end
Stack.Steps = memo(StepsView)

export type EmptyProps = {
	name: string?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
	-- What would be here and how to get it; what is loading, with its ellipsis; or what went wrong.
	text: string,
	-- It went wrong: the tag that says so, and the way to try again.
	error: string?,
	action: Button.Props?,
	size: UDim2?,
}

-- Instead of a list or a pane with nothing to show: empty, loading or failed. In the middle of its room.
function Stack.Empty(props: EmptyProps)
	local zIndex = Layer.use(props.zIndex)
	local action = props.action
	return create(
		"Frame",
		{
			Name = props.name or "Empty",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = props.size or UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Centre = Shapes.list({
				gap = Theme.SPACE.M,
				horizontal = Enum.HorizontalAlignment.Center,
				vertical = Enum.VerticalAlignment.Center,
			}),
			Error = if props.error
				then create(Marks.Tag, { text = props.error, tone = Theme.DANGER, layoutOrder = 1 })
				else nil,
			Words = create(Type.Label, {
				role = "BODY",
				text = props.text,
				color = Theme.MUTED,
				alignment = Enum.TextXAlignment.Center,
				size = UDim2.fromScale(1, 0),
				automaticSize = Enum.AutomaticSize.Y,
				layoutOrder = 2,
				children = {
					Limit = create("UISizeConstraint", { MaxSize = Vector2.new(Theme.EMPTY_WIDTH, math.huge) }),
				},
			}),
			Action = if action
				then create(Button.Button, Shapes.merge(action, { isInline = true, layoutOrder = 3 }))
				else nil,
		})
	)
end

return Stack
