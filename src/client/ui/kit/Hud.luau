--!strict
--[[
	What is drawn over the fight (docs/ui-design-system.md, "HUD zones", "Toast", "World-space
	markers"): `.k-panel`, `.k-pill`, `.k-prompt`, `.k-toast`, `.k-hint` and `.k-marker` in
	ui-mockups/shared/kit.css. The HUD tier: a plate the world shows through, and no ornament. Each of
	them leaves the touch controls and the input alone.

	Instances: Panel 6, +1 with a tone; Pill 4; Prompt 10 and its glyph, +4 with progress; Toast 9, +4
	with what is left and +2 and its buttons with a choice; Hint 3 and its glyph; Marker 3 and its emblem.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Prompts = require(Shared.features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local InputGlyph = require(script.Parent.Parent.theme.InputGlyph)
local Theme = require(script.Parent.Parent.theme.Palette)
local Bar = require(script.Parent.Bar)
local Button = require(script.Parent.Button)
local Emblem = require(script.Parent.Emblem)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Motion = require(script.Parent.Motion)
local Shapes = require(script.Parent.Shapes)
local Stack = require(script.Parent.Stack)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Hud = {}

export type PanelProps = Marks.Place & Shapes.ListOptions & {
	-- Without one it is as large as what it holds.
	size: UDim2?,
	-- This wide and as tall as what it holds.
	width: UDim?,
	-- A stripe down its left side: whose or what it is.
	tone: Color3?,
	pad: number?,
	-- Over and under what it holds, when that is not `pad`.
	padY: number?,
	children: any?,
}

-- The HUD's plate. What it holds is a column, or a line with `isHorizontal`.
function Hud.Panel(props: PanelProps)
	local zIndex = Layer.use(props.zIndex)
	local size, width = props.size, props.width
	local automaticSize = if size then nil elseif width then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY
	local pad = props.pad or Theme.SPACE.S
	local padY = props.padY or pad
	local stripe = if props.tone then Theme.ACCENT_WIDTH else 0
	return create("Frame", {
		Name = props.name or "Panel",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = size or (if width then UDim2.new(width, UDim.new()) else UDim2.new()),
		AutomaticSize = automaticSize,
		BackgroundColor3 = Theme.PANEL,
		BackgroundTransparency = 1 - Theme.OPACITY.PLATE,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(Theme.IRON_DARK),
		Tone = if props.tone
			then create("Frame", {
				-- Short of the corners, which it would square off.
				Position = UDim2.fromOffset(0, Theme.CORNER),
				Size = UDim2.new(0, Theme.ACCENT_WIDTH, 1, -2 * Theme.CORNER),
				BackgroundColor3 = props.tone,
				BorderSizePixel = 0,
				ZIndex = zIndex + 1,
			})
			else nil,
		Inside = create("Frame", {
			Size = if size then UDim2.fromScale(1, 1) elseif width then UDim2.fromScale(1, 0) else UDim2.new(),
			AutomaticSize = automaticSize,
			BackgroundTransparency = 1,
			ZIndex = zIndex + 1,
		}, {
			Pad = create("UIPadding", {
				PaddingLeft = UDim.new(0, pad + stripe),
				PaddingRight = UDim.new(0, pad),
				PaddingTop = UDim.new(0, padY),
				PaddingBottom = UDim.new(0, padY),
			}),
			Line = Shapes.list({
				isHorizontal = props.isHorizontal,
				gap = props.gap or Theme.SPACE.S,
				horizontal = props.horizontal,
				vertical = props.vertical,
				wraps = props.wraps,
			}),
			Content = Layer.at(zIndex + 2, props.children),
		}),
	})
end

-- Where the run is, in one line at the top of the screen.
local function PillView(props: Marks.Place & { text: any, tone: any? })
	local metrics = Scaled.useLayout()
	return create("TextLabel", {
		Name = props.name or "Pill",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(0, if metrics.compact then Theme.PILL_COMPACT else Theme.PILL),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.PANEL,
		BackgroundTransparency = 1 - Theme.OPACITY.PLATE,
		BorderSizePixel = 0,
		Font = Type.font("DATA"),
		TextSize = Type.size("DATA", metrics),
		TextColor3 = Theme.textTone(props.tone or Theme.TEXT),
		Text = props.text,
		LayoutOrder = props.layoutOrder,
		ZIndex = Layer.use(props.zIndex),
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(Theme.IRON_DARK),
		Pad = Shapes.pad(Theme.SPACE.L, 0),
	})
end
Hud.Pill = memo(PillView)

export type GlyphProps = {
	name: string?,
	action: Prompts.Action?,
	prompt: Prompts.Prompt?,
	size: number?,
	color: Color3?,
	isPlain: boolean?,
	isGamepadOnly: boolean?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
}

-- The input for an action on the device in hand, on the layer it is in.
function Hud.Glyph(props: GlyphProps)
	return create(
		InputGlyph,
		Shapes.merge(props, { size = props.size or Theme.ICON.GLYPH, zIndex = Layer.use(props.zIndex) })
	)
end

export type PromptProps = Marks.Place & {
	text: string,
	-- What presses it. Nothing on touch, where the button is the prompt.
	action: Prompts.Action?,
	tone: Color3?,
	-- How far along it is, 0..1 or a binding of it: a hold, a count of presses, the time left.
	progress: any?,
}

-- What the player must press now: to get free, to revive, to use what is in front of them.
local function PromptView(props: PromptProps)
	local tone = props.tone or Theme.FOCUS
	return create(Hud.Panel, {
		name = props.name or "Prompt",
		position = props.position,
		anchorPoint = props.anchorPoint,
		layoutOrder = props.layoutOrder,
		zIndex = props.zIndex,
		tone = tone,
		gap = Theme.SPACE.XS,
	}, {
		Line = create(Stack.Stack, { isHorizontal = true, layoutOrder = 1 }, {
			Glyph = if props.action then create(Hud.Glyph, { action = props.action, layoutOrder = 1 }) else nil,
			Words = create(Type.Label, { role = "TITLE", text = props.text, isFitted = true, layoutOrder = 2 }),
		}),
		Progress = if props.progress ~= nil
			then create(Bar, { value = props.progress, tone = tone, layoutOrder = 2 })
			else nil,
	})
end
Hud.Prompt = memo(PromptView)

-- An input and what it does, for a line of them. Nothing on touch.
local function HintView(props: Marks.Place & { action: Prompts.Action, text: string }): any
	if Scaled.useInput().mode == "touch" then
		return nil
	end
	return create(Stack.Stack, {
		name = props.name or "Hint",
		isHorizontal = true,
		gap = Theme.SPACE.XS,
		position = props.position,
		anchorPoint = props.anchorPoint,
		layoutOrder = props.layoutOrder,
		zIndex = props.zIndex,
	}, {
		Glyph = create(Hud.Glyph, { action = props.action, size = Theme.ICON.GLYPH_S, layoutOrder = 1 }),
		Words = create(Type.Label, {
			role = "LABEL",
			text = props.text,
			color = Theme.MUTED,
			isUpper = true,
			isFitted = true,
			layoutOrder = 2,
		}),
	})
end
Hud.Hint = memo(HintView)

export type ToastProps = Marks.Place & {
	text: string,
	-- KINETIC tells, EMBER warns, DANGER is an error.
	tone: Color3,
	-- A choice: at most two, the one that accepts last.
	actions: { Button.Props }?,
	-- What is left to answer, 0..1 or a binding of it.
	left: any?,
	-- From `Motion.usePresence`, so it also leaves. Otherwise it only enters.
	presence: any?,
	-- The most it takes, where it has less room than a screen gives it.
	maxWidth: number?,
}

-- News, in one line. Where it goes, how long it stays and which one is next are the caller's.
function Hud.Toast(props: ToastProps)
	local metrics = Scaled.useLayout()
	local presence = Motion.useEntrance(props.presence, Theme.MOTION.FAST)
	local place = props.position or UDim2.fromScale(0.5, 0)
	local margin = if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	local most = math.min(Theme.TOAST_WIDTH, metrics.room.X - 2 * margin, props.maxWidth or math.huge)
	local buttons: { [string]: any } = {}
	local actions: { Button.Props } = props.actions or {}
	for index, action in actions do
		buttons[`Action{index}`] = create(Button.Button, Shapes.merge(action, { isInline = true, layoutOrder = index }))
	end
	return create(Hud.Panel, {
		name = props.name or "Toast",
		anchorPoint = props.anchorPoint or Vector2.new(0.5, 0),
		position = Shapes.map(presence, function(shown: number)
			return place - UDim2.fromOffset(0, (1 - shown) * Theme.SPACE.S)
		end),
		layoutOrder = props.layoutOrder,
		zIndex = props.zIndex,
		tone = props.tone,
		pad = Theme.SPACE.M,
		horizontal = Enum.HorizontalAlignment.Center,
	}, {
		Words = create(Type.Label, {
			role = "BODY",
			text = props.text,
			alignment = Enum.TextXAlignment.Center,
			size = UDim2.new(),
			automaticSize = Enum.AutomaticSize.XY,
			layoutOrder = 1,
			children = {
				-- One line wherever it fits; a longer one wraps instead of being clipped.
				Limit = create("UISizeConstraint", {
					MaxSize = Vector2.new(most - 2 * Theme.SPACE.M - Theme.ACCENT_WIDTH, math.huge),
				}),
			},
		}),
		Actions = if props.actions then create(Stack.Stack, { isHorizontal = true, layoutOrder = 2 }, buttons) else nil,
		Left = if props.left ~= nil
			then create(Bar, { value = props.left, tone = props.tone, layoutOrder = 3 })
			else nil,
	})
end

-- Over something in the world: a shape in a ring, and never words.
local function MarkerView(props: Marks.Place & { icon: string, tone: Color3, size: number? })
	local size = math.max(props.size or Theme.MARKER, Theme.MARKER)
	local zIndex = Layer.use(props.zIndex)
	return create(
		"Frame",
		{
			Name = props.name or "Marker",
			Position = props.position,
			AnchorPoint = props.anchorPoint or Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Theme.INK,
			BackgroundTransparency = 1 - Theme.OPACITY.PLATE,
			BorderSizePixel = 0,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Corner = Shapes.corner(Theme.CORNER_ROUND),
			Ring = Shapes.edge(props.tone, Theme.FOCUS_STROKE),
			Emblem = create(Emblem.Emblem, {
				id = props.icon,
				size = Theme.ICON.GLYPH_S,
				tone = props.tone,
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
				zIndex = 1,
			}),
		})
	)
end
Hud.Marker = memo(MarkerView)

return Hud
