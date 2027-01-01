--!strict
--[[
	The result of a run (plans/gdd/ui.md, RunResult; ui-mockups/design/run-result.html): how it went
	(`RunSummary`), what it paid (`RunEarnings`), the squad and its votes (`ReplayPanel`), the charges to
	prepare for the next run (`NextBlessings`), and the two answers to what comes next:
	`Remotes.RetryRun` and `Remotes.ReturnToHub`. In a group those are votes. What each state says is
	`ReplayStore`'s, and how tall each part is, `ResultPlan`'s.

	Visible only while `World.RunState` is `"victory"` or `"defeat"`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Blessings = require(Shared.features.monetization.Blessings)
local ResultPlan = require(Shared.features.run.ResultPlan)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ReplayStore = require(Client.features.run.stores.ReplayStore)
local MomentParts = require(Client.features.run.ui.MomentParts)
local NextBlessings = require(Client.features.run.ui.NextBlessings)
local ReplayPanel = require(Client.features.run.ui.ReplayPanel)
local ResultRead = require(Client.features.run.ui.ResultRead)
local RunEarnings = require(Client.features.run.ui.RunEarnings)
local RunSummary = require(Client.features.run.ui.RunSummary)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local SPACE = Theme.SPACE
local create = React.createElement

local WORLD_ATTRIBUTES = {
	Attr.World.RunState,
	Attr.World.Floor,
	Attr.World.FloorCount,
	Attr.World.RoomsCleared,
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

type Props = { world: Instance, isCovered: () -> boolean }

local function isOver(world: Instance): boolean
	local runState = world:GetAttribute(Attr.World.RunState)
	return runState == "victory" or runState == "defeat"
end

-- What a press goes by: the attributes as they are now, which the last render may not show yet.
local function situationNow(world: Instance): ReplayStore.Situation
	return ResultRead.situation(
		ResultRead.members(),
		world:GetAttribute(Attr.World.ReplayEndsAt),
		ReplayStore.leaveHeldUntil() > 0
	)
end

local function pressAgain(world: Instance)
	if isOver(world) and ReplayStore.again(situationNow(world)).enabled then
		Remotes.RetryRun:FireServer()
	end
end

local function pressLeave(world: Instance)
	if isOver(world) and ReplayStore.leave(situationNow(world)).enabled then
		ReplayStore.leavePressed(os.clock())
		Remotes.ReturnToHub:FireServer()
	end
end

local function pressBlessing(world: Instance, id: string)
	if not isOver(world) then
		return
	end
	local player = Players.LocalPlayer
	for _, option in
		ResultRead.options({
			[Attr.Player.ProfileStatus] = player:GetAttribute(Attr.Player.ProfileStatus),
			[Attr.Player.BlessingCharges] = player:GetAttribute(Attr.Player.BlessingCharges),
			[Attr.Player.BlessingsArmed] = player:GetAttribute(Attr.Player.BlessingsArmed),
		})
	do
		if option.id == id then
			Remotes.ArmBlessing:FireServer(option.slot, if option.isArmed then "" else id)
		end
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
		local thread = task.delay(math.max(heldUntil - os.clock(), 0), ReplayStore.releaseLeave, heldUntil)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { heldUntil })

	return heldUntil > 0
end

-- The seconds left to answer: it renders once a second, and not at all without a vote.
local function useSecondsLeft(world: Instance): number
	local function read(): number
		local endsAt = world:GetAttribute(Attr.World.ReplayEndsAt)
		return ReplayStore.secondsLeft(if type(endsAt) == "number" then endsAt else 0, workspace:GetServerTimeNow())
	end
	local left, setLeft = React.useState(read)
	local shown = React.useRef(left)
	hooks.useSignal(RunService.Heartbeat, function()
		local now = read()
		if now ~= shown.current then
			shown.current = now
			setLeft(now)
		end
	end)
	return left
end

local function line(name: string, order: number, text: string, color: Color3): any
	return create(Kit.Text, {
		name = name,
		role = "BODY",
		text = text,
		color = color,
		alignment = Enum.TextXAlignment.Center,
		isTruncated = true,
		layoutOrder = order,
	})
end

local function subtitle(isVictory: boolean, floorCount: number): string
	if not isVictory then
		return Text.t("result.subtitle.defeat")
	end
	return if floorCount > 1
		then Text.t("result.subtitle.victory", { n = floorCount })
		else Text.t("result.subtitle.oneFloor")
end

local function eyebrow(isVictory: boolean, summary: RunSummary.Summary): string
	return Text.t(if isVictory then "result.badge.victory" else "result.badge.defeat", {
		floor = Text.msg("result.floor", {
			floor = string.format("%02d", summary.floor),
			floors = string.format("%02d", summary.floorCount),
		}),
	})
end

-- A share of a line with a gap of XL between its two halves.
local function share(of: number): UDim
	return UDim.new(of, -math.ceil(SPACE.XL * of))
end

-- What the plan needs to know of this screen.
local function screenOf(metrics: Layout.Metrics, hasNote: boolean): ResultPlan.Screen
	local isPortrait = metrics.compact and metrics.room.X < metrics.room.Y
	local room = Kit.momentRoom(metrics, Layout.inset(), {
		hasEyebrow = not metrics.compact,
		-- It wraps on a phone held upright.
		reasonLines = if not hasNote then 0 elseif isPortrait then 2 else 1,
		hasSecondary = true,
	})
	local labelLine = Kit.textLine("LABEL", metrics)
	return {
		isCompact = metrics.compact,
		isPortrait = isPortrait,
		height = room.Y,
		label = labelLine,
		body = Kit.textLine("BODY", metrics),
		fact = Kit.factHeight(metrics),
		row = Kit.rowHeight(metrics.touch),
		hairline = Theme.HAIRLINE,
		space = SPACE,
	}
end

type MiddleProps = {
	plan: ResultPlan.Plan,
	summary: RunSummary.Summary,
	earned: RunEarnings.Earned?,
	tone: Color3,
	squad: { ReplayPanel.Member },
	metrics: Layout.Metrics,
	-- The blessings, when they scroll with the facts.
	inside: { [string]: any }?,
}

-- The facts, which scroll when they do not fit, over what was earned.
local function facts(props: MiddleProps, width: UDim): any
	local plan = props.plan
	local full = UDim.new(1, 0)
	local column = if plan.isStacked then full else share(1 / 2)
	local gap = if plan.isStacked then SPACE.L else SPACE.XL
	return create(Kit.Stack, { name = "FactsSide", gap = SPACE.XS, width = width, layoutOrder = 1 }, {
		Facts = create(MomentParts.Scroll, {
			name = "Facts",
			height = plan.facts,
			isScrolling = plan.isScrolling,
			isSelectable = plan.isScrolling and not plan.isInside,
			sidePad = if plan.isInside then SPACE.S else nil,
			layoutOrder = 1,
		}, {
			Everything = create(Kit.Stack, { gap = SPACE.L }, {
				Lists = create(Kit.Stack, {
					isHorizontal = not plan.isStacked,
					vertical = Enum.VerticalAlignment.Top,
					gap = gap,
					width = full,
					layoutOrder = 1,
				}, {
					Summary = RunSummary.Column({
						summary = props.summary,
						tone = props.tone,
						hasHead = plan.hasSummaryHead,
						width = column,
						layoutOrder = 1,
					}),
					Ashes = RunEarnings.Column({
						earned = props.earned,
						hasTotal = not plan.isTotalPinned,
						width = column,
						layoutOrder = 2,
					}),
				}),
				Blessings = if props.inside then create(Kit.Stack, { layoutOrder = 2 }, props.inside) else nil,
			}),
		}),
		-- As wide as what scrolls, so its number is under the others.
		Pinned = if plan.isTotalPinned and props.earned
			then create(Kit.Stack, {
				name = "Pinned",
				horizontal = Enum.HorizontalAlignment.Right,
				width = UDim.new(1, -MomentParts.BAR_ROOM),
				layoutOrder = 2,
			}, { Total = RunEarnings.Total({ earned = props.earned, width = column }) })
			else nil,
	})
end

-- The facts, and the squad, which never scrolls.
local function middle(props: MiddleProps): any
	local plan = props.plan
	local isColumn = plan.isPortrait
	local full = UDim.new(1, 0)
	local squadShare = if plan.isCompact then 1 / 2 else 1 / 3
	local isAlone = isColumn or not plan.isGroup
	return create(Kit.Stack, {
		name = "Middle",
		isHorizontal = not isColumn,
		vertical = Enum.VerticalAlignment.Top,
		gap = if isColumn then SPACE.L else SPACE.XL,
		size = UDim2.new(1, 0, 0, plan.middle),
		layoutOrder = 3,
	}, {
		Facts = facts(props, if isAlone then full else share(1 - squadShare)),
		Squad = if plan.isGroup
			then ReplayPanel.Squad({
				members = props.squad,
				isCompact = plan.isCompact,
				metrics = props.metrics,
				width = if isAlone then full else share(squadShare),
				gap = plan.squadGap,
				layoutOrder = 2,
			})
			else nil,
	})
end

-- The charges to prepare, and the line that says whose count.
local function blessings(
	plan: ResultPlan.Plan,
	options: { Blessings.Option },
	covered: string?,
	rowHeight: number,
	onToggle: (id: string) -> ()
): { [string]: any }
	return {
		NextBlessings = if #options > 0
			then NextBlessings.Panel({
				options = options,
				columns = plan.columns,
				isBeside = plan.isBeside,
				rowHeight = rowHeight,
				onToggle = onToggle,
				layoutOrder = 4,
			})
			else nil,
		Covered = if covered and plan.hasCovered
			then create(Kit.Text, {
				name = "Covered",
				role = "LABEL",
				text = covered,
				color = Theme.MUTED,
				alignment = Enum.TextXAlignment.Center,
				size = UDim2.fromScale(1, 0),
				automaticSize = Enum.AutomaticSize.Y,
				layoutOrder = 5,
			})
			else nil,
	}
end

-- What the moment says between its headline and its buttons, and how wide that makes it.
local function useContent(
	props: Props,
	members: { ReplayPanel.Member },
	note: string?
): ({ [string]: any }, { eyebrow: string?, width: number, tone: Color3, isVictory: boolean })
	local metrics = Scaled.useLayout()
	local world = hooks.useAttributes(props.world, WORLD_ATTRIBUTES)
	local player = hooks.useAttributes(Players.LocalPlayer, PLAYER_ATTRIBUTES)
	local nextMembers = hooks.usePlayers(ResultRead.NEXT_MEMBER_ATTRIBUTES, ResultRead.nextMembers)
	local toggle = React.useCallback(function(id: string)
		pressBlessing(props.world, id)
	end, { props.world })

	local isVictory = world.RunState == "victory"
	local tone = if isVictory then Theme.VITAL else Theme.DANGER
	local summary = RunSummary.read(world, player)
	local earned = RunEarnings.read(player)
	local options = ResultRead.options(player)
	local squad = if #members > 1 then members else {}
	local ownTitle = if #members > 1 then nil else ResultRead.ownTitle()
	-- A phone has no room for both lines, and the note is about what is happening now.
	local covered = if #options > 0 and not note
		then Blessings.coveredText(nextMembers, Players.LocalPlayer.UserId)
		else nil
	local plan = ResultPlan.of({
		members = #squad,
		credits = #summary.credits,
		earnedLines = if earned then #earned.lines else nil,
		hasOwnTitle = ownTitle ~= nil,
		options = #options,
		isCovered = covered ~= nil,
	}, screenOf(metrics, note ~= nil))
	local next = blessings(plan, options, covered, Kit.rowHeight(metrics.touch), toggle)

	return {
		OwnTitle = if ownTitle then line("OwnTitle", 1, ownTitle, Theme.GOLD_OLD) else nil,
		Subtitle = if plan.hasSubtitle
			then line("Subtitle", 2, subtitle(isVictory, summary.floorCount), Theme.PARCHMENT)
			else nil,
		Middle = middle({
			plan = plan,
			summary = summary,
			earned = earned,
			tone = tone,
			squad = squad,
			metrics = metrics,
			inside = if plan.isInside then next else nil,
		}),
		NextBlessings = if plan.isInside then nil else next.NextBlessings,
		Covered = if plan.isInside then nil else next.Covered,
	}, {
		-- A phone has no height for it: the rooms say how far it went.
		eyebrow = if plan.isCompact then nil else eyebrow(isVictory, summary),
		width = if plan.isGroup then Theme.WINDOW_WIDTH else Theme.MOMENT_WIDTH,
		tone = tone,
		isVictory = isVictory,
	}
end

type TimedProps = { world: Instance, again: ReplayStore.Button, moment: { [string]: any }, children: any? }

-- The moment, and the seconds on its primary. Apart, so that a second renders the button and not what
-- `ResultMoment` says between the headline and it.
local function TimedMoment(props: TimedProps)
	local secondsLeft = useSecondsLeft(props.world)
	local moment = table.clone(props.moment)
	moment.primary = table.clone(moment.primary)
	moment.primary.text = if props.again.countdown then `{props.again.label} · {secondsLeft} s` else props.again.label
	return create(Kit.Moment, moment :: any, props.children)
end

local function ResultMoment(props: Props)
	local world = props.world
	local input = Scaled.useInput()
	local isCovered: boolean = hooks.useAtom(props.isCovered)
	local endsAt = hooks.useAttribute(world, Attr.World.ReplayEndsAt)
	local members = hooks.usePlayers(ResultRead.MEMBER_ATTRIBUTES, ResultRead.members)
	local leaveHeld = useLeaveHold(ResultRead.situation(members, 0, false).choice)
	local situation = ResultRead.situation(members, endsAt, leaveHeld)
	local note = ReplayStore.note(situation)
	local content, look = useContent(props, members, note)
	local confirmsAgain = ReplayStore.confirmsAgain(situation)
	-- The focus starts here even when it cannot be pressed, and never on the way out.
	local againRef = React.useRef(nil :: GuiObject?)
	local onAgain = React.useCallback(function()
		pressAgain(world)
	end, { world })
	local onLeave = React.useCallback(function()
		pressLeave(world)
	end, { world })

	local again, leave = ReplayStore.again(situation), ReplayStore.leave(situation)
	return create(Scaled.Frame, nil, {
		Moment = create(TimedMoment, {
			world = world,
			again = again,
			moment = {
				name = "RunResult",
				eyebrow = look.eyebrow,
				title = Text.t(if look.isVictory then "result.heading.victory" else "result.heading.defeat"),
				tone = look.tone,
				hasCrest = true,
				width = look.width,
				isCovered = isCovered,
				-- Whoever was fighting as the run ended would answer without having read it.
				armSeconds = Config.UI_ARM_SECONDS,
				startRef = againRef,
				reason = note,
				reasonTone = if situation.trip == "failed" then Theme.EMBER else Theme.MUTED,
				primary = {
					name = "RetryButton",
					isBusy = not again.enabled,
					-- Only alone: in a group it would take back a "leave" already given.
					isEnterBound = confirmsAgain,
					glyph = if confirmsAgain and input.mode == "keyboard" then "confirm" else nil,
					buttonRef = againRef,
					onActivated = onAgain,
				},
				secondary = {
					name = "ReturnHubButton",
					text = leave.label,
					isBusy = not leave.enabled,
					onActivated = onLeave,
				},
			},
		}, content),
	})
end

local function RunResult(props: Props): any
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	return if runState == "victory" or runState == "defeat" then create(ResultMoment, props) else nil
end

local screen = {}

-- `isCovered` says whether the settings window is open over this screen: the keys are then that window's.
function screen.start(deps: { isCovered: () -> boolean }): UI.Screen
	local world = workspace:WaitForChild("World")
	return UI.mount("RunResult", function()
		return create(RunResult, { world = world, isCovered = deps.isCovered })
	end, { layer = "MOMENT" })
end

return screen
