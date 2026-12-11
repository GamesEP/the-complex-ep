--!strict
--[[
	The soft target lock's rules, as a function of positions, directions and ranges: whether a
	lock is still alive, how big an enemy is for targeting, and which enemy an attack or ability
	snaps onto. The client reads the bodies out of the world; this decides between them, so the
	ordering cases ("steering away from a lock", "a lock that timed out") are asserted offline.

	Scoring itself is `Melee.pickTarget`, the same rule the server's swings agree with. See
	docs/combat.md.
]]

local Melee = require(script.Parent.Melee)

local Targeting = {}

export type ChooseQuery = {
	origin: Vector3,
	-- The flattened move input, or nil when the player is pressing no direction.
	moveDir: Vector3?,
	-- Where the character looks; used as the facing when there is no move input.
	fallbackFacing: Vector3,
	targets: { Melee.Target },
	-- Index into `targets` of the currently locked enemy, when the lock is alive and the body is
	-- still in the world.
	preferredIndex: number?,
	range: number,
	cone: number,
	angleWeight: number,
	lockCone: number,
}

export type CursorChooseQuery = {
	origin: Vector3,
	cursorDir: Vector3,
	-- Floor-plane world point under the cursor, when available, so hovering directly over an enemy
	-- beats a closer enemy slightly off-cursor.
	cursorPoint: Vector3?,
	targets: { Melee.Target },
	preferredIndex: number?,
	range: number,
	cone: number,
	lockCone: number,
	angleWeight: number,
	hoverPad: number,
	assistEnabled: boolean,
}

-- A lock survives while an attack or ability is in flight, or for `lockDuration` after the last
-- engagement. `lastEngageAt = -math.huge` is "never engaged" and is never alive on its own.
function Targeting.isLockAlive(
	hasActiveAction: boolean,
	clock: number,
	lastEngageAt: number,
	lockDuration: number
): boolean
	return hasActiveAction or (clock - lastEngageAt <= lockDuration)
end

-- An enemy body's targeting radius: half its widest horizontal extent.
function Targeting.bodyRadius(size: Vector3): number
	return math.max(size.X, size.Z) / 2
end

-- Resolves the attack/ability target: keeps the locked target while neutral (`moveDir == nil`) or
-- steering in its general direction (`lockCone`); steering any other direction drops the lock and
-- picks a new target along `moveDir`, or nothing if none is there.
function Targeting.choose(query: ChooseQuery): Melee.TargetPick?
	return Melee.pickTarget({
		origin = query.origin,
		facing = query.moveDir or query.fallbackFacing,
		targets = query.targets,
		range = query.range,
		cone = query.cone,
		angleWeight = query.angleWeight,
		preferredIndex = query.preferredIndex,
		lockCone = query.lockCone,
		hasMoveInput = query.moveDir ~= nil,
	})
end

-- Resolves the attack/ability target in Mouse Aim mode: when `assistEnabled` is false, returns nil
-- so attacks swing strictly along `cursorDir`. When enabled, an enemy directly hovered by
-- `cursorPoint` (within `radius + hoverPad` and within `range + radius` of `origin`) wins first;
-- otherwise uses the same `Melee.pickTarget` rule with `cursorDir` standing in for move direction.
function Targeting.chooseCursor(query: CursorChooseQuery): Melee.TargetPick?
	if not query.assistEnabled then
		return nil
	end
	local forward = Melee.flat(query.cursorDir)
	if not forward or query.range <= 0 then
		return nil
	end

	local cursorPoint = query.cursorPoint
	if cursorPoint then
		local bestIndex: number? = nil
		local bestHoverDist = math.huge
		local bestOriginDist = 0
		local bestRadius = 0
		local bestDir = forward
		for idx, target in ipairs(query.targets) do
			local radius = target.radius or 0
			local originOffset = Vector3.new(target.position.X - query.origin.X, 0, target.position.Z - query.origin.Z)
			local originDist = originOffset.Magnitude
			if originDist <= query.range + radius then
				local hoverDist = Melee.distance(cursorPoint, target.position)
				if hoverDist <= radius + query.hoverPad and hoverDist < bestHoverDist then
					bestHoverDist = hoverDist
					bestIndex = idx
					bestOriginDist = originDist
					bestRadius = radius
					bestDir = if originDist < 1e-3 then forward else originOffset / originDist
				end
			end
		end
		if bestIndex ~= nil then
			return {
				index = bestIndex,
				direction = bestDir,
				distance = bestOriginDist,
				radius = bestRadius,
			}
		end
	end

	return Melee.pickTarget({
		origin = query.origin,
		facing = forward,
		targets = query.targets,
		range = query.range,
		cone = query.cone,
		angleWeight = query.angleWeight,
		preferredIndex = query.preferredIndex,
		lockCone = query.lockCone,
		hasMoveInput = true,
	})
