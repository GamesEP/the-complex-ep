--!strict
--[[
	How tall each part of the run's result is (docs/run.md, "What fits on the result"): the facts take what
	the rest leaves and scroll when that is not enough, and the squad and the buttons are always in sight.
	Pure: how tall a line of each kind is, and how much the moment leaves, come from `RunResult`.
	ui-mockups/design/run-result.html does the same sums.
]]

local ResultPlan = {}

ResultPlan.STAT_LINES = 5

-- What this result has to say. 0 or false is what it does not.
export type Content = {
	members: number,
	credits: number,
	-- Lines of Cenizas over the total. nil when the run was not saved.
	earnedLines: number?,
	hasOwnTitle: boolean,
	options: number,
	isCovered: boolean,
}

export type Screen = {
	isCompact: boolean,
	isPortrait: boolean,
	-- What the moment leaves between its headline and its buttons (`Kit.momentRoom`).
	height: number,
	-- One line of each kind of text, and a row that is pressed.
	label: number,
	body: number,
	fact: number,
	row: number,
	hairline: number,
	space: { XXS: number, XS: number, S: number, M: number, L: number },
}

-- What a low screen goes without, in the order it goes.
type Shown = { hasSubtitle: boolean, hasCovered: boolean, isInside: boolean, squadGap: number }

export type Plan = {
	isCompact: boolean,
	isPortrait: boolean,
	isGroup: boolean,
	-- The two lists of facts one under the other.
	isStacked: boolean,
	hasSummaryHead: boolean,
	hasSubtitle: boolean,
	hasCovered: boolean,
	-- The blessings are the last of what scrolls, and not under it.
	isInside: boolean,
	-- Between two teammates.
	squadGap: number,
	-- Their heading is at their left, and not over them.
	isBeside: boolean,
	columns: number,
	-- Of the facts and the squad together, and of the part of the facts that scrolls.
	middle: number,
	facts: number,
	isScrolling: boolean,
	-- What was earned stands under what scrolls.
	isTotalPinned: boolean,
}

type Line = { top: number, height: number }

local function headHeight(screen: Screen): number
	return screen.label + screen.space.XS + screen.hairline + screen.space.S
end

local function squadHeight(members: number, screen: Screen, gap: number): number
	if members == 0 then
		return 0
	elseif screen.isCompact then
		return members * screen.body + (members - 1) * gap
	end
	return headHeight(screen) + members * screen.row + (members - 1) * gap
end

local function pinnedHeight(content: Content, screen: Screen): number
	return if content.earnedLines then 2 * screen.space.XS + screen.hairline + screen.fact else 0
end

local function columnsOf(content: Content, screen: Screen, isInside: boolean): number
	return if isInside or screen.isPortrait then 2 else math.max(content.options, 2)
end

-- Of the options and their heading, without the line under them.
local function optionsHeight(content: Content, screen: Screen, isInside: boolean): number
	if screen.isCompact and not screen.isPortrait and not isInside then
		return screen.row
	end
	local lines = math.ceil(content.options / columnsOf(content, screen, isInside))
	return headHeight(screen) + lines * screen.row + (lines - 1) * screen.space.M
end

-- The line under them wraps where it has little width.
local function coveredHeight(screen: Screen, isInside: boolean): number
	return screen.space.S + (if isInside or screen.isPortrait then 2 else 1) * screen.label
end

-- Everything `RunResult` puts there but the middle, each with its gap.
local function aroundHeight(content: Content, shown: Shown, screen: Screen): number
	local gap = screen.space.S
	local height = 0
	height += if content.hasOwnTitle then screen.body + gap else 0
	height += if shown.hasSubtitle then screen.body + gap else 0
	if content.options > 0 and not shown.isInside then
		height += optionsHeight(content, screen, false) + gap
		height += if shown.hasCovered then coveredHeight(screen, false) else 0
	end
	return height
end

-- Adds a list of facts to `lines`, from `top` down. Returns where it ends.
local function addList(lines: { Line }, top: number, heights: { number }, gap: number): number
	local y = top
	for index, height in heights do
		y += if index > 1 then gap else 0
		table.insert(lines, { top = y, height = height })
		y += height
	end
	return y
end

-- Every line of what scrolls, and how tall it all is.
local function factsOf(content: Content, screen: Screen, isStacked: boolean, hasHead: boolean, isTotalPinned: boolean)
	local gap = screen.space.XS
	local stats = table.create(ResultPlan.STAT_LINES + content.credits, screen.fact)
	local ashes: { number }
	if content.earnedLines then
		ashes = table.create(content.earnedLines, screen.fact)
		table.insert(ashes, screen.hairline)
		if not isTotalPinned then
			table.insert(ashes, screen.fact)
		end
		-- The balance.
		table.insert(ashes, screen.fact)
	else
		-- A sentence of up to two lines.
		ashes = { 2 * screen.body }
	end
	local head = headHeight(screen)
	local lines: { Line } = {}
	local summaryEnd = addList(lines, if hasHead then head else 0, stats, gap)
	if isStacked then
		return lines, addList(lines, summaryEnd + screen.space.L + head, ashes, gap)
	end
	-- Side by side, the longer one says where to cut.
	local other: { Line } = {}
	local ashesEnd = addList(other, head, ashes, gap)
	return if ashesEnd > summaryEnd then other else lines, math.max(summaryEnd, ashesEnd)
end

-- As far down as `room` lets, but through the middle of a line, which says that there is more.
local function cutAt(lines: { Line }, room: number, hairline: number): number
	local cut = 0
	for _, line in lines do
		local middle = math.floor(line.top + line.height / 2)
		if middle <= room and line.height > hairline then
			cut = math.max(cut, middle)
		end
	end
	return if cut > 0 then cut else math.max(room, 0)
