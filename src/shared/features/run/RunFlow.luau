--!strict
--[[
	Pure single-floor Run state machine (plans/gdd/loop.md, plans/roadmap.md VS-10).

	Tracks floor/room progression (`1 -> 2 -> 3 -> 4 -> 5 -> victory`), wipe detection (`defeat`),
	run telemetry (rooms cleared, elapsed seconds, kills), and clean resets on retry. Pure so
	`make test` verifies every branch offline without Studio.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local RunFlow = {}

export type RunStatus = "preparing" | "fighting" | "transition" | "victory" | "defeat"

export type State = {
	status: RunStatus,
	floor: number,
	floorCount: number,
	room: number,
	roomCount: number,
	roomsCleared: number,
	kills: number,
	floorsCleared: number,
	bossesDefeated: number,
	startedAt: number,
	endedAt: number?,
	-- An admin command ended it, so a victory was not won.
	forced: boolean?,
}

export type Summary = {
	victory: boolean,
	floor: number,
	floorCount: number,
	roomsCleared: number,
	roomCount: number,
	totalRoomCount: number,
	kills: number,
	elapsedSeconds: number,
}

function RunFlow.initial(roomCount: number?, floorCount: number?): State
	local count = math.max(roomCount or Config.ROOMS_PER_FLOOR or 5, 1)
	local floors = math.max(floorCount or Config.FLOORS_PER_RUN or 5, 1)
	return {
		status = "preparing",
		floor = 1,
		floorCount = floors,
		room = 1,
		roomCount = count,
		roomsCleared = 0,
		kills = 0,
		floorsCleared = 0,
		bossesDefeated = 0,
		startedAt = 0,
		endedAt = nil,
	}
end

function RunFlow.start(state: State, now: number): State
	local nextState = table.clone(state)
	nextState.status = "fighting"
	nextState.floor = 1
	nextState.room = 1
	nextState.roomsCleared = 0
	nextState.kills = 0
	nextState.floorsCleared = 0
	nextState.bossesDefeated = 0
	nextState.startedAt = now
	nextState.endedAt = nil
	nextState.forced = nil
	return nextState
end

function RunFlow.recordKill(state: State, isBoss: boolean?): State
	if state.status ~= "fighting" then
		return state
	end
	local nextState = table.clone(state)
	nextState.kills += 1
	if isBoss then
		nextState.bossesDefeated += 1
	end
	return nextState
end

-- True when the player just cleared the final room of a non-final floor and stepping through the
-- North Blast Door will advance to Floor N+1 (triggering floor-exit upgrade queue auto-resolve).
function RunFlow.isFloorBoundary(state: State): boolean
	return state.status == "transition" and state.room >= state.roomCount and state.floor < state.floorCount
end

-- Called when every wave in the current room is defeated. Non-final rooms/floors open the Blast
-- Door (`transition`); defeating the final room of the final floor completes the run (`victory`).
function RunFlow.onRoomCleared(state: State, now: number): State
	if state.status ~= "fighting" then
		return state
	end
	local nextState = table.clone(state)
	nextState.roomsCleared += 1
	if state.room >= state.roomCount then
		nextState.floorsCleared += 1
	end
	if state.room >= state.roomCount and state.floor >= state.floorCount then
		nextState.status = "victory"
		nextState.endedAt = now
	else
		nextState.status = "transition"
	end
	return nextState
end

-- Called when the player steps through the opened North Blast Door during `transition`.
function RunFlow.advanceRoom(state: State): State
	if state.status ~= "transition" then
		return state
	end
	local nextState = table.clone(state)
	if state.room < state.roomCount then
		nextState.room += 1
		nextState.status = "fighting"
		return nextState
	elseif state.floor < state.floorCount then
		nextState.floor += 1
		nextState.room = 1
		nextState.status = "fighting"
		return nextState
	end
	return state
end

function RunFlow.onWipe(state: State, now: number): State
	if state.status ~= "fighting" and state.status ~= "transition" then
		return state
	end
	local nextState = table.clone(state)
	nextState.status = "defeat"
	nextState.endedAt = now
	return nextState
end

-- Admin debug transition: jump directly to any room (`1..roomCount`) on the current or target
-- floor (`1..floorCount`) in `fighting` state.
function RunFlow.jumpToRoom(state: State, roomIndex: number, now: number, floorIndex: number?): State
	local clampedRoom = math.clamp(math.floor(roomIndex), 1, state.roomCount)
	local nextFloor = if floorIndex ~= nil then math.clamp(math.floor(floorIndex), 1, state.floorCount) else state.floor
	local nextState = table.clone(state)
	nextState.status = "fighting"
	nextState.floor = nextFloor
	nextState.room = clampedRoom
	nextState.roomsCleared = (nextFloor - 1) * state.roomCount + math.max(clampedRoom - 1, 0)
	nextState.floorsCleared = nextFloor - 1
	if nextState.startedAt <= 0 then
		nextState.startedAt = now
	end
	nextState.endedAt = nil
	nextState.forced = nil
	return nextState
end

-- Admin debug transition: force `preparing`, `victory`, or `defeat` regardless of current phase.
function RunFlow.forceStatus(state: State, status: "preparing" | "victory" | "defeat", now: number): State
	if status == "preparing" then
		return RunFlow.initial(state.roomCount, state.floorCount)
	end
	local nextState = table.clone(state)
	if nextState.startedAt <= 0 then
		nextState.startedAt = now
	end
	nextState.status = status
	nextState.endedAt = now
	nextState.forced = true
	if status == "victory" then
		nextState.floor = state.floorCount
		nextState.room = state.roomCount
		nextState.roomsCleared = state.roomCount * state.floorCount
		nextState.floorsCleared = state.floorCount
	end
	return nextState
end

function RunFlow.summary(state: State, now: number): Summary
	local endTime = state.endedAt or now
	local elapsed = if state.startedAt > 0 then math.max(endTime - state.startedAt, 0) else 0
	return {
		victory = state.status == "victory",
		floor = state.floor,
		floorCount = state.floorCount,
		roomsCleared = state.roomsCleared,
		roomCount = state.roomCount,
		totalRoomCount = state.roomCount * state.floorCount,
		kills = state.kills,
		elapsedSeconds = elapsed,
	}
end

-- What the run is paid for, in the shape of `Progression.RunTotals`. `protocols` is the bonus of the
-- ones the run is played with.
function RunFlow.totals(
	state: State,
	difficulty: string,
	protocols: number
): {
	kills: number,
	roomsCleared: number,
	floorsCleared: number,
	bossesDefeated: number,
	difficulty: string,
	protocols: number,
	won: boolean,
}
	return {
		kills = state.kills,
		roomsCleared = state.roomsCleared,
		floorsCleared = state.floorsCleared,
		bossesDefeated = state.bossesDefeated,
		difficulty = difficulty,
		protocols = protocols,
		won = state.status == "victory" and not state.forced,
	}
end

function RunFlow.inDoorZone(pos: Vector3): boolean
	return pos.Z <= Config.BLAST_DOOR_TRIGGER_Z and math.abs(pos.X) <= Config.BLAST_DOOR_TRIGGER_HALF_X
end

-- Where the player number `index` of `count` stands, from the room's spawn: two abreast, 4 studs apart.
function RunFlow.spawnOffset(index: number, count: number): Vector3
	if count <= 1 then
		return Vector3.zero
	end
	return Vector3.new(((index - 1) % 2 - 0.5) * 4, 0, math.floor((index - 1) / 2) * 4)
end

--=============================================================================
-- Self test
--=============================================================================

local function testSpawnOffset()
	assert(RunFlow.spawnOffset(1, 1) == Vector3.zero, "alone, right on the spawn")
	for count = 2, 4 do
		for a = 1, count do
			for b = a + 1, count do
				local apart = (RunFlow.spawnOffset(a, count) - RunFlow.spawnOffset(b, count)).Magnitude
				assert(apart >= 4, `players {a} and {b} of {count} land {apart} studs apart`)
			end
		end
	end
end

function RunFlow.selfTest()
	testSpawnOffset()
	local function is(a: any, b: any): boolean
		return a == b
	end

	-- Single-floor victory path (5 rooms, 1 floor).
	local s = RunFlow.initial(5, 1)
	assert(
		is(s.status, "preparing") and s.room == 1 and s.roomCount == 5 and s.floorCount == 1,
		"initial state is preparing room 1/5"
	)

	s = RunFlow.start(s, 10)
	assert(is(s.status, "fighting") and s.startedAt == 10, "start enters fighting")

	for r = 1, 4 do
		s = RunFlow.recordKill(s)
		s = RunFlow.onRoomCleared(s, 10 + r * 20)
		assert(
			is(s.status, "transition") and s.roomsCleared == r and not RunFlow.isFloorBoundary(s),
			`clearing room {r} opens transition door`
		)
		s = RunFlow.advanceRoom(s)
		assert(is(s.status, "fighting") and s.room == r + 1, `advancing enters room {r + 1}`)
	end

	-- Room 5 boss kill -> victory!
	s = RunFlow.recordKill(s)
	s = RunFlow.onRoomCleared(s, 150)
	assert(is(s.status, "victory") and s.roomsCleared == 5 and s.kills == 5, "clearing room 5 wins the floor")
	local sum = RunFlow.summary(s, 200)
	assert(
		sum.victory and sum.elapsedSeconds == 140 and sum.kills == 5 and sum.roomsCleared == 5,
		"victory summary freezes elapsed time"
	)

	-- Full 5-floor (25-room) victory path with floor boundaries.
	local mf = RunFlow.start(RunFlow.initial(5, 5), 0)
	for f = 1, 5 do
		for r = 1, 5 do
			mf = RunFlow.recordKill(mf, r == 5 and f >= 2)
			mf = RunFlow.onRoomCleared(mf, (f - 1) * 100 + r * 10)
			if f < 5 or r < 5 then
				assert(is(mf.status, "transition"), `Floor {f} Room {r} opens transition`)
				assert(RunFlow.isFloorBoundary(mf) == (r == 5), `Floor {f} Room {r} boundary flag exact`)
				mf = RunFlow.advanceRoom(mf)
			else
				assert(is(mf.status, "victory") and mf.roomsCleared == 25, "Floor 5 Room 5 completes 25-room run")
			end
		end
	end

	local paid = RunFlow.totals(mf, "hard", 0.2)
	assert(paid.kills == 25 and paid.roomsCleared == 25, "every kill and room counts")
	assert(paid.floorsCleared == 5 and paid.bossesDefeated == 4, "a full run clears 5 floors and 4 bosses")
	assert(paid.difficulty == "hard" and paid.protocols == 0.2, "the difficulty and the bonus travel with the totals")
	assert(paid.won, "a finished run is won")

	-- Falling in room 2 of floor 3 has cleared two floors.
	local partial = RunFlow.onWipe(RunFlow.jumpToRoom(RunFlow.initial(5, 5), 2, 0, 3), 10)
	local lost = RunFlow.totals(partial, "normal", 0)
	assert(lost.floorsCleared == 2, "an unfinished floor does not count")
	assert(not lost.won, "and a wipe is not a win")
	local midway = RunFlow.start(RunFlow.initial(5, 5), 0)
	assert(not RunFlow.totals(midway, "normal", 0).won, "nor is a run still being played")
	local forced = RunFlow.forceStatus(midway, "victory", 10)
	local given = RunFlow.totals(forced, "normal", 0)
	assert(given.floorsCleared == 5 and not given.won, "a victory an admin forces pays its floors but was not won")
	local played = RunFlow.onRoomCleared(RunFlow.jumpToRoom(forced, 5, 20, 5), 30)
	assert(RunFlow.totals(played, "normal", 0).won, "clearing the last room after it is a win")
	assert(RunFlow.start(forced, 40).forced == nil, "and the next run can be won")

	local again = RunFlow.start(mf, 500)
	assert(again.floorsCleared == 0 and again.bossesDefeated == 0, "a new run starts at zero")

	-- Defeat on Room 2 + clean retry reset.
	local d = RunFlow.start(RunFlow.initial(5, 5), 50)
	d = RunFlow.recordKill(d)
	d = RunFlow.onRoomCleared(d, 70)
	d = RunFlow.advanceRoom(d)
	d = RunFlow.onWipe(d, 95)
	assert(is(d.status, "defeat") and d.roomsCleared == 1, "wipe records defeat with rooms cleared so far")
	local dSum = RunFlow.summary(d, 120)
	assert(
		not dSum.victory and dSum.elapsedSeconds == 45 and dSum.roomsCleared == 1 and dSum.totalRoomCount == 25,
		"defeat summary freezes time"
	)

	local retry = RunFlow.start(RunFlow.initial(5, 5), 130)
	assert(
		is(retry.status, "fighting")
			and retry.floor == 1
			and retry.room == 1
			and retry.kills == 0
			and retry.roomsCleared == 0,
		"retry resets cleanly"
	)

	-- Doorway trigger geometry check.
	assert(
		RunFlow.inDoorZone(Vector3.new(0, 3, Config.BLAST_DOOR_TRIGGER_Z - 3)),
		"standing in North Blast Door triggers advance"
	)
	assert(not RunFlow.inDoorZone(Vector3.new(0, 3, -30)), "center arena does not trigger door")
	assert(
		not RunFlow.inDoorZone(Vector3.new(30, 3, Config.BLAST_DOOR_TRIGGER_Z - 3)),
		"far NE corner outside door width does not trigger"
	)

	-- Admin debug jump & force-status transitions.
	local jumped = RunFlow.jumpToRoom(RunFlow.initial(5), 5, 25)
	assert(
		is(jumped.status, "fighting")
			and jumped.floor == 1
			and jumped.room == 5
			and jumped.roomsCleared == 4
			and jumped.startedAt == 25,
		"jumpToRoom enters fighting at target room"
	)
	local jumpedBoss = RunFlow.jumpToRoom(RunFlow.initial(5, 5), 5, 25, 2)
	assert(
		is(jumpedBoss.status, "fighting")
			and jumpedBoss.floor == 2
			and jumpedBoss.room == 5
			and jumpedBoss.roomsCleared == 9,
		"jumpToRoom switches floor when floorIndex is provided"
	)
	local forcedWin = RunFlow.forceStatus(jumped, "victory", 40)
	assert(
		is(forcedWin.status, "victory")
			and forcedWin.floor == forcedWin.floorCount
			and forcedWin.roomsCleared == forcedWin.roomCount * forcedWin.floorCount
			and forcedWin.endedAt == 40,
		"forceStatus victory completes run"
	)
	assert(forcedWin.floorsCleared == forcedWin.floorCount, "a forced win clears every floor")
	local forcedLoss = RunFlow.forceStatus(jumped, "defeat", 45)
	assert(is(forcedLoss.status, "defeat") and forcedLoss.endedAt == 45, "forceStatus defeat ends run")
	local forcedPrep = RunFlow.forceStatus(forcedLoss, "preparing", 50)
	assert(
		is(forcedPrep.status, "preparing") and forcedPrep.room == 1 and forcedPrep.kills == 0,
		"forceStatus preparing resets cleanly"
	)
end

return RunFlow
