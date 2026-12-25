--!strict
--[[
	The vote at the end of a run: play again together, or go back to the Lobby (plans/gdd/systems.md,
	Seguir juntos después de la run).

	Pure: every function takes the state and answers a new one. `server/features/run/RunDirector/
	ReplayBoard` owns the live vote and does what the answers say.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local ReplayVote = {}

export type Choice = "again" | "leave"

export type State = {
	-- Who is asked, in the order they came in.
	order: { number },
	choices: { [number]: Choice },
	-- Nil while there is only one player: nobody is waiting for them.
	endsAt: number?,
}

export type Result = { again: { number }, leave: { number } }

local function copy(state: State): State
	return { order = table.clone(state.order), choices = table.clone(state.choices), endsAt = state.endsAt }
end

function ReplayVote.open(userIds: { number }, now: number): State
	return {
		order = table.clone(userIds),
		choices = {},
		endsAt = if #userIds > 1 then now + Config.REPLAY_VOTE_SECONDS else nil,
	}
end

-- Somebody arrives during the vote. They get the time that is left, or start the clock when the only
-- other player had none.
function ReplayVote.join(state: State, userId: number, now: number): State
	if table.find(state.order, userId) then
		return state
	end
	local joined = copy(state)
	table.insert(joined.order, userId)
	if #joined.order > 1 and not joined.endsAt then
		joined.endsAt = now + Config.REPLAY_VOTE_SECONDS
	end
	return joined
end

-- Somebody is no longer part of the vote: they left the server, or are on their way home.
function ReplayVote.remove(state: State, userId: number): State
	local index = table.find(state.order, userId)
	if not index then
		return state
	end
	local left = copy(state)
	table.remove(left.order, index)
	left.choices[userId] = nil
	if #left.order <= 1 then
		left.endsAt = nil
	end
	return left
end

-- `leave` twice is "leaveNow": they go alone, at once, and the vote goes on without them.
function ReplayVote.choose(state: State, userId: number, choice: Choice): (State, "leaveNow"?)
	if not table.find(state.order, userId) then
		return state, nil
	end
	if choice == "leave" and state.choices[userId] == "leave" then
		return ReplayVote.remove(state, userId), "leaveNow"
	end
	local chosen = copy(state)
	chosen.choices[userId] = choice
	return chosen, nil
end

-- Who stays and who goes, once everyone has chosen or the time is over; whoever did not answer goes.
-- Nil until then, and with nobody left to ask.
function ReplayVote.resolve(state: State, now: number): Result?
	if #state.order == 0 then
		return nil
	end
	local result: Result = { again = {}, leave = {} }
	local isOver = state.endsAt ~= nil and now >= state.endsAt
	for _, userId in ipairs(state.order) do
		local choice = state.choices[userId]
		if not choice and not isOver then
			return nil
		end
		table.insert(if choice == "again" then result.again else result.leave, userId)
	end
	return result
end

-- After a result with somebody staying, until the next run starts. `goingSince` has, for each player
-- still on their way home, when the wait for them began. "reopen": nobody who wanted to stay is here
-- any more, so there is no run to start, and whoever is left is asked again.
function ReplayVote.departure(stayers: number, goingSince: { number }, now: number): "wait" | "launch" | "reopen"
	if stayers == 0 then
		return "reopen"
	end
	for _, since in ipairs(goingSince) do
		if now - since < Config.REPLAY_DEPART_SECONDS then
			return "wait"
		end
	end
	return "launch"
end

local function describe(result: Result?): string
	return if result then `again {table.concat(result.again, ",")} leave {table.concat(result.leave, ",")}` else "open"
end

local function chosen(state: State, userId: number, choice: Choice): State
	local nextState, leaveNow = ReplayVote.choose(state, userId, choice)
	assert(leaveNow == nil, "a first answer sends nobody home by itself")
	return nextState
end

local VOTE = Config.REPLAY_VOTE_SECONDS
local DEPART = Config.REPLAY_DEPART_SECONDS

local function testResults()
	local vote = ReplayVote.open({ 1, 2, 3 }, 100)
	assert(vote.endsAt == 100 + VOTE, "a group has a deadline")
	local s = chosen(chosen(vote, 1, "again"), 3, "again")
	assert(describe(ReplayVote.resolve(s, 101)) == "open", "one of them has not answered")
	assert(describe(ReplayVote.resolve(chosen(s, 2, "again"), 101)) == "again 1,2,3 leave ", "everyone stays")
	assert(describe(ReplayVote.resolve(chosen(s, 2, "leave"), 101)) == "again 1,3 leave 2", "a split")
	assert(next(vote.choices) == nil, "an answer does not change the state it was given")

	assert(VOTE == 30, "the time below is the one in the design")
	assert(describe(ReplayVote.resolve(s, 129.9)) == "open", "29.9 s is still in time")
	assert(describe(ReplayVote.resolve(s, 130)) == "again 1,3 leave 2", "at 30 s whoever did not answer goes")
	assert(describe(ReplayVote.resolve(vote, 130)) == "again  leave 1,2,3", "nobody answered: all go")
end

local function testAnswers()
	local s = chosen(ReplayVote.open({ 1, 2 }, 0), 1, "leave")
	assert(describe(ReplayVote.resolve(chosen(chosen(s, 1, "again"), 2, "again"), 1)) == "again 1,2 leave ", "back in")
	local once = chosen(chosen(s, 1, "again"), 1, "leave")
	assert(once.choices[1] == "leave", "leave, again, leave is one leave, not two")
	assert(chosen(chosen(s, 2, "again"), 2, "again").choices[2] == "again", "again twice is again")

	local gone, leaveNow = ReplayVote.choose(s, 1, "leave")
	assert(leaveNow == "leaveNow", "the second press goes at once")
	assert(table.concat(gone.order, ",") == "2", "and is out of the vote")
	assert(describe(ReplayVote.resolve(gone, 99)) == "open", "which goes on for the other")

	local same, stranger = ReplayVote.choose(s, 9, "leave")
	assert(same == s and stranger == nil, "whoever is not in the vote cannot answer")
end

local function testComings()
	local s = chosen(chosen(ReplayVote.open({ 1, 2, 3 }, 0), 1, "again"), 2, "leave")
	assert(
		describe(ReplayVote.resolve(ReplayVote.remove(s, 3), 1)) == "again 1 leave 2",
		"a player leaving completes it"
	)
	assert(ReplayVote.remove(s, 9) == s, "a stranger leaving changes nothing")

	local one = ReplayVote.remove(ReplayVote.open({ 1, 2 }, 0), 2)
	assert(one.endsAt == nil and describe(ReplayVote.resolve(one, 999)) == "open", "the last one has no deadline")
	local none = ReplayVote.remove(one, 1)
	assert(describe(ReplayVote.resolve(none, 999)) == "open", "with nobody left there is nothing to decide")

	local two = ReplayVote.join(one, 5, 50)
	assert(two.endsAt == 50 + VOTE, "somebody joining the last one starts a new clock")
	local three = ReplayVote.join(two, 6, 70)
	assert(three.endsAt == 50 + VOTE, "but does not move one that is running")
	assert(
		describe(ReplayVote.resolve(chosen(chosen(three, 1, "again"), 5, "again"), 71)) == "open",
		"and is waited for"
	)
	assert(ReplayVote.join(three, 5, 71) == three, "nobody joins twice")
end

local function testSolo()
	local s = ReplayVote.open({ 7 }, 0)
	assert(s.endsAt == nil and describe(ReplayVote.resolve(s, 9999)) == "open", "no deadline alone")
	assert(describe(ReplayVote.resolve(chosen(s, 7, "again"), 0)) == "again 7 leave ", "again acts at once")
	assert(describe(ReplayVote.resolve(chosen(s, 7, "leave"), 0)) == "again  leave 7", "and so does leave")
end

local function testDeparture()
	assert(ReplayVote.departure(2, {}, 100) == "launch", "nobody to wait for")
	assert(ReplayVote.departure(1, { 100 }, 100 + DEPART - 0.1) == "wait", "a leaver is still here")
	assert(ReplayVote.departure(1, { 100 }, 100 + DEPART) == "launch", "but holds nobody back for ever")
	assert(ReplayVote.departure(1, { 100, 110 }, 100 + DEPART) == "wait", "each leaver has their own time")
	assert(ReplayVote.departure(0, {}, 100) == "reopen", "nobody who wanted a run is left")
	assert(ReplayVote.departure(0, { 100 }, 100 + DEPART) == "reopen", "nor is one started for a leaver")
end

function ReplayVote.selfTest()
	testResults()
	testAnswers()
	testComings()
	testSolo()
	testDeparture()
end

return ReplayVote
