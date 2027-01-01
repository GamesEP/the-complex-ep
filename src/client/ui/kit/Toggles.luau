--!strict
--[[
	What is on or off, and how much (docs/ui-design-system.md, "Settings controls", "Check box"):
	`.k-switch`, `.k-check` and `.k-slider` in ui-mockups/shared/kit.css. A switch and a check box are
	only drawn: the row around them is what is pressed.

	Instances: Switch 5, Check 2 (3 on), Slider 10.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local SliderInput = require(script.Parent.Parent.SliderInput)
local Theme = require(script.Parent.Parent.theme.Palette)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Marks = require(script.Parent.Marks)
local Motion = require(script.Parent.Motion)
local Row = require(script.Parent.Row)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Toggles = {}

export type MarkProps = Marks.Place & { isOn: boolean, isOff: boolean? }

-- The knob's side says it, and the fill behind it.
local function SwitchView(props: MarkProps)
	local zIndex = Layer.use(props.zIndex)
	local side = Motion.use(if props.isOn then 1 else 0, Theme.MOTION.FAST, { isMovement = true })
	local edge = if props.isOff then Theme.IRON_DARK elseif props.isOn then Theme.FOCUS else Theme.IRON_LIGHT
	local knob = if props.isOff then Theme.IRON_LIGHT elseif props.isOn then Theme.INK else Theme.MUTED
	local inset = (Theme.SWITCH_HEIGHT - Theme.CHECK) / 2
	return create("Frame", {
		Name = props.name or "Switch",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(Theme.SWITCH_WIDTH, Theme.SWITCH_HEIGHT),
		BackgroundColor3 = if props.isOn and not props.isOff then Theme.FOCUS else Theme.INK,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(edge),
		Knob = create("Frame", {
			AnchorPoint = Shapes.map(side, function(alpha: number)
				return Vector2.new(alpha, 0.5)
			end),
			Position = Shapes.map(side, function(alpha: number)
				return UDim2.new(alpha, inset * (1 - 2 * alpha), 0.5, 0)
			end),
			Size = UDim2.fromOffset(Theme.CHECK, Theme.CHECK),
			BackgroundColor3 = knob,
			BorderSizePixel = 0,
			ZIndex = zIndex + 1,
		}, { Corner = Shapes.corner() }),
	})
end
Toggles.Switch = memo(SwitchView)

-- Disabled, one that is on stays as it is: it still says so.
local function CheckView(props: MarkProps)
	local zIndex = Layer.use(props.zIndex)
	return create("Frame", {
		Name = props.name or "Check",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(Theme.CHECK, Theme.CHECK),
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Edge = Shapes.edge(
			if props.isOn then Theme.EMBER_CORE elseif props.isOff then Theme.IRON_LIGHT else Theme.GOLD_OLD
		),
		Fill = if props.isOn
			then create("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -2 * Theme.SPACE.XXS, 1, -2 * Theme.SPACE.XXS),
				BackgroundColor3 = Theme.EMBER_CORE,
				BorderSizePixel = 0,
				ZIndex = zIndex + 1,
			})
			else nil,
	})
end
Toggles.Check = memo(CheckView)

export type RowProps = Interact.Common & {
	title: string,
	label: string?,
	isOn: boolean,
}

local function rowProps(props: RowProps, over: { [any]: any }): any
	local merged = Shapes.merge(props, over)
	merged.isOn = nil
	return merged
end

-- A setting: pressing anywhere in it switches it.
function Toggles.ToggleRow(props: RowProps)
	return create(
		Row.Row,
		rowProps(props, {
			trailing = create(Toggles.Switch, { isOn = props.isOn, isOff = props.isDisabled }),
			trailingWidth = Theme.SWITCH_WIDTH,
		})
	)
end

-- One of several that can be on at once.
function Toggles.CheckRow(props: RowProps & { trailing: any?, trailingWidth: number? })
	return create(
		Row.Row,
		rowProps(props, {
			icon = create(Toggles.Check, { isOn = props.isOn, isOff = props.isDisabled }),
			iconWidth = Theme.CHECK,
		})
	)
end

export type SliderProps = {
	-- Names its gamepad binding too.
	name: string,
	label: string,
	-- A binding of 0..1: a drag moves it every frame.
	value: any,
	-- What it says; a percentage without it.
	format: ((value: number) -> string)?,
	onChange: (fraction: number) -> (),
	onCommit: () -> (),
	onNudge: (direction: number) -> (),
	buttonRef: any?,
	isDisabled: boolean?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
}

local function percent(value: number): string
	return `{math.round(value * 100)} %`
end

local function nothing() end

local function rail(props: SliderProps, railRef: any, zIndex: number, isHovered: boolean)
	local isOff = props.isDisabled == true
	local knobEdge = if isOff then Theme.IRON_DARK elseif isHovered then Theme.EMBER_CORE else Theme.GOLD_OLD
	return create("Frame", {
		Name = "Rail",
		ref = railRef,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- Half a knob short at each end, so the knob never leaves the track.
		Size = UDim2.new(1, -Theme.KNOB, 0, Theme.RAIL),
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	}, {
		Edge = Shapes.edge(Theme.IRON_DARK, Theme.HAIRLINE),
		Fill = create("Frame", {
			Size = Shapes.map(props.value, function(value: number)
				return UDim2.fromScale(value, 1)
			end),
			BackgroundColor3 = if isOff then Theme.IRON_LIGHT else Theme.GOLD_OLD,
			BorderSizePixel = 0,
			ZIndex = zIndex,
		}),
		Knob = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = Shapes.map(props.value, function(value: number)
				return UDim2.fromScale(value, 0.5)
			end),
			Size = UDim2.fromOffset(Theme.KNOB, Theme.KNOB),
			BackgroundColor3 = if isOff then Theme.IRON_LIGHT else Theme.BRONZE,
			BorderSizePixel = 0,
			ZIndex = zIndex + 1,
		}, {
			Corner = Shapes.corner(),
			Edge = create(Interact.Edge, { color = knobEdge }),
		}),
	})
