--!strict
--[[
	End-of-run summary plate (plans/gdd/ui.md, plans/roadmap.md VS-14, RP-07).

	Visible only when `World.RunState` is `"victory"` (Boss Oh defeated in Room 5) or `"defeat"`
	(squad wipe). Displays rooms cleared, elapsed run time, hostiles defeated, difficulty, the
	Cenizas the run paid (`RunEarnings`), who brought its blessings, the charges to prepare for the next
	run (`NextBlessings`), the players' titles, and the two answers to what comes next:
	`Remotes.RetryRun` and `Remotes.ReturnToHub`. In a group those are votes, and `ReplayPanel` shows
	everyone's. What each state says is `ReplayStore`'s.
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
local Difficulty = require(Shared.core.Difficulty)
local Text = require(Shared.core.Text)
local Blessings = require(Shared.features.monetization.Blessings)
local RunTitles = require(Shared.features.run.RunTitles)
local StyleRank = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ReplayStore = require(Client.features.run.stores.ReplayStore)
local NextBlessings = require(Client.features.run.ui.NextBlessings)
local ReplayPanel = require(Client.features.run.ui.ReplayPanel)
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
	Attr.World.ReplayEndsAt,
	Attr.World.BlessingCombat,
	Attr.World.BlessingCombatBy,
	Attr.World.BlessingFortune,
	Attr.World.BlessingFortuneBy,
}
-- The local player's style grade for the run (CD-04), from StyleService, and what the run paid
-- them (docs/progression.md). And the blessings they own.
local PLAYER_ATTRIBUTES = {
	Attr.Player.StyleAverage,
	Attr.Player.StyleBest,
	Attr.Player.ProfileStatus,
	Attr.Player.Currency,
	Attr.Player.RunEarnedEnemies,
	Attr.Player.RunEarnedRooms,
	Attr.Player.RunEarnedFloors,
	Attr.Player.RunEarnedBosses,
	Attr.Player.RunEarnedProtocols,
	Attr.Player.RunEarnedBlessing,
	Attr.Player.RunEarnedBoost,
	Attr.Player.RunEarnedTrial,
	Attr.Player.RunEarnedTotal,
	Attr.Player.BlessingCharges,
	Attr.Player.BlessingsArmed,
}
-- What the screen shows of every player in the server.
local MEMBER_ATTRIBUTES = {
	Attr.Player.RunTitle,
	Attr.Player.ReplayChoice,
	Attr.Player.ReturnTrip,
}
-- What says whose blessing fills each slot of the next run.
local NEXT_MEMBER_ATTRIBUTES = {
	Attr.Player.BlessingCharges,
	Attr.Player.BlessingsArmed,
	Attr.Player.PartyRole,
	Attr.Player.PartyOrder,
	Attr.Player.ReplayChoice,
	Attr.Player.ReturnTrip,
}

local preferredInputChanged = UserInputService:GetPropertyChangedSignal("PreferredInput")

-- From this width on, the stats and the Cenizas sit side by side.
local WIDE_MIN = 560
local WIDE_MAX = 680
local STACKED_MAX = 360
-- A row of the group needs more than the stats do.
local STACKED_GROUP_MAX = 460
local COLUMN_GAP = 24
local STACK_GAP = 14
local BADGE_HEIGHT = 16
local DIVIDER_HEIGHT = 1
local RETRY_HEIGHT = 44
local HUB_HEIGHT = 38
local BLESSING_HEIGHT = 36
local BUTTON_GAP = 8
local STAT_ROWS = 5
-- From this many on, the blessings go in two rows if the middle keeps at least this height.
local TWO_ROW_OPTIONS = 4
local TWO_ROW_MIDDLE = 3 * StatRow.HEIGHT + 2 * StatRow.GAP
local ACCENT_WIDTH = 5
-- On the player's screen, in real pixels, however small the scale.
local MIN_TOUCH_PIXELS = 44
local MIN_TEXT_PIXELS = 12
local TEXT_SIZE = 14
local BUTTON_TEXT_SIZE = 16

-- When the screen last opened, by `os.clock`.
local openedAt = 0

type Sizes = {
	pad: number,
	gap: number,
	heading: number,
	headingText: number,
	subtitle: number,
}

local SIDE_BY_SIDE: Sizes = { pad = 20, gap = 10, heading = 34, headingText = 32, subtitle = 18 }
local STACKED: Sizes = { pad = 14, gap = 7, heading = 28, headingText = 24, subtitle = 34 }

type PlateLayout = {
	sizes: Sizes,
	wide: boolean,
	width: number,
	-- Inside the padding.
	inner: number,
	height: number,
	hasSubtitle: boolean,
	hasBadge: boolean,
	-- 0 for what the plate does not have.
	title: number,
	group: number,
	note: number,
	blessingSizes: NextBlessings.Sizes,
	retryButton: number,
	hubButton: number,
	-- Of the title, the group's rows and the note.
	text: number,
	buttonText: number,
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
	-- "Bendición del Filo, de Ana", one per blessing of the run.
	credits: { string },
}

type Title = { name: string, line: string }

type PlateProps = {
	layout: PlateLayout,
	centerY: number,
	isVictory: boolean,
	accent: Color3,
	stats: ResultMetrics,
	earned: RunEarnings.Earned?,
	wallet: number,
	-- Alone, the player's own title goes in the header; in a group, each one in its row.
	title: Title?,
	members: { ReplayPanel.Member },
	note: string?,
	options: { Blessings.Option },
	covered: string?,
	canPress: () -> boolean,
	again: ReplayStore.Button,
	-- Whether a keyboard has a key for it now.
	keyConfirmsAgain: boolean,
	leave: ReplayStore.Button,
	secondsLeft: any,
	againRef: any,
	onAgain: () -> (),
	onLeave: () -> (),
}

local function statsHeight(credits: number): number
	local rows = STAT_ROWS + credits
	return rows * StatRow.HEIGHT + (rows - 1) * StatRow.GAP
end

local function contentHeight(wide: boolean, earned: RunEarnings.Earned?, credits: number): number
	local stats, earnings = statsHeight(credits), RunEarnings.height(earned)
	return if wide then math.max(stats, earnings) else stats + STACK_GAP + earnings
end

-- What the plate has besides the stats and the Cenizas. `members` is 0 when alone; `credits` and
-- `options` count the blessings of this run and those to prepare, and `covered` is the line under those.
type Extras = {
	members: number,
	hasTitle: boolean,
	hasNote: boolean,
	credits: number,
	options: number,
	covered: string?,
}

local function atLeastPixels(size: number, pixels: number, scale: number): number
	return math.max(size, math.ceil(pixels / scale))
end

-- Every height on the plate is fixed, so whether it fits is known before it is drawn. When it does
-- not, the subtitle goes, the middle scrolls, then the badge goes, and the group and the buttons stay.
local function plateLayout(
	metrics: Layout.Metrics,
	available: number,
	earned: RunEarnings.Earned?,
	extras: Extras
): PlateLayout
	local maxWidth = metrics.room.X - 2 * ui.MARGIN
	local wide = maxWidth >= WIDE_MIN
	local sizes = if wide then SIDE_BY_SIDE else STACKED
	local stackedMax = if extras.members > 0 then STACKED_GROUP_MAX else STACKED_MAX
	local width = math.min(maxWidth, if wide then WIDE_MAX else stackedMax)
	local inner = width - 2 * sizes.pad - ACCENT_WIDTH

	local text = atLeastPixels(TEXT_SIZE, MIN_TEXT_PIXELS, metrics.scale)
	local touchTarget = if metrics.touch then math.ceil(MIN_TOUCH_PIXELS / metrics.scale) else 0
	local retryButton = math.max(RETRY_HEIGHT, touchTarget)
	local hubButton = if wide then retryButton else math.max(HUB_HEIGHT, touchTarget)
	local title = if extras.hasTitle then (if wide then 1 else 2) * (text + 4) else 0
	local group = if extras.members > 0 then ReplayPanel.height(extras.members, inner, text) else 0
	local note = if extras.hasNote then ReplayPanel.noteHeight(inner, text) else 0
	local blessingSizes: NextBlessings.Sizes = {
		wide = wide,
		width = inner,
		textSize = text,
		buttonHeight = math.max(BLESSING_HEIGHT, touchTarget),
		perRow = if wide then math.max(extras.options, 1) else 2,
	}
	local blessings = NextBlessings.height(extras.options, blessingSizes, extras.covered)

	-- Padding, badge, heading, divider and buttons, with the four gaps between those and the middle.
	local fixed = 2 * sizes.pad + BADGE_HEIGHT + sizes.heading + DIVIDER_HEIGHT + 4 * sizes.gap
	fixed += if wide then retryButton else retryButton + BUTTON_GAP + hubButton
	for _, height in ipairs({ title, group, note, blessings }) do
		if height > 0 then
			fixed += height + sizes.gap
		end
	end
	local content = contentHeight(wide, earned, extras.credits)
	-- In one row a phone cuts their names.
	if wide and extras.options >= TWO_ROW_OPTIONS then
		local inTwoRows = table.clone(blessingSizes)
		inTwoRows.perRow = math.ceil(extras.options / 2)
		local more = NextBlessings.height(extras.options, inTwoRows, extras.covered) - blessings
		if fixed + more + math.min(content, TWO_ROW_MIDDLE) <= available then
			blessingSizes = inTwoRows
			fixed += more
		end
	end
	local subtitle = sizes.subtitle + sizes.gap
	local hasSubtitle = fixed + subtitle + content <= available
	if hasSubtitle then
		fixed += subtitle
	end
	local hasBadge = fixed + StatRow.HEIGHT <= available
	if not hasBadge then
		fixed -= BADGE_HEIGHT + sizes.gap
	end
	local middle = math.min(content, math.max(available - fixed, StatRow.HEIGHT))
	return {
		sizes = sizes,
		wide = wide,
		width = width,
		inner = inner,
		height = fixed + middle,
		hasSubtitle = hasSubtitle,
		hasBadge = hasBadge,
		title = title,
		group = group,
		note = note,
		blessingSizes = blessingSizes,
		retryButton = retryButton,
		hubButton = hubButton,
		text = text,
		buttonText = atLeastPixels(BUTTON_TEXT_SIZE, MIN_TEXT_PIXELS, metrics.scale),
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
		credits = Blessings.credits(state),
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
		protocols = player.RunEarnedProtocols or 0,
		blessing = player.RunEarnedBlessing or 0,
		boost = player.RunEarnedBoost or 0,
		trial = player.RunEarnedTrial or 0,
		total = player.RunEarnedTotal,
	}
end

-- The charges to prepare. None without a ready profile, like the Cenizas.
local function readOptions(player: { [string]: any }): { Blessings.Option }
	if player.ProfileStatus ~= "ready" then
		return {}
	end
	return Blessings.options(
		Blessings.decodeCharges(player.BlessingCharges),
		Blessings.decodeArmed(player.BlessingsArmed)
	)
end

local function ResultStats(props: { stats: ResultMetrics, accent: Color3 }): any
	local stats = props.stats
	local function row(order: number, label: string, value: string, color: Color3?)
		return React.createElement(StatRow.Row, {
			order = order,
			label = label,
			value = value,
			color = color,
		})
	end
	local children: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, StatRow.GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Rooms = row(1, Text.t("result.rooms"), `{stats.roomsCleared} / {stats.totalRoomCount}`, props.accent),
		Time = row(2, Text.t("result.time"), formatDuration(stats.elapsed)),
		Kills = row(3, Text.t("result.kills"), Text.number(stats.kills)),
		Diff = row(4, Text.t("result.difficulty"), Text.t(`difficulty.{stats.diff.id}.short`), stats.diff.color),
		Style = row(
			5,
			Text.t("result.style"),
			`{StyleRank.letter(stats.styleAverage)} · {StyleRank.letter(stats.styleBest)}`
		),
	}
	for index, credit in ipairs(stats.credits) do
		children[`Credit_{index}`] = React.createElement("TextLabel", {
			LayoutOrder = STAT_ROWS + index,
			Size = UDim2.new(1, 0, 0, StatRow.HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 13,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = credit,
		})
	end
	return React.createElement("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, statsHeight(#stats.credits)),
		BackgroundTransparency = 1,
	}, children)
