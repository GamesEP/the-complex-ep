--!strict
--[[
	The staff's dev tools on screen (docs/debug-tools.md, design: ui-mockups/design/dev-panel.html): the
	launcher, its quick bar, the drawer with its tabs, and the column of overlays.

	Mounted only in non-production environments by the places' wiring, as `BuildStamp` is, and gated again on
	`LocalPlayer:GetAttribute("IsAdmin")` (or `Environment.isStudio()`). `Config.DEBUG_TOGGLE_KEY` (F4) opens
	the drawer, and so does the launcher's `DEV`.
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
local TopStrip = require(Client.ui.TopStrip)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local EnemyInspector = require(script.Parent.Parent.EnemyInspector)
local HitboxVisualizer = require(script.Parent.Parent.HitboxVisualizer)
local CombatLogPanel = require(script.Parent.CombatLogPanel)
local DebugMetrics = require(script.Parent.DebugMetrics)
local RecorderStrip = require(script.Parent.RecorderStrip)
local DevLayout = require(script.Parent.DevLayout)
local DevPrimitives = require(script.Parent.DevPrimitives)
local RunTab = require(script.Parent.tabs.RunTab)
local EnemiesTab = require(script.Parent.tabs.EnemiesTab)
local BuildTab = require(script.Parent.tabs.BuildTab)
local CheatsTab = require(script.Parent.tabs.CheatsTab)
local PresetsTab = require(script.Parent.tabs.PresetsTab)
local OverlaysTab = require(script.Parent.tabs.OverlaysTab)

local Theme = Kit.Theme
local SPACE = Theme.SPACE

local TAB_META = {
	{ id = "run", label = "Run" },
	{ id = "enemies", label = "Enem" },
	{ id = "build", label = "Build" },
	{ id = "cheats", label = "Cheats" },
	{ id = "presets", label = "Preset" },
	{ id = "overlays", label = "Capas" },
}
-- Two lines of them: six in one are narrower than a thumb on the smallest phone.
local TAB_COLUMNS = 3

local QUICK_WORLD_ATTRS = { Attr.World.DebugSandbox }
local QUICK_PLAYER_ATTRS = { Attr.Player.IsAdmin, Attr.Player.DebugGodMode, Attr.Player.DebugNoCooldowns }

export type StartOptions = {
	setArenaTheme: ((string?) -> ())?,
	setTonemapper: ((string?) -> ())?,
	writeCombatTelemetry: ((CombatRecorder.CombatTelemetryOut) -> ())?,
	writeAnimTelemetry: ((CombatRecorder.AnimTelemetryOut) -> ())?,
}

local optionsRef: StartOptions = {}

-- One line of chips, which scrolls when it has less room than they need.
local function QuickBar(props: { world: Instance, player: Player, most: number, position: UDim2? })
	local metrics = Scaled.useLayout()
	local content, setContent = React.useBinding(0)
	local worldAttrs = hooks.useAttributes(props.world, QUICK_WORLD_ATTRS)
	local playerAttrs = hooks.useAttributes(props.player, QUICK_PLAYER_ATTRS)
	local god = playerAttrs.DebugGodMode == true
	local noCd = playerAttrs.DebugNoCooldowns == true
	local sandbox = worldAttrs.DebugSandbox == true

	return React.createElement("ScrollingFrame", {
		Name = "DevQuickBar",
		-- As wide as its chips, up to the room there is.
		Size = content:map(function(width: number)
			return UDim2.fromOffset(
				math.min(width + 2 * Theme.HAIRLINE, props.most),
				DevLayout.hit(metrics) + 2 * Theme.HAIRLINE
			)
		end),
		Position = props.position,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.X,
		-- Only drawn while there is more than fits.
		ScrollBarThickness = SPACE.XS,
		ScrollBarImageColor3 = Theme.DEV_ACCENT,
		LayoutOrder = 1,
		ZIndex = Kit.useLayer(),
	}, {
		-- A hairline of room for the borders, which are drawn outside and would be cut.
		Pad = React.createElement("UIPadding", {
			PaddingLeft = UDim.new(0, Theme.HAIRLINE),
			PaddingRight = UDim.new(0, Theme.HAIRLINE),
		}),
		Line = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, DevLayout.gap(metrics)),
			SortOrder = Enum.SortOrder.LayoutOrder,
			[React.Change.AbsoluteContentSize] = function(layout: UIListLayout)
				setContent(layout.AbsoluteContentSize.X / metrics.scale)
			end,
		}),
		God = React.createElement(DevPrimitives.ChipButton, {
			text = "God",
			active = god,
			order = 1,
			onActivated = function()
				DevPrimitives.send("setGodMode", { enabled = not god })
			end,
		}),
		NoCd = React.createElement(DevPrimitives.ChipButton, {
			text = "NoCD",
			active = noCd,
			order = 2,
			onActivated = function()
				DevPrimitives.send("setNoCooldowns", { enabled = not noCd })
			end,
		}),
		KillAll = React.createElement(DevPrimitives.ChipButton, {
			text = "Kill All",
			tone = Theme.DANGER,
			order = 3,
			onActivated = function()
				DevPrimitives.send("killAllEnemies", {})
			end,
		}),
		ClearRoom = React.createElement(DevPrimitives.ChipButton, {
			text = "Clear",
			tone = Theme.VITAL,
			order = 4,
			onActivated = function()
				DevPrimitives.send("clearRoom", {})
			end,
		}),
		BossOh = React.createElement(DevPrimitives.ChipButton, {
			text = "Boss Oh",
			tone = Theme.DANGER,
			order = 5,
			onActivated = function()
				DevPrimitives.send("jumpRoom", { floor = 2, room = 5 })
			end,
		}),
		Offer = React.createElement(DevPrimitives.ChipButton, {
			text = "+Offer",
			order = 6,
			onActivated = function()
				DevPrimitives.send("pushUpgradeOffer", { count = 1, isStarter = false })
			end,
		}),
		Sandbox = React.createElement(DevPrimitives.ChipButton, {
			text = "Sandbox",
			active = sandbox,
			order = 7,
			onActivated = function()
				DevPrimitives.send("setSandbox", { enabled = not sandbox })
			end,
		}),
	})
