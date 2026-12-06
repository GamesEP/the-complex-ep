--!strict
--[[
	The attack button: the basic combo on a tap, the Heavy Attack on a hold. Each swing is
	predicted here (aim, lunge, windup, slash drawn) and confirmed by the server, which decides what
	it hit. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local Melee = require(Shared.features.combat.Melee)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local TargetLock = require(script.Parent.TargetLock)
local CombatMotion = require(script.Parent.CombatMotion)
local ActionState = require(script.Parent.ActionState)

local Effects = require(script.Parent.Parent.Effects)

local MeleeInput = {}

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any

local body = Status.body
local now = Status.now
local ready = Status.ready
local isDowned = Status.isDowned
local isStunned = Status.isStunned
local isInputGated = Status.isInputGated
local isActionBlocked = Status.isActionBlocked
local syncMovementPolicy = Status.syncMovementPolicy
local selectTarget = TargetLock.selectTarget
local clearAllMotion = CombatMotion.clearAllMotion
local startAttackStep = CombatMotion.startAttackStep
local startTrackedLunge = CombatMotion.startTrackedLunge
local recordAction = ActionState.recordAction
local canStartOffensiveAction = ActionState.canStartOffensiveAction
local cancelHeavyCharge = ActionState.cancelHeavyCharge
local cancelRecoveryForChain = ActionState.cancelRecoveryForChain

function MeleeInput.init(context: Context.Context)
	ctx = context
end

type StartupSpec = {
	root: BasePart,
	initialAim: Vector3,
	startupSeconds: number,
	stepDistance: number,
	targetBody: BasePart?,
	targetRadius: number?,
	allowStep: boolean,
	onStart: (number) -> (),
	onActive: (Vector3) -> (),
}

-- Executes a melee Startup -> Active sequence with MoveDir locked out, optional micro-pivot on
-- untargeted windup, and a short forward cleave step when no approach lunge ran.
local function beginMeleeStartup(spec: StartupSpec)
	local root = spec.root
	local initialAim = spec.initialAim
	local startupSeconds = spec.startupSeconds
	local stepDistance = spec.stepDistance
	local targetBody = spec.targetBody
	local targetRadius = spec.targetRadius
	local allowStep = spec.allowStep
	local onStart = spec.onStart
	local onActive = spec.onActive

	ctx.startupToken += 1
	local myToken = ctx.startupToken
	local startedAt = os.clock()
	local activeAt = startedAt + math.max(startupSeconds, 0)
	local currentAim = initialAim

	root.CFrame = CFrame.lookAt(root.Position, root.Position + currentAim)
	onStart(startedAt)

	if allowStep and stepDistance > 0 then
		startAttackStep({
			root = root,
			aim = currentAim,
			distance = stepDistance,
			speed = Config.ATTACK_STEP_SPEED,
			targetBody = targetBody,
			targetRadius = targetRadius,
		})
	end

	if startupSeconds <= 0 then
		onActive(currentAim)
		return
	end

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if ctx.startupToken ~= myToken then
			conn:Disconnect()
			return
		end
		local currentRoot, currentHumanoid = body()
		if
			currentRoot ~= root
			or not currentHumanoid
			or isDowned()
			or ctx.blocking
			or player:GetAttribute(Attr.Player.Blocking) == true
			or player:GetAttribute(Attr.Player.Grabbed) == true
			or isStunned()
		then
			conn:Disconnect()
			return
		end

		-- Allow subtle +/-35 deg windup aim correction when swinging untargeted, or track small
		-- target movement before committing the active blade arc.
		if targetBody and targetBody:IsDescendantOf(workspace) then
			local toTarget = Melee.flat(targetBody.Position - root.Position)
			if toTarget then
				currentAim = toTarget
			end
		else
			local moveDir = Melee.flat(currentHumanoid.MoveDirection)
			if moveDir then
				currentAim = CombatState.microPivot(initialAim, moveDir, Config.ATTACK_STARTUP_MICRO_PIVOT_DEG)
			end
		end
		root.CFrame = CFrame.lookAt(root.Position, root.Position + currentAim)
		local activeStep = ctx.activeStep
		if activeStep and activeStep.root == root then
			activeStep.direction = currentAim
			activeStep.velocity.LineDirection = currentAim
		end

		if os.clock() >= activeAt then
			conn:Disconnect()
			onActive(currentAim)
		end
	end)
end

-- Commits a combo hit once `attack` has resolved its aim: advances the chain, takes the lock, and
-- either lunges to the target and swings on arrival, or swings in place with a short step.
local function commitComboSwing(
	root: BasePart,
	humanoid: Humanoid,
	clock: number,
	pick: Melee.TargetPick?,
	targetBody: BasePart?,
	aim: Vector3,
	targetRadius: number
)
	cancelRecoveryForChain(false)
	ctx.comboStep = Melee.nextStep(ctx.comboStep, ctx.lastSwingAt, clock, Config.COMBO_HITS, Config.COMBO_WINDOW)
	local step = ctx.comboStep
	local isFinisher = step >= Config.COMBO_HITS
	local startupSeconds = if isFinisher then Config.ATTACK_FINISHER_STARTUP_SECONDS else Config.ATTACK_STARTUP_SECONDS
	local stepDistance = if isFinisher then Config.ATTACK_FINISHER_STEP_DISTANCE else Config.ATTACK_STEP_DISTANCE
	ctx.lockedTarget = targetBody
	ctx.lastEngageAt = if targetBody then clock else -math.huge
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)

	local didLunge = false
	local function runSwing(swingAim: Vector3, swingTarget: BasePart?, swingRadius: number, allowStep: boolean)
		-- After a tracked lunge arrives at the tighter sweet-spot, wait a tiny settle beat so the
		-- client's arrival CFrame replicates to the server before `Attack` evaluates `Melee.inArc`.
		local windupDur = if didLunge then Config.ATTACK_POST_LUNGE_SETTLE_SECONDS else startupSeconds
		beginMeleeStartup({
			root = root,
			initialAim = swingAim,
			startupSeconds = windupDur,
			stepDistance = stepDistance,
			targetBody = swingTarget,
			targetRadius = swingRadius,
			allowStep = allowStep,
			onStart = function(startedAt: number)
				ctx.lastSwingAt = startedAt
				recordAction({
					actionName = "attack",
					step = step,
					startedAt = startedAt,
					startupSeconds = windupDur,
					useWhiffPenalty = true,
					aimDir = swingAim,
				})
				syncMovementPolicy(humanoid, startedAt)
				if not didLunge then
					Effects.attackWindup(step)
				end
			end,
			onActive = function(finalAim: Vector3)
				local swingClock = os.clock()
				if swingTarget and swingTarget:IsDescendantOf(workspace) then
					ctx.lastEngageAt = swingClock
				end
				local activeAction = ctx.activeAction
				if activeAction then
					activeAction.aimDir = finalAim
				end
				Effects.slash(root, finalAim, step, true)
				Remotes.Attack:FireServer(finalAim)
			end,
		})
	end

	if pick and targetBody and clock >= ctx.dashEndsAt then
		local dist = Melee.distance(root.Position, targetBody.Position)
		local willLunge = Melee.lungeDistance(
			dist,
			targetRadius,
			Config.ATTACK_LUNGE_STOP_DISTANCE,
			Config.ATTACK_LUNGE_MAX_DISTANCE
		) > CombatMotion.LUNGE_MIN_DISTANCE
		if willLunge then
			didLunge = true
			Effects.attackWindup(step)
			startTrackedLunge({
				root = root,
				targetBody = targetBody,
				targetRadius = targetRadius,
				aim = aim,
				maxDist = Config.ATTACK_LUNGE_MAX_DISTANCE,
				stopDist = Config.ATTACK_LUNGE_STOP_DISTANCE,
				speed = Config.ATTACK_LUNGE_SPEED,
				onComplete = function(finalAim: Vector3)
					runSwing(finalAim, targetBody, targetRadius, false)
				end,
				allowMoveAbort = true,
				onAbort = function(abortAim: Vector3, abortBody: BasePart?, abortRadius: number)
					didLunge = false
					runSwing(abortAim, abortBody, abortRadius, true)
				end,
			})
			syncMovementPolicy(humanoid, clock)
			return
		end
	end

	runSwing(aim, targetBody, targetRadius, true)
