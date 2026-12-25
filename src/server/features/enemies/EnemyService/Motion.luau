--!strict
--[[
	How an enemy moves each Heartbeat: the per-state steppers (hitstun recoil, the Paso Fantasma
	dashes, leaps, charges, the beam and sweep aim, the gravity well), tactical steering from the
	`Tactics` rules, crowd separation, and prowling when there is nobody to chase. This is the hot
	path — one call per living enemy per frame — so everything it reads repeatedly is a local, not
	a field of the shared context. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local Facing = require(Shared.features.enemies.Facing)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Tactics = require(Shared.features.enemies.Tactics)
local Axe = require(script.Parent.Axe)
local Common = require(script.Parent.Common)
local Grab = require(script.Parent.Grab)
local Hazards = require(script.Parent.Hazards)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type StepContext = Types.StepContext
type TurnMode = "travel" | "aim" | "windup"

local Motion = {}

local BEAM_ORIGIN_HEIGHT = Config.ENEMY_BEAM_ORIGIN_HEIGHT
local BLOCKED_STUN_FACTOR = Config.ENEMY_BLOCKED_STUN_FACTOR
local RUSH_BLOCKED_KNOCKBACK_SHARE = Config.ENEMY_RUSH_BLOCKED_KNOCKBACK_SHARE
local DASH_HIT_HEIGHT = Config.BOSS_DASH_HIT_HEIGHT
local SWEEP_BEAM_RADIUS = Config.BOSS_SWEEP_BEAM_RADIUS
local SWEEP_REHIT_SECONDS = Config.BOSS_SWEEP_REHIT_SECONDS
local GRAVITY_PULL_INTERVAL = Config.BOSS_GRAVITY_PULL_INTERVAL
local GRAVITY_PULL_DEADZONE = Config.BOSS_GRAVITY_PULL_DEADZONE
local GRAVITY_PULL_SPEED = Config.BOSS_GRAVITY_PULL_SPEED
local GRAVITY_PULL_SECONDS = Config.BOSS_GRAVITY_PULL_SECONDS
local AXE_RETRIEVE_EMPTY_RECOVER = Config.AXE_RETRIEVE_EMPTY_RECOVER
local AXE_RETRIEVE_PICKUP_RECOVER = Config.AXE_RETRIEVE_PICKUP_RECOVER
local WALL_FLIP_MIN_SECONDS = Config.AI_WALL_FLIP_MIN_SECONDS
local WALL_FLIP_SPREAD_SECONDS = Config.AI_WALL_FLIP_SPREAD_SECONDS
local RANGED_PREAIM_SECONDS = Config.AI_RANGED_PREAIM_SECONDS
local RANGED_PREAIM_SPEED_FACTOR = Config.AI_RANGED_PREAIM_SPEED_FACTOR
local RANGED_FIRE_REACH = Brain.FIRE_REACH
local TURN_RATE = Config.ENEMY_TURN_RATE
local MAX_TURN_RAD = math.rad(Config.ENEMY_MAX_TURN_DEG)
local AIM_TURN_RATE = Config.ENEMY_AIM_TURN_RATE
local AIM_MAX_TURN_RAD = math.rad(Config.ENEMY_AIM_MAX_TURN_DEG)
local WINDUP_TURN_RATE = Config.ENEMY_WINDUP_TURN_RATE
local WINDUP_MAX_TURN_RAD = math.rad(Config.ENEMY_WINDUP_MAX_TURN_DEG)
-- Planar speed thresholds for facing direction of travel while walking/flanking/pushed.
local TRAVEL_FACING_MIN_SPEED = 1.2
local TRAVEL_FACING_PUSH_SPEED = 3.5

-- Prowling with no target: each heading lasts the wander interval scaled by a random factor
-- in [MIN, MIN + SPREAD), and bouncing off a wall turns inward with this much sideways jitter.
local WANDER_INTERVAL_MIN_SCALE = 0.7
local WANDER_INTERVAL_SPREAD = 0.6
local WALL_STEER_JITTER = 0.6
-- Paso Fantasma: the last dash turns to face the player this far through, and the finisher
-- windup closes on its lock point at this rate (per second, as a lerp factor).
local PHANTOM_FACE_TARGET_AT = 0.65
local PHANTOM_LOCK_RATE = 24
-- A player run over by a grabber charge flies mostly along the charge, bent away from its centre.
local RUSH_FLING_ALONG = 0.7
local RUSH_FLING_AWAY = 0.3
-- Steering weights and bands handed to the `Tactics` rules, per move and kind.
local SURGE_SPIRAL_WEIGHT = 0.58
local FLANK_ORBIT_WEIGHT = 0.55
local GRABBER_PINCER_WEIGHT = 0.5
local RANGED_APPROACH_BAND = 3.5
local RANGED_APPROACH_WEIGHT = 0.35
local CONTACT_PINCER_WEIGHT = 0.6
local RANGED_HOLD_BAND = 4
local RANGED_HOLD_WEIGHT = 0.48
local DEFAULT_KEEP_AWAY = 28
-- A melee enemy in recovery backsteps when closer than this share of the flank radius.
local RECOVER_BACKSTEP_RANGE = 0.75
-- How far sideways the diagonal backstep bends, toward the enemy's own orbit side.
local BACKSTEP_SIDE_BEND = 0.45

local NO_TARGET_CANCEL_PHASES: { [string]: boolean } = {
	windup = true,
	spin = true,
	phantomStep = true,
	slamWindup = true,
	axeThrowWindup = true,
	beamCharge = true,
	evade = true,
	lunge = true,
	rushWindup = true,
	rush = true,
	fuse = true,
	areaWindup = true,
	contactWindup = true,
	contactActive = true,
	bossConeWindup = true,
	bossLeapWindup = true,
	bossLeap = true,
	bossNovaWindup = true,
	myDashWindup = true,
	myDash = true,
	myBladesWindup = true,
	mySweepWindup = true,
	mySweep = true,
	gonRainWindup = true,
	gonGravityWindup = true,
	gonGravity = true,
	gonRingsWindup = true,
	preacherChannel = true,
	gargoyleDiveWindup = true,
	gargoyleDive = true,
	jailerChainWindup = true,
	inquisitorVanish = true,
	inquisitorBlink = true,
	frostBreathWindup = true,
	frostBreathActive = true,
	iceWallWindup = true,
	frostNovaWindup = true,
	spectralStep = true,
	necroSummonWindup = true,
	boneLinkChannel = true,
	sporeCloudWindup = true,
	miasmaSprayWindup = true,
	miasmaSprayActive = true,
	preacherFlashWindup = true,
	colossusStompWindup = true,
	dualCrossWindup = true,
}

local CLEAR_NO_TARGET_OPTS: Types.ClearActionOpts =
	{ clearRush = true, clearPhantom = true, clearBoss = true, clearTelegraph = true }

local clampEnemyPos = Common.clampEnemyPos
local enemyBaseY = Common.enemyBaseY
local placeAndTrack = Common.placeAndTrack
local moveEnemy = Common.moveEnemy
local flatDirTo = Common.flatDirTo
local flatDirOrFacing = Common.flatDirOrFacing
local DEFAULT_FLAT_DIR = Common.DEFAULT_FLAT_DIR
local activePhaseSpec = Common.activePhaseSpec
local applyContactDamage = Hazards.applyContactDamage
local turnToward = Facing.turnToward

-- The shared board, named so it does not shadow the `ctx: StepContext` every stepper takes.
local board: Types.Context = nil :: any
local grid: typeof(board.grid) = nil :: any
local separationScratch: { Enemy } = {}
local neighborPosScratch: { Vector3 } = {}

function Motion.init(context: Types.Context)
	board = context
	grid = context.grid
end

-- Strong anti-clumping repulsion via the spatial grid in O(local) rather than O(N^2).
-- Ranged units push farther apart from each other (`AI_RANGED_SPACING`) to form crossfire angles.
local function separationPush(enemy: Enemy, position: Vector3): Vector3
	local isArtilleryOrRanged = enemy.kind == "ranged"
		or enemy.kind == "area"
		or enemy.kind == "preacher"
		or enemy.kind == "gargoyle"
		or enemy.kind == "necromancer"
		or enemy.kind == "frostKnight"
	local spacing = if isArtilleryOrRanged then Config.AI_RANGED_SPACING else Config.ENEMY_SPACING
	local neighbors = grid:queryRadius(position.X, position.Z, spacing, separationScratch)
	table.clear(neighborPosScratch)
	for _, other in ipairs(neighbors) do
		if other ~= enemy and not other.dead then
			local otherFar = other.kind == "ranged"
				or other.kind == "area"
				or other.kind == "preacher"
				or other.kind == "gargoyle"
				or other.kind == "necromancer"
				or other.kind == "frostKnight"
			if
				not isArtilleryOrRanged
				or otherFar
				or (position - other.body.Position).Magnitude < Config.ENEMY_SPACING
			then
				table.insert(neighborPosScratch, other.body.Position)
			end
		end
	end
	return Tactics.antiClumpPush(position, neighborPosScratch, spacing, enemy.orbitSign, Config.AI_SEPARATION_WEIGHT)
end

local function diagonalBackstep(towardUnit: Vector3, orbitSign: number): Vector3
	local back = -towardUnit
	local side = Vector3.new(-back.Z * orbitSign, 0, back.X * orbitSign) * BACKSTEP_SIDE_BEND
	return (back + side).Unit
end

-- Eased, speed-capped yaw toward `desiredDir` (Facing.turnToward): an uncapped blend spun a
-- Cazador round in a frame or two to shoot. `mode` picks the walking, aiming or windup rates.
local function blendFlatFacing(body: BasePart, desiredDir: Vector3, dt: number, mode: TurnMode): Vector3
	local look = body.CFrame.LookVector
	local current = if Vector3.new(look.X, 0, look.Z).Magnitude > 1e-3 then look else DEFAULT_FLAT_DIR
	if mode == "windup" then
		return turnToward(current, desiredDir, dt, WINDUP_TURN_RATE, WINDUP_MAX_TURN_RAD)
	elseif mode == "aim" then
		return turnToward(current, desiredDir, dt, AIM_TURN_RATE, AIM_MAX_TURN_RAD)
	end
	return turnToward(current, desiredDir, dt, TURN_RATE, MAX_TURN_RAD)
end

function Motion.stepNoTarget(enemy: Enemy, grabbedPositions: { Vector3 }, dt: number, t: number)
	-- Cancel any in-progress windup/spin/beamCharge/evade/lunge/fuse/burst so an ignored
	-- enemy cannot fire a buffered attack or hover mid-air when all players are grabbed.
	enemy.burstLeft = 0
	if NO_TARGET_CANCEL_PHASES[enemy.state.phase] or enemy.petrifiedUntil > 0 then
		enemy.diveOrigin = nil
		enemy.diveTarget = nil
		if enemy.petrifiedUntil > 0 then
			enemy.petrifiedUntil = 0
			enemy.model:SetAttribute(Attr.Enemy.Petrified, false)
		end
		Common.resetBrainPreservingPhase(enemy, t)
		Common.clearActionState(enemy, CLEAR_NO_TARGET_OPTS)
		Common.syncPhase(enemy, t)
	end

	local position = enemy.body.Position
	local baseY = enemyBaseY(enemy)
	if math.abs(position.Y - baseY) > 0.05 then
		position = Vector3.new(position.X, baseY, position.Z)
	end

	-- Keep prowling around the room while steering clear of grabbed players instead of
	-- freezing like statues when playing solo (or when every teammate is grabbed).
	if t >= enemy.wanderUntil then
		enemy.wanderHeading = Common.randomHeading()
		enemy.wanderUntil = t
			+ Config.ENEMY_WANDER_INTERVAL * (WANDER_INTERVAL_MIN_SCALE + math.random() * WANDER_INTERVAL_SPREAD)
	end
	local roamDir =
		Brain.wanderDirection(position, enemy.wanderHeading, grabbedPositions, Config.ENEMY_GRAB_AVOID_RADIUS)
	local push = separationPush(enemy, position)
	local baseSpeed = activePhaseSpec(enemy).speed
	local roamSpeed = baseSpeed * Config.ENEMY_WANDER_SPEED_FACTOR
	local candidate = position + (roamDir * roamSpeed + push * baseSpeed) * dt
	local moved = clampEnemyPos(candidate, enemy.radius)
	if moved.X ~= candidate.X or moved.Z ~= candidate.Z then
		-- Hit a room wall while roaming: steer smoothly back toward the room interior.
		local inward = Vector3.new(-position.X, 0, -position.Z)
		if inward.Magnitude > 1e-3 then
			local tangent = Vector3.new(-inward.Z, 0, inward.X).Unit
			enemy.wanderHeading = (inward.Unit + tangent * (math.random() * 2 - 1) * WALL_STEER_JITTER).Unit
		else
			enemy.wanderHeading = Common.randomHeading()
		end
		enemy.wanderUntil = t + Config.ENEMY_WANDER_INTERVAL
	end
	placeAndTrack(enemy, moved, Vector3.new(moved.X + roamDir.X, moved.Y, moved.Z + roamDir.Z))
end

local function stepHitstun(ctx: StepContext)
	-- Hitstun: enemy is reeling from player hits, cannot attack or chase, only slides briefly on
	-- damped micro-knockback with heavily reduced separation so combos stay rock-solid.
	local enemy = ctx.enemy
	local baseY = enemyBaseY(enemy)
	local standPos = Vector3.new(ctx.position.X, baseY, ctx.position.Z)
	local recoil = Vector3.zero
	if enemy.knockbackDir and ctx.t < enemy.knockbackEndsAt then
		local dur = math.max(Config.ENEMY_KNOCKBACK_DURATION, 0.04)
		local remain = math.clamp((enemy.knockbackEndsAt - ctx.t) / dur, 0, 1)
		recoil = enemy.knockbackDir * (enemy.knockbackSpeed * remain)
	end
	local push = separationPush(enemy, standPos) * Config.ENEMY_HITSTUN_SEPARATION_SCALE
	local candidate = standPos + (recoil + push * ctx.phaseSpec.speed) * ctx.dt
	local moved = clampEnemyPos(candidate, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
end

local function stepPhantomStep(ctx: StepContext)
	local enemy = ctx.enemy
	local origin = enemy.phantomOrigin :: Vector3
	local dest = enemy.phantomTarget :: Vector3
	local dur = math.max(enemy.phantomDuration, 0.04)
	local u = math.clamp((ctx.t - enemy.phantomStartedAt) / dur, 0, 1)
	local ease = 1 - (1 - u) * (1 - u)
	local baseY = enemy.spec.size.Y / 2
	local rawDash = Vector3.new(origin.X + (dest.X - origin.X) * ease, baseY, origin.Z + (dest.Z - origin.Z) * ease)
	local dashPos = clampEnemyPos(rawDash, enemy.radius)
	local phantomAtk = ctx.attack or ctx.phaseSpec.attacksById.phantomStep
	local totalSteps = math.max((phantomAtk and phantomAtk.steps) or 3, 3)
	local travel = Vector3.new(dest.X - origin.X, 0, dest.Z - origin.Z)
	local lookTarget: Vector3
	if enemy.phantomStepIndex >= totalSteps and u >= PHANTOM_FACE_TARGET_AT then
		lookTarget = Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z)
	elseif travel.Magnitude > 1e-3 then
		lookTarget = dashPos + travel.Unit
	else
		lookTarget = Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z)
	end
	placeAndTrack(enemy, dashPos, lookTarget)
end

local function stepPhantomFinisherLock(ctx: StepContext)
	-- Shadow-step lock during the Paso Fantasma finisher windup: if the player tries to sprint,
	-- jump, or Dash out of range, the hyper-speed swordsman sticks right on them.
	local enemy = ctx.enemy
	local position = ctx.position
	local baseY = enemy.spec.size.Y / 2
	local desiredXZ = Common.phantomFinisherPos(enemy, position, ctx.target.root)
	local alpha = math.clamp(ctx.dt * PHANTOM_LOCK_RATE, 0, 1)
	local lockPos = clampEnemyPos(
		Vector3.new(
			position.X + (desiredXZ.X - position.X) * alpha,
			baseY,
			position.Z + (desiredXZ.Z - position.Z) * alpha
		),
		enemy.radius
	)
	placeAndTrack(enemy, lockPos, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
end

local function stepParabolicArc(
	enemy: Enemy,
	origin: Vector3,
	dest: Vector3,
	startedAt: number,
	duration: number,
	arcHeight: number,
	lookTarget: Vector3,
	motion: "linear" | "easeOutClamped",
	t: number
)
	local u = math.clamp((t - startedAt) / duration, 0, 1)
	local h = if motion == "easeOutClamped" then 1 - (1 - u) * (1 - u) else u
	local baseY = enemy.spec.size.Y / 2
	local rawPos = Vector3.new(
		origin.X + (dest.X - origin.X) * h,
		baseY + 4 * arcHeight * u * (1 - u),
		origin.Z + (dest.Z - origin.Z) * h
	)
	local leapPos = if motion == "easeOutClamped" then clampEnemyPos(rawPos, enemy.radius) else rawPos
	placeAndTrack(enemy, leapPos, Vector3.new(lookTarget.X, leapPos.Y, lookTarget.Z))
end

local function stepBeamCharge(ctx: StepContext)
	-- Track the player until the final `beamLockTime` lock window so players can sidestep,
	-- jump over, or dash out of the locked red rail-beam line.
	local enemy = ctx.enemy
	local position = ctx.position
	local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
	local toward = Vector3.new(ctx.target.root.Position.X - position.X, 0, ctx.target.root.Position.Z - position.Z)
	local lockWindow = (atk and atk.params.lockTime) or 0.4
	if not enemy.beamLocked then
		if ctx.state.endsAt - ctx.t <= lockWindow then
			enemy.beamLocked = true
			enemy.model:SetAttribute(Attr.Enemy.BeamLocked, true)
		elseif toward.Magnitude > 1e-3 then
			enemy.beamDirection = toward.Unit
			enemy.model:SetAttribute(Attr.Enemy.BeamDir, enemy.beamDirection)
		end
	end
	local aimDir = enemy.beamDirection or flatDirTo(position, ctx.target.root.Position)
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(position.X, baseY, position.Z)
	-- Swing into the brace at the aim rate rather than snapping onto `aimDir` on the first frame.
	local heading = blendFlatFacing(enemy.body, aimDir, ctx.dt, "aim")
	moveEnemy(enemy, CFrame.lookAt(standPos, standPos + heading))
end

local function stepMyDash(ctx: StepContext)
	-- Boss My / OhMyGon high-speed photonic dash slash: parriable at crossing!
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.myDash
	local dashDir = enemy.myDashDir or flatDirTo(ctx.position, ctx.target.root.Position)
	local dashSpeed = (atk and atk.speed) or 82
	local moved = clampEnemyPos(ctx.position + dashDir * dashSpeed * ctx.dt, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + dashDir.X, moved.Y, moved.Z + dashDir.Z))
	local hitSet = enemy.myDashHit or {}
	enemy.myDashHit = hitSet
	local hitRadius = (atk and atk.radius) or 5.4
	local dashDamage = (atk and atk.damage) or 20
	for _, candidate in ipairs(ctx.list) do
		if
			not hitSet[candidate.player]
			and Hitbox.inEllipsoid(moved, candidate.root.Position, hitRadius, DASH_HIT_HEIGHT)
		then
			hitSet[candidate.player] = true
			local _, outcome = board.hurt(
				candidate.player,
				dashDamage,
				{ canBlock = true, canParry = true, heavy = true, origin = moved }
			)
			if outcome == "parry" then
				Common.stunParried(enemy, candidate.player)
				return
			end
		end
	end
end

local function stepMySweep(ctx: StepContext)
	-- Boss My / OhMyGon continuous sweeping photonic laser across `mySweepArc` (140 deg).
	local enemy = ctx.enemy
	local position = ctx.position
	local t = ctx.t
	local atk = ctx.attack or ctx.phaseSpec.attacksById.mySweep
	local baseDir = enemy.mySweepBaseDir or flatDirTo(position, ctx.target.root.Position)
	local dur = math.max(enemy.mySweepDuration, 0.2)
	local u = math.clamp((t - enemy.mySweepStartedAt) / dur, 0, 1)
	local halfArc = math.rad(((atk and atk.arc) or 140) * 0.5)
	local theta = (-halfArc + u * halfArc * 2) * enemy.mySweepSign
	local c, s = math.cos(theta), math.sin(theta)
	local curDir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c).Unit
	enemy.model:SetAttribute(Attr.Enemy.SweepDir, curDir)
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(position.X, baseY, position.Z)
	moveEnemy(enemy, CFrame.lookAt(standPos, standPos + curDir))
	local beamOrigin = Vector3.new(standPos.X, BEAM_ORIGIN_HEIGHT, standPos.Z)
	local range = (atk and atk.radius) or 42
	local height = (atk and atk.height) or 3.5
	local dmg = (atk and atk.damage) or 18
	for _, candidate in ipairs(ctx.list) do
		local nextAt = enemy.mySweepHitAt[candidate.player] or 0
		if
			t >= nextAt
			and Hitbox.inBeam(beamOrigin, curDir, range, candidate.root.Position, SWEEP_BEAM_RADIUS, height)
		then
			enemy.mySweepHitAt[candidate.player] = t + SWEEP_REHIT_SECONDS
			board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, heavy = true, origin = beamOrigin })
		end
	end
