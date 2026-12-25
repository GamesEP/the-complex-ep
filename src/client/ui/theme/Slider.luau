--!strict
--[[
	A 0..1 slider: a label and a percentage over a track. See docs/ui-design-system.md, "Slider".

	The value is a binding, because a drag changes it every frame. The slider only says where the
	pointer is; the caller decides the step, and what changing means.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local ui = require(script.Parent.Widgets)

local LABEL_HEIGHT = 16
local RAIL_HEIGHT = 6
local KNOB_SIZE = 18
-- Over the menus a window with a slider covers, which bind the same buttons lower.
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 80

type Props = {
	name: string,
	order: number,
	zIndex: number,
	label: string,
	-- A React binding of the value, 0..1.
	value: any,
	-- How tall the part that takes the press is: at least 44 on touch.
	trackHeight: number,
	onChange: (fraction: number) -> (),
	-- The pointer let go.
	onCommit: () -> (),
	-- One press of the gamepad's left (-1) or right (1) with the track focused.
	onNudge: (direction: number) -> (),
}

-- Follows the pointer through UserInputService and not the track's own events: those stop when it
-- leaves the track, and a drag may end anywhere on the screen.
local function followPointer(track: GuiButton, rail: GuiObject, latest: { current: Props }): () -> ()
	local pointer: InputObject? = nil

	local function report(input: InputObject)
		local width = rail.AbsoluteSize.X
		if width > 0 then
			latest.current.onChange(math.clamp((input.Position.X - rail.AbsolutePosition.X) / width, 0, 1))
		end
	end
	local function release()
		pointer = nil
		latest.current.onCommit()
	end

	local connections = {
		track.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			-- Only a press that starts here: a finger that comes in from elsewhere is reported too, and a
			-- drag that drifts off one slider would move the next one.
			if
				pointer == nil
				and input.UserInputState == Enum.UserInputState.Begin
				and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch)
			then
				pointer = input
				report(input)
			end
		end),
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if pointer == nil then
				return
			end
			if input == pointer then
				report(input)
			elseif
				pointer.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseMovement
			then
				-- The button may have been let go outside the game's window, which says nothing.
				if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
					report(input)
				else
					release()
				end
			end
		end),
		UserInputService.InputEnded:Connect(function(input: InputObject)
			-- By its object for a touch, so another finger lifting does not end the drag.
			local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
			if pointer and (input == pointer or (isMouse and pointer.UserInputType == input.UserInputType)) then
				release()
			end
		end),
	}
	return function()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
	end
end

-- Left and right belong to the slider only while it has the focus.
local function followGamepad(track: GuiButton, latest: { current: Props }): () -> ()
	local action = `Slider_{latest.current.name}`
	local function nudge(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if GuiService.SelectedObject ~= track then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			latest.current.onNudge(if input.KeyCode == Enum.KeyCode.DPadLeft then -1 else 1)
		end
		return Enum.ContextActionResult.Sink
	end
	local function bind()
		ContextActionService:BindActionAtPriority(
			action,
			nudge,
			false,
			ACTION_PRIORITY,
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight
		)
	end
	local gained = track.SelectionGained:Connect(bind)
	local lost = track.SelectionLost:Connect(function()
		ContextActionService:UnbindAction(action)
	end)
	-- The stick moves the focus by itself, and must not take it off the slider sideways.
	track.NextSelectionLeft = track
	track.NextSelectionRight = track
	if GuiService.SelectedObject == track then
		bind()
	end
	return function()
		gained:Disconnect()
		lost:Disconnect()
		ContextActionService:UnbindAction(action)
	end
end

local function rail(props: Props, railRef: any)
	return React.createElement("Frame", {
		ref = railRef,
		ZIndex = props.zIndex,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- Half a knob short at each end, so the knob never leaves the track.
		Size = UDim2.new(1, -KNOB_SIZE, 0, RAIL_HEIGHT),
		BackgroundColor3 = ui.STEEL,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BRONZE_DARK, thickness = 1 }),
		Fill = React.createElement("Frame", {
			ZIndex = props.zIndex,
			Size = props.value:map(function(value: number)
				return UDim2.fromScale(value, 1)
			end),
			BackgroundColor3 = ui.GOLD_OLD,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
		}),
		Knob = React.createElement("Frame", {
			ZIndex = props.zIndex + 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = props.value:map(function(value: number)
				return UDim2.fromScale(value, 0.5)
			end),
			Size = UDim2.fromOffset(KNOB_SIZE, KNOB_SIZE),
			BackgroundColor3 = ui.BRONZE,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.5 }),
		}),
	})
end

local function Slider(props: Props): any
	local trackRef = React.useRef(nil :: GuiButton?)
	local railRef = React.useRef(nil :: GuiObject?)
	local latest = React.useRef(props)
	latest.current = props

	React.useEffect(function(): (() -> ())?
		local track, railFrame = trackRef.current, railRef.current
		if not track or not railFrame then
			return nil
		end
		local dropPointer = followPointer(track, railFrame, latest :: any)
		local dropGamepad = followGamepad(track, latest :: any)
		return function()
			dropPointer()
			dropGamepad()
		end
	end, {})

	return React.createElement("Frame", {
		Name = props.name,
		ZIndex = props.zIndex,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, LABEL_HEIGHT + props.trackHeight),
		BackgroundTransparency = 1,
	}, {
		Label = React.createElement("TextLabel", {
			ZIndex = props.zIndex,
			Size = UDim2.new(1, -60, 0, LABEL_HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.label,
		}),
		Percent = React.createElement("TextLabel", {
			ZIndex = props.zIndex,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(56, LABEL_HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 14,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = props.value:map(function(value: number)
				return `{math.round(value * 100)} %`
			end),
		}),
		-- A button and not a Frame: a Frame hands the same drag to the camera as well.
		Track = React.createElement("TextButton", {
			ref = trackRef,
			ZIndex = props.zIndex,
			Position = UDim2.fromOffset(0, LABEL_HEIGHT),
			Size = UDim2.new(1, 0, 0, props.trackHeight),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
		}, {
			Rail = rail(props, railRef),
		}),
	})
end

return Slider
