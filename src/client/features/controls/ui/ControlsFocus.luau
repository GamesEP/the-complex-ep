--!strict
--[[
	The Controls window with a gamepad. It opens over other menus, so while it is up the focus stays
	inside it and B closes it and nothing behind it. On closing, the focus goes back where it was.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)

local CLOSE_ACTION = "ControlsModalClose"
-- Over the menus it covers, which bind B at +55.
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 80
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local ControlsFocus = {}

-- What had the focus when the window opened.
local covered: GuiObject? = nil

-- Called from the window's root; the ref goes on its close button.
function ControlsFocus.use(isOpen: boolean): any
	local close = React.useRef(nil :: GuiObject?)

	local function focus()
		if
			ControlStore.open()
			and GuiService.SelectedObject == nil
			and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		then
			GuiService.SelectedObject = close.current
		end
	end
	React.useEffect(focus, { isOpen })
	-- A gamepad picked up with the window already open.
	hooks.useSignal(preferredInputChanged, focus)
	-- The mouse options go away with the scheme that has them, and the focus with them.
	hooks.useSignal(selectionChanged, function()
		task.defer(focus)
	end)

	React.useEffect(function(): (() -> ())?
		if not isOpen then
			return nil
		end
		ContextActionService:BindActionAtPriority(CLOSE_ACTION, function(_, state: Enum.UserInputState)
			-- The unbinding comes a render after the store closes.
			if not ControlStore.open() then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin then
				ControlStore.close()
			end
			return Enum.ContextActionResult.Sink
		end, false, ACTION_PRIORITY, Enum.KeyCode.ButtonB)
		return function()
			ContextActionService:UnbindAction(CLOSE_ACTION)
		end
	end, { isOpen })

	return close
end

-- Takes the focus from what is behind when the window opens, however it opens, and gives it back
-- before React takes the focused button away.
function ControlsFocus.start(gui: ScreenGui)
	Charm.subscribe(ControlStore.open, function(isOpen: boolean)
		local focused = GuiService.SelectedObject
		if isOpen then
			covered = focused
			GuiService.SelectedObject = nil
			return
		end
		-- Nil too: without a gamepad nothing in here ever has it.
		if focused == nil or focused:IsDescendantOf(gui) then
			GuiService.SelectedObject = if covered and covered:IsDescendantOf(game) then covered else nil
		end
		covered = nil
	end)
end

return ControlsFocus
