--!strict
--[[
	The rules of a swing, shared by both realms: which hit of the combo a press is, and whether a
	target is inside a swing or a spin.

	The client calls these to *predict* (which slash to draw, which enemy to turn towards) and the
	server calls the same functions to *decide* (who takes damage). Keeping one copy is what stops
	"I clearly hit it" from being a bug report: if the two ever disagree, it is because the server
	saw an older position, never because it used a different rule.

	All geometry is flat (X/Z). The room is a floor, and a jump should not make a swing miss.
]]

local Melee = {}

export type Target = {
	position: Vector3,
	radius: number?,
}

export type TargetPick = {
	index: number,
	direction: Vector3,
	distance: number,
	radius: number,
}

export type HitboxShape = "arc" | "radius" | "corridor"

export type HitboxVolume = {
	shape: HitboxShape,
	facing: Vector3,
	range: number,
	arc: number?,
	halfWidth: number?,
}

export type LockQuery = {
	origin: Vector3,
	targetPosition: Vector3,
	targetRadius: number,
	moveInput: Vector3?,
	maxRange: number,
	lockCone: number,
}

export type TargetQuery = {
	origin: Vector3,
	facing: Vector3,
	targets: { Target },
	range: number,
	cone: number,
	angleWeight: number?,
	preferredIndex: number?,
	lockCone: number?,
	hasMoveInput: boolean?,
}

-- Which hit of the combo this press is. A press inside `window` of the last one continues the
-- chain and wraps after the last hit; anything later, or a first press, starts it at 1.
function Melee.nextStep(step: number, lastAt: number, now: number, hits: number, window: number): number
	if step < 1 or hits < 1 or now - lastAt > window then
		return 1
	end
	return step % hits + 1
end

-- The horizontal part of a direction, as a unit vector — or nil when there is none, so a caller
-- with a straight-down aim falls back to the way the player is facing rather than to NaN. The same for
-- one too long to measure: each part of a client's aim can be finite and its length not.
function Melee.flat(direction: Vector3): Vector3?
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 or flat.Magnitude == math.huge then
		return nil
	end
	return flat.Unit
end

-- Flat distance between two points.
function Melee.distance(a: Vector3, b: Vector3): number
	return Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
end

-- Inside a swing: within `range` of `origin`, and within `arc` degrees centred on `facing`.
-- A target standing on the player counts as in front of them — at zero distance there is no
-- direction to be outside of, and missing a point-blank enemy reads as a broken game.
function Melee.inArc(origin: Vector3, facing: Vector3, target: Vector3, range: number, arc: number): boolean
	local offset = Vector3.new(target.X - origin.X, 0, target.Z - origin.Z)
	local distance = offset.Magnitude
	if distance > range then
		return false
	end
	if distance < 1e-3 then
		return true
	end
	local forward = Melee.flat(facing)
	if not forward then
		return false
	end
	return offset.Unit:Dot(forward) >= math.cos(math.rad(arc / 2)) - 1e-6
end

-- Inside a spin: within `radius` of `origin`, in every direction.
function Melee.inRadius(origin: Vector3, target: Vector3, radius: number): boolean
	return Melee.distance(origin, target) <= radius
end

-- Inside a forward corridor/capsule (used by Stinger piercing lunges and Over Drive ranged slash
-- waves): checks flat distance from `target` to the line segment `[origin, origin + forward * length]`.
function Melee.inCorridor(origin: Vector3, facing: Vector3, target: Vector3, length: number, halfWidth: number): boolean
	if length <= 0 or halfWidth <= 0 then
		return false
	end
	local forward = Melee.flat(facing)
	if not forward then
		return false
	end
	local offset = Vector3.new(target.X - origin.X, 0, target.Z - origin.Z)
	local along = math.clamp(offset:Dot(forward), 0, length)
	local closest = forward * along
	return (offset - closest).Magnitude <= halfWidth + 1e-6
end

