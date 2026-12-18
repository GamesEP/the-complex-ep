--!strict
--[[
	In-game Admin Dev Panel (Hazard Arc styled collapsible drawer + quick-action strip).

	Mounted only in non-production environments by `Bootstrap.client.luau` (matching `BuildStamp`),
	and additionally gated on `LocalPlayer:GetAttribute("IsAdmin")` (or `Environment.isStudio()`).
	Toggled with `Config.DEBUG_TOGGLE_KEY` (`F4`) on PC or via the bottom-left `DEV` pill on touch/mouse.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local Remotes = require(Shared.core.Net.Remotes)

local Client = script:FindFirstAncestor("Client")
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local EnemyInspector = require(script.Parent.Parent.EnemyInspector)
local HitboxVisualizer = require(script.Parent.Parent.HitboxVisualizer)
local CombatLogPanel = require(script.Parent.CombatLogPanel)
local DebugMetrics = require(script.Parent.DebugMetrics)
local RecorderStrip = require(script.Parent.RecorderStrip)
local DevPrimitives = require(script.Parent.DevPrimitives)
local RunTab = require(script.Parent.tabs.RunTab)
local EnemiesTab = require(script.Parent.tabs.EnemiesTab)
local BuildTab = require(script.Parent.tabs.BuildTab)
local CheatsTab = require(script.Parent.tabs.CheatsTab)
local PresetsTab = require(script.Parent.tabs.PresetsTab)
local OverlaysTab = require(script.Parent.tabs.OverlaysTab)

local TAB_META = {
	{ id = "run", label = "Run" },
	{ id = "enemies", label = "Enem" },
	{ id = "build", label = "Build" },
	{ id = "cheats", label = "Cheats" },
	{ id = "presets", label = "Presets" },
	{ id = "overlays", label = "Overlay" },
}

local QUICK_WORLD_ATTRS = { Attr.World.DebugSandbox }
local QUICK_PLAYER_ATTRS = { Attr.Player.IsAdmin, Attr.Player.DebugGodMode, Attr.Player.DebugNoCooldowns }

export type StartOptions = {
	setArenaTheme: ((string?) -> ())?,
	setTonemapper: ((string?) -> ())?,
	writeCombatTelemetry: ((CombatRecorder.CombatTelemetryOut) -> ())?,
	writeAnimTelemetry: ((CombatRecorder.AnimTelemetryOut) -> ())?,
}

local optionsRef: StartOptions = {}

local function QuickActionStrip(props: { world: Instance, player: Player, room: Vector2 })
	local worldAttrs = hooks.useAttributes(props.world, QUICK_WORLD_ATTRS)
	local playerAttrs = hooks.useAttributes(props.player, QUICK_PLAYER_ATTRS)
	local god = playerAttrs.DebugGodMode == true
	local noCd = playerAttrs.DebugNoCooldowns == true
	local sandbox = worldAttrs.DebugSandbox == true

	-- Bottom-center sits in open space between bottom-left BuildStamp/pills and bottom-right combat
	-- actuators, keeping the top-left HP Vitals bar and top-center SectorBar/UpgradeChoice clear.
	-- Never pass `zIndex > 1` on `ui.Panel`: ScreenGuis here use ZIndexBehavior.Global, so a
	-- parent Panel with ZIndex > 1 draws its dark background ON TOP OF all ZIndex = 1 children.
	return React.createElement(ui.Panel, {
		name = "DevQuickBar",
		automaticSize = Enum.AutomaticSize.XY,
		padding = 6,
		transparency = 0.10,
		accentColor = ui.HAZARD,
		accent = "left",
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.fromOffset(math.floor(props.room.X * 0.5), props.room.Y - ui.MARGIN),
	}, {
		MaxWidth = React.createElement("UISizeConstraint", {
			MaxSize = Vector2.new(math.max(props.room.X - 2 * ui.MARGIN, 220), math.huge),
		}),
		Layout = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Wraps = true,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		God = React.createElement(DevPrimitives.ChipButton, {
			text = "God",
			active = god,
			accent = ui.VITAL,
			height = 24,
			order = 1,
			onActivated = function()
				DevPrimitives.send("setGodMode", { enabled = not god })
			end,
		}),
		NoCd = React.createElement(DevPrimitives.ChipButton, {
			text = "NoCD",
			active = noCd,
			accent = ui.KINETIC,
			height = 24,
			order = 2,
			onActivated = function()
				DevPrimitives.send("setNoCooldowns", { enabled = not noCd })
			end,
		}),
		KillAll = React.createElement(DevPrimitives.ChipButton, {
			text = "Kill All",
			accent = ui.STRIKE,
			height = 24,
			order = 3,
			onActivated = function()
				DevPrimitives.send("killAllEnemies", {})
			end,
		}),
		ClearRoom = React.createElement(DevPrimitives.ChipButton, {
			text = "Clear",
			accent = ui.VITAL,
			height = 24,
			order = 4,
			onActivated = function()
				DevPrimitives.send("clearRoom", {})
			end,
		}),
		BossOh = React.createElement(DevPrimitives.ChipButton, {
			text = "Boss Oh",
			accent = ui.STRIKE,
			height = 24,
			order = 5,
			onActivated = function()
				DevPrimitives.send("jumpRoom", { floor = 2, room = 5 })
			end,
		}),
		Offer = React.createElement(DevPrimitives.ChipButton, {
			text = "+Offer",
			accent = ui.HAZARD,
			height = 24,
			order = 6,
			onActivated = function()
				DevPrimitives.send("pushUpgradeOffer", { count = 1, isStarter = false })
			end,
		}),
		Sandbox = React.createElement(DevPrimitives.ChipButton, {
			text = "Sandbox",
			active = sandbox,
			accent = ui.KINETIC,
			height = 24,
			order = 7,
			onActivated = function()
				DevPrimitives.send("setSandbox", { enabled = not sandbox })
			end,
		}),
		CloseBtn = React.createElement(DevPrimitives.ChipButton, {
			text = "×",
			width = 24,
			height = 24,
			padX = 0,
			accent = ui.STRIKE,
			order = 8,
			onActivated = function()
				DebugStore.setQuickBarVisible(false)
			end,
		}),
	})
end

local function buildTabButtons(activeTab: string): { [string]: any }
	local tabButtons: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.new(1 / 3, -3, 0, 24),
			CellPadding = UDim2.fromOffset(4, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for i, meta in ipairs(TAB_META) do
		tabButtons[`Tab_{meta.id}`] = React.createElement(DevPrimitives.ChipButton, {
			text = meta.label,
			active = activeTab == meta.id,
			accent = ui.HAZARD,
			height = 24,
			textSize = 11,
			padX = 4,
			order = i,
			onActivated = function()
				DebugStore.setTab(meta.id)
			end,
		})
	end
	return tabButtons
end

local function renderTabContent(activeTab: string, world: Instance, player: Player): any
	if activeTab == "run" then
		return React.createElement(RunTab, { world = world })
	elseif activeTab == "enemies" then
		return React.createElement(EnemiesTab, { world = world })
	elseif activeTab == "build" then
		return React.createElement(BuildTab, { player = player })
	elseif activeTab == "cheats" then
		return React.createElement(CheatsTab, { player = player })
	elseif activeTab == "presets" then
		return React.createElement(PresetsTab)
	elseif activeTab == "overlays" then
		return React.createElement(OverlaysTab, {
			player = player,
			setArenaTheme = optionsRef.setArenaTheme,
			setTonemapper = optionsRef.setTonemapper,
		})
	end
	return nil
end

local function TogglePills(props: { isOpen: boolean, quickVisible: boolean, metrics: any })
	-- Desktop places pills beside bottom-left BuildStamp; on touch screens move them to top-right
	-- directly beneath BuildStamp so the bottom-left thumbstick stays completely unobstructed.
	local touch = props.metrics.touch
	local room = props.metrics.room
	local pillAnchor = if touch then Vector2.new(1, 0) else Vector2.new(0, 1)
	local pillPos = if touch
		then UDim2.fromOffset(room.X - ui.MARGIN, Layout.inset() + ui.MARGIN + 48)
		else UDim2.fromOffset(math.min(ui.MARGIN + 198, room.X - 140), room.Y - ui.MARGIN)

	return React.createElement("Frame", {
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		AnchorPoint = pillAnchor,
		Position = pillPos,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		Layout = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		DevPill = React.createElement(DevPrimitives.ChipButton, {
			text = "DEV [F4]",
			active = props.isOpen,
			accent = ui.HAZARD,
			height = 28,
			order = 1,
			onActivated = DebugStore.toggleOpen,
		}),
		QuickPill = React.createElement(DevPrimitives.ChipButton, {
			text = "QUICK",
			active = props.quickVisible,
			accent = ui.KINETIC,
			height = 28,
			order = 2,
			onActivated = DebugStore.toggleQuickBar,
		}),
	})
end

local function DrawerHeader()
	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		Title = React.createElement(ui.Title, {
			text = "THE COMPLEX // ADMIN DEV PANEL",
			font = ui.DISPLAY_FONT,
			textSize = 13,
			color = ui.HAZARD,
			size = UDim2.new(1, -30, 1, 0),
			automaticSize = Enum.AutomaticSize.None,
		}),
		CloseWrap = React.createElement("Frame", {
			Size = UDim2.fromOffset(24, 22),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, {
			CloseBtn = React.createElement(DevPrimitives.ChipButton, {
				text = "×",
				width = 24,
				height = 22,
				padX = 0,
				accent = ui.STRIKE,
				onActivated = function()
					DebugStore.setOpen(false)
				end,
			}),
		}),
	})
end

local function DrawerFooter(props: { status: any })
	local status = props.status
	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, 18),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		Footer = React.createElement(ui.Title, {
			text = if status
				then `{if status.ok then "OK" else "ERR"} · {status.action}{if status.message
						and status.message ~= ""
					then `: {status.message}`
					else ""}`
				else "Listo · F4 abre/cierra el panel",
			font = ui.MONO_FONT,
			textSize = 11,
			color = if status and not status.ok then ui.STRIKE else ui.MUTED,
			size = UDim2.fromScale(1, 1),
			automaticSize = Enum.AutomaticSize.None,
			wrapped = false,
		}),
	})
