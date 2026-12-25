--!strict
--[[
	Puts a party back together in the Lobby when its members return from a run
	(`plans/gdd/systems.md`). Pure, and on top of `PartyRules`, which keeps the state: who returned
	with which ticket, and who left the group and must not be brought back to it.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local PartyRules = require(script.Parent.PartyRules)

local Reunion = {}

type State = PartyRules.State
type Party = PartyRules.Party
type Ticket = PartyRules.Ticket
type Record = PartyRules.Reunion

-- Whether both came back from the same run and each one's ticket lists the other. A ticket can be
-- forged, so one side's word never joins anybody.
local function listEachOther(state: State, a: number, b: number): boolean
	local first, second = state.returns[a], state.returns[b]
	return first ~= nil
		and second ~= nil
		and first.runId == second.runId
		and table.find(first.members, b) ~= nil
		and table.find(second.members, a) ~= nil
end

-- Those of `userId`'s ticket who are back, in its order.
local function alliesOf(state: State, userId: number): { number }
	local allies: { number } = {}
	for _, memberId in ipairs(state.returns[userId].members) do
		if memberId ~= userId and listEachOther(state, userId, memberId) then
			table.insert(allies, memberId)
		end
	end
	return allies
end

-- Puts the members in the order they had in the run, with anyone else after them, and gives the
-- lead to the original leader or, without them, to the oldest one.
local function restoreOrder(party: Party, reunion: Record)
	local ordered: { number } = {}
	for _, userId in ipairs(reunion.order) do
		if table.find(party.members, userId) then
			table.insert(ordered, userId)
		end
	end
	for _, userId in ipairs(party.members) do
		if not table.find(ordered, userId) then
			table.insert(ordered, userId)
		end
	end
	party.members = ordered
	local original = reunion.leaderId
	party.leaderId = if original and table.find(ordered, original) then original else ordered[1]
end

-- The members of `party` who came back from that run.
local function returnedTogether(state: State, party: Party, runId: string): { number }
	local group: { number } = {}
	for _, memberId in ipairs(party.members) do
		local ticket = state.returns[memberId]
		if ticket and ticket.runId == runId then
			table.insert(group, memberId)
		end
	end
	return group
end

-- What more than half of the group's tickets say, or nil. With two that disagree there is no telling
-- which one is forged, and neither counts.
local function majority(state: State, group: { number }, read: (Ticket) -> any): any
	local votes: { [any]: number } = {}
	for _, userId in ipairs(group) do
		local value = read(state.returns[userId])
		votes[value] = (votes[value] or 0) + 1
		if votes[value] * 2 > #group then
			return value
		end
	end
	return nil
end

local function majorityOrder(state: State, group: { number }): { number }
	local function orderOf(ticket: Ticket): string
		return table.concat(ticket.members, ",")
	end
	local agreed = majority(state, group, orderOf)
	for _, userId in ipairs(group) do
		local ticket = state.returns[userId]
		if orderOf(ticket) == agreed then
			return table.clone(ticket.members)
		end
	end
	-- Any order would do, as long as it is the same whoever arrived first.
	local order = table.clone(group)
	table.sort(order)
	return order
end

-- Who leads and in which order, by the tickets of those in `group`.
local function countVotes(state: State, reunion: Record, group: { number })
	reunion.order = majorityOrder(state, group)
	reunion.leaderId = majority(state, group, function(ticket)
		return ticket.leaderId
	end)
end

local function formReunion(state: State, group: { number }, now: number): (Party?, string?)
	local reunion: Record = {
		runId = state.returns[group[1]].runId,
		order = {},
		leaderId = nil,
		settlesAt = now + Config.REUNION_SETTLE_SECONDS,
	}
	countVotes(state, reunion, group)
	local privacy = majority(state, group, function(ticket)
		return ticket.privacy
	end)
	local difficulty = majority(state, group, function(ticket)
		return ticket.difficulty
	end)
	-- `createParty` opens anything it does not recognise; a group nobody opened stays closed.
	local party, err =
		PartyRules.createParty(state, group[1], if privacy == "open" then "open" else "private", difficulty)
	if not party then
		return nil, err
	end
	for index = 2, #group do
		table.insert(party.members, group[index])
		state.playerParty[group[index]] = party.id
	end
	party.reunion = reunion
	restoreOrder(party, reunion)
	return party, "formed"
end

--[[
	Puts a player who came back from a run with `ticket` together with the companions who are
	already here. They follow a companion only into a party that companion leads, never into a
	stranger's; that party keeps the settings and leader it has unless `reunite` formed it moments
	ago. The second value says whether the party was "formed" now or "joined", or why there is none:
	`nil, "waiting"` leaves them remembered, for the next one to return.
]]
function Reunion.reunite(state: State, userId: number, ticket: Ticket, now: number): (Party?, string?)
	if not table.find(ticket.members, userId) then
		return nil, "not_listed"
	end
	if PartyRules.getPlayerParty(state, userId) then
		return nil, "in_party"
	end
	if PartyRules.hasDeparted(state, ticket.runId, userId) then
		return nil, "left_group"
	end
	state.returns[userId] = ticket

	local allies = alliesOf(state, userId)
	local full = false
	for _, allyId in ipairs(allies) do
		local party = PartyRules.getPlayerParty(state, allyId)
		local isKicked = party ~= nil and party.kicked ~= nil and party.kicked[userId] == true
		if party and party.leaderId == allyId and not party.locked and not isKicked then
			if #party.members < Config.PARTY_MAX_PLAYERS then
				table.insert(party.members, userId)
				state.playerParty[userId] = party.id
				local reunion = party.reunion
				if reunion and reunion.runId == ticket.runId and now < reunion.settlesAt then
					countVotes(state, reunion, returnedTogether(state, party, ticket.runId))
					restoreOrder(party, reunion)
				end
				return party, "joined"
			end
			full = true
		end
	end
	-- Everyone in a new party must list everyone, or one ticket could bring in a stranger.
	local group = { userId }
	for _, allyId in ipairs(allies) do
		local fits = PartyRules.getPlayerParty(state, allyId) == nil
		for _, memberId in ipairs(group) do
			fits = fits and listEachOther(state, allyId, memberId)
		end
		if fits then
			table.insert(group, allyId)
		end
	end
	if #group < 2 then
		return nil, if full then "party_full" else "waiting"
	end
	return formReunion(state, group, now)
end

--=============================================================================
-- Self test
--=============================================================================

local function testTicket(leaderId: number, members: { number }, runId: string?): Ticket
	return {
		runId = runId or "run",
		leaderId = leaderId,
		privacy = "open",
		difficulty = "hard",
		members = members,
	}
end

-- "leader: members" of the party `userId` is in, which is all most of these rules decide.
local function describe(state: State, userId: number): string
	local party = PartyRules.getPlayerParty(state, userId)
	return if party then `{party.leaderId}: {table.concat(party.members, ",")}` else "none"
end

local function testReunionForms()
	local ticket = testTicket(2, { 1, 2, 3 })
	for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
		local s = PartyRules.new()
		local alone, why = Reunion.reunite(s, order[1], ticket, 100)
		assert(alone == nil and why == "waiting", "one alone waits for the others")
		assert(describe(s, order[1]) == "none", "and waits without a party")
		local party, how = Reunion.reunite(s, order[2], ticket, 101)
		assert(party and how == "formed" and describe(s, 1) == "2: 1,2", "two return and the original leader leads")
		assert(PartyRules.getPlayerParty(s, 2) == party, "both are in the same party")
		assert(party.difficulty == "hard" and party.privacy == "open", "with the settings they left with")
		local again, inParty = Reunion.reunite(s, 1, ticket, 102)
		assert(again == nil and inParty == "in_party", "a player with a party is not regrouped")
	end

	local s = PartyRules.new()
	local none, notListed = Reunion.reunite(s, 9, ticket, 100)
	assert(none == nil and notListed == "not_listed" and s.returns[9] == nil, "a ticket for other people")
	local odd = testTicket(1, { 1, 2 })
	odd.privacy, odd.difficulty = "public", "impossible"
	Reunion.reunite(s, 1, odd, 100)
	local party = Reunion.reunite(s, 2, odd, 100)
	assert(party and party.privacy == "private", "an unknown privacy does not open the group")
	assert(party.difficulty == Config.DEFAULT_DIFFICULTY, "an unknown difficulty is the default one")
end

local function testReunionSettles()
	local ticket = testTicket(2, { 1, 2, 3, 4 })
	local settled = 100 + Config.REUNION_SETTLE_SECONDS

	-- Whoever arrives first, the same four end up as the same party.
	local orders = { { 1, 2, 3, 4 }, { 4, 3, 2, 1 }, { 3, 4, 1, 2 }, { 2, 4, 1, 3 }, { 4, 1, 3, 2 } }
	for _, order in ipairs(orders) do
		local s = PartyRules.new()
		for _, userId in ipairs(order) do
			Reunion.reunite(s, userId, ticket, 100)
		end
		assert(describe(s, 1) == "2: 1,2,3,4", `arriving {table.concat(order, ",")} gives {describe(s, 1)}`)
	end

	local s = PartyRules.new()
	Reunion.reunite(s, 4, ticket, 100)
	Reunion.reunite(s, 3, ticket, 100)
	assert(describe(s, 3) == "3: 3,4", "without the leader the oldest one leads")
	local _, how = Reunion.reunite(s, 1, ticket, 110)
	assert(how == "joined", "a later one joins the party that is already there")
	assert(describe(s, 3) == "1: 1,3,4", "an older one takes over while the group settles")
	Reunion.reunite(s, 2, ticket, settled - 0.1)
	assert(describe(s, 3) == "2: 1,2,3,4", "and the original leader does, if they make it in time")

	s = PartyRules.new()
	Reunion.reunite(s, 4, ticket, 100)
	Reunion.reunite(s, 3, ticket, 100)
	Reunion.reunite(s, 2, ticket, settled)
	assert(describe(s, 3) == "3: 3,4,2", "a leader who returns late goes last and does not lead")

	-- Tickets of one run can disagree when they were written at different moments.
	local early, later = testTicket(3, { 1, 2, 3 }), testTicket(1, { 2, 1 })
	for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
		s = PartyRules.new()
		for _, userId in ipairs(order) do
			Reunion.reunite(s, userId, if userId == 1 then later else early, 100)
		end
		assert(describe(s, 1) == "1: 1,2", "tickets that disagree give the same party whoever arrived first")
	end
end

local function testReunionForged()
	local ticket = testTicket(1, { 1, 2 })
	local s = PartyRules.new()
	Reunion.reunite(s, 66, testTicket(66, { 66, 1, 2 }), 100)
	local _, first = Reunion.reunite(s, 1, ticket, 100)
	assert(first == "waiting", "a ticket naming someone who does not list back joins nobody")
	Reunion.reunite(s, 2, ticket, 100)
	assert(describe(s, 1) == "1: 1,2" and describe(s, 66) == "none", "and the real pair still meets")
	PartyRules.leave(s, 2)
	local _, late = Reunion.reunite(s, 67, testTicket(67, { 67, 1, 2 }), 101)
	assert(late == "waiting", "nor does it get into the party they formed")

	s = PartyRules.new()
	Reunion.reunite(s, 1, ticket, 100)
	local _, otherRun = Reunion.reunite(s, 2, testTicket(1, { 1, 2 }, "other"), 100)
	assert(otherRun == "waiting", "the same people from another run are not this group")

	-- One edited ticket does not take the lead, open the group or change its difficulty.
	for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
		s = PartyRules.new()
		local honest, edited = testTicket(1, { 1, 2 }), testTicket(2, { 2, 1, 999 })
		honest.privacy, edited.difficulty = "private", "easy"
		for _, userId in ipairs(order) do
			Reunion.reunite(s, userId, if userId == 1 then honest else edited, 100)
		end
		local party = PartyRules.getPlayerParty(s, 1)
		assert(party and describe(s, 1) == "1: 1,2", "an edited ticket does not take the lead")
		assert(party.privacy == "private", "nor open the group")
		assert(party.difficulty == Config.DEFAULT_DIFFICULTY, "nor choose its difficulty")
	end

	-- With a third ticket the two honest ones outvote it, whoever arrives first.
	local orders = { { 1, 2, 3 }, { 1, 3, 2 }, { 2, 1, 3 }, { 2, 3, 1 }, { 3, 1, 2 }, { 3, 2, 1 } }
	for _, order in ipairs(orders) do
		s = PartyRules.new()
		for _, userId in ipairs(order) do
			local forges = userId == 1
			local held = if forges then testTicket(1, { 1, 2, 3 }) else testTicket(3, { 3, 2, 1 })
			Reunion.reunite(s, userId, held, 100)
		end
		assert(describe(s, 1) == "3: 3,2,1", `one forged ticket of three does not lead, got {describe(s, 1)}`)
	end

	-- 1 lists both, but 2 and 66 never listed each other, so 1 cannot bring them together.
	s = PartyRules.new()
	Reunion.reunite(s, 2, ticket, 100)
	Reunion.reunite(s, 66, testTicket(1, { 1, 66 }), 100)
	Reunion.reunite(s, 1, testTicket(1, { 1, 2, 66 }), 100)
	assert(describe(s, 1) == "1: 1,2" and describe(s, 66) == "none", "everyone in a new party lists everyone")
end

local function testReunionFollows()
	local ticket = testTicket(2, { 1, 2, 3, 4 })
	local s = PartyRules.new()
	local strangers = PartyRules.createParty(s, 50, "open")
	assert(strangers, "a stranger's party")
	Reunion.reunite(s, 1, ticket, 100)
	PartyRules.joinOpen(s, 1, strangers.id)
	local _, why = Reunion.reunite(s, 2, ticket, 101)
	assert(why == "waiting" and #strangers.members == 2, "a companion is not followed into a stranger's party")

	s = PartyRules.new()
	Reunion.reunite(s, 1, ticket, 100)
	local own = PartyRules.createParty(s, 1, "private", "easy")
	assert(own, "a companion opens their own party")
	assert(Reunion.reunite(s, 2, ticket, 101) == own, "and is followed into it")
	assert(describe(s, 2) == "1: 1,2" and own.difficulty == "easy", "but it stays theirs, as they set it up")

	assert(PartyRules.kick(s, 1, 2), "the leader kicks them")
	PartyRules.leave(s, 2)
	s.departed = {}
	Reunion.reunite(s, 2, ticket, 101)
	assert(PartyRules.getPlayerParty(s, 2) ~= own, "and no ticket brings them back in")
	own.kicked = nil
	PartyRules.removePlayer(s, 2)
	Reunion.reunite(s, 2, ticket, 101)

	PartyRules.setPrivacy(s, 1, "open")
	PartyRules.joinOpen(s, 50, own.id)
	PartyRules.joinOpen(s, 51, own.id)
	local _, full = Reunion.reunite(s, 3, ticket, 102)
	assert(full == "party_full" and #own.members == Config.PARTY_MAX_PLAYERS, "no seat is kept for a late one")

	assert(PartyRules.lockForRun(s, 1), "the party launches")
	Reunion.reunite(s, 4, ticket, 103)
	assert(describe(s, 4) == "3: 3,4", "the ones it left behind make their own")
end

local function testReunionForgets()
	local ticket = testTicket(1, { 1, 2, 3 })
	local function reunited(): State
		local s = PartyRules.new()
		Reunion.reunite(s, 1, ticket, 100)
		Reunion.reunite(s, 2, ticket, 100)
		return s
	end

	local s = reunited()
	PartyRules.kick(s, 1, 2)
	Reunion.reunite(s, 3, ticket, 101)
	assert(describe(s, 3) == "1: 1,3" and describe(s, 2) == "none", "a kicked member is not brought back")

	s = reunited()
	PartyRules.kick(s, 1, 2)
	PartyRules.leave(s, 1)
	local _, afterLeaving = Reunion.reunite(s, 3, ticket, 101)
	assert(afterLeaving == "waiting", "nor is anyone who left, or was kicked, paired again")

	s = reunited()
	PartyRules.kick(s, 1, 2)
	PartyRules.removePlayer(s, 2)
	local _, resent = Reunion.reunite(s, 2, ticket, 101)
	assert(resent == "left_group" and describe(s, 2) == "none", "sending the ticket again does not undo a kick")

	s = reunited()
	PartyRules.removePlayer(s, 2)
	Reunion.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "but somebody who only lost the connection gets back in")

	s = reunited()
	local launch = PartyRules.lockForRun(s, 1)
	assert(launch, "the pair launches")
	local _, launched = Reunion.reunite(s, 3, ticket, 101)
	assert(launched == "waiting", "a party on its way to a run takes nobody")
	PartyRules.removePlayer(s, 3)
	PartyRules.unlockParty(s, launch.partyId)
	Reunion.reunite(s, 3, ticket, 102)
	assert(describe(s, 3) == "1: 1,2,3", "but one whose teleport failed still takes its own back")

	s = PartyRules.new()
	Reunion.reunite(s, 1, ticket, 100)
	PartyRules.removePlayer(s, 1)
	assert(next(s.returns) == nil, "leaving the server ends the wait")
	Reunion.reunite(s, 1, ticket, 100)
	PartyRules.lockForRun(s, 1)
	assert(next(s.returns) == nil, "and so does launching alone")
end

local function testInviteWhileWaiting()
	local ticket = testTicket(1, { 1, 2 })
	local s = PartyRules.new()
	Reunion.reunite(s, 1, ticket, 100)
	local none, why = PartyRules.inviteWithParty(s, 1, 1, "hard", 100)
	assert(none == nil and why == "cannot_invite_self", "an invitation that cannot be sent")
	assert(describe(s, 1) == "none", "leaves no party behind")
	assert(next(s.departed) == nil, "does not count as leaving the group")
	Reunion.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "nor ends the wait for the group")

	s = PartyRules.new()
	Reunion.reunite(s, 1, ticket, 100)
	assert(PartyRules.inviteWithParty(s, 1, 50, "hard", 100), "one that can be sent")
	local own = PartyRules.getPlayerParty(s, 1)
	assert(own and own.privacy == "private" and own.difficulty == "hard", "opens a private party for it")
	assert(PartyRules.inviteWithParty(s, 1, 51, "easy", 100), "and the next one")
	assert(PartyRules.getPlayerParty(s, 1) == own, "comes from the same party")
	Reunion.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "which the group still comes back to")

	PartyRules.kick(s, 1, 2)
	assert(PartyRules.inviteWithParty(s, 1, 1, "hard", 102) == nil, "a refused invitation")
	assert(PartyRules.getPlayerParty(s, 1) == own, "does not undo a party that was already there")
end

function Reunion.selfTest()
	testReunionForms()
	testReunionSettles()
	testReunionForged()
	testReunionFollows()
	testReunionForgets()
	testInviteWhileWaiting()
end

return Reunion
