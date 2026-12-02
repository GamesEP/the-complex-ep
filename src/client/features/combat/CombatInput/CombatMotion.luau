--[[
	Every velocity CombatInput puts on HumanoidRootPart: the attack lunge, the forward cleave step,
	the dash's bounded LinearVelocity, and the per-Heartbeat wall guard that stops each of them
	flush against a wall instead of flinging the character. One owner at a time, enforced through
	the generation tokens in the shared context. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local CombatState = require(Shared.features.combat.CombatState)
local Melee = require(Shared.features.combat.Melee)
local Arena = require(Shared.core.Arena)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local TargetLock = require(script.Parent.TargetLock)

local CombatMotion = {}

-- Wall probe: a sphere this wide, plus a ray this much further, and a hit counts as a wall only
-- when its normal is flatter than this (a floor or ramp normal never stops a move).
local WALL_PROBE_RADIUS = 1.05
local WALL_RAY_EXTRA = 0.9
local WALL_NORMAL_MAX_Y = 0.65
-- A move that would start this close to a wall does not start at all.
local FLUSH_WALL_DISTANCE = 1.4
-- Bounded force, never `math.huge`: an unbounded LinearVelocity flings the character vertically
-- out of the arena on wall or corner contact.
local FORCE_PER_MASS = 2200
local MIN_FORCE = 30000
-- A soft stop keeps at most this much upward speed, so a wall-impact rebound cannot launch.
local SOFT_STOP_MAX_RISE = 4

-- Moves shorter than these are not worth a LinearVelocity; the action fires in place. Attack's
-- "will it lunge" check reads `LUNGE_MIN_DISTANCE` too, so the two cannot disagree.
local STEP_MIN_DISTANCE = 0.12
CombatMotion.LUNGE_MIN_DISTANCE = 0.15
local LUNGE_MIN_DISTANCE = CombatMotion.LUNGE_MIN_DISTANCE
-- Extra time allowed past distance / speed before a move gives up on reaching its distance.
local STEP_DURATION_SLACK = 0.04
local LUNGE_DURATION_SLACK = 0.05
-- A step counts as arrived this far outside the target's sweet spot.
local STEP_ARRIVE_SLACK = 0.2
-- Brake lookahead: a fraction of one (capped) frame of travel, so the lunge brakes right inside
-- a close melee sweet spot without stopping early.
local LUNGE_LOOKAHEAD_MAX_DT = 0.02
local LUNGE_LOOKAHEAD_FRACTION = 0.35

-- Wall guard: probe one (capped) frame of travel ahead, padded, within these bounds.
local WALL_GUARD_MAX_DT = 1 / 30
local WALL_GUARD_LEAD = 1.15
local WALL_GUARD_MIN_DISTANCE = 1.2
local WALL_GUARD_MAX_DISTANCE = 2.6
local STEP_WALL_GUARD_MAX_DISTANCE = 2.2
-- Upward speed above this while grounded is a floor rebound, and is zeroed.
local GROUNDED_REBOUND_MAX_Y = 6

local ctx: Context.Context = nil :: any
local body = Status.body

function CombatMotion.init(context: Context.Context)
	ctx = context
end

-- Builds RaycastParams that hit only solid world geometry (`RespectCanCollide = true` skips
-- enemies, drops, floor plates, and VFX) while excluding all player characters. Reuses a single
-- RaycastParams + exclude buffer so per-frame wall checks and recovery magnet-follow stay lean.
local sharedWallParams = RaycastParams.new()
sharedWallParams.FilterType = Enum.RaycastFilterType.Exclude
sharedWallParams.RespectCanCollide = true
local wallExcludeScratch: { Instance } = {}

function CombatMotion.wallCastParams(): RaycastParams
	table.clear(wallExcludeScratch)
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(wallExcludeScratch, p.Character)
		end
	end
	sharedWallParams.FilterDescendantsInstances = wallExcludeScratch
	return sharedWallParams
end
local wallCastParams = CombatMotion.wallCastParams

-- True when a solid wall, pillar, cover bunker, or prop lies within `distance` studs ahead.
-- Ignores near-horizontal floor normals.
local function hitsWallAhead(root: BasePart, direction: Vector3, distance: number): boolean
	local params = wallCastParams()
	local sphere = workspace:Spherecast(root.Position, WALL_PROBE_RADIUS, direction * distance, params)
	if sphere and math.abs(sphere.Normal.Y) < WALL_NORMAL_MAX_Y then
		return true
	end
	local ray = workspace:Raycast(root.Position, direction * (distance + WALL_RAY_EXTRA), params)
	if ray and math.abs(ray.Normal.Y) < WALL_NORMAL_MAX_Y then
		return true
	end
	return false
end

-- Stops residual horizontal velocity and suppresses any upward wall-impact rebound impulse.
local function dampenAfterMove(root: BasePart, hardStop: boolean)
	if not root.Parent then
		return
	end
	local vel = root.AssemblyLinearVelocity
	local y = if hardStop then math.min(vel.Y, 0) else math.min(vel.Y, SOFT_STOP_MAX_RISE)
	if hardStop then
		root.AssemblyLinearVelocity = Vector3.new(0, y, 0)
	else
		local horiz = Vector3.new(vel.X, 0, vel.Z)
		local maxCarry = Config.MOVE_SPEED * 1.15
		if horiz.Magnitude > maxCarry then
			horiz = horiz.Unit * maxCarry
		end
		root.AssemblyLinearVelocity = Vector3.new(horiz.X, y, horiz.Z)
	end
end

-- Creates a bounded-force horizontal LinearVelocity. Returns nil if already flush against a solid
-- obstacle in `direction`.
function CombatMotion.startSafeVelocity(root: BasePart, direction: Vector3, speed: number): Context.ActiveMove?
	if hitsWallAhead(root, direction, FLUSH_WALL_DISTANCE) then
		dampenAfterMove(root, true)
		return nil
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	velocity.LineDirection = direction
	velocity.LineVelocity = speed
	velocity.MaxForce = math.max(root.AssemblyMass * FORCE_PER_MASS, MIN_FORCE)
	velocity.Parent = root
	return {
		velocity = velocity,
		attachment = attachment,
		root = root,
		direction = direction,
		speed = speed,
	}
end
local startSafeVelocity = CombatMotion.startSafeVelocity

function CombatMotion.clearLunge(hardStop: boolean?)
	local activeLunge = ctx.activeLunge
	if activeLunge then
		local moveRoot = activeLunge.root
		if activeLunge.conn then
			activeLunge.conn:Disconnect()
		end
		activeLunge.velocity:Destroy()
		activeLunge.attachment:Destroy()
		ctx.activeLunge = nil
		-- A hard stop zeroes horizontal momentum on arrival so the LinearVelocity never slides the
		-- player past the target's sweet-spot range.
		dampenAfterMove(moveRoot, hardStop == true)
	end
end
local clearLunge = CombatMotion.clearLunge

function CombatMotion.clearStep(hardStop: boolean?)
	local activeStep = ctx.activeStep
	if activeStep then
		local moveRoot = activeStep.root
		if activeStep.conn then
			activeStep.conn:Disconnect()
		end
		activeStep.velocity:Destroy()
		activeStep.attachment:Destroy()
		ctx.activeStep = nil
		dampenAfterMove(moveRoot, hardStop == true)
	end
end
local clearStep = CombatMotion.clearStep

function CombatMotion.clearDash(hardStop: boolean?)
	local activeDash = ctx.activeDash
	if activeDash then
		local moveRoot = activeDash.root
		activeDash.velocity:Destroy()
		activeDash.attachment:Destroy()
		ctx.activeDash = nil
		dampenAfterMove(moveRoot, hardStop == true)
	end
end
local clearDash = CombatMotion.clearDash

-- Single velocity owner teardown: cancels lunge, attack step, dash, and pending startup before
-- starting a competing velocity (Dash, Knockback, Guard, CC, Respawn).
function CombatMotion.clearAllMotion(hardStop: boolean?)
	ctx.startupToken += 1
	ctx.lungeToken += 1
	clearLunge(hardStop)
	ctx.stepToken += 1
	clearStep(hardStop)
	ctx.dashToken += 1
	clearDash(hardStop)
end

export type AttackStepSpec = {
	root: BasePart,
	aim: Vector3,
	distance: number,
	speed: number,
	targetBody: BasePart?,
	targetRadius: number?,
}

-- Short wall-safe forward cleave step for in-range or untargeted swings so attacking still feels
-- kinetic while WalkSpeed = 0 removes directional skating. Stops before a nearby target's sweet-spot.
function CombatMotion.startAttackStep(spec: AttackStepSpec)
	local root = spec.root
	local aim = spec.aim
	local distance = spec.distance
	local speed = spec.speed
	local targetBody = spec.targetBody
	local targetRadius = spec.targetRadius

	local stepDist = distance
	if targetBody and targetBody:IsDescendantOf(workspace) then
		local dist = Melee.distance(root.Position, targetBody.Position)
		local gap = dist - ((targetRadius or 0) + Config.ATTACK_LUNGE_STOP_DISTANCE)
		stepDist = math.clamp(gap, 0, distance)
	end
	if stepDist <= STEP_MIN_DISTANCE or speed <= 0 then
		return
	end

	ctx.stepToken += 1
	local myToken = ctx.stepToken
	clearStep(false)

	local move = startSafeVelocity(root, aim, speed)
	if not move then
		return
	end

	local startPos = root.Position
	local startedAt = os.clock()
	local maxDuration = (stepDist / speed) + STEP_DURATION_SLACK

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if ctx.stepToken ~= myToken then
			conn:Disconnect()
			return
		end
		local currentRoot = body()
		if currentRoot ~= root then
			clearStep(false)
			return
		end
		local activeAction = ctx.activeAction
		if activeAction and os.clock() < activeAction.hitstopEndsAt then
			move.velocity.LineVelocity = 0
			return
		end
		move.velocity.LineVelocity = speed

		local traveled = Melee.distance(startPos, root.Position)
		local reachedTarget = false
		if targetBody and targetBody:IsDescendantOf(workspace) then
			local dist = Melee.distance(root.Position, targetBody.Position)
			if dist <= (targetRadius or 0) + Config.ATTACK_LUNGE_STOP_DISTANCE + STEP_ARRIVE_SLACK then
				reachedTarget = true
			end
		end
		if reachedTarget or traveled >= stepDist or os.clock() - startedAt >= maxDuration then
			ctx.stepToken += 1
			clearStep(true)
		end
	end)
	move.conn = conn
	ctx.activeStep = move
end

export type LungeSpec = {
	root: BasePart,
	targetBody: BasePart?,
	targetRadius: number,
	aim: Vector3,
	maxDist: number,
	stopDist: number,
	speed: number,
	onComplete: (Vector3) -> (),
	allowMoveAbort: boolean?,
	onAbort: ((Vector3, BasePart?, number) -> ())?,
}

-- A tracked lunge aborted by steering away: ends it, retargets along the new input, and hands the
-- new aim to the caller's abort handler (or its completion when it has none).
local function redirectLunge(
	root: BasePart,
	moveDir: Vector3,
	onComplete: (Vector3) -> (),
	onAbort: ((Vector3, BasePart?, number) -> ())?
)
	ctx.lungeToken += 1
	clearLunge(true)
	ctx.lockedTarget = nil
	local clock = os.clock()
	local newPick, newBody = TargetLock.selectTarget(root, moveDir, moveDir, clock)
	local newAim = if newPick then newPick.direction else moveDir
	local newRadius = if newPick then newPick.radius else 0
	ctx.lockedTarget = newBody
	ctx.lastEngageAt = if newBody then clock else -math.huge
	root.CFrame = CFrame.lookAt(root.Position, root.Position + newAim)
	if onAbort then
		onAbort(newAim, newBody, newRadius)
	else
		onComplete(newAim)
	end
end

-- Stops a tracked lunge on arrival or wall contact, turns toward the target if it is still in
-- workspace, and invokes `onComplete`.
local function finishLunge(root: BasePart, targetBody: BasePart?, finalDir: Vector3, onComplete: (Vector3) -> ())
	clearLunge(true)
	local finalAim = finalDir
	if targetBody and targetBody:IsDescendantOf(workspace) then
		finalAim = Melee.flat(targetBody.Position - root.Position) or finalDir
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + finalAim)
	onComplete(finalAim)