end

local function stepGonGravity(ctx: StepContext)
	-- Active Gravity Well gently pulls free players inward toward the core before detonation.
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
	local gPos = enemy.gonGravityPos :: Vector3
	local pullR = (atk and atk.params.pullRadius) or 24
	if ctx.t >= enemy.gonGravityNextPullAt then
		enemy.gonGravityNextPullAt = ctx.t + GRAVITY_PULL_INTERVAL
		for _, candidate in ipairs(ctx.list) do
			local toCenter = Vector3.new(gPos.X - candidate.root.Position.X, 0, gPos.Z - candidate.root.Position.Z)
			local dist = toCenter.Magnitude
			if dist > GRAVITY_PULL_DEADZONE and dist <= pullR then
				Remotes.Knockback:FireClient(
					candidate.player,
					toCenter.Unit,
					GRAVITY_PULL_SPEED,
					0,
					GRAVITY_PULL_SECONDS
				)
			end
		end
	end
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(ctx.position.X, baseY, ctx.position.Z)
	local look = Vector3.new(gPos.X, baseY, gPos.Z)
	if (look - standPos).Magnitude > 1e-3 then
		moveEnemy(enemy, CFrame.lookAt(standPos, look))
	end
end

local function stepRush(ctx: StepContext)
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.rush
	local params: { [string]: any } = if atk then atk.params else {}
	local rushDir = enemy.rushDirection or flatDirTo(ctx.position, ctx.target.root.Position)
	local rushSpeed = (atk and atk.speed) or (ctx.phaseSpec.speed * 4)
	local candidatePos = ctx.position + rushDir * rushSpeed * ctx.dt
	local moved = clampEnemyPos(candidatePos, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + rushDir.X, moved.Y, moved.Z + rushDir.Z))
	-- Checked after this frame's step, so a 58 stud/s charge cannot tunnel past a player.
	local hitAlready = enemy.rushHit or {}
	enemy.rushHit = hitAlready
	local hitRadius = (atk and atk.radius) or 5.2
	local hitHeight = (atk and atk.height) or 5
	local rushDamage = (atk and atk.damage) or 12
	local kbSpeed = params.knockbackSpeed or 55
	local kbUp = params.knockbackUp or 28
	local kbSeconds = params.knockbackSeconds or 0.32
	local stunDur = (atk and atk.stunDuration) or 1.3
	for _, candidate in ipairs(ctx.list) do
		if
			not hitAlready[candidate.player]
			and Hitbox.inEllipsoid(moved, candidate.root.Position, hitRadius, hitHeight)
		then
			hitAlready[candidate.player] = true
			local landed, outcome = board.hurt(
				candidate.player,
				rushDamage,
				{ canBlock = true, canParry = false, heavy = true, origin = ctx.position }
			)
			if landed then
				-- Flung along the charge, bent away from the grabber's centre line so a
				-- player clipped on the side flies off to that side.
				local away = Vector3.new(candidate.root.Position.X - moved.X, 0, candidate.root.Position.Z - moved.Z)
				local fling = if away.Magnitude > 1e-3
					then (rushDir * RUSH_FLING_ALONG + away.Unit * RUSH_FLING_AWAY)
					else rushDir
				local flingDir = if fling.Magnitude > 1e-3 then fling.Unit else rushDir
				local share = if outcome == "block" then RUSH_BLOCKED_KNOCKBACK_SHARE else 1
				Remotes.Knockback:FireClient(candidate.player, flingDir, kbSpeed * share, kbUp * share, kbSeconds)
				local stunPlayer = board.stunPlayer
				if stunPlayer then
					stunPlayer(candidate.player, stunDur * (if outcome == "block" then BLOCKED_STUN_FACTOR else 1))
				end
				Remotes.CombatSfx:FireAllClients("enemyRushImpact", candidate.root.Position)
			end
		end
	end
	-- A wall ends the charge early, straight into recovery: it must not grind along the wall
	-- for the rest of the rush.
	if moved.X ~= candidatePos.X or moved.Z ~= candidatePos.Z then
		enemy.state = Brain.endRush(enemy.state, (atk and atk.recover) or ctx.phaseSpec.recover or 1.1, ctx.t)
		enemy.rushDirection = nil
		enemy.rushHit = nil
		Common.setTelegraph(enemy, false)
		enemy.model:SetAttribute(Attr.Enemy.AlertIcon, false)
		Common.syncPhase(enemy, ctx.t)
	end
