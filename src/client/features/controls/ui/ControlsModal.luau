--!strict
--[[
	The settings window, AJUSTES (`plans/gdd/ui.md`, `docs/controls.md`): a tab for the control
	scheme, one for the sound and one for the picture. Built from ui-mockups/design/settings.html.

	A `Kit.Window` and not a `Kit.Modal`: it has tabs and lists and decides nothing. It is over every
	other screen, the modals included, because it opens from any of them.

	Opens anywhere (Lobby, StartScreen, mid-Run) with the `≡` button, a key or a gamepad button (never
	`Tab`). Never pauses co-op runs. Writes changes via the contracted `SetControlSettings` remote;
	reads live values back from replicated Player attributes.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Place = require(Shared.core.Place)
local Text = require(Shared.core.Text)
local Preferences = require(Shared.features.controls.Preferences)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)
local PreferencesApplier = require(script.Parent.Parent.PreferencesApplier)
local ControlsFocus = require(script.Parent.ControlsFocus)
local ControlsPanel = require(script.Parent.ControlsPanel)
local PreferencesPanel = require(script.Parent.PreferencesPanel)

-- At 1280 it leaves the HUD's column free: you, your squad and the buffs (docs/ui-design-system.md, "Station").
local WINDOW_WIDTH = 800

local CONTROL_ATTRIBUTES = {
	Attr.Player.ControlScheme,
	Attr.Player.MouseAimAssist,
	Attr.Player.MouseDashToCursor,
	Attr.Player.CursorReticle,
}

local function selectTab(id: string)
	ControlStore.selectTab(id :: any)
end

local function closeOutside()
	SoundPlayer.play("uiClick")
	ControlStore.close()
end

local function tabBar(current: ControlStore.Tab, onOptionRef: any): any
	local tabs: { Kit.Tab } = {}
	for _, tab: ControlStore.Tab in ControlStore.TABS do
		table.insert(tabs, { id = tab :: string, label = Text.t(`settings.tab.{tab}`) })
	end
	return React.createElement(Kit.Tabs, {
		name = "Settings",
		tabs = tabs,
		selected = current :: string,
		onSelect = selectTab,
		onOptionRef = onOptionRef,
		-- `ControlsFocus` has the shoulders: over the menu behind, and letting a held block go.
		isActive = false,
	})
end

-- Under the window's scrim, which lets a press through: it closes, and never reaches the fight or the menu
-- behind. It stops above the thumbstick and the jump button while they are out, so the player still walks;
-- a sheet or a modal behind has put them away, and then it covers everything.
local function backdrop(): any
	local band = if GuiService.TouchControlsEnabled then Layout.band() else 0
	return React.createElement("TextButton", {
		Size = UDim2.new(1, 0, 1, -band),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Active = true,
		Selectable = false,
		ZIndex = 0,
		[React.Event.Activated] = closeOutside,
	})
end

local function Settings(): any
	local metrics = Scaled.useLayout()
	local input = Scaled.useInput()
	local tab: ControlStore.Tab = hooks.useAtom(ControlStore.tab) :: any
	local attrs = hooks.useAttributes(Players.LocalPlayer, CONTROL_ATTRIBUTES)
	local onTabRef, scrollRef = ControlsFocus.use(tab)
	-- A drag moves the values every frame, so the sliders read a binding; a switch is a render.
	local values, setValues = React.useBinding(PreferencesApplier.shown())
	local switches, setSwitches = React.useState(function()
		return PreferencesPanel.switches(PreferencesApplier.shown())
	end)
	React.useEffect(function()
		return PreferencesApplier.watch(function(shown: Preferences.Values)
			setValues(shown)
			setSwitches(function(previous: PreferencesPanel.Switches)
				return PreferencesPanel.switches(shown, previous)
			end)
		end)
	end, {})
	-- A drag or a wait that the window closed on: the last value shown is the one saved.
	React.useEffect(function()
		return function()
			PreferencesApplier.commit()
		end
	end, { tab })

	local content = if tab == "audio" or tab == "graphics"
		then PreferencesPanel.children(tab, values, switches, scrollRef)
		else ControlsPanel.children(ControlsPanel.settings(attrs), metrics.compact, input.mode, scrollRef)

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = backdrop(),
		Window = React.createElement(Kit.Window, {
			name = "SettingsPanel",
			title = Text.t("settings.title"),
			width = WINDOW_WIDTH,
			isAside = true,
			onClose = ControlStore.close,
			tabs = tabBar(tab, onTabRef),
		}, content),
	})
end

-- Nothing of the window listens to anything while it is closed.
local function ControlsModal(): any
	return if hooks.useAtom(ControlStore.open) then React.createElement(Settings) else nil
end

-- The offer to revive lasts seconds, and the window would be over it.
local function closeOnWipe()
	local world = workspace:WaitForChild("World")
	world:GetAttributeChangedSignal(Attr.World.WipeReviveActive):Connect(function()
		if world:GetAttribute(Attr.World.WipeReviveActive) == true then
			ControlStore.close()
		end
	end)
end

local screen = {}

-- Silent: the `≡` buttons that call it click by themselves.
function screen.toggle()
	ControlStore.toggle(Layout.isTouch())
end

function screen.start()
	-- The gamepad button is sunk in every state: Roblox uses it to start a selection of its own, and
	-- every menu here sets its own focus (docs/controls.md, "With a gamepad").
	ContextActionService:BindActionAtPriority(
		"ToggleControlsModal",
		function(_, state: Enum.UserInputState, input: InputObject)
			if UserInputService:GetFocusedTextBox() ~= nil then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin then
				SoundPlayer.play("uiClick")
				screen.toggle()
				return Enum.ContextActionResult.Sink
			end
			return if input.KeyCode == Enum.KeyCode.ButtonSelect
				then Enum.ContextActionResult.Sink
				else Enum.ContextActionResult.Pass
		end,
		false,
		Enum.ContextActionPriority.High.Value + 80,
		Enum.KeyCode.T,
		Enum.KeyCode.ButtonSelect
	)

	local mounted = UI.mount("ControlsModal", function()
		return React.createElement(ControlsModal, nil)
	end, { layer = "SETTINGS" })
	ControlsFocus.start(mounted.gui)
	if Place.current() == Place.RUN then
		task.spawn(closeOnWipe)
	end
	return mounted
end

return screen
