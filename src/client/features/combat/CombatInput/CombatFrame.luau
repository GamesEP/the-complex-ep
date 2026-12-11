--!strict
--[[
	The per-frame DMC combat loop (`RenderStepped`): fires buffered recovery-cancels on frame 1 of
	recovery, maintains or breaks the soft target lock based on directional input, gently tracks
	small target recoil to stay in sweet-spot range, and updates the lock-on ground ring.

	The steps run in a fixed order and the order is the behaviour: a buffered move fires *before*
	the finished action expires, so a combo never leaks a frame of locomotion between hits. Runs at
	60 fps, so it allocates nothing per frame. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local Melee = require(Shared.features.combat.Melee)
local Targeting = require(Shared.features.combat.Targeting)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local AimResolver = require(script.Parent.AimResolver)
local CombatMotion = require(script.Parent.CombatMotion)
local MeleeInput = require(script.Parent.MeleeInput)
local AbilityInput = require(script.Parent.AbilityInput)

local Effects = require(script.Parent.Parent.Effects)
local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)

local CombatFrame = {}

-- The recovery magnet-follow probes this much past its step for a wall before creeping.
local MAGNET_WALL_PROBE_EXTRA = 1.2

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any

local body = Status.body
local isDowned = Status.isDowned
local isStunned = Status.isStunned
local isInputGated = Status.isInputGated
local isMovementLockedByRunState = Status.isMovementLockedByRunState
local currentPhase = Status.currentPhase
local syncMovementPolicy = Status.syncMovementPolicy
local wallCastParams = CombatMotion.wallCastParams
local isMouseAimActive = AimResolver.isMouseAimActive
local cursorWorldAndDir = AimResolver.cursorWorldAndDir
local updateCursorAim: ((BasePart?, Vector3?, Vector3?) -> ())? = (Effects :: any).updateCursorAim

function CombatFrame.init(context: Context.Context)
	ctx = context
end

-- Reused per-frame scratch table for the soft-lock query so the loop allocates zero tables.
local lockQuery: Melee.LockQuery = {
	origin = Vector3.zero,
	targetPosition = Vector3.zero,
	targetRadius = 0,
	moveInput = nil,
	maxRange = Config.TARGET_LOCK_BREAK_RANGE,
	lockCone = Config.TARGET_LOCK_CONE,
}

-- No living body: let the action run out, and drop the buffer and the lock.
local function releaseWithoutBody(clock: number)
	local activeAction = ctx.activeAction
	if activeAction and clock >= activeAction.endsAt then
		ctx.activeAction = nil
	end
	ctx.bufferedAction = nil
	ctx.lockedTarget = nil
	Effects.updateLockIndicator(nil)
	if updateCursorAim then
		updateCursorAim(nil, nil, nil)
	end
end

-- Downed, locked by the run state, grabbed, stunned or knocked back: nothing chains and nothing
-- locks, and the Humanoid gets the disabled phase's movement policy. True when it applied.
local function holdWhileDisabled(humanoid: Humanoid, clock: number): boolean
	if
		isDowned()
		or isMovementLockedByRunState()
		or player:GetAttribute(Attr.Player.Grabbed) == true
		or isStunned()
		or clock < ctx.knockbackEndsAt
	then
		local activeAction = ctx.activeAction
		if isDowned() or isMovementLockedByRunState() or (activeAction and clock >= activeAction.endsAt) then
			ctx.activeAction = nil
		end
		ctx.bufferedAction = nil
		ctx.lockedTarget = nil
		syncMovementPolicy(humanoid, clock, false)
		Effects.updateLockIndicator(nil)
		if updateCursorAim then
			updateCursorAim(nil, nil, nil)
		end
		return true
	end
	return false
end

-- 1. Fire any buffered attack or ability BEFORE expiring activeAction or unlocking
-- WalkSpeed/AutoRotate so combo transitions never leak a single frame of locomotion.
local function fireBufferedAction(clock: number)
	local bufferedAction = ctx.bufferedAction
	if not bufferedAction then
		return
	end
	local activeAction = ctx.activeAction
	if clock > bufferedAction.expiresAt then
		ctx.bufferedAction = nil
	elseif
		not ctx.activeLunge
		and (clock >= ctx.parryCounterCancelAt or ctx.parryCounterEndsAt == 0)
		and (not activeAction or clock >= activeAction.cancelAt)
	then
		local kind = bufferedAction.kind
		local canFire = true
		if kind == "attack" then
			local speedMult = math.max(
				Defense.attackSpeedMultiplier(
					player:GetAttribute(Attr.Player.FrostStacks),
					player:GetAttribute(Attr.Player.FrostUntil),
					workspace:GetServerTimeNow()
				),
				0.05
			)
			local minInterval = Melee.attackInterval(
				ctx.comboStep,
				Config.COMBO_HITS,
				Config.ATTACK_INTERVAL,
				Config.ATTACK_FINISHER_INTERVAL
			) / speedMult
			canFire = clock - ctx.lastSwingAt >= minInterval
		end
		if canFire then
			local bufferedAbilityId = bufferedAction.abilityId
			ctx.bufferedAction = nil
			if kind == "attack" then
				MeleeInput.attack()
			elseif kind == "spin" then
				AbilityInput.spin()
			elseif kind == "stinger" then
				AbilityInput.stinger()
			elseif kind == "overDrive" then
				AbilityInput.overDrive()
			elseif kind == "ability" and bufferedAbilityId then
				AbilityInput.castSharedAbility(bufferedAbilityId)
			elseif Config.ABILITIES[kind] then
				AbilityInput.castSharedAbility(kind)
			end
		end
	end
end

-- 2. Only expire Recovery cleanly once it completes with no buffered move chaining out.
local function expireFinishedAction(clock: number)
	local activeAction = ctx.activeAction
	if activeAction and clock >= activeAction.endsAt then
		ctx.activeAction = nil
	end
end

-- 3. Soft target lock check: stay locked on neutral or general-direction input (<=60 deg),
-- drop immediately when steering outside the lock cone. In Mouse Aim, steering is the cursor
-- direction so moving the cursor away drops the lock while kiting with WASD keeps it.
local function maintainSoftLock(root: BasePart, clock: number, steeringInput: Vector3?, lockCone: number): boolean
	local lockedTarget = ctx.lockedTarget
	if not lockedTarget then
		return false
	end
	local lockTimedOut =
		not Targeting.isLockAlive(ctx.activeAction ~= nil, clock, ctx.lastEngageAt, Config.TARGET_LOCK_DURATION)
	if lockTimedOut or not lockedTarget:IsDescendantOf(workspace) then
		ctx.lockedTarget = nil
		return false
	end
	local targetRadius = Targeting.bodyRadius(lockedTarget.Size)
	if not ctx.activeLunge then
		lockQuery.origin = root.Position
		lockQuery.targetPosition = lockedTarget.Position
		lockQuery.targetRadius = targetRadius
		lockQuery.moveInput = steeringInput
		lockQuery.maxRange = Config.TARGET_LOCK_BREAK_RANGE
		lockQuery.lockCone = lockCone
		if not Melee.shouldKeepLock(lockQuery) then
			ctx.lockedTarget = nil
			return steeringInput ~= nil
		end
	end
	return false
end

-- 4. Recovery move-cancel: ONLY an opposite/break direction with NO buffered move unlocks
-- WalkSpeed/AutoRotate early; neutral or toward-target input stays locked until Recovery ends.
-- Mouse Aim keeps the same rule but judges WASD against the cursor-aimed swing, never against
-- the cursor lock: the cursor is aim, not movement, so drifting it must not free the feet.
local function applyRecoveryMoveCancel(
	clock: number,
	moveDirNow: Vector3?,
	brokeLockThisFrame: boolean,
	mouseAim: boolean
): CombatState.Phase
	local phaseNow: CombatState.Phase = currentPhase(clock)
	local activeAction = ctx.activeAction
	if activeAction and phaseNow == "recovery" and moveDirNow ~= nil then
		local steeringAway = false
		if mouseAim then
			steeringAway = CombatState.isSteeringAway(activeAction.aimDir, moveDirNow, Config.TARGET_LOCK_CONE)
		elseif brokeLockThisFrame then
			steeringAway = true
		elseif not ctx.lockedTarget then
			steeringAway = CombatState.isSteeringAway(activeAction.aimDir, moveDirNow, Config.TARGET_LOCK_CONE)
		end
		if
			CombatState.canMoveCancel(
				phaseNow,
				clock,
				activeAction.moveCancelAt,
				steeringAway,
				ctx.bufferedAction ~= nil
			)
		then
			ctx.activeAction = nil
			PlayerAnimator.cancelRecovery()
			phaseNow = currentPhase(clock)
		end
	end
	return phaseNow
end

-- 6. Gentle aerial fall damping during active melee swings so mid-air slashes stay level.
local function dampAirAttackFall(root: BasePart, humanoid: Humanoid, phaseNow: CombatState.Phase)
	if
		(phaseNow == "startup" or phaseNow == "active" or phaseNow == "hitstop")
		and humanoid:GetState() == Enum.HumanoidStateType.Freefall
	then
		local v = root.AssemblyLinearVelocity
		if v.Y < -Config.AIR_ATTACK_MAX_FALL_SPEED then
			root.AssemblyLinearVelocity = Vector3.new(v.X, -Config.AIR_ATTACK_MAX_FALL_SPEED, v.Z)
		end
	end
end

-- 7. Continuous target-facing rotation while locked (neutral or general direction of enemy)
-- across Startup, Active, Hitstop, and Recovery — plus gentle magnetic follow in Recovery
-- so follow-up combo hits always rotate cleanly onto the enemy without WalkSpeed interference.
local function faceLockedTarget(root: BasePart, clock: number, dt: number, phaseNow: CombatState.Phase)
	local lockedTarget = ctx.lockedTarget
	if
		lockedTarget
		and lockedTarget:IsDescendantOf(workspace)
		and not ctx.activeLunge
		and clock >= ctx.dashEndsAt
		and not ctx.blocking
		and player:GetAttribute(Attr.Player.Blocking) ~= true
		and (ctx.activeAction ~= nil or clock - ctx.lastEngageAt <= Config.COMBO_WINDOW)
	then
		local toTarget =
			Vector3.new(lockedTarget.Position.X - root.Position.X, 0, lockedTarget.Position.Z - root.Position.Z)
		local dist = toTarget.Magnitude
		if dist > 1e-3 then
			local dir = toTarget / dist
			local nextPos = root.Position
			if phaseNow == "recovery" and not ctx.activeStep then
				local targetRadius = Targeting.bodyRadius(lockedTarget.Size)
				local sweetSpot = targetRadius + Config.ATTACK_LUNGE_STOP_DISTANCE
				if dist > sweetSpot + 0.35 and dist <= sweetSpot + Config.TARGET_LOCK_MAGNET_RANGE then
					local stepDist = math.min(dist - sweetSpot, Config.TARGET_LOCK_MAGNET_SPEED * dt)
					if
						not workspace:Raycast(
							root.Position,
							dir * (stepDist + MAGNET_WALL_PROBE_EXTRA),
							wallCastParams()
						)
					then
						nextPos = root.Position + dir * stepDist
					end
				end
			end
			root.CFrame = CFrame.lookAt(nextPos, nextPos + dir)
			local activeStep = ctx.activeStep
			if activeStep and activeStep.root == root then
				activeStep.direction = dir
				activeStep.velocity.LineDirection = dir
			end
		end
	end
end

function CombatFrame.step(dt: number)
	local clock = os.clock()
	if ctx.parryCounterEndsAt > 0 and clock >= ctx.parryCounterEndsAt then
		ctx.parryCounterEndsAt = 0
	end

	local root, humanoid = body()
	if not root or not humanoid then
		releaseWithoutBody(clock)
		return
	end
	if holdWhileDisabled(humanoid, clock) then
		return
	end

	fireBufferedAction(clock)
	expireFinishedAction(clock)

	local moveDirNow = Melee.flat(humanoid.MoveDirection)
	local mouseAim = isMouseAimActive()
	local cursorPoint: Vector3? = nil
	local cursorDir: Vector3? = nil
	if mouseAim then
		cursorPoint, cursorDir = cursorWorldAndDir(root)
	end
	local lockDir = if mouseAim then cursorDir else moveDirNow
	local lockCone = if mouseAim then Config.MOUSE_AIM_LOCK_CONE else Config.TARGET_LOCK_CONE
	local brokeLockThisFrame = maintainSoftLock(root, clock, lockDir, lockCone)
	local phaseNow: CombatState.Phase = applyRecoveryMoveCancel(clock, moveDirNow, brokeLockThisFrame, mouseAim)

	-- 5. Enforce WalkSpeed & AutoRotate for the resolved phase.
	syncMovementPolicy(humanoid, clock, false, dt)

	dampAirAttackFall(root, humanoid, phaseNow)
	faceLockedTarget(root, clock, dt, phaseNow)

	-- While charging Heavy Attack in Mouse Aim, visibly turn toward the cursor so the player reads
	-- where the 160 deg cleave will land even while strafing with WASD.
	if mouseAim and cursorDir and ctx.chargingHeavy and not ctx.activeLunge and clock >= ctx.dashEndsAt then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + cursorDir)
	end

	Effects.updateLockIndicator(ctx.lockedTarget)
	if updateCursorAim then
		if mouseAim and not isInputGated() and AimResolver.settings().cursorReticle then
			updateCursorAim(root, cursorPoint, cursorDir)
		else
			updateCursorAim(nil, nil, nil)
		end
	end
end

return CombatFrame
