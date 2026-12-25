--!strict
--[[
	Pure Party state machine (`plans/gdd/systems.md`, `plans/roadmap.md HS-03 / HS-24`).

	No Roblox services: manages open/private parties up to `Config.PARTY_MAX_PLAYERS` (4),
	private-party invitations with `Config.PARTY_INVITE_SECONDS` expiry, leader kick, automatic
	leader transfer to the longest-standing remaining member on disconnect, run-launch locking, and
	putting a party back together when its members return from a run (`reunite`).
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Difficulty = require(script.Parent.Parent.Parent.core.Difficulty)

local PartyRules = {}

export type Privacy = "open" | "private"

export type Party = {
	id: string,
	leaderId: number,
	privacy: Privacy,
	difficulty: string,
	locked: boolean,
	-- Ordered oldest-to-newest so leader transfer always promotes the longest-standing member.
	members: { number },
	-- Set on a party that `reunite` formed: whose places it is still putting back, and until when.
	reunion: Reunion?,
}

-- Same shape as `TravelPlan.Ticket`. Declared here because no feature requires another by path.
export type Ticket = {
	runId: string,
	leaderId: number,
	privacy: string,
	difficulty: string,
	-- Oldest first.
	members: { number },
}

export type Reunion = {
	runId: string,
	order: { number },
	-- nil when no leader has most of the tickets.
	leaderId: number?,
	settlesAt: number,
}

export type Invite = {
	partyId: string,
	fromId: number,
	targetId: number,
	expiresAt: number,
}

export type State = {
	nextId: number,
	parties: { [string]: Party },
	playerParty: { [number]: string },
	-- invites[targetId][partyId] = Invite
	invites: { [number]: { [string]: Invite } },
	-- Who came back from a run and may still be regrouped, by user id.
	returns: { [number]: Ticket },
	-- Who left or was kicked from the group of a run, by `departureKey`. It outlives their connection:
	-- the ticket can be sent again.
	departed: { [string]: boolean },
}

export type LaunchPayload = {
	partyId: string?,
	leaderId: number,
	difficulty: string,
	members: { number },
	privacy: string?,
}

function PartyRules.isValidPrivacy(privacy: any): boolean
	return privacy == "open" or privacy == "private"
end

function PartyRules.new(): State
	return {
		nextId = 1,
		parties = {},
		playerParty = {},
		invites = {},
		returns = {},
		departed = {},
	}
end

function PartyRules.getPlayerParty(state: State, userId: number): Party?
	local partyId = state.playerParty[userId]
	if not partyId then
		return nil
	end
	return state.parties[partyId]
end

local function clearInvitesForParty(state: State, partyId: string)
	for targetId, bucket in pairs(state.invites) do
		bucket[partyId] = nil
		if next(bucket) == nil then
			state.invites[targetId] = nil
		end
	end
end

function PartyRules.pruneExpiredInvites(state: State, now: number): { Invite }
	local expired: { Invite } = {}
	for targetId, bucket in pairs(state.invites) do
		for partyId, invite in pairs(bucket) do
			if now >= invite.expiresAt or state.parties[partyId] == nil then
				table.insert(expired, invite)
				bucket[partyId] = nil
			end
		end
		if next(bucket) == nil then
			state.invites[targetId] = nil
		end
	end
	return expired
end

function PartyRules.getPendingInvites(state: State, targetId: number, now: number): { Invite }
	PartyRules.pruneExpiredInvites(state, now)
	local bucket = state.invites[targetId]
	if not bucket then
		return {}
	end
	local out: { Invite } = {}
	for _, invite in pairs(bucket) do
		table.insert(out, invite)
	end
	table.sort(out, function(a, b)
		return a.expiresAt < b.expiresAt
	end)
	return out
end

local function departureKey(runId: string, userId: number): string
	return `{runId}/{userId}`
end

-- Whether `party` has the group `userId` came back from that run with, or what is left of it.
local function isGroupOf(state: State, party: Party, userId: number, runId: string): boolean
	if party.reunion and party.reunion.runId == runId then
		return true
	end
	for _, memberId in ipairs(party.members) do
		local other = state.returns[memberId]
		if memberId ~= userId and other and other.runId == runId then
			return true
		end
	end
	return false
end

-- Removes `userId` from their current party. Promotes the longest-standing remaining member if the
-- leader leaves, or disbands the party when the last member exits. Whoever leaves or is kicked from
-- the group they came back with is not brought back to it by the next one to return.
function PartyRules.leave(state: State, userId: number): (boolean, string?, number?)
	local partyId = state.playerParty[userId]
	if not partyId then
		return false, "not_in_party", nil
	end
	local party = state.parties[partyId]
	state.playerParty[userId] = nil
	local ticket = state.returns[userId]
	if ticket and party and isGroupOf(state, party, userId, ticket.runId) then
		state.departed[departureKey(ticket.runId, userId)] = true
		state.returns[userId] = nil
	end
	if not party then
		return true, nil, nil
	end

	local idx = table.find(party.members, userId)
	if idx then
		table.remove(party.members, idx)
	end

	if #party.members == 0 then
		state.parties[partyId] = nil
		clearInvitesForParty(state, partyId)
		return true, "disbanded", nil
	end

	local newLeader: number? = nil
	if party.leaderId == userId then
		party.leaderId = party.members[1]
		newLeader = party.leaderId
	end
	return true, "left", newLeader
end

-- Creates a new party with `userId` as leader. Leaves any previous party first cleanly.
function PartyRules.createParty(state: State, userId: number, privacy: any?, difficulty: any?): (Party?, string?)
	local existing = PartyRules.getPlayerParty(state, userId)
	if existing and existing.locked then
		return nil, "party_locked"
	end
	if existing then
		PartyRules.leave(state, userId)
	end

	local resolvedPrivacy: Privacy = if privacy == "private" then "private" else "open"
	local resolvedDiff = if Difficulty.isValid(difficulty) then difficulty :: string else Config.DEFAULT_DIFFICULTY
	local id = `party_{state.nextId}`
	state.nextId += 1

	local party: Party = {
		id = id,
		leaderId = userId,
		privacy = resolvedPrivacy,
		difficulty = resolvedDiff,
		locked = false,
		members = { userId },
	}
	state.parties[id] = party
	state.playerParty[userId] = id
	return party, nil
end

function PartyRules.setPrivacy(state: State, userId: number, privacy: any): (boolean, string?)
	if not PartyRules.isValidPrivacy(privacy) then
		return false, "invalid_privacy"
	end
	local party = PartyRules.getPlayerParty(state, userId)
	if not party then
		return false, "not_in_party"
	end
	if party.leaderId ~= userId then
		return false, "not_leader"
	end
	if party.locked then
		return false, "party_locked"
	end
	party.privacy = privacy :: Privacy
	return true, nil
end

function PartyRules.setDifficulty(state: State, userId: number, difficulty: any): (boolean, string?)
	if not Difficulty.isValid(difficulty) then
		return false, "invalid_difficulty"
	end
	local party = PartyRules.getPlayerParty(state, userId)
	if not party then
		return false, "not_in_party"
	end
	if party.leaderId ~= userId then
		return false, "not_leader"
	end
	if party.locked then
		return false, "party_locked"
	end
	party.difficulty = difficulty :: string
	return true, nil
end

function PartyRules.joinOpen(state: State, userId: number, partyId: string): (boolean, string?)
	local target = state.parties[partyId]
	if not target then
		return false, "party_not_found"
	end
	if target.locked then
		return false, "party_locked"
	end
	if target.privacy ~= "open" then
		return false, "party_private"
	end
	if table.find(target.members, userId) ~= nil then
		return true, nil
	end
	if #target.members >= Config.PARTY_MAX_PLAYERS then
		return false, "party_full"
	end
	local current = PartyRules.getPlayerParty(state, userId)
	if current and current.locked then
		return false, "party_locked"
	end
	if current then
		PartyRules.leave(state, userId)
	end
	table.insert(target.members, userId)
	state.playerParty[userId] = target.id
	if state.invites[userId] then
		state.invites[userId][target.id] = nil
	end
	return true, nil
end

function PartyRules.invite(state: State, leaderId: number, targetId: number, now: number): (Invite?, string?)
	PartyRules.pruneExpiredInvites(state, now)
	if leaderId == targetId then
		return nil, "cannot_invite_self"
	end
	local party = PartyRules.getPlayerParty(state, leaderId)
	if not party then
		return nil, "not_in_party"
	end
	if party.leaderId ~= leaderId then
		return nil, "not_leader"
	end
	if party.locked then
		return nil, "party_locked"
	end
	if #party.members >= Config.PARTY_MAX_PLAYERS then
		return nil, "party_full"
	end
	if table.find(party.members, targetId) ~= nil then
		return nil, "already_in_party"
	end
	local targetParty = PartyRules.getPlayerParty(state, targetId)
	if targetParty and targetParty.locked then
		return nil, "target_locked"
	end

	local bucket = state.invites[targetId]
	if not bucket then
		bucket = {}
		state.invites[targetId] = bucket
	end
	local invite: Invite = {
		partyId = party.id,
		fromId = leaderId,
		targetId = targetId,
		expiresAt = now + Config.PARTY_INVITE_SECONDS,
	}
	bucket[party.id] = invite
	return invite, nil
end

-- Invites on behalf of a player who may have no party: it opens a private one for them, and undoes it
-- if the invitation cannot be sent. Undoing it is not leaving, so a player who was waiting for the
-- group they came back from still is.
function PartyRules.inviteWithParty(
	state: State,
	userId: number,
	targetId: number,
	soloDifficulty: any?,
	now: number
): (Invite?, string?)
	if PartyRules.getPlayerParty(state, userId) then
		return PartyRules.invite(state, userId, targetId, now)
	end
	PartyRules.createParty(state, userId, "private", soloDifficulty)
	local invite, err = PartyRules.invite(state, userId, targetId, now)
	if not invite then
		PartyRules.leave(state, userId)
	end
	return invite, err
end

function PartyRules.respondInvite(
	state: State,
	targetId: number,
	partyId: string,
	accept: boolean,
	now: number
): (boolean, string?)
	PartyRules.pruneExpiredInvites(state, now)
	local bucket = state.invites[targetId]
	local invite = bucket and bucket[partyId]
	if not invite then
		return false, "invite_expired"
	end
	bucket[partyId] = nil
	if next(bucket) == nil then
		state.invites[targetId] = nil
	end
	if not accept then
		return true, "declined"
	end

	local party = state.parties[partyId]
	if not party then
		return false, "party_not_found"
	end
	if party.locked then
		return false, "party_locked"
	end
	if #party.members >= Config.PARTY_MAX_PLAYERS then
		return false, "party_full"
	end
	local current = PartyRules.getPlayerParty(state, targetId)
	if current and current.locked then
		return false, "party_locked"
	end
	if current then
		PartyRules.leave(state, targetId)
	end
	table.insert(party.members, targetId)
	state.playerParty[targetId] = party.id
	return true, "joined"
end

function PartyRules.kick(state: State, leaderId: number, targetId: number): (boolean, string?)
	if leaderId == targetId then
		return false, "cannot_kick_self"
	end
	local party = PartyRules.getPlayerParty(state, leaderId)
	if not party then
		return false, "not_in_party"
	end
	if party.leaderId ~= leaderId then
		return false, "not_leader"
	end
	if party.locked then
		return false, "party_locked"
	end
	if table.find(party.members, targetId) == nil then
		return false, "target_not_in_party"
	end
	PartyRules.leave(state, targetId)
	return true, nil
end

-- Locks a party for teleport/run launch (leader only) or builds a solo launch payload when the
-- player is not in any party.
function PartyRules.lockForRun(state: State, userId: number, soloDifficulty: any?): (LaunchPayload?, string?)
	local party = PartyRules.getPlayerParty(state, userId)
	if not party then
		state.returns[userId] = nil
		local diff = if Difficulty.isValid(soloDifficulty) then soloDifficulty :: string else Config.DEFAULT_DIFFICULTY
		return {
			partyId = nil,
			leaderId = userId,
			difficulty = diff,
			members = { userId },
		}, nil
	end
	if party.leaderId ~= userId then
		return nil, "not_leader"
	end
	if party.locked then
		return nil, "party_locked"
	end
	-- The members stay in `returns`: if the teleport fails, whoever returns next still finds them.
	-- If it works, leaving the server ends their wait.
	party.locked = true
	clearInvitesForParty(state, party.id)
	return {
		partyId = party.id,
		leaderId = party.leaderId,
		difficulty = party.difficulty,
		members = table.clone(party.members),
		privacy = party.privacy :: string,
	},
		nil
end

function PartyRules.unlockParty(state: State, partyId: string?): boolean
	if not partyId then
		return false
	end
	local party = state.parties[partyId]
	if not party then
		return false
	end
	party.locked = false
	return true
end

function PartyRules.removePlayer(state: State, userId: number): (string?, number?)
	state.invites[userId] = nil
	state.returns[userId] = nil
	local _, reason, newLeader = PartyRules.leave(state, userId)
	return reason, newLeader
end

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
local function restoreOrder(party: Party, reunion: Reunion)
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

-- What more than half of the group's tickets say, or nil: a forged one never speaks for the others.
-- With two that disagree there is no telling which one it is, and neither counts.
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
local function countVotes(state: State, reunion: Reunion, group: { number })
	reunion.order = majorityOrder(state, group)
	reunion.leaderId = majority(state, group, function(ticket)
		return ticket.leaderId
	end)
end

local function formReunion(state: State, group: { number }, now: number): (Party?, string?)
	local reunion: Reunion = {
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
function PartyRules.reunite(state: State, userId: number, ticket: Ticket, now: number): (Party?, string?)
	if not table.find(ticket.members, userId) then
		return nil, "not_listed"
	end
	if PartyRules.getPlayerParty(state, userId) then
		return nil, "in_party"
	end
	if state.departed[departureKey(ticket.runId, userId)] then
		return nil, "left_group"
	end
	state.returns[userId] = ticket

	local allies = alliesOf(state, userId)
	local full = false
	for _, allyId in ipairs(allies) do
		local party = PartyRules.getPlayerParty(state, allyId)
		if party and party.leaderId == allyId and not party.locked then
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

local function testParties()
	local s = PartyRules.new()

	-- 1. Create open party and join up to 4 players; 5th player rejected.
	local p1, err1 = PartyRules.createParty(s, 101, "open", "hard")
	assert(
		p1 ~= nil and err1 == nil and p1.leaderId == 101 and p1.privacy == "open" and p1.difficulty == "hard",
		"create open party"
	)
	assert((PartyRules.joinOpen(s, 102, p1.id)) == true, "member 2 joins open party")
	assert((PartyRules.joinOpen(s, 103, p1.id)) == true, "member 3 joins open party")
	assert((PartyRules.joinOpen(s, 104, p1.id)) == true, "member 4 joins open party")
	local ok5, err5 = PartyRules.joinOpen(s, 105, p1.id)
	assert(not ok5 and err5 == "party_full", "5th player blocked at PARTY_MAX_PLAYERS = 4")

	-- 2. Non-leader cannot change privacy, difficulty, kick, or launch.
	local okPriv, errPriv = PartyRules.setPrivacy(s, 102, "private")
	assert(not okPriv and errPriv == "not_leader", "non-leader cannot change privacy")
	local okKick, errKick = PartyRules.kick(s, 102, 103)
	assert(not okKick and errKick == "not_leader", "non-leader cannot kick")
	local launchNonLeader, errLaunch = PartyRules.lockForRun(s, 102)
	assert(launchNonLeader == nil and errLaunch == "not_leader", "non-leader cannot start run")

	-- 3. Leader kicks member 104, switches to private; open join now refused.
	assert((PartyRules.kick(s, 101, 104)) == true, "leader kicks member 4")
	assert(#p1.members == 3 and PartyRules.getPlayerParty(s, 104) == nil, "kicked member removed")
	assert((PartyRules.setPrivacy(s, 101, "private")) == true, "leader sets party private")
	local okPrivJoin, errPrivJoin = PartyRules.joinOpen(s, 105, p1.id)
	assert(not okPrivJoin and errPrivJoin == "party_private", "private party refuses direct join")

	-- 4. Private invite expiry and accept flow.
	local inv1, invErr = PartyRules.invite(s, 101, 105, 100)
	assert(
		inv1 ~= nil and invErr == nil and inv1.expiresAt == 100 + Config.PARTY_INVITE_SECONDS,
		"invite created with TTL"
	)
	local okExp, errExp = PartyRules.respondInvite(s, 105, p1.id, true, 100 + Config.PARTY_INVITE_SECONDS + 0.1)
	assert(not okExp and errExp == "invite_expired", "expired invite rejected")

	local inv2 = PartyRules.invite(s, 101, 105, 200)
	assert(inv2 ~= nil, "re-invite succeeds")
	local okAcc, resAcc = PartyRules.respondInvite(s, 105, p1.id, true, 205)
	assert(okAcc and resAcc == "joined" and #p1.members == 4, "valid invite joins private party")

	-- 5. Leader disconnect transfers leadership to longest-standing member (102).
	local reason, newLeader = PartyRules.removePlayer(s, 101)
	assert(reason == "left" and newLeader == 102 and p1.leaderId == 102, "leader transfers to longest-standing member")

	-- 6. New leader locks party for launch; locked party refuses joins/kicks until unlocked.
	local payload, lockErr = PartyRules.lockForRun(s, 102)
	assert(
		payload ~= nil and lockErr == nil and payload.leaderId == 102 and #payload.members == 3,
		"leader locks party for run"
	)
	local okKickLocked, errKickLocked = PartyRules.kick(s, 102, 103)
	assert(not okKickLocked and errKickLocked == "party_locked", "locked party blocks kick")
	assert(PartyRules.unlockParty(s, payload.partyId), "unlocks party after teleport failure")

	-- 7. Solo player without a party launches directly.
	local soloPayload, soloErr = PartyRules.lockForRun(s, 999, "deadzone")
	assert(
		soloPayload ~= nil and soloErr == nil and #soloPayload.members == 1 and soloPayload.difficulty == "deadzone",
		"solo launch works"
	)
	assert(payload.privacy == "private" and soloPayload.privacy == nil, "only a party has a privacy to carry")
end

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
		local alone, why = PartyRules.reunite(s, order[1], ticket, 100)
		assert(alone == nil and why == "waiting", "one alone waits for the others")
		assert(describe(s, order[1]) == "none", "and waits without a party")
		local party, how = PartyRules.reunite(s, order[2], ticket, 101)
		assert(party and how == "formed" and describe(s, 1) == "2: 1,2", "two return and the original leader leads")
		assert(PartyRules.getPlayerParty(s, 2) == party, "both are in the same party")
		assert(party.difficulty == "hard" and party.privacy == "open", "with the settings they left with")
		local again, inParty = PartyRules.reunite(s, 1, ticket, 102)
		assert(again == nil and inParty == "in_party", "a player with a party is not regrouped")
	end

	local s = PartyRules.new()
	local none, notListed = PartyRules.reunite(s, 9, ticket, 100)
	assert(none == nil and notListed == "not_listed" and s.returns[9] == nil, "a ticket for other people")
	local odd = testTicket(1, { 1, 2 })
	odd.privacy, odd.difficulty = "public", "impossible"
	PartyRules.reunite(s, 1, odd, 100)
	local party = PartyRules.reunite(s, 2, odd, 100)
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
			PartyRules.reunite(s, userId, ticket, 100)
		end
		assert(describe(s, 1) == "2: 1,2,3,4", `arriving {table.concat(order, ",")} gives {describe(s, 1)}`)
	end

	local s = PartyRules.new()
	PartyRules.reunite(s, 4, ticket, 100)
	PartyRules.reunite(s, 3, ticket, 100)
	assert(describe(s, 3) == "3: 3,4", "without the leader the oldest one leads")
	local _, how = PartyRules.reunite(s, 1, ticket, 110)
	assert(how == "joined", "a later one joins the party that is already there")
	assert(describe(s, 3) == "1: 1,3,4", "an older one takes over while the group settles")
	PartyRules.reunite(s, 2, ticket, settled - 0.1)
	assert(describe(s, 3) == "2: 1,2,3,4", "and the original leader does, if they make it in time")

	s = PartyRules.new()
	PartyRules.reunite(s, 4, ticket, 100)
	PartyRules.reunite(s, 3, ticket, 100)
	PartyRules.reunite(s, 2, ticket, settled)
	assert(describe(s, 3) == "3: 3,4,2", "a leader who returns late goes last and does not lead")

	-- Tickets of one run can disagree when they were written at different moments.
	local early, later = testTicket(3, { 1, 2, 3 }), testTicket(1, { 2, 1 })
	for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
		s = PartyRules.new()
		for _, userId in ipairs(order) do
			PartyRules.reunite(s, userId, if userId == 1 then later else early, 100)
		end
		assert(describe(s, 1) == "1: 1,2", "tickets that disagree give the same party whoever arrived first")
	end
end

local function testReunionForged()
	local ticket = testTicket(1, { 1, 2 })
	local s = PartyRules.new()
	PartyRules.reunite(s, 66, testTicket(66, { 66, 1, 2 }), 100)
	local _, first = PartyRules.reunite(s, 1, ticket, 100)
	assert(first == "waiting", "a ticket naming someone who does not list back joins nobody")
	PartyRules.reunite(s, 2, ticket, 100)
	assert(describe(s, 1) == "1: 1,2" and describe(s, 66) == "none", "and the real pair still meets")
	PartyRules.leave(s, 2)
	local _, late = PartyRules.reunite(s, 67, testTicket(67, { 67, 1, 2 }), 101)
	assert(late == "waiting", "nor does it get into the party they formed")

	s = PartyRules.new()
	PartyRules.reunite(s, 1, ticket, 100)
	local _, otherRun = PartyRules.reunite(s, 2, testTicket(1, { 1, 2 }, "other"), 100)
	assert(otherRun == "waiting", "the same people from another run are not this group")

	-- One edited ticket does not take the lead, open the group or change its difficulty.
	for _, order in ipairs({ { 1, 2 }, { 2, 1 } }) do
		s = PartyRules.new()
		local honest, edited = testTicket(1, { 1, 2 }), testTicket(2, { 2, 1, 999 })
		honest.privacy, edited.difficulty = "private", "easy"
		for _, userId in ipairs(order) do
			PartyRules.reunite(s, userId, if userId == 1 then honest else edited, 100)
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
			PartyRules.reunite(s, userId, held, 100)
		end
		assert(describe(s, 1) == "3: 3,2,1", `one forged ticket of three does not lead, got {describe(s, 1)}`)
	end

	-- 1 lists both, but 2 and 66 never listed each other, so 1 cannot bring them together.
	s = PartyRules.new()
	PartyRules.reunite(s, 2, ticket, 100)
	PartyRules.reunite(s, 66, testTicket(1, { 1, 66 }), 100)
	PartyRules.reunite(s, 1, testTicket(1, { 1, 2, 66 }), 100)
	assert(describe(s, 1) == "1: 1,2" and describe(s, 66) == "none", "everyone in a new party lists everyone")
end

local function testReunionFollows()
	local ticket = testTicket(2, { 1, 2, 3, 4 })
	local s = PartyRules.new()
	local strangers = PartyRules.createParty(s, 50, "open")
	assert(strangers, "a stranger's party")
	PartyRules.reunite(s, 1, ticket, 100)
	PartyRules.joinOpen(s, 1, strangers.id)
	local _, why = PartyRules.reunite(s, 2, ticket, 101)
	assert(why == "waiting" and #strangers.members == 2, "a companion is not followed into a stranger's party")

	s = PartyRules.new()
	PartyRules.reunite(s, 1, ticket, 100)
	local own = PartyRules.createParty(s, 1, "private", "easy")
	assert(own, "a companion opens their own party")
	assert(PartyRules.reunite(s, 2, ticket, 101) == own, "and is followed into it")
	assert(describe(s, 2) == "1: 1,2" and own.difficulty == "easy", "but it stays theirs, as they set it up")

	PartyRules.setPrivacy(s, 1, "open")
	PartyRules.joinOpen(s, 50, own.id)
	PartyRules.joinOpen(s, 51, own.id)
	local _, full = PartyRules.reunite(s, 3, ticket, 102)
	assert(full == "party_full" and #own.members == Config.PARTY_MAX_PLAYERS, "no seat is kept for a late one")

	assert(PartyRules.lockForRun(s, 1), "the party launches")
	PartyRules.reunite(s, 4, ticket, 103)
	assert(describe(s, 4) == "3: 3,4", "the ones it left behind make their own")
end

local function testReunionForgets()
	local ticket = testTicket(1, { 1, 2, 3 })
	local function reunited(): State
		local s = PartyRules.new()
		PartyRules.reunite(s, 1, ticket, 100)
		PartyRules.reunite(s, 2, ticket, 100)
		return s
	end

	local s = reunited()
	PartyRules.kick(s, 1, 2)
	PartyRules.reunite(s, 3, ticket, 101)
	assert(describe(s, 3) == "1: 1,3" and describe(s, 2) == "none", "a kicked member is not brought back")

	s = reunited()
	PartyRules.kick(s, 1, 2)
	PartyRules.leave(s, 1)
	local _, afterLeaving = PartyRules.reunite(s, 3, ticket, 101)
	assert(afterLeaving == "waiting", "nor is anyone who left, or was kicked, paired again")

	s = reunited()
	PartyRules.kick(s, 1, 2)
	PartyRules.removePlayer(s, 2)
	local _, resent = PartyRules.reunite(s, 2, ticket, 101)
	assert(resent == "left_group" and describe(s, 2) == "none", "sending the ticket again does not undo a kick")

	s = reunited()
	PartyRules.removePlayer(s, 2)
	PartyRules.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "but somebody who only lost the connection gets back in")

	s = reunited()
	local launch = PartyRules.lockForRun(s, 1)
	assert(launch, "the pair launches")
	local _, launched = PartyRules.reunite(s, 3, ticket, 101)
	assert(launched == "waiting", "a party on its way to a run takes nobody")
	PartyRules.removePlayer(s, 3)
	PartyRules.unlockParty(s, launch.partyId)
	PartyRules.reunite(s, 3, ticket, 102)
	assert(describe(s, 3) == "1: 1,2,3", "but one whose teleport failed still takes its own back")

	s = PartyRules.new()
	PartyRules.reunite(s, 1, ticket, 100)
	PartyRules.removePlayer(s, 1)
	assert(next(s.returns) == nil, "leaving the server ends the wait")
	PartyRules.reunite(s, 1, ticket, 100)
	PartyRules.lockForRun(s, 1)
	assert(next(s.returns) == nil, "and so does launching alone")
end

local function testInviteWhileWaiting()
	local ticket = testTicket(1, { 1, 2 })
	local s = PartyRules.new()
	PartyRules.reunite(s, 1, ticket, 100)
	local none, why = PartyRules.inviteWithParty(s, 1, 1, "hard", 100)
	assert(none == nil and why == "cannot_invite_self", "an invitation that cannot be sent")
	assert(describe(s, 1) == "none", "leaves no party behind")
	assert(next(s.departed) == nil, "does not count as leaving the group")
	PartyRules.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "nor ends the wait for the group")

	s = PartyRules.new()
	PartyRules.reunite(s, 1, ticket, 100)
	assert(PartyRules.inviteWithParty(s, 1, 50, "hard", 100), "one that can be sent")
	local own = PartyRules.getPlayerParty(s, 1)
	assert(own and own.privacy == "private" and own.difficulty == "hard", "opens a private party for it")
	assert(PartyRules.inviteWithParty(s, 1, 51, "easy", 100), "and the next one")
	assert(PartyRules.getPlayerParty(s, 1) == own, "comes from the same party")
	PartyRules.reunite(s, 2, ticket, 101)
	assert(describe(s, 2) == "1: 1,2", "which the group still comes back to")

	PartyRules.kick(s, 1, 2)
	assert(PartyRules.inviteWithParty(s, 1, 1, "hard", 102) == nil, "a refused invitation")
	assert(PartyRules.getPlayerParty(s, 1) == own, "does not undo a party that was already there")
end

function PartyRules.selfTest()
	testParties()
	testReunionForms()
	testReunionSettles()
	testReunionForged()
	testReunionFollows()
	testReunionForgets()
	testInviteWhileWaiting()
end

return PartyRules
