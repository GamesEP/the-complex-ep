--!strict
--[[
	The maths of the drafted abilities, shared by both realms: how the defensive buffs cut
	damage taken, the execute bonus, the boomerang dagger's flight path, how an ability's level
	scales its damage and cooldown, the crit roll every landed hit takes, and how a slow and a poison
	combine with the one an enemy already has.

	The server reads these to decide how hard a hit lands; the client reads the same trajectory to
	draw the boomerang where the server is hitting with it. The catalogue itself (names, cooldowns,
	ready attributes) is `Config.ABILITIES`. See docs/abilities.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Abilities = {}

-- Damage multiplier from the Coraza (`bulwark`) self-buff (`1 - BULWARK_REDUCTION` while active).
function Abilities.bulwarkMultiplier(bulwarkUntil: any, now: number): number
	if type(bulwarkUntil) == "number" and now < bulwarkUntil then
		return math.clamp(1 - Config.BULWARK_REDUCTION, 0, 1)
	end
	return 1
end

-- Damage multiplier from the Barrera (`protectField`) squad-wide defense buff (`1 - PROTECT_BUFF_REDUCTION`).
function Abilities.protectMultiplier(protectUntil: any, now: number): number
	if type(protectUntil) == "number" and now < protectUntil then
		return math.clamp(1 - Config.PROTECT_BUFF_REDUCTION, 0, 1)
	end
	return 1
end

-- Whether a player's stained-glass Barrera is currently intact (both timer and HP remaining).
function Abilities.isBarrierActive(protectUntil: any, shieldHp: any, now: number): boolean
	return type(protectUntil) == "number" and now < protectUntil and type(shieldHp) == "number" and shieldHp > 0
end

-- Applies one incoming hit to an intact Barrera shield. Returns `(remainingHp, broke)`: the player
-- takes zero damage while the barrier holds (including shield-gate on the breaking blow).
function Abilities.absorbBarrierHit(shieldHp: number, incomingDamage: number): (number, boolean)
	local dmg = math.max(incomingDamage, 0)
	local remaining = math.max(shieldHp - dmg, 0)
	return remaining, remaining <= 0
end

-- Planar exclusion rule keeping enemies strictly outside an active Barrera dome. Returns
-- `(pushedPos, wasInside)` with `enemyPos.Y` preserved.
function Abilities.barrierPushOut(
	enemyPos: Vector3,
	barrierPos: Vector3,
	barrierRadius: number,
	enemyRadius: number
): (Vector3, boolean)
	local minDist = barrierRadius + enemyRadius
	local dx = enemyPos.X - barrierPos.X
	local dz = enemyPos.Z - barrierPos.Z
	local distSq = dx * dx + dz * dz
	if distSq >= minDist * minDist then
		return enemyPos, false
	end
	local dirX, dirZ
	if distSq > 1e-8 then
		local invDist = 1 / math.sqrt(distSq)
		dirX = dx * invDist
		dirZ = dz * invDist
	else
		dirX = 1
		dirZ = 0
	end
	return Vector3.new(barrierPos.X + dirX * minDist, enemyPos.Y, barrierPos.Z + dirZ * minDist), true
end

-- Bonus damage when finishing an enemy at or below EXECUTE_THRESHOLD of max health.
function Abilities.executeDamage(base: number, health: number, maxHealth: number): number
	if maxHealth > 0 and health / maxHealth <= Config.EXECUTE_THRESHOLD then
		return base * Config.EXECUTE_MULTIPLIER
	end
	return base
end

-- Position along the Vórtice (`execute`) boomerang dagger trajectory:
-- `progress` in [0, 1] flies outward from `startPos` to `apexPos` with ease-out;
-- `progress` in [1, 2] curves smoothly back from `apexPos` to the caster's live `casterPos`.
function Abilities.boomerangPosition(startPos: Vector3, apexPos: Vector3, casterPos: Vector3, progress: number): Vector3
	if progress <= 1 then
		local u = math.clamp(progress, 0, 1)
		local ease = 1 - (1 - u) * (1 - u)
		return startPos:Lerp(apexPos, ease)
	end
	local u = math.clamp(progress - 1, 0, 1)
	local ease = u * u * (3 - 2 * u)
	local base = apexPos:Lerp(casterPos, ease)
	local toCaster = Vector3.new(casterPos.X - apexPos.X, 0, casterPos.Z - apexPos.Z)
	if toCaster.Magnitude > 1e-3 then
		local side = Vector3.new(-toCaster.Z, 0, toCaster.X).Unit
		-- Subtle lateral sweep on the return curve so the catching arc reads clearly as a boomerang.
		local bow = math.sin(u * math.pi) * math.min(toCaster.Magnitude * 0.14, 3.2)
		return base + side * bow
	end
	return base
end

-- Selects `count` targets for Corte Final (`overdrive`) from living `candidates` within planar
-- `maxRange` of `origin`, ordered nearest-first. When fewer than `count` enemies are in range
-- (e.g., 1 boss or 2 enemies), remaining slashes cycle through the closest targets so no slash is
-- wasted. Returns `{}` when no candidate is in range.
function Abilities.pickNearestTargets<T>(
	origin: Vector3,
	candidates: { { target: T, position: Vector3 } },
	count: number,
	maxRange: number
): { T }
	if count <= 0 or maxRange <= 0 then
		return {}
	end
	local maxRangeSq = maxRange * maxRange
	local inRange: { { target: T, distSq: number, order: number } } = {}
	for idx, entry in ipairs(candidates) do
		local dx = entry.position.X - origin.X
		local dz = entry.position.Z - origin.Z
		local distSq = dx * dx + dz * dz
		if distSq <= maxRangeSq then
			table.insert(inRange, { target = entry.target, distSq = distSq, order = idx })
		end
	end
	if #inRange == 0 then
		return {}
	end
	table.sort(inRange, function(a, b)
		if a.distSq ~= b.distSq then
			return a.distSq < b.distSq
		end
		return a.order < b.order
	end)
	local picked: { T } = {}
	for i = 1, count do
		local slot = ((i - 1) % #inRange) + 1
		table.insert(picked, inRange[slot].target)
	end
	return picked
end

-- Damage and cooldown multipliers for an owned active ability at `level` (1..ABILITY_MAX_LEVEL).
function Abilities.levelMultipliers(level: number): (number, number)
	local extra = math.max(level - 1, 0)
	local dmgMult = 1 + extra * Config.ABILITY_LEVEL_DAMAGE_STEP
	local cdMult = math.max(1 - extra * Config.ABILITY_LEVEL_COOLDOWN_STEP, 0.5)
	return dmgMult, cdMult
end

-- Crit damage multiplier for one landed hit, from the build's crit chance and a uniform `roll`.
function Abilities.critMultiplier(critChance: number, roll: number): number
	if critChance > 0 and roll < math.min(critChance, Config.MAX_CRIT_CHANCE or 0.75) then
		return Config.CRIT_DAMAGE_MULTIPLIER or 1.6
	end
	return 1
end

-- The share of real time an enemy moves at: the deeper of its timed slow and of the zone it stands
-- in. They are kept apart so that neither lengthens or deepens the other.
function Abilities.moveFactor(
	slowFactor: number,
	slowUntil: number,
	zoneFactor: number,
	zoneUntil: number,
	now: number
): number
	local timed = if now < slowUntil then slowFactor else 1
	local zone = if now < zoneUntil then zoneFactor else 1
	return math.min(timed, zone)
end

-- What an enemy's poison becomes when another lands: `(dps, untilAt, isNew)`. A stronger one replaces
-- it and belongs to its caster. A weaker one does nothing, or a light poison would keep a strong one
-- running for as long as it is renewed. An equal one only lengthens it, so two players cannot trade
-- a kill back and forth.
function Abilities.mergePoison(
	currentDps: number,
	currentUntil: number,
	dps: number,
	untilAt: number,
	now: number
): (number, number, boolean)
	if now >= currentUntil or dps > currentDps then
		return dps, untilAt, true
	end
	if dps < currentDps then
		return currentDps, currentUntil, false
	end
	return dps, math.max(currentUntil, untilAt), false
end

--=============================================================================
-- Self test
--=============================================================================

local function testConditions()
	assert(Abilities.moveFactor(1, 0, 1, 0, 10) == 1, "nothing slows it")
	assert(Abilities.moveFactor(0.55, 12, 1, 0, 10) == 0.55, "a timed slow alone")
	assert(Abilities.moveFactor(0.55, 12, 0.35, 10.5, 10) == 0.35, "inside a deeper zone")
	assert(Abilities.moveFactor(0.55, 12, 0.35, 10.5, 11) == 0.55, "the zone's depth stays in the zone")
	assert(Abilities.moveFactor(0.15, 11.2, 0.35, 11.5, 11) == 0.15, "a deeper timed slow wins")
	assert(Abilities.moveFactor(0.15, 11.2, 0.35, 11.5, 11.3) == 0.35, "and ends when it would have")

	local function poison(dps: number, untilAt: number, now: number): string
		local newDps, newUntil, isNew = Abilities.mergePoison(8, 14, dps, untilAt, now)
		return `{newDps} {newUntil} {isNew}`
	end
	assert(poison(4, 18, 15) == "4 18 true", "a poison that ran out is forgotten")
	assert(poison(14, 13, 10) == "14 13 true", "a stronger one takes over, with its own end")
	assert(poison(4, 18, 13) == "8 14 false", "a weaker one does not keep the stronger alive")
	assert(poison(8, 17, 13) == "8 17 false", "an equal one lengthens it and leaves it to whoever was first")
	assert(poison(8, 13, 12) == "8 14 false", "but never shortens it")
end

function Abilities.selfTest()
	testConditions()

	-- Every ability has a cooldown and its own ready attribute: the HUD and the server both find
	-- an ability's cooldown through that attribute, so two sharing one would tick down together.
	-- One charged by a meter has the meter's attribute instead, and no cooldown.
	local seen: { [string]: string } = {}
	for abilityId, ability in pairs(Config.ABILITIES) do
		local readyAttribute = ability.readyAttribute
		if ability.meterAttribute then
			assert(readyAttribute == nil and ability.cooldown == 0, `{abilityId} has a meter and a cooldown`)
			continue
		end
		assert(ability.cooldown > 0, `{abilityId} has no cooldown`)
		assert(readyAttribute ~= nil and readyAttribute ~= "", `{abilityId} has no ready attribute`)
		assert(seen[readyAttribute] == nil, `{abilityId} and {seen[readyAttribute]} share {readyAttribute}`)
		seen[readyAttribute] = abilityId
	end

	-- Defense buffs.
	assert(math.abs(Abilities.bulwarkMultiplier(15, 10) - 0.50) < 1e-6, "bulwark cuts incoming damage by 50%")
	assert(
		Abilities.bulwarkMultiplier(10, 10) == 1 and Abilities.bulwarkMultiplier(nil, 10) == 1,
		"expired bulwark does nothing"
	)
	assert(
		math.abs(Abilities.protectMultiplier(15, 10) - (1 - Config.PROTECT_BUFF_REDUCTION)) < 1e-6,
		"squad shield cuts incoming damage"
	)
	assert(Abilities.protectMultiplier(10, 10) == 1, "expired squad shield does nothing")

	-- Destructible Barrera rules (active gate, shield absorption, enemy planar exclusion).
	assert(Abilities.isBarrierActive(15, 40, 10) == true, "barrier with timer and HP is active")
	assert(Abilities.isBarrierActive(15, 0, 10) == false, "broken barrier (0 HP) is inactive")
	assert(Abilities.isBarrierActive(10, 40, 10) == false, "expired barrier is inactive")
	local rem1, broke1 = Abilities.absorbBarrierHit(70, 25)
	assert(rem1 == 45 and not broke1, "partial barrier hit reduces HP without breaking")
	local rem2, broke2 = Abilities.absorbBarrierHit(20, 35)
	assert(rem2 == 0 and broke2, "overkill hit breaks barrier cleanly at 0 HP")
	local pushed, wasIn = Abilities.barrierPushOut(Vector3.new(3, 2, 0), Vector3.new(0, 3, 0), 6.2, 1.5)
	assert(
		wasIn and math.abs(pushed.X - 7.7) < 1e-4 and math.abs(pushed.Y - 2) < 1e-4,
		"enemy inside barrier is pushed outside to barrierRadius + enemyRadius keeping Y"
	)
	local kept, wasIn2 = Abilities.barrierPushOut(Vector3.new(9, 2, 0), Vector3.new(0, 3, 0), 6.2, 1.5)
	assert(not wasIn2 and kept == Vector3.new(9, 2, 0), "enemy already outside barrier is untouched")

	-- Corte Final target selection (3 closest enemies, cycling when fewer than 3 exist).
	local picked3 = Abilities.pickNearestTargets(Vector3.zero, {
		{ target = "far", position = Vector3.new(40, 0, 0) },
		{ target = "near2", position = Vector3.new(0, 0, 12) },
		{ target = "tooFar", position = Vector3.new(90, 0, 0) },
		{ target = "near1", position = Vector3.new(6, 0, 0) },
		{ target = "near3", position = Vector3.new(-18, 0, 0) },
	}, 3, 56)
	assert(
		#picked3 == 3 and picked3[1] == "near1" and picked3[2] == "near2" and picked3[3] == "near3",
		"picks the 3 distinct closest enemies inside maxRange"
	)
	local pickedBoss = Abilities.pickNearestTargets(Vector3.zero, {
		{ target = "boss", position = Vector3.new(10, 0, 0) },
	}, 3, 56)
	assert(
		#pickedBoss == 3 and pickedBoss[1] == "boss" and pickedBoss[2] == "boss" and pickedBoss[3] == "boss",
		"cycles all 3 cuts onto a lone boss"
	)
	local pickedEmpty = Abilities.pickNearestTargets(Vector3.zero, {
		{ target = "out", position = Vector3.new(80, 0, 0) },
	}, 3, 56)
	assert(#pickedEmpty == 0, "returns empty when no enemies are in range")

	-- Execute bonus.
	assert(Abilities.executeDamage(24, 100, 100) == 24, "a healthy enemy takes base boomerang damage")
	assert(
		math.abs(Abilities.executeDamage(24, 30, 100) - 24 * Config.EXECUTE_MULTIPLIER) < 1e-6,
		"a weakened enemy takes boosted damage"
	)

	-- Boomerang trajectory: starts at origin, hits apex at 1, returns to live caster position at 2.
	local startPos = Vector3.new(0, 2, 0)
	local apexPos = Vector3.new(0, 2, -30)
	local movedCaster = Vector3.new(10, 2, -4)
	assert(
		(Abilities.boomerangPosition(startPos, apexPos, movedCaster, 0) - startPos).Magnitude < 1e-5,
		"boomerang starts at throw origin"
	)
	assert(
		(Abilities.boomerangPosition(startPos, apexPos, movedCaster, 1) - apexPos).Magnitude < 1e-5,
		"boomerang reaches apex at progress 1"
	)
	assert(
		(Abilities.boomerangPosition(startPos, apexPos, movedCaster, 2) - movedCaster).Magnitude < 1e-5,
		"boomerang returns to live caster at progress 2"
	)

	-- Ability level scaling (Lv.1..Lv.4 evolution ranks) and the crit roll.
	local d1, c1 = Abilities.levelMultipliers(1)
	local d3, c3 = Abilities.levelMultipliers(3)
	assert(d1 == 1 and c1 == 1 and d3 > d1 and c3 < c1, "ability levels boost damage and lower cooldown")
	local d4, c4 = Abilities.levelMultipliers(4)
	assert(d4 > d3 and c4 < c3, "Lv.4 evolution rank scales beyond Lv.3")
	assert(
		Abilities.critMultiplier(0.3, 0.1) > 1 and Abilities.critMultiplier(0.3, 0.9) == 1,
		"critMultiplier rolls cleanly"
	)
end

return Abilities