end

-- Updates a tracked lunge's aim toward `targetBody` for one frame and reports whether the lunge
-- has entered the target's sweet-spot (including one frame of brake lookahead).
local function trackLungeTarget(
	root: BasePart,
	targetBody: BasePart?,
	targetRadius: number,
	stopDist: number,
	speed: number,
	dt: number,
	currentAim: Vector3,
	move: Context.ActiveMove
): (Vector3, boolean)
	-- IsDescendantOf(workspace) rather than .Parent: server Destroy() leaves client child
	-- pointers intact (see docs/roblox-gotchas.md).
	if not targetBody or not targetBody:IsDescendantOf(workspace) then
		return currentAim, false
	end
	local toTarget = Vector3.new(targetBody.Position.X - root.Position.X, 0, targetBody.Position.Z - root.Position.Z)
	local dist = toTarget.Magnitude
	local nextAim = if dist > 1e-3 then toTarget / dist else currentAim
	local sweetSpot = targetRadius + stopDist
	local lookahead = speed * math.min(dt, LUNGE_LOOKAHEAD_MAX_DT) * LUNGE_LOOKAHEAD_FRACTION
	if dist <= sweetSpot + lookahead then
		return nextAim, true
	end
	move.velocity.LineDirection = nextAim
	move.direction = nextAim
	root.CFrame = CFrame.lookAt(root.Position, root.Position + nextAim)
	return nextAim, false