end

local function DevDrawer(props: { world: Instance, player: Player, activeTab: string, status: any, metrics: any })
	-- Compact 316px drawer stays cleanly to the left of the top-center UpgradeChoice 3-card strip,
	-- and starts below the top-left Vitals HP plate so the player's own HP stays readable at all times.
	local panelWidth = math.min(316, props.metrics.room.X - 2 * ui.MARGIN)
	local drawerTop = Layout.inset() + 86
	local drawerHeight = math.clamp(props.metrics.room.Y - drawerTop - 76, 220, 480)

	return React.createElement(ui.Panel, {
		name = "DevDrawer",
		size = UDim2.fromOffset(panelWidth, drawerHeight),
		automaticSize = Enum.AutomaticSize.None,
		padding = 10,
		transparency = 0.06,
		accentColor = ui.HAZARD,
		accent = "top",
		position = UDim2.fromOffset(ui.MARGIN, drawerTop),
	}, {
		Header = React.createElement(DrawerHeader),
		Tabs = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 52),
			Position = UDim2.fromOffset(0, 28),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ClipsDescendants = true,
		}, buildTabButtons(props.activeTab)),
		Divider = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			Position = UDim2.fromOffset(0, 84),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
		-- Active = true sinks pointer/touch drags so scrolling the Dev Panel never rotates IsoCamera.
		Body = React.createElement("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, -116),
			Position = UDim2.fromOffset(0, 90),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = true,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = ui.HAZARD,
		}, {
			Pad = React.createElement(ui.Pad, { right = 6, top = 2, bottom = 8 }),
			Content = renderTabContent(props.activeTab, props.world, props.player),
		}),
		FooterDivider = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -22),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
		FooterWrap = React.createElement(DrawerFooter, { status = props.status }),
	})
