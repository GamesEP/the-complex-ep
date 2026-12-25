--!strict
--[[
	The title each player gets when a run ends: one each, for what they did the largest share of
	(RP-31). Pure, so `make test` asserts who gets what. The counters come from
	server/features/run/RunTally.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local RunTitles = {}

export type Counters = {
	damage: number,
	kills: number,
	parries: number,
	revives: number,
	style: number,
	bossDamage: number,
}

export type Counter = "damage" | "kills" | "parries" | "revives" | "style" | "bossDamage"

type Claim = { userId: number, order: number, share: number }

-- The titles that are earned, each named after its counter. The order breaks ties.
local EARNED: { Counter } = { "revives", "parries", "bossDamage", "style", "kills", "damage" }

-- For whoever earned none. One each up to a full party, so nobody repeats.
local NEUTRAL = { "steady", "loyal", "witness", "ember" }

local TEXT: { [string]: { name: string, line: string } } = {
	revives = { name = "Mano Tendida", line = "Quien más compañeros levantó" },
	parries = { name = "Muro Vivo", line = "Quien más golpes desvió" },
	bossDamage = { name = "Azote de Jefes", line = "Quien más castigó a los jefes" },
	style = { name = "Danza de Acero", line = "El estilo más alto" },
	kills = { name = "Segador", line = "Quien más enemigos derribó" },
	damage = { name = "Filo Incansable", line = "Quien más daño hizo" },
	steady = { name = "Paso Firme", line = "Llegó hasta el final" },
	loyal = { name = "Lealtad de Hierro", line = "No soltó al grupo" },
	witness = { name = "Testigo de la Purga", line = "Lo vio todo de cerca" },
	ember = { name = "Brasa Encendida", line = "Mantuvo vivo el fuego" },
}

function RunTitles.none(): Counters
	return { damage = 0, kills = 0, parries = 0, revives = 0, style = 0, bossDamage = 0 }
end

-- What each player did as a share of the group's total, the largest first. Equal shares go by the
-- order of `EARNED`, then the lower user id, so the same run always gives the same titles.
local function claimsOf(counters: { [number]: Counters }, userIds: { number }): { Claim }
	local claims: { Claim } = {}
	for order, counter in EARNED do
		local total = 0
		for _, userId in userIds do
			total += counters[userId][counter]
		end
		for _, userId in userIds do
			local value: number = counters[userId][counter]
			if value > 0 then
				table.insert(claims, { userId = userId, order = order, share = value / total })
			end
		end
	end
	table.sort(claims, function(a, b)
		if a.share ~= b.share then
			return a.share > b.share
		elseif a.order ~= b.order then
			return a.order < b.order
		end
		return a.userId < b.userId
	end)
	return claims
end

-- One title per player, by user id. Whoever earned none gets a neutral one.
function RunTitles.pick(counters: { [number]: Counters }): { [number]: string }
	local userIds: { number } = {}
	for userId in counters do
		table.insert(userIds, userId)
	end
	table.sort(userIds)

	local titles: { [number]: string } = {}
	local taken: { [string]: boolean } = {}
	for _, claim in claimsOf(counters, userIds) do
		local id = EARNED[claim.order]
		if not titles[claim.userId] and not taken[id] then
			titles[claim.userId] = id
			taken[id] = true
		end
	end

	local nextNeutral = 1
	for _, userId in userIds do
		if not titles[userId] then
			titles[userId] = NEUTRAL[nextNeutral]
			nextNeutral += 1
		end
	end
	return titles
end

-- A title's name and the line under it.
function RunTitles.text(id: string): (string, string)
	local text = TEXT[id] or error(`no run title "{id}"`, 2)
	return text.name, text.line
end

--=============================================================================
-- Self test
--=============================================================================

local function with(changes: { [string]: number }): Counters
	local counters = RunTitles.none()
	for counter, value in changes do
		(counters :: any)[counter] = value
	end
	return counters
end

-- Everybody has a title, nobody shares one, and each has its text.
local function assertOneEach(counters: { [number]: Counters }, label: string)
	local titles = RunTitles.pick(counters)
	local owner: { [string]: number } = {}
	for userId in counters do
		local id = titles[userId]
		assert(id ~= nil, `{label}: {userId} has no title`)
		assert(owner[id] == nil, `{label}: "{id}" was given twice`)
		owner[id] = userId
		local name, line = RunTitles.text(id)
		assert(name ~= "" and line ~= "", `{label}: "{id}" has no text`)
	end
	for userId in titles do
		assert(counters[userId] ~= nil, `{label}: {userId} did not play`)
	end
end

local function testEverybodyGetsOne()
	assert(next(RunTitles.pick({})) == nil, "nobody, no titles")
	local group: { [number]: Counters } = {}
	local idle: { [number]: Counters } = {}
	for i = 1, Config.PARTY_MAX_PLAYERS do
		group[i * 10] = with({ damage = 100 * i, kills = 3 * i, parries = i, style = 2, bossDamage = 40 * i })
		idle[i * 10] = RunTitles.none()
		assertOneEach(group, `{i} players`)
		assertOneEach(idle, `{i} idle players`)
	end
end

local function testSharesDecide()
	local titles = RunTitles.pick({
		-- Most damage by far in numbers, but only 60% of it; the revives are all theirs.
		[1] = with({ damage = 6000, revives = 1 }),
		[2] = with({ damage = 4000 }),
	})
	assert(titles[1] == "revives", "the larger share wins, not the larger number")
	assert(titles[2] == "damage", "the best at two things leaves the second for the next")

	local three = RunTitles.pick({
		[1] = with({ parries = 9, kills = 8 }),
		[2] = with({ parries = 1, kills = 2 }),
		[3] = RunTitles.none(),
	})
	assert(three[1] == "parries" and three[2] == "kills", "90% of the parries, then what is left of the kills")
	assert(three[3] == "steady", "nothing done, a neutral one")

	local crowded = RunTitles.pick({
		[1] = with({ damage = 50 }),
		[2] = with({ damage = 30 }),
		[3] = with({ damage = 20 }),
	})
	assert(crowded[1] == "damage", "the best takes the only title earned")
	assert(crowded[2] == "steady" and crowded[3] == "loyal", "the rest take the neutral ones in order")
end

local function testTies()
	local solo = RunTitles.pick({ [7] = with({ damage = 1, kills = 1, style = 1, parries = 1 }) })
	assert(solo[7] == "parries", "equal shares go by the order of the list")

	local even = RunTitles.pick({ [20] = with({ kills = 5 }), [3] = with({ kills = 5 }) })
	assert(even[3] == "kills" and even[20] == "steady", "then by the lower user id")

	local both = RunTitles.pick({
		[20] = with({ revives = 2, style = 3 }),
		[3] = with({ revives = 2, style = 3 }),
	})
	assert(both[3] == "revives" and both[20] == "style", "a tie leaves the next counter to the other")
end

local function testNeutral()
	local titles = RunTitles.pick({
		[4] = RunTitles.none(),
		[2] = RunTitles.none(),
		[3] = RunTitles.none(),
		[1] = RunTitles.none(),
	})
	assert(titles[1] == "steady" and titles[2] == "loyal", "all zeros: the neutral ones in order")
	assert(titles[3] == "witness" and titles[4] == "ember", "one each up to a full party")
end

local function testText()
	local name, line = RunTitles.text("revives")
	assert(name == "Mano Tendida" and line == "Quien más compañeros levantó", "name, then line")
	assert(not pcall(RunTitles.text, "revive"), "an unknown id is a typo, not a blank title")
end

function RunTitles.selfTest()
	testEverybodyGetsOne()
	testSharesDecide()
	testTies()
	testNeutral()
	testText()
end

return RunTitles