end

function MeleeInput.attack()
	if isInputGated() then
		return
	end
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	-- While held by a grabber, every Attack press (click / X / R2 / touch button) feeds the
	-- escape struggle instead of launching a melee swing.
	if player:GetAttribute(Attr.Player.Grabbed) == true then
		clearAllMotion(true)
		Effects.attackWindup(1)
		Remotes.GrabEscape:FireServer()
		return
	end
	if isActionBlocked() then
		return
	end
	local clock = os.clock()
	if not canStartOffensiveAction(clock, "attack") then
		return
	end
	local atkSpeedMult = Defense.attackSpeedMultiplier(
		player:GetAttribute(Attr.Player.FrostStacks),
		player:GetAttribute(Attr.Player.FrostUntil),
		now()
	)
	local minInterval = Melee.attackInterval(
		ctx.comboStep,
		Config.COMBO_HITS,
		Config.ATTACK_INTERVAL,
		Config.ATTACK_FINISHER_INTERVAL
	) / atkSpeedMult
	local sinceSwing = clock - ctx.lastSwingAt
	if sinceSwing < minInterval then
		if minInterval - sinceSwing <= Config.COMBO_INPUT_BUFFER then
			ctx.bufferedAction =
				{ kind = "attack", expiresAt = ctx.lastSwingAt + minInterval + ActionState.BUFFER_GRACE }
		end
		return
	end

	-- Every input device (mouse, gamepad, touch) swings along where the character is moving or
	-- looking, keeping the locked target on neutral/general-direction input or snapping to a new
	-- target when steering in another direction.
	local moveDir = Melee.flat(humanoid.MoveDirection)
	local fallbackFacing = Melee.flat(root.CFrame.LookVector)
	local facing = moveDir or fallbackFacing
	if not facing or not fallbackFacing then
		return
	end

	local pick, targetBody = selectTarget(root, moveDir, fallbackFacing, clock)
	local aim = if pick then pick.direction else facing
	local targetRadius = if pick then pick.radius else 0

	commitComboSwing(root, humanoid, clock, pick, targetBody, aim, targetRadius)
