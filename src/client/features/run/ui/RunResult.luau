--[[
	End-of-run summary plate (plans/gdd/ui.md, plans/roadmap.md VS-14).

	Visible only when `World.RunState` is `"victory"` (Boss Oh defeated in Room 5) or `"defeat"`
	(squad wipe). Displays rooms cleared, elapsed run time, hostiles defeated, difficulty, and a
	one-click REINTENTAR button firing `Remotes.RetryRun`.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Difficulty = require(Shared.core.Difficulty)
local StyleRank = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local RESULT_ATTRIBUTES = {
	Attr.World.RunState,
	Attr.World.Floor,
	Attr.World.FloorCount,
	Attr.World.RoomsCleared,
	Attr.World.RoomCount,
	Attr.World.TotalRoomCount,
	Attr.World.RunElapsed,
	Attr.World.RunKills,
	Attr.World.Difficulty,
}
-- The local player's style grade for the run (CD-04), from StyleService.
local STYLE_ATTRIBUTES = {
	Attr.Player.StyleAverage,
	Attr.Player.StyleBest,
}

local function formatDuration(seconds: number): string
	local total = math.max(math.floor(seconds + 0.5), 0)
	local mins = math.floor(total / 60)
	local secs = total % 60
	return string.format("%02d:%02d", mins, secs)
end

local function StatRow(props)
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
	}, {
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromScale(0.58, 1),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 13,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.label,
		}),
		Value = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.42, 1),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 15,
			TextColor3 = props.color or ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = props.value,
		}),
	})
end

local function readResultMetrics(state, style)
	local floor = if type(state.Floor) == "number" then math.floor(state.Floor) else 1
	local floorCount = if type(state.FloorCount) == "number"
		then math.floor(state.FloorCount)
		else Config.FLOORS_PER_RUN
	local roomsCleared = if type(state.RoomsCleared) == "number" then math.floor(state.RoomsCleared) else 0
	local totalRoomCount = if type(state.TotalRoomCount) == "number"
		then math.floor(state.TotalRoomCount)
		else Config.ROOMS_PER_FLOOR * floorCount
	return {
		diff = Difficulty.get(state.Difficulty),
		floor = floor,
		floorCount = floorCount,
		roomsCleared = roomsCleared,
		totalRoomCount = totalRoomCount,
		elapsed = if type(state.RunElapsed) == "number" then state.RunElapsed else 0,
		kills = if type(state.RunKills) == "number" then math.floor(state.RunKills) else 0,
		styleAverage = if type(style.StyleAverage) == "number" then style.StyleAverage else 1,
		styleBest = if type(style.StyleBest) == "number" then style.StyleBest else 1,
	}
end

local function ResultStats(props)
	local stats = props.stats
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Rooms = React.createElement(StatRow, {
			order = 1,
			label = "CÁMARAS PURGADAS",
			value = `{stats.roomsCleared} / {stats.totalRoomCount}`,
			color = props.accent,
		}),
		Time = React.createElement(StatRow, {
			order = 2,
			label = "TIEMPO DE INCURSIÓN",
			value = formatDuration(stats.elapsed),
		}),
		Kills = React.createElement(StatRow, {
			order = 3,
			label = "ENEMIGOS ABATIDOS",
			value = tostring(stats.kills),
		}),
		Style = React.createElement(StatRow, {
			order = 5,
			label = "ESTILO (MEDIA · MEJOR)",
			value = `{StyleRank.letter(stats.styleAverage)} · {StyleRank.letter(stats.styleBest)}`,
		}),
		Diff = React.createElement(StatRow, {
			order = 4,
			label = "DIFICULTAD",
			value = stats.diff.shortName,
			color = stats.diff.color,
		}),
	})
end

