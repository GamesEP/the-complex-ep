--!strict
--[[
	The settings window, AJUSTES (`plans/gdd/ui.md`, `docs/controls.md`): a tab for the control
	scheme, one for the sound and one for the picture.

	Opens anywhere (Lobby, StartScreen, mid-Run) with the `≡` button, a key or a gamepad button (never
	`Tab`). Never pauses co-op runs. Writes changes via the contracted `SetControlSettings` remote;
	reads live values back from replicated Player attributes.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Text = require(Shared.core.Text)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Preferences = require(Shared.features.controls.Preferences)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)
local PreferencesApplier = require(script.Parent.Parent.PreferencesApplier)
local ControlsFocus = require(script.Parent.ControlsFocus)
local ControlsPanel = require(script.Parent.ControlsPanel)
local PreferencesPanel = require(script.Parent.PreferencesPanel)

local Gothic = ui.Gothic

-- Every ScreenGui here runs ZIndexBehavior.Global, so tree order does not lift content above the
-- panel: Gothic.StoneSurface paints at zIndex 1-2 and anything left at the default 1 renders
-- underneath it (an empty stone panel). Content sits above the surface, below the CornerSpikes (6).
local CONTENT_Z = 5
local PAD = 14
local GAP = 8
local TAB_GAP = 8

local CONTROL_ATTRIBUTES = {
	Attr.Player.ControlScheme,
	Attr.Player.MouseAimAssist,
	Attr.Player.MouseDashToCursor,
	Attr.Player.CursorReticle,
}

local function header(height: number, touch: boolean, compact: boolean, mode: Prompts.Mode)
	return React.createElement("Frame", {
		ZIndex = CONTENT_Z,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
	}, {
		Title = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			Size = UDim2.new(1, -112, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = if compact then 17 else 20,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = Text.t("settings.title"),
		}),
		CloseBtn = React.createElement("TextButton", {
			ZIndex = CONTENT_Z,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(104, if touch then height else 28),
			BackgroundColor3 = ui.BLOOD,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = ui.labelSize(touch or compact),
			TextColor3 = ui.TEXT,
			Text = Text.t("settings.close"),
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				ControlStore.close()
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.2 }),
			Prompt = React.createElement(ui.InputGlyph, {
				-- A keyboard closes the window with the key that opens it.
				action = if mode == "gamepad" then "back" else "settings",
				size = 18,
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.new(0, 6, 0.5, 0),
				zIndex = CONTENT_Z + 1,
			}),
		}),
	})
end

local function tabBar(top: number, height: number, current: ControlStore.Tab, refs: ControlsFocus.TabRefs)
	local children: { [string]: any } = {}
	local share = 1 / #ControlStore.TABS
	for index, tab: ControlStore.Tab in ControlStore.TABS do
		local active = tab == current
		local label = Text.t(`settings.tab.{tab}`)
		children[`Tab_{tab}`] = React.createElement("TextButton", {
			ref = refs[tab],
			ZIndex = CONTENT_Z,
			-- Equal widths with a gap between each two, and none at the ends.
			Position = UDim2.new((index - 1) * share, (index - 1) * share * TAB_GAP, 0, 0),
			Size = UDim2.new(share, (share - 1) * TAB_GAP, 1, 0),
			BackgroundColor3 = if active then ui.BRONZE_DARK else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 14,
			TextColor3 = if active then ui.GOLD_OLD else ui.PARCHMENT,
			Text = if active then `◆  {label}` else label,
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				ControlStore.selectTab(tab)
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, {
				color = if active then ui.GOLD_OLD else ui.BRONZE_DARK,
				thickness = if active then 2 else 1.2,
			}),
		})
	end
	children.Previous = React.createElement(ui.InputGlyph, {
		action = "tabPrevious",
		isGamepadOnly = true,
		size = 18,
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.new(0, 6, 0.5, 0),
		zIndex = CONTENT_Z + 1,
	})
	children.Next = React.createElement(ui.InputGlyph, {
		action = "tabNext",
		isGamepadOnly = true,
		size = 18,
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.new(1, -6, 0.5, 0),
		zIndex = CONTENT_Z + 1,
	})
	return React.createElement("Frame", {
		ZIndex = CONTENT_Z,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
	}, children)
