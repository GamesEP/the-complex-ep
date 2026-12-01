--!strict
--[[
	The maths of the nine drafted abilities, shared by both realms: how the defensive buffs cut
	damage taken, the execute bonus, the boomerang dagger's flight path, how an ability's level
	scales its damage and cooldown, and the crit roll every landed hit takes.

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

--=============================================================================
-- Self test
--=============================================================================

function Abilities.selfTest()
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
	assert(math.abs(Abilities.bulwarkMultiplier(15, 10) - 0.25) < 1e-6, "bulwark cuts incoming damage by 75%")
	assert(
		Abilities.bulwarkMultiplier(10, 10) == 1 and Abilities.bulwarkMultiplier(nil, 10) == 1,
		"expired bulwark does nothing"
	)
	assert(
		math.abs(Abilities.protectMultiplier(15, 10) - (1 - Config.PROTECT_BUFF_REDUCTION)) < 1e-6,
		"squad shield cuts incoming damage"
	)
	assert(Abilities.protectMultiplier(10, 10) == 1, "expired squad shield does nothing")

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
