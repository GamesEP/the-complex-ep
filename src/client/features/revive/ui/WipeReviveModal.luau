--[[
	Wipe-revive countdown modal (`plans/gdd/systems.md`, `docs/revive.md`).

	Visible while `World.WipeReviveActive == true` (when a solo player or every squad member goes
	Downed). Displays the 20-second countdown (`Config.WIPE_REVIVE_SECONDS`), a depleting progress
	bar driven by React bindings (zero per-frame re-renders), a placeholder for the upcoming
	10 Robux squad-revive offer, and a `RENDIRSE` button (`Remotes.SurrenderWipe`) to skip waiting
	and proceed straight to death + `RunResult`.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local WIPE_ATTRIBUTES = {
	Attr.World.WipeReviveActive,
	Attr.World.WipeReviveEndsAt,
	Attr.World.WipeReviveDuration,
	Attr.World.WipeSurrenderCount,
	Attr.World.WipeSquadCount,
}

local function CountdownTrack(props)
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

local function buildPaidReviveButton(robuxCost: number)
	return React.createElement("TextButton", {
		Name = "PaidReviveButton",
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundColor3 = ui.STEEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Active = false,
		Font = ui.DISPLAY_FONT,
		TextSize = 14,
		TextColor3 = ui.MUTED,
		Text = `REVIVIR ESCUADRÓN ({robuxCost} R$  ·  PRÓXIMAMENTE)`,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1.5, transparency = 0.4 }),
	})
end

local function buildSurrenderButton(alreadySurrendered: boolean, label: string, onSurrender: () -> ())
	return React.createElement("TextButton", {
		Name = "SurrenderButton",
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = if alreadySurrendered then ui.STEEL else ui.STRIKE,
		BorderSizePixel = 0,
		Font = ui.DISPLAY_FONT,
		TextSize = 15,
		TextColor3 = if alreadySurrendered then ui.MUTED else ui.INK,
		Text = label,
		[React.Event.Activated] = onSurrender,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
	})
end

local function WipeRevivePlate(props)
	return React.createElement(ui.Panel, {
		name = "WipeRevivePlate",
		width = props.panelWidth,
		padding = 20,
		accentColor = ui.STRIKE,
		accent = "left",
		accentWidth = 5,
		strokeColor = ui.STRIKE,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.5),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Badge = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = ui.STRIKE,
			Text = if props.isSolo
				then "CAÍDO  //  ÚLTIMA OPORTUNIDAD"
				else "ESCUADRÓN CAÍDO  //  ÚLTIMA OPORTUNIDAD",
		}),
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 32),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = if props.compact then 24 else 28,
			TextColor3 = ui.TEXT,
			Text = "¿CONTINUAR LA RUN?",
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
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 13,
			TextWrapped = true,
			TextColor3 = ui.MUTED,
			Text = "Cuando el contador llegue a 0, el escuadrón caerá y la run terminará.",
		}),
		ReviveOffer = buildPaidReviveButton(props.robuxCost),
		Surrender = buildSurrenderButton(props.alreadySurrendered, props.surrenderLabel, props.onSurrender),
	})
end

local function WipeReviveModal(props)
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local state = hooks.useAttributes(props.world, WIPE_ATTRIBUTES)
	local surrenderedAttr = hooks.useAttribute(player, Attr.Player.WipeSurrendered) == true

	local active = state.WipeReviveActive == true
	local endsAt = if type(state.WipeReviveEndsAt) == "number" then state.WipeReviveEndsAt else 0
	local duration = if type(state.WipeReviveDuration) == "number" and state.WipeReviveDuration > 0
		then state.WipeReviveDuration
		else Config.WIPE_REVIVE_SECONDS
	local surrenderCount = if type(state.WipeSurrenderCount) == "number"
		then math.floor(state.WipeSurrenderCount)
		else 0
	local squadCount = if type(state.WipeSquadCount) == "number"
		then math.max(math.floor(state.WipeSquadCount), 1)
		else 1

	local pending, setPending = React.useState(false)
	local remaining, setRemaining = React.useBinding(duration)
	local fraction, setFraction = React.useBinding(1)

	React.useEffect(function()
		if not active then
			setPending(false)
			setRemaining(duration)
			setFraction(1)
		end
	end, { active, duration })

	-- Per-frame countdown via bindings so the modal never re-renders at 60 fps (`docs/ui-architecture.md`).
	hooks.useSignal(RunService.Heartbeat, function()
		if props.world:GetAttribute(Attr.World.WipeReviveActive) ~= true then
			return
		end
		local attrEnds = props.world:GetAttribute(Attr.World.WipeReviveEndsAt)
		local attrDur = props.world:GetAttribute(Attr.World.WipeReviveDuration)
		local targetEnd = if type(attrEnds) == "number" then attrEnds else endsAt
		local targetDur = if type(attrDur) == "number" and attrDur > 0 then attrDur else Config.WIPE_REVIVE_SECONDS
		local rem, frac = ReviveRules.wipeCountdownRemaining(targetEnd, workspace:GetServerTimeNow(), targetDur)
		setRemaining(rem)
		setFraction(frac)
	end)

	if not active then
		return nil
	end

	local panelWidth = math.min(if metrics.compact then 316 else 410, metrics.room.X - 2 * ui.MARGIN)
	local isSolo = squadCount <= 1
	local alreadySurrendered = surrenderedAttr or pending
	local robuxCost = Config.WIPE_REVIVE_ROBUX or 10

	local function onSurrender()
		if alreadySurrendered then
			return
		end
		setPending(true)
		Remotes.SurrenderWipe:FireServer()
	end

	local surrenderLabel = if alreadySurrendered
		then (if isSolo then "RINDIÉNDOSE..." else `ESPERANDO ESCUADRÓN ({surrenderCount}/{squadCount})`)
		elseif isSolo then "RENDIRSE AHORA"
		else `RENDIRSE ({surrenderCount}/{squadCount})`

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.34,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
		}),
		Plate = React.createElement(WipeRevivePlate, {
			panelWidth = panelWidth,
			compact = metrics.compact,
			isSolo = isSolo,
			remaining = remaining,
			fraction = fraction,
			robuxCost = robuxCost,
			alreadySurrendered = alreadySurrendered,
			surrenderLabel = surrenderLabel,
			onSurrender = onSurrender,
		}),
	})
end

local screen = {}

function screen.start()
	local world = workspace:WaitForChild("World")

	ContextActionService:BindActionAtPriority("WipeReviveSurrender", function(_, inputState: Enum.UserInputState)
		if world:GetAttribute(Attr.World.WipeReviveActive) ~= true then
			return Enum.ContextActionResult.Pass
		end
		if
			inputState == Enum.UserInputState.Begin
			and Players.LocalPlayer:GetAttribute(Attr.Player.WipeSurrendered) ~= true
		then
			Remotes.SurrenderWipe:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 55, Enum.KeyCode.Return, Enum.KeyCode.ButtonB)

	return UI.mount("WipeReviveModal", function()
		return React.createElement(WipeReviveModal, { world = world })
	end, { displayOrder = 52 })
end

return screen
