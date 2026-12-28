--!strict
--[[
	Who is on their way home from a Run, and which teleport comes next (docs/places.md).

	`TravelPlan.nextAttempt` decides about one player's failure; this keeps a group's failures in
	one teleport. No service in here: `server/features/travel/Travel` does what the answers say.

	Roblox does not document whether a full or closed server fails once per player or once for
	the group, so both have to work: when home turns out to be no use, everybody of that trip who
	is still here goes along to the next server, whether or not their own failure was reported.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local TravelPlan = require(script.Parent.TravelPlan)

local ReturnTrips = {}

export type Traveler = {
	-- The teleport they are on, from 1.
	attempt: number,
	sentAt: number,
	-- Failed, and part of the trip's next teleport.
	waiting: boolean,
	-- The send they are part of, and whether its teleport was made.
	send: Send,
	sent: boolean,
	-- The two halves of a teleport to a public server refused because the one home was still under
	-- way: the refusal, and the end of the one home. Either can be reported first.
	refused: boolean?,
	homeEnded: boolean?,
}

-- One request to go home. Those who asked together are retried together.
export type Trip = {
	order: { number },
	travelers: { [number]: Traveler },
	toHome: boolean,
	retryAt: number?,
}

-- The trip each player is on, by user id. Nobody in it has arrived or given up yet.
export type State = { [number]: Trip }

export type Send = { trip: Trip, userIds: { number }, toHome: boolean }

export type Outcome = "retry" | "over" | "ignored"

function ReturnTrips.new(): State
	return {}
end

-- Starts a trip for those of `userIds` who are not on one already, or nil when they all are.
function ReturnTrips.begin(state: State, userIds: { number }, hasHome: boolean, now: number): Send?
	local trip: Trip = { order = {}, travelers = {}, toHome = hasHome }
	local send: Send = { trip = trip, userIds = trip.order, toHome = hasHome }
	for _, userId in ipairs(userIds) do
		if not state[userId] then
			state[userId] = trip
			trip.travelers[userId] = { attempt = 1, sentAt = now, waiting = false, send = send, sent = false }
			table.insert(trip.order, userId)
		end
	end
	return if #trip.order > 0 then send else nil
end

-- Those `send` may still teleport: on its trip, and not taken along by the group's next teleport
-- since. Ask after anything that yields.
function ReturnTrips.travelersOf(send: Send): { number }
	local userIds: { number } = {}
	for _, userId in ipairs(send.userIds) do
		local traveler = send.trip.travelers[userId]
		if traveler and traveler.send == send and not traveler.waiting then
			table.insert(userIds, userId)
		end
	end
	return userIds
end

-- Call right before the teleport: from here on the attempt counts.
function ReturnTrips.depart(send: Send)
	for _, userId in ipairs(ReturnTrips.travelersOf(send)) do
		send.trip.travelers[userId].sent = true
	end
end

-- Forgets one player: they left the server, or their trip is over.
function ReturnTrips.remove(state: State, userId: number)
	local trip = state[userId]
	if trip then
		state[userId] = nil
		trip.travelers[userId] = nil
	end
end

-- The server this trip was going to is no use. Everybody still here goes along to the next one, or
-- the group would be split.
local function takeEverybody(trip: Trip)
	trip.toHome = false
	for _, traveler in trip.travelers do
		if traveler.attempt < Config.RETURN_ATTEMPTS or not traveler.sent then
			traveler.waiting = true
		end
	end
end

-- `send` found home closed before going there, so its trip goes to a public one, at no cost of an
-- attempt. When others of the trip are still on their way home, everybody waits for one teleport.
function ReturnTrips.homeClosed(send: Send, now: number)
	local trip = send.trip
	if not trip.toHome then
		return
	end
	trip.toHome = false
	for _, traveler in trip.travelers do
		if traveler.send ~= send then
			takeEverybody(trip)
			trip.retryAt = trip.retryAt or now + Config.RETURN_BATCH_SECONDS
			return
		end
	end
end

--[[
	A teleport failed for one player with `result`, the name of an `Enum.TeleportResult`. "over"
	means they are no longer on a trip; "ignored" that there is nothing to do about it. `wasHome` is
	where the failed teleport was going and `trip` whose it was, each when the caller knows.
]]
function ReturnTrips.fail(
	state: State,
	userId: number,
	result: string,
	now: number,
	wasHome: boolean?,
	trip: Trip?
): Outcome
	local current = state[userId]
	if not current or (trip and trip ~= current) then
		return "ignored"
	end
	local traveler = current.travelers[userId]
	if traveler.waiting then
		return "ignored"
	end
	local isStale = wasHome == true and not current.toHome
	local isRefused = result == "IsTeleporting"
	if isStale or isRefused then
		-- `IsTeleporting`: another teleport is under way, and its own end is the one that counts. When
		-- that was the one home, both have now come to nothing.
		traveler.homeEnded = traveler.homeEnded or (isStale and not isRefused)
		traveler.refused = traveler.refused or (isRefused and not isStale)
		if not (traveler.homeEnded and traveler.refused) then
			return "ignored"
		end
	end
	-- Why home failed no longer matters to somebody on their way to a public server.
	local cause = if isStale or isRefused then "Failure" else result
	local nextStep = TravelPlan.nextAttempt(cause, traveler.attempt, current.toHome)
	if not nextStep then
		ReturnTrips.remove(state, userId)
		return "over"
	end
	if (current.toHome and not nextStep.toHome) or cause == "GameFull" then
		takeEverybody(current)
	end
	traveler.waiting = true
	current.retryAt = math.max(current.retryAt or now + Config.RETURN_BATCH_SECONDS, now + nextStep.delay)
	return "retry"
end

local function takeRetry(trip: Trip, now: number): Send?
	trip.retryAt = nil
	local send: Send = { trip = trip, userIds = {}, toHome = trip.toHome }
	for _, userId in ipairs(trip.order) do
		local traveler = trip.travelers[userId]
		if traveler and traveler.waiting then
			traveler.waiting = false
			traveler.refused, traveler.homeEnded = nil, nil
			if traveler.sent then
				traveler.attempt += 1
			end
			traveler.sentAt = now
			traveler.send, traveler.sent = send, false
			table.insert(send.userIds, userId)
		end
	end
	return if #send.userIds > 0 then send else nil
end

-- What is due: the teleports to send now, and the players whose last one came to nothing without
-- ever failing. The latter are off their trip, like those whose trip is "over".
function ReturnTrips.step(state: State, now: number): ({ Send }, { number })
	local trips: { [Trip]: boolean } = {}
	local silent: { number } = {}
	for userId, trip in state do
		trips[trip] = true
		local traveler = trip.travelers[userId]
		if not traveler.waiting and now - traveler.sentAt >= Config.RETURN_SILENT_SECONDS then
			table.insert(silent, userId)
		end
	end
	for _, userId in ipairs(silent) do
		ReturnTrips.remove(state, userId)
	end
	local sends: { Send } = {}
	for trip in trips do
		if trip.retryAt and now >= trip.retryAt then
			local send = takeRetry(trip, now)
			if send then
				table.insert(sends, send)
			end
		end
	end
	return sends, silent
end

local function describe(send: Send?): string
	return if send then `{if send.toHome then "home" else "public"} {table.concat(send.userIds, ",")}` else "none"
end

-- Every teleport due at `now`, and who was given up on, as text.
local function due(state: State, now: number): string
	local sends, silent = ReturnTrips.step(state, now)
	local parts: { string } = {}
	for _, send in ipairs(sends) do
		ReturnTrips.depart(send)
		table.insert(parts, describe(send))
	end
	for _, userId in ipairs(silent) do
		table.insert(parts, `silent {userId}`)
	end
	table.sort(parts)
	return table.concat(parts, "; ")
end

-- A trip whose first teleport was made.
local function started(state: State, userIds: { number }, hasHome: boolean, now: number): Send?
	local send = ReturnTrips.begin(state, userIds, hasHome, now)
	if send then
		ReturnTrips.depart(send)
	end
	return send
end

local BATCH = Config.RETURN_BATCH_SECONDS
local SILENT = Config.RETURN_SILENT_SECONDS

local function testBatches()
	local s = ReturnTrips.new()
	assert(describe(started(s, { 3, 1, 2, 1 }, true, 0)) == "home 3,1,2", "one teleport for everyone")
	assert(due(s, 5) == "", "nothing to send while nothing has failed")
	assert(ReturnTrips.fail(s, 1, "GameFull", 5) == "retry", "home is full")
	assert(ReturnTrips.fail(s, 3, "GameFull", 5.4) == "ignored", "and says so again")
	assert(due(s, 5 + BATCH - 0.1) == "", "the rest of the group gets a moment to fail too")
	assert(due(s, 5 + BATCH) == "public 3,1,2", "then they go to a public one in one teleport")
	assert(due(s, 5 + BATCH + 1) == "", "once")

	-- The same failure reported late, about the teleport before.
	assert(ReturnTrips.fail(s, 2, "GameEnded", 7, true) == "ignored", "home's refusal is old news by then")
	assert(ReturnTrips.fail(s, 2, "GameEnded", 7, false) == "over", "a public server's is not")
	assert(s[2] == nil and s[1] ~= nil, "and it is over for that one only")

	s = ReturnTrips.new()
	started(s, { 1, 2 }, false, 0)
	ReturnTrips.fail(s, 1, "GameFull", 1)
	assert(due(s, 1 + BATCH) == "public 1,2", "a full public server is no use to the others either")

	s = ReturnTrips.new()
	started(s, { 1, 2, 3 }, true, 0)
	ReturnTrips.fail(s, 1, "Failure", 1)
	ReturnTrips.fail(s, 2, "Failure", 1.5)
	assert(due(s, 2.4) == "", "each failure is given its own delay")
	assert(due(s, 2.5) == "home 1,2", "and whoever has not failed is left to arrive")

	ReturnTrips.fail(s, 3, "Flooded", 3)
	ReturnTrips.fail(s, 1, "Failure", 3)
	assert(due(s, 17.9) == "", "the longest delay of the group counts")
	assert(due(s, 18) == "public 1,2,3", "giving up on home takes the whole group along")

	s = ReturnTrips.new()
	started(s, { 1 }, true, 0)
	assert(describe(started(s, { 2 }, false, 0)) == "public 2", "without a home they go to a public one")
	ReturnTrips.fail(s, 1, "GameEnded", 1)
	ReturnTrips.fail(s, 2, "Failure", 1)
	assert(due(s, 1 + BATCH) == "public 1; public 2", "two trips are two teleports")
end

local function testEnds()
	local s = ReturnTrips.new()
	started(s, { 1 }, false, 0)
	assert(started(s, { 1 }, false, 1) == nil, "a second request while going does nothing")
	assert(describe(started(s, { 1, 2 }, false, 1)) == "public 2", "and only sends who was not")

	local now = 1
	for _ = 2, Config.RETURN_ATTEMPTS do
		assert(ReturnTrips.fail(s, 1, "Failure", now) == "retry", "a failure is tried again")
		now += BATCH
		assert(due(s, now) == "public 1", "by itself")
	end
	assert(ReturnTrips.fail(s, 1, "Failure", now) == "over", "until the attempts run out")
	assert(ReturnTrips.fail(s, 1, "Failure", now) == "ignored", "which is said once")
	assert(due(s, now + BATCH) == "", "and nothing more is sent")
	started(s, { 1 }, false, now)
	assert(ReturnTrips.fail(s, 1, "Failure", now) == "retry", "asking again starts a fresh count")

	s = ReturnTrips.new()
	started(s, { 1, 2 }, true, 0)
	assert(ReturnTrips.fail(s, 1, "IsTeleporting", 5) == "ignored", "another trip under way is not a failure")
	assert(s[1] ~= nil and due(s, SILENT - 0.1) == "", "so the player is still going")
	assert(due(s, SILENT) == "silent 1; silent 2", "but no trip stays silent for ever")
	assert(next(s) == nil, "and they can ask again")
end

-- 2 is taken along to a public server while still being teleported home, so that one is refused.
local function testOverlap()
	local signals = { { "IsTeleporting", false }, { "GameFull", true } } :: { { any } }
	for first = 1, 2 do
		local s = ReturnTrips.new()
		started(s, { 1, 2 }, true, 0)
		ReturnTrips.fail(s, 1, "GameFull", 1, true)
		assert(due(s, 1 + BATCH) == "public 1,2", "both go to a public one")
		local one, other = signals[first], signals[3 - first]
		assert(ReturnTrips.fail(s, 2, one[1], 3, one[2]) == "ignored", "half of the story is not a failure")
		assert(ReturnTrips.fail(s, 2, one[1], 3, one[2]) == "ignored", "however often it is told")
		assert(ReturnTrips.fail(s, 2, other[1], 4, other[2]) == "retry", "both teleports came to nothing")
		assert(due(s, 4 + BATCH) == "public 2", "so the player is sent again, not left waiting")
	end
end

local function testLeavers()
	local s = ReturnTrips.new()
	started(s, { 1, 2 }, true, 0)
	ReturnTrips.fail(s, 1, "Flooded", 1)
	ReturnTrips.fail(s, 2, "Flooded", 1)
	ReturnTrips.remove(s, 1)
	assert(due(s, 16) == "home 2", "whoever left is not sent, and does not hold the others back")
	ReturnTrips.fail(s, 2, "Flooded", 17)
	ReturnTrips.remove(s, 2)
	assert(due(s, 60) == "" and next(s) == nil, "with everyone gone nothing is left")

	-- A late failure of a trip that is no longer kept: the player left, came back and asked again.
	local old = started(s, { 1 }, true, 60)
	assert(old, "a trip")
	table.clear(s)
	assert(ReturnTrips.fail(s, 1, "Failure", 61, nil, old.trip) == "ignored", "a trip that is gone is not retried")
	started(s, { 1 }, true, 62)
	assert(ReturnTrips.fail(s, 1, "Failure", 63, nil, old.trip) == "ignored", "nor does it count against the next one")
	assert(ReturnTrips.fail(s, 1, "Failure", 63) == "retry", "which has its own failures")
end

-- The caller saw that home had closed, and sent the group to a public server instead.
local function testClosedHome()
	local s = ReturnTrips.new()
	local send = ReturnTrips.begin(s, { 1, 2 }, true, 0)
	assert(send, "a trip")
	ReturnTrips.homeClosed(send, 0)
	assert(#ReturnTrips.travelersOf(send) == 2 and due(s, BATCH) == "", "they go at once, not after a wait")
	ReturnTrips.depart(send)
	assert(ReturnTrips.fail(s, 1, "Failure", 1, false) == "retry", "a public server's failure is this trip's own")
	assert(due(s, 1 + BATCH) == "public 1", "and nobody is sent to the closed one again")
	assert(ReturnTrips.fail(s, 2, "GameFull", 3, false) == "retry", "the first public one is not the last")
end

-- 1 is sent home again, and before that teleport is made the whole group has to move on.
local function testSuperseded()
	local function held(): (State, Send)
		local s = ReturnTrips.new()
		started(s, { 1, 2 }, true, 0)
		ReturnTrips.fail(s, 1, "Failure", 1, true)
		local sends = ReturnTrips.step(s, 1 + BATCH)
		assert(#sends == 1 and describe(sends[1]) == "home 1", "1 goes again alone")
		return s, sends[1]
	end

	local s, old = held()
	local attempt = s[1].travelers[1].attempt
	assert(ReturnTrips.fail(s, 2, "GameFull", 3, true) == "retry", "then 2 finds home full")
	assert(#ReturnTrips.travelersOf(old) == 0, "the teleport not made yet takes nobody")
	assert(due(s, 3 + BATCH) == "public 1,2", "both go together")
	assert(#ReturnTrips.travelersOf(old) == 0, "and it takes nobody after that either")
	assert(s[1].travelers[1].attempt == attempt, "a teleport never made costs no attempt")

	s, old = held()
	ReturnTrips.homeClosed(old, 3)
	assert(#ReturnTrips.travelersOf(old) == 0, "1 finds home closed and does not go on alone")
	assert(due(s, 3 + BATCH) == "public 1,2", "while 2 is still on the way there")
end

function ReturnTrips.selfTest()
	testBatches()
	testEnds()
	testOverlap()
	testLeavers()
	testClosedHome()
	testSuperseded()
end

return ReturnTrips