end

local function stepLunge(ctx: StepContext)
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.grab
	local chargeDir = enemy.lungeDirection or flatDirTo(ctx.position, ctx.target.root.Position)
	local lungeSpeed = (atk and atk.speed) or (ctx.phaseSpec.speed * 3.5)
	local moved = clampEnemyPos(ctx.position + chargeDir * lungeSpeed * ctx.dt, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + chargeDir.X, moved.Y, moved.Z + chargeDir.Z))
	-- Check again after advancing this frame's lunge step so high-speed dashes never tunnel past.
	Grab.tryGrabCatch(enemy, moved, ctx.list, ctx.t)
end

local function stepAxeRetrieve(ctx: StepContext)
	-- Unarmed axe enemy sprints straight to its dropped battle-axe on the floor and picks it up.
	-- If an arena pillar blocks the straight line, steer tangentially around it; if still unable
	-- to reach after 6 s, recall the axe cleanly so the enemy never soft-locks.
	local enemy = ctx.enemy
	local axeAtk = ctx.phaseSpec.attacksById.axeThrow
	local axeCooldown = (axeAtk and axeAtk.cooldown) or 6.5
	local axePos = enemy.droppedAxePos
	if not axePos then
		enemy.axeRetrieveStartedAt = nil
		enemy.model:SetAttribute(Attr.Enemy.AxeThrown, false)
		enemy.state = Brain.finishAxeRetrieve(enemy.state, AXE_RETRIEVE_EMPTY_RECOVER, axeCooldown, ctx.t)
		Common.syncPhase(enemy, ctx.t)
		return
	end
	if not enemy.axeRetrieveStartedAt then
		enemy.axeRetrieveStartedAt = ctx.t
	end
	local toAxe = Vector3.new(axePos.X - ctx.position.X, 0, axePos.Z - ctx.position.Z)
	local pickupRadius = (axeAtk and axeAtk.params.pickupRadius) or 4.2
	local timedOut = (ctx.t - (enemy.axeRetrieveStartedAt or ctx.t)) >= 6.0
	if toAxe.Magnitude <= pickupRadius or timedOut then
		Axe.clearDroppedAxe(enemy)
		enemy.axeRetrieveStartedAt = nil
		enemy.model:SetAttribute(Attr.Enemy.AxeThrown, false)
		enemy.state = Brain.finishAxeRetrieve(enemy.state, AXE_RETRIEVE_PICKUP_RECOVER, axeCooldown, ctx.t)
		Common.syncPhase(enemy, ctx.t)
		Remotes.CombatSfx:FireAllClients("enemyAxePickup", ctx.position)
		return
	end
	local retrieveSpeed = ctx.phaseSpec.speed * ((axeAtk and axeAtk.params.retrieveSpeedFactor) or 1.28)
	local stepDist = retrieveSpeed * ctx.dt
	local dir = toAxe.Unit
	local moved = clampEnemyPos(ctx.position + dir * stepDist, enemy.radius)
	local progress = Vector3.new(moved.X - ctx.position.X, 0, moved.Z - ctx.position.Z):Dot(dir)
	if progress < stepDist * 0.35 then
		local side = Vector3.new(-dir.Z * enemy.orbitSign, 0, dir.X * enemy.orbitSign)
		local altMove = clampEnemyPos(ctx.position + (side * 0.85 + dir * 0.35).Unit * stepDist, enemy.radius)
		if Vector3.new(altMove.X - ctx.position.X, 0, altMove.Z - ctx.position.Z).Magnitude > 0.05 then
			moved = altMove
		else
			enemy.orbitSign = -enemy.orbitSign
		end
	end
	placeAndTrack(enemy, moved, Vector3.new(axePos.X, moved.Y, axePos.Z))