end

local function DevPanelApp(props: { world: Instance, player: Player }): any
	local metrics = Scaled.useLayout()
	local isOpen = hooks.useAtom(DebugStore.isOpen)
	local activeTab = hooks.useAtom(DebugStore.activeTab)
	local quickVisible = hooks.useAtom(DebugStore.quickBarVisible)
	local overlays = hooks.useAtom(DebugStore.overlays)
	local status = hooks.useAtom(DebugStore.lastCommandStatus)
	local isAdminAttr = hooks.useAttribute(props.player, Attr.Player.IsAdmin)

	local allowed = Environment.isStudio() or isAdminAttr == true
	if not allowed then
		return nil
	end

	return React.createElement(Scaled.Frame, nil, {
		TogglePills = React.createElement(TogglePills, {
			isOpen = isOpen,
			quickVisible = quickVisible,
			metrics = metrics,
		}),

		QuickBar = if quickVisible
			then React.createElement(QuickActionStrip, {
				world = props.world,
				player = props.player,
				room = metrics.room,
			})
			else nil,

		MetricsOverlay = if overlays.metrics
			then React.createElement(DebugMetrics, {
				world = props.world,
				player = props.player,
			})
			else nil,

		RecorderOverlay = if overlays.recorder
			then React.createElement(RecorderStrip, {
				topY = Layout.inset() + (if overlays.metrics then 116 else 12),
			})
			else nil,

		CombatLogOverlay = if overlays.combatLog
			then React.createElement(CombatLogPanel, {
				topY = Layout.inset() + (if overlays.metrics then 116 else 12) + (if overlays.recorder then 110 else 0),
			})
			else nil,

		Drawer = if isOpen
			then React.createElement(DevDrawer, {
				world = props.world,
				player = props.player,
				activeTab = activeTab,
				status = status,
				metrics = metrics,
			})
			else nil,
	})
