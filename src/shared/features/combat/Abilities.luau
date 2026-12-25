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

-- The slow a zone on the floor keeps refreshing: `(factor, untilAt)` for an enemy inside it at `now`.
-- Unlike `Conditions.slow`, a deeper slow still running keeps its own end, or standing in the zone
-- would stretch a parry's 1.2 s freeze for as long as the zone lasts.
function Abilities.holdSlow(
	currentFactor: number,
	currentUntil: number,
	factor: number,
	untilAt: number,
	now: number
): (number, number)
	if now >= currentUntil then
		return factor, untilAt
	end
	if currentFactor < factor then
		return currentFactor, currentUntil
	end
	return factor, math.max(currentUntil, untilAt)
end

-- Whether a new poison of `dps` becomes the one an enemy is dying of, and its caster the one its
-- ticks are credited to. An equal one does not, so two players cannot trade a kill back and forth.
function Abilities.poisonTakesOver(currentDps: number, currentUntil: number, dps: number, now: number): boolean
	return now >= currentUntil or dps > currentDps
end

--=============================================================================
-- Self test
--=============================================================================

local function testConditions()
	local f, u = Abilities.holdSlow(1, 0, 0.35, 10.5, 10)
	assert(f == 0.35 and u == 10.5, "an enemy at full speed is slowed until the zone's next refresh")
	f, u = Abilities.holdSlow(0.35, 10.5, 0.35, 10.75, 10.25)
	assert(f == 0.35 and u == 10.75, "staying inside keeps it slowed")
	f, u = Abilities.holdSlow(0.15, 11.2, 0.35, 10.75, 10.25)
	assert(f == 0.15 and u == 11.2, "a deeper slow is left alone and ends when it would have")
	f, u = Abilities.holdSlow(0.55, 12, 0.35, 10.75, 10.25)
	assert(f == 0.35 and u == 12, "a lighter one deepens and keeps the later end")
	f, u = Abilities.holdSlow(0.15, 11.2, 0.35, 11.75, 11.25)
	assert(f == 0.35 and u == 11.75, "once the deeper one runs out the zone's own applies")

	assert(Abilities.poisonTakesOver(8, 14, 4, 15), "a poison that ran out belongs to nobody")
	assert(Abilities.poisonTakesOver(4, 14, 8, 10), "a stronger poison takes over")
	assert(not Abilities.poisonTakesOver(8, 14, 4, 10), "a weaker one does not")
	assert(not Abilities.poisonTakesOver(8, 14, 8, 10), "an equal one leaves it to whoever was first")
end

function Abilities.selfTest()
	testConditions()

	-- Every ability has a cooldown and its own ready attribute: the HUD and the server both find
	-- an ability's cooldown through that attribute, so two sharing one would tick down together.
	local seen: { [string]: string } = {}
	for abilityId, ability in pairs(Config.ABILITIES) do
		assert(ability.cooldown > 0, `{abilityId} has no cooldown`)
		assert(ability.readyAttribute ~= "", `{abilityId} has no ready attribute`)
		assert(
			seen[ability.readyAttribute] == nil,
			`{abilityId} and {seen[ability.readyAttribute]} share {ability.readyAttribute}`
		)
		seen[ability.readyAttribute] = abilityId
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