end

-- `move == "toward"`: each kind closes in its own way.
local function approachDirection(ctx: StepContext, toward: Vector3): (Vector3?, number)
	local enemy = ctx.enemy
	local position = ctx.position
	local targetPos = ctx.target.root.Position
	if enemy.kind == "melee" then
		-- Active attackers curve in along their assigned sector for pincer pressure.
		return Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, Config.AI_ATTACKER_PINCER_WEIGHT), 1
	elseif enemy.kind == "exploder" then
		local intercept = Tactics.interceptPoint(
			position,
			targetPos,
			ctx.target.root.AssemblyLinearVelocity,
			Config.AI_EXPLODER_LEAD_SECONDS
		)
		return Tactics.pincerApproach(position, intercept, ctx.sectorAngle, Config.AI_EXPLODER_CURVE_WEIGHT), 1
	elseif enemy.kind == "grabber" then
		local ambush = Tactics.grabberApproach(
			position,
			targetPos,
			ctx.target.root.CFrame.LookVector,
			enemy.orbitSign,
			Config.AI_GRABBER_FLANK_WEIGHT
		)
		local pincer = Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, GRABBER_PINCER_WEIGHT)
		local blend = Vector3.new(ambush.X + pincer.X, 0, ambush.Z + pincer.Z)
		return if blend.Magnitude > 1e-3 then blend.Unit else ambush, 1
	elseif enemy.kind == "ranged" or enemy.kind == "area" or enemy.kind == "preacher" or enemy.kind == "gargoyle" then
		return Tactics.steerToSector(
			position,
			targetPos,
			ctx.sectorAngle,
			(enemy.spec.locomotion.keepAway or DEFAULT_KEEP_AWAY) + enemy.radiusBias,
			RANGED_APPROACH_BAND,
			enemy.orbitSign,
			RANGED_APPROACH_WEIGHT
		),
			1
	elseif enemy.kind == "contact" or enemy.kind == "hound" or enemy.kind == "inquisitor" then
		return Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, CONTACT_PINCER_WEIGHT), 1
	elseif toward.Magnitude > 1e-3 then
		return toward.Unit, 1
	end
	return nil, 1
