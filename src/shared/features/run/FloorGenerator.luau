--!strict
--[[
	Pure 5-Floor randomized room generator (plans/gdd/content.md, plans/gdd/technical.md,
	plans/roadmap.md HS-12).

	Floor 1 draws 5 warm-up combat rooms (no boss). Floors 2..5 draw Rooms 1..4 randomly from each
	floor's authored pool with zero back-to-back duplicate encounter IDs (and preferring distinct
	consecutive arena layouts), locking Room 5 to the floor's boss (Oh, My, Gon, OhMyGon).
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local FloorGenerator = {}

export type RoomPlan = {
	floor: number,
	room: number,
	id: string,
	name: string,
	arena: string,
	isBossRoom: boolean,
	bossKind: string?,
	waves: { { [string]: number } },
}

export type RunPlan = { [number]: { RoomPlan } }

local function cloneWaves(waves: { { [string]: number } }): { { [string]: number } }
	local out = {}
	for _, w in ipairs(waves) do
		table.insert(out, table.clone(w))
	end
	return out
end

local function defaultRng(): number
	return math.random()
end

function FloorGenerator.generateFloor(floorIndex: number, rng: (() -> number)?): { RoomPlan }
	local rand = rng or defaultRng
	local floorDef = Config.FLOORS[floorIndex] or Config.FLOORS[1]
	local roomsPerFloor = math.max(Config.ROOMS_PER_FLOOR or 5, 1)
	local hasBoss = floorDef.bossRoom ~= nil
	local normalCount = if hasBoss then math.max(roomsPerFloor - 1, 0) else roomsPerFloor

	local plan: { RoomPlan } = {}
	local usedIds: { [string]: boolean } = {}
	local lastId: string? = nil
	local lastArena: string? = nil

	for roomIdx = 1, normalCount do
		local candidates: { Config.RoomPoolEntry } = {}
		-- Prefer unused encounters with a different arena from the immediately previous room.
		for _, entry in ipairs(floorDef.pool) do
			if not usedIds[entry.id] and entry.id ~= lastId and entry.arena ~= lastArena then
				table.insert(candidates, entry)
			end
		end
		-- Relax arena constraint if pool is tight.
		if #candidates == 0 then
			for _, entry in ipairs(floorDef.pool) do
				if not usedIds[entry.id] and entry.id ~= lastId then
					table.insert(candidates, entry)
				end
			end
		end
		-- Final fallback: any entry other than the immediately previous room.
		if #candidates == 0 then
			for _, entry in ipairs(floorDef.pool) do
				if entry.id ~= lastId then
					table.insert(candidates, entry)
				end
			end
		end
		if #candidates == 0 then
			candidates = floorDef.pool
		end

		local pickIdx = math.clamp(math.floor(rand() * #candidates) + 1, 1, #candidates)
		local picked = candidates[pickIdx]
		usedIds[picked.id] = true
		lastId = picked.id
		lastArena = picked.arena

		table.insert(plan, {
			floor = floorIndex,
			room = roomIdx,
			id = picked.id,
			name = picked.name,
			arena = picked.arena,
			isBossRoom = false,
			bossKind = nil,
			waves = cloneWaves(picked.waves),
		})
	end

	if hasBoss and floorDef.bossRoom then
		local b = floorDef.bossRoom
		table.insert(plan, {
			floor = floorIndex,
			room = roomsPerFloor,
			id = b.id,
			name = b.name,
			arena = b.arena,
			isBossRoom = true,
			bossKind = b.bossKind,
			waves = cloneWaves(b.waves),
		})
	end

	return plan
end

function FloorGenerator.generateRun(rng: (() -> number)?): RunPlan
	local rand = rng or defaultRng
	local floorsCount = math.max(Config.FLOORS_PER_RUN or 5, 1)
	local run: RunPlan = {}
	for f = 1, floorsCount do
		run[f] = FloorGenerator.generateFloor(f, rand)
	end
	return run
end

--=============================================================================
-- Self test
--=============================================================================

function FloorGenerator.selfTest()
	local seed = 0.27
	local function detRng(): number
		seed = (seed * 13.7 + 0.41) % 1
		return seed
	end

	local run = FloorGenerator.generateRun(detRng)
	assert(#run == 5, "generateRun builds 5 floors")

	-- Floor 1: 5 warm-up rooms with NO boss.
	assert(#run[1] == 5, "Floor 1 has 5 rooms")
	for r = 1, 5 do
		assert(not run[1][r].isBossRoom, `Floor 1 Room {r} has no boss`)
		assert(Config.ARENA_LAYOUTS[run[1][r].arena] ~= nil, `Floor 1 Room {r} uses a valid arena layout`)
		if r > 1 then
			assert(run[1][r].id ~= run[1][r - 1].id, "no back-to-back duplicate rooms on Floor 1")
		end
	end

	-- Floors 2..5: Rooms 1..4 randomized (no back-to-back duplicates), Room 5 locked to Oh/My/Gon/OhMyGon.
	local expectedBosses = { [2] = "bossOh", [3] = "bossMy", [4] = "bossGon", [5] = "bossOhMyGon" }
	for f = 2, 5 do
		local rooms = run[f]
		assert(#rooms == 5, `Floor {f} has 5 rooms`)
		for r = 1, 4 do
			assert(not rooms[r].isBossRoom, `Floor {f} Room {r} is a normal room`)
			assert(Config.ARENA_LAYOUTS[rooms[r].arena] ~= nil, `Floor {f} Room {r} uses valid arena`)
			if r > 1 then
				assert(rooms[r].id ~= rooms[r - 1].id, `Floor {f} has no back-to-back duplicate rooms`)
			end
		end
		assert(
			rooms[5].isBossRoom and rooms[5].bossKind == expectedBosses[f],
			`Floor {f} Room 5 locks boss {expectedBosses[f]}`
		)
	end
end

return FloorGenerator