end

--=============================================================================
-- Self test
--=============================================================================

function Targeting.selfTest()
	-- Lock lifetime.
	assert(Targeting.isLockAlive(false, 1, 0, 2.4), "a fresh engagement keeps the lock")
	assert(not Targeting.isLockAlive(false, 3, 0, 2.4), "an idle lock times out")
	assert(Targeting.isLockAlive(true, 30, 0, 2.4), "an action in flight keeps a timed-out lock")
	assert(not Targeting.isLockAlive(false, 0, -math.huge, 2.4), "never engaged is never locked")

	assert(Targeting.bodyRadius(Vector3.new(4, 10, 6)) == 3, "radius is half the widest flat side")
	assert(Targeting.bodyRadius(Vector3.new(8, 1, 2)) == 4, "height does not count")

	local origin = Vector3.zero
	local north = Vector3.new(0, 0, -1)
	local east = Vector3.new(1, 0, 0)
	local south = Vector3.new(0, 0, 1)
	-- 1: ahead (north), 2: to the right (east).
	local targets: { Melee.Target } = {
		{ position = Vector3.new(0, 0, -5), radius = 1 },
		{ position = Vector3.new(5, 0, 0), radius = 1 },
	}
	local function query(moveDir: Vector3?, facing: Vector3, preferred: number?): ChooseQuery
		return {
			origin = origin,
			moveDir = moveDir,
			fallbackFacing = facing,
			targets = targets,
			preferredIndex = preferred,
			range = 18,
			cone = 120,
			angleWeight = 0.65,
			lockCone = 120,
		}
	end

	local pick = Targeting.choose(query(nil, north, nil))
	assert(pick and pick.index == 1, "neutral input picks the enemy the character faces")
	assert(pick.radius == 1 and math.abs(pick.distance - 5) < 1e-6, "the pick carries distance and radius")

	pick = Targeting.choose(query(nil, north, 2))
	assert(pick and pick.index == 2, "neutral input keeps a lock even off to the side")
	assert((pick.direction - east).Magnitude < 1e-6, "a kept lock aims at the locked enemy")

	pick = Targeting.choose(query(north, north, 1))
	assert(pick and pick.index == 1, "steering toward the lock keeps it")

	pick = Targeting.choose(query(east, north, 1))
	assert(pick and pick.index == 2, "steering away drops the lock and picks along the input")

	pick = Targeting.choose(query(south, north, 1))
	assert(pick == nil, "steering away from everything picks nothing")

	pick = Targeting.choose(query(south, south, nil))
	assert(pick == nil, "nothing behind the character is picked")

	local far: { Melee.Target } = { { position = Vector3.new(0, 0, -30), radius = 1 } }
	local farQuery = query(nil, north, nil)
	farQuery.targets = far
	assert(Targeting.choose(farQuery) == nil, "an enemy out of range is not picked")

	-- Mouse Aim cursor targeting: direct hover wins, assist off returns nil, pointing away switches.
	local cursorPick = Targeting.chooseCursor({
		origin = origin,
		cursorDir = east,
		cursorPoint = Vector3.new(5.5, 0, 0.2),
		targets = targets,
		preferredIndex = 1,
		range = 18,
		cone = 70,
		lockCone = 80,
		angleWeight = 0.65,
		hoverPad = 2.5,
		assistEnabled = true,
	})
	assert(cursorPick and cursorPick.index == 2, "hovering an enemy picks it even while another was locked")

	local noAssist = Targeting.chooseCursor({
		origin = origin,
		cursorDir = east,
		cursorPoint = Vector3.new(5, 0, 0),
		targets = targets,
		preferredIndex = 2,
		range = 18,
		cone = 70,
		lockCone = 80,
		angleWeight = 0.65,
		hoverPad = 2.5,
		assistEnabled = false,
	})
	assert(noAssist == nil, "disabling cursor assist returns nil for pure raw cursor aim")

	local awayCursor = Targeting.chooseCursor({
		origin = origin,
		cursorDir = south,
		cursorPoint = Vector3.new(0, 0, 8),
		targets = targets,
		preferredIndex = 1,
		range = 18,
		cone = 70,
		lockCone = 80,
		angleWeight = 0.65,
		hoverPad = 2.5,
		assistEnabled = true,
	})
	assert(awayCursor == nil, "pointing cursor away from all enemies breaks lock and picks nothing")
end

return Targeting
