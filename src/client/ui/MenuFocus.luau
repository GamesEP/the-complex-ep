--!strict
--[[
	A simple menu with a gamepad: something in it has the focus while it is open, and B closes it.
	Every menu needs one, because no player can start a selection by themselves: the button Roblox
	keeps for that opens the settings window here (docs/controls.md).
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local hooks = require(script.Parent.hooks)

local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 55
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local MenuFocus = {}

type Options = {
	name: string,
	-- The store's atom.
	open: () -> boolean,
	onClose: () -> (),
	-- Whether another window is open over the menu: the focus and B are that window's.
	isCovered: (() -> boolean)?,
}

-- Whether a gamepad press belongs to whatever has the focus: the D-pad is then walking a menu, such as
-- the settings window over the fight. A keyboard's keys never do, even with a selection active.
function MenuFocus.takes(input: InputObject): boolean
	local kind = input.UserInputType.Value
	return GuiService.SelectedObject ~= nil
		and kind >= Enum.UserInputType.Gamepad1.Value
		and kind <= Enum.UserInputType.Gamepad8.Value
end

-- Called from the menu's root; the ref goes on the button that gets the focus.
function MenuFocus.use(options: Options): any
	local first = React.useRef(nil :: GuiObject?)
	local latest = React.useRef(options)
	latest.current = options
	local isOpen = hooks.useAtom(options.open)

	local function focus()
		local isCovered = options.isCovered
		if
			options.open()
			and not (isCovered and isCovered())
			and GuiService.SelectedObject == nil
			and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		then
			GuiService.SelectedObject = first.current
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
		-- Before React takes the focused button away.
		local unsubscribe = Charm.subscribe(options.open, function(stillOpen: boolean)
			local button = first.current
			local gui = if button then button:FindFirstAncestorOfClass("ScreenGui") else nil
			local focused = GuiService.SelectedObject
			if not stillOpen and gui and focused and focused:IsDescendantOf(gui) then
				GuiService.SelectedObject = nil
			end
		end)
		local action = `{options.name}Close`
		ContextActionService:BindActionAtPriority(action, function(_, state: Enum.UserInputState)
			-- The unbinding comes a render after the store closes.
			if not options.open() then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and latest.current then
				latest.current.onClose()
			end
			return Enum.ContextActionResult.Sink
		end, false, ACTION_PRIORITY, Enum.KeyCode.ButtonB)
		return function()
			unsubscribe()
			ContextActionService:UnbindAction(action)
		end
	end, { isOpen })

	return first
end

return MenuFocus