end
local attack = MeleeInput.attack

local function runHeavySwing(
	root: BasePart,
	heavyAim: Vector3,
	heavyTarget: BasePart?,
	heavyRadius: number,
	allowStep: boolean
)
	local windupDur = if allowStep then Config.HEAVY_ATTACK_STARTUP_SECONDS else Config.ATTACK_POST_LUNGE_SETTLE_SECONDS
	beginMeleeStartup({
		root = root,
		initialAim = heavyAim,
		startupSeconds = windupDur,
		stepDistance = Config.HEAVY_ATTACK_STEP_DISTANCE,
		targetBody = heavyTarget,
		targetRadius = heavyRadius,
		allowStep = allowStep,
		onStart = function(startedAt: number)
			ctx.lastSwingAt = startedAt
			recordAction({
				actionName = "heavyAttack",
				startedAt = startedAt,
				startupSeconds = windupDur,
				useWhiffPenalty = true,
				aimDir = heavyAim,
			})
		end,
		onActive = function(finalAim: Vector3)
			local doneClock = os.clock()
			if heavyTarget and heavyTarget:IsDescendantOf(workspace) then
				ctx.lastEngageAt = doneClock
			end
			local activeAction = ctx.activeAction
			if activeAction then
				activeAction.aimDir = finalAim
			end
			Effects.heavyAttack(root, finalAim, true)
			Remotes.HeavyAttack:FireServer(finalAim)
		end,
	})
end

