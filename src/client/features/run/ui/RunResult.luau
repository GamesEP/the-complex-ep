--!strict
--[[
	End-of-run summary plate (plans/gdd/ui.md, plans/roadmap.md VS-14, RP-07).

	Visible only when `World.RunState` is `"victory"` (Boss Oh defeated in Room 5) or `"defeat"`
	(squad wipe). Displays rooms cleared, elapsed run time, hostiles defeated, difficulty, the
	Cenizas the run paid (`RunEarnings`), and a one-click REINTENTAR button firing `Remotes.RetryRun`.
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
local RunEarnings = require(Client.features.run.ui.RunEarnings)
local StatRow = require(Client.features.run.ui.StatRow)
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
-- The local player's style grade for the run (CD-04), from StyleService, and what the run paid
-- them (docs/progression.md).
local PLAYER_ATTRIBUTES = {
	Attr.Player.StyleAverage,
	Attr.Player.StyleBest,
	Attr.Player.ProfileStatus,
	Attr.Player.Currency,
	Attr.Player.RunEarnedEnemies,
	Attr.Player.RunEarnedRooms,
	Attr.Player.RunEarnedFloors,
	Attr.Player.RunEarnedBosses,
	Attr.Player.RunEarnedTotal,
}

-- From this width on, the stats and the Cenizas sit side by side.
local WIDE_MIN = 560
local WIDE_MAX = 680
local STACKED_MAX = 360
local COLUMN_GAP = 24
local STACK_GAP = 14
local BADGE_HEIGHT = 16
local DIVIDER_HEIGHT = 1
local RETRY_HEIGHT = 44
local HUB_HEIGHT = 38
local BUTTON_GAP = 8
local STAT_ROWS = 5

type Sizes = {
	pad: number,
	gap: number,
	heading: number,
	headingText: number,
	subtitle: number,
	rowHeight: number,
	rowGap: number,
}

local ROOMY: Sizes = { pad = 20, gap = 10, heading = 34, headingText = 32, subtitle = 18, rowHeight = 24, rowGap = 4 }
local STACKED: Sizes = { pad = 14, gap = 7, heading = 28, headingText = 24, subtitle = 34, rowHeight = 24, rowGap = 4 }
-- A phone on its side: the floor tag shares the heading's line and the subtitle is left out, so
-- the total and the balance show without scrolling.
local SHORT: Sizes = { pad = 14, gap = 6, heading = 28, headingText = 24, subtitle = 0, rowHeight = 19, rowGap = 0 }

type PlateLayout = {
	sizes: Sizes,
	wide: boolean,
	short: boolean,
	width: number,
	height: number,
	-- The scrolling middle: what is shown of it, and all of it.
	middle: number,
	content: number,
}

type ResultMetrics = {
	diff: any,
	floor: number,
	floorCount: number,
	roomsCleared: number,
	totalRoomCount: number,
	elapsed: number,
	kills: number,
	styleAverage: number,
	styleBest: number,
}

type PlateProps = {
	layout: PlateLayout,
	centerY: number,
	isVictory: boolean,
	accent: Color3,
	stats: ResultMetrics,
	earned: RunEarnings.Earned?,
	wallet: number,
	pendingAction: string?, -- "retry" or "hub"
	onRetry: () -> (),
	onReturnHub: () -> (),
}

local function statsHeight(sizes: Sizes): number
	return STAT_ROWS * sizes.rowHeight + (STAT_ROWS - 1) * sizes.rowGap
end

local function contentHeight(sizes: Sizes, wide: boolean, earned: RunEarnings.Earned?): number
	local stats = statsHeight(sizes)
	local earnings = RunEarnings.height(earned, sizes.rowHeight, sizes.rowGap)
	return if wide then math.max(stats, earnings) else stats + STACK_GAP + earnings
end

-- Everything on the plate that never scrolls, padding and gaps included.
local function fixedHeight(sizes: Sizes, wide: boolean, short: boolean): number
	local buttons = if wide then RETRY_HEIGHT else RETRY_HEIGHT + BUTTON_GAP + HUB_HEIGHT
	if short then
		return 2 * sizes.pad + sizes.heading + buttons + 2 * sizes.gap
	end
	return 2 * sizes.pad + BADGE_HEIGHT + sizes.heading + sizes.subtitle + DIVIDER_HEIGHT + buttons + 5 * sizes.gap
end

-- Every height on the plate is fixed, so whether it fits is known before it is drawn. When even the
-- short plate is too tall, the middle scrolls and the buttons stay. `available` is `Layout.safe().Y`.
local function plateLayout(roomWidth: number, available: number, earned: RunEarnings.Earned?): PlateLayout
	local maxWidth = roomWidth - 2 * ui.MARGIN
	local wide = maxWidth >= WIDE_MIN
	local sizes = if wide then ROOMY else STACKED
	local short = wide and fixedHeight(ROOMY, true, false) + contentHeight(ROOMY, true, earned) > available
	if short then
		sizes = SHORT
	end
	local fixed = fixedHeight(sizes, wide, short)
	local content = contentHeight(sizes, wide, earned)
	local middle = math.min(content, math.max(available - fixed, sizes.rowHeight))
	return {
		sizes = sizes,
		wide = wide,
		short = short,
		width = math.min(maxWidth, if wide then WIDE_MAX else STACKED_MAX),
		height = fixed + middle,
		middle = middle,
		content = content,
	}
end

local function formatDuration(seconds: number): string
	local total = math.max(math.floor(seconds + 0.5), 0)
	local mins = math.floor(total / 60)
	local secs = total % 60
	return string.format("%02d:%02d", mins, secs)
end

local function readResultMetrics(state: { [string]: any }, player: { [string]: any }): ResultMetrics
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
		styleAverage = if type(player.StyleAverage) == "number" then player.StyleAverage else 1,
		styleBest = if type(player.StyleBest) == "number" then player.StyleBest else 1,
	}
end

-- nil when the run was not saved for this player. The attributes outlive a profile that stopped
-- being ready, so the status is read with them (docs/progression.md).
local function readEarned(player: { [string]: any }): RunEarnings.Earned?
	if player.ProfileStatus ~= "ready" or type(player.RunEarnedTotal) ~= "number" then
		return nil
	end
	return {
		enemies = player.RunEarnedEnemies or 0,
		rooms = player.RunEarnedRooms or 0,
		floors = player.RunEarnedFloors or 0,
		bosses = player.RunEarnedBosses or 0,
		total = player.RunEarnedTotal,
	}
end

local function ResultStats(props: { stats: ResultMetrics, accent: Color3, sizes: Sizes }): any
	local stats = props.stats
	local function row(order: number, label: string, value: string, color: Color3?)
		return React.createElement(StatRow, {
			order = order,
			height = props.sizes.rowHeight,
			label = label,
			value = value,
			color = color,
		})
	end
	return React.createElement("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, statsHeight(props.sizes)),
		BackgroundTransparency = 1,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, props.sizes.rowGap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Rooms = row(1, "CÁMARAS PURGADAS", `{stats.roomsCleared} / {stats.totalRoomCount}`, props.accent),
		Time = row(2, "TIEMPO DE INCURSIÓN", formatDuration(stats.elapsed)),
		Kills = row(3, "ENEMIGOS ABATIDOS", tostring(stats.kills)),
		Diff = row(4, "DIFICULTAD", stats.diff.shortName, stats.diff.color),
		Style = row(
			5,
			"ESTILO (MEDIA · MEJOR)",
			`{StyleRank.letter(stats.styleAverage)} · {StyleRank.letter(stats.styleBest)}`
		),
	})