end

-- In the band of Roblox's own buttons, at its right end. Upright a phone's has no room for the quick bar,
-- which goes over the boss's plate there; sideways it is away while a toast is in that band.
local function DevLauncher(props: { isOpen: boolean, quickVisible: boolean, world: Instance, player: Player })
	local metrics = Scaled.useLayout()
	local isKeyboard = Scaled.useInput().mode == "keyboard"
	local barEnd = TopStrip.useBarEnd(metrics)
	local isStripTaken = hooks.useAtom(TopStrip.isTaken)
	local box = DevLayout.launcher(metrics, barEnd)
	local isAlone = DevLayout.isPortrait(metrics)
	local alone = DevLayout.quickAlone(metrics)
	local pill = UDim2.fromOffset(TopStrip.PILL, DevLayout.hit(metrics))

	return React.createElement(React.Fragment, nil, {
		Launcher = React.createElement(Kit.Stack, {
			name = "DevLauncher",
			isHorizontal = true,
			gap = DevLayout.gap(metrics),
			horizontal = Enum.HorizontalAlignment.Right,
			position = UDim2.fromOffset(box.position.X, box.position.Y),
			size = UDim2.fromOffset(box.size.X, box.size.Y),
		}, {
			Quick = if props.quickVisible
					and not isAlone
					and not isStripTaken
				then React.createElement(QuickBar, {
					world = props.world,
					player = props.player,
					most = DevLayout.quickWidth(metrics, barEnd),
				})
				else nil,
			DevPill = React.createElement(DevPrimitives.ChipButton, {
				text = if isKeyboard then `DEV [{Config.DEBUG_TOGGLE_KEY.Name}]` else "DEV",
				active = props.isOpen,
				size = pill,
				order = 2,
				onActivated = DebugStore.toggleOpen,
			}),
			QuickPill = React.createElement(DevPrimitives.ChipButton, {
				text = "QUICK",
				active = props.quickVisible,
				size = pill,
				order = 3,
				onActivated = DebugStore.toggleQuickBar,
			}),
		}),
		-- Not with the drawer, which leaves it no room there.
		QuickAlone = if props.quickVisible
				and isAlone
				and not props.isOpen
			then React.createElement(QuickBar, {
				world = props.world,
				player = props.player,
				most = alone.size.X,
				position = UDim2.fromOffset(alone.position.X, alone.position.Y),
			})
			else nil,
	})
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