end

-- The badge, heading, the player's title when alone, subtitle and divider, as children of the
-- plate's list.
local function plateHeader(props: PlateProps): { [string]: any }
	local stats = props.stats
	local sizes = props.layout.sizes
	local floorTag = Text.msg("result.floor", {
		floor = string.format("%02d", stats.floor),
		floors = string.format("%02d", stats.floorCount),
	})

	return {
		Badge = if props.layout.hasBadge
			then React.createElement("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, BADGE_HEIGHT),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = props.accent,
				Text = Text.t(
					if props.isVictory then "result.badge.victory" else "result.badge.defeat",
					{ floor = floorTag }
				),
			})
			else nil,
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, sizes.heading),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = sizes.headingText,
			TextColor3 = ui.TEXT,
			Text = Text.t(if props.isVictory then "result.heading.victory" else "result.heading.defeat"),
		}),
		Title = if props.title
			then React.createElement("TextLabel", {
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 0, props.layout.title),
				BackgroundTransparency = 1,
				Font = ui.TITLE_FONT,
				TextSize = props.layout.text,
				TextColor3 = ui.GOLD_OLD,
				Text = `{props.title.name}{if props.layout.wide then " · " else "\n"}{props.title.line}`,
			})
			else nil,
		Subtitle = if props.layout.hasSubtitle
			then React.createElement("TextLabel", {
				LayoutOrder = 4,
				Size = UDim2.new(1, 0, 0, sizes.subtitle),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = 13,
				TextWrapped = true,
				TextColor3 = ui.MUTED,
				Text = if props.isVictory
					then (if stats.floorCount > 1
						then Text.t("result.subtitle.victory", { n = stats.floorCount })
						else Text.t("result.subtitle.oneFloor"))
					else Text.t("result.subtitle.defeat"),
			})
			else nil,
		Divider = React.createElement("Frame", {
			LayoutOrder = 5,
			Size = UDim2.new(1, 0, 0, DIVIDER_HEIGHT),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
	}
end

local function PlateMiddle(props: PlateProps): any
	local layout = props.layout
	local overflows = layout.content > layout.middle
	local stats = React.createElement(ResultStats, { stats = props.stats, accent = props.accent })
	local earnings = React.createElement(RunEarnings.Panel, {
		layoutOrder = 2,
		accent = props.accent,
		earned = props.earned,
		wallet = props.wallet,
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
		LayoutOrder = 6,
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
	local layout = props.layout
	local wide = layout.wide
	local again, leave = props.again, props.leave
	local mode = Scaled.useInput().mode
	-- A gamepad has the focus on this button, so its press answers in a group too.
	local hasPrompt = if mode == "gamepad" then again.enabled else props.keyConfirmsAgain
	return React.createElement("Frame", {
		LayoutOrder = 10,
		Size = UDim2.new(
			1,
			0,
			0,
			if wide then layout.retryButton else layout.retryButton + BUTTON_GAP + layout.hubButton
		),
		BackgroundTransparency = 1,
	}, {
		-- A button that cannot be pressed keeps the gamepad's focus and ignores the press: which one
		-- can be pressed changes while the group votes.
		Retry = React.createElement("TextButton", {
			Name = "RetryButton",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = if wide then UDim2.new(0.58, -BUTTON_GAP / 2, 1, 0) else UDim2.new(1, 0, 0, layout.retryButton),
			BackgroundColor3 = props.accent,
			BackgroundTransparency = if again.enabled then 0 else 0.45,
			BorderSizePixel = 0,
			AutoButtonColor = again.enabled,
			Font = ui.DISPLAY_FONT,
			TextSize = layout.buttonText,
			TextColor3 = if again.enabled then ui.INK else ui.TEXT,
			Text = if again.countdown
				then props.secondsLeft:map(function(seconds: number)
					-- The display font draws small, uneven digits.
					return `{again.label} · <font face="{ui.MONO_FONT.Name}">{seconds} s</font>`
				end)
				else again.label,
			RichText = true,
			ref = props.againRef,
			[React.Event.Activated] = props.onAgain,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Prompt = if hasPrompt
				then React.createElement(ui.InputGlyph, {
					action = "confirm",
					size = 18,
					anchorPoint = Vector2.new(1, 0.5),
					position = UDim2.new(1, -8, 0.5, 0),
				})
				else nil,
		}),
		ReturnHub = React.createElement("TextButton", {
			Name = "ReturnHubButton",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = if wide then UDim2.new(0.42, -BUTTON_GAP / 2, 1, 0) else UDim2.new(1, 0, 0, layout.hubButton),
			BackgroundColor3 = ui.STEEL,
			BackgroundTransparency = if leave.enabled then 0 else 0.45,
			BorderSizePixel = 0,
			AutoButtonColor = leave.enabled,
			Font = ui.DISPLAY_FONT,
			TextSize = layout.buttonText,
			TextColor3 = if leave.enabled then ui.TEXT else ui.MUTED,
			Text = leave.label,
			[React.Event.Activated] = props.onLeave,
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
	if #props.members > 0 then
		children.Group = React.createElement(ReplayPanel.Panel, {
			layoutOrder = 7,
			members = props.members,
			width = layout.inner,
			textSize = layout.text,
		})
	end
	if props.note then
		children.Note = React.createElement(ReplayPanel.Note, {
			layoutOrder = 8,
			text = props.note,
			width = layout.inner,
			textSize = layout.text,
		})
	end
	if #props.options > 0 then
		children.Blessings = React.createElement(NextBlessings.Panel, {
			layoutOrder = 9,
			options = props.options,
			covered = props.covered,
			sizes = layout.blessingSizes,
			canPress = props.canPress,
		})
	end
	children.Buttons = React.createElement(PlateButtons, props)

	return React.createElement(ui.Panel, {
		name = "RunResultPlate",
		size = UDim2.fromOffset(layout.width, layout.height),
		automaticSize = Enum.AutomaticSize.None,
		padding = layout.sizes.pad,
		accentColor = props.accent,
		accent = "left",
		accentWidth = ACCENT_WIDTH,
		strokeColor = props.accent,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.new(0.5, 0, 0, props.centerY),
	}, children)
end

local function titleOf(player: Player): Title?
	local id = player:GetAttribute(Attr.Player.RunTitle)
	if type(id) ~= "string" then
		return nil
	end
	local name, line = RunTitles.text(id)
	return { name = name, line = line }
end

local function readMembers(): { ReplayPanel.Member }
	local members: { ReplayPanel.Member } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local title = titleOf(player)
		table.insert(members, {
			userId = player.UserId,
			name = player.DisplayName,
			title = if title then title.name else "",
			choice = player:GetAttribute(Attr.Player.ReplayChoice) or "",
			trip = player:GetAttribute(Attr.Player.ReturnTrip) or "",
		})
	end
	table.sort(members, function(a, b)
		return a.userId < b.userId
	end)
	return members
end

-- Who would start the next run, for whose blessing fills each slot. As the server counts them
-- (`BlessingService`), and without those who chose the Lobby: they are gone before it starts.
local function readNextMembers(): { Blessings.Member }
	local members: { Blessings.Member } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local order = player:GetAttribute(Attr.Player.PartyOrder)
		if
			player:GetAttribute(Attr.Player.ReplayChoice) ~= "leave"
			and player:GetAttribute(Attr.Player.ReturnTrip) ~= "going"
		then
			table.insert(members, {
				userId = player.UserId,
				isLeader = player:GetAttribute(Attr.Player.PartyRole) == "leader",
				order = if type(order) == "number" then order else math.huge,
				armed = Blessings.decodeArmed(player:GetAttribute(Attr.Player.BlessingsArmed)),
				charges = Blessings.decodeCharges(player:GetAttribute(Attr.Player.BlessingCharges)),
			})
		end
	end
	return members
end

local function situationOf(members: { ReplayPanel.Member }, endsAt: any, leaveHeld: boolean): ReplayStore.Situation
	local situation: ReplayStore.Situation = {
		isGroup = #members > 1,
		choice = "",
		trip = "",
		endsAt = if type(endsAt) == "number" then endsAt else 0,
		othersGoing = false,
		leaveHeld = leaveHeld,
	}
	for _, member in ipairs(members) do
		if member.userId == Players.LocalPlayer.UserId then
			situation.choice = member.choice
			situation.trip = member.trip
		elseif member.trip == "going" then
			situation.othersGoing = true
		end
	end
	return situation
end

local function isOver(world: Instance): boolean
	local runState = world:GetAttribute(Attr.World.RunState)
	return runState == "victory" or runState == "defeat"
end

-- Whether a press on this screen counts now.
local function takesPress(world: Instance): boolean
	return isOver(world) and os.clock() - openedAt >= Config.UI_ARM_SECONDS
end

-- What a press goes by: the attributes as they are now, which the last render may not show yet.
local function situationNow(world: Instance): ReplayStore.Situation
	return situationOf(readMembers(), world:GetAttribute(Attr.World.ReplayEndsAt), ReplayStore.leaveHeldUntil() > 0)
end

local function pressAgain(world: Instance)
	if takesPress(world) and ReplayStore.again(situationNow(world)).enabled then
		SoundPlayer.play("uiClick")
		Remotes.RetryRun:FireServer()
	end
end

local function pressLeave(world: Instance)
	if takesPress(world) and ReplayStore.leave(situationNow(world)).enabled then
		ReplayStore.leavePressed(os.clock())
		SoundPlayer.play("uiClick")
		Remotes.ReturnToHub:FireServer()
	end
end

-- The pause of the leave button: it starts over when the server has the answer, and ends by itself.
local function useLeaveHold(choice: string): boolean
	local heldUntil: number = hooks.useAtom(ReplayStore.leaveHeldUntil)

	React.useEffect(function()
		if choice == "leave" then
			ReplayStore.leaveConfirmed(os.clock())
		end
	end, { choice })

	React.useEffect(function(): (() -> ())?
		if heldUntil == 0 then
			return nil
		end
		local thread = task.delay(math.max(heldUntil - os.clock(), 0), function()
			ReplayStore.releaseLeave(heldUntil)
		end)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { heldUntil })

	return heldUntil > 0
end

-- The seconds left to answer, as a binding.
local function useSecondsLeft(world: Instance): any
	local secondsLeft, setSecondsLeft = React.useBinding(Config.REPLAY_VOTE_SECONDS)
	hooks.useSignal(RunService.Heartbeat, function()
		local endsAt = world:GetAttribute(Attr.World.ReplayEndsAt)
		local left =
			ReplayStore.secondsLeft(if type(endsAt) == "number" then endsAt else 0, workspace:GetServerTimeNow())
		if left ~= secondsLeft:getValue() then
			setSecondsLeft(left)
		end
	end)
	return secondsLeft
end

-- With a gamepad, the main button has the focus as soon as the screen opens. `screen.start` takes it
-- back.
local function useFocus(world: Instance, isOpen: boolean, isCovered: () -> boolean): any
	local covered = hooks.useAtom(isCovered)
	local againRef = React.useRef(nil :: GuiObject?)
	local function focus()
		if isOver(world) and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not isCovered() then
			GuiService.SelectedObject = againRef.current
		end
	end
	React.useEffect(focus, { isOpen })
	-- It opened under the settings window, which has just closed.
	React.useEffect(function()
		if not GuiService.SelectedObject then
			focus()
		end
	end, { covered })
	-- A gamepad picked up with the screen already open.
	hooks.useSignal(preferredInputChanged, focus)
	return againRef
end

local function RunResult(props: { world: Instance, isCovered: () -> boolean }): any
	local world = props.world
	local metrics = Scaled.useLayout()
	local state = hooks.useAttributes(world, RESULT_ATTRIBUTES)
	local player = hooks.useAttributes(Players.LocalPlayer, PLAYER_ATTRIBUTES)
	local members = hooks.usePlayers(MEMBER_ATTRIBUTES, readMembers)
	local nextMembers = hooks.usePlayers(NEXT_MEMBER_ATTRIBUTES, readNextMembers)
	local leaveHeld = useLeaveHold(situationOf(members, 0, false).choice)
	local secondsLeft = useSecondsLeft(world)
	local runState = state.RunState
	local isOpen = runState == "victory" or runState == "defeat"
	local againRef = useFocus(world, isOpen, props.isCovered)

	if not isOpen then
		return nil
	end

	local isVictory = runState == "victory"
	local accent = if isVictory then ui.VITAL else ui.STRIKE
	local earned = readEarned(player)
	-- The backdrop covers the touch controls, so the thumbstick band is free: only the top bar is out.
	local available = metrics.room.Y - Layout.inset()
	local situation = situationOf(members, state.ReplayEndsAt, leaveHeld)
	local rows = if situation.isGroup then members else {}
	local title = if situation.isGroup then nil else titleOf(Players.LocalPlayer)
	local note = ReplayStore.note(situation)
	local stats = readResultMetrics(state, player)
	local options = readOptions(player)
	-- A phone has no room for both lines, and the note is about what is happening now.
	local covered = if #options > 0 and not note
		then Blessings.coveredText(nextMembers, Players.LocalPlayer.UserId)
		else nil

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.22,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
			-- It only stops the clicks: a gamepad has nothing to do on it.
			Selectable = false,
		}),
		Plate = React.createElement(RunResultPlate, {
			layout = plateLayout(metrics, available, earned, {
				members = #rows,
				hasTitle = title ~= nil,
				hasNote = note ~= nil,
				credits = #stats.credits,
				options = #options,
				covered = covered,
			}),
			centerY = Layout.inset() + available / 2,
			isVictory = isVictory,
			accent = accent,
			stats = stats,
			earned = earned,
			wallet = if type(player.Currency) == "number" then player.Currency else 0,
			title = title,
			members = rows,
			note = note,
			options = options,
			covered = covered,
			canPress = function()
				return takesPress(world)
			end,
			again = ReplayStore.again(situation),
			keyConfirmsAgain = ReplayStore.confirmsAgain(situation),
			leave = ReplayStore.leave(situation),
			secondsLeft = secondsLeft,
			againRef = againRef,
			onAgain = function()
				pressAgain(world)
			end,
			onLeave = function()
				pressLeave(world)
			end,
		}),
	})
end

local screen = {}

-- `isCovered` says whether the settings window is open over this screen: the keys are then that window's.
function screen.start(deps: { isCovered: () -> boolean }): UI.Screen
	local world = workspace:WaitForChild("World")
	local gui: ScreenGui? = nil

	local function hasFocus(): boolean
		local focused = GuiService.SelectedObject
		return gui ~= nil and focused ~= nil and focused:IsDescendantOf(gui)
	end

	world:GetAttributeChangedSignal(Attr.World.RunState):Connect(function()
		if isOver(world) then
			openedAt = os.clock()
		elseif hasFocus() then
			-- Before React takes the focused button away.
			GuiService.SelectedObject = nil
		end
	end)

	ContextActionService:BindActionAtPriority("RunResultRetry", function(_, inputState: Enum.UserInputState)
		if not isOver(world) then
			return Enum.ContextActionResult.Pass
		end
		-- The key presses the focused button, which Roblox does by itself, on this screen or another.
		if GuiService.SelectedObject then
			return Enum.ContextActionResult.Pass
		end
		if deps.isCovered() then
			return Enum.ContextActionResult.Sink
		end
		if inputState == Enum.UserInputState.Begin and ReplayStore.confirmsAgain(situationNow(world)) then
			pressAgain(world)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.Return, Enum.KeyCode.ButtonA)

	local mounted = UI.mount("RunResult", function()
		return React.createElement(RunResult, { world = world, isCovered = deps.isCovered })
	end, { displayOrder = 55 })
	gui = mounted.gui
	return mounted
end

return screen