end

local function resolveSteeringDirection(ctx: StepContext): (Vector3, number)
	local enemy = ctx.enemy
	local position = ctx.position
	local targetPos = ctx.target.root.Position
	local move = ctx.intent.move
	local toward = Vector3.new(targetPos.X - position.X, 0, targetPos.Z - position.Z)

	if move == "spin" then
		-- Dual-blade spin slowly tracks the player while whirling so players must Dash or Parry.
		local spinAtk = ctx.phaseSpec.attacksById.spin
		local dir = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zero
		return dir, (spinAtk and spinAtk.params.moveFactor) or 0.65
	elseif move == "contactSurge" then
		-- Voltaico electrified surge: high-tempo spiral pursuit sweeping into contact radius.
		local surgeAtk = ctx.phaseSpec.attacksById.contactSurge
		return Tactics.spiralApproach(position, targetPos, enemy.orbitSign, SURGE_SPIRAL_WEIGHT),
			(surgeAtk and surgeAtk.params.speedFactor) or 1.18
	elseif move == "flank" then
		-- Melee units without an attack token peel off to their own angular sector around the
		-- player so waiting enemies surround from every side instead of clumping together.
		return Tactics.steerToSector(
			position,
			targetPos,
			ctx.sectorAngle,
			Config.AI_FLANK_RADIUS + enemy.radiusBias,
			Config.AI_FLANK_BAND,
			enemy.orbitSign,
			FLANK_ORBIT_WEIGHT
		),
			Config.AI_FLANK_SPEED_FACTOR
	elseif move == "toward" then
		local dir, scale = approachDirection(ctx, toward)
		if dir then
			return dir, scale
		end
	elseif move == "away" and toward.Magnitude > 1e-3 then
		-- Retreat diagonally toward own angular sector so backing ranged enemies split apart.
		return diagonalBackstep(toward.Unit, enemy.orbitSign), 1
	elseif move == "hold" then
		if
			enemy.kind == "melee"
			and enemy.state.phase == "recover"
			and ctx.distance < Config.AI_FLANK_RADIUS * RECOVER_BACKSTEP_RANGE
			and toward.Magnitude > 1e-3
		then
			-- Diagonal tactical backstep after striking to open room for a flanker rotating in.
			return diagonalBackstep(toward.Unit, enemy.orbitSign), Config.AI_RECOVER_BACKSTEP_FACTOR
		elseif
			enemy.kind == "ranged"
			or (
				(enemy.kind == "area" or enemy.kind == "preacher" or enemy.kind == "gargoyle")
				and enemy.state.phase == "chase"
			)
		then
			-- Ranged and artillery units spread across opposite firing sectors around the player.
			return Tactics.steerToSector(
				position,
				targetPos,
				ctx.sectorAngle,
				(enemy.spec.locomotion.keepAway or DEFAULT_KEEP_AWAY) + enemy.radiusBias,
				RANGED_HOLD_BAND,
				enemy.orbitSign,
				RANGED_HOLD_WEIGHT
			),
				Config.AI_RANGED_STRAFE_FACTOR
		end
	end

	return Vector3.zero, 1
