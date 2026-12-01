--!strict
--[[
	How an enemy's body turns on the floor plane: an ease-out toward the wanted heading, capped at
	a top angular speed so a big turn reads as a turn rather than a cut.

	The old blend took `dt * rate` of the remaining angle with no cap, which at the aiming rate
	covered ~90% of any turn in a tenth of a second: a Cazador walking away spun round in one or two
	replicated frames to shoot. See docs/combat.md, "Turning".
]]

local Facing = {}

local DEFAULT_DIR = Vector3.new(0, 0, -1)

local function flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < 1e-3 then
		return nil
	end
	return flat.Unit
end

local function yawOf(v: Vector3): number
	return math.atan2(v.X, v.Z)
end

local function fromYaw(yaw: number): Vector3
	return Vector3.new(math.sin(yaw), 0, math.cos(yaw))
end

-- Signed shortest-arc angle from `a` to `b`, in (-pi, pi].
function Facing.angleBetween(a: Vector3, b: Vector3): number
	local ua, ub = flatUnit(a), flatUnit(b)
	if not ua or not ub then
		return 0
	end
	return ((yawOf(ub) - yawOf(ua) + math.pi) % (math.pi * 2)) - math.pi
end

-- One step from `current` toward `desired`: `1 - exp(-rate * dt)` of the remaining angle (so the
-- feel does not change with frame rate), never faster than `maxSpeed` radians per second.
function Facing.turnToward(current: Vector3, desired: Vector3, dt: number, rate: number, maxSpeed: number): Vector3
	local cur = flatUnit(current)
	local des = flatUnit(desired)
	if not des then
		return cur or DEFAULT_DIR
	end
	if not cur then
		return des
	end
	local diff = Facing.angleBetween(cur, des)
	local step = diff * (1 - math.exp(-math.max(rate, 0) * math.max(dt, 0)))
	local cap = math.max(maxSpeed, 0) * math.max(dt, 0)
	step = math.clamp(step, -cap, cap)
	return fromYaw(yawOf(cur) + step)
end

-- `current` rotated toward `desired` until it is at most `maxError` radians off: what a shot
-- forces when it leaves before the turn has finished, so it can never leave sideways.
function Facing.clampError(current: Vector3, desired: Vector3, maxError: number): Vector3
	local cur = flatUnit(current)
	local des = flatUnit(desired)
	if not des then
		return cur or DEFAULT_DIR
	end
	if not cur then
		return des
	end
	local diff = Facing.angleBetween(cur, des)
	if math.abs(diff) <= maxError then
		return cur
	end
	return fromYaw(yawOf(des) - math.sign(diff) * maxError)
end

function Facing.selfTest()
	local function deg(v: number): number
		return math.deg(v)
	end
	local fwd = Vector3.new(0, 0, -1)
	local back = Vector3.new(0, 0, 1)
	local right = Vector3.new(1, 0, 0)

	-- Facing -Z, +X is a quarter turn clockwise seen from above: negative yaw.
	assert(math.abs(deg(Facing.angleBetween(fwd, right)) + 90) < 1e-3, "quarter turn is -90 deg")
	assert(math.abs(Facing.angleBetween(fwd, fwd)) < 1e-6, "no turn")

	-- A half turn is capped: at 360 deg/s it takes at least half a second, whatever the rate.
	local dir = fwd
	local t = 0
	while math.abs(Facing.angleBetween(dir, back)) > math.rad(2) and t < 5 do
		dir = Facing.turnToward(dir, back, 1 / 60, 50, math.rad(360))
		t += 1 / 60
	end
	assert(t >= 0.49, `a capped half turn must take its time (took {t})`)
	assert(t < 1, `a capped half turn must still finish (took {t})`)

	-- The ease-out is frame-rate independent: 30 Hz and 120 Hz land on the same heading.
	local a, b = fwd, fwd
	for _ = 1, 30 do
		a = Facing.turnToward(a, right, 1 / 30, 8, math.huge)
	end
	for _ = 1, 120 do
		b = Facing.turnToward(b, right, 1 / 120, 8, math.huge)
	end
	assert(math.abs(Facing.angleBetween(a, b)) < math.rad(0.5), "turn speed must not depend on frame rate")

	-- Turning never overshoots and stays on the floor plane.
	local s = Facing.turnToward(fwd, right, 1, 1000, math.huge)
	assert(math.abs(Facing.angleBetween(s, right)) < 1e-3 and math.abs(s.Y) < 1e-9, "a full step lands on the target")

	-- Degenerate inputs keep the current heading rather than producing NaN.
	local keep = Facing.turnToward(right, Vector3.zero, 1 / 60, 10, 10)
	assert(math.abs(Facing.angleBetween(keep, right)) < 1e-6, "no wanted heading keeps the current one")
	assert(Facing.turnToward(Vector3.zero, right, 1 / 60, 10, 10) == right, "no current heading takes the wanted one")

	-- The fire clamp leaves a small error alone and pulls a large one back to the limit.
	local small = Facing.clampError(fwd, Facing.turnToward(fwd, right, 1, 1000, math.rad(10)), math.rad(15))
	assert(math.abs(Facing.angleBetween(small, fwd)) < 1e-6, "within the limit: untouched")
	local big = Facing.clampError(fwd, back, math.rad(15))
	assert(
		math.abs(math.abs(deg(Facing.angleBetween(big, back))) - 15) < 1e-3,
		"beyond the limit: exactly the limit off"
	)
end

return Facing
