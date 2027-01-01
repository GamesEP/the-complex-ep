--!strict
--[[
	The round control of the fight (docs/ui-design-system.md, "Actuator") and the node of the skill
	tree ("Tree node"): `.k-actuator`, `.k-node` and `.k-connector` in ui-mockups/shared/kit.css.

	Everything a cooldown moves is a binding. Instances: Actuator 7 and its emblem, +2 cooling, +1 with
	seconds, +2 selected, +1 and 2 per pip, and its glyph's; Node 5 and its emblem, +3 affordable, +2 selected, +4 with
	a cost; Connector 1.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Prompts = require(Shared.features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local InputGlyph = require(script.Parent.Parent.theme.InputGlyph)
local Theme = require(script.Parent.Parent.theme.Palette)
local Emblem = require(script.Parent.Emblem)
local Hold = require(script.Parent.Hold)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Motion = require(script.Parent.Motion)
local Shapes = require(script.Parent.Shapes)
local Sweep = require(script.Parent.Sweep)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Actuator = {}

-- What is over an emblem, whose sculpted parts take many layers.
local EMBLEM = 2
local OVER = EMBLEM + Emblem.LAYERS

local CORE = ColorSequence.new(Theme.STEEL_TOP, Theme.INK)
-- Pressed, the light comes from below: it has sunk.
local CORE_DOWN = ColorSequence.new(Theme.INK, Theme.STEEL_TOP)
local WHITE = Color3.new(1, 1, 1) -- what a UIGradient multiplies

local function core(isPressed: any): any
	return create("UIGradient", {
		Rotation = 90,
		Color = Shapes.map(isPressed, function(isDown: boolean)
			return if isDown then CORE_DOWN else CORE
		end),
	})
end

local function dimmed(isCooling: boolean): number
	return if isCooling then 1 - Theme.OPACITY.COOLING else 1
end

local function disc(zIndex: number, color: Color3, transparency: any, children: { [string]: any }?): any
	local inside: { [string]: any } = children or {}
	inside.Corner = Shapes.corner(Theme.CORNER_ROUND)
	return create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	}, inside)
end

export type Props = Marks.Place & {
	-- The emblem of what it does, and the colour that is its own.
	icon: string,
	tone: Color3,
	-- The attack is larger than the rest.
	isMain: boolean?,
	-- 0..1 or a binding of it: how much of the cooldown, or of a charge, there is. At 1 it is ready.
	charge: any?,
	-- It cannot be used until the charge is full: dimmed, so the seconds over it read. A charge alone, such
	-- as a heavy attack's, does not dim it. A value or a binding of it.
	isCooling: any?,
	-- What is left of the cooldown, as text or a binding of it. Empty when it is ready.
	seconds: any?,
	isHeld: boolean?,
	-- The one a gamepad casts: a ring and a mark of the focus's own colour, since FOCUS is also an ability's.
	isSelected: boolean?,
	isUnavailable: boolean?,
	-- An ability's level, or a dash's charges.
	pips: { count: number, total: number }?,
	action: Prompts.Action?,
	-- Or the prompt itself, for what is not an action with one input.
	prompt: Prompts.Prompt?,
	-- The touch controls. Without them it is a readout, and never takes a click.
	onPress: (() -> ())?,
	onRelease: (() -> ())?,
}

function Actuator.size(isMain: boolean?, isTouch: boolean): number
	local size = if isMain then Theme.CONTROL.ACTUATOR_MAIN else Theme.CONTROL.ACTUATOR
	return if isTouch then size.touch else size.pointer
end

local function ActuatorView(props: Props)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local onPress, onRelease = props.onPress, props.onRelease
	-- A binding, so a press renders nothing, and letting go as it unmounts is no error.
	local isPressed, setPressed = React.useBinding(false)
	local begin = Hold.use(function()
		setPressed(true)
		if onPress then
			onPress()
		end
	end, function()
		setPressed(false)
		if onRelease then
			onRelease()
		end
	end)
	local size = Actuator.size(props.isMain, metrics.touch)
	local isOff = props.isUnavailable == true
	local charge = if props.charge ~= nil then props.charge else 1
	local ring = if isOff
		then Theme.IRON_DARK
		elseif props.isHeld then Theme.FOCUS
		elseif props.isSelected then Theme.FOCUS_RING
		else props.tone
	local isButton = onPress ~= nil

	local own: { [any]: any } = {
		Name = props.name or "Actuator",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}
	if isButton then
		own.Text = ""
		own.AutoButtonColor = false
		-- The press sinks here and never reaches the camera.
		own.Active = true
		-- The gamepad has a button for it: the focus is for menus.
		own.Selectable = false
		own[React.Event.InputBegan] = begin
	end

	return create(
		if isButton then "TextButton" else "Frame",
		own,
		Layer.at(zIndex, {
			Corner = Shapes.corner(Theme.CORNER_ROUND),
			Core = core(if isOff then false else isPressed),
			Ring = Shapes.edge(
				ring,
				Theme.ACTUATOR_STROKE + if props.isHeld or props.isSelected then Theme.HAIRLINE else 0
			),
			Charge = if isOff
				then nil
				else disc(zIndex + 1, props.tone, 0, { Sweep = Sweep(charge, 1 - Theme.OPACITY.CHARGE) }),
			Emblem = create(Emblem.Emblem, {
				id = props.icon,
				size = size * Theme.ICON.CHIP / Theme.ICON.ACTUATOR,
				isOff = isOff,
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
				zIndex = EMBLEM,
			}),
			Dim = if props.isCooling and not isOff
				then disc(zIndex + OVER, Theme.INK, Shapes.map(props.isCooling, dimmed))
				else nil,
			Seconds = if props.seconds ~= nil
				then create(Type.Label, {
					role = "DATA_L",
					text = props.seconds,
					alignment = Enum.TextXAlignment.Center,
					isOutlined = true,
					size = UDim2.fromScale(1, 1),
					zIndex = OVER + 1,
				})
				else nil,
			Selected = if props.isSelected and not isOff
				then Shapes.mark(Theme.FOCUS_RING, UDim2.fromScale(0.5, 1), zIndex + OVER + 2)
				else nil,
			Pips = if props.pips
				then create(Marks.Pips, {
					count = props.pips.count,
					total = props.pips.total,
					tone = props.tone,
					anchorPoint = Vector2.new(0.5, 0.5),
					position = UDim2.fromScale(0.5, 0),
					zIndex = OVER + 2,
				})
				else nil,
			Glyph = if props.action or props.prompt
				then create(InputGlyph, {
					action = props.action,
					prompt = props.prompt,
					size = Theme.ICON.GLYPH_S,
					anchorPoint = Vector2.new(1, 1),
					position = UDim2.new(1, Theme.SPACE.XS, 1, Theme.SPACE.XS),
					zIndex = zIndex + OVER + 2,
				})
				else nil,
		})
	)
end
Actuator.Actuator = memo(ActuatorView)

-- `locked`: what comes before it is not owned. `short`: it is next, and costs more than there is.
export type NodeState = "locked" | "short" | "affordable" | "owned"

export type NodeProps = Interact.Common & {
	icon: string,
	state: NodeState,
	isSelected: boolean?,
	-- Under it: what it costs, in DANGER while it is `short`; or, without a cost, how far along it is.
	cost: (string | number)?,
	level: string?,
}

local RINGS: { [NodeState]: Color3 } = {
	locked = Theme.IRON_DARK,
	short = Theme.BRONZE,
	affordable = Theme.FOCUS,
	owned = Theme.VITAL,
}

-- Its button is the hit area; the disc inside it is what the player sees. Selecting shows its detail.
local function NodeView(props: NodeProps)
	local metrics = Scaled.useLayout()
	local isOff = props.isDisabled == true
	local press = Interact.use(not isOff, props.onActivated, props.id)
	local isPulsing = props.state == "affordable" and not props.isSelected and not isOff
	local pulse = Motion.usePulse(isPulsing)
	local zIndex = Layer.use(props.zIndex)
	local size = Theme.ICON.ACTUATOR
	local hit = if metrics.touch then Theme.CONTROL.HIT.touch else size
	local ring = if isOff
		then Theme.IRON_DARK
		elseif press.state.isHovered and props.state ~= "owned" then Theme.GOLD_OLD
		else RINGS[props.state]
	local under = { anchorPoint = Vector2.new(0.5, 0), position = UDim2.new(0.5, 0, 1, Theme.COIN) }
	return Interact.surface(props, press, zIndex, { size = UDim2.fromOffset(hit, hit), hasOwnFocus = true }, {
		Disc = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = zIndex + 1,
		}, {
			Corner = Shapes.corner(Theme.CORNER_ROUND),
			Core = core(press.state.isPressed),
			Ring = Shapes.edge(ring, Theme.ACTUATOR_STROKE),
			-- A second ring that fades in and out around the first: a stroke whose thickness moves is built
			-- again every frame, and one whose transparency does is not.
			Halo = if isPulsing
				then create("Frame", {
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					ZIndex = zIndex + 1,
				}, {
					Corner = Shapes.corner(Theme.CORNER_ROUND),
					Line = create("UIStroke", {
						Color = ring,
						Thickness = Theme.STROKE,
						BorderOffset = UDim.new(0, Theme.ACTUATOR_STROKE),
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
						Transparency = Shapes.map(pulse, function(alpha: number): number
							return 1 - alpha
						end),
					}),
				})
				else nil,
			Emblem = create(Emblem.Emblem, {
				id = props.icon,
				size = Theme.ICON.BUTTON,
				isOff = isOff or props.state == "locked",
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
				zIndex = EMBLEM,
			}),
			Under = if props.cost ~= nil
				then create(Marks.Currency, {
					name = "Cost",
					amount = props.cost,
					isShort = props.state == "short",
					isOff = isOff,
					anchorPoint = under.anchorPoint,
					position = under.position,
				})
				elseif props.level then create(Type.Label, {
					name = "Level",
					role = "LABEL",
					text = props.level,
					color = Theme.MUTED,
					isFitted = true,
					anchorPoint = under.anchorPoint,
					position = under.position,
				})
				else nil,
			-- A notch under it, so the selected one is not told by a second ring.
			Selected = if props.isSelected
				then Shapes.mark(Theme.FOCUS, UDim2.fromScale(0.5, 1), zIndex + OVER)
				else nil,
			Focus = if press.state.isFocused
				then create(Interact.FocusRing, { isRound = true, baseStroke = Theme.ACTUATOR_STROKE, zIndex = OVER })
				else nil,
		}),
	})
end
Actuator.Node = memo(NodeView)

-- One straight piece of the line between two nodes, from centre to centre. A bend is two of them.
local function ConnectorView(props: { from: Vector2, to: Vector2, isOwned: boolean?, name: string?, zIndex: number? })
	local width = Theme.ACCENT_WIDTH
	local least, most = props.from:Min(props.to), props.from:Max(props.to)
	return create("Frame", {
		Name = props.name or "Connector",
		Position = UDim2.fromOffset(least.X - width / 2, least.Y - width / 2),
		Size = UDim2.fromOffset(most.X - least.X + width, most.Y - least.Y + width),
		BackgroundColor3 = if props.isOwned then Theme.BRONZE else Theme.IRON_DARK,
		BorderSizePixel = 0,
		ZIndex = Layer.use(props.zIndex),
	})
end
Actuator.Connector = memo(ConnectorView)

return Actuator