end

-- A move that takes over the whole step (a dash, a leap, a charge, an aim): steps it and returns
-- true, or returns false for ordinary steering.
local function stepSpecialMove(ctx: StepContext): boolean
	local enemy = ctx.enemy
	local intent = ctx.intent
	local state = enemy.state
	if intent.move == "phantomStep" and enemy.phantomOrigin and enemy.phantomTarget then
		stepPhantomStep(ctx)
	elseif state.stage == "finisherWindup" and state.activeAttackId == "phantomStep" then
		stepPhantomFinisherLock(ctx)
	elseif intent.move == "bossLeap" and enemy.bossLeapOrigin and enemy.bossLeapTarget then
		-- Parabolic meteor leap arc across the arena straight onto the locked red target circle.
		local leapAtk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		stepParabolicArc(
			enemy,
			enemy.bossLeapOrigin,
			enemy.bossLeapTarget,
			enemy.bossLeapStartedAt,
			math.max(enemy.bossLeapDuration, 0.1),
			(leapAtk and leapAtk.params.arcHeight) or 16,
			enemy.bossLeapTarget,
			"linear",
			ctx.t
		)
	elseif intent.move == "evade" and enemy.evadeOrigin and enemy.evadeTarget then
		-- Parabolic backstep leap: fast horizontal ease-out + real aerial jump arc, facing the player.
		local evadeAtk = ctx.attack or ctx.phaseSpec.attacksById.evade
		stepParabolicArc(
			enemy,
			enemy.evadeOrigin,
			enemy.evadeTarget,
			enemy.evadeStartedAt,
			math.max(enemy.evadeDuration, 0.05),
			(evadeAtk and evadeAtk.params.arcHeight) or 5.5,
			ctx.target.root.Position,
			"easeOutClamped",
			ctx.t
		)
	elseif state.phase == "beamCharge" then
		stepBeamCharge(ctx)
	elseif intent.move == "myDash" then
		stepMyDash(ctx)
	elseif intent.move == "mySweep" then
		stepMySweep(ctx)
	elseif state.phase == "gonGravity" and enemy.gonGravityPos then
		stepGonGravity(ctx)
	elseif state.phase == "bossPhaseShift" then
		-- Stands still through the invulnerable shift beat.
	elseif intent.move == "rush" then
		stepRush(ctx)
	elseif intent.move == "lunge" then
		stepLunge(ctx)
	elseif intent.move == "axeRetrieve" then
		stepAxeRetrieve(ctx)
	elseif intent.move == "gargoyleDive" and enemy.diveOrigin and enemy.diveTarget then
		local dur = math.max(enemy.diveDuration, 0.1)
		local u = math.clamp((ctx.t - enemy.diveStartedAt) / dur, 0, 1)
		local ease = u * u * (3 - 2 * u)
		local orig = enemy.diveOrigin
		local dest = enemy.diveTarget
		local divePos = Vector3.new(
			orig.X + (dest.X - orig.X) * ease,
			orig.Y + (dest.Y - orig.Y) * ease,
			orig.Z + (dest.Z - orig.Z) * ease
		)
		placeAndTrack(enemy, divePos, Vector3.new(dest.X, divePos.Y, dest.Z))
	else
		return false
	end
	return true