end

-- Tracks a horizontal `LinearVelocity` impulse toward `targetBody` (or along `aim` if untargeted)
-- on `RenderStepped`, braking and zeroing horizontal velocity the exact frame the player enters
-- sweet-spot range (`targetRadius + stopDist`) so attacks & skills never overshoot past the target.
-- When `allowMoveAbort` is true, steering beyond `LUNGE_ABORT_ANGLE` aborts the lunge cleanly
-- into the new direction instead of pulling the player back toward the old target.
function CombatMotion.startTrackedLunge(spec: LungeSpec): boolean
	local root = spec.root
	local targetBody = spec.targetBody
	local targetRadius = spec.targetRadius
	local aim = spec.aim
	local maxDist = spec.maxDist
	local stopDist = spec.stopDist
	local speed = spec.speed
	local onComplete = spec.onComplete
	local allowMoveAbort = spec.allowMoveAbort
	local onAbort = spec.onAbort

	local lungeDist = maxDist
	if targetBody and targetBody:IsDescendantOf(workspace) then
		local dist = Melee.distance(root.Position, targetBody.Position)
		lungeDist = Melee.lungeDistance(dist, targetRadius, stopDist, maxDist)
	end
	if lungeDist <= LUNGE_MIN_DISTANCE or speed <= 0 then
		onComplete(aim)
		return false
	end

	ctx.lungeToken += 1
	local myToken = ctx.lungeToken
	clearLunge()
	ctx.stepToken += 1
	clearStep(false)

	-- Bounded force with a wall-stop (startSafeVelocity); nil means already flush against a wall,
	-- so the action fires in place.
	local move = startSafeVelocity(root, aim, speed)
	if not move then
		onComplete(aim)
		return false
	end

	local startPos = root.Position
	local startedAt = os.clock()
	local maxDuration = (lungeDist / speed) + LUNGE_DURATION_SLACK
	local currentAim = aim

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		if ctx.lungeToken ~= myToken then
			conn:Disconnect()
			return
		end
		local currentRoot, currentHumanoid = body()
		if currentRoot ~= root or not currentHumanoid then
			clearLunge()
			return
		end

		-- Opposite-direction lunge abort: steering > LUNGE_ABORT_ANGLE away drops the lock and
		-- redirects cleanly into the player's new MoveDir instead of fighting their input.
		if allowMoveAbort then
			local moveDir = Melee.flat(currentHumanoid.MoveDirection)
			if CombatState.shouldAbortLunge(currentAim, moveDir, Config.LUNGE_ABORT_ANGLE) and moveDir then
				redirectLunge(root, moveDir, onComplete, onAbort)
				return
			end
		end

		local elapsed = os.clock() - startedAt
		local traveled = Melee.distance(startPos, root.Position)
		local reachedSweetSpot: boolean
		currentAim, reachedSweetSpot =
			trackLungeTarget(root, targetBody, targetRadius, stopDist, speed, dt, currentAim, move)

		if reachedSweetSpot or traveled >= lungeDist or elapsed >= maxDuration then
			finishLunge(root, targetBody, currentAim, onComplete)
		end
	end)

	move.conn = conn
	move.onWall = function()
		finishLunge(root, targetBody, currentAim, onComplete)
	end
	ctx.activeLunge = move
	return true
