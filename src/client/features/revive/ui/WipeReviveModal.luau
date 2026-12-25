--!strict
--[[
	Wipe-revive countdown modal (`plans/gdd/systems.md`, `docs/revive.md`).

	Visible while `World.WipeReviveActive == true` (when a solo player or every squad member goes
	Downed). Displays the 20-second countdown (`Config.WIPE_REVIVE_SECONDS`), a depleting progress
	bar driven by React bindings (zero per-frame re-renders), the group revive (a saved one, or its
	Robux offer) when there is one, and a `RENDIRSE` button (`Remotes.SurrenderWipe`) to skip waiting
	and proceed straight to death + `RunResult`.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Products = require(Client.core.Products)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local RevivePurchase = require(script.Parent.Parent.stores.RevivePurchase)

local WIPE_ATTRIBUTES = {
	Attr.World.WipeReviveActive,
	Attr.World.WipeSurrenderCount,
	Attr.World.WipeSquadCount,
	Attr.World.WipePausedUntil,
}

local TEAMMATE_ATTRIBUTES = { Attr.Player.GroupRevives }

local PRODUCT = "groupRevive"
local BUTTON_HEIGHT = 44
-- On the player's screen, in real pixels, however small the scale.
local MIN_TOUCH_PIXELS = 44
local MIN_TEXT_PIXELS = 12
local BADGE_TEXT = 12
local PADDING = 20
local ACCENT_WIDTH = 5
-- What the longest badge takes on one line, with room to spare, in text sizes.
local BADGE_WIDTH = 26

local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")

-- When the screen last opened, by `os.clock`.
local openedAt = 0

local function isActive(world: Instance): boolean
	return world:GetAttribute(Attr.World.WipeReviveActive) == true
end

local function numberOf(value: any): number
	return if type(value) == "number" then value else 0
end

-- Whether a press on this screen counts now.
local function takesPress(world: Instance): boolean
	return isActive(world) and os.clock() - openedAt >= Config.UI_ARM_SECONDS
end

-- True when the vote was sent. Not while this player is paying: alone, it would end the run under
-- their own window.
local function pressSurrender(world: Instance): boolean
	if
		not takesPress(world)
		or RevivePurchase.phase() ~= "idle"
		or Players.LocalPlayer:GetAttribute(Attr.Player.WipeSurrendered) == true
	then
		return false
	end
	Remotes.SurrenderWipe:FireServer()
	return true
end

-- Yields while the purchase window is open.
local function buyRevive()
	local purchase = RevivePurchase.begin()
	Remotes.ReviveWindow:FireServer(true)
	local isAccepted = Products.prompt(PRODUCT)
	if RevivePurchase.finish(purchase, isAccepted) then
		Remotes.ReviveWindow:FireServer(false)
	end
end

-- Without a pointer, a button has to be focused for its key to press it.
local function needsFocus(): boolean
	local input = UserInputService.PreferredInput
	return input == Enum.PreferredInput.Gamepad
		or (
			input == Enum.PreferredInput.KeyboardAndMouse
			and Players.LocalPlayer:GetAttribute(Attr.Player.ControlScheme) == "keyboardOnly"
		)
end

local function readTeammates(): { RevivePurchase.Teammate }
	local teammates: { RevivePurchase.Teammate } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= Players.LocalPlayer then
			table.insert(teammates, {
				userId = player.UserId,
				name = player.DisplayName,
				saved = numberOf(player:GetAttribute(Attr.Player.GroupRevives)),
			})
		end
	end
	return teammates
end

type PlateProps = {
	panelWidth: number,
	centerY: number,
	buttonHeight: number,
	buttonText: number,
	bodyText: number,
	badgeText: number,
	compact: boolean,
	isSolo: boolean,
	-- Bindings.
	remaining: any,
	fraction: any,
	isPaused: boolean,
	-- A teammate who can revive the group for free.
	teammateText: string?,
	slot: RevivePurchase.Slot?,
	-- What presses each button now, if anything does.
	reviveAction: Prompts.Action?,
	surrenderAction: Prompts.Action?,
	reviveRef: any,
	onRevive: () -> (),
	canSurrender: boolean,
	surrenderLabel: string,
	surrenderRef: any,
	onSurrender: () -> (),
}

local function CountdownTrack(props: { layoutOrder: number, fraction: any })
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundColor3 = ui.STEEL,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Fill = React.createElement("Frame", {
			Size = props.fraction:map(function(f: number)
				return UDim2.fromScale(math.clamp(f, 0, 1), 1)
			end),
			BackgroundColor3 = ui.STRIKE,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
		}),
	})
