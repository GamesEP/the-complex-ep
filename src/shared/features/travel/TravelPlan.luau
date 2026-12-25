--!strict
--[[
	The rules for moving a party between the two places, with no service in them.

	`server/features/travel/Travel` reads the live values (place ids, Studio, the join data) and
	asks this. Kept apart so the things that only go wrong on a published server are asserted
	offline: whether a teleport can happen at all from here, what a place believes about a payload
	a client could have forged, where a failed trip home goes next, and how long the trip took.
	See docs/places.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Difficulty = require(script.Parent.Parent.Parent.core.Difficulty)

local TravelPlan = {}

export type Launch = {
	partyId: string?,
	leaderId: number,
	difficulty: string,
	members: { number },
	privacy: string?,
	-- Comma-separated ids.
	protocols: string?,
}

-- What a Run server learns from one arriving player. Every field is optional because teleport
-- data rides through the client: it is a hint about what the Lobby intended, never an authority.
export type Arrival = {
	difficulty: string?,
	memberIds: { number }?,
	partyId: string?,
	sentAtMs: number?,
	-- Set only when the Lobby tagged the launch as the dev smoke test. A hint like the rest: the
	-- Run still asks `SmokePlan` whether this universe may act on it.
	smoke: boolean?,
	-- The Lobby server the party left from, so it can go back to the same one.
	lobbyJobId: string?,
	leaderId: number?,
	privacy: string?,
	-- What the leader asked for. The Run decides from the saved profiles which of them it may use.
	protocols: string?,
}

-- One player a Run saw, with what their teleport data said.
export type Arrived = { userId: number, arrival: Arrival }

-- What a group carries home so the Lobby can put it back together. `runId` is the Run server's own
-- id and `members` go oldest first. A client can forge all of it: `Reunion.reunite` only joins
-- players whose tickets list each other.
export type Ticket = {
	runId: string,
	leaderId: number,
	privacy: string,
	difficulty: string,
	members: { number },
}

-- A trip slower than this is a stale or forged timestamp, not a measurement.
local MAX_TRIP_MS = 5 * 60 * 1000
-- Above PARTY_MAX_PLAYERS on purpose: this is a shape bound against a forged roster, not the rule.
local MAX_MEMBERS = 16
local MAX_JOB_ID_LENGTH = 64
-- A party id is `party_` and a number; a difficulty and a privacy are one word.
local MAX_NAME_LENGTH = 32
-- Room for every protocol id and to spare: a bound against a forged value, not the rule.
local MAX_PROTOCOLS_LENGTH = 128

local FLOODED_RETRY_SECONDS = 15
local FAILURE_RETRY_SECONDS = 1

-- `Enum.TeleportResult` names that say this server will not take them, however often it is asked.
local SERVER_REFUSED: { [string]: boolean } = {
	GameFull = true,
	GameEnded = true,
	GameNotFound = true,
	Unauthorized = true,
}

--[[
	Whether a teleport to `targetPlaceId` can be attempted from this server.

	A place opened from a file has `GameId == 0`, and so does any place nobody published: there is
	no universe for the destination to belong to. Studio itself is not the obstacle — a published
	place opened in Studio teleports under Test, opening the destination as a second test server.
]]
function TravelPlan.canTeleport(targetPlaceId: number, currentPlaceId: number, gameId: number): boolean
	return gameId ~= 0 and targetPlaceId > 0 and targetPlaceId ~= currentPlaceId
end

function TravelPlan.launchData(
	launch: Launch,
	sentAtMs: number,
	smoke: boolean?,
	lobbyJobId: string?
): { [string]: any }
	return {
		smoke = if smoke then true else nil,
		partyId = launch.partyId,
		leaderId = launch.leaderId,
		difficulty = launch.difficulty,
		memberIds = launch.members,
		privacy = launch.privacy,
		protocols = launch.protocols,
		lobbyJobId = lobbyJobId,
		sentAtMs = sentAtMs,
	}
end

-- A server id is a GUID. Anything else would only make the teleport that uses it fail.
local function isJobId(value: any): boolean
	return type(value) == "string" and #value <= MAX_JOB_ID_LENGTH and string.match(value, "^[%w%-]+$") ~= nil
end

local function isName(value: any): boolean
	return type(value) == "string" and #value <= MAX_NAME_LENGTH
end

function TravelPlan.parseArrival(teleportData: any): Arrival
	local arrival: Arrival = {}
	if type(teleportData) ~= "table" then
		return arrival
	end
	local data = teleportData :: { [string]: any }
	if isName(data.difficulty) then
		arrival.difficulty = data.difficulty
	end
	if isName(data.partyId) then
		arrival.partyId = data.partyId
	end
	if type(data.sentAtMs) == "number" and data.sentAtMs == data.sentAtMs then
		arrival.sentAtMs = data.sentAtMs
	end
	if data.smoke == true then
		arrival.smoke = true
	end
	if isJobId(data.lobbyJobId) then
		arrival.lobbyJobId = data.lobbyJobId
	end
	if type(data.leaderId) == "number" and data.leaderId == data.leaderId then
		arrival.leaderId = data.leaderId
	end
	if isName(data.privacy) then
		arrival.privacy = data.privacy
	end
	if type(data.protocols) == "string" and #data.protocols <= MAX_PROTOCOLS_LENGTH then
		arrival.protocols = data.protocols
	end
	if type(data.memberIds) == "table" then
		local ids: { number } = {}
		for index, id in ipairs(data.memberIds) do
			if index > MAX_MEMBERS then
				break
			end
			if type(id) == "number" and id == id then
				table.insert(ids, id)
			end
		end
		if #ids > 0 then
			arrival.memberIds = ids
		end
	end
	return arrival
end

-- Wall-clock milliseconds from the Lobby's send to this arrival, or nil when the stamp is absent,
-- in the future, or older than any real trip.
function TravelPlan.tripMs(sentAtMs: number?, nowMs: number): number?
	if not sentAtMs then
		return nil
	end
	local elapsed = nowMs - sentAtMs
	if elapsed < 0 or elapsed > MAX_TRIP_MS then
		return nil
	end
	return elapsed
end

-- The leader most arrivals name, among those who are here; nil if they name nobody here. A client
-- writes its own arrival, so no single one decides for the group while others say otherwise.
local function electLeader(arrivals: { Arrived }): number?
	local votes: { [number]: number } = {}
	for _, arrived in ipairs(arrivals) do
		votes[arrived.userId] = 0
	end
	for _, arrived in ipairs(arrivals) do
		local named = arrived.arrival.leaderId
		if named and votes[named] then
			votes[named] += 1
		end
	end
	local elected: number? = nil
	for userId, count in pairs(votes) do
		local best = if elected then votes[elected] else 0
		-- A tie goes to the lower id, so the answer does not depend on who arrived first.
		if count > best or (elected and count == best and userId < elected) then
			elected = userId
		end
	end
	return elected
end

-- Open only if somebody says so and nobody says otherwise.
local function agreedPrivacy(arrivals: { Arrived }): string
	local privacy = "private"
	for _, arrived in ipairs(arrivals) do
		local named = arrived.arrival.privacy
		if named == "open" then
			privacy = "open"
		elseif named then
			return "private"
		end
	end
	return privacy
end

-- Oldest first: the order the party had when it launched, then whoever that roster does not name.
-- The leader's own roster counts before anybody else's.
local function rosterOrder(arrivals: { Arrived }, leaderId: number?): { number }
	local waiting: { [number]: boolean } = {}
	for _, arrived in ipairs(arrivals) do
		waiting[arrived.userId] = true
	end
	local ordered: { number } = {}
	local function take(userId: number)
		if waiting[userId] then
			waiting[userId] = nil
			table.insert(ordered, userId)
		end
	end
	local roster: { number }? = nil
	for _, arrived in ipairs(arrivals) do
		if arrived.arrival.memberIds and (not roster or arrived.userId == leaderId) then
			roster = arrived.arrival.memberIds
		end
	end
	for _, userId in ipairs(roster or {}) do
		take(userId)
	end
	for _, arrived in ipairs(arrivals) do
		take(arrived.userId)
	end
	return ordered
end

-- Who leads the group, if the arrivals agree on somebody, and everybody's user id, oldest first.
function TravelPlan.roster(arrivals: { Arrived }): (number?, { number })
	local leaderId = electLeader(arrivals)
	return leaderId, rosterOrder(arrivals, leaderId)
end

-- The arrival whose difficulty and protocols the run is played with: the leader's, else the first that
-- names a difficulty. Never the last to come in: anybody can write their own.
function TravelPlan.launchArrival(arrivals: { Arrived }): Arrival?
	local leaderId = electLeader(arrivals)
	local first: Arrival? = nil
	for _, arrived in ipairs(arrivals) do
		if Difficulty.isValid(arrived.arrival.difficulty) then
			if arrived.userId == leaderId then
				return arrived.arrival
			end
			first = first or arrived.arrival
		end
	end
	return first
end

-- The ticket for the players this Run saw, or nil when there is no group to keep together. Give it
-- those who already left too: two players only find each other if both their tickets list both.
function TravelPlan.ticketFor(runId: string, arrivals: { Arrived }, difficulty: string): Ticket?
	local leaderId, members = TravelPlan.roster(arrivals)
	if #members < 2 then
		return nil
	end
	-- `parseTicket` refuses a longer list whole.
	while #members > Config.PARTY_MAX_PLAYERS do
		table.remove(members)
	end
	return {
		runId = runId,
		leaderId = if leaderId and table.find(members, leaderId) then leaderId else members[1],
		privacy = if leaderId then agreedPrivacy(arrivals) else "private",
		difficulty = difficulty,
		members = members,
	}
end

-- The Lobby server to go back to: the one the leader left from, else the first one known.
function TravelPlan.homeServer(arrivals: { Arrived }): string?
	local leaderId = electLeader(arrivals)
	local first: string? = nil
	for _, arrived in ipairs(arrivals) do
		local jobId = arrived.arrival.lobbyJobId
		if jobId and arrived.userId == leaderId then
			return jobId
		end
		first = first or jobId
	end
	return first
end

function TravelPlan.returnData(ticket: Ticket?, sentAtMs: number): { [string]: any }
	return { returned = ticket, sentAtMs = sentAtMs }
end

-- The listed members, or nil unless they are 2 to `PARTY_MAX_PLAYERS` distinct user ids.
local function parseMembers(value: any): { number }?
	if type(value) ~= "table" then
		return nil
	end
	local members: { number } = {}
	for _, id in ipairs(value :: { any }) do
		if type(id) ~= "number" or id ~= id or table.find(members, id) or #members >= Config.PARTY_MAX_PLAYERS then
			return nil
		end
		table.insert(members, id)
	end
	return if #members >= 2 then members else nil
end

-- All or nothing: half a ticket would regroup half a party.
function TravelPlan.parseTicket(teleportData: any): Ticket?
	if type(teleportData) ~= "table" or type(teleportData.returned) ~= "table" then
		return nil
	end
	local data = teleportData.returned :: { [string]: any }
	local members = parseMembers(data.members)
	if
		not members
		or not isJobId(data.runId)
		or not isName(data.privacy)
		or not isName(data.difficulty)
		or type(data.leaderId) ~= "number"
		or not table.find(members, data.leaderId)
	then
		return nil
	end
	return {
		runId = data.runId,
		leaderId = data.leaderId,
		privacy = data.privacy,
		difficulty = data.difficulty,
		members = members,
	}
end

--[[
	What to do after attempt number `attempt` (from 1) of a trip home failed with `result`, the name
	of an `Enum.TeleportResult`. nil means there is no next attempt: the trip is over, or, for
	`IsTeleporting`, another one is already under way.
]]
function TravelPlan.nextAttempt(result: string, attempt: number, toHome: boolean): { toHome: boolean, delay: number }?
	if attempt >= Config.RETURN_ATTEMPTS then
		return nil
	end
	if SERVER_REFUSED[result] then
		-- A public teleport picks its server again each time, so only a full one is worth repeating.
		if toHome or result == "GameFull" then
			return { toHome = false, delay = 0 }
		end
		return nil
	end
	if result == "Flooded" then
		return { toHome = toHome, delay = FLOODED_RETRY_SECONDS }
	end
	if result == "Failure" then
		return { toHome = toHome and attempt < 2, delay = FAILURE_RETRY_SECONDS }
	end
	return nil
end

local function testCanTeleport()
	local LOBBY, RUN, UNIVERSE = 1001, 2002, 77
	assert(TravelPlan.canTeleport(RUN, LOBBY, UNIVERSE), "lobby to run in a published universe")
	assert(TravelPlan.canTeleport(LOBBY, RUN, UNIVERSE), "run back to the lobby")
	assert(not TravelPlan.canTeleport(RUN, LOBBY, 0), "a place file has no universe to teleport inside")
	assert(not TravelPlan.canTeleport(0, LOBBY, UNIVERSE), "an unregistered destination is no destination")
	assert(not TravelPlan.canTeleport(RUN, RUN, UNIVERSE), "a place does not teleport to itself")
end

local function testArrival()
	local launch: Launch = { partyId = "p1", leaderId = 5, difficulty = "hard", members = { 5, 6 } }
	local arrival = TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000))
	assert(arrival.difficulty == "hard" and arrival.partyId == "p1", "a launch survives the round trip")
	assert(arrival.memberIds and #arrival.memberIds == 2 and arrival.memberIds[2] == 6, "the roster survives")
	assert(arrival.sentAtMs == 1000, "the send stamp survives")
	assert(arrival.smoke == nil, "an ordinary launch carries no smoke flag")
	assert(TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000, true)).smoke == true, "the smoke flag travels")
	assert(TravelPlan.parseArrival({ smoke = "yes" }).smoke == nil, "only a real true arms the smoke flag")

	-- Teleport data passes through the client, so nothing in it may be trusted to have a shape.
	assert(next(TravelPlan.parseArrival(nil)) == nil, "no teleport data is an empty arrival")
	assert(next(TravelPlan.parseArrival("run")) == nil, "a non-table is an empty arrival")
	local forged = TravelPlan.parseArrival({ difficulty = 4, memberIds = { "a" :: any, 7, 0 / 0 }, sentAtMs = "now" })
	assert(forged.difficulty == nil and forged.sentAtMs == nil, "wrongly typed fields are dropped")
	assert(forged.memberIds and #forged.memberIds == 1 and forged.memberIds[1] == 7, "only numeric ids survive")
	assert(TravelPlan.parseArrival({ memberIds = {} }).memberIds == nil, "an empty roster is no roster")
	local flood = table.create(100, 1)
	local bounded = TravelPlan.parseArrival({ memberIds = flood }).memberIds
	assert(bounded and #bounded == MAX_MEMBERS, "a forged roster is bounded")
end

local function testTrip()
	assert(TravelPlan.tripMs(1000, 4500) == 3500, "a trip is now minus sent")
	assert(TravelPlan.tripMs(nil, 4500) == nil, "no stamp, no measurement")
	assert(TravelPlan.tripMs(5000, 4500) == nil, "a stamp from the future is not a trip")
	assert(TravelPlan.tripMs(0, MAX_TRIP_MS + 1) == nil, "a stale stamp is not a trip")
end

local function testLaunchHints()
	local launch: Launch = { leaderId = 5, difficulty = "hard", members = { 5, 6 }, privacy = "open" }
	local jobId = "0f8fad5b-d9cb-469f-a165-70867728950e"
	local arrival = TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000, false, jobId))
	assert(arrival.lobbyJobId == jobId, "the Lobby server a party left from survives the round trip")
	assert(arrival.leaderId == 5 and arrival.privacy == "open", "the leader and the privacy survive")
	local plain = TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000))
	assert(plain.lobbyJobId == nil, "a launch without a server id names no home")

	local longest = string.rep("a", MAX_JOB_ID_LENGTH)
	assert(TravelPlan.parseArrival({ lobbyJobId = longest }).lobbyJobId == longest, "64 characters is still an id")
	for _, forged in ipairs({ longest .. "a", "", "a b", "a/b", "a\n", 7 } :: { any }) do
		assert(TravelPlan.parseArrival({ lobbyJobId = forged }).lobbyJobId == nil, "a misshapen job id is dropped")
	end
	local wrong = TravelPlan.parseArrival({ leaderId = "5", privacy = 1 })
	assert(wrong.leaderId == nil and wrong.privacy == nil, "wrongly typed hints are dropped")
	assert(TravelPlan.parseArrival({ leaderId = 0 / 0 }).leaderId == nil, "a NaN leader is dropped")
	local long = string.rep("a", MAX_NAME_LENGTH + 1)
	local bloated = TravelPlan.parseArrival({ partyId = long, difficulty = long, privacy = long })
	assert(next(bloated) == nil, "no name is longer than any the Lobby writes")
