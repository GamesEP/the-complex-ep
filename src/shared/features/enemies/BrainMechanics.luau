--!strict
--[[
	The numeric rules EnemyService applies around `Brain`'s state machine rather than inside it:
	blast reach, roaming steering, combo daze slowdown, and grab-escape progress. Each is exported
	on `Brain` under the same name.
]]

local BrainMechanics = {}

-- Movement speed multiplier while dazed after taking consecutive combo hits.
function BrainMechanics.dazeSpeedFactor(staggerStacks: number, factors: { number }): number
	if staggerStacks <= 0 or #factors == 0 then
		return 1
	end
	return factors[math.clamp(staggerStacks, 1, #factors)]
end

-- Advances grab-escape progress (from the trapped player's presses or teammates' hits) and
-- reports whether the player has broken free.
function BrainMechanics.escapeProgress(current: number, delta: number, goal: number): (number, boolean)
	if goal <= 0 then
		return 0, true
	end
	local nextVal = math.clamp(current + math.max(delta, 0), 0, goal)
	return nextVal, nextVal >= goal
end

-- Flat (X/Z) blast reach check shared between player hits and enemy friendly-fire hits.
function BrainMechanics.inBlast(origin: Vector3, target: Vector3, blastRadius: number, targetRadius: number): boolean
	local dx = target.X - origin.X
	local dz = target.Z - origin.Z
	local reach = blastRadius + math.max(targetRadius, 0)
	return dx * dx + dz * dz <= reach * reach
end

-- Computes a flat unit roaming direction when no ungrabbed player is targetable, steering away
-- from any grabbed players inside `avoidRadius` so the crowd stays in motion while ignoring them.
function BrainMechanics.wanderDirection(
	position: Vector3,
	heading: Vector3,
	avoid: { Vector3 },
	avoidRadius: number
): Vector3
	local dir = Vector3.new(heading.X, 0, heading.Z)
	if dir.Magnitude > 1e-3 then
		dir = dir.Unit
	else
		dir = Vector3.new(1, 0, 0)
	end
	if avoidRadius > 0 then
		for _, spot in ipairs(avoid) do
			local away = Vector3.new(position.X - spot.X, 0, position.Z - spot.Z)
			local dist = away.Magnitude
			if dist < avoidRadius then
				local awayUnit = if dist > 1e-3 then away.Unit else dir
				local weight = 2 * (1 - dist / avoidRadius) + 0.5
				dir += awayUnit * weight
			end
		end
	end
	return if dir.Magnitude > 1e-3 then dir.Unit else Vector3.new(1, 0, 0)
end

function BrainMechanics.selfTest()
	-- Escape progress.
	local p1, freed1 = BrainMechanics.escapeProgress(0, 1, 10)
	assert(p1 == 1 and not freed1, "first press advances escape progress")
	local p2, freed2 = BrainMechanics.escapeProgress(8, 2, 10)
	assert(p2 == 10 and freed2, "reaching goal frees the player")

	-- Blast radius.
	local blastOrigin = Vector3.new(0, 2, 0)
	assert(BrainMechanics.inBlast(blastOrigin, Vector3.new(9, 2, 0), 10, 0), "target inside blast radius is hit")
	assert(
		BrainMechanics.inBlast(blastOrigin, Vector3.new(11.5, 8, 0), 10, 2),
		"body radius extends edge hit and ignores Y"
	)
	assert(
		not BrainMechanics.inBlast(blastOrigin, Vector3.new(13, 2, 0), 10, 2),
		"target outside blast + radius is safe"
	)

	-- Wander direction.
	local freeRoam = BrainMechanics.wanderDirection(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), {}, 12)
	assert(freeRoam.X > 0.99, "roaming keeps heading when nobody to avoid")
	local steerAway =
		BrainMechanics.wanderDirection(Vector3.new(5, 0, 0), Vector3.new(-1, 0, 0), { Vector3.new(0, 0, 0) }, 12)
	assert(steerAway.X > 0, "roaming steers away from a grabbed player inside avoidRadius")
	local farIgnore =
		BrainMechanics.wanderDirection(Vector3.new(30, 0, 0), Vector3.new(-1, 0, 0), { Vector3.new(0, 0, 0) }, 12)
	assert(farIgnore.X < -0.99, "roaming ignores grabbed players outside avoidRadius")

	-- Progressive daze speed factors drop with each stack and clamp cleanly.
	local factors = { 0.6, 0.4, 0.25, 0.15 }
	assert(BrainMechanics.dazeSpeedFactor(0, factors) == 1, "zero stacks keeps full speed")
	assert(BrainMechanics.dazeSpeedFactor(1, factors) == 0.6, "1 stack slows to 60%")
	assert(BrainMechanics.dazeSpeedFactor(3, factors) == 0.25, "3 stacks slows to 25%")
	assert(BrainMechanics.dazeSpeedFactor(9, factors) == 0.15, "excess stacks clamp to minimum speed factor")
end

return BrainMechanics
