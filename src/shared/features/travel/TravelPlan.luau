--!strict
--[[
	The rules for moving a party between the two places, with no service in them.

	`server/features/travel/Travel` reads the live values (place ids, Studio, the join data) and
	asks this. Kept apart so the three things that only go wrong on a published server are asserted
	offline: whether a teleport can happen at all from here, what a Run believes about a payload a
	client could have forged, and how long the trip took. See docs/places.md.
]]

local TravelPlan = {}

export type Launch = {
	partyId: string?,
	leaderId: number,
	difficulty: string,
	members: { number },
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
}

-- A trip slower than this is a stale or forged timestamp, not a measurement.
local MAX_TRIP_MS = 5 * 60 * 1000
-- Above PARTY_MAX_PLAYERS on purpose: this is a shape bound against a forged roster, not the rule.
local MAX_MEMBERS = 16

--[[
	Whether a teleport to `targetPlaceId` can be attempted from this server.

	A place opened from a file has `GameId == 0`, and so does any place nobody published: there is
	no universe for the destination to belong to. Studio itself is not the obstacle — a published
	place opened in Studio teleports under Test, opening the destination as a second test server.
]]
function TravelPlan.canTeleport(targetPlaceId: number, currentPlaceId: number, gameId: number): boolean
	return gameId ~= 0 and targetPlaceId > 0 and targetPlaceId ~= currentPlaceId
end

function TravelPlan.launchData(launch: Launch, sentAtMs: number, smoke: boolean?): { [string]: any }
	return {
		smoke = if smoke then true else nil,
		partyId = launch.partyId,
		leaderId = launch.leaderId,
		difficulty = launch.difficulty,
		memberIds = launch.members,
		sentAtMs = sentAtMs,
	}
end

function TravelPlan.parseArrival(teleportData: any): Arrival
	local arrival: Arrival = {}
	if type(teleportData) ~= "table" then
		return arrival
	end
	local data = teleportData :: { [string]: any }
	if type(data.difficulty) == "string" then
		arrival.difficulty = data.difficulty
	end
	if type(data.partyId) == "string" then
		arrival.partyId = data.partyId
	end
	if type(data.sentAtMs) == "number" and data.sentAtMs == data.sentAtMs then
		arrival.sentAtMs = data.sentAtMs
	end
	if data.smoke == true then
		arrival.smoke = true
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

function TravelPlan.selfTest()
	testCanTeleport()
	testArrival()
	testTrip()
end

return TravelPlan
