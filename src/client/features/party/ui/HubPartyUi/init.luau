--!strict
--[[
	The party window, opened from the Lobby's elevator, and the Lobby's header (`plans/gdd/ui.md`). Built
	from ui-mockups/design/hub-party.html and hub-header.html with the `ui/kit` components
	(docs/ui-design-system.md, "Designing a screen"). Three ScreenGuis, because they are on three layers:
	the header is a banner under every station, the window is a station, and the toasts are over them all.

	`PartyWindow` holds the hooks of the window and is mounted only while it is open. What each tab draws
	is its panel, and what its buttons do is `Footer`. See docs/hub-and-party.md.
]]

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
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local BlessingChoice = require(script.Parent.Parent.stores.BlessingChoice)
local PartyClock = require(script.Parent.Parent.PartyClock)
local PartyMenu = require(script.Parent.Parent.stores.PartyMenu)
local PartyStore = require(script.Parent.Parent.stores.PartyStore)
local ProtocolChoice = require(script.Parent.Parent.stores.ProtocolChoice)

local BlessingsPanel = require(script.BlessingsPanel)
local Confirm = require(script.Confirm)
local Footer = require(script.Footer)
local HubHeader = require(script.HubHeader)
local HubRosterPanel = require(script.HubRosterPanel)
local HubState = require(script.HubState)
local Layout = require(script.Layout)
local News = require(script.News)
local ProtocolsPanel = require(script.ProtocolsPanel)
local SquadPanel = require(script.SquadPanel)

local Theme = Kit.Theme
local localPlayer = Players.LocalPlayer
local selectionChanged = GuiService:GetPropertyChangedSignal("SelectedObject")

-- With a mouse. The larger buttons of touch take all a window may have.
local WINDOW_HEIGHT = 560
-- A launch the server has said nothing about.
local LAUNCH_SECONDS = 8

type Props = {
	onLaunchFeedback: (() -> ())?,
	onOpenControls: (() -> ())?,
	onDismissMenu: (() -> ())?,
	-- Whether the settings window is open over the menu.
	isCovered: (() -> boolean)?,
	-- Whether this window or another station is open: an atom, or a function that reads some.
	isStationOpen: (() -> boolean)?,
}

type WindowProps = Kit.ScreenProps & { world: Instance, onLaunchFeedback: (() -> ())? }

local function findPlayer(list: { HubState.PlayerSnapshot }, userId: number?): HubState.PlayerSnapshot?
	for _, entry in list do
		if entry.userId == userId then
			return entry
		end
	end
	return nil
end

local function findProduct(rows: { BlessingChoice.Row }, id: string?): BlessingChoice.Row?
	for _, row in rows do
		if row.id == id then
			return row
		end
	end
	return nil
end

-- The selected teammate, while the leader can still do something with them.
local function kickableOf(view: HubState.HubViewState, userId: number?): HubState.PlayerSnapshot?
	if not view.inParty or not view.isLeader or view.isLocked or userId == localPlayer.UserId then
		return nil
	end
	return findPlayer(view.squadMembers, userId)
end

-- The blessings have a tab only while there is something in them. On a phone held upright a tab has room
-- for its name alone, and for a short one.
local function tabsOf(
	view: HubState.HubViewState,
	rosterCount: number,
	protocols: ProtocolChoice.View,
	hasBlessings: boolean,
	isNarrow: boolean
): { Kit.Tab }
	if isNarrow then
		local names: { Kit.Tab } = {
			{ id = "squad", label = Text.t("hub.tab.squad") },
			{ id = "roster", label = Text.t("hub.tab.roster") },
			{ id = "protocols", label = Text.t("hub.tab.protocols.short") },
		}
		if hasBlessings then
			table.insert(names, { id = "blessings", label = Text.t("hub.tab.blessings.short") })
		end
		return names
	end
	local protocolsLabel = Text.t("hub.tab.protocols")
	local tabs: { Kit.Tab } = {
		{ id = "squad", label = `{Text.t("hub.tab.squad")} {#view.squadMembers}/{Config.PARTY_MAX_PLAYERS}` },
		{ id = "roster", label = `{Text.t("hub.tab.roster")} {rosterCount}` },
		{
			id = "protocols",
			label = if protocols.count > 0 then `{protocolsLabel} {protocols.bonus}` else protocolsLabel,
		},
	}
	if hasBlessings then
		table.insert(tabs, { id = "blessings", label = Text.t("hub.tab.blessings") })
	end
	return tabs