end

-- The badge, heading, subtitle and divider, as children of the plate's list.
local function plateHeader(props: PlateProps): { [string]: any }
	local stats = props.stats
	local sizes = props.layout.sizes
	local short = props.layout.short
	local floorTag = string.format("PISO %02d/%02d", stats.floor, stats.floorCount)
	local badge = React.createElement("TextLabel", {
		LayoutOrder = 1,
		Size = if short then UDim2.fromScale(1, 1) else UDim2.new(1, 0, 0, BADGE_HEIGHT),
		BackgroundTransparency = 1,
		Font = ui.MONO_FONT,
		TextSize = 12,
		TextColor3 = props.accent,
		TextXAlignment = if short then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
		Text = if props.isVictory then `{floorTag}  ·  SANTUARIO PURGADO` else `{floorTag}  ·  COMPAÑÍA CAÍDA`,
	})
	local heading = React.createElement("TextLabel", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, sizes.heading),
		BackgroundTransparency = 1,
		Font = ui.TITLE_FONT,
		TextSize = sizes.headingText,
		TextColor3 = ui.TEXT,
		TextXAlignment = if short then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Text = if props.isVictory then "FORTALEZA PURGADA" else "CAÍDA EN COMBATE",
	}, if short then { Badge = badge } else nil)
	if short then
		return { Heading = heading }
	end

	return {
		Badge = badge,
		Heading = heading,
		Subtitle = React.createElement("TextLabel", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, sizes.subtitle),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 13,
			TextWrapped = true,
			TextColor3 = ui.MUTED,
			Text = if props.isVictory
				then (if stats.floorCount > 1
					then "Has vencido a OhMyGon y purgado las 5 plantas de la fortaleza."
					else "Has vencido a Oh y purgado la planta.")
				else "Vuelve a intentarlo con una nueva senda de reliquias y dones.",
		}),
		Divider = React.createElement("Frame", {
			LayoutOrder = 4,
			Size = UDim2.new(1, 0, 0, DIVIDER_HEIGHT),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
	}
end

local function PlateMiddle(props: PlateProps): any
	local layout = props.layout
	local sizes = layout.sizes
	local overflows = layout.content > layout.middle
	local stats = React.createElement(ResultStats, { stats = props.stats, accent = props.accent, sizes = sizes })
	local earnings = React.createElement(RunEarnings.Panel, {
		layoutOrder = 2,
		accent = props.accent,
		earned = props.earned,
		wallet = props.wallet,
		rowHeight = sizes.rowHeight,
		rowGap = sizes.rowGap,
	})

	local children: { [string]: any }
	if layout.wide then
		local columnSize = UDim2.new(0.5, -COLUMN_GAP / 2, 1, 0)
		children = {
			StatsColumn = React.createElement("Frame", {
				Size = columnSize,
				BackgroundTransparency = 1,
			}, { Stats = stats }),
			EarningsColumn = React.createElement("Frame", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = columnSize,
				BackgroundTransparency = 1,
			}, { Earnings = earnings }),
		}
	else
		children = {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, STACK_GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Stats = stats,
			Earnings = earnings,
		}
	end

	return React.createElement("ScrollingFrame", {
		LayoutOrder = 5,
		Size = UDim2.new(1, 0, 0, layout.middle),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = true,
		-- Otherwise a gamepad could stop on it with nothing to scroll.
		Selectable = overflows,
		ScrollingEnabled = overflows,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = ui.BRONZE,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		CanvasSize = UDim2.fromOffset(0, layout.content),
	}, children)