end

local function testProtocolHint()
	local launch: Launch = { leaderId = 5, difficulty = "hard", members = { 5 }, protocols = "horde,blood" }
	local arrival = TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000))
	assert(arrival.protocols == "horde,blood", "the protocols survive the round trip")
	launch.protocols = nil
	assert(TravelPlan.parseArrival(TravelPlan.launchData(launch, 1000)).protocols == nil, "or their absence does")

	local every = table.concat(Config.PROTOCOL_ORDER, ",")
	assert(TravelPlan.parseArrival({ protocols = every }).protocols == every, "all of them fit")
	local longest = string.rep("a", MAX_PROTOCOLS_LENGTH)
	assert(TravelPlan.parseArrival({ protocols = longest }).protocols == longest, "the bound itself is allowed")
	for _, forged in ipairs({ longest .. "a", 7, true, { "horde" } } :: { any }) do
		assert(TravelPlan.parseArrival({ protocols = forged }).protocols == nil, "a misshapen list is dropped")
	end
end

local function testTicketRoundTrip()
	local ticket: Ticket =
		{ runId = "run-1", leaderId = 6, privacy = "open", difficulty = "hard", members = { 5, 6, -1 } }
	local parsed = TravelPlan.parseTicket(TravelPlan.returnData(ticket, 1000))
	assert(parsed and parsed.runId == "run-1" and parsed.leaderId == 6, "a ticket survives the round trip")
	assert(parsed.privacy == "open" and parsed.difficulty == "hard", "with the group's settings")
	assert(table.concat(parsed.members, ",") == "5,6,-1", "and its members in order")
	assert(TravelPlan.returnData(ticket, 1000).sentAtMs == 1000, "the trip home is stamped too")
	assert(TravelPlan.parseTicket(TravelPlan.returnData(nil, 1000)) == nil, "a solo return carries no ticket")

	-- One field wrong at a time, so each check is what refuses it.
	local function forged(field: string, value: any): Ticket?
		local copy: { [string]: any } = table.clone(ticket) :: any
		copy[field] = value
		return TravelPlan.parseTicket({ returned = copy })
	end
	assert(forged("leaderId", 5) ~= nil, "the helper only breaks what it is told to")
	for _, field in ipairs({ "runId", "leaderId", "privacy", "difficulty", "members" }) do
		assert(forged(field, nil) == nil, `a ticket without {field} is no ticket`)
		assert(forged(field, true) == nil, `a ticket whose {field} has the wrong type is no ticket`)
	end
	assert(forged("runId", string.rep("a", MAX_JOB_ID_LENGTH + 1)) == nil, "an oversized run id")
	assert(forged("leaderId", 7) == nil, "a leader who is not listed")
	assert(forged("members", { 6 }) == nil, "one member is not a group")
	assert(forged("members", { 5, 6, 7, 8 }) ~= nil, "four members is a full group")
	assert(forged("members", { 5, 6, 7, 8, 9 }) == nil, "five members is more than a group")
	assert(forged("members", { 5, 6, 6 }) == nil, "a member listed twice")
	assert(forged("members", { 5, 6, "7" :: any }) == nil, "a member who is not a number")
	assert(forged("members", { 5, 6, 0 / 0 }) == nil, "a NaN member")
	assert(TravelPlan.parseTicket(nil) == nil and TravelPlan.parseTicket("x") == nil, "no teleport data")
	assert(TravelPlan.parseTicket({ returned = "x" }) == nil, "a ticket that is not a table")