local function releaseHeavyAttack()
	ctx.chargingHeavy = false
	ctx.attackHeld = false
	ctx.chargeToken += 1
	Effects.stopCharge()

	if
		isDowned()
		or player:GetAttribute(Attr.Player.Grabbed) == true
		or ctx.blocking
		or player:GetAttribute(Attr.Player.Blocking) == true
		or isStunned()
		or os.clock() < ctx.knockbackEndsAt
	then
		Remotes.HeavyCharge:FireServer(false)
		return
	end
	local root, humanoid = body()
	if not root or not humanoid then
		Remotes.HeavyCharge:FireServer(false)
		return
	end

	local clock = os.clock()
	local moveDir = Melee.flat(humanoid.MoveDirection)
	local fallbackFacing = Melee.flat(root.CFrame.LookVector)
	local facing = moveDir or fallbackFacing
	if not facing or not fallbackFacing then
		Remotes.HeavyCharge:FireServer(false)
		return
	end

	local pick, targetBody = selectTarget(root, moveDir, fallbackFacing, clock)
	local aim = if pick then pick.direction else facing
	local targetRadius = if pick then pick.radius else 0

	cancelRecoveryForChain(false)
	ctx.comboStep = 0
	ctx.heavyReadyAt = now() + Config.HEAVY_ATTACK_COOLDOWN
	ctx.lockedTarget = targetBody
	ctx.lastEngageAt = if targetBody then clock else -math.huge
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)

	if pick and targetBody and clock >= ctx.dashEndsAt then
		startTrackedLunge({
			root = root,
			targetBody = targetBody,
			targetRadius = targetRadius,
			aim = aim,
			maxDist = Config.HEAVY_ATTACK_LUNGE_MAX_DISTANCE,
			stopDist = Config.ATTACK_LUNGE_STOP_DISTANCE,
			speed = Config.ATTACK_LUNGE_SPEED,
			onComplete = function(finalAim: Vector3)
				runHeavySwing(root, finalAim, targetBody, targetRadius, false)
			end,
			allowMoveAbort = true,
			onAbort = function(abortAim: Vector3, abortBody: BasePart?, abortRadius: number)
				runHeavySwing(root, abortAim, abortBody, abortRadius, true)
			end,
		})
		syncMovementPolicy(humanoid, clock)
	else
		runHeavySwing(root, aim, targetBody, targetRadius, true)
		syncMovementPolicy(humanoid, os.clock())
	end
end

function MeleeInput.beginAttackHold()
	if ctx.attackHeld or isInputGated() then
		return
	end
	attack()
	if
		player:GetAttribute(Attr.Player.Grabbed) == true
		or ctx.blocking
		or player:GetAttribute(Attr.Player.Blocking) == true
		or isStunned()
		or os.clock() < ctx.knockbackEndsAt
	then
		return
	end
	if not ready(ctx.heavyReadyAt, Attr.Player.HeavyReadyAt) then
		return
	end
	local root = body()
	if not root then
		return
	end

	ctx.chargeToken += 1
	local myToken = ctx.chargeToken
	ctx.attackHeld = true

	-- Keep normal combo taps instant on Begin; holding past HEAVY_CHARGE_DELAY cancels recovery
	-- straight into Heavy Charge on the first frame `cancelAt` opens (or immediately if already in
	-- recovery/locomotion), and auto-fires once the charge completes.
	local function tryBeginCharge(): boolean
		if ctx.chargeToken ~= myToken or not ctx.attackHeld then
			return true
		end
		if
			isDowned()
			or player:GetAttribute(Attr.Player.Grabbed) == true
			or ctx.blocking
			or player:GetAttribute(Attr.Player.Blocking) == true
			or isStunned()
			or os.clock() < ctx.knockbackEndsAt
		then
			cancelHeavyCharge(false)
			return true
		end
		local currentRoot, currentHumanoid = body()
		if not currentRoot or not currentHumanoid or not ready(ctx.heavyReadyAt, Attr.Player.HeavyReadyAt) then
			cancelHeavyCharge(false)
			return true
		end
		local clock = os.clock()
		local activeAction = ctx.activeAction
		if ctx.activeLunge or (activeAction and clock < activeAction.cancelAt) then
			return false
		end

		local chargeMult = CombatModifiers.flooredMultiplier(
			player:GetAttribute(Attr.Player.UpgradeHeavyChargeMult),
			Config.MIN_HEAVY_CHARGE_MULT or 0.45
		)
		local remaining = math.max(Config.HEAVY_CHARGE_SECONDS * chargeMult - Config.HEAVY_CHARGE_DELAY, 0)

		cancelRecoveryForChain(false)
		ctx.chargingHeavy = true
		syncMovementPolicy(currentHumanoid, clock)
		Effects.startCharge(currentRoot, remaining)
		Remotes.HeavyCharge:FireServer(true)

		task.delay(remaining, function()
			if ctx.chargeToken ~= myToken or not ctx.chargingHeavy then
				return
			end
			releaseHeavyAttack()
		end)
		return true
	end

	task.delay(Config.HEAVY_CHARGE_DELAY, function()
		if tryBeginCharge() then
			return
		end
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			if tryBeginCharge() then
				conn:Disconnect()
			end
		end)
	end)
end

return MeleeInput