end

function Toggles.Slider(props: SliderProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local isOff = props.isDisabled == true
	local press = Interact.use(not isOff)
	local trackRef, railRef = SliderInput.use({
		name = props.name,
		onChange = if press.isEnabled then props.onChange else nothing,
		onCommit = if press.isEnabled then props.onCommit else nothing,
		onNudge = if press.isEnabled then props.onNudge else nothing,
	})
	local line = Type.line("LABEL", metrics)
	local hit = if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer
	local buttonRef = props.buttonRef
	-- The track's own ref, and the one a screen gives to start the focus here.
	local setTrack = React.useCallback(function(track: GuiButton?)
		trackRef.current = track
		if buttonRef then
			buttonRef.current = track
		end
	end, { buttonRef })

	return create(
		"Frame",
		{
			Name = props.name,
			Position = props.position,
			AnchorPoint = props.anchorPoint,
			Size = UDim2.new(1, 0, 0, line + Theme.SPACE.S + hit),
			BackgroundTransparency = 1,
			LayoutOrder = props.layoutOrder,
			ZIndex = zIndex,
		},
		Layer.at(zIndex, {

			Label = create(Type.Label, {
				role = "LABEL",
				text = props.label,
				color = if isOff then Theme.MUTED else nil,
				isUpper = true,
				isTruncated = true,
				size = UDim2.new(0.7, 0, 0, line),
			}),
			Value = create(Type.Label, {
				role = "DATA",
				text = Shapes.map(props.value, props.format or percent),
				color = if isOff then Theme.MUTED else Theme.GOLD_OLD,
				alignment = Enum.TextXAlignment.Right,
				position = UDim2.fromScale(0.7, 0),
				size = UDim2.new(0.3, 0, 0, line),
			}),
			-- A button and not a frame: a frame hands the same drag to the camera as well.
			Track = Interact.surface(
				{ buttonRef = setTrack, position = UDim2.fromOffset(0, line + Theme.SPACE.S) },
				press,
				zIndex,
				{ size = UDim2.new(1, 0, 0, hit) },
				{ Rail = rail(props, railRef, zIndex + 1, press.state.isHovered) }
			),
		})
	)
end

return Toggles
