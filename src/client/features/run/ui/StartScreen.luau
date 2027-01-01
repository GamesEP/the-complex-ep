--!strict
--[[
	The start screen (plans/gdd/ui.md; ui-mockups/design/start-screen.html): the difficulty, what it
	multiplies, what everyone starts with, and the button that begins the run. A `Kit.Moment`, which takes
	Enter and the gamepad's focus for that button.

	Visible only while `World.RunState == "preparing"`.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local MomentParts = require(Client.features.run.ui.MomentParts)
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local SettingsButton = require(Client.ui.SettingsButton)
local hooks = require(Client.ui.hooks)
local Keys = require(Client.ui.kit.Keys)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

-- How long the button waits for the server before it can be pressed again.
local PENDING_SECONDS = 6
-- Over everything the moment draws.
local SETTINGS_ABOVE = 20

local FIGURES = { "count", "damage", "speed", "health" }

type Body = { tier: string, metrics: Layout.Metrics, isPortrait: boolean }

local function words(name: string, order: number, text: string, color: Color3?): any
	return create(Kit.Text, {
		name = name,
		role = "BODY",
		text = text,
		color = color,
		alignment = Enum.TextXAlignment.Center,
		size = UDim2.fromScale(1, 0),
		automaticSize = Enum.AutomaticSize.Y,
		layoutOrder = order,
	})
end

local function choose(id: string)
	Remotes.ChooseDifficulty:FireServer(id)
end

local function difficultyChoices(body: Body): any
	local options: { Kit.Tab } = {}
	for _, id in Config.DIFFICULTY_ORDER do
		table.insert(options, { id = id, label = Text.t(`difficulty.{id}.short`) })
	end
	return create(Kit.Choices, {
		name = "Difficulty",
		options = options,
		selected = body.tier,
		onSelect = choose,
		columns = if body.isPortrait then 2 else nil,
		layoutOrder = 3,
	})
end

local function figures(body: Body): any
	local values = Difficulty.figures(body.tier)
	-- On numbers this large the colour can be read; the sentence over them is too small for the red one.
	local tone = Difficulty.get(body.tier).color
	local children: { [string]: any } = {}
	for index, id in FIGURES do
		children[id] = create(Kit.Stat, {
			name = `Figure_{id}`,
			value = `×{Text.number((values :: any)[id])}`,
			label = Text.t(`start.figure.{id}`),
			tone = tone,
			layoutOrder = index,
		})
	end
	return create(Kit.Grid, {
		name = "Figures",
		columns = #FIGURES,
		gap = Theme.SPACE.S,
		cellHeight = Kit.textLine("DATA_L", body.metrics) + Theme.SPACE.XXS + Kit.textLine("LABEL", body.metrics),
		layoutOrder = 5,
	}, children)
end

-- A phone held sideways has no room for the headings nor the advice.
local function startBody(body: Body): { [string]: any }
	local isRoomy = not body.metrics.compact or body.isPortrait
	return {
		Intro = words("Intro", 1, Text.t("start.intro"), Theme.PARCHMENT),
		DifficultyHead = if isRoomy
			then create(Kit.Section, { name = "DifficultyHead", title = Text.t("start.difficulty"), layoutOrder = 2 })
			else nil,
		Difficulty = difficultyChoices(body),
		DifficultyWords = words("DifficultyWords", 4, Text.t(`difficulty.{body.tier}.description`)),
		Figures = figures(body),
		KitHead = if isRoomy
			then create(Kit.Section, { name = "KitHead", title = Text.t("start.kit"), layoutOrder = 6 })
			else nil,
		KitStats = words(
			"KitStats",
			7,
			Text.t("start.kit.stats", { health = Config.PLAYER_MAX_HEALTH, speed = Config.MOVE_SPEED })
		),
		KitTips = if isRoomy then words("KitTips", 8, Text.t("start.kit.tips"), Theme.MUTED) else nil,
	}
end

local function cycle(world: Instance, delta: number)
	local order = Config.DIFFICULTY_ORDER
	local index = table.find(order, world:GetAttribute(Attr.World.Difficulty))
		or table.find(order, Config.DEFAULT_DIFFICULTY)
		or 1
	choose(order[(index - 1 + delta) % #order + 1])
end

-- The D-pad changes the difficulty from the start button, which has nothing at its sides. From anywhere
-- else it moves the focus.
local function useDpad(world: Instance, isLive: boolean, startRef: any)
	React.useEffect(function(): (() -> ())?
		if not isLive then
			return nil
		end
		local function bind(name: string, key: Enum.KeyCode, delta: number)
			ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
				local focused = GuiService.SelectedObject
				if focused and focused ~= startRef.current then
					return Enum.ContextActionResult.Pass
				end
				if state == Enum.UserInputState.Begin then
					SoundPlayer.play("uiClick")
					cycle(world, delta)
				end
				return Enum.ContextActionResult.Sink
			end, false, Keys.MODAL, key)
		end
		bind("StartRunPadPrevious", Enum.KeyCode.DPadLeft, -1)
		bind("StartRunPadNext", Enum.KeyCode.DPadRight, 1)
		return function()
			ContextActionService:UnbindAction("StartRunPadPrevious")
			ContextActionService:UnbindAction("StartRunPadNext")
		end
	end, { isLive })
end

type Props = { world: Instance, onOpenControls: () -> (), isCovered: () -> boolean }

local function StartMoment(props: Props)
	local world = props.world
	local metrics = Scaled.useLayout()
	local input = Scaled.useInput()
	local difficulty = hooks.useAttribute(world, Attr.World.Difficulty)
	local isCovered: boolean = hooks.useAtom(props.isCovered)
	local isPending, setPending = React.useState(false)
	local startRef = React.useRef(nil :: GuiObject?)

	React.useEffect(function(): (() -> ())?
		if not isPending then
			return nil
		end
		local thread = task.delay(PENDING_SECONDS, setPending, false)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { isPending })

	local start = React.useCallback(function()
		setPending(true)
		Remotes.StartRun:FireServer()
	end, {})
	local isLive = not isCovered
	-- Held while the settings window is over this screen too: they are not the fight's yet.
	Keys.use("StartRunAttackKey", Enum.KeyCode.J, Keys.MODAL, if isLive and not isPending then start else nil, true)
	Keys.use(
		"StartRunPrevious",
		Enum.KeyCode.Left,
		Keys.MODAL,
		if isLive
			then function()
				cycle(world, -1)
			end
			else nil,
		true
	)
	Keys.use(
		"StartRunNext",
		Enum.KeyCode.Right,
		Keys.MODAL,
		if isLive
			then function()
				cycle(world, 1)
			end
			else nil,
		true
	)
	useDpad(world, isLive, startRef)

	local children = startBody({
		tier = Difficulty.get(difficulty).id,
		metrics = metrics,
		isPortrait = metrics.compact and metrics.room.X < metrics.room.Y,
	})
	local margin = if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	return create(Scaled.Frame, nil, {
		Moment = create(Kit.Moment, {
			name = "StartPanel",
			eyebrow = Text.t("start.eyebrow", { floors = Config.FLOORS_PER_RUN, rooms = Config.ROOMS_PER_FLOOR }),
			title = Text.t("start.title"),
			hasCrest = true,
			cornerRoom = SettingsButton.size(metrics.touch),
			isCovered = isCovered,
			startRef = startRef,
			primary = {
				name = "StartRunButton",
				text = Text.t(if isPending then "start.going" else "start.go"),
				isBusy = isPending,
				glyph = if input.mode == "keyboard" then "confirm" :: "confirm" else nil,
				buttonRef = startRef,
				onActivated = start,
			} :: Kit.ButtonProps,
		}, {
			Body = if metrics.compact
				then create(MomentParts.Scroll, {
					name = "StartBody",
					height = Kit.momentRoom(metrics, Layout.inset(), { hasEyebrow = true }).Y,
					sidePad = Theme.SPACE.S,
				}, { Lines = create(Kit.Stack, nil, children) })
				else create(Kit.Stack, { name = "StartBody" }, children),
		}),
		-- Where the HUD and the Lobby have it.
		Settings = create(SettingsButton.Button, {
			size = SettingsButton.size(metrics.touch),
			anchorPoint = Vector2.xAxis,
			position = UDim2.new(1, -margin, 0, Layout.inset() + margin),
			zIndex = SETTINGS_ABOVE,
			onActivated = props.onOpenControls,
		}),
	})
end

local function StartScreen(props: Props): any
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	return if runState == nil or runState == "preparing" then create(StartMoment, props) else nil
end

local screen = {}

-- `isCovered` says whether the settings window is open over this screen: the keys are then that window's.
function screen.start(deps: { onOpenControls: () -> (), isCovered: () -> boolean }): UI.Screen
	local world = workspace:WaitForChild("World")
	return UI.mount("StartScreen", function()
		return create(StartScreen, {
			world = world,
			onOpenControls = deps.onOpenControls,
			isCovered = deps.isCovered,
		})
	end, { layer = "MOMENT" })
end

return screen
