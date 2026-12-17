--!strict
--[[
	Isolated Hub & Co-op Party screen (`plans/gdd/ui.md`, `plans/roadmap.md HS-26`).

	The Lobby place's screen — only its client wiring starts it, so it is up for as long as the
	player is there:
	  - Left/Top panel: Squad Roster (1-4 slots), Open/Private privacy toggle, Leader Kick controls,
	    Difficulty selector (`Fácil`, `Normal`, `Difícil`, `Zona Muerta`), and bold **INICIAR RUN**
	    button (solo or leader).
	  - Right/Bottom panel: Live scrollable Hub player list (`Active = true` for input sinking) with
	    one-click **UNIRSE** (to open parties) or **INVITAR** (creates/invites to party).
	  - Top-center toast: Private party invitation banner with live countdown bar (`PARTY_INVITE_SECONDS`)
	    and **ACEPTAR** / **RECHAZAR** buttons, plus status notices.

	Root component and mount; every hook is called from `HubPartyUi` below in a fixed order, and
	child modules (`HubHeader`, `SquadPanel`, `HubRosterPanel`) are hook-free (`docs/ui-architecture.md`).
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local PartyStore = require(script.Parent.Parent.stores.PartyStore)

local HubHeader = require(script.HubHeader)
local HubRosterPanel = require(script.HubRosterPanel)
local HubState = require(script.HubState)
local SquadPanel = require(script.SquadPanel)

local localPlayer = Players.LocalPlayer

type Props = {
	onLaunchFeedback: (() -> ())?,
	onOpenControls: (() -> ())?,
	onDismissMenu: (() -> ())?,
}

local function HubPartyUi(props: Props): any
	local metrics = Scaled.useLayout()
	local roster = HubState.useHubRoster()
	local invites = hooks.useAtom(PartyStore.invites)
	local notice = hooks.useAtom(PartyStore.notice)
	local launching = hooks.useAtom(PartyStore.launching)
	local menuOpen = hooks.useAtom(PartyStore.menuOpen)
	local clockNow = HubState.useHubClock()
	local hoveredKey, setHoveredKey = React.useState("")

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

	local view = HubState.resolveViewState(roster, localPlayer.UserId, launching)
	local compact = metrics.compact
	local topOffset = ui.MARGIN + Layout.inset()
	local availableW = metrics.room.X - 2 * ui.MARGIN
	-- Landscape phones have >= 900 design units of room at UI_MIN_SCALE, so side-by-side panels
	-- keep both Squad + Start Run and Hub Roster visible without vertical scrolling or clipping.
	local twoColumn = availableW >= 780
	local leftW = if twoColumn then math.min(math.floor(availableW * 0.56), 540) else math.min(availableW, 560)
	local rightW = if twoColumn then math.min(availableW - leftW - 6, 380) else leftW
	local headerClear = (if compact then 52 else 72) + (if #invites > 0 then 64 else 0)
	local bodySize = UDim2.new(1, -2 * ui.MARGIN, 1, -(topOffset + headerClear + ui.MARGIN))

	local function onHover(key: string?)
		setHoveredKey(key or "")
	end

	local function closeMenu()
		if props.onDismissMenu then
			props.onDismissMenu()
		else
			PartyStore.setMenuOpen(false)
		end
	end

	local bodyChildren = {
		Layout = React.createElement("UIListLayout", {
			FillDirection = if twoColumn then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = if twoColumn then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
			Padding = UDim.new(0, if twoColumn then 4 else 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Squad = React.createElement(SquadPanel, {
			width = leftW,
			compact = compact,
			localUserId = localPlayer.UserId,
			view = view,
			hoveredKey = if hoveredKey ~= "" then hoveredKey else nil,
			onHover = onHover,
			onLaunchFeedback = props.onLaunchFeedback,
		}),
		Players = React.createElement(HubRosterPanel, {
			width = rightW,
			twoColumn = twoColumn,
			compact = compact,
			roster = roster,
			localUserId = localPlayer.UserId,
			view = view,
			onClose = if twoColumn then closeMenu else nil,
		}),
	}

	return React.createElement(Scaled.Frame, nil, {
		-- Subtle dark top header banner leaving the 3D Hub visible behind the side/bottom cards.
		TopBanner = React.createElement(HubHeader, {
			topOffset = topOffset,
			compact = compact,
			availableWidth = availableW,
			invites = invites,
			notice = notice,
			clockNow = clockNow,
		}),
		-- Compact X button in the top-right corner of the menu on single-column layouts.
		CloseMenuButton = if menuOpen and not twoColumn
			then React.createElement("TextButton", {
				Name = "HubCloseMenuButton",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(0.5, math.floor(leftW * 0.5) - 10, 0, topOffset + headerClear + 10),
				Size = UDim2.fromOffset(24, 24),
				BackgroundColor3 = ui.BLOOD,
				BackgroundTransparency = 0.08,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				Text = "X",
				ZIndex = 10,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					closeMenu()
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			})
			else nil,
		-- Desktop-only shortcut to the shared Controls overlay; the callback is injected by the
		-- bootstrap so this feature never requires `controls` by path.
		ControlsButton = if not metrics.touch and props.onOpenControls
			then React.createElement("TextButton", {
				Name = "HubControlsButton",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -ui.MARGIN, 0, topOffset),
				Size = UDim2.fromOffset(if compact then 104 else 128, if compact then 26 else 30),
				BackgroundColor3 = ui.OBSIDIAN,
				BackgroundTransparency = 0.08,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.MONO_FONT,
				TextSize = if compact then 10 else 11,
				TextColor3 = ui.GOLD_OLD,
				Text = "CONTROLES [T]",
				[React.Event.Activated] = props.onOpenControls,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			})
			else nil,
		Body = if not menuOpen
			then nil
			elseif twoColumn then React.createElement("Frame", {
				Name = "HubBody",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, topOffset + headerClear),
				Size = bodySize,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
			}, bodyChildren)
			else React.createElement("ScrollingFrame", {
				Name = "HubBody",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -ui.MARGIN),
				Size = bodySize,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Active = true,
				ScrollBarThickness = 4,
				CanvasSize = UDim2.fromScale(0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
			}, bodyChildren),
	})
end

local screen = {}

function screen.start(deps: Props?)
	-- Nothing here reads the room; waiting for it keeps the panels from mounting over a void.
	workspace:WaitForChild("World")
	local onLaunchFeedback = if deps then deps.onLaunchFeedback else nil
	local onOpenControls = if deps then deps.onOpenControls else nil
	local onDismissMenu = if deps then deps.onDismissMenu else nil

	Remotes.PartyEvent.OnClientEvent:Connect(function(kind: string, payload: any)
		local t = workspace:GetServerTimeNow()
		if kind == "invite" and type(payload) == "table" and type(payload.partyId) == "string" then
			SoundPlayer.play("uiInvite")
			PartyStore.addInvite({
				partyId = payload.partyId,
				fromUserId = payload.fromUserId or 0,
				fromName = tostring(payload.fromName or "Agente"),
				expiresAt = if type(payload.expiresAt) == "number"
					then payload.expiresAt
					else t + Config.PARTY_INVITE_SECONDS,
			})
		elseif kind == "inviteCleared" and type(payload) == "table" and type(payload.partyId) == "string" then
			PartyStore.removeInvite(payload.partyId)
		elseif kind == "notice" and type(payload) == "table" and type(payload.text) == "string" then
			local tone: "info" | "warn" | "error" = if payload.tone == "error"
				then "error"
				elseif payload.tone == "warn" then "warn"
				else "info"
			PartyStore.showNotice(tone, payload.text, t)
		elseif kind == "launchFailed" then
			PartyStore.setLaunching(false)
			local msg = if type(payload) == "table" and type(payload.text) == "string"
				then payload.text
				else "No se pudo iniciar la run."
			PartyStore.showNotice("error", msg, t, 6)
		end
	end)

	ContextActionService:BindActionAtPriority(
		"HubStartRunConfirm",
		function(_, inputState: Enum.UserInputState, inputObject: InputObject)
			if not PartyStore.menuOpen() then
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

	return UI.mount("HubPartyUi", function()
		return React.createElement(HubPartyUi, {
			onLaunchFeedback = onLaunchFeedback,
			onOpenControls = onOpenControls,
			onDismissMenu = onDismissMenu,
		})
	end, { displayOrder = 48 })
end

return screen