end

local function PlateButtons(props: PlateProps): any
	local wide = props.layout.wide
	return React.createElement("Frame", {
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, if wide then RETRY_HEIGHT else RETRY_HEIGHT + BUTTON_GAP + HUB_HEIGHT),
		BackgroundTransparency = 1,
	}, {
		Retry = React.createElement("TextButton", {
			Name = "RetryButton",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = if wide then UDim2.new(0.58, -BUTTON_GAP / 2, 1, 0) else UDim2.new(1, 0, 0, RETRY_HEIGHT),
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
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = if wide then UDim2.new(0.42, -BUTTON_GAP / 2, 1, 0) else UDim2.new(1, 0, 0, HUB_HEIGHT),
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

local function RunResultPlate(props: PlateProps): any
	local layout = props.layout
	local children = plateHeader(props)
	children.List = React.createElement("UIListLayout", {
		Padding = UDim.new(0, layout.sizes.gap),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	children.Middle = React.createElement(PlateMiddle, props)
	children.Buttons = React.createElement(PlateButtons, props)

	return React.createElement(ui.Panel, {
		name = "RunResultPlate",
		size = UDim2.fromOffset(layout.width, layout.height),
		automaticSize = Enum.AutomaticSize.None,
		padding = layout.sizes.pad,
		accentColor = props.accent,
		accent = "left",
		accentWidth = 5,
		strokeColor = props.accent,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.new(0.5, 0, 0, props.centerY),
	}, children)
end

local function RunResult(props: { world: Instance }): any
	local metrics = Scaled.useLayout()
	local state = hooks.useAttributes(props.world, RESULT_ATTRIBUTES)
	local player = hooks.useAttributes(Players.LocalPlayer, PLAYER_ATTRIBUTES)
	local runState = state.RunState
	local pendingAction, setPendingAction = React.useState(function(): string?
		return nil
	end)

	React.useEffect(function()
		if runState ~= "victory" and runState ~= "defeat" then
			setPendingAction(nil)
		end
	end, { runState })

	React.useEffect(function(): (() -> ())?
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
	local earned = readEarned(player)
	local available = Layout.safe().Y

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
			layout = plateLayout(metrics.room.X, available, earned),
			centerY = Layout.inset() + available / 2,
			isVictory = isVictory,
			accent = accent,
			stats = readResultMetrics(state, player),
			earned = earned,
			wallet = if type(player.Currency) == "number" then player.Currency else 0,
			pendingAction = pendingAction,
			onRetry = onRetry,
			onReturnHub = onReturnHub,
		}),
	})
end

local screen = {}

function screen.start(): UI.Screen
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