-- Unified active-hitbox membership test used across multi-frame lingering melee windows
-- (arc swings, 360-degree spins/slams, and piercing corridors).
function Melee.inHitbox(volume: HitboxVolume, origin: Vector3, target: Vector3, targetRadius: number): boolean
	local pad = math.max(targetRadius, 0)
	if volume.shape == "radius" then
		return Melee.inRadius(origin, target, volume.range + pad)
	elseif volume.shape == "corridor" then
		return Melee.inCorridor(origin, volume.facing, target, volume.range, math.max(volume.halfWidth or 0, 0) + pad)
	end
	return Melee.inArc(origin, volume.facing, target, volume.range + pad, volume.arc or 120)
end

-- Minimum time before the next swing may start (entering recovery cancel). The heavy combo
-- finisher can carry a longer recovery interval than light combo hits.
function Melee.attackInterval(
	previousStep: number,
	comboHits: number,
	baseInterval: number,
	finisherInterval: number?
): number
	if finisherInterval ~= nil and finisherInterval > 0 and comboHits > 0 and previousStep >= comboHits then
		return finisherInterval
	end
	return baseInterval
end

-- Decides whether an active DMC soft-lock onto a target should persist: stays locked whenever the
-- target is within `maxRange + targetRadius` and the player is either pressing no direction
-- (`moveInput == nil` or degenerate) OR steering in the general direction of the target
-- (`lockCone`). Pressing any other direction breaks the lock immediately.
function Melee.shouldKeepLock(query: LockQuery): boolean
	if query.maxRange <= 0 or query.lockCone <= 0 then
		return false
	end
	local offset = Vector3.new(query.targetPosition.X - query.origin.X, 0, query.targetPosition.Z - query.origin.Z)
	local distance = offset.Magnitude
	if distance > query.maxRange + math.max(query.targetRadius, 0) then
		return false
	end
	if not query.moveInput then
		return true
	end
	local flatMove = Melee.flat(query.moveInput)
	if not flatMove then
		return true
	end
	if distance < 1e-3 then
		return true
	end
	local minDot = math.cos(math.rad(math.clamp(query.lockCone, 0, 360) / 2)) - 1e-6
	return (offset / distance):Dot(flatMove) >= minDot
end

-- Picks the best enemy in front of `facing` (within `cone` degrees and `range` studs + enemy
-- radius) to snap a basic attack or skill onto. Prioritises enemies aligned with where the player
-- is heading, breaking ties by proximity so a nearby aligned enemy beats a far dead-ahead one.
-- When `preferredIndex` is given (locked target), that target stays locked while in range if no
-- directional input is pressed (`hasMoveInput == false`) OR the input stays inside `lockCone`.
-- Steering outside `lockCone` drops the lock and searches for a new target in `facing`.
function Melee.pickTarget(query: TargetQuery): TargetPick?
	local origin = query.origin
	local range = query.range
	local cone = query.cone
	local forward = Melee.flat(query.facing)
	if not forward or range <= 0 or cone <= 0 then
		return nil
	end

	local preferredIndex = query.preferredIndex
	if preferredIndex ~= nil then
		local preferred = query.targets[preferredIndex]
		if preferred then
			local radius = preferred.radius or 0
			local offset = Vector3.new(preferred.position.X - origin.X, 0, preferred.position.Z - origin.Z)
			local distance = offset.Magnitude
			if distance <= range + radius then
				local dir = if distance < 1e-3 then forward else offset / distance
				local keepCone = if query.lockCone ~= nil then query.lockCone else cone
				local keep = if query.hasMoveInput == false
					then keepCone > 0
					else Melee.shouldKeepLock({
						origin = origin,
						targetPosition = preferred.position,
						targetRadius = radius,
						moveInput = forward,
						maxRange = range,
						lockCone = keepCone,
					})
				if keep then
					return {
						index = preferredIndex,
						direction = dir,
						distance = distance,
						radius = radius,
					}
				end
			end
		end
	end

	local halfRad = math.rad(math.clamp(cone, 0, 360) / 2)
	local minDot = math.cos(halfRad) - 1e-6
	local weight = math.clamp(if query.angleWeight ~= nil then query.angleWeight else 0.65, 0, 1)

	local bestIndex: number? = nil
	local bestDirection: Vector3 = forward
	local bestDistance = 0
	local bestRadius = 0
	local bestScore = math.huge

	for index, target in ipairs(query.targets) do
		local radius = target.radius or 0
		local offset = Vector3.new(target.position.X - origin.X, 0, target.position.Z - origin.Z)
		local distance = offset.Magnitude
		if distance <= range + radius then
			local dir: Vector3
			local dot: number
			if distance < 1e-3 then
				dir = forward
				dot = 1
			else
				dir = offset / distance
				dot = dir:Dot(forward)
			end

			if dot >= minDot then
				local angleNorm = if halfRad > 1e-6 then math.acos(math.clamp(dot, -1, 1)) / halfRad else 0
				local distNorm = math.clamp(distance / range, 0, 1)
				local score = angleNorm * weight + distNorm * (1 - weight)
				if score < bestScore then
					bestScore = score
					bestIndex = index
					bestDirection = dir
					bestDistance = distance
					bestRadius = radius
				end
			end
		end
	end

	if not bestIndex then
		return nil
	end

	return {
		index = bestIndex,
		direction = bestDirection,
		distance = bestDistance,
		radius = bestRadius,
	}