end

-- The button the gamepad's focus goes to. It starts on the launch, and only the first time: after that it
-- is moved because what had it went away, and the next press must not start a run. Then it is the open
-- tab's, and so it is where a tab has no list to give it to.
local function useFocus(focusRef: any, tab: string, hasOwn: boolean, canLaunch: boolean): (any, any)
	local hasStarted, setStarted = React.useState(false)
	local buttons = React.useRef({} :: { [string]: GuiButton })
	local onOptionRef = React.useCallback(function(id: string, button: GuiButton?)
		(buttons.current :: any)[id] = button
	end, {})
	hooks.useSignal(selectionChanged, function()
		if GuiService.SelectedObject then
			setStarted(true)
		end
	end)
	local isOnLaunch = not hasOwn and not hasStarted and canLaunch
	React.useLayoutEffect(function()
		local button = (buttons.current :: any)[tab]
		if not hasOwn and not isOnLaunch and focusRef.current ~= button then
			focusRef.current = button
		end
	end)
	return if isOnLaunch then focusRef else nil, onOptionRef
end

local function PartyWindow(props: WindowProps): any
	local metrics = Scaled.useLayout()
	local roster = HubState.useHubRoster()
	local invite = hooks.useAtom(PartyStore.invites)[1]
	local notice = hooks.useAtom(PartyStore.notice)
	local launching = hooks.useAtom(PartyStore.launching)
	local selectedTab = hooks.useAtom(PartyMenu.tab)
	local memberId = hooks.useAtom(PartyMenu.member)
	local agentId = hooks.useAtom(PartyMenu.agent)
	local productId = hooks.useAtom(PartyMenu.product)
	local question = hooks.useAtom(PartyMenu.question)
	local protocolState = HubState.useProtocols(props.world)
	local view = HubState.resolveViewState(roster, localPlayer.UserId, launching)
	local blessings = HubState.useBlessings(view)

	local protocols = HubState.protocolsView(protocolState, view)
	-- The blessings can go away while they are open: the boost ends, or the shop closes.
	local tab: string = selectedTab
	if tab == "blessings" and not blessings.isVisible then
		tab = "squad"
	end
	local kickable = kickableOf(view, memberId)
	local agent = if agentId == localPlayer.UserId then nil else findPlayer(roster, agentId)
	local product = findProduct(blessings.rows, productId)
	local asked = Confirm.of(question, kickable, agent, view)
	local isCovered = props.isCovered or asked ~= nil
	local isCompact = metrics.compact
	local isStep = isCompact and tab == "blessings" and product ~= nil
	local isList = tab == "blessings" or (tab == "roster" and #roster > 1)
	local launchRef, onOptionRef = useFocus(props.focusRef, tab, isList, view.isLeader and not view.isLocked)
	React.useEffect(function()
		PartyMenu.forget({
			question = if asked then nil else question,
			member = if kickable then nil else memberId,
			agent = if agent then nil else agentId,
			product = if product then nil else productId,
			tab = if tab == selectedTab then nil else selectedTab,
		})
	end)

	local function leave()
		PartyMenu.ask("leave", view.myPartyId)
	end
	local function launch()
		if PartyStore.launching() then
			return
		end
		if props.onLaunchFeedback then
			props.onLaunchFeedback()
		end
		PartyStore.setLaunching(true)
		Remotes.StartRun:FireServer()
	end

	local footer, beside = Footer.of({
		tab = tab,
		view = view,
		kickable = kickable,
		agent = agent,
		hasAgents = #roster > 1,
		product = product,
		notice = if notice and News.fitsFooter(notice) then notice else nil,
		isCompact = isCompact,
		launchRef = launchRef,
		onLaunch = launch,
		onLeave = leave,
	})
	local inviteRow = if invite then React.createElement(News.Invite, { invite = invite, layoutOrder = -1 }) else nil
	-- A compact sheet has no room to give it: it scrolls with the tab.
	local top = if isCompact then inviteRow else nil

	local panel: any
	if tab == "roster" then
		panel = React.createElement(HubRosterPanel.Panel, {
			roster = roster,
			localUserId = localPlayer.UserId,
			view = view,
			selected = agent,
			focusRef = props.focusRef,
			top = top,
			beside = beside,
		})
	elseif tab == "protocols" then
		panel = React.createElement(ProtocolsPanel, { view = protocols, week = protocolState.week, top = top })
	elseif tab == "blessings" then
		panel = React.createElement(BlessingsPanel, {
			view = blessings,
			selected = product,
			focusRef = if isStep then nil else props.focusRef,
			top = top,
			beside = beside,
		})
	else
		panel = React.createElement(SquadPanel.Panel, {
			view = view,
			localUserId = localPlayer.UserId,
			kickable = kickable,
			protocols = protocols,
			blessings = blessings.summary,
			onLeave = leave,
			top = top,
			beside = beside,
		})
	end

	return React.createElement(Scaled.Frame, nil, {
		Window = React.createElement(Kit.Window, {
			name = "HubPartyPanel",
			title = Text.t("hub.panel"),
			height = if metrics.touch then nil else WINDOW_HEIGHT,
			onClose = props.onClose,
			onBack = if isStep then PartyMenu.deselectProduct else nil,
			isCovered = isCovered,
			focusRef = props.focusRef,
			tabs = if isStep
				then nil
				else React.createElement(Kit.Tabs, {
					name = "HubParty",
					tabs = tabsOf(view, #roster, protocols, blessings.isVisible, Layout.isPortrait(metrics)),
					selected = tab,
					onSelect = PartyMenu.selectTab,
					isActive = not isCovered,
					onOptionRef = onOptionRef,
				}),
			footer = footer,
		}, {
			-- The tab takes what the news leaves.
			Column = React.createElement(Kit.Stack, { name = "Column", size = UDim2.fromScale(1, 1) }, {
				Invite = if isCompact then nil else inviteRow,
				Notice = if notice and not News.fitsFooter(notice)
					then React.createElement(News.Notice, { notice = notice, layoutOrder = 1 })
					else nil,
				Tab = React.createElement("Frame", {
					Name = "Tab",
					Size = UDim2.fromScale(1, 0),
					BackgroundTransparency = 1,
					LayoutOrder = 2,
				}, {
					Flex = React.createElement("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }),
					Panel = panel,
				}),
			}),
		}),
		Confirm = if asked
			then React.createElement(Confirm.Modal, { asked = asked, isCovered = props.isCovered })
			else nil,
	})
end

local function onPartyEvent(kind: string, payload: any)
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
		-- Before it is drawn, so it never says there is no time left.
		PartyStore.tick(t)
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
end

-- Outside the window, which the player can close by walking away from the elevator meanwhile.
local function watchLaunch()
	local latest = 0
	Charm.subscribe(PartyStore.launching, function(isLaunching: boolean)
		latest += 1
		local this = latest
		if not isLaunching then
			return
		end
		task.delay(LAUNCH_SECONDS, function()
			if this == latest and localPlayer:GetAttribute(Attr.Player.PartyLocked) ~= true then
				PartyStore.setLaunching(false)
			end
		end)
	end)
end

local function close()
	PartyStore.setMenuOpen(false)
end

local screen = {}

function screen.start(deps: Props?)
	-- It carries the week of the trial, and waiting for it keeps the window from mounting over a void.
	local world = workspace:WaitForChild("World")
	local props: Props = deps or {}
	-- The AGENTES tab is this place's player list. Roblox's own sits over the settings button
	-- and over the close button of every window here, and takes their clicks.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

	Remotes.PartyEvent.OnClientEvent:Connect(onPartyEvent)
	PartyClock.start()
	watchLaunch()
	Charm.subscribe(PartyStore.menuOpen, function(isOpen: boolean)
		if not isOpen then
			PartyMenu.reset()
			-- Nobody is left to time out a choice that was never answered.
			ProtocolChoice.giveUp(ProtocolChoice.waiting())
		end
	end)

	local isStationOpen = props.isStationOpen or PartyStore.menuOpen
	UI.mount("HubHeaderUi", function()
		return React.createElement(
			HubHeader.Header,
			{ isStationOpen = isStationOpen, onOpenControls = props.onOpenControls }
		)
	end, { layer = "BANNER" })
	UI.mount("HubNewsUi", function()
		return React.createElement(HubHeader.News, { isStationOpen = isStationOpen })
	end, { layer = "NEWS" })
	local windowProps = { world = world, onLaunchFeedback = props.onLaunchFeedback }
	return UI.mount("HubPartyUi", function()
		return React.createElement(Kit.Station, {
			name = "HubParty",
			open = PartyStore.menuOpen,
			onClose = props.onDismissMenu or close,
			isCovered = props.isCovered,
			screen = PartyWindow,
			screenProps = windowProps,
		})
	end, { layer = "STATION" })
end

return screen
