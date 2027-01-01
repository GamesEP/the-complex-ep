--!strict
--[[
	The small marks a row, a pane or the HUD carries (docs/ui-design-system.md, "Chip, tag and
	badge"): `.k-tag`, `.k-currency`, `.k-badge`, `.k-pips`, `.k-stat` and `.k-buff` in
	ui-mockups/shared/kit.css. What a HUD writes every frame takes a binding of it.

	Instances: Tag 4, Currency 4, Badge 3, Pips 1 + 2 each, Stat 3, Buff 8 and its emblem, +2 harmful.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage:WaitForChild("Shared").core.Text)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Theme = require(script.Parent.Parent.theme.Palette)
local Emblem = require(script.Parent.Emblem)
local Layer = require(script.Parent.Layer)
local Shapes = require(script.Parent.Shapes)
local Sweep = require(script.Parent.Sweep)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Marks = {}

export type Place = {
	name: string?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
}

-- A category or a status: `LABEL` text on a tight plate, in capitals.
local function TagView(props: Place & { text: string, tone: Color3?, isOff: boolean? })
	local metrics = Scaled.useLayout()
	return create("TextLabel", {
		Name = props.name or "Tag",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(0, Theme.TAG),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		Font = Type.font("LABEL"),
		TextSize = Type.size("LABEL", metrics),
		TextColor3 = if props.isOff then Theme.MUTED else Theme.textTone(props.tone or Theme.MUTED),
		Text = Text.upper(props.text),
		LayoutOrder = props.layoutOrder,
		ZIndex = Layer.use(props.zIndex),
	}, {
		Corner = Shapes.corner(Theme.CORNER_TIGHT),
		Edge = Shapes.edge(Theme.IRON_DARK, Theme.HAIRLINE),
		Pad = Shapes.pad(Theme.SPACE.XS, 0),
	})
end
Marks.Tag = memo(TagView)

export type CurrencyProps = Place & {
	-- A string, or a binding of one.
	amount: any,
	-- An amount the player cannot pay.
	isShort: boolean?,
	isOff: boolean?,
}

-- An amount of the currency behind its coin. As wide as both: anchor it at its right to align it there.
local function CurrencyView(props: CurrencyProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local box = Theme.ICON.GLYPH_S
	local before = box + Theme.SPACE.XS
	return create("TextLabel", {
		Name = props.name or "Currency",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(0, Type.line("DATA", metrics)),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = Type.font("DATA"),
		TextSize = Type.size("DATA", metrics),
		TextColor3 = if props.isOff then Theme.MUTED elseif props.isShort then Theme.DANGER_TEXT else Theme.TEXT,
		Text = props.amount,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		-- The coin stands in the padding, so the words need no list to come after it.
		Room = create("UIPadding", { PaddingLeft = UDim.new(0, before) }),
		Coin = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, box / 2 - before, 0.5, 0),
			Size = UDim2.fromOffset(Theme.COIN, Theme.COIN),
			Rotation = 45,
			BackgroundColor3 = if props.isOff then Theme.MUTED else Theme.GOLD_OLD,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}, {
			Rim = create("UIStroke", { Color = Theme.BRONZE_DARK, Thickness = Theme.STROKE }),
		}),
	})
end
Marks.Currency = memo(CurrencyView)