end

local DevPanel = {}
local started = false

function DevPanel.start(options: StartOptions?)
	if started then
		return nil
	end
	started = true
	optionsRef = options or {}

	local localPlayer = Players.LocalPlayer

	ContextActionService:BindAction("DevPanelToggle", function(_name, state)
		if state == Enum.UserInputState.Begin then
			if Environment.isStudio() or localPlayer:GetAttribute(Attr.Player.IsAdmin) == true then
				DebugStore.toggleOpen()
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Config.DEBUG_TOGGLE_KEY)

	Remotes.DebugEvent.OnClientEvent:Connect(function(kind: string, data: any)
		if kind == "commandResult" and type(data) == "table" then
			DebugStore.setCommandStatus({
				action = tostring(data.action or ""),
				ok = data.ok == true,
				message = if data.message ~= nil then tostring(data.message) else nil,
			})
		elseif kind == "combatLog" and type(data) == "table" then
			DebugStore.pushLog({
				seq = tonumber(data.seq) or 0,
				tag = tostring(data.tag or "LOG"),
				text = tostring(data.text or ""),
				kind = (data.kind or "info") :: any,
			})
		elseif kind == "openOverlay" and type(data) == "table" and type(data.overlay) == "string" then
			DebugStore.setOverlay(data.overlay :: any, true)
		end
	end)

	CombatRecorder.start({
		writeCombatTelemetry = optionsRef.writeCombatTelemetry,
		writeAnimTelemetry = optionsRef.writeAnimTelemetry,
	})
	EnemyInspector.start()
	HitboxVisualizer.start()

	-- Wait for World asynchronously so DevPanel.start never blocks early client bootstrap.
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		UI.mount("DevPanel", function()
			return React.createElement(DevPanelApp, {
				world = world,
				player = localPlayer,
			})
		end, { displayOrder = 90 })
	end)
	return nil
end

function DevPanel.handleRecorderCommand(command: string)
	if command == "resetRecorder" then
		CombatRecorder.setForceRecording(true)
		CombatRecorder.reset()
	elseif command == "dumpRecorder" then
		CombatRecorder.dump(false)
	elseif command == "stopRecorder" then
		CombatRecorder.setForceRecording(false)
	end
end

return DevPanel