end

-- How far the attacker should lunge toward a picked target so they stop `stopDistance` studs
-- outside `targetRadius` without overshooting past it. Returns 0 when already in sticking range.
function Melee.lungeDistance(distance: number, targetRadius: number, stopDistance: number, maxDistance: number): number
	if maxDistance <= 0 then
		return 0
	end
	local gap = distance - (targetRadius + stopDistance)
	if gap <= 0 then
		return 0
	end
	return math.min(gap, maxDistance)
end

-- Normalised [0, 1] heavy-attack charge progress from a start timestamp and required duration.
function Melee.chargeProgress(startedAt: any, now: number, duration: number): number
	if type(startedAt) ~= "number" or startedAt <= 0 or duration <= 0 then
		return 0
	end
	return math.clamp((now - startedAt) / duration, 0, 1)
end

-- True once a charge started at `startedAt` has reached `duration` (minus optional network slack).
function Melee.isChargeReady(startedAt: any, now: number, duration: number, slack: number?): boolean
	if type(startedAt) ~= "number" or startedAt <= 0 or duration <= 0 then
		return false
	end
	local required = math.max(duration - (slack or 0), 0)
	return now - startedAt >= required
end

--=============================================================================
-- Self test
--=============================================================================

local function testComboAndGeometry()
	-- The combo.
	assert(Melee.nextStep(0, -math.huge, 10, 3, 0.6) == 1, "a first press is hit 1")
	assert(Melee.nextStep(1, 10, 10.3, 3, 0.6) == 2, "a press inside the window continues")
	assert(Melee.nextStep(2, 10, 10.3, 3, 0.6) == 3, "the chain reaches the heavy hit")
	assert(Melee.nextStep(3, 10, 10.3, 3, 0.6) == 1, "the chain wraps after the last hit")
	assert(Melee.nextStep(2, 10, 11, 3, 0.6) == 1, "a late press starts the chain again")

	-- The swing.
	local origin = Vector3.new(0, 0, 0)
	local north = Vector3.new(0, 0, -1)
	assert(Melee.inArc(origin, north, Vector3.new(0, 0, -5), 8, 120), "straight ahead is hit")
	assert(not Melee.inArc(origin, north, Vector3.new(0, 0, 5), 8, 120), "behind is not hit")
	assert(not Melee.inArc(origin, north, Vector3.new(0, 0, -9), 8, 120), "out of range is not hit")
	-- 60 degrees off a 120-degree arc is exactly on its edge, and the edge counts.
	local edge = Vector3.new(math.sin(math.rad(60)), 0, -math.cos(math.rad(60))) * 5
	assert(Melee.inArc(origin, north, edge, 8, 120), "the edge of the arc is hit")
	assert(Melee.inArc(origin, north, origin, 8, 120), "point blank is hit")
	-- Height is ignored: a target on a ledge or a player mid-jump is judged on the floor plan.
	assert(Melee.inArc(origin, north, Vector3.new(0, 6, -5), 8, 120), "height does not make a swing miss")
	assert(not Melee.inArc(origin, Vector3.new(0, -1, 0), Vector3.new(0, 0, -5), 8, 120), "no facing, no swing")

	-- The spin.
	assert(Melee.inRadius(origin, Vector3.new(0, 0, 11), 12), "inside the spin is hit")
	assert(Melee.inRadius(origin, Vector3.new(-11, 0, 0), 12), "the spin hits behind too")
	assert(not Melee.inRadius(origin, Vector3.new(13, 0, 0), 12), "outside the spin is not hit")

	-- Forward corridor (Stinger & Over Drive waves).
	assert(Melee.inCorridor(origin, north, Vector3.new(0, 0, -20), 26, 3.25), "center of corridor is hit")
	assert(
		Melee.inCorridor(origin, north, Vector3.new(3.0, 4, -12), 26, 3.25),
		"within half-width ignores height and hits"
	)
	assert(Melee.inCorridor(origin, north, origin, 26, 3.25), "point-blank origin is hit")
	assert(not Melee.inCorridor(origin, north, Vector3.new(5.0, 0, -12), 26, 3.25), "outside lateral half-width misses")
	assert(not Melee.inCorridor(origin, north, Vector3.new(0, 0, -35), 26, 3.25), "beyond corridor length + cap misses")
	assert(not Melee.inCorridor(origin, north, Vector3.new(0, 0, 8), 26, 3.25), "far behind origin misses")
	assert(
		not Melee.inCorridor(origin, Vector3.new(0, -1, 0), Vector3.new(0, 0, -5), 26, 3.25),
		"vertical facing misses"
	)

	assert(Melee.flat(Vector3.new(0, -3, 0)) == nil, "a vertical direction has no flat part")
	assert(Melee.flat(Vector3.new(1e30, 0, 1e30)) == nil, "nor one whose length is infinite")