local function DrawerHeader(props: { activeTab: string, height: number })
	local metrics = Scaled.useLayout()
	local hit = DevLayout.hit(metrics)
	local tabs: { [string]: any } = {}
	for i, meta in ipairs(TAB_META) do
		tabs[`Tab_{meta.id}`] = React.createElement(DevPrimitives.ChipButton, {
			text = meta.label,
			active = props.activeTab == meta.id,
			size = UDim2.fromScale(1, 1),
			order = i,
			onActivated = function()
				DebugStore.setTab(meta.id)
			end,
		})
	end
	return React.createElement(Kit.Stack, {
		name = "Header",
		isHorizontal = true,
		vertical = Enum.VerticalAlignment.Top,
		size = UDim2.new(1, 0, 0, props.height),
		layoutOrder = 1,
	}, {
		Tabs = React.createElement(Kit.Grid, {
			name = "Tabs",
			columns = TAB_COLUMNS,
			cellHeight = hit,
			gap = DevLayout.gap(metrics),
			width = UDim.new(1, -SPACE.S - hit),
			layoutOrder = 1,
		}, tabs),
		DrawerClose = React.createElement(DevPrimitives.CloseButton, {
			name = "DrawerClose",
			order = 2,
			onActivated = function()
				DebugStore.setOpen(false)
			end,
		}),
	})
end

local function Rule(props: { order: number })
	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, Theme.HAIRLINE),
		BackgroundColor3 = Theme.DEV_LINE,
		BorderSizePixel = 0,
		LayoutOrder = props.order,
		ZIndex = Kit.useLayer(),
	})
end

local function DrawerBody(props: { height: UDim, children: any? })
	return React.createElement("ScrollingFrame", {
		Name = "Body",
		Size = UDim2.new(UDim.new(1, 0), props.height),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		-- Sinks the drag that scrolls it, which would turn the camera too.
		Active = true,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = SPACE.XS,
		ScrollBarImageColor3 = Theme.DEV_ACCENT,
		LayoutOrder = 3,
		ZIndex = Kit.useLayer(),
	}, {
		-- A hairline of room for the borders, which are drawn outside and would be cut.
		Pad = React.createElement("UIPadding", {
			PaddingTop = UDim.new(0, Theme.HAIRLINE),
			PaddingLeft = UDim.new(0, Theme.HAIRLINE),
			PaddingRight = UDim.new(0, SPACE.XS + SPACE.S),
			PaddingBottom = UDim.new(0, SPACE.S),
		}),
		Content = React.createElement(React.Fragment, nil, props.children),
	})
end

local function statusLine(status: DebugStore.CommandStatus?, isKeyboard: boolean): string
	if not status then
		return if isKeyboard then `Listo · {Config.DEBUG_TOGGLE_KEY.Name} abre/cierra` else "Listo"
	end
	local detail = if status.message and status.message ~= "" then `: {status.message}` else ""
	return `{if status.ok then "OK" else "ERR"} · {status.action}{detail}`