end

-- Returns true when `move` switched roots or hit a wall and should be cancelled by the caller
-- (unless `move.onWall` handled the wall contact directly). Also clamps upward floor rebound when
-- `clampGroundedY` is true.
local function checkActiveMoveWall(
	move: Context.ActiveMove,
	root: BasePart,
	safeDt: number,
	maxDist: number,
	clampGroundedY: boolean
): boolean
	if move.root ~= root then
		return true
	end
	local checkDist = math.clamp(move.speed * safeDt * WALL_GUARD_LEAD, WALL_GUARD_MIN_DISTANCE, maxDist)
	if hitsWallAhead(root, move.direction, checkDist) then
		if move.onWall then
			move.onWall()
			return false
		end
		return true
	end
	if clampGroundedY and root.AssemblyLinearVelocity.Y > GROUNDED_REBOUND_MAX_Y then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
	end
	return false
end

-- Per-frame wall-stop guard for active dashes/lunges + hard arena bounds safety clamp so
-- no physics spike can ever fling the player onto a structure or outside the room.
function CombatMotion.stepWallGuard(dt: number)
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end

	local safeDt = math.min(dt, WALL_GUARD_MAX_DT)
	local grounded = humanoid:GetState() == Enum.HumanoidStateType.Running
	-- Each move is re-read after the previous check: a lunge's `onWall` finishes it and may start
	-- the swing (and its step) inside the check above.
	local activeDash = ctx.activeDash
	if activeDash and checkActiveMoveWall(activeDash, root, safeDt, WALL_GUARD_MAX_DISTANCE, grounded) then
		ctx.dashToken += 1
		clearDash(true)
	end
	local activeLunge = ctx.activeLunge
	if activeLunge and checkActiveMoveWall(activeLunge, root, safeDt, WALL_GUARD_MAX_DISTANCE, grounded) then
		ctx.lungeToken += 1
		clearLunge(true)
	end
	local activeStep = ctx.activeStep
	if activeStep and checkActiveMoveWall(activeStep, root, safeDt, STEP_WALL_GUARD_MAX_DISTANCE, false) then
		ctx.stepToken += 1
		clearStep(true)
	end

	-- Arena/Hub bounds safety net: if a physics glitch ever pushes the character past the room
	-- perimeter or above/below the floor shell, pull them cleanly back inside.
	local world = workspace:FindFirstChild("World")
	local inHub = world ~= nil and world:GetAttribute(Attr.World.ServerMode) == "hub"
	local activeSize = if inHub then Config.HUB_ROOM_SIZE else Config.ROOM_SIZE
	local halfX = activeSize.X / 2 - 1.5
	local halfZ = activeSize.Y / 2 - 1.5
	local pos = root.Position
	if math.abs(pos.X) > halfX or math.abs(pos.Z) > halfZ or pos.Y > 33 or pos.Y < -4 then
		local clamped = Arena.clamp(pos, activeSize, 3.5)
		local safe = if inHub
			then clamped
			else Arena.avoidObstacles(
				clamped,
				2.8,
				Config.getArenaObstacles(world and world:GetAttribute(Attr.World.ArenaModel))
			)
		local safeY = math.clamp(pos.Y, 3.5, 22)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(safe.X, safeY, safe.Z) * root.CFrame.Rotation
	end
end

return CombatMotion
