--!strict
--[[
	Pure Party state machine (`plans/gdd/systems.md`, `plans/roadmap.md HS-03 / HS-24`).

	No Roblox services: manages open/private parties up to `Config.PARTY_MAX_PLAYERS` (4),
	private-party invitations with `Config.PARTY_INVITE_SECONDS` expiry, leader kick, automatic
	leader transfer to the longest-standing remaining member on disconnect, and run-launch locking.
	`Reunion` puts a party back together when its members return from a run; its state is kept here
	because leaving, being kicked and launching change it.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Difficulty = require(script.Parent.Parent.Parent.core.Difficulty)

local PartyRules = {}

-- Room for every id a few times over. A longer text is not a choice.
local MAX_PROTOCOLS_TEXT = 128

export type Privacy = "open" | "private"

export type Party = {
	id: string,
	leaderId: number,
	privacy: Privacy,
	difficulty: string,
	-- The protocols the leader asked for. Which of them are allowed depends on who is in the group, the
	-- difficulty and the week, so whoever reads them works that out.
	protocols: { string },
	locked: boolean,
	-- Ordered oldest-to-newest so leader transfer always promotes the longest-standing member.
	members: { number },
	-- Whom the leader kicked: an open party is not open to them until they are invited again.
	kicked: { [number]: boolean }?,
	-- Set on a party that `Reunion.reunite` formed: whose places it is still putting back, and until when.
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
	-- invited[targetId][fromId] = until when that player cannot invite them again: declining an
	-- invitation must not bring the next one at once. By player and not by party, because whoever wants
	-- to insist can make a new party.
	invited: { [number]: { [number]: number } },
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
	-- Comma-separated, as they travel in the teleport data; nil when there are none.
	protocols: string?,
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
		invited = {},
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
	for targetId, senders in pairs(state.invited) do
		for fromId, untilTime in pairs(senders) do
			if now >= untilTime then
				senders[fromId] = nil
			end
		end
		if next(senders) == nil then
			state.invited[targetId] = nil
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

-- Whether they left, or were kicked from, the group of that run.
function PartyRules.hasDeparted(state: State, runId: string, userId: number): boolean
	return state.departed[departureKey(runId, userId)] == true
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

-- `ids` once each and in the listed order, or nil unless it is a list of protocols and nothing else.
local function knownProtocols(ids: any): { string }?
	if type(ids) ~= "table" then
		return nil
	end
	local listed = 0
	for _, id in ipairs(ids) do
		listed += 1
		if not Config.PROTOCOLS[id] then
			return nil
		end
	end
	for _ in pairs(ids) do
		listed -= 1
	end
	-- What `ipairs` did not reach: a named key, or what comes after a hole.
	if listed ~= 0 then
		return nil
	end
	local known: { string } = {}
	for _, id in ipairs(Config.PROTOCOL_ORDER) do
		if table.find(ids, id) then
			table.insert(known, id)
		end
	end
	return known
end

-- A choice as a client sends it: comma-separated ids, "" for none. nil if it is anything else.
function PartyRules.readProtocols(text: any): { string }?
	if type(text) ~= "string" or #text > MAX_PROTOCOLS_TEXT then
		return nil
	end
	return knownProtocols(if text == "" then {} else string.split(text, ","))
end

-- Creates a new party with `userId` as leader. Leaves any previous party first cleanly. `protocols` are
-- the ones that player had chosen alone.
function PartyRules.createParty(
	state: State,
	userId: number,
	privacy: any?,
	difficulty: any?,
	protocols: any?
): (Party?, string?)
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
		protocols = knownProtocols(protocols) or {},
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

local function encodeProtocols(ids: { string }): string?
	return if #ids > 0 then table.concat(ids, ",") else nil
end

function PartyRules.setProtocols(state: State, userId: number, ids: any): (boolean, string?)
	local known = knownProtocols(ids)
	if not known then
		return false, "invalid_protocols"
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
	party.protocols = known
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
	if target.kicked and target.kicked[userId] then
		return false, "kicked"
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
	state.invited[userId] = nil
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

	local senders: { [number]: number } = state.invited[targetId] or {}
	if senders[leaderId] then
		return nil, "already_invited"
	end
	state.invited[targetId] = senders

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
	if party.kicked then
		party.kicked[targetId] = nil
	end
	senders[leaderId] = invite.expiresAt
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
	now: number,
	soloProtocols: any?
): (Invite?, string?)
	if PartyRules.getPlayerParty(state, userId) then
		return PartyRules.invite(state, userId, targetId, now)
	end
	PartyRules.createParty(state, userId, "private", soloDifficulty, soloProtocols)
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
	state.invited[targetId] = nil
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
	local kicked: { [number]: boolean } = party.kicked or {}
	kicked[targetId] = true
	party.kicked = kicked
	return true, nil
end

-- Locks a party for teleport/run launch (leader only) or builds a solo launch payload when the
-- player is not in any party.
function PartyRules.lockForRun(
	state: State,
	userId: number,
	soloDifficulty: any?,
	soloProtocols: any?
): (LaunchPayload?, string?)
	local party = PartyRules.getPlayerParty(state, userId)
	if not party then
		state.returns[userId] = nil
		local diff = if Difficulty.isValid(soloDifficulty) then soloDifficulty :: string else Config.DEFAULT_DIFFICULTY
		return {
			partyId = nil,
			leaderId = userId,
			difficulty = diff,
			members = { userId },
			protocols = encodeProtocols(knownProtocols(soloProtocols) or {}),
		},
			nil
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
		protocols = encodeProtocols(party.protocols),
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
	state.invited[userId] = nil
	state.returns[userId] = nil
	local _, reason, newLeader = PartyRules.leave(state, userId)
	return reason, newLeader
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
	local okBack, errBack = PartyRules.joinOpen(s, 104, p1.id)
	assert(not okBack and errBack == "kicked", "a kicked player does not walk back in")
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
	assert(PartyRules.respondInvite(s, 105, p1.id, false, 201), "105 declines")
	local _, errAgain = PartyRules.invite(s, 101, 105, 202)
	assert(errAgain == "already_invited", "the same player cannot insist at once")
	local soon = 200 + Config.PARTY_INVITE_SECONDS
	assert(PartyRules.invite(s, 101, 105, soon), "and can once that time is over")
	local okAcc, resAcc = PartyRules.respondInvite(s, 105, p1.id, true, 205)
	assert(okAcc and resAcc == "joined" and #p1.members == 4, "valid invite joins private party")
	assert(PartyRules.kick(s, 101, 105) and PartyRules.setPrivacy(s, 101, "open"), "the leader kicks 105 and opens up")
	assert(not PartyRules.joinOpen(s, 105, p1.id), "105 cannot come back")
	assert(PartyRules.invite(s, 101, 105, soon + 1), "until they are invited")
	assert(PartyRules.joinOpen(s, 105, p1.id) and #p1.members == 4, "and then by either way")
	PartyRules.setPrivacy(s, 101, "private")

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

local function testProtocols()
	local s = PartyRules.new()
	local party = PartyRules.createParty(s, 1, "open")
	assert(party and #party.protocols == 0, "a new party has none")
	PartyRules.joinOpen(s, 2, party.id)

	local function refusal(userId: number, ids: any): string?
		local ok, why = PartyRules.setProtocols(s, userId, ids)
		assert(ok == (why == nil), "a refusal says why")
		return why
	end
	local chosen = { "blood", "horde", "blood" }
	assert(refusal(1, chosen) == nil, "the leader chooses them")
	assert(table.concat(party.protocols, ",") == "horde,blood", "kept once each, in the listed order")
	table.clear(chosen)
	assert(#party.protocols == 2, "and apart from the caller's list")
	assert(refusal(2, { "steel" }) == "not_leader", "a member does not")
	assert(refusal(9, { "steel" }) == "not_in_party", "nor does a player without a party")
	for _, wrong in
		ipairs({ { "steel", "nope" }, { 7 }, "steel", false, { horde = true }, { "steel", x = 1 } } :: { any })
	do
		assert(refusal(1, wrong) == "invalid_protocols", "a malformed choice is refused whole")
	end
	assert(refusal(1, { [2] = "steel" }) == "invalid_protocols", "and so is a list with a hole")
	assert(table.concat(party.protocols, ",") == "horde,blood", "none of which clears what was chosen")

	local launch = PartyRules.lockForRun(s, 1)
	assert(launch and launch.protocols == "horde,blood", "the launch carries them")
	assert(refusal(1, {}) == "party_locked", "they do not change once it is launching")
	PartyRules.unlockParty(s, launch.partyId)
	assert(refusal(1, {}) == nil and #party.protocols == 0, "and can be turned off again")
	local without = PartyRules.lockForRun(s, 1)
	assert(without and without.protocols == nil, "a launch without any names none")

	local solo = PartyRules.lockForRun(s, 9, "hard", { "frailBond", "steel" })
	assert(solo and solo.protocols == "steel,frailBond", "a solo player's go with them")
	for _, wrong in ipairs({ { "nope" }, "steel" } :: { any }) do
		local plain = PartyRules.lockForRun(s, 9, "hard", wrong)
		assert(plain and plain.protocols == nil and plain.difficulty == "hard", "an unknown one leaves none")
	end
end

local function testReadProtocols()
	local function read(text: any): string?
		local ids = PartyRules.readProtocols(text)
		return if ids then table.concat(ids, ",") else nil
	end
	assert(read("blood,horde") == "horde,blood", "a client's choice, in the listed order")
	assert(read("") == "", "an empty one turns them all off")
	for _, wrong in
		ipairs(
			{ "nope", "horde,nope", "horde,", ",", " horde", string.rep("horde,", 40) .. "horde", 7, false } :: { any }
		)
	do
		assert(read(wrong) == nil, `{wrong} is refused, not read as none`)
	end
end

-- What the leader chose belongs to the party, whatever happens around it.
local function testProtocolsSurvive()
	local s = PartyRules.new()
	local party = PartyRules.createParty(s, 1, "open", "hard", { "steel", "horde" })
	assert(party, "a party made by a player who had chosen some")
	local function kept(): boolean
		return table.concat(party.protocols, ",") == "horde,steel"
	end
	assert(kept(), "starts with them")

	PartyRules.joinOpen(s, 2, party.id)
	assert(PartyRules.invite(s, 1, 3, 100) and PartyRules.respondInvite(s, 3, party.id, true, 101), "3 is invited")
	assert(#party.members == 3 and kept(), "they survive new members")

	PartyRules.leave(s, 1)
	assert(party.leaderId == 2 and kept(), "a new leader")
	assert(PartyRules.setProtocols(s, 2, { "horde", "steel" }) and kept(), "who can now choose")

	local launch = PartyRules.lockForRun(s, 2)
	assert(launch and launch.protocols == "horde,steel", "a launch")
	PartyRules.unlockParty(s, launch.partyId)
	assert(kept(), "that fails")

	assert(PartyRules.inviteWithParty(s, 9, 8, "hard", 100, { "blood" }), "a solo player who invites somebody")
	local own = PartyRules.getPlayerParty(s, 9)
	assert(own and table.concat(own.protocols, ",") == "blood", "keeps theirs in the party it opens")
	local plain = PartyRules.createParty(s, 7, "open", "hard", { "nope" })
	assert(plain and #plain.protocols == 0, "an unknown one leaves none")
end

function PartyRules.selfTest()
	testParties()
	testProtocols()
	testReadProtocols()
	testProtocolsSurvive()
end

return PartyRules
