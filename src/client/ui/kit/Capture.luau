--!strict
--[[
	A gamepad's focus while a modal is open (docs/ui-design-system.md, "Interaction"): it starts on the
	modal's own button, it stays inside, and it goes back to what had it. Roblox moves it to whatever
	is nearest, which behind a modal is the window it covers.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local Capture = {}

-- What keeps the D-pad and the stick inside a panel, for its props.
Capture.GROUP = table.freeze({
	SelectionGroup = true,
	SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
	SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
	SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
	SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
})

-- The panels that hold the focus now. Only the last one takes it.
local holding: { GuiObject } = {}

local function isGamepad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
end

-- The settings window opens over a modal from a ScreenGui of its own, and its focus is not to be taken.
local function isDrawnOver(panel: GuiObject, focused: GuiObject): boolean
	local own = panel:FindFirstAncestorWhichIsA("ScreenGui")
	local other = focused:FindFirstAncestorWhichIsA("ScreenGui")
	return own ~= nil and other ~= nil and other.DisplayOrder > own.DisplayOrder
end

-- One ref out of several. Any of them may be nil, a function or a ref object.
function Capture.useRefs(first: any, second: any, third: any): any
	return React.useCallback(function(instance: Instance?)
		for _, ref in { first or false, second or false, third or false } :: { any } do
			if type(ref) == "function" then
				ref(instance)
			elseif ref then
				ref.current = instance
			end
		end
	end, { first or false, second or false, third or false } :: { any })
end

-- `isOpen` until it starts to leave; `isLive` while nothing is open over it either. `start` says what
-- gets the focus. The ref goes on the panel.
function Capture.use(isOpen: boolean, isLive: boolean, start: () -> GuiObject?): any
	local panelRef = React.useRef(nil :: GuiObject?)
	local before = React.useRef(nil :: GuiObject?)
	local latest = React.useRef(start)
	latest.current = start

	-- Layout effects, so the focus goes back before React takes the button that has it away.
	React.useLayoutEffect(function(): (() -> ())?
		local panel = panelRef.current
		if not isOpen or not panel then
			return nil
		end
		before.current = GuiService.SelectedObject
		return function()
			local focused = GuiService.SelectedObject
			local saved = before.current
			before.current = nil
			if focused and not focused:IsDescendantOf(panel) then
				return
			end
			local canReturn = saved ~= nil
				and isGamepad()
				and saved:IsDescendantOf(game)
				and not saved:IsDescendantOf(panel)
			GuiService.SelectedObject = if canReturn then saved else nil
		end
	end, { isOpen })

	React.useLayoutEffect(function(): (() -> ())?
		local panel = panelRef.current
		if not isLive or not panel then
			return nil
		end
		table.insert(holding, panel)
		local function hold()
			if holding[#holding] ~= panel or not isGamepad() then
				return
			end
			local focused = GuiService.SelectedObject
			if focused then
				if focused:IsDescendantOf(panel) or isDrawnOver(panel, focused) then
					return
				end
				before.current = focused
			end
			local read = latest.current
			local target = if read then read() else nil
			if target then
				GuiService.SelectedObject = target
			end
		end
		hold()
		local inputChanged = preferredInputChanged:Connect(hold)
		local focusChanged = selectionChanged:Connect(function()
			-- After React has finished with the button that had it.
			task.defer(hold)
		end)
		return function()
			inputChanged:Disconnect()
			focusChanged:Disconnect()
			local at = table.find(holding, panel)
			if at then
				table.remove(holding, at)
			end
		end
	end, { isLive })

	return panelRef
end

return Capture