end

local function testTargetPicking()
	local origin = Vector3.new(0, 0, 0)
	local north = Vector3.new(0, 0, -1)

	-- Forward target picking: aligned ahead beats closer off-angle, never snaps behind or sideways.
	local offAngle = Vector3.new(math.sin(math.rad(55)), 0, -math.cos(math.rad(55))) * 6
	local pickAligned = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = offAngle, radius = 2 },
			{ position = Vector3.new(0, 0, -10), radius = 2 },
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
	})
	assert(pickAligned ~= nil and pickAligned.index == 2, "aligned enemy ahead beats closer off-angle enemy")

	local pickCloser = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = Vector3.new(0, 0, -13), radius = 2 },
			{ position = Vector3.new(0, 0, -5), radius = 2 },
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
	})
	assert(pickCloser ~= nil and pickCloser.index == 2, "closer enemy on the same line wins")

	-- 120-degree cone means +/-60 degrees: 59 deg is picked, 65 deg is ignored.
	local insideCone = Vector3.new(math.sin(math.rad(59)), 0, -math.cos(math.rad(59))) * 6
	local outsideCone = Vector3.new(math.sin(math.rad(65)), 0, -math.cos(math.rad(65))) * 6
	local pickConeEdge = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = insideCone, radius = 2 },
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
	})
	assert(pickConeEdge ~= nil and pickConeEdge.index == 1, "enemy inside +/-60 deg window is picked")

	local pickNone = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = Vector3.new(0, 0, 3), radius = 2 }, -- directly behind
			{ position = outsideCone, radius = 2 }, -- 65 degrees off (> 60 deg half-cone)
			{ position = Vector3.new(4, 0, 0), radius = 2 }, -- 90 degrees to the side
			{ position = Vector3.new(0, 0, -20), radius = 2 }, -- beyond range + radius
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
	})
	assert(pickNone == nil, "enemies behind, outside +/-60 deg cone, or out of range are ignored")

	local pickPointBlank = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = Vector3.new(0, 4, 0), radius = 2 },
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
	})
	assert(
		pickPointBlank ~= nil and pickPointBlank.index == 1 and pickPointBlank.direction:Dot(north) > 0.999,
		"point-blank enemy keeps forward facing regardless of height"
	)

	assert(Melee.pickTarget({
		origin = origin,
		facing = Vector3.new(0, -1, 0),
		targets = { { position = Vector3.new(0, 0, -5), radius = 2 } },
		range = 15,
		cone = 120,
	}) == nil, "vertical facing picks nothing")