end

local function buttonPrompt(action: Prompts.Action?): any
	return if action
		then React.createElement(ui.InputGlyph, {
			action = action,
			size = 18,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(1, -8, 0.5, 0),
		})
		else nil
end

-- As `useFocus` and the bound keys: the focus starts on the revive when there is one, and its key
-- presses it. With a mouse nothing has the focus, and Return surrenders.
local function promptActions(
	input: Scaled.Input,
	slot: RevivePurchase.Slot?,
	canSurrender: boolean
): (Prompts.Action?, Prompts.Action?)
	local isGamepad = input.mode == "gamepad"
	local hasFocus = isGamepad or input.scheme == "keyboardOnly"
	local revive: Prompts.Action? = if hasFocus and slot and slot.action ~= "none" then "confirm" else nil
	local surrender: Prompts.Action? = nil
	if canSurrender and isGamepad then
		surrender = "back"
	elseif canSurrender and not (hasFocus and slot) then
		surrender = "confirm"
	end
	return revive, surrender
end

local function buildReviveButton(props: PlateProps, slot: RevivePurchase.Slot): any
	local isIdle = slot.action ~= "none"
	return React.createElement("TextButton", {
		Name = "ReviveButton",
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, props.buttonHeight),
		BackgroundColor3 = if isIdle then ui.HAZARD else ui.STEEL,
		BorderSizePixel = 0,
		Font = ui.DISPLAY_FONT,
		TextSize = props.buttonText,
		TextColor3 = if isIdle then ui.INK else ui.MUTED,
		Text = slot.label,
		ref = props.reviveRef,
		[React.Event.Activated] = props.onRevive,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Prompt = buttonPrompt(props.reviveAction),
	})
end

local function buildSurrenderButton(props: PlateProps): any
	local color = if props.canSurrender then ui.STRIKE else ui.MUTED
	return React.createElement("TextButton", {
		Name = "SurrenderButton",
		LayoutOrder = 8,
		Size = UDim2.new(1, 0, 0, props.buttonHeight),
		BackgroundColor3 = ui.STEEL,
		BorderSizePixel = 0,
		Font = ui.DISPLAY_FONT,
		TextSize = props.buttonText,
		TextColor3 = if props.canSurrender then ui.TEXT else ui.MUTED,
		Text = props.surrenderLabel,
		ref = props.surrenderRef,
		[React.Event.Activated] = props.onSurrender,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = color }),
		Prompt = buttonPrompt(props.surrenderAction),
	})
end

local function WipeRevivePlate(props: PlateProps): any
	return React.createElement(ui.Panel, {
		name = "WipeRevivePlate",
		width = props.panelWidth,
		padding = PADDING,
		accentColor = ui.STRIKE,
		accent = "left",
		accentWidth = ACCENT_WIDTH,
		strokeColor = ui.STRIKE,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.new(0.5, 0, 0, props.centerY),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Badge = React.createElement("TextLabel", {
			LayoutOrder = 1,
			-- Two lines on a phone held upright.
			Size = UDim2.new(1, 0, 0, props.badgeText + 4),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = props.badgeText,
			TextWrapped = true,
			TextColor3 = ui.STRIKE,
			Text = Text.t(if props.isSolo then "revive.wipe.badge.solo" else "revive.wipe.badge"),
		}),
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = if props.compact then 24 else 28,
			TextColor3 = ui.TEXT,
			Text = Text.t("revive.wipe.heading"),
		}),
		Countdown = React.createElement("TextLabel", {
			Name = "CountdownText",
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 48),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = if props.compact then 38 else 46,
			TextColor3 = ui.HAZARD,
			Text = props.remaining:map(function(secs: number)
				return string.format("%02ds", math.ceil(math.max(secs, 0)))
			end),
		}),
		Track = React.createElement(CountdownTrack, {
			layoutOrder = 4,
			fraction = props.fraction,
		}),
		Subtitle = React.createElement("TextLabel", {
			LayoutOrder = 5,
			-- Two lines, so the plate does not change size with the text.
			Size = UDim2.new(1, 0, 0, 2 * props.bodyText + 8),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = props.bodyText,
			TextWrapped = true,
			TextColor3 = if props.isPaused then ui.HAZARD else ui.MUTED,
			Text = Text.t(if props.isPaused then "revive.wipe.paused" else "revive.wipe.rule"),
		}),
		Teammate = if props.teammateText
			then React.createElement("TextLabel", {
				LayoutOrder = 6,
				Size = UDim2.new(1, 0, 0, props.bodyText + 4),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = props.bodyText,
				TextWrapped = true,
				TextColor3 = ui.HAZARD,
				Text = props.teammateText,
			})
			else nil,
		Revive = if props.slot then buildReviveButton(props, props.slot) else nil,
		Surrender = buildSurrenderButton(props),
	})
