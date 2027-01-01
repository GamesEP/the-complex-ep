--!strict
--[[
	The states every pressable component has, and how each one looks (docs/ui-design-system.md,
	"States every interactive component has"). One hook and one surface, so a button, a tab and a row
	cannot answer a hover or a gamepad's focus in three different ways.

	The handlers are made once and read the latest props: a render never disconnects an event. What is
	selected, what has the focus and what is the primary stay apart without their colour: a selected
	thing has a marker on one side, a focused one a pale ring held off it by a dark gap, and only the
	primary is filled.

	Instances of a surface: the button, its corner, gradient and edge (4), +1 selected, +6 focused.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)

local Scaled = require(script.Parent.Parent.DesignScale)
local Theme = require(script.Parent.Parent.theme.Palette)
local Fill = require(script.Parent.Fill)
local Layer = require(script.Parent.Layer)
local Motion = require(script.Parent.Motion)
local Shapes = require(script.Parent.Shapes)

local create = React.createElement

local Interact = {}

export type State = { isHovered: boolean, isPressed: boolean, isFocused: boolean }

export type Press = { state: State, isEnabled: boolean, events: { [any]: any } }

-- What every pressable component takes: where it goes, and what it answers.
export type Common = {
	name: string?,
	size: UDim2?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	-- An offset from the layer of its container, for two siblings that overlap.
	zIndex: number?,
	buttonRef: any?,
	isDisabled: boolean?,
	-- Called with `id`, so that one function serves a whole list.
	onActivated: ((id: any) -> ())?,
	id: any?,
}

-- What a press plays: a cue of `Config.SFX`, or false for nothing. Without one, `uiClick`.
export type Sound = string | false

-- What a container says of everything pressable in it: that it waits on the server, that it has just
-- opened and takes no press yet, or that it is on its way out. Nothing in it is pressed then, and only
-- what waits looks disabled.
Interact.Mode = React.createContext("live" :: "live" | "busy" | "arming" | "leaving")

local REST: State = table.freeze({ isHovered = false, isPressed = false, isFocused = false })

-- Roblox draws its own selection box unless it is given something to draw instead. The ring below is
-- ours, so this is an empty frame.
local NO_SELECTION_IMAGE = Instance.new("Frame")
NO_SELECTION_IMAGE.BackgroundTransparency = 1

local WHITE = Color3.new(1, 1, 1) -- what a UIGradient multiplies

local function isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
end

type Latest = { isEnabled: boolean, onActivated: ((id: any) -> ())?, id: any, sound: Sound? }
type Change = { isHovered: boolean?, isPressed: boolean?, isFocused: boolean? }

local function makeHandlers(latest: { current: Latest }, set: (State) -> ())
	local now = REST
	-- One state, and none when nothing changed: a mouse that leaves a resting button renders nothing.
	local function put(change: Change)
		local following: State = {
			isHovered = if change.isHovered == nil then now.isHovered else change.isHovered,
			isPressed = if change.isPressed == nil then now.isPressed else change.isPressed,
			isFocused = if change.isFocused == nil then now.isFocused else change.isFocused,
		}
		if
			following.isHovered ~= now.isHovered
			or following.isPressed ~= now.isPressed
			or following.isFocused ~= now.isFocused
		then
			now = following
			set(following)
		end
	end
	local events: { [any]: any } = {
		[React.Event.MouseEnter] = function()
			put({ isHovered = true })
		end,
		[React.Event.MouseLeave] = function()
			put({ isHovered = false, isPressed = false })
		end,
		[React.Event.InputBegan] = function(_: Instance, input: InputObject)
			if isPress(input) and latest.current.isEnabled then
				put({ isPressed = true })
			end
		end,
		[React.Event.InputEnded] = function(_: Instance, input: InputObject)
			if isPress(input) then
				put({ isPressed = false })
			end
		end,
		[React.Event.SelectionGained] = function()
			put({ isFocused = true })
		end,
		-- The button that let go of it may never tell this one that it came up.
		[React.Event.SelectionLost] = function()
			put({ isFocused = false, isPressed = false })
		end,
		-- It stays selectable when it cannot be pressed, so the gamepad's focus does not jump away from
		-- a buy button with nothing to buy. The press is what is refused.
		[React.Event.Activated] = function()
			local given = latest.current
			if given.isEnabled and given.onActivated then
				if given.sound ~= false then
					SoundPlayer.play(given.sound or "uiClick")
				end
				given.onActivated(given.id)
			end
		end,
	}
	return { put = put, events = events }
end

-- `isStatic`: it has nothing to press now, and may have later.
function Interact.use(
	mayPress: boolean,
	onActivated: ((id: any) -> ())?,
	id: any?,
	isStatic: boolean?,
	sound: Sound?
): Press
	local mode = Scaled.useInput().mode
	local container = React.useContext(Interact.Mode)
	local isEnabled = mayPress and container == "live"
	local raw, setRaw = React.useState(REST)
	local latest = React.useRef(nil :: any)
	latest.current = { isEnabled = isEnabled, onActivated = onActivated, id = id, sound = sound }
	local handlers = React.useMemo(function()
		return makeHandlers(latest :: any, setRaw)
	end, {})

	React.useEffect(function()
		if not isEnabled then
			handlers.put({ isHovered = false, isPressed = false })
		end
	end, { isEnabled })
	React.useEffect(function()
		-- The button that had the focus is gone, and could not say that it lost it.
		if isStatic then
			handlers.put(REST)
		end
	end, { isStatic == true })

	return {
		isEnabled = isEnabled,
		events = handlers.events,
		state = {
			-- A tap enters too, and a hover that stays after the finger left says nothing. Read now and
			-- not when the pointer entered, so it follows a change of device.
			isHovered = isEnabled and raw.isHovered and mode == "keyboard",
			isPressed = isEnabled and raw.isPressed,
			isFocused = raw.isFocused and mode == "gamepad" and not isStatic,
		},
	}
end

-- A border on its way to its colour.
local function Edge(props: { color: Color3, thickness: number? })
	return Shapes.edge(Motion.use(props.color, Theme.MOTION.FAST), props.thickness)
end
Interact.Edge = Edge

-- The gamepad's focus: an INK gap and a pale ring around it, as children of what has the focus. The
-- strokes are offset and the frames are not, so it is right on a button that sizes itself to its
-- words; the button must have no UIPadding, which would shrink the ring with everything else.
-- `baseStroke` is the thickness of the border it goes around.
function Interact.FocusRing(props: { isRound: boolean?, baseStroke: number?, zIndex: number? })
	local zIndex = Layer.use(props.zIndex)
	local base = props.baseStroke or Theme.STROKE
	local radius = if props.isRound then Theme.CORNER_ROUND else Theme.CORNER
	local function band(color: Color3, thickness: number, offset: number, children: any?): any
		return create("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
		}, {
			Corner = Shapes.corner(radius),
			Line = create("UIStroke", {
				Color = color,
				Thickness = thickness,
				BorderOffset = UDim.new(0, offset),
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
			Inside = children,
		})
	end
	return band(Theme.INK, Theme.FOCUS_GAP, base, band(Theme.FOCUS_RING, Theme.FOCUS_STROKE, base + Theme.FOCUS_GAP))
end

-- Selected is never told by the colour of the border alone. Short of the corners, which it would square off.
function Interact.marker(side: "left" | "bottom", zIndex: number): any
	local isLeft = side == "left"
	return create("Frame", {
		AnchorPoint = if isLeft then Vector2.zero else Vector2.yAxis,
		Position = if isLeft then UDim2.fromOffset(0, Theme.CORNER) else UDim2.new(0, Theme.CORNER, 1, 0),
		Size = if isLeft
			then UDim2.new(0, Theme.ACCENT_WIDTH, 1, -2 * Theme.CORNER)
			else UDim2.new(1, -2 * Theme.CORNER, 0, Theme.ACCENT_WIDTH),
		BackgroundColor3 = Theme.FOCUS,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	})
end

export type Look = {
	size: UDim2,
	automaticSize: Enum.AutomaticSize?,
	-- Without one it is only its content: a quiet button, or a hit area around what is drawn.
	fill: Fill.Kind?,
	edge: Color3?,
	hoverEdge: Color3?,
	isSelected: boolean?,
	marker: ("left" | "bottom")?,
	-- Nothing to press in it: a frame, so a button inside it works.
	isStatic: boolean?,
	-- The ring goes on something inside it.
	hasOwnFocus: boolean?,
}

-- The instance itself. `children` is the component's own, already on the layer above `zIndex`.
function Interact.surface(props: Common, press: Press, zIndex: number, look: Look, children: { [string]: any }): any
	local state = press.state
	local edge = look.edge
	if look.isSelected then
		edge = Theme.FOCUS
	elseif edge and state.isHovered then
		edge = look.hoverEdge or edge
	end
	local own: { [any]: any } = {
		Name = props.name,
		ref = props.buttonRef,
		Size = look.size,
		AutomaticSize = look.automaticSize,
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		BackgroundColor3 = WHITE,
		BackgroundTransparency = if look.fill then 0 else 1,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}
	if not look.isStatic then
		own.AutoButtonColor = false
		own.Text = ""
		own.SelectionImageObject = NO_SELECTION_IMAGE
		for event, handler in press.events do
			own[event] = handler
		end
	end
	return create(if look.isStatic then "Frame" else "TextButton", own, {
		Corner = if look.fill then Shapes.corner() else nil,
		Fill = if look.fill then Fill(look.fill, state.isHovered, state.isPressed) else nil,
		Edge = if edge then create(Edge, { color = edge }) else nil,
		Marker = if look.isSelected and look.marker then Interact.marker(look.marker, zIndex + 1) else nil,
		Content = Layer.at(zIndex + 1, children),
		Focus = if state.isFocused
				and not look.hasOwnFocus
				and not look.isStatic
			then Layer.at(zIndex + 3, create(Interact.FocusRing))
			else nil,
	})
end

return Interact