end

local function testTicketFor()
	local function arrivalOf(userId: number, arrival: Arrival): Arrived
		return { userId = userId, arrival = arrival }
	end
	local function launched(userId: number, home: string?): Arrived
		return arrivalOf(userId, { leaderId = 2, privacy = "open", memberIds = { 1, 2, 3 }, lobbyJobId = home })
	end

	local full = TravelPlan.ticketFor("run", { launched(3), launched(2), launched(1) }, "hard")
	assert(full and table.concat(full.members, ",") == "1,2,3", "members follow the launch roster, not the arrival")
	assert(full.leaderId == 2 and full.privacy == "open", "the launch's leader and privacy carry over")
	local leader, alone = TravelPlan.roster({ arrivalOf(1, {}) })
	assert(leader == nil and #alone == 1, "a solo player is a roster of one that nobody leads")
	assert(full.runId == "run" and full.difficulty == "hard", "the run and the difficulty it was played at")

	local late = TravelPlan.ticketFor("run", { arrivalOf(9, {}), launched(3), launched(2) }, "hard")
	assert(late and table.concat(late.members, ",") == "2,3,9", "whoever the roster omits goes after it")
	assert(late.leaderId == 2, "a player with no launch data does not hide the leader")

	local orphaned = TravelPlan.ticketFor("run", { launched(3), launched(1) }, "hard")
	assert(orphaned and orphaned.leaderId == 1, "with the leader gone the first player leads")
	assert(orphaned.privacy == "private", "and nobody present vouches for an open group")
	local odd = TravelPlan.ticketFor("run", { arrivalOf(1, { leaderId = 1, privacy = "x" }), arrivalOf(2, {}) }, "hard")
	assert(odd and odd.privacy == "private", "an unknown privacy closes the group rather than opening it")

	-- 3 edited what they arrived with, and got here first.
	local forged = arrivalOf(3, { leaderId = 3, privacy = "open", memberIds = { 3, 1, 2 } })
	local function closed(userId: number): Arrived
		return arrivalOf(userId, { leaderId = 2, privacy = "private", memberIds = { 1, 2, 3 } })
	end
	local honest = TravelPlan.ticketFor("run", { forged, closed(1), closed(2) }, "hard")
	assert(honest and honest.leaderId == 2, "one forged arrival does not name the leader")
	assert(honest.privacy == "private", "nor open the group")
	assert(table.concat(honest.members, ",") == "1,2,3", "nor put itself first")

	-- A Run that saw more people than fit in a party: a longer list would be refused whole.
	local crowd = { arrivalOf(7, {}), arrivalOf(8, {}), launched(3), launched(1), launched(2) }
	local capped = TravelPlan.ticketFor("run", crowd, "hard")
	assert(capped and table.concat(capped.members, ",") == "1,2,3,7", "the launch roster goes first in a full ticket")
	assert(TravelPlan.parseTicket(TravelPlan.returnData(capped, 1000)), "and the Lobby accepts it")
	local cut: { Arrived } = {}
	for userId = 1, 5 do
		table.insert(cut, arrivalOf(userId, { memberIds = { 1, 2, 3, 4 }, leaderId = 5 }))
	end
	local ledByNobody = TravelPlan.ticketFor("run", cut, "hard")
	assert(ledByNobody and ledByNobody.leaderId == 1, "a leader the list had no room for does not lead")

	assert(TravelPlan.ticketFor("run", { launched(2) }, "hard") == nil, "one player is not a group")
	assert(TravelPlan.ticketFor("run", {}, "hard") == nil, "nobody is not a group")

	assert(TravelPlan.homeServer({ launched(1, "a"), launched(2, "b") }) == "b", "home is where the leader left from")
	assert(TravelPlan.homeServer({ launched(1), launched(2), launched(3, "c") }) == "c", "else the first one known")
	assert(TravelPlan.homeServer({ launched(3, "c"), launched(1, "a") }) == "c", "also with the leader gone")
	assert(TravelPlan.homeServer({ launched(1) }) == nil, "no home is known")
end

local function testLaunchArrival()
	local function chosen(...: Arrived): string?
		local arrival = TravelPlan.launchArrival({ ... })
		return if arrival then `{arrival.difficulty} {arrival.protocols}` else nil
	end
	local function named(userId: number, leaderId: number?, difficulty: string?, protocols: string?): Arrived
		return { userId = userId, arrival = { leaderId = leaderId, difficulty = difficulty, protocols = protocols } }
	end
	local ana, beto = named(1, 1, "hard", "horde"), named(2, 1, "hard", "horde")
	local forged = named(3, 3, "easy", "horde,steel,haste,blood,drought,frailBond")
	assert(chosen(beto, ana, forged) == "hard horde", "the leader's, whoever comes last")
	assert(chosen(forged, beto, ana) == "hard horde", "or first")
	assert(chosen(beto, named(3, 1, "easy", "steel")) == "hard horde", "without the leader, the first to come in")
	assert(chosen(named(4), beto) == "hard horde", "that names a difficulty")
	assert(chosen(named(1, 1, "bogus", "steel"), beto) == "hard horde", "one that exists")
	assert(chosen(named(4)) == nil and chosen() == nil, "nobody names one: nothing to take")
end

local function testNextAttempt()
	local function expect(result: string, attempt: number, toHome: boolean, wanted: string)
		local step = TravelPlan.nextAttempt(result, attempt, toHome)
		local got = if step then `{if step.toHome then "home" else "public"} {step.delay}` else "over"
		assert(got == wanted, `{result} #{attempt} {if toHome then "home" else "public"}: {got}, wanted {wanted}`)
	end
	for _, result in ipairs({ "GameFull", "GameEnded", "GameNotFound", "Unauthorized" }) do
		expect(result, 1, true, "public 0")
		expect(result, 3, true, "public 0")
		expect(result, 1, false, if result == "GameFull" then "public 0" else "over")
	end
	expect("Flooded", 1, true, "home 15")
	expect("Flooded", 3, true, "home 15")
	expect("Flooded", 2, false, "public 15")
	expect("Failure", 1, true, "home 1")
	expect("Failure", 2, true, "public 1")
	expect("Failure", 1, false, "public 1")
	expect("Failure", 3, false, "public 1")
	expect("IsTeleporting", 1, true, "over")
	expect("Success", 1, true, "over")
	for _, result in ipairs({ "GameFull", "Flooded", "Failure" }) do
		expect(result, Config.RETURN_ATTEMPTS, true, "over")
		expect(result, Config.RETURN_ATTEMPTS, false, "over")
	end
	assert(Config.RETURN_ATTEMPTS == 4, "the fourth attempt is the last")
end

function TravelPlan.selfTest()
	testCanTeleport()
	testArrival()
	testTrip()
	testLaunchHints()
	testProtocolHint()
	testTicketRoundTrip()
	testTicketFor()
	testLaunchArrival()
	testNextAttempt()
end

return TravelPlan
