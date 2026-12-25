--!strict
--[[
	What a group in the Lobby plays with, and the one word it gets when some of its protocols go off by
	themselves (docs/hub-and-party.md, Protocols in the Lobby): who keeps them off, against what the
	change is measured, and what is said. `GroupProtocols` publishes the answer. The Run says it with the
	same words when it starts without some of them (`runText`).
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Protocols = require(script.Parent.Parent.run.Protocols)

local ProtocolNotice = {}

-- "loading": nobody knows yet whether they have won. "unsaved": it will not be known this session.
export type Standing = "unlocked" | "locked" | "loading" | "unsaved"

export type Member = { name: string, standing: Standing }

-- A party, or a player alone, who is their own leader.
export type Group = {
	key: string,
	leaderId: number,
	members: { Member },
	difficulty: string,
	-- What its leader chose.
	asked: { string },
}

export type Result = {
	-- What the group uses.
	ids: { string },
	allUnlocked: boolean,
	-- What the group believes it uses: the same, except while a profile loads.
	believed: Protocols.Using,
	-- What to tell every member now.
	notice: string?,
	-- What they have not been told, because a profile is still loading: for a group that leaves before.
	held: string?,
}

-- By `Group.key`.
export type Results = { [string]: Result }

-- `profileStatus` is `Attr.Player.ProfileStatus`, nil until it arrives.
function ProtocolNotice.standing(hasProtocols: boolean, profileStatus: any): Standing
	if hasProtocols then
		return "unlocked"
	elseif profileStatus == "ready" then
		return "locked"
	end
	return if profileStatus == "unsaved" then "unsaved" else "loading"
end

-- What is known comes first: a loading profile may change nothing.
local BLOCKING: { Standing } = { "locked", "unsaved", "loading" }

-- What keeps the group from using them and the names of those it is true of, or nil if everyone has
-- them.
function ProtocolNotice.blocking(members: { Member }): (Standing?, { string })
	for _, standing in ipairs(BLOCKING) do
		local names: { string } = {}
		for _, member in ipairs(members) do
			if member.standing == standing then
				table.insert(names, member.name)
			end
		end
		if #names > 0 then
			return standing :: Standing, names
		end
	end
	return nil, {}
end

-- The `Group.key` of a player without a party.
function ProtocolNotice.soloKey(userId: number): string
	return `solo_{userId}`
end

-- Who keeps them off; `left` is what stays on.
local function blockedText(members: { Member }, left: { string }): string
	local standing, names = ProtocolNotice.blocking(members)
	local alone = #members == 1
	local reason
	if standing == "unsaved" then
		reason = if alone
			then "no pudimos cargar tu progreso"
			else `no pudimos cargar el progreso de {Protocols.nameList(names)}`
	elseif standing == "loading" then
		reason = if alone
			then "tu progreso aún no carga"
			else `el progreso de {Protocols.nameList(names)} aún no carga`
	else
		reason = if alone
			then "completa una run para desbloquearlos"
			else `falta la primera victoria de {Protocols.nameList(names)}`
	end
	local outcome = if #left > 0 then "Solo queda el Reto semanal" else "Protocolos desactivados"
	return `{outcome}: {reason}.`
end

local function offText(why: Protocols.OffReason, members: { Member }, left: { string }): string
	if why == "difficulty" then
		local least = Config.DIFFICULTIES[Config.WEEKLY_TRIAL_MIN_DIFFICULTY]
		return `Reto semanal desactivado: cuenta desde {least.shortName}.`
	elseif why == "week" then
		return "Empieza otra semana: el Reto semanal ha cambiado."
	end
	return blockedText(members, left)
end

-- What a run in `week` says when it starts with `used` instead of what was `asked` for; nil when they are
-- the same. Only a member without the unlock can make them differ (`Protocols.allowed`). One who had not
-- won in the Lobby either could only bring the trial, so what turned it off is the reason.
function ProtocolNotice.runText(
	members: { Member },
	asked: { string },
	used: { string },
	week: number,
	difficulty: string
): string?
	if #used >= #asked then
		return nil
	end
	local why: Protocols.OffReason = "locked"
	if #used == 0 and ProtocolNotice.blocking(members) == "locked" then
		local least = Config.WEEKLY_TRIAL_MIN_DIFFICULTY
		if Protocols.isWeeklyTrial(asked, week, least) then
			why = "difficulty"
		elseif #asked == #Protocols.weeklyPair(week) and Protocols.isWeeklyTrial(asked, week - 1, least) then
			why = "week"
		end
	end
	return offText(why, members, used)
end

-- What `group` uses in `week`. `before` holds the last results of every group.
function ProtocolNotice.resolve(before: Results, group: Group, week: number): Result
	local standing = ProtocolNotice.blocking(group.members)
	local allUnlocked = standing == nil
	local context = { week = week, difficulty = group.difficulty, allUnlocked = allUnlocked }
	local ids = Protocols.allowed(group.asked, context)

	-- A party just formed has no last result of its own: what its leader had alone went off with it.
	local last = before[group.key] or before[ProtocolNotice.soloKey(group.leaderId)]
	local believed: Protocols.Using = { ids = ids, allUnlocked = allUnlocked }
	local why: Protocols.OffReason? = if last then Protocols.whyOff(last.believed, group.asked, context) else nil
	local text = if why then offText(why, group.members, ids) else nil
	local isHeld = last ~= nil and standing == "loading"
	if last and isHeld then
		-- Only for now. What they had, and anything turned on since, is measured again once it settles.
		local had = `{Protocols.encode(last.believed.ids)},{Protocols.encode(ids)}`
		believed = { ids = Protocols.parse(had), allUnlocked = last.believed.allUnlocked }
	end
	return {
		ids = ids,
		allUnlocked = allUnlocked,
		believed = believed,
		notice = if isHeld then nil else text,
		held = if isHeld then text else nil,
	}
end

--=============================================================================
-- Self test
--=============================================================================

local WEEK = 2920
local ANA, BETO, CARO = 1, 2, 3
local NAMES = { "Ana", "Beto", "Caro" }

-- A Lobby that goes from one situation to the next. Each step says who is in the group and how each
-- one stands, and returns what the group is told and what it uses.
local function lobby(asked: { string })
	local results: Results = {}
	return function(key: string, who: { [number]: Standing }, changes: { [string]: any }?): (string?, string, string?)
		local members: { Member } = {}
		for userId, name in ipairs(NAMES) do
			local standing: Standing? = who[userId]
			if standing then
				table.insert(members, { name = name, standing = standing })
			end
		end
		local group: { [string]: any } =
			{ key = key, leaderId = ANA, members = members, difficulty = "normal", asked = asked }
		for field, value in pairs(changes or {}) do
			group[field] = value
		end
		local result = ProtocolNotice.resolve(results, group :: any, group.week or WEEK)
		results = { [key] = result }
		return result.notice, Protocols.encode(result.ids), result.held
	end
end

local SOLO = ProtocolNotice.soloKey(ANA)
local MISSING_BETO = "Protocolos desactivados: falta la primera victoria de Beto."

local function testStanding()
	local standing = ProtocolNotice.standing
	assert(standing(true, "ready") == "unlocked" and standing(false, "ready") == "locked", "known")
	assert(standing(false, "loading") == "loading" and standing(false, nil) == "loading", "not yet")
	assert(standing(false, "unsaved") == "unsaved", "never this session")

	local function blocking(...: Standing): string
		local members: { Member } = {}
		for index, value in ipairs({ ... }) do
			table.insert(members, { name = NAMES[index], standing = value :: Standing })
		end
		local reason, names = ProtocolNotice.blocking(members)
		return `{reason} {table.concat(names, ",")}`
	end
	assert(blocking("unlocked", "unlocked") == "nil ", "nobody")
	assert(blocking("locked", "loading", "locked") == "locked Ana,Caro", "only those who have not won are named so")
	assert(blocking("loading", "unsaved") == "unsaved Beto", "what is known comes before what is not")
	assert(blocking("unlocked", "loading") == "loading Beto", "and only then who is loading")
end

local function testWaitsForProfile()
	local function arrival(settled: Standing): (string?, string)
		local step = lobby({ "horde" })
		step("party_1", { [ANA] = "unlocked" })
		local notice, ids = step("party_1", { [ANA] = "unlocked", [BETO] = "loading" })
		assert(notice == nil and ids == "", "off while a profile loads, and nobody is told")
		return step("party_1", { [ANA] = "unlocked", [BETO] = settled })
	end
	local back, on = arrival("unlocked")
	assert(back == nil and on == "horde", "they come back with nothing to say")
	assert(arrival("locked") == MISSING_BETO, "or the group hears who has not won")
	assert(
		arrival("unsaved") == "Protocolos desactivados: no pudimos cargar el progreso de Beto.",
		"or whose profile did not load"
	)

	local launch = lobby({ "horde" })
	launch("party_1", { [ANA] = "unlocked" })
	local _, _, held: string? = launch("party_1", { [ANA] = "unlocked", [BETO] = "loading" })
	assert(held == "Protocolos desactivados: el progreso de Beto aún no carga.", "a group that leaves now is told")
	held = select(3, launch("party_1", { [ANA] = "unlocked", [BETO] = "unlocked" }))
	assert(held == nil, "nothing to tell once it settles")
	launch = lobby({})
	launch("party_1", { [ANA] = "unlocked" })
	held = select(3, launch("party_1", { [ANA] = "unlocked", [BETO] = "loading" }))
	assert(held == nil, "nor with nothing chosen")

	local step = lobby({ "horde" })
	step("party_1", { [ANA] = "unlocked" })
	step("party_1", { [ANA] = "unlocked", [BETO] = "loading", [CARO] = "loading" })
	assert(
		step("party_1", { [ANA] = "unlocked", [BETO] = "locked", [CARO] = "loading" }) == MISSING_BETO,
		"one settles"
	)
	assert(step("party_1", { [ANA] = "unlocked", [BETO] = "locked", [CARO] = "locked" }) == nil, "said once")

	local pair = Protocols.weeklyPair(WEEK)
	step = lobby(pair)
	step(SOLO, { [ANA] = "loading" })
	assert(step(SOLO, { [ANA] = "loading" }, { difficulty = "easy" }) == nil, "the trial too")
	assert(
		step(SOLO, { [ANA] = "locked" }, { difficulty = "easy" }) == "Reto semanal desactivado: cuenta desde NORMAL.",
		"with its own reason"
	)
end

local function testNewParty()
	local step = lobby({ "horde" })
	step(SOLO, { [ANA] = "unlocked" })
	assert(
		step("party_1", { [ANA] = "unlocked", [BETO] = "locked" }) == MISSING_BETO,
		"a new party is measured against what its leader had alone"
	)
	assert(step("party_1", { [ANA] = "unlocked", [BETO] = "locked" }) == nil, "once")

	step = lobby({ "horde" })
	step(SOLO, { [ANA] = "unlocked" })
	assert(step("party_1", { [ANA] = "unlocked", [BETO] = "loading" }) == nil, "a reunion finds a profile loading")
	assert(step("party_1", { [ANA] = "unlocked", [BETO] = "locked" }) == MISSING_BETO, "and says it once it settles")

	step = lobby({ "horde" })
	step(SOLO, { [ANA] = "unlocked" })
	assert(
		step("party_1", { [ANA] = "unlocked", [BETO] = "locked" }, { leaderId = BETO, asked = {} }) == nil,
		"another leader's choice is not a loss"
	)
end

local function testTexts()
	local function lost(asked: { string }, who: { [number]: Standing }, changes: { [string]: any }?): string?
		local step = lobby(asked)
		step(SOLO, { [ANA] = "unlocked" })
		return (step(SOLO, who, changes))
	end
	local pair = Protocols.weeklyPair(WEEK)
	assert(
		lost(Config.PROTOCOL_ORDER, { [ANA] = "unlocked", [BETO] = "locked", [CARO] = "locked" })
			== "Solo queda el Reto semanal: falta la primera victoria de Beto y Caro.",
		"the trial stays"
	)
	assert(
		lost({ "horde" }, { [ANA] = "unsaved" }) == "Protocolos desactivados: no pudimos cargar tu progreso.",
		"alone, it is about you"
	)
	assert(
		lost({ "horde" }, { [ANA] = "locked" }) == "Protocolos desactivados: completa una run para desbloquearlos.",
		"whatever the reason"
	)
	local step = lobby(pair)
	step(SOLO, { [ANA] = "locked" })
	assert(
		step(SOLO, { [ANA] = "locked" }, { week = WEEK + 1 }) == "Empieza otra semana: el Reto semanal ha cambiado.",
		"a new week"
	)
end

local function testRun()
	local pair = Protocols.weeklyPair(WEEK)
	local all = Config.PROTOCOL_ORDER
	local function said(standings: { Standing }, asked: { string }, used: { string }, difficulty: string?): string?
		local members: { Member } = {}
		for index, standing in ipairs(standings) do
			table.insert(members, { name = NAMES[index], standing = standing :: Standing })
		end
		return ProtocolNotice.runText(members, asked, used, WEEK, difficulty or "normal")
	end
	assert(said({ "unlocked", "unlocked" }, all, all) == nil, "what was asked for: nothing to say")
	assert(said({ "locked" }, {}, {}) == nil, "nor with none asked for")
	assert(said({ "locked", "unlocked" }, pair, pair) == nil, "nor in the weekly trial, which needs no unlock")
	assert(
		said({ "unlocked", "unsaved" }, { "horde" }, {})
			== "Protocolos desactivados: no pudimos cargar el progreso de Beto.",
		"a profile that loaded in the Lobby and not here"
	)
	assert(said({ "unlocked", "locked" }, { "horde" }, {}) == MISSING_BETO, "or somebody who has not won")
	assert(
		said({ "unlocked", "unsaved" }, all, pair)
			== "Solo queda el Reto semanal: no pudimos cargar el progreso de Beto.",
		"and what is left"
	)
	assert(
		said({ "locked" }, pair, {}, "easy") == "Reto semanal desactivado: cuenta desde NORMAL.",
		"the trial, on a difficulty chosen in the Run"
	)
	assert(
		said({ "locked" }, Protocols.weeklyPair(WEEK - 1), {}) == "Empieza otra semana: el Reto semanal ha cambiado.",
		"or launched just before the week turned"
	)
end

function ProtocolNotice.selfTest()
	testRun()
	testStanding()
	testTexts()
	testWaitsForProfile()
	testNewParty()
end

return ProtocolNotice