end

-- Puts the gamepad, or a keyboard on its own, on the first button when the screen opens, and again if
-- the focus is lost with it open. `screen.start` takes it back.
local function useFocus(
	world: Instance,
	active: boolean,
	hasSlot: boolean,
	phase: string,
	isCovered: () -> boolean
): (any, any)
	local covered = hooks.useAtom(isCovered)
	local reviveRef = React.useRef(nil :: GuiObject?)
	local surrenderRef = React.useRef(nil :: GuiObject?)
	local function focus()
		if isActive(world) and needsFocus() and not isCovered() then
			GuiService.SelectedObject = reviveRef.current or surrenderRef.current
		end
	end
	React.useEffect(focus, { active })
	-- Not when something has it: an offer that arrives late must not end up under the thumb of whoever
	-- is about to press the other button.
	React.useEffect(function()
		if not GuiService.SelectedObject then
			focus()
		end
	end, { hasSlot :: any, phase, covered })
	hooks.useSignal(preferredInputChanged, focus)
	return reviveRef, surrenderRef
end

local function WipeReviveModal(props: { world: Instance, isCovered: () -> boolean }): any
	local world = props.world
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local input = Scaled.useInput()
	local state = hooks.useAttributes(world, WIPE_ATTRIBUTES)
	local surrenderedAttr = hooks.useAttribute(player, Attr.Player.WipeSurrendered) == true
	local saved = numberOf(hooks.useAttribute(player, Attr.Player.GroupRevives))
	local offer = Products.useOffer(PRODUCT)
	local teammates = hooks.usePlayers(TEAMMATE_ATTRIBUTES, readTeammates)
	local phase: RevivePurchase.Phase = hooks.useAtom(RevivePurchase.phase) :: any

	local active = state.WipeReviveActive == true
	local duration = Config.WIPE_REVIVE_SECONDS
	local surrenderCount = numberOf(state.WipeSurrenderCount)
	local squadCount = math.max(numberOf(state.WipeSquadCount), 1)
	local slot = RevivePurchase.slot(saved, offer, phase)

	local pending, setPending = React.useState(false)
	local remaining, setRemaining = React.useBinding(duration)
	local fraction, setFraction = React.useBinding(1)
	local reviveRef, surrenderRef = useFocus(world, active, slot ~= nil, phase, props.isCovered)

	React.useEffect(function()
		if not active then
			setPending(false)
			setRemaining(duration)
			setFraction(1)
		end
	end, { active, duration })

	-- Per-frame countdown via bindings so the modal never re-renders at 60 fps (`docs/ui-architecture.md`).
	hooks.useSignal(RunService.Heartbeat, function()
		if not isActive(world) then
			return
		end
		-- While it is stopped, the end already counts the whole pause: what is left is what there will be
		-- when the pause is over.
		local t = math.max(workspace:GetServerTimeNow(), numberOf(world:GetAttribute(Attr.World.WipePausedUntil)))
		local endsAt = numberOf(world:GetAttribute(Attr.World.WipeReviveEndsAt))
		local rem, frac = ReviveRules.wipeCountdownRemaining(endsAt, t, duration)
		setRemaining(rem)
		setFraction(frac)
	end)

	if not active then
		return nil
	end

	local isSolo = squadCount <= 1
	local alreadySurrendered = surrenderedAttr or pending
	local touchTarget = if metrics.touch then math.ceil(MIN_TOUCH_PIXELS / metrics.scale) else 0
	local inset = Layout.inset()
	local badgeText = math.max(BADGE_TEXT, math.ceil(MIN_TEXT_PIXELS / metrics.scale))
	local panelWidth =
		math.max(if metrics.compact then 380 else 410, BADGE_WIDTH * badgeText + 2 * PADDING + ACCENT_WIDTH)

	local function onSurrender()
		if not alreadySurrendered and pressSurrender(world) then
			setPending(true)
		end
	end

	local function onRevive()
		if not slot or not takesPress(world) then
			return
		end
		if slot.action == "use" then
			Remotes.UseGroupRevive:FireServer()
		elseif slot.action == "buy" then
			-- The server takes this player's vote back too.
			setPending(false)
			buyRevive()
		end
	end

	local surrenderKey = if alreadySurrendered then "revive.wipe.surrendered" else "revive.wipe.surrender"
	local surrenderLabel = if isSolo
		then Text.t(`{surrenderKey}.solo`)
		else Text.t(surrenderKey, { n = surrenderCount, max = squadCount })

	local canSurrender = not alreadySurrendered and phase == "idle"
	local reviveAction: Prompts.Action?, surrenderAction: Prompts.Action? = promptActions(input, slot, canSurrender)

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.34,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
			-- It only stops the clicks: a gamepad has nothing to do on it.
			Selectable = false,
		}),
		Plate = React.createElement(WipeRevivePlate, {
			panelWidth = math.min(panelWidth, metrics.room.X - 2 * ui.MARGIN),
			-- The backdrop covers the touch controls, so only Roblox's top bar is kept clear.
			centerY = inset + (metrics.room.Y - inset) / 2,
			buttonHeight = math.max(BUTTON_HEIGHT, touchTarget),
			buttonText = math.max(15, math.ceil(MIN_TEXT_PIXELS / metrics.scale)),
			bodyText = math.max(14, math.ceil(MIN_TEXT_PIXELS / metrics.scale)),
			badgeText = badgeText,
			compact = metrics.compact,
			isSolo = isSolo,
			remaining = remaining,
			fraction = fraction,
			isPaused = numberOf(state.WipePausedUntil) > 0,
			teammateText = RevivePurchase.teammateText(saved, teammates),
			slot = slot,
			reviveAction = reviveAction,
			surrenderAction = surrenderAction,
			reviveRef = reviveRef,
			onRevive = onRevive,
			canSurrender = canSurrender,
			surrenderLabel = surrenderLabel,
			surrenderRef = surrenderRef,
			onSurrender = onSurrender,
		}),
	})
