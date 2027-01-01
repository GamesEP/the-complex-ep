--!strict
--[[
	How a slider is dragged and nudged, whatever it looks like: `Kit.Slider` draws it. It
	only says where the pointer is; the caller decides the step, and what changing means.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

-- Over the menus a window with a slider covers, which bind the same buttons lower.
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 80

local SliderInput = {}

export type Handlers = {
	name: string,
	onChange: (fraction: number) -> (),
	-- The pointer let go.
	onCommit: () -> (),
	-- One press of the gamepad's left (-1) or right (1) with the track focused.
	onNudge: (direction: number) -> (),
}

-- Follows the pointer through UserInputService and not the track's own events: those stop when it
-- leaves the track, and a drag may end anywhere on the screen.
local function followPointer(track: GuiButton, rail: GuiObject, latest: { current: Handlers }): () -> ()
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
local function followGamepad(track: GuiButton, latest: { current: Handlers }): () -> ()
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

-- The refs of the track, which takes the press, and of the rail the value is measured along.
function SliderInput.use(handlers: Handlers): (any, any)
	local trackRef = React.useRef(nil :: GuiButton?)
	local railRef = React.useRef(nil :: GuiObject?)
	local latest = React.useRef(handlers)
	latest.current = handlers

	React.useEffect(function(): (() -> ())?
		local track, rail = trackRef.current, railRef.current
		if not track or not rail then
			return nil
		end
		local dropPointer = followPointer(track, rail, latest :: any)
		local dropGamepad = followGamepad(track, latest :: any)
		return function()
			dropPointer()
			dropGamepad()
		end
	end, {})

	return trackRef, railRef
end

return SliderInput
