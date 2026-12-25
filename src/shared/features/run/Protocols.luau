--!strict
--[[
	Pure rules for the Containment Protocols and the weekly trial (plans/gdd/systems.md "Protocolos
	de Contención", plans/gdd/progression.md "Reto semanal", roadmap RP-33): which ones a group may
	use, what they change and what they pay. The numbers are `Config/Protocols`.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Text = require(script.Parent.Parent.Parent.core.Text)

local Protocols = {}

export type Modifiers = {
	countMult: number,
	extraElites: number,
	moveMult: number,
	damageMult: number,
	healDropMult: number,
	reviveExtraSeconds: number,
}

export type Context = {
	week: number,
	difficulty: string,
	-- Every member of the group has unlocked the protocols.
	allUnlocked: boolean,
}

-- What a group is using, and whether every member had them unlocked.
export type Using = { ids: { string }, allUnlocked: boolean }

export type OffReason = "locked" | "difficulty" | "week"

local WEEK_SECONDS = 7 * 86400
-- The Unix epoch was a Thursday, three days into its week.
local EPOCH_OFFSET_SECONDS = 3 * 86400
-- Shares no factor with the 15 pairs, so every pair has its week before one comes back.
local PAIR_STEP = 7

local PAIRS: { { string } } = {}
for first = 1, #Config.PROTOCOL_ORDER do
	for second = first + 1, #Config.PROTOCOL_ORDER do
		table.insert(PAIRS, { Config.PROTOCOL_ORDER[first], Config.PROTOCOL_ORDER[second] })
	end
end

-- Weeks turn on Monday 00:00 UTC.
function Protocols.weekOf(unixSeconds: number): number
	return math.floor((unixSeconds + EPOCH_OFFSET_SECONDS) / WEEK_SECONDS)
end

function Protocols.weeklyPair(week: number): { string }
	return table.clone(PAIRS[week * PAIR_STEP % #PAIRS + 1])
end

-- The known ids in `text`, once each and in the listed order. It may come from a client.
function Protocols.parse(text: any): { string }
	local ids: { string } = {}
	if type(text) == "string" then
		local named = string.split(text, ",")
		for _, id in ipairs(Config.PROTOCOL_ORDER) do
			if table.find(named, id) then
				table.insert(ids, id)
			end
		end
	end
	return ids
end

function Protocols.encode(ids: { string }): string
	return table.concat(ids, ",")
end

-- Whether the weekly trial counts on `difficulty`.
function Protocols.trialCounts(difficulty: string): boolean
	local rank = table.find(Config.DIFFICULTY_ORDER, difficulty)
	local least = table.find(Config.DIFFICULTY_ORDER, Config.WEEKLY_TRIAL_MIN_DIFFICULTY)
	return rank ~= nil and least ~= nil and rank >= least
end

-- Whether a run with `ids` is the weekly trial: the week's pair is in it, on a difficulty that counts.
function Protocols.isWeeklyTrial(ids: { string }, week: number, difficulty: string): boolean
	if not Protocols.trialCounts(difficulty) then
		return false
	end
	for _, id in ipairs(Protocols.weeklyPair(week)) do
		if not table.find(ids, id) then
			return false
		end
	end
	return true
end

-- Which of `ids` a group may use. The trial needs no unlock, so without it the week's pair is left.
function Protocols.allowed(ids: { string }, context: Context): { string }
	if context.allUnlocked then
		return table.clone(ids)
	end
	if Protocols.isWeeklyTrial(ids, context.week, context.difficulty) then
		return Protocols.weeklyPair(context.week)
	end
	return {}
end

-- Why some of the protocols a group was `using` went off with nobody turning them off, or nil if none
-- did. `asked` is the leader's choice as it is now.
function Protocols.whyOff(using: Using, asked: { string }, context: Context): OffReason?
	local left = Protocols.allowed(asked, context)
	local lost = false
	for _, id in ipairs(using.ids) do
		if table.find(asked, id) and not table.find(left, id) then
			lost = true
		end
	end
	if not lost then
		return nil
	elseif using.allUnlocked then
		return "locked"
	end
	-- Without the unlock they were the trial's.
	return if Protocols.trialCounts(context.difficulty) then "week" else "difficulty"
end

-- Whose first win is missing, short enough for a line: "Ana y Beto", "Ana y 2 más". An argument for a
-- longer text, so it is a message unless it is one name alone.
function Protocols.nameList(names: { string }): string | Text.Message
	if #names > 2 then
		return Text.msg("list.more", { name = names[1], n = #names - 1 })
	elseif #names == 2 then
		return Text.msg("list.and", { a = names[1], b = names[2] })
	end
	return names[1] or ""
end

-- What they add to the payout, as a fraction of the base.
function Protocols.bonus(ids: { string }): number
	local sum = 0
	for _, id in ipairs(Config.PROTOCOL_ORDER) do
		sum += if table.find(ids, id) then Config.PROTOCOLS[id].bonus else 0
	end
	return sum
end

function Protocols.modifiers(ids: { string }): Modifiers
	local function on(id: string): boolean
		return table.find(ids, id) ~= nil
	end
	return {
		countMult = if on("horde") then Config.PROTOCOL_HORDE_COUNT_MULT else 1,
		extraElites = if on("steel") then Config.PROTOCOL_STEEL_EXTRA_ELITES else 0,
		moveMult = if on("haste") then Config.PROTOCOL_HASTE_MOVE_MULT else 1,
		damageMult = if on("blood") then Config.PROTOCOL_BLOOD_DAMAGE_MULT else 1,
		healDropMult = if on("drought") then Config.PROTOCOL_DROUGHT_HEAL_MULT else 1,
		reviveExtraSeconds = if on("frailBond") then Config.PROTOCOL_FRAIL_BOND_REVIVE_SECONDS else 0,
	}
end

--=============================================================================
-- Self test
--=============================================================================

local MONDAY = 1766966400 -- 2025-12-29 00:00 UTC, a Monday

local function testWeeks()
	assert(Protocols.weekOf(MONDAY) == Protocols.weekOf(MONDAY - 1) + 1, "the week turns on Monday 00:00 UTC")
	assert(Protocols.weekOf(MONDAY + 7 * 86400 - 1) == Protocols.weekOf(MONDAY), "and lasts until Sunday night")
	assert(Protocols.weekOf(MONDAY) > 0, "a real week is never 0, which a profile reads as none")

	local first = Protocols.weekOf(MONDAY)
	local seen: { [string]: boolean } = {}
	for week = first, first + 14 do
		local pair = Protocols.weeklyPair(week)
		local key = Protocols.encode(pair)
		assert(#pair == 2 and pair[1] ~= pair[2], `week {week} has two different protocols`)
		assert(Config.PROTOCOLS[pair[1]] and Config.PROTOCOLS[pair[2]], `week {week} names known protocols`)
		assert(not seen[key], `{key} comes back before the other pairs have had their week`)
		seen[key] = true
	end
	assert(
		Protocols.encode(Protocols.weeklyPair(first + 15)) == Protocols.encode(Protocols.weeklyPair(first)),
		"then the round starts again"
	)
	table.clear(Protocols.weeklyPair(first))
	assert(#Protocols.weeklyPair(first) == 2, "a caller cannot change the week's pair")
end

local function testParse()
	assert(Protocols.encode(Protocols.parse("blood,horde")) == "horde,blood", "in the listed order")
	assert(Protocols.encode(Protocols.parse("horde,nope,horde,,Steel, steel")) == "horde", "known ids, once each")
	for _, wrong in ipairs({ 7, true, { "horde" }, "", "," } :: { any }) do
		assert(#Protocols.parse(wrong) == 0, `{wrong} is no protocols`)
	end
	assert(#Protocols.parse(nil) == 0, "an attribute that has not arrived is no protocols")
	local all = Protocols.encode(Config.PROTOCOL_ORDER)
	assert(all == "horde,steel,haste,blood,drought,frailBond", "every one survives")
	assert(Protocols.encode(Protocols.parse(all)) == all, "and reading back what was written changes nothing")
	assert(Protocols.encode({}) == "", "none is an empty text")
end

local function testAllowed()
	local week = Protocols.weekOf(MONDAY)
	local pair = Protocols.weeklyPair(week)
	local all = Config.PROTOCOL_ORDER
	local function allowed(ids: { string }, difficulty: string, allUnlocked: boolean): string
		return Protocols.encode(
			Protocols.allowed(ids, { week = week, difficulty = difficulty, allUnlocked = allUnlocked })
		)
	end
	assert(allowed(all, "easy", true) == Protocols.encode(all), "with all unlocked, whatever was asked for")
	assert(allowed({ "horde" }, "normal", true) == "horde", "and nothing else")

	local trial = Protocols.encode(pair)
	for _, difficulty in ipairs({ "normal", "hard", "deadzone" }) do
		assert(allowed(pair, difficulty, false) == trial, `the trial needs no unlock on {difficulty}`)
		assert(Protocols.isWeeklyTrial(pair, week, difficulty), `and counts on {difficulty}`)
	end
	for _, difficulty in ipairs({ "easy", "bogus" }) do
		assert(allowed(pair, difficulty, false) == "", `there is no trial on {difficulty}`)
		assert(not Protocols.isWeeklyTrial(pair, week, difficulty), `nor does it count on {difficulty}`)
	end
	assert(allowed(all, "normal", false) == trial, "without the unlock only the pair stays on")
	assert(allowed({ pair[1] }, "normal", false) == "", "half the pair is not the trial")
	assert(allowed({ pair[2] }, "normal", false) == "", "whichever half")
	assert(allowed({}, "normal", false) == "", "nobody is given the trial without asking")

	assert(Protocols.isWeeklyTrial(all, week, "normal"), "more protocols on top still count as the trial")
	assert(not Protocols.isWeeklyTrial({ pair[1] }, week, "normal"), "half of it does not")
	assert(not Protocols.isWeeklyTrial(pair, week + 1, "normal"), "nor last week's pair")
end

local function testBonus()
	assert(math.abs(Protocols.bonus(Config.PROTOCOL_ORDER) - 0.5) < 1e-6, "all six pay half more")
	assert(math.abs(Config.CURRENCY_EXTRA_MAX.protocols - 0.5) < 1e-6, "which is all the payout accepts")
	assert(Protocols.bonus({}) == 0, "none pays nothing more")
	assert(math.abs(Protocols.bonus({ "horde", "drought" }) - 0.15) < 1e-6, "they add up")
end

local function testModifiers()
	local neutral: { [string]: number } = Protocols.modifiers({}) :: any
	for field, value in pairs(neutral) do
		local isExtra = field == "extraElites" or field == "reviveExtraSeconds"
		assert(value == (if isExtra then 0 else 1), `{field} is neutral without protocols`)
	end
	local expected: { [string]: { field: string, value: number } } = {
		horde = { field = "countMult", value = 1.25 },
		steel = { field = "extraElites", value = 1 },
		haste = { field = "moveMult", value = 1.15 },
		blood = { field = "damageMult", value = 1.25 },
		drought = { field = "healDropMult", value = 0.5 },
		frailBond = { field = "reviveExtraSeconds", value = 3 },
	}
	for _, id in ipairs(Config.PROTOCOL_ORDER) do
		local changed: { [string]: number } = Protocols.modifiers({ id }) :: any
		for field, value in pairs(neutral) do
			local wanted = if field == expected[id].field then expected[id].value else value
			assert(changed[field] == wanted, `{id} leaves {field} at {changed[field]}, not {wanted}`)
		end
	end
end

local function testWhyOff()
	local week = Protocols.weekOf(MONDAY)
	local pair = Protocols.weeklyPair(week)
	local all = Config.PROTOCOL_ORDER
	-- From one situation to the next with the same choice, or with `chosen` as the new one.
	local function why(asked: { string }, before: Context, now: Context, chosen: { string }?): string?
		local using = { ids = Protocols.allowed(asked, before), allUnlocked = before.allUnlocked }
		return Protocols.whyOff(using, chosen or asked, now)
	end
	local function context(difficulty: string, allUnlocked: boolean, at: number?): Context
		return { week = at or week, difficulty = difficulty, allUnlocked = allUnlocked }
	end
	local free, locked = context("normal", true), context("normal", false)

	assert(why(all, free, locked) == "locked", "somebody without the unlock turns them off")
	assert(why({ "horde" }, context("easy", true), context("easy", false)) == "locked", "on any difficulty")
	assert(why(pair, free, locked) == nil, "but not the trial, which needs none")
	assert(why(pair, locked, context("easy", false)) == "difficulty", "an easier difficulty turns the trial off")
	assert(why(pair, locked, context("normal", false, week + 1)) == "week", "and so does a new week")
	assert(why(pair, free, context("normal", true, week + 1)) == nil, "which changes nothing with all unlocked")
	assert(why(all, locked, free) == nil, "getting them back is not losing them")
	assert(why(all, free, free, {}) == nil, "nor is turning them off by hand")
	assert(why(pair, locked, locked, {}) == nil, "the trial included")
end

local function testNameList()
	assert(Protocols.nameList({ "Ana" }) == "Ana", "one")
	assert(Text.render(Protocols.nameList({ "Ana", "Beto" })) == "Ana y Beto", "two")
	assert(
		Text.render(Protocols.nameList({ "Ana", "Beto", "Caro", "Dani" })) == "Ana y 3 más",
		"more do not fit in a line"
	)
end

function Protocols.selfTest()
	testWhyOff()
	testNameList()
	testWeeks()
	testParse()
	testAllowed()
	testBonus()
	testModifiers()
end

return Protocols
