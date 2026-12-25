--!strict
--[[
	Isolated Hub & Co-op Party screen (`plans/gdd/ui.md`, `plans/roadmap.md HS-26`).

	The Lobby place's screen — only its client wiring starts it, so it is up for as long as the
	player is there:
	  - Left/Top panel: Squad Roster (1-4 slots), Open/Private privacy toggle, Leader Kick controls,
	    Difficulty selector (`Fácil`, `Normal`, `Difícil`, `Zona Muerta`), and bold **INICIAR RUN**
	    button (solo or leader).
	  - Containment Protocols (`ProtocolsPanel`): where the player list goes while they are open, or a tab
	    of their own in a window of one column.
	  - Blessings and Robux products (`BlessingsPanel`): in the same place, or the tab after it, while there
	    is something to buy or something bought.
	  - Right/Bottom panel: Live scrollable Hub player list (`Active = true` for input sinking) with
	    one-click **UNIRSE** (to open parties) or **INVITAR** (creates/invites to party).
	  - Top-center toast: Private party invitation banner with live countdown bar (`PARTY_INVITE_SECONDS`)
	    and **ACEPTAR** / **RECHAZAR** buttons, plus status notices.

	Root component and mount; every hook is called from `HubPartyUi` below in a fixed order, and
	child modules (`HubHeader`, `SquadPanel`, `ProtocolsPanel`, `BlessingsPanel`, `HubRosterPanel`) are hook-free (`docs/ui-architecture.md`).
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Charm = require(Packages.charm)
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local SettingsButton = require(Client.ui.SettingsButton)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local BlessingChoice = require(script.Parent.Parent.stores.BlessingChoice)
local PartyStore = require(script.Parent.Parent.stores.PartyStore)
local ProtocolChoice = require(script.Parent.Parent.stores.ProtocolChoice)

local BlessingsPanel = require(script.BlessingsPanel)
local GamepadFocus = require(script.GamepadFocus)
local HubHeader = require(script.HubHeader)
local HubRosterPanel = require(script.HubRosterPanel)
local HubState = require(script.HubState)
local ProtocolsPanel = require(script.ProtocolsPanel)
local SquadPanel = require(script.SquadPanel)

local localPlayer = Players.LocalPlayer
local Gothic = ui.Gothic

-- One column, and the three columns that the protocols need to be seen whole in a short window.
local NARROW_WIDTH = 580
local COMPACT_WIDTH = 780
-- What the thumbstick takes from each side, in design units.
local THUMB_CLEARANCE = 2 * Config.THUMBSTICK_RADIUS + Config.TOUCH_MARGIN + 4

local PANE_GAP = 12
local TAB_GAP = 8
local TABS_TOP = 46
-- What the longest tab takes with its count. Narrower ones go without it.
local COUNTED_TAB_WIDTH = 130

type PartyTab = "squad" | "protocols" | "blessings" | "roster"

type Tab = { id: PartyTab, label: string, count: string }

type Props = {
	onLaunchFeedback: (() -> ())?,
	onOpenControls: (() -> ())?,
	onDismissMenu: (() -> ())?,
	-- Whether the settings window is open over the menu.
	isCovered: (() -> boolean)?,
}

type RootProps = Props & { world: Instance }

type PartyTabsBarProps = {
	width: number,
	height: number,
	activeTab: PartyTab,
	activeRef: any,
	protocols: ProtocolChoice.View,
	squadCount: number,
	rosterCount: number,
	hasBlessings: boolean,
	onSelect: (PartyTab) -> (),
}

local function PartyTabsBar(props: PartyTabsBarProps)
	local labelSize = Scaled.useLabelSize()
	local tabs: { Tab } = {
		{ id = "squad", label = Text.t("hub.tab.squad"), count = `({props.squadCount}/{Config.PARTY_MAX_PLAYERS})` },
		{
			id = "protocols",
			label = Text.t("hub.tab.protocols"),
			count = if props.protocols.count > 0 then props.protocols.bonus else "",
		},
		{ id = "roster", label = Text.t("hub.tab.roster"), count = `({props.rosterCount}/{Config.HUB_MAX_PLAYERS})` },
	}
	if props.hasBlessings then
		local blessings: Tab = { id = "blessings", label = Text.t("hub.tab.blessings"), count = "" }
		table.insert(tabs, 3, blessings)
	end
	local hasCounts = (props.width - TAB_GAP * (#tabs - 1)) / #tabs >= COUNTED_TAB_WIDTH
	local children: { [string]: any } = {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, TAB_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, tab in ipairs(tabs) do
		local active = props.activeTab == tab.id
		children[`Tab_{tab.id}`] = React.createElement("TextButton", {
			Name = `HubPartyTab_{tab.id}`,
			LayoutOrder = idx,
			ref = if active then props.activeRef else nil,
			Size = UDim2.new(1 / #tabs, -TAB_GAP * (#tabs - 1) / #tabs, 1, 0),
			BackgroundColor3 = if active then ui.BRONZE_DARK else ui.OBSIDIAN,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = ui.MONO_FONT,
			TextSize = labelSize,
			TextColor3 = if active then ui.GOLD_OLD else ui.TEXT,
			Text = if hasCounts and tab.count ~= "" then `{tab.label} {tab.count}` else tab.label,
			ZIndex = 6,
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				props.onSelect(tab.id)
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Edge = React.createElement(ui.Outline, {
				color = if active then ui.GOLD_OLD else ui.BRONZE,
				thickness = 1.4,
			}),
		})
	end
	return React.createElement("Frame", {
		Name = "HubPartyTabs",
		Position = UDim2.fromOffset(0, TABS_TOP),
		Size = UDim2.new(1, 0, 0, props.height),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, children)
end

type HubPartyWindowProps = {
	compact: boolean,
	touch: boolean,
	twoColumn: boolean,
	panelW: number,
	panelH: number,
	centerY: number,
	activeTab: PartyTab,
	onSelectTab: (PartyTab) -> (),
	roster: { HubState.PlayerSnapshot },
	view: HubState.HubViewState,
	protocols: ProtocolChoice.View,
	week: number?,
	blessings: BlessingChoice.View,
	focus: GamepadFocus.Refs,
	hoveredKey: string?,
	onHover: (string?) -> (),
	onLaunchFeedback: (() -> ())?,
	onClose: () -> (),
}

local function HubPartyHeader(props: { compact: boolean, touch: boolean, onClose: () -> () })
	return React.createElement("Frame", {
		Name = "HubPartyHeader",
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Title = React.createElement("TextLabel", {
			Size = UDim2.new(1, -62, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = if props.compact then 16 else 20,
			TextColor3 = ui.GOLD_OLD,
			TextStrokeColor3 = ui.INK,
			TextStrokeTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = Text.t("hub.panel"),
			ZIndex = 6,
		}),
		CloseButton = React.createElement("TextButton", {
			Name = "HubCloseMenuButton",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = if props.touch then UDim2.fromOffset(52, 40) else UDim2.fromOffset(36, 32),
			BackgroundColor3 = ui.BLOOD,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = ui.MONO_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			Text = "X",
			ZIndex = 8,
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				props.onClose()
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.4 }),
			Prompt = React.createElement(ui.InputGlyph, {
				action = "back",
				isGamepadOnly = true,
				size = 16,
				anchorPoint = Vector2.new(1, 1),
				position = UDim2.new(1, 4, 1, 4),
				zIndex = 9,
			}),
		}),
	})
end

-- The squad and, beside it or on tabs of their own, the player list, the protocols and the blessings.
local function windowPanes(props: HubPartyWindowProps, innerW: number): { [string]: any }
	local leftW = if props.twoColumn then math.floor((innerW - PANE_GAP) * 0.58) else innerW
	local rightW = if props.twoColumn then innerW - PANE_GAP - leftW else innerW
	local panes: { [string]: any } = {}
	if props.twoColumn then
		panes.Layout = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, PANE_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
	end
	-- What opens a panel over the player list, and closes it if it is the open one. A window of one column
	-- has tabs instead.
	local function toggle(tab: PartyTab): (() -> ())?
		if not props.twoColumn then
			return nil
		end
		return function()
			SoundPlayer.play("uiClick")
			props.onSelectTab(if props.activeTab == tab then "squad" else tab)
		end
	end
	if props.twoColumn or props.activeTab == "squad" then
		panes.Squad = React.createElement(SquadPanel, {
			width = leftW,
			compact = props.compact,
			touch = props.touch,
			localUserId = localPlayer.UserId,
			view = props.view,
			protocols = props.protocols,
			launchRef = props.focus.launch,
			hoveredKey = props.hoveredKey,
			onHover = props.onHover,
			onProtocols = toggle("protocols"),
			blessings = props.blessings.summary,
			onBlessings = if props.blessings.isVisible then toggle("blessings") else nil,
			onLaunchFeedback = props.onLaunchFeedback,
		})
	end
	if props.activeTab == "protocols" then
		panes.Protocols = React.createElement(ProtocolsPanel, {
			layoutOrder = 2,
			width = rightW,
			compact = props.compact,
			touch = props.touch,
			view = props.protocols,
			week = props.week,
			hoveredKey = props.hoveredKey,
			onHover = props.onHover,
			onBack = toggle("protocols"),
		})
	elseif props.activeTab == "blessings" then
		panes.Blessings = React.createElement(BlessingsPanel, {
			layoutOrder = 2,
			width = rightW,
			compact = props.compact,
			touch = props.touch,
			view = props.blessings,
			hoveredKey = props.hoveredKey,
			onHover = props.onHover,
			onBack = toggle("blessings"),
		})
	elseif props.twoColumn or props.activeTab == "roster" then
		panes.Players = React.createElement(HubRosterPanel, {
			width = rightW,
			compact = props.compact,
			roster = props.roster,
			localUserId = localPlayer.UserId,
			view = props.view,
		})
	end
	return panes
end

local function HubPartyWindow(props: HubPartyWindowProps)
	local padX = if props.compact then 12 else 16
	local padTop = if props.compact then 14 else 16
	local padBottom = if props.compact then 12 else 14
	local innerW = props.panelW - 2 * padX
	local tabsH = if props.touch then ui.BUTTON_HEIGHT else 32
	local bodyTop = if props.twoColumn then TABS_TOP else TABS_TOP + tabsH + 6

	return React.createElement("Frame", {
		Name = "HubPartyPanel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, props.centerY),
		Size = UDim2.fromOffset(props.panelW, props.panelH),
		BackgroundTransparency = 1,
		Active = true,
		ZIndex = 3,
	}, {
		Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.BRONZE, zIndex = 1 }),
		OuterIron = React.createElement(ui.Outline, { color = ui.IRON_LIGHT, thickness = 2.2, transparency = 0.2 }),
		Corners = React.createElement(Gothic.CornerSpikes, {
			size = 10,
			spiky = true,
			wingedTop = true,
			zIndex = 10,
		}),
		Crest = React.createElement(Gothic.SkullCrest, {
			scale = if props.compact then 0.8 else 0.95,
			accentColor = ui.GOLD_OLD,
			eyeColor = ui.EMBER_CORE,
			zIndex = 11,
		}),
		Content = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 3,
		}, {
			Pad = React.createElement(ui.Pad, {
				top = padTop,
				bottom = padBottom,
				left = padX,
				right = padX,
			}),
			Header = React.createElement(HubPartyHeader, {
				compact = props.compact,
				touch = props.touch,
				onClose = props.onClose,
			}),
			Divider = React.createElement("Frame", {
				Position = UDim2.fromOffset(0, 38),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = ui.BRONZE,
				BackgroundTransparency = 0.4,
				BorderSizePixel = 0,
				ZIndex = 5,
			}),
			Tabs = if not props.twoColumn
				then React.createElement(PartyTabsBar, {
					width = innerW,
					height = tabsH,
					activeTab = props.activeTab,
					activeRef = props.focus.tab,
					protocols = props.protocols,
					squadCount = #props.view.squadMembers,
					rosterCount = #props.roster,
					hasBlessings = props.blessings.isVisible,
					onSelect = props.onSelectTab,
				})
				else nil,
			Body = React.createElement("Frame", {
				Name = "HubBody",
				Position = UDim2.fromOffset(0, bodyTop),
				Size = UDim2.new(1, 0, 1, -bodyTop),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ZIndex = 4,
			}, windowPanes(props, innerW)),
		}),
	})
end

local function HubPartyUi(props: RootProps): any
	local metrics = Scaled.useLayout()
	local roster = HubState.useHubRoster()
	local invites = hooks.useAtom(PartyStore.invites)
	local notice = hooks.useAtom(PartyStore.notice)
	local launching = hooks.useAtom(PartyStore.launching)
	local menuOpen = hooks.useAtom(PartyStore.menuOpen)
	local clockNow = HubState.useHubClock()
	local hoveredKey, setHoveredKey = React.useState("")
	local activeTab, setActiveTab = React.useState("squad" :: PartyTab)
	local protocols = HubState.useProtocols(props.world)

	local function closeMenu()
		if props.onDismissMenu then
			props.onDismissMenu()
		else
			PartyStore.setMenuOpen(false)
		end
	end
	local focus = GamepadFocus.use(menuOpen, closeMenu, props.isCovered)

	React.useEffect(function(): (() -> ())?
		setHoveredKey("")
		if not launching then
			return nil
		end
		local active = true
		task.delay(8, function()
			if active and PartyStore.launching() and localPlayer:GetAttribute(Attr.Player.PartyLocked) ~= true then
				PartyStore.setLaunching(false)
			end
		end)
		return function()
			active = false
		end
	end, { launching })

	React.useEffect(function()
		if menuOpen then
			setActiveTab("squad")
		end
	end, { menuOpen })

	local view = HubState.resolveViewState(roster, localPlayer.UserId, launching)
	local blessings = HubState.useBlessings(view)
	-- The blessings can go away while they are open: the boost ends, or the shop closes.
	local shownTab: PartyTab = if activeTab == "blessings" and not blessings.isVisible
		then "squad"
		else activeTab :: PartyTab
	local compact = metrics.compact
	local topOffset = ui.MARGIN + Layout.inset()
	local availableW = metrics.room.X - 2 * ui.MARGIN
	local twoColumn = not compact and availableW >= 780
	local inviteH = if metrics.touch then 100 else 88
	local headerClear = (if compact then 48 else 64) + (if #invites > 0 then inviteH + 6 else 0)
	local areaTop = topOffset + headerClear
	-- A short screen has no height to spare under the window.
	local areaH = math.max(metrics.room.Y - areaTop - (if compact then 8 else ui.MARGIN), 260)
	local betweenThumbs = metrics.room.X - 2 * THUMB_CLEARANCE
	local panelW =
		math.min(availableW, if twoColumn then 940 else math.max(NARROW_WIDTH, math.min(COMPACT_WIDTH, betweenThumbs)))
	local panelH = math.min(areaH, if twoColumn then 530 else 440)
	local centerY: number = areaTop + math.floor(areaH * 0.5)

	local function onSelectTab(tab: PartyTab)
		setActiveTab(tab)
	end

	local function onHover(key: string?)
		setHoveredKey(key or "")
	end

	return React.createElement(Scaled.Frame, nil, {
		-- Subtle dark top header banner leaving the 3D Hub visible behind the open panel.
		TopBanner = React.createElement(HubHeader, {
			topOffset = topOffset,
			compact = compact,
			availableWidth = availableW,
			scale = metrics.scale,
			invites = invites,
			inviteHeight = inviteH,
			notice = notice,
			clockNow = clockNow,
		}),
		-- The callback comes from the wiring, so this feature never requires `controls` by path.
		Settings = if props.onOpenControls
			then React.createElement(SettingsButton.Button, {
				size = SettingsButton.size(metrics.touch),
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.new(1, -ui.MARGIN, 0, topOffset),
				onActivated = props.onOpenControls,
			})
			else nil,
		Window = if menuOpen
			then React.createElement(HubPartyWindow, {
				compact = compact,
				touch = metrics.touch,
				twoColumn = twoColumn,
				panelW = panelW,
				panelH = panelH,
				centerY = centerY,
				activeTab = shownTab,
				onSelectTab = onSelectTab,
				roster = roster,
				view = view,
				protocols = HubState.protocolsView(protocols, view),
				week = protocols.week,
				blessings = blessings,
				focus = focus,
				hoveredKey = if hoveredKey ~= "" then hoveredKey else nil,
				onHover = onHover,
				onLaunchFeedback = props.onLaunchFeedback,
				onClose = closeMenu,
			})
			else nil,
	})
end

local screen = {}

function screen.start(deps: Props?)
	-- It carries the week of the trial, and waiting for it keeps the panels from mounting over a void.
	local world = workspace:WaitForChild("World")
	-- The AGENTES tab is this place's player list. Roblox's own sits over the settings button
	-- and over the close button of every window here, and takes their clicks.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	local onLaunchFeedback = if deps then deps.onLaunchFeedback else nil
	local onOpenControls = if deps then deps.onOpenControls else nil
	local onDismissMenu = if deps then deps.onDismissMenu else nil
	local isCovered = if deps then deps.isCovered else nil

	Remotes.PartyEvent.OnClientEvent:Connect(function(kind: string, payload: any)
		local t = workspace:GetServerTimeNow()
		if kind == "invite" and type(payload) == "table" and type(payload.partyId) == "string" then
			SoundPlayer.play("uiInvite")
			PartyStore.addInvite({
				partyId = payload.partyId,
				fromUserId = payload.fromUserId or 0,
				fromName = tostring(payload.fromName or Text.t("hub.invite.someone")),
				expiresAt = if type(payload.expiresAt) == "number"
					then payload.expiresAt
					else t + Config.PARTY_INVITE_SECONDS,
			})
		elseif kind == "inviteCleared" and type(payload) == "table" and type(payload.partyId) == "string" then
			PartyStore.removeInvite(payload.partyId)
		elseif kind == "notice" and type(payload) == "table" and type(payload.text) == "table" then
			local tone: "info" | "warn" | "error" = if payload.tone == "error"
				then "error"
				elseif payload.tone == "warn" then "warn"
				else "info"
			PartyStore.showNotice(tone, Text.render(payload.text), t)
		elseif kind == "launchFailed" then
			PartyStore.setLaunching(false)
			local msg = if type(payload) == "table" and type(payload.text) == "table"
				then Text.render(payload.text)
				else Text.t("party.launch.failed")
			PartyStore.showNotice("error", msg, t, 6)
		end
	end)

	ContextActionService:BindActionAtPriority(
		"HubStartRunConfirm",
		function(_, inputState: Enum.UserInputState, inputObject: InputObject)
			if not PartyStore.menuOpen() or (isCovered and isCovered()) then
				return Enum.ContextActionResult.Pass
			end
			if inputObject.KeyCode == Enum.KeyCode.ButtonA and GuiService.SelectedObject ~= nil then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin and not PartyStore.launching() then
				local role = localPlayer:GetAttribute(Attr.Player.PartyRole)
				local pid = localPlayer:GetAttribute(Attr.Player.PartyId)
				if
					(pid == nil or pid == "" or role == "leader")
					and localPlayer:GetAttribute(Attr.Player.PartyLocked) ~= true
				then
					PartyStore.setLaunching(true)
					SoundPlayer.play("uiClick")
					if onLaunchFeedback then
						onLaunchFeedback()
					end
					Remotes.StartRun:FireServer()
				end
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value + 55,
		Enum.KeyCode.Return,
		Enum.KeyCode.ButtonA
	)

	local mounted = UI.mount("HubPartyUi", function()
		return React.createElement(HubPartyUi, {
			world = world,
			onLaunchFeedback = onLaunchFeedback,
			onOpenControls = onOpenControls,
			onDismissMenu = onDismissMenu,
			isCovered = isCovered,
		})
	end, { displayOrder = 48 })
	-- However it closes, and before React takes the focused button away.
	Charm.subscribe(PartyStore.menuOpen, function(isOpen: boolean)
		local focused = GuiService.SelectedObject
		if not isOpen and focused and focused:IsDescendantOf(mounted.gui) then
			GuiService.SelectedObject = nil
		end
	end)
	return mounted
end

return screen