end

local screen = {}

-- `isCovered` says whether the settings window is open over this screen: the keys are then that window's.
function screen.start(deps: { isCovered: () -> boolean }): UI.Screen
	local world = workspace:WaitForChild("World")
	local gui: ScreenGui? = nil

	world:GetAttributeChangedSignal(Attr.World.WipeReviveActive):Connect(function()
		if isActive(world) then
			openedAt = os.clock()
			return
		end
		RevivePurchase.reset()
		-- Before React takes the focused button away.
		local focused = GuiService.SelectedObject
		if gui and focused and focused:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end)

	ContextActionService:BindActionAtPriority(
		"WipeReviveSurrender",
		function(_, inputState: Enum.UserInputState, input: InputObject): Enum.ContextActionResult?
			if not isActive(world) then
				return Enum.ContextActionResult.Pass
			end
			if deps.isCovered() then
				return Enum.ContextActionResult.Sink
			end
			-- Return presses the focused button, which Roblox does by itself.
			if input.KeyCode == Enum.KeyCode.Return and GuiService.SelectedObject then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				pressSurrender(world)
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value + 55,
		Enum.KeyCode.Return,
		Enum.KeyCode.ButtonB
	)

	local mounted = UI.mount("WipeReviveModal", function()
		return React.createElement(WipeReviveModal, { world = world, isCovered = deps.isCovered })
	end, { displayOrder = 52 })
	gui = mounted.gui
	return mounted
end

return screen