end

local function testStickyLockAndCharge()
	local origin = Vector3.new(0, 0, 0)
	local north = Vector3.new(0, 0, -1)

	-- Sticky combo targeting: keeps preferred enemy while still heading toward it, even if a
	-- closer/more-centered enemy appears; releases when steering away or out of range.
	local stickyTargets = {
		{ position = Vector3.new(0, 0, -5), radius = 2 }, -- dead ahead and closer
		{ position = Vector3.new(math.sin(math.rad(35)), 0, -math.cos(math.rad(35))) * 10, radius = 2 }, -- locked, 35 deg off
	}
	local kept = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = stickyTargets,
		range = 15,
		cone = 120,
		angleWeight = 0.65,
		preferredIndex = 2,
		lockCone = 110,
	})
	assert(kept ~= nil and kept.index == 2, "keeps locked target while still within lock cone")

	-- Turning 75 degrees left puts target 2 at 110 degrees off facing (> 55 deg half-cone).
	local westish = Vector3.new(-math.sin(math.rad(75)), 0, -math.cos(math.rad(75)))
	local switched = Melee.pickTarget({
		origin = origin,
		facing = westish,
		targets = {
			{ position = westish * 6, radius = 2 },
			stickyTargets[2],
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
		preferredIndex = 2,
		lockCone = 110,
	})
	assert(switched ~= nil and switched.index == 1, "drops lock and switches when player steers away")

	local droppedRange = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = Vector3.new(0, 0, -6), radius = 2 },
			{ position = Vector3.new(0, 0, -25), radius = 2 },
		},
		range = 15,
		cone = 120,
		angleWeight = 0.65,
		preferredIndex = 2,
		lockCone = 110,
	})
	assert(droppedRange ~= nil and droppedRange.index == 1, "drops lock when locked target leaves range")

	-- Lunge distance: zero when already stuck to target, exact gap in mid-range, clamped at max.
	assert(Melee.lungeDistance(4, 2, 2.5, 8) == 0, "no lunge when already within stop distance")
	assert(math.abs(Melee.lungeDistance(8, 2, 2.5, 8) - 3.5) < 1e-4, "mid-range lunges exact remaining gap")
	assert(Melee.lungeDistance(15, 2, 2.5, 8) == 8, "far target clamps lunge to max distance")

	-- Charged heavy attack progress & readiness.
	assert(Melee.chargeProgress(0, 10, 3) == 0, "inactive charge reports 0 progress")
	assert(math.abs(Melee.chargeProgress(10, 11.5, 3) - 0.5) < 1e-6, "halfway through 3 s charge is 0.5")
	assert(Melee.chargeProgress(10, 15, 3) == 1, "progress clamps to 1 at or past duration")
	assert(not Melee.isChargeReady(10, 12.5, 3, 0.15), "2.5 s is not ready for a 3 s charge")
	assert(Melee.isChargeReady(10, 12.86, 3, 0.15), "within slack of 3 s is accepted")
	assert(Melee.isChargeReady(10, 13.0, 3, 0), "exact 3 s is ready")
end