end

local function body(top: number, children: { [string]: any })
	children.Stack = React.createElement("UIListLayout", {
		Padding = UDim.new(0, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	-- Room for the strokes, which the scroll would cut at its edges, and for the scroll bar.
	children.Pad = React.createElement(ui.Pad, { left = 2, right = 8, top = 2, bottom = 2 })
	return React.createElement("ScrollingFrame", {
		ZIndex = CONTENT_Z,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -top),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		ScrollBarThickness = 4,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.fromScale(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, children)
end

local function ControlsModal(): any
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local input = Scaled.useInput()
	local isOpen = hooks.useAtom(ControlStore.open)
	local tab: ControlStore.Tab = hooks.useAtom(ControlStore.tab) :: any
	local attrs = hooks.useAttributes(player, CONTROL_ATTRIBUTES)
	local tabRefs = ControlsFocus.use(isOpen, tab)
	-- A drag moves the values every frame, so the sliders read a binding; a switch is a render.
	local values, setValues = React.useBinding(Preferences.defaults())
	local switches, setSwitches = React.useState(PreferencesPanel.switches(Preferences.defaults()))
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
	end, { isOpen, tab } :: { any })

	if not isOpen then
		return nil
	end

	local touch = metrics.touch
	local headerH = if touch then ui.BUTTON_HEIGHT else 32
	local tabH = if touch then ui.BUTTON_HEIGHT else 32
	local bodyTop = headerH + tabH + 2 * GAP
	local panelW = math.min(if metrics.compact then 520 else 560, metrics.room.X - 2 * ui.MARGIN)
	local maxH = math.max(metrics.room.Y - (Layout.inset() + 2 * ui.MARGIN + 20), 260)
	local content = if tab == "audio" or tab == "graphics"
		then PreferencesPanel.children(tab, values, switches, touch)
		else ControlsPanel.children(
			ControlSchemes.fromAttributes(
				attrs[Attr.Player.ControlScheme],
				attrs[Attr.Player.MouseAimAssist],
				attrs[Attr.Player.MouseDashToCursor],
				attrs[Attr.Player.CursorReticle]
			),
			metrics.compact,
			metrics.compact or touch,
			input.mode
		)

	local inner: { [string]: any } = {
		Pad = React.createElement(ui.Pad, { amount = PAD }),
		Header = header(headerH, touch, metrics.compact, input.mode),
		Tabs = tabBar(headerH + GAP, tabH, tab, tabRefs),
		-- Named after the tab, so each one gets a scroll of its own that starts at the top.
		[`Body_{tab}`] = body(bodyTop, content),
	}

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.42,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
			Selectable = false,
			[React.Event.Activated] = function()
				ControlStore.close()
			end,
		}),
		Panel = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, Layout.inset() * 0.5),
			Size = UDim2.fromOffset(panelW, math.min(maxH, 540)),
			BackgroundTransparency = 1,
			Active = true,
			-- A gamepad's focus does not walk out to the menu behind.
			SelectionGroup = true,
			SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
			SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
			SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
			SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		}, {
			Glow = React.createElement(Gothic.GlowAura, { color = ui.EMBER, transparency = 0.72, zIndex = 0 }),
			Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
			Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 2 }),
			Corners = React.createElement(Gothic.CornerSpikes, { size = 8, zIndex = 6 }),
			Inner = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				ZIndex = CONTENT_Z,
			}, inner),
		}),
	})
end

local screen = {}

function screen.toggle()
	SoundPlayer.play("uiClick")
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
	end, { displayOrder = 95 })
	ControlsFocus.start(mounted.gui)
	return mounted
end

return screen