end

local function DevDrawer(props: { world: Instance, player: Player, activeTab: string })
	local metrics = Scaled.useLayout()
	local isKeyboard = Scaled.useInput().mode == "keyboard"
	local status = hooks.useAtom(DebugStore.lastCommandStatus)
	local box = DevLayout.drawer(metrics)

	local rows = math.ceil(#TAB_META / TAB_COLUMNS)
	local header = rows * DevLayout.hit(metrics) + (rows - 1) * DevLayout.gap(metrics)
	local others = header + 2 * Theme.HAIRLINE + Kit.textLine("LABEL", metrics) + 4 * SPACE.S

	local parts: { [string]: any } = {
		Header = React.createElement(DrawerHeader, { activeTab = props.activeTab, height = header }),
		HeadRule = React.createElement(Rule, { order = 2 }),
		-- Keyed by its tab, so that another one starts at its top.
		[`Body_{props.activeTab}`] = React.createElement(
			DrawerBody,
			{ height = UDim.new(1, -others) },
			renderTabContent(props.activeTab, props.world, props.player)
		),
		FootRule = React.createElement(Rule, { order = 4 }),
		Status = React.createElement(DevPrimitives.Line, {
			name = "Status_Line",
			text = statusLine(status, isKeyboard),
			color = if status and not status.ok then Theme.DANGER else Theme.DEV_MUTED,
			layoutOrder = 5,
		}),
	}
	return React.createElement(DevPrimitives.Panel, {
		name = "DevDrawer",
		size = UDim2.fromOffset(box.size.X, box.size.Y),
		position = UDim2.fromOffset(box.position.X, box.position.Y),
	}, parts)
end

local function DevOverlays(props: { world: Instance, player: Player, overlays: DebugStore.OverlayFlags })
	local metrics = Scaled.useLayout()
	local overlays = props.overlays
	local box = DevLayout.overlays(metrics)
	return React.createElement(Kit.Stack, {
		name = "DevOverlays",
		position = UDim2.fromOffset(box.position.X, box.position.Y),
		size = UDim2.fromOffset(box.size.X, box.size.Y),
	}, {
		Metrics = if overlays.metrics
			then React.createElement(DebugMetrics, { world = props.world, player = props.player })
			else nil,
		Recorder = if overlays.recorder then React.createElement(RecorderStrip) else nil,
		CombatLog = if overlays.combatLog
			then React.createElement(CombatLogPanel, {
				visible = DevLayout.logLines(metrics, overlays.metrics, overlays.recorder),
			})
			else nil,
	})
end

local function DevPanelApp(props: { world: Instance, player: Player }): any
	local metrics = Scaled.useLayout()
	local isOpen = hooks.useAtom(DebugStore.isOpen)
	local activeTab = hooks.useAtom(DebugStore.activeTab)
	local quickVisible = hooks.useAtom(DebugStore.quickBarVisible)
	local overlays = hooks.useAtom(DebugStore.overlays)
	local isAdminAttr = hooks.useAttribute(props.player, Attr.Player.IsAdmin)

	local allowed = Environment.isStudio() or isAdminAttr == true
	if not allowed then
		return nil
	end

	return React.createElement(Scaled.Frame, nil, {
		Launcher = React.createElement(DevLauncher, {
			isOpen = isOpen,
			quickVisible = quickVisible,
			world = props.world,
			player = props.player,
		}),
		-- A compact screen has no room for both.
		Overlays = if (overlays.metrics or overlays.recorder or overlays.combatLog)
				and not (isOpen and metrics.compact)
			then React.createElement(DevOverlays, {
				world = props.world,
				player = props.player,
				overlays = overlays,
			})
			else nil,
		Drawer = if isOpen
			then React.createElement(DevDrawer, {
				world = props.world,
				player = props.player,
				activeTab = activeTab,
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
		end, { layer = "DEV" })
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