local function testSoftLockPersistence()
	local origin = Vector3.new(0, 0, 0)
	local north = Vector3.new(0, 0, -1)

	-- Soft-lock persistence: neutral input keeps lock even if target shifts sideways/behind;
	-- steering in general direction keeps lock; steering elsewhere or leaving range breaks lock.
	local sideEnemy = Vector3.new(8, 0, 0)
	assert(
		Melee.shouldKeepLock({
			origin = origin,
			targetPosition = sideEnemy,
			targetRadius = 2,
			moveInput = nil,
			maxRange = 22,
			lockCone = 120,
		}),
		"neutral input keeps target lock"
	)
	assert(
		Melee.shouldKeepLock({
			origin = origin,
			targetPosition = sideEnemy,
			targetRadius = 2,
			moveInput = Vector3.zero,
			maxRange = 22,
			lockCone = 120,
		}),
		"zero move input keeps target lock"
	)
	assert(
		Melee.shouldKeepLock({
			origin = origin,
			targetPosition = sideEnemy,
			targetRadius = 2,
			moveInput = Vector3.new(0.8, 0, -0.5),
			maxRange = 22,
			lockCone = 120,
		}),
		"input in general direction of target keeps lock"
	)
	assert(not Melee.shouldKeepLock({
		origin = origin,
		targetPosition = sideEnemy,
		targetRadius = 2,
		moveInput = Vector3.new(-1, 0, 0),
		maxRange = 22,
		lockCone = 120,
	}), "input in opposite direction breaks lock")
	assert(not Melee.shouldKeepLock({
		origin = origin,
		targetPosition = sideEnemy,
		targetRadius = 2,
		moveInput = north,
		maxRange = 22,
		lockCone = 120,
	}), "input 90 degrees off target breaks 120-deg lock")
	assert(not Melee.shouldKeepLock({
		origin = origin,
		targetPosition = Vector3.new(30, 0, 0),
		targetRadius = 2,
		moveInput = nil,
		maxRange = 22,
		lockCone = 120,
	}), "out of range breaks lock")

	-- Neutral pickTarget keeps locked target even when character look vector drifted off-angle.
	local neutralKept = Melee.pickTarget({
		origin = origin,
		facing = north,
		targets = {
			{ position = Vector3.new(0, 0, -5), radius = 2 },
			{ position = Vector3.new(8, 0, 2), radius = 2 },
		},
		range = 18,
		cone = 120,
		angleWeight = 0.65,
		preferredIndex = 2,
		lockCone = 120,
		hasMoveInput = false,
	})
	assert(neutralKept ~= nil and neutralKept.index == 2, "neutral input keeps locked target regardless of look angle")
end

local function testCadenceAndHitboxes()
	local origin = Vector3.new(0, 0, 0)
	local north = Vector3.new(0, 0, -1)

	-- Finisher attack interval uses longer cadence only after the final combo hit.
	assert(Melee.attackInterval(1, 3, 0.36, 0.50) == 0.36, "light step uses base interval")
	assert(Melee.attackInterval(3, 3, 0.36, 0.50) == 0.50, "combo finisher uses finisher interval")

	-- Unified lingering hitbox shapes (arc, radius, corridor) respect target radius padding.
	assert(
		Melee.inHitbox({ shape = "arc", facing = north, range = 8, arc = 120 }, origin, Vector3.new(0, 0, -9.5), 2),
		"arc hitbox includes target radius"
	)
	assert(
		not Melee.inHitbox({ shape = "arc", facing = north, range = 8, arc = 120 }, origin, Vector3.new(0, 0, 4), 2),
		"arc hitbox excludes behind"
	)
	assert(
		Melee.inHitbox({ shape = "radius", facing = north, range = 12 }, origin, Vector3.new(0, 0, 13.5), 2),
		"radius hitbox hits 360 with radius"
	)
	assert(
		Melee.inHitbox(
			{ shape = "corridor", facing = north, range = 26, halfWidth = 3.25 },
			origin,
			Vector3.new(4.5, 0, -15),
			2
		),
		"corridor hitbox includes target radius"
	)
end

function Melee.selfTest()
	testComboAndGeometry()
	testTargetPicking()
	testStickyLockAndCharge()
	testSoftLockPersistence()
	testCadenceAndHitboxes()
end

return Melee
