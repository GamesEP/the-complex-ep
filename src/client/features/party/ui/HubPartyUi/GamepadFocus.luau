--!strict
--[[
	The party menu with a gamepad: something in it always has the focus, and B closes it. Without a
	focus, A starts the run (`HubStartRunConfirm`), so losing it to a button that went away must not
	leave the next press doing that.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)

local CLOSE_ACTION = "HubPartyClose"
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 55
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local GamepadFocus = {}

-- Where the focus goes when nothing has it: the launch button, or the open tab where it is not drawn.
export type Refs = { launch: any, tab: any }

-- `isCovered` says whether another window is open over the menu: the focus and B are that window's.
function GamepadFocus.use(isOpen: boolean, onClose: () -> (), isCovered: (() -> boolean)?): Refs
	local launch = React.useRef(nil :: GuiObject?)
	local tab = React.useRef(nil :: GuiObject?)
	local latestClose = React.useRef(onClose)
	latestClose.current = onClose

	local function focus()
		if
			PartyStore.menuOpen()
			and not (isCovered and isCovered())
			and GuiService.SelectedObject == nil
			and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		then
			GuiService.SelectedObject = launch.current or tab.current
		end
	end
	React.useEffect(focus, { isOpen })
	-- A gamepad picked up with the menu already open.
	hooks.useSignal(preferredInputChanged, focus)
	hooks.useSignal(selectionChanged, function()
		-- After React has finished with the button that had it.
		task.defer(focus)
	end)

	React.useEffect(function(): (() -> ())?
		if not isOpen then
			return nil
		end
		ContextActionService:BindActionAtPriority(CLOSE_ACTION, function(_, state: Enum.UserInputState)
			-- The unbinding comes a render after the store closes.
			if not PartyStore.menuOpen() then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and latestClose.current then
				latestClose.current()
			end
			return Enum.ContextActionResult.Sink
		end, false, ACTION_PRIORITY, Enum.KeyCode.ButtonB)
		return function()
			ContextActionService:UnbindAction(CLOSE_ACTION)
		end
	end, { isOpen })

	return { launch = launch, tab = tab }
end

return GamepadFocus