end

function Motion.stepMovement(ctx: StepContext)
	local enemy = ctx.enemy
	local intent = ctx.intent
	local t = ctx.t

	if enemy.state.phase == "hitstun" then
		stepHitstun(ctx)
		return
	end

	local speedScale = 1
	-- Progressive post-hitstun daze slowdown: consecutive combo hits leave the target sluggish
	-- even after hitstun expires, decaying once the daze window clears.
	if t < enemy.dazeUntil then
		speedScale *= Brain.dazeSpeedFactor(enemy.staggerStacks, Config.ENEMY_DAZE_SPEED_FACTORS)
	elseif enemy.staggerStacks > 0 then
		enemy.staggerStacks = 0
	end

	if stepSpecialMove(ctx) then
		return
	end

	local direction, moveScale = resolveSteeringDirection(ctx)
	speedScale *= moveScale
	local rangedAboutToFire = false
	if enemy.kind == "ranged" then
		local keepAway = enemy.spec.locomotion.keepAway or DEFAULT_KEEP_AWAY
		local fireReadyAt = ctx.state.cooldowns.rangedFire or 0
		rangedAboutToFire = ctx.distance <= keepAway * RANGED_FIRE_REACH and (fireReadyAt - t) <= RANGED_PREAIM_SECONDS
		if rangedAboutToFire then
			-- Plant the feet to aim: it faces the target from here on, and at full strafe speed it
			-- slid sideways with the walk cycle striding forward.
			speedScale *= RANGED_PREAIM_SPEED_FACTOR
		end
	end
	-- Separation via the spatial grid, so a wave spreads into a crowd in O(local) rather than O(N^2).
	local push = separationPush(enemy, ctx.position)
	local baseSpeed = ctx.phaseSpec.speed
	local candidate = ctx.position + (direction * (baseSpeed * speedScale) + push * baseSpeed) * ctx.dt
	-- Hovering enemies (Centinela Gárgola) glide cleanly over low cover while staying inside the room walls.
	local hoverY = enemyBaseY(enemy)
	local moved: Vector3
	if enemy.spec.hoverHeight and enemy.spec.hoverHeight > 0 then
		local wallClamped = Arena.clamp(candidate, Config.ROOM_SIZE, Common.WALL_MARGIN)
		local curY = ctx.position.Y
		local nextY = curY + (hoverY - curY) * math.min(ctx.dt * 6, 1)
		moved = Vector3.new(wallClamped.X, nextY, wallClamped.Z)
	else
		moved = clampEnemyPos(candidate, enemy.radius)
	end
	if
		(moved.X ~= candidate.X or moved.Z ~= candidate.Z)
		and (
			intent.move == "flank"
			or enemy.kind == "ranged"
			or enemy.kind == "area"
			or enemy.kind == "contact"
			or enemy.kind == "preacher"
			or enemy.kind == "gargoyle"
			or enemy.kind == "frostKnight"
			or enemy.kind == "necromancer"
		)
	then
		enemy.orbitSign = -enemy.orbitSign
		enemy.orbitFlipAt = t + WALL_FLIP_MIN_SECONDS + math.random() * WALL_FLIP_SPREAD_SECONDS
	end
	local moveDelta = Vector3.new(moved.X - ctx.position.X, 0, moved.Z - ctx.position.Z)
	local moveSpeed = if ctx.dt > 1e-4 then moveDelta.Magnitude / ctx.dt else 0
	local isWindingUp = ctx.state.stage == "windup" or ctx.state.stage == "finisherWindup"
	local isAimingAtTarget = isWindingUp
		or intent.action ~= nil
		or enemy.burstLeft > 0
		or t < enemy.aimAtTargetUntil
		or rangedAboutToFire
	-- Face the actual direction of travel while walking/flanking/circling/retreating so leg stride
	-- animations (especially the skinned Gothic Sentinel) never moonwalk sideways; turn quicker
	-- toward the player while winding up, pre-aiming/firing ranged shots, or standing still.
	local wantsTravelFacing = not isAimingAtTarget
		and (
			(direction.Magnitude > 1e-3 and moveSpeed >= TRAVEL_FACING_MIN_SPEED)
			or moveSpeed >= TRAVEL_FACING_PUSH_SPEED
		)
	local desiredDir = if wantsTravelFacing
		then moveDelta.Unit
		else flatDirOrFacing(moved, ctx.target.root.Position, enemy.body)
	local turnMode: TurnMode = if isWindingUp then "windup" elseif isAimingAtTarget then "aim" else "travel"
	local facing = blendFlatFacing(enemy.body, desiredDir, ctx.dt, turnMode)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + facing.X, moved.Y, moved.Z + facing.Z))
	if enemy.kind == "contact" then
		applyContactDamage(enemy, moved, ctx.list, t)
	end
end

return Motion
