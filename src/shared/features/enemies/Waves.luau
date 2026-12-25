--!strict
--[[
	What a wave is made of, how large it may grow, and where it appears, as pure functions over the
	wave tables each room declares in Config/Floors.luau.

	Deterministic on purpose: the same wave spawns the same enemies in the same places every time,
	so "the third wave is too hard" is a claim somebody else can reproduce.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Arena = require(script.Parent.Parent.Parent.core.Arena)

local Waves = {}

-- A wave's kinds, one entry per enemy, in a stable order (by kind name) so spawn slots do not
-- shuffle between runs. Counts below one are skipped rather than trusted.
function Waves.expand(wave: { [string]: number }): { string }
	local kinds = {}
	for kind in pairs(wave) do
		table.insert(kinds, kind)
	end
	table.sort(kinds)

	local list = {}
	for _, kind in ipairs(kinds) do
		for _ = 1, math.floor(wave[kind]) do
			table.insert(list, kind)
		end
	end
	return list
end

-- Trims non-boss enemy counts proportionally so no single wave ever spawns more than `maxActive`
-- simultaneous hostiles (`Config.MAX_ACTIVE_ENEMIES`), even under Zona Muerta difficulty.
function Waves.capWave(wave: { [string]: number }, maxActive: number?): { [string]: number }
	local cap = math.max(maxActive or Config.MAX_ACTIVE_ENEMIES, 1)
	local out = table.clone(wave)
	local bossCount = 0
	local normalKinds: { string } = {}
	local normalTotal = 0

	for kind, count in pairs(out) do
		local c = math.max(math.floor(count), 0)
		out[kind] = c
		local spec = Config.ENEMY_KINDS[kind]
		if spec and spec.isBoss == true then
			bossCount += c
		elseif c > 0 then
			table.insert(normalKinds, kind)
			normalTotal += c
		end
	end

	local budget = math.max(cap - bossCount, 0)
	if normalTotal <= budget or #normalKinds == 0 then
		return out
	end

	table.sort(normalKinds)
	local scale = budget / normalTotal
	local assigned = 0
	for _, kind in ipairs(normalKinds) do
		local trimmed = math.max(1, math.floor(out[kind] * scale))
		out[kind] = trimmed
		assigned += trimmed
	end

	-- If rounding pushed slightly over budget, decrement the largest non-boss buckets until <= budget.
	while assigned > budget do
		local maxKind: string? = nil
		local maxVal = 0
		for _, kind in ipairs(normalKinds) do
			if out[kind] > maxVal then
				maxVal = out[kind]
				maxKind = kind
			end
		end
		if not maxKind or maxVal <= 0 then
			break
		end
		out[maxKind] -= 1
		assigned -= 1
	end

	return out
end

-- Multiplies every non-boss count by `mult` (rounded to nearest, never below what it was for a
-- kind that was present), leaving bosses alone. The room tables stay readable as "which kinds,
-- in what proportion", and Config.WAVE_SIZE_MULT sets how much of a horde that becomes.
function Waves.scaleHorde(wave: { [string]: number }, mult: number): { [string]: number }
	local out = table.clone(wave)
	for kind, count in pairs(out) do
		local spec = Config.ENEMY_KINDS[kind]
		if not (spec and spec.isBoss == true) and count > 0 then
			out[kind] = math.max(math.floor(count * mult + 0.5), math.floor(count))
		end
	end
	return out
end

-- Splits a wave that a protocol grows by `mult` into what enters now and what waits its turn. `first`
-- never passes `maxActive`; `reserve` holds the growth that did not fit, so growing a wave that was
-- already full still means more enemies. What the cap takes from the wave itself does not come back.
function Waves.splitReserve(
	wave: { [string]: number },
	mult: number,
	maxActive: number
): ({ [string]: number }, { [string]: number })
	local grown = Waves.scaleHorde(Waves.capWave(wave, maxActive), mult)
	local first = Waves.capWave(grown, maxActive)
	local reserve: { [string]: number } = {}
	for kind, count in pairs(grown) do
		if count > first[kind] then
			reserve[kind] = count - first[kind]
		end
	end
	return first, reserve
end

-- How many of the `waiting` enemies enter now that there is room for `free`: a group of `group` or
-- whatever is left of them, never one by one behind every kill.
function Waves.reserveEntry(waiting: number, free: number, group: number): number
	local size = math.min(waiting, group)
	return if free >= size then size else 0
end

-- Where the i-th of n enemies appears: evenly round a ring just inside the walls, so a wave
-- surrounds the player instead of arriving from one side.
function Waves.spawnPoint(i: number, n: number, room: Vector2, inset: number, height: number): Vector3
	local radius = math.min(room.X, room.Y) / 2 - inset
	local angle = (i - 1) / math.max(n, 1) * 2 * math.pi
	return Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
end

-- Where `n` enemies appear along the outer perimeter ring (`inset` studs inside the walls),
-- rotated by `turn` per wave and guaranteed at least `minDistance` studs away from every position
-- in `avoidPositions` whenever any perimeter arc satisfies it. When players spread out so no
-- perimeter slot reaches `minDistance`, picks evenly spaced slots from the farthest perimeter arc
-- instead of ever popping in on top of a player.
function Waves.spawnRingFar(
	n: number,
	avoidPositions: { Vector3 },
	minDistance: number,
	room: Vector2,
	inset: number,
	height: number,
	turn: number?
): { Vector3 }
	local count = math.floor(n)
	if count <= 0 then
		return {}
	end
	local radius = math.min(room.X, room.Y) / 2 - inset
	local offset = turn or 0

	if #avoidPositions == 0 or minDistance <= 0 then
		local ring = table.create(count)
		for i = 1, count do
			local angle = (i - 1) / count * 2 * math.pi + offset
			ring[i] = Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		end
		return ring
	end

	type Candidate = { pos: Vector3, angle: number, nearestDist: number }
	local sampleCount = math.max(36, count * 4)
	local candidates: { Candidate } = table.create(sampleCount)
	local safe: { Candidate } = {}

	for k = 1, sampleCount do
		local angle = (k - 1) / sampleCount * 2 * math.pi + offset
		local px = math.cos(angle) * radius
		local pz = math.sin(angle) * radius
		local nearestSq = math.huge
		for _, avoid in ipairs(avoidPositions) do
			local dx = px - avoid.X
			local dz = pz - avoid.Z
			local dSq = dx * dx + dz * dz
			if dSq < nearestSq then
				nearestSq = dSq
			end
		end
		local cand: Candidate = {
			pos = Vector3.new(px, height, pz),
			angle = angle,
			nearestDist = math.sqrt(nearestSq),
		}
		candidates[k] = cand
		if cand.nearestDist >= minDistance then
			table.insert(safe, cand)
		end
	end

	local pool = safe
	if #pool == 0 then
		-- Every perimeter point is inside `minDistance` of at least one teammate: take the farthest
		-- third of the ring and restore angular order so the wave still arrives spread out and far.
		table.sort(candidates, function(a, b)
			return a.nearestDist > b.nearestDist
		end)
		local keep = math.min(sampleCount, math.max(count, math.ceil(sampleCount / 3)))
		pool = table.create(keep)
		for k = 1, keep do
			pool[k] = candidates[k]
		end
		table.sort(pool, function(a, b)
			return a.angle < b.angle
		end)
	end

	local result = table.create(count)
	local poolCount = #pool
	for i = 1, count do
		local idx: number
		if poolCount >= count then
			idx = math.floor((i - 1) * poolCount / count) + 1
		else
			idx = ((i - 1) % poolCount) + 1
		end
		result[i] = pool[idx].pos
	end
	return result
end

--=============================================================================
-- Self test
--=============================================================================

function Waves.selfTest()
	local list = Waves.expand({ ranged = 2, melee = 1, exploder = 0 })
	assert(#list == 3, "a wave expands to one entry per enemy")
	assert(list[1] == "melee" and list[2] == "ranged" and list[3] == "ranged", "kinds come out in a stable order")
	assert(#Waves.expand({ melee = -2 }) == 0, "a negative count spawns nothing")

	-- Hordes: fodder grows, bosses never multiply, and a present kind never rounds away.
	local horde = Waves.scaleHorde({ melee = 3, ranged = 2, exploder = 1, bossOh = 1 }, 1.5)
	assert(
		horde.melee == 5 and horde.ranged == 3 and horde.exploder == 2,
		"scaleHorde grows each kind by the multiplier"
	)
	assert(horde.bossOh == 1, "scaleHorde never multiplies a boss")
	assert(Waves.scaleHorde({ melee = 1 }, 0.4).melee == 1, "scaleHorde never shrinks a kind below its count")

	local room = Vector2.new(140, 140)
	local first = Waves.spawnPoint(1, 4, room, 10, 2)
	assert(math.abs(first.Magnitude - math.sqrt(60 * 60 + 2 * 2)) < 1e-3, "spawns sit on the ring inside the walls")
	local third = Waves.spawnPoint(3, 4, room, 10, 2)
	assert((first - third).Magnitude > 100, "spawns are spread round the room, not bunched")

	-- Far-from-player perimeter ring: keeps every spawn >= minDistance from every living player,
	-- even when a player stands right against a wall or two players split across the arena.
	local centerRing = Waves.spawnRingFar(6, { Vector3.zero }, 48, room, 13, 0)
	assert(#centerRing == 6, "spawnRingFar returns one slot per enemy")
	for _, pt in ipairs(centerRing) do
		local planar = Vector3.new(pt.X, 0, pt.Z).Magnitude
		assert(math.abs(planar - 57) < 1e-3 and pt.Y == 0, "spawnRingFar sits on the outer perimeter ring")
	end
	assert(
		(centerRing[1] - centerRing[4]).Magnitude > 100,
		"spawnRingFar spreads around the perimeter when player is centered"
	)

	local wallPlayer = Vector3.new(55, 0, 0)
	local wallRing = Waves.spawnRingFar(6, { wallPlayer }, 48, room, 13, 0)
	for _, pt in ipairs(wallRing) do
		local dist = Vector3.new(pt.X - wallPlayer.X, 0, pt.Z - wallPlayer.Z).Magnitude
		assert(dist >= 48 - 1e-3, "spawnRingFar never spawns near a player hugging the wall")
	end

	local splitPlayers = { Vector3.new(55, 0, 0), Vector3.new(-55, 0, 0) }
	local splitRing = Waves.spawnRingFar(4, splitPlayers, 48, room, 13, 0)
	for _, pt in ipairs(splitRing) do
		for _, pl in ipairs(splitPlayers) do
			local dist = Vector3.new(pt.X - pl.X, 0, pt.Z - pl.Z).Magnitude
			assert(dist >= 48 - 1e-3, "spawnRingFar stays far from every living teammate")
		end
	end

	-- Fallback when players cover the whole perimeter: still picks the farthest available arc.
	local fourCorners = {
		Vector3.new(55, 0, 0),
		Vector3.new(-55, 0, 0),
		Vector3.new(0, 0, 55),
		Vector3.new(0, 0, -55),
	}
	local crowdedRing = Waves.spawnRingFar(4, fourCorners, 80, room, 13, 0)
	assert(#crowdedRing == 4, "spawnRingFar falls back gracefully when no slot meets minDistance")
	for _, pt in ipairs(crowdedRing) do
		local nearest = math.huge
		for _, pl in ipairs(fourCorners) do
			nearest = math.min(nearest, Vector3.new(pt.X - pl.X, 0, pt.Z - pl.Z).Magnitude)
		end
		assert(nearest > 35, "crowded fallback still picks the farthest arcs between players")
	end

	-- Every tracked arena layout produces valid safe spawns round the ring.
	for layoutName, obstacles in pairs(Config.ARENA_LAYOUTS) do
		for i = 1, 8 do
			local pt = Waves.spawnPoint(i, 8, Config.ROOM_SIZE, 13, 0)
			local safe = Arena.avoidObstacles(pt, 3.5, obstacles)
			assert(not Arena.hitsObstacle(safe, 3.0, obstacles), `{layoutName} spawn {i} clears obstacles`)
		end
	end

	-- Active enemy cap: Zona Muerta oversized wave is capped cleanly at the limit it is given.
	local hugeWave = { melee = 12, ranged = 10, exploder = 8, area = 6, contact = 6, grabber = 4 }
	local capped = Waves.capWave(hugeWave, 25)
	local total = 0
	for _, n in pairs(capped) do
		total += n
	end
	assert(total <= 25 and total >= 20, `capWave trims oversized wave to <= 25 (got {total})`)
	assert(capped.melee >= 1 and capped.grabber >= 1, "capWave keeps every enemy type represented")

	-- A protocol's extra enemies: all at once if they fit, the rest in reserve if they do not.
	local first, reserve = Waves.splitReserve({ melee = 8, ranged = 4 }, 1.25, 32)
	assert(first.melee == 10 and first.ranged == 5 and next(reserve) == nil, "a wave that fits enters whole")
	first, reserve = Waves.splitReserve({ melee = 20, ranged = 12, bossOh = 1 }, 1.25, 33)
	assert(#Waves.expand(first) == 33 and #Waves.expand(reserve) == 8, "the growth of a full wave waits")
	assert(first.bossOh == 1 and reserve.bossOh == nil, "a boss is never held back")
	first, reserve = Waves.splitReserve(hugeWave, 1, 32)
	assert(#Waves.expand(first) <= 32 and next(reserve) == nil, "without a protocol nothing waits")
	assert(Waves.reserveEntry(8, 3, 4) == 0 and Waves.reserveEntry(8, 6, 4) == 4, "they enter in groups")
	assert(Waves.reserveEntry(2, 2, 4) == 2 and Waves.reserveEntry(0, 9, 4) == 0, "the last group is what is left")
end

return Waves
