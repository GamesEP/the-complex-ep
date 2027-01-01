--!strict
--[[
	The settings window with a gamepad. It opens over other menus, so while it is up the focus stays
	inside it, B closes it and nothing behind it, L1 and R1 change its tab and nobody else's, and the
	right stick scrolls its list. On closing, the focus goes back where it was.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local hooks = require(Client.ui.hooks)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)

local ACTION = "ControlsModalGamepad"
local SCROLL_ACTION = "ControlsModalScroll"
-- Pixels a second with the stick all the way.
local SCROLL_SPEED = 600
local STICK_DEADZONE = 0.2
-- Over the menus it covers, which bind these at +55, and over the fight, which blocks with L1.
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 80
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local ControlsFocus = {}

-- What had the focus when the window opened.
local covered: GuiObject? = nil

local function onButton(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	-- The unbinding comes a render after the store closes. A release always goes through: L1 may have
	-- been down as a block when the window opened, and a block nobody lets go of stays up.
	if not ControlStore.open() or state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	SoundPlayer.play("uiClick")
	if input.KeyCode == Enum.KeyCode.ButtonB then
		ControlStore.close()
	else
		ControlStore.stepTab(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
	end
	return Enum.ContextActionResult.Sink
end

-- The right stick, from -1 to 1 and up first. The keys at the end of the list are only read, so the focus
-- never brings them into sight.
local function useStickScroll(): any
	local scroll = React.useRef(nil :: ScrollingFrame?)
	local push = React.useRef(0)

	React.useEffect(function()
		ContextActionService:BindActionAtPriority(
			SCROLL_ACTION,
			function(_, state: Enum.UserInputState, input: InputObject)
				local isHeld = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
				local y = if isHeld then input.Position.Y else 0
				push.current = if math.abs(y) > STICK_DEADZONE then y else 0
				return Enum.ContextActionResult.Sink
			end,
			false,
			ACTION_PRIORITY,
			Enum.KeyCode.Thumbstick2
		)
		return function()
			ContextActionService:UnbindAction(SCROLL_ACTION)
		end
	end, {})
	hooks.useSignal(RunService.Heartbeat, function(delta: number)
		local list, y = scroll.current, push.current or 0
		if list and y ~= 0 then
			local last = math.max(list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y, 0)
			local at = math.clamp(list.CanvasPosition.Y - y * SCROLL_SPEED * delta, 0, last)
			list.CanvasPosition = Vector2.new(0, at)
		end
	end)

	return scroll
end

-- Called from what is mounted only while the window is open. The first result is the `onOptionRef` of its
-- `Kit.Tabs`, and the second the `scrollRef` of its list.
function ControlsFocus.use(tab: ControlStore.Tab): (any, any)
	local tabs = React.useRef({} :: { [string]: GuiButton })
	local keepTab = React.useCallback(function(id: string, button: GuiButton?)
		(tabs.current :: any)[id] = button
	end, {})

	local function focusTab()
		if ControlStore.open() and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = (tabs.current :: any)[ControlStore.tab()]
		end
	end
	local function focus()
		if GuiService.SelectedObject == nil then
			focusTab()
		end
	end
	-- Always, and not only with no focus: what had it belongs to the tab that has just gone.
	React.useEffect(focusTab, { tab })
	-- A gamepad picked up with the window already open.
	hooks.useSignal(preferredInputChanged, focus)
	-- The mouse options go away with the scheme that has them, and the focus with them.
	hooks.useSignal(selectionChanged, function()
		task.defer(focus)
	end)

	React.useEffect(function()
		ContextActionService:BindActionAtPriority(
			ACTION,
			onButton,
			false,
			ACTION_PRIORITY,
			Enum.KeyCode.ButtonB,
			Enum.KeyCode.ButtonL1,
			Enum.KeyCode.ButtonR1
		)
		return function()
			ContextActionService:UnbindAction(ACTION)
		end
	end, {})

	return keepTab, useStickScroll()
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