end

function ResultPlan.of(content: Content, screen: Screen): Plan
	local isCompact, isPortrait = screen.isCompact, screen.isPortrait
	local isGroup = content.members > 0
	local isStacked = isCompact and (isGroup or isPortrait)
	local hasSummaryHead = not (isCompact and isGroup)
	local squadGap = if isCompact then screen.space.XS else screen.space.S
	local under = if isPortrait and isGroup then screen.space.L + squadHeight(content.members, screen, squadGap) else 0
	local beside = if isPortrait then 0 else squadHeight(content.members, screen, squadGap)
	local pinned = pinnedHeight(content, screen)

	local lines, whole = factsOf(content, screen, isStacked, hasSummaryHead, false)
	-- The squad whole, and at least a fact and a half over the total.
	local least = under + math.max(beside, math.min(whole, pinned + cutAt(lines, lines[2].top + screen.fact, 0)))
	local shown: Shown =
		{ hasSubtitle = not isCompact, hasCovered = content.isCovered, isInside = false, squadGap = squadGap }
	local function room(): number
		return math.floor(screen.height - aroundHeight(content, shown, screen))
	end
	if room() < least then
		shown.hasSubtitle = false
	end
	if room() < least then
		shown.hasCovered = false
	end
	if room() < least and content.options > 0 then
		shown.isInside = true
		-- It costs nothing in there.
		shown.hasCovered = content.isCovered
	end
	if room() < beside then
		shown.squadGap = screen.space.XXS
		beside = squadHeight(content.members, screen, shown.squadGap)
	end

	local inside = if shown.isInside
		then screen.space.L + optionsHeight(content, screen, true) + (if shown.hasCovered
			then coveredHeight(screen, true)
			else 0)
		else 0
	local most = math.max(room() - under, beside)
	local isScrolling = whole + inside > most
	local isTotalPinned = isScrolling and content.earnedLines ~= nil
	local facts = whole
	if isScrolling then
		lines = factsOf(content, screen, isStacked, hasSummaryHead, isTotalPinned)
		facts = cutAt(lines, most - pinned, screen.hairline)
	end
	return {
		isCompact = isCompact,
		isPortrait = isPortrait,
		isGroup = isGroup,
		isStacked = isStacked,
		hasSummaryHead = hasSummaryHead,
		hasSubtitle = shown.hasSubtitle,
		hasCovered = shown.hasCovered,
		isInside = shown.isInside,
		squadGap = shown.squadGap,
		isBeside = isCompact and not isPortrait and not shown.isInside,
		columns = columnsOf(content, screen, shown.isInside),
		middle = under + math.max(beside, facts + if isTotalPinned then pinned else 0),
		facts = facts,
		isScrolling = isScrolling,
		isTotalPinned = isTotalPinned,
	}
end

-- The heights are what `Kit.momentRoom` answers on touch, without and with the line over the buttons.
local TEST_SCREENS = {
	{ name = "568x320", isCompact = true, isPortrait = false, height = 100, noted = 75 },
	{ name = "640x360", isCompact = true, isPortrait = false, height = 157, noted = 132 },
	{ name = "667x375", isCompact = true, isPortrait = false, height = 178, noted = 153 },
	{ name = "375x667", isCompact = true, isPortrait = true, height = 596, noted = 554 },
	{ name = "1024x600", isCompact = false, isPortrait = false, height = 430, noted = 405 },
}

local function testScreen(given: any, hasNote: boolean): Screen
	return {
		isCompact = given.isCompact,
		isPortrait = given.isPortrait,
		height = if hasNote then given.noted else given.height,
		label = 17,
		body = 17,
		fact = 17,
		row = 60,
		hairline = 1,
		space = { XXS = 2, XS = 4, S = 8, M = 12, L = 16 },
	}
end

function ResultPlan.selfTest()
	local function content(members: number, options: number, isCovered: boolean): Content
		return {
			members = members,
			credits = 2,
			earnedLines = 8,
			hasOwnTitle = false,
			options = options,
			isCovered = isCovered,
		}
	end
	for _, given in TEST_SCREENS do
		for members = 2, 4 do
			for options = 0, 4 do
				for _, hasNote in { false, true } do
					local screen = testScreen(given, hasNote)
					-- The note and the line about the blessings are never together.
					local said = content(members, options, options > 0 and not hasNote)
					local plan = ResultPlan.of(said, screen)
					local case = `{given.name}, {members} players, {options} options, note {hasNote}`
					local squad = squadHeight(members, screen, plan.squadGap)
					local rest = if given.isPortrait then plan.facts else 0
					assert(plan.middle >= squad + rest, `{case}: the squad is whole`)
					assert(plan.middle + aroundHeight(said, plan, screen) <= screen.height, `{case}: it all fits`)
				end
			end
		end
	end

	local phone = ResultPlan.of(content(4, 4, true), testScreen(TEST_SCREENS[3], false))
	assert(phone.isTotalPinned and (phone.facts - 8) % 21 == 0, "the cut is through a line, over what was earned")
	local low = ResultPlan.of(content(4, 4, true), testScreen(TEST_SCREENS[2], false))
	assert(not low.hasCovered and not low.isInside, "the line under the blessings goes before they move")
	assert(ResultPlan.of(content(4, 4, false), testScreen(TEST_SCREENS[2], true)).isInside, "and then they scroll")
	local tablet = ResultPlan.of(content(4, 4, true), testScreen(TEST_SCREENS[5], false))
	assert(not tablet.hasSubtitle and tablet.hasCovered, "the subtitle is the first to go")
end

return ResultPlan
