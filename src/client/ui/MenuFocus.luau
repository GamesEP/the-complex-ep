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

local SoundPlayer = require(script:FindFirstAncestor("Client").core.SoundPlayer)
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

-- A ref that says when it is given something. A list that was loading mounts its first row long after
-- the menu opened, and nothing else would tell the focus to go there.
local function attachRef(onAttach: () -> ()): any
	local held: GuiObject? = nil
	return setmetatable({}, {
		__index = function(_, key: string): any
			return if key == "current" then held else nil
		end,
		__newindex = function(_, key: string, value: GuiObject?)
			assert(key == "current", "a ref has only `current`")
			held = value
			if value then
				onAttach()
			end
		end,
	})
end

-- Called from the menu's root; the ref goes on the button that gets the focus.
function MenuFocus.use(options: Options): any
	local focusNow = React.useRef(nil :: (() -> ())?)
	local first = React.useMemo(function()
		return attachRef(function()
			-- After React has finished, when what it was given is in the game.
			if focusNow.current then
				task.defer(focusNow.current)
			end
		end)
	end, {})
	local latest = React.useRef(options)
	latest.current = options
	local isOpen = hooks.useAtom(options.open)

	React.useEffect(function(): (() -> ())?
		-- Nothing is connected while the menu is closed: there are many, and a D-pad step tells them all.
		if not isOpen then
			return nil
		end
		local function isCovered(): boolean
			local now = latest.current
			return now ~= nil and now.isCovered ~= nil and now.isCovered()
		end
		local function focus()
			if
				options.open()
				and not isCovered()
				and GuiService.SelectedObject == nil
				and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
			then
				GuiService.SelectedObject = first.current
			end
		end
		focusNow.current = focus
		focus()
		-- A gamepad picked up with the menu already open.
		local inputChanged = preferredInputChanged:Connect(focus)
		local focusChanged = selectionChanged:Connect(function()
			-- After React has finished with the button that had it.
			task.defer(focus)
		end)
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
			-- The unbinding comes a render after the store closes, and a window over this one owns B.
			if not options.open() or isCovered() then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin and latest.current then
				-- As the close button does. `onClose` itself plays nothing.
				SoundPlayer.play("uiClick")
				latest.current.onClose()
			end
			return Enum.ContextActionResult.Sink
		end, false, ACTION_PRIORITY, Enum.KeyCode.ButtonB)
		return function()
			focusNow.current = nil
			inputChanged:Disconnect()
			focusChanged:Disconnect()
			unsubscribe()
			ContextActionService:UnbindAction(action)
		end
	end, { isOpen })

	return first
end

return MenuFocus