local function RunResultPlate(props)
	local stats = props.stats
	local floorTag = string.format("PISO %02d/%02d", stats.floor, stats.floorCount)
	local subtitleText = if props.isVictory
		then (if stats.floorCount > 1
			then "Has vencido a OhMyGon y purgado las 5 plantas de la fortaleza."
			else "Has vencido a Oh y purgado la planta.")
		else "Vuelve a intentarlo con una nueva senda de reliquias y dones."

	return React.createElement(ui.Panel, {
		name = "RunResultPlate",
		width = props.panelWidth,
		padding = if props.compact then 14 else 20,
		accentColor = props.accent,
		accent = "left",
		accentWidth = 5,
		strokeColor = props.accent,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.new(0.5, 0, 0.5, if props.compact then math.floor(Layout.inset() * 0.35) else 0),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, if props.compact then 7 else 10),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Badge = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = props.accent,
			Text = if props.isVictory then `{floorTag}  ·  SANTUARIO PURGADO` else `{floorTag}  ·  COMPAÑÍA CAÍDA`,
		}),
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, if props.compact then 28 else 34),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = if props.compact then 24 else 32,
			TextColor3 = ui.TEXT,
			Text = if props.isVictory then "FORTALEZA PURGADA" else "CAÍDA EN COMBATE",
		}),
		Subtitle = React.createElement("TextLabel", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 13,
			TextWrapped = true,
			TextColor3 = ui.MUTED,
			Text = subtitleText,
		}),
		Divider = React.createElement("Frame", {
			LayoutOrder = 4,
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
		Stats = React.createElement(ResultStats, {
			layoutOrder = 5,
			stats = stats,
			accent = props.accent,
		}),
		Retry = React.createElement("TextButton", {
			Name = "RetryButton",
			LayoutOrder = 6,
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = props.accent,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 16,
			TextColor3 = ui.INK,
			Text = if props.pendingAction == "retry" then "CARGANDO..." else "REINTENTAR RUN",
			[React.Event.Activated] = props.onRetry,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		}),
		ReturnHub = React.createElement("TextButton", {
			Name = "ReturnHubButton",
			LayoutOrder = 7,
			Size = UDim2.new(1, 0, 0, 38),
			BackgroundColor3 = ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			Text = if props.pendingAction == "hub" then "CARGANDO..." else "VOLVER AL HUB",
			[React.Event.Activated] = props.onReturnHub,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1.5 }),
		}),
	})
end

local function RunResult(props)
	local metrics = Scaled.useLayout()
	local state = hooks.useAttributes(props.world, RESULT_ATTRIBUTES)
	local style = hooks.useAttributes(Players.LocalPlayer, STYLE_ATTRIBUTES)
	local runState = state.RunState
	local pendingAction, setPendingAction = React.useState(nil :: ("retry" | "hub")?)

	React.useEffect(function()
		if runState ~= "victory" and runState ~= "defeat" then
			setPendingAction(nil)
		end
	end, { runState })

	React.useEffect(function()
		if pendingAction == nil then
			return nil
		end
		local active = true
		task.delay(6, function()
			if active then
				setPendingAction(nil)
			end
		end)
		return function()
			active = false
		end
	end, { pendingAction })

	if runState ~= "victory" and runState ~= "defeat" then
		return nil
	end

	local isVictory = runState == "victory"
	local accent = if isVictory then ui.VITAL else ui.STRIKE
	local stats = readResultMetrics(state, style)
	local panelWidth = math.min(if metrics.compact then 360 else 420, metrics.room.X - 2 * ui.MARGIN)

	local function onRetry()
		if pendingAction ~= nil then
			return
		end
		setPendingAction("retry")
		SoundPlayer.play("uiClick")
		Remotes.RetryRun:FireServer()
	end

	local function onReturnHub()
		if pendingAction ~= nil then
			return
		end
		setPendingAction("hub")
		SoundPlayer.play("uiClick")
		Remotes.ReturnToHub:FireServer()
	end

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.22,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
		}),
		Plate = React.createElement(RunResultPlate, {
			panelWidth = panelWidth,
			compact = metrics.compact,
			isVictory = isVictory,
			accent = accent,
			stats = stats,
			pendingAction = pendingAction,
			onRetry = onRetry,
			onReturnHub = onReturnHub,
		}),
	})
end

local screen = {}

function screen.start()
	local world = workspace:WaitForChild("World")

	ContextActionService:BindActionAtPriority(
		"RunResultRetry",
		function(_, inputState: Enum.UserInputState, inputObject: InputObject)
			local rs = world:GetAttribute(Attr.World.RunState)
			if rs ~= "victory" and rs ~= "defeat" then
				return Enum.ContextActionResult.Pass
			end
			if inputObject.KeyCode == Enum.KeyCode.ButtonA and GuiService.SelectedObject ~= nil then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				SoundPlayer.play("uiClick")
				Remotes.RetryRun:FireServer()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value + 60,
		Enum.KeyCode.Return,
		Enum.KeyCode.ButtonA
	)

	return UI.mount("RunResult", function()
		return React.createElement(RunResult, { world = world })
	end, { displayOrder = 55 })
end

return screen
