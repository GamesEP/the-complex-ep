--!strict
--[[
	The settings window with a gamepad. It opens over other menus, so while it is up the focus stays
	inside it, B closes it and nothing behind it, and L1 and R1 change its tab and nobody else's. On
	closing, the focus goes back where it was.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local hooks = require(Client.ui.hooks)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)

local ACTION = "ControlsModalGamepad"
-- Over the menus it covers, which bind these at +55, and over the fight, which blocks with L1.
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 80
local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

local ControlsFocus = {}

export type TabRefs = { [ControlStore.Tab]: { current: GuiObject? } }

-- What had the focus when the window opened.
local covered: GuiObject? = nil

local function onButton(_, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	-- The unbinding comes a render after the store closes. A release always goes through: L1 may have
	-- been down as a block when the window opened, and a block nobody lets go of stays up.
	if not ControlStore.open() or state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if input.KeyCode == Enum.KeyCode.ButtonB then
		ControlStore.close()
	else
		SoundPlayer.play("uiClick")
		ControlStore.stepTab(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
	end
	return Enum.ContextActionResult.Sink
end

-- Called from the window's root; the refs go on its tab buttons.
function ControlsFocus.use(isOpen: boolean, tab: ControlStore.Tab): TabRefs
	local controls = React.useRef(nil :: GuiObject?)
	local audio = React.useRef(nil :: GuiObject?)
	local graphics = React.useRef(nil :: GuiObject?)
	local refs: TabRefs = { controls = controls :: any, audio = audio :: any, graphics = graphics :: any }

	local function focusTab()
		if ControlStore.open() and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			local current: ControlStore.Tab = ControlStore.tab() :: any
			GuiService.SelectedObject = refs[current].current
		end
	end
	local function focus()
		if GuiService.SelectedObject == nil then
			focusTab()
		end
	end
	-- Always, and not only with no focus: what had it belongs to the tab that has just gone.
	React.useEffect(focusTab, { isOpen, tab } :: { any })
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
	end, { isOpen })

	return refs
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