-- How many are waiting: a round seal, wider with two digits.
local function BadgeView(props: Place & { text: string, tone: Color3? })
	local metrics = Scaled.useLayout()
	return create("TextLabel", {
		Name = props.name or "Badge",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(if #props.text > 1 then Theme.BADGE + Theme.SPACE.S else Theme.BADGE, Theme.BADGE),
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		Font = Type.font("KEY"),
		TextSize = Type.size("KEY", metrics),
		TextColor3 = Theme.TEXT,
		Text = props.text,
		LayoutOrder = props.layoutOrder,
		ZIndex = Layer.use(props.zIndex),
	}, { Corner = Shapes.corner(Theme.CORNER_ROUND), Edge = Shapes.edge(props.tone or Theme.DANGER) })
end
Marks.Badge = memo(BadgeView)

-- A small count out of a few: an ability's level, the charges of a dash.
local function PipsView(props: Place & { count: number, total: number, tone: Color3? })
	local zIndex = Layer.use(props.zIndex)
	local step = Theme.PIP + Theme.SPACE.XS
	local children: { [string]: any } = {}
	for index = 1, props.total do
		children[`Pip{index}`] = create("Frame", {
			Position = UDim2.fromOffset((index - 1) * step, 0),
			Size = UDim2.fromOffset(Theme.PIP, Theme.PIP),
			BackgroundColor3 = if index <= props.count then props.tone or Theme.FOCUS else Theme.IRON_LIGHT,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}, { Corner = Shapes.corner(Theme.CORNER_ROUND) })
	end
	return create("Frame", {
		Name = props.name or "Pips",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(math.max(props.total * step - Theme.SPACE.XS, 0), Theme.PIP),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, children)
end
Marks.Pips = memo(PipsView)

export type StatProps = Place & {
	label: string,
	-- A string, or a binding of one.
	value: any,
	-- Of the number: a colour, or a binding of one.
	tone: any?,
	size: UDim2?,
	alignment: Enum.TextXAlignment?,
}

-- A number worth a line of its own, over what it is.
local function StatView(props: StatProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local numberLine = Type.line("DATA_L", metrics)
	local wordsLine = Type.line("LABEL", metrics)
	local alignment = props.alignment or Enum.TextXAlignment.Center
	return create(
		"Frame",
		{
			Name = props.name or "Stat",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = props.size or UDim2.new(1, 0, 0, numberLine + Theme.SPACE.XXS + wordsLine),
			BackgroundTransparency = 1,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Value = create(Type.Label, {
				role = "DATA_L",
				text = props.value,
				color = props.tone,
				alignment = alignment,
				isTruncated = true,
			}),
			Label = create(Type.Label, {
				role = "LABEL",
				text = props.label,
				color = Theme.MUTED,
				alignment = alignment,
				isUpper = true,
				isTruncated = true,
				position = UDim2.fromOffset(0, numberLine + Theme.SPACE.XXS),
			}),
		})
	)
end
Marks.Stat = memo(StatView)

export type BuffProps = Place & {
	-- The emblem that is its name, by id or as the boxes of a feature's own.
	icon: string?,
	parts: { Emblem.Part }?,
	tone: Color3,
	-- It is against the player: marked, since its tone is its own and may be a good one's too.
	isHarmful: boolean?,
	-- What is left of it, 0..1, and in seconds: each a value or a binding of one.
	left: any,
	seconds: any,
}

-- A timed effect: its emblem over its seconds, inside a border that empties downwards.
local function BuffView(props: BuffProps)
	local zIndex = Layer.use(props.zIndex)
	return create(
		"Frame",
		{
			Name = props.name or "Buff",
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = UDim2.fromOffset(Theme.CHIP, Theme.CHIP),
			BackgroundColor3 = Theme.PANEL,
			BackgroundTransparency = 1 - Theme.OPACITY.PLATE,
			BorderSizePixel = 0,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Corner = Shapes.corner(),
			Track = Shapes.edge(Theme.IRON_DARK),
			Left = create("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = zIndex + 1,
			}, {
				Corner = Shapes.corner(),
				Edge = create("UIStroke", {
					Color = props.tone,
					Thickness = Theme.FOCUS_STROKE,
					ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				}, { Sweep = Sweep(props.left, 0) }),
			}),
			Emblem = create(Emblem.Emblem, {
				id = props.icon,
				parts = props.parts,
				size = Theme.ICON.GLYPH,
				tone = props.tone,
				anchorPoint = Vector2.new(0.5, 0),
				position = UDim2.new(0.5, 0, 0, Theme.SPACE.XXS),
				zIndex = 1,
			}),
			Seconds = create(Type.Label, {
				role = "DATA",
				text = props.seconds,
				alignment = Enum.TextXAlignment.Center,
				isOutlined = true,
				isTruncated = true,
				anchorPoint = Vector2.yAxis,
				position = UDim2.fromScale(0, 1),
				zIndex = 1 + Emblem.LAYERS,
			}),
			Harmful = if props.isHarmful
				then Shapes.mark(
					Theme.DANGER,
					UDim2.new(1, -Theme.SPACE.XS, 0, Theme.SPACE.XS),
					zIndex + 2 + Emblem.LAYERS
				)
				else nil,
		})
	)
end
Marks.Buff = memo(BuffView)

return Marks
