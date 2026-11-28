--[[
	The player's kit on every input: attack, dash and spin, on mouse and keyboard, touch and
	gamepad (plans/gdd/technical.md: no control may exist on only one of them).

	ContextActionService rather than raw input events, because one binding covers all three:
	`createTouchButton` draws the on-screen button on a phone, and the same action fires from a
	key, a mouse button and a gamepad button. Moving and jumping are Roblox's own controls.

	Each action is predicted here and confirmed by the server: the swing is drawn and the dash
	moves the character the moment the button goes down, and the server decides what it hit and
	whether the cooldown allowed it. See docs/combat.md.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAnim = require(Shared.features.combat.CombatAnim)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local Drops = require(Shared.features.drops.Drops)
local Melee = require(Shared.features.combat.Melee)
local Classes = require(Shared.features.classes.Classes)
local UpgradePool = require(Shared.features.upgrades.UpgradePool)
local Waves = require(Shared.features.enemies.Waves)

local Effects = require(script.Parent.Effects)
local PlayerAnimator = require(script.Parent.PlayerAnimator)
local AbilityStore = require(script.Parent.stores.AbilityStore)

local CombatInput = {}

local player = Players.LocalPlayer
local shakeCamera: ((number, number) -> ())? = nil

-- Predicted, in server time so they compare directly with the attributes the server writes.
-- The local value stops a double press from firing twice before the attribute replicates.
local comboStep = 0
local lastSwingAt = -math.huge
local dashCharges = 1
local dashRechargeAt = 0
local lastDashAt = -math.huge
type ActiveMove = {
	velocity: LinearVelocity,
	attachment: Attachment,
	root: BasePart,
	direction: Vector3,
	speed: number,
	-- A tracked lunge's per-frame steering, and how it finishes when the wall guard stops it, so
	-- a lunge into a pillar still lands its swing instead of silently eating the input.
	conn: RBXScriptConnection?,
	onWall: (() -> ())?,
}

local activeDash: ActiveMove? = nil
local dashToken = 0
local spinReadyAt = 0
local stingerReadyAt = 0
local overDriveReadyAt = 0
-- Predicted ready times for the class abilities that came with the classes, by ability id.
local classAbilityReadyAt: { [string]: number } = {}
local blockReadyAt = 0
local heavyReadyAt = 0
local blocking = false
local attackHeld = false
local chargingHeavy = false
local chargeToken = 0

-- Active attack/skill lunge & forward cleave-step state; gated on generation tokens so a dash,
-- block, knockback, stun, grab, or respawn cancels any in-flight motion cleanly with a single
-- velocity owner on HumanoidRootPart at all times (shared/features/combat/CombatState.luau).
local lungeToken = 0
local activeLunge: ActiveMove? = nil
local stepToken = 0
local activeStep: ActiveMove? = nil
local startupToken = 0
local dashEndsAt = 0
local knockbackEndsAt = 0
local parryCounterEndsAt = 0
local parryCounterCancelAt = 0

-- Active offensive animation recovery & input buffer (DMC-style cancel window): once `clock >=
-- activeAction.cancelAt`, any other attack or ability cancels recovery cleanly into the next move.
type ActiveAction = {
	key: string,
	startedAt: number,
	activeAt: number,
	baseCancelAt: number,
	cancelAt: number,
	moveCancelAt: number,
	endsAt: number,
	hitConfirmed: boolean,
	hitstopEndsAt: number,
	isMeleeSwing: boolean,
	aimDir: Vector3,
}
type BufferedKind = string
local activeAction: ActiveAction? = nil
local bufferedAction: { kind: BufferedKind, abilityId: string?, expiresAt: number }? = nil

-- DMC soft target lock: keeps the enemy locked while neutral or steering in its general direction
-- (`TARGET_LOCK_CONE`), tracks small recoil movement to stay in the sweet spot, and breaks
-- immediately when steering in any other direction.
local lockedTarget: BasePart? = nil
local lastEngageAt = -math.huge

-- Builds RaycastParams that hit only solid world geometry (`RespectCanCollide = true` skips
-- enemies, drops, floor plates, and VFX) while excluding all player characters. Reuses a single
-- RaycastParams + exclude buffer so per-frame wall checks and recovery magnet-follow stay lean.
local sharedWallParams = RaycastParams.new()
sharedWallParams.FilterType = Enum.RaycastFilterType.Exclude
sharedWallParams.RespectCanCollide = true
local wallExcludeScratch: { Instance } = {}

local function wallCastParams(): RaycastParams
	table.clear(wallExcludeScratch)
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(wallExcludeScratch, p.Character)
		end
	end
	sharedWallParams.FilterDescendantsInstances = wallExcludeScratch
	return sharedWallParams
end

-- True when a solid wall, pillar, cover bunker, or prop lies within `distance` studs ahead.
-- Ignores near-horizontal floor normals (`|Normal.Y| >= 0.65`).
local function hitsWallAhead(root: BasePart, direction: Vector3, distance: number): boolean
	local params = wallCastParams()
	local sphere = workspace:Spherecast(root.Position, 1.05, direction * distance, params)
	if sphere and math.abs(sphere.Normal.Y) < 0.65 then
		return true
	end
	local ray = workspace:Raycast(root.Position, direction * (distance + 0.9), params)
	if ray and math.abs(ray.Normal.Y) < 0.65 then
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
	local y = if hardStop then math.min(vel.Y, 0) else math.min(vel.Y, 4)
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

-- Creates a bounded-force horizontal LinearVelocity (never `math.huge`, which causes Roblox's
-- solver to fling characters vertically out of the arena on wall/corner contact). Returns nil
-- if already flush against a solid obstacle in `direction`.
local function startSafeVelocity(root: BasePart, direction: Vector3, speed: number): ActiveMove?
	if hitsWallAhead(root, direction, 1.4) then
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
	velocity.MaxForce = math.max(root.AssemblyMass * 2200, 30000)
	velocity.Parent = root
	return {
		velocity = velocity,
		attachment = attachment,
		root = root,
		direction = direction,
		speed = speed,
	}
end

local function clearLunge(hardStop: boolean?)
	if activeLunge then
		local moveRoot = activeLunge.root
		if activeLunge.conn then
			activeLunge.conn:Disconnect()
		end
		activeLunge.velocity:Destroy()
		activeLunge.attachment:Destroy()
		activeLunge = nil
		-- A hard stop zeroes horizontal momentum on arrival so the LinearVelocity never slides the
		-- player past the target's sweet-spot range.
		dampenAfterMove(moveRoot, hardStop == true)
	end
end

local function clearStep(hardStop: boolean?)
	if activeStep then
		local moveRoot = activeStep.root
		if activeStep.conn then
			activeStep.conn:Disconnect()
		end
		activeStep.velocity:Destroy()
		activeStep.attachment:Destroy()
		activeStep = nil
		dampenAfterMove(moveRoot, hardStop == true)
	end
end

local function clearDash(hardStop: boolean?)
	if activeDash then
		local moveRoot = activeDash.root
		activeDash.velocity:Destroy()
		activeDash.attachment:Destroy()
		activeDash = nil
		dampenAfterMove(moveRoot, hardStop == true)
	end
end

-- Single velocity owner teardown: cancels lunge, attack step, dash, and pending startup before
-- starting a competing velocity (Dash, Knockback, Guard, CC, Respawn).
local function clearAllMotion(hardStop: boolean?)
	startupToken += 1
	lungeToken += 1
	clearLunge(hardStop)
	stepToken += 1
	clearStep(hardStop)
	dashToken += 1
	clearDash(hardStop)
end

type ActionRecord = {
	actionName: string,
	step: number?,
	startedAt: number,
	startupSeconds: number,
	useWhiffPenalty: boolean,
	aimDir: Vector3?,
}

local function recordAction(spec: ActionRecord)
	local key = CombatAnim.specKey(spec.actionName, spec.step)
	local animSpec = Config.ANIMATIONS[key]
	if not animSpec then
		return
	end
	local baseCancelAt = spec.startedAt + animSpec.cancelAt
	local cancelAt = if spec.useWhiffPenalty
		then CombatState.effectiveCancelAt(baseCancelAt, false, Config.ATTACK_WHIFF_CANCEL_PENALTY)
		else baseCancelAt
	local isMeleeSwing = spec.actionName == "attack" or spec.actionName == "heavyAttack"
	activeAction = {
		key = key,
		startedAt = spec.startedAt,
		activeAt = spec.startedAt + spec.startupSeconds,
		baseCancelAt = baseCancelAt,
		cancelAt = cancelAt,
		moveCancelAt = cancelAt + Config.ATTACK_MOVE_CANCEL_OFFSET,
		endsAt = spec.startedAt + animSpec.duration,
		hitConfirmed = not spec.useWhiffPenalty,
		hitstopEndsAt = 0,
		isMeleeSwing = isMeleeSwing,
		aimDir = Melee.flat(spec.aimDir or Vector3.new(0, 0, -1)) or Vector3.new(0, 0, -1),
	}
end

local function canStartOffensiveAction(clock: number, kind: BufferedKind, abilityId: string?): boolean
	if activeLunge then
		bufferedAction = { kind = kind, abilityId = abilityId, expiresAt = clock + Config.COMBO_INPUT_BUFFER }
		return false
	end
	if clock < parryCounterEndsAt and clock < parryCounterCancelAt then
		bufferedAction = { kind = kind, expiresAt = parryCounterCancelAt + 0.08 }
		return false
	end
	if activeAction and clock < activeAction.cancelAt then
		if activeAction.cancelAt - clock <= Config.COMBO_INPUT_BUFFER then
			bufferedAction = { kind = kind, abilityId = abilityId, expiresAt = activeAction.cancelAt + 0.08 }
		end
		return false
	end
	bufferedAction = nil
	return true
end

local function cancelHeavyCharge(notifyServer: boolean)
	chargeToken += 1
	attackHeld = false
	if chargingHeavy then
		chargingHeavy = false
		Effects.stopCharge()
		if notifyServer then
			Remotes.HeavyCharge:FireServer(false)
		end
	elseif notifyServer and player:GetAttribute("ChargingHeavy") == true then
		Effects.stopCharge()
		Remotes.HeavyCharge:FireServer(false)
	end
end

type InterruptOpts = {
	notifyServerCharge: boolean?,
	hardStop: boolean?,
	clearBlocking: boolean?,
	clearParry: boolean?,
	clearLock: boolean?,
}

-- Cancels active charge, velocity, and buffered/in-flight combat state. Defaults match a full CC
-- interrupt (`hardStop = true`, clears guard/parry/lock); callers override flags when preserving
-- knockback momentum (`hardStop = false`) or keeping guard/lock intact (`parryOnlyHit`).
local function interruptCombatState(opts: InterruptOpts?)
	local notifyServerCharge = opts ~= nil and opts.notifyServerCharge == true
	local hardStop = opts == nil or opts.hardStop ~= false
	local clearBlocking = opts == nil or opts.clearBlocking ~= false
	local clearParry = opts == nil or opts.clearParry ~= false
	local clearLock = opts == nil or opts.clearLock ~= false

	cancelHeavyCharge(notifyServerCharge)
	clearAllMotion(hardStop)
	if clearBlocking then
		blocking = false
	end
	activeAction = nil
	bufferedAction = nil
	if clearParry then
		parryCounterEndsAt = 0
	end
	if clearLock then
		lockedTarget = nil
		Effects.updateLockIndicator(nil)
	end
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isStunned(): boolean
	local stunnedUntil = player:GetAttribute("StunnedUntil")
	return type(stunnedUntil) == "number" and now() < stunnedUntil
end

local function isDowned(): boolean
	return player:GetAttribute("Downed") == true
end

-- Locks locomotion during the wipe-revive countdown and on the defeat screen so a living character
-- (e.g. downed at 1 HP or admin-forced defeat) can never walk around behind the modal.
local function isMovementLockedByRunState(): boolean
	local world = workspace:FindFirstChild("World")
	if not world then
		return false
	end
	if world:GetAttribute("WipeReviveActive") == true then
		return true
	end
	return world:GetAttribute("RunState") == "defeat"
end

local function isActionBlocked(): boolean
	return isDowned()
		or player:GetAttribute("Grabbed") == true
		or player:GetAttribute("OverDriveCharging") == true
		or blocking
		or player:GetAttribute("Blocking") == true
		or isStunned()
		or os.clock() < knockbackEndsAt
end

local function classId(): string?
	local current = player:GetAttribute("Class")
	return if type(current) == "string" and current ~= "" then current else nil
end

local function hasDoubleDash(): boolean
	return player:GetAttribute("HasDoubleDash") == true
end

local function cooldownMult(): number
	local v = player:GetAttribute("UpgradeCooldownMult")
	if type(v) ~= "number" or v <= 0 then
		return 1
	end
	return math.max(v, Config.MIN_COOLDOWN_MULTIPLIER)
end

local function abilitySlotInfo(slot: number): (string?, number)
	local attr = player:GetAttribute(`AbilitySlot{slot}`)
	if type(attr) == "string" and attr ~= "" then
		local lv = player:GetAttribute(`AbilityLevel{slot}`)
		return attr, if type(lv) == "number" and lv >= 1 then math.floor(lv) else 1
	end
	local legacy = Classes.abilityAt(classId(), slot)
	return legacy, if legacy then 1 else 0
end

local function effectiveCooldown(baseCooldown: number, level: number): number
	local _, lvCd = UpgradePool.levelMultipliers(math.max(level, 1))
	return math.max(baseCooldown * lvCd * cooldownMult(), 0.35)
end

-- Matches RunService.isPaused(): blocks combat inputs while in the Hub, while downed in co-op,
-- or on the pre-run / end-of-run screens, while allowing full combat during `"fighting"` and `"transition"`.
local function isChoosingClass(): boolean
	if player:GetAttribute("Downed") == true then
		return true
	end
	local world = workspace:FindFirstChild("World")
	if world and world:GetAttribute("WipeReviveActive") == true then
		return true
	end
	if world and world:GetAttribute("ServerMode") == "hub" then
		return true
	end
	local runState = world and world:GetAttribute("RunState")
	if type(runState) == "string" then
		return runState ~= "fighting" and runState ~= "transition"
	end
	return true
end

-- True when a desktop mouse click lands on an active GuiButton (e.g. ability actuator or menu
-- button) so clicking UI never also fires a basic attack or starts charging a heavy attack.
local function pointerOverGuiButton(input: InputObject?): boolean
	if not input or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return false
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	for _, guiObj in ipairs(playerGui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y)) do
		if guiObj:IsA("GuiButton") and guiObj.Visible and guiObj.Active then
			return true
		end
	end
	return false
end

local function body(): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil, nil
	end
	return root, humanoid
end

local function ready(predicted: number, attribute: string): boolean
	local t = now()
	local confirmed = player:GetAttribute(attribute)
	return t >= predicted and (type(confirmed) ~= "number" or t >= confirmed)
end

-- Snapshots every living enemy body in `World.Enemies` as flat targets for `Melee.pickTarget`.
local function enemyTargets(): ({ Melee.Target }, { BasePart })
	local targets: { Melee.Target } = {}
	local bodies: { BasePart } = {}
	local world = workspace:FindFirstChild("World")
	local enemies = world and world:FindFirstChild("Enemies")
	if not enemies then
		return targets, bodies
	end
	for _, model in ipairs(enemies:GetChildren()) do
		local enemyBody = model:FindFirstChild("Body")
		if enemyBody and enemyBody:IsA("BasePart") then
			local radius = math.max(enemyBody.Size.X, enemyBody.Size.Z) / 2
			table.insert(targets, { position = enemyBody.Position, radius = radius })
			table.insert(bodies, enemyBody)
		end
	end
	return targets, bodies
end

-- Resolves the attack/ability target: keeps `lockedTarget` while neutral (`moveDir == nil`) or
-- steering in its general direction (`TARGET_LOCK_CONE`); steering any other direction drops the
-- lock immediately and picks a new target in `moveDir` (or ends the lock if none is there).
local function selectTarget(
	root: BasePart,
	moveDir: Vector3?,
	fallbackFacing: Vector3,
	clock: number
): (Melee.TargetPick?, BasePart?)
	local targets, bodies = enemyTargets()
	local preferredIndex: number? = nil
	local lockAlive = activeAction ~= nil or (clock - lastEngageAt <= Config.TARGET_LOCK_DURATION)
	if lockedTarget and lockAlive and lockedTarget:IsDescendantOf(workspace) then
		preferredIndex = table.find(bodies, lockedTarget)
	end
	local assistRange = if Classes.isRanged(classId()) then Config.STAFF_AIM_ASSIST_RANGE else Config.AIM_ASSIST_RANGE
	local hasMoveInput = moveDir ~= nil
	local facing = moveDir or fallbackFacing
	local pick = Melee.pickTarget({
		origin = root.Position,
		facing = facing,
		targets = targets,
		range = assistRange,
		cone = Config.AIM_ASSIST_CONE,
		angleWeight = Config.AIM_ASSIST_ANGLE_WEIGHT,
		preferredIndex = preferredIndex,
		lockCone = Config.TARGET_LOCK_CONE,
		hasMoveInput = hasMoveInput,
	})
	local targetBody: BasePart? = if pick then bodies[pick.index] else nil
	return pick, targetBody
end

local function currentPhase(clock: number): CombatState.Phase
	if isDowned() or isMovementLockedByRunState() then
		return "downed"
	end
	if player:GetAttribute("Grabbed") == true then
		return "grabbed"
	end
	if clock < knockbackEndsAt then
		return "knockback"
	end
	if isStunned() then
		return "stunned"
	end
	if activeDash ~= nil or clock < dashEndsAt then
		return "dash"
	end
	if blocking or player:GetAttribute("Blocking") == true then
		return "guard"
	end
	if
		chargingHeavy
		or player:GetAttribute("ChargingHeavy") == true
		or player:GetAttribute("OverDriveCharging") == true
	then
		return "charge"
	end
	if activeLunge ~= nil then
		return "lunge"
	end
	if activeAction ~= nil then
		if clock < activeAction.hitstopEndsAt then
			return "hitstop"
		end
		if clock < activeAction.activeAt then
			return "startup"
		end
		if clock < activeAction.baseCancelAt then
			return if activeAction.isMeleeSwing then "active" else "ability"
		end
		return "recovery"
	end
	if clock < parryCounterEndsAt then
		return "parryCounter"
	end
	return "locomotion"
end

-- Reused per-frame scratch tables for `RenderStepped` movement-policy and soft-lock queries so
-- the 60 fps combat loop allocates zero tables per frame.
local walkSpeedCtx: Defense.WalkSpeedContext = {
	baseSpeed = 0,
	now = 0,
	speedBuffUntil = 0,
	speedMultiplier = Config.BUFF_SPEED_MULTIPLIER,
	blocking = false,
	blockMultiplier = Config.BLOCK_MOVE_MULTIPLIER,
	grabbed = false,
	charging = false,
	chargeMultiplier = 1,
	stunned = false,
	attackLocked = false,
}

local lockQuery: Melee.LockQuery = {
	origin = Vector3.zero,
	targetPosition = Vector3.zero,
	targetRadius = 0,
	moveInput = nil,
	maxRange = Config.TARGET_LOCK_BREAK_RANGE,
	lockCone = Config.TARGET_LOCK_CONE,
}

-- Enforces `CombatState.movementPolicy` on the local Humanoid every frame so MoveDir never causes
-- sideways/backward skating during Startup, Active, Lunge, Hitstop, Ability, Dash, or Recovery.
-- Only exits Recovery early when `allowRecoveryMoveCancel` is explicitly true (steering away with
-- no buffered action), preventing any WalkSpeed/AutoRotate leak between combo attacks.
local function syncMovementPolicy(humanoid: Humanoid, clock: number, allowRecoveryMoveCancel: boolean?)
	local phase = currentPhase(clock)
	local canUnlockRecovery = allowRecoveryMoveCancel == true and bufferedAction == nil
	local policy = CombatState.movementPolicy(phase, canUnlockRecovery)
	if humanoid.AutoRotate ~= policy.autoRotate then
		humanoid.AutoRotate = policy.autoRotate
	end

	local t = now()
	local speedMultAttr = player:GetAttribute("UpgradeSpeedMult")
	local upgradeSpeed = if type(speedMultAttr) == "number" and speedMultAttr > 0 then speedMultAttr else 1
	local class = Classes.get(classId())
	local baseSpeed = (if class then class.moveSpeed else Config.MOVE_SPEED) * upgradeSpeed
	local chargingOverDrive = player:GetAttribute("OverDriveCharging") == true
	local chargingHeavyAttr = chargingHeavy or player:GetAttribute("ChargingHeavy") == true
	local chargeMult = if chargingOverDrive
		then Config.OVERDRIVE_CHARGE_MOVE_MULTIPLIER
		else Config.HEAVY_CHARGE_MOVE_MULTIPLIER
	walkSpeedCtx.baseSpeed = baseSpeed
	walkSpeedCtx.now = t
	walkSpeedCtx.speedBuffUntil = player:GetAttribute("SpeedBuffUntil")
	walkSpeedCtx.speedMultiplier = Config.BUFF_SPEED_MULTIPLIER
	walkSpeedCtx.blocking = blocking or player:GetAttribute("Blocking") == true
	walkSpeedCtx.blockMultiplier = Config.BLOCK_MOVE_MULTIPLIER
	walkSpeedCtx.grabbed = player:GetAttribute("Grabbed") == true
	walkSpeedCtx.charging = chargingOverDrive or chargingHeavyAttr
	walkSpeedCtx.chargeMultiplier = chargeMult
	walkSpeedCtx.stunned = isStunned()
	walkSpeedCtx.attackLocked = not policy.allowMoveInput
	local targetSpeed = Defense.walkSpeed(walkSpeedCtx)
	if math.abs(humanoid.WalkSpeed - targetSpeed) > 0.05 then
		humanoid.WalkSpeed = targetSpeed
	end
	local targetJump = if phase == "downed" or phase == "dead" then 0 else Config.JUMP_POWER
	if math.abs(humanoid.JumpPower - targetJump) > 0.05 then
		humanoid.JumpPower = targetJump
	end
end

type AttackStepSpec = {
	root: BasePart,
	aim: Vector3,
	distance: number,
	speed: number,
	targetBody: BasePart?,
	targetRadius: number?,
}

-- Short wall-safe forward cleave step for in-range or untargeted swings so attacking still feels
-- kinetic while WalkSpeed = 0 removes directional skating. Stops before a nearby target's sweet-spot.
local function startAttackStep(spec: AttackStepSpec)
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
	if stepDist <= 0.12 or speed <= 0 then
		return
	end

	stepToken += 1
	local myToken = stepToken
	clearStep(false)

	local move = startSafeVelocity(root, aim, speed)
	if not move then
		return
	end

	local startPos = root.Position
	local startedAt = os.clock()
	local maxDuration = (stepDist / speed) + 0.04

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if stepToken ~= myToken then
			conn:Disconnect()
			return
		end
		local currentRoot = body()
		if currentRoot ~= root then
			clearStep(false)
			return
		end
		if activeAction and os.clock() < activeAction.hitstopEndsAt then
			move.velocity.LineVelocity = 0
			return
		end
		move.velocity.LineVelocity = speed

		local traveled = Melee.distance(startPos, root.Position)
		local reachedTarget = false
		if targetBody and targetBody:IsDescendantOf(workspace) then
			local dist = Melee.distance(root.Position, targetBody.Position)
			if dist <= (targetRadius or 0) + Config.ATTACK_LUNGE_STOP_DISTANCE + 0.2 then
				reachedTarget = true
			end
		end
		if reachedTarget or traveled >= stepDist or os.clock() - startedAt >= maxDuration then
			stepToken += 1
			clearStep(true)
		end
	end)
	move.conn = conn
	activeStep = move
end

type LungeSpec = {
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

-- Tracks a horizontal `LinearVelocity` impulse toward `targetBody` (or along `aim` if untargeted)
-- on `RenderStepped`, braking and zeroing horizontal velocity the exact frame the player enters
-- sweet-spot range (`targetRadius + stopDist`) so attacks & skills never overshoot past the target.
-- When `allowMoveAbort` is true, steering beyond `LUNGE_ABORT_ANGLE` aborts the lunge cleanly
-- into the new direction instead of pulling the player back toward the old target.
local function startTrackedLunge(spec: LungeSpec): boolean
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
	if lungeDist <= 0.15 or speed <= 0 then
		onComplete(aim)
		return false
	end

	lungeToken += 1
	local myToken = lungeToken
	clearLunge()
	stepToken += 1
	clearStep(false)

	-- Bounded force with a wall-stop (startSafeVelocity); nil means already flush against a wall,
	-- so the action fires in place.
	local move = startSafeVelocity(root, aim, speed)
	if not move then
		onComplete(aim)
		return false
	end
	local velocity = move.velocity

	local startPos = root.Position
	local startedAt = os.clock()
	local maxDuration = (lungeDist / speed) + 0.05
	local currentAim = aim

	local function finish(finalDir: Vector3)
		clearLunge(true)
		local finalAim = finalDir
		if targetBody and targetBody:IsDescendantOf(workspace) then
			finalAim = Melee.flat(targetBody.Position - root.Position) or finalDir
		end
		root.CFrame = CFrame.lookAt(root.Position, root.Position + finalAim)
		onComplete(finalAim)
	end

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		if lungeToken ~= myToken then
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
				lungeToken += 1
				clearLunge(true)
				lockedTarget = nil
				local clock = os.clock()
				local newPick, newBody = selectTarget(root, moveDir, moveDir, clock)
				local newAim = if newPick then newPick.direction else moveDir
				local newRadius = if newPick then newPick.radius else 0
				lockedTarget = newBody
				lastEngageAt = if newBody then clock else -math.huge
				root.CFrame = CFrame.lookAt(root.Position, root.Position + newAim)
				if onAbort then
					onAbort(newAim, newBody, newRadius)
				else
					onComplete(newAim)
				end
				return
			end
		end

		local elapsed = os.clock() - startedAt
		local traveled = Melee.distance(startPos, root.Position)
		local reachedSweetSpot = false

		-- IsDescendantOf(workspace) rather than .Parent: server Destroy() leaves client child
		-- pointers intact (see docs/roblox-gotchas.md).
		if targetBody and targetBody:IsDescendantOf(workspace) then
			local toTarget =
				Vector3.new(targetBody.Position.X - root.Position.X, 0, targetBody.Position.Z - root.Position.Z)
			local dist = toTarget.Magnitude
			if dist > 1e-3 then
				currentAim = toTarget / dist
			end
			local sweetSpot = targetRadius + stopDist
			-- Tight lookahead brakes right inside close melee sweet-spot without stopping too early.
			local lookahead = speed * math.min(dt, 0.02) * 0.35
			if dist <= sweetSpot + lookahead then
				reachedSweetSpot = true
			else
				velocity.LineDirection = currentAim
				move.direction = currentAim
				root.CFrame = CFrame.lookAt(root.Position, root.Position + currentAim)
			end
		end

		if reachedSweetSpot or traveled >= lungeDist or elapsed >= maxDuration then
			finish(currentAim)
		end
	end)

	move.conn = conn
	move.onWall = function()
		finish(currentAim)
	end
	activeLunge = move
	return true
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

	startupToken += 1
	local myToken = startupToken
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
		if startupToken ~= myToken then
			conn:Disconnect()
			return
		end
		local currentRoot, currentHumanoid = body()
		if
			currentRoot ~= root
			or not currentHumanoid
			or isDowned()
			or blocking
			or player:GetAttribute("Blocking") == true
			or player:GetAttribute("Grabbed") == true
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

local function attack()
	if isChoosingClass() then
		return
	end
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	-- While held by a grabber, every Attack press (click / X / R2 / touch button) feeds the
	-- escape struggle instead of launching a melee swing.
	if player:GetAttribute("Grabbed") == true then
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
	local minInterval =
		Melee.attackInterval(comboStep, Config.COMBO_HITS, Config.ATTACK_INTERVAL, Config.ATTACK_FINISHER_INTERVAL)
	local sinceSwing = clock - lastSwingAt
	if sinceSwing < minInterval then
		if minInterval - sinceSwing <= Config.COMBO_INPUT_BUFFER then
			bufferedAction = { kind = "attack", expiresAt = lastSwingAt + minInterval + 0.08 }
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
	local ranged = Classes.isRanged(classId())

	parryCounterEndsAt = 0
	comboStep = Melee.nextStep(comboStep, lastSwingAt, clock, Config.COMBO_HITS, Config.COMBO_WINDOW)
	local step = comboStep
	local isFinisher = step >= Config.COMBO_HITS
	local startupSeconds = if isFinisher then Config.ATTACK_FINISHER_STARTUP_SECONDS else Config.ATTACK_STARTUP_SECONDS
	local stepDistance = if isFinisher then Config.ATTACK_FINISHER_STEP_DISTANCE else Config.ATTACK_STEP_DISTANCE
	lockedTarget = targetBody
	lastEngageAt = if targetBody then clock else -math.huge
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	syncMovementPolicy(humanoid, clock)

	if ranged then
		lastSwingAt = clock
		recordAction({
			actionName = "attack",
			step = step,
			startedAt = clock,
			startupSeconds = 0,
			useWhiffPenalty = false,
			aimDir = aim,
		})
		Effects.staffAttack(root, aim, step)
		Remotes.Attack:FireServer(aim)
		return
	end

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
				lastSwingAt = startedAt
				recordAction({
					actionName = "attack",
					step = step,
					startedAt = startedAt,
					startupSeconds = windupDur,
					useWhiffPenalty = true,
					aimDir = swingAim,
				})
				if not didLunge then
					Effects.attackWindup(step)
				end
			end,
			onActive = function(finalAim: Vector3)
				local swingClock = os.clock()
				if swingTarget and swingTarget:IsDescendantOf(workspace) then
					lastEngageAt = swingClock
				end
				if activeAction then
					activeAction.aimDir = finalAim
				end
				Effects.slash(root, finalAim, step, true)
				Remotes.Attack:FireServer(finalAim)
			end,
		})
	end

	if pick and targetBody and clock >= dashEndsAt then
		local dist = Melee.distance(root.Position, targetBody.Position)
		local willLunge = Melee.lungeDistance(
			dist,
			targetRadius,
			Config.ATTACK_LUNGE_STOP_DISTANCE,
			Config.ATTACK_LUNGE_MAX_DISTANCE
		) > 0.15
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
			return
		end
	end

	runSwing(aim, targetBody, targetRadius, true)
end

local function releaseHeavyAttack()
	chargingHeavy = false
	attackHeld = false
	chargeToken += 1
	Effects.stopCharge()

	if
		isDowned()
		or player:GetAttribute("Grabbed") == true
		or blocking
		or player:GetAttribute("Blocking") == true
		or isStunned()
		or os.clock() < knockbackEndsAt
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
	local currentClass = classId()
	local ranged = Classes.isRanged(currentClass)

	comboStep = 0
	bufferedAction = nil
	heavyReadyAt = now() + Config.HEAVY_ATTACK_COOLDOWN
	lockedTarget = targetBody
	lastEngageAt = if targetBody then clock else -math.huge
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)

	local function runHeavy(heavyAim: Vector3, heavyTarget: BasePart?, heavyRadius: number, allowStep: boolean)
		local windupDur = if allowStep
			then Config.HEAVY_ATTACK_STARTUP_SECONDS
			else Config.ATTACK_POST_LUNGE_SETTLE_SECONDS
		beginMeleeStartup({
			root = root,
			initialAim = heavyAim,
			startupSeconds = windupDur,
			stepDistance = Config.HEAVY_ATTACK_STEP_DISTANCE,
			targetBody = heavyTarget,
			targetRadius = heavyRadius,
			allowStep = allowStep and not ranged,
			onStart = function(startedAt: number)
				lastSwingAt = startedAt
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
					lastEngageAt = doneClock
				end
				if activeAction then
					activeAction.aimDir = finalAim
				end
				Effects.heavyAttack(root, finalAim, currentClass, true)
				Remotes.HeavyAttack:FireServer(finalAim)
			end,
		})
	end

	if not ranged and pick and targetBody and clock >= dashEndsAt then
		startTrackedLunge({
			root = root,
			targetBody = targetBody,
			targetRadius = targetRadius,
			aim = aim,
			maxDist = Config.HEAVY_ATTACK_LUNGE_MAX_DISTANCE,
			stopDist = Config.ATTACK_LUNGE_STOP_DISTANCE,
			speed = Config.ATTACK_LUNGE_SPEED,
			onComplete = function(finalAim: Vector3)
				runHeavy(finalAim, targetBody, targetRadius, false)
			end,
			allowMoveAbort = true,
			onAbort = function(abortAim: Vector3, abortBody: BasePart?, abortRadius: number)
				runHeavy(abortAim, abortBody, abortRadius, true)
			end,
		})
	else
		runHeavy(aim, targetBody, targetRadius, not ranged)
	end
end

local function beginAttackHold()
	if attackHeld or isChoosingClass() then
		return
	end
	attack()
	if
		player:GetAttribute("Grabbed") == true
		or blocking
		or player:GetAttribute("Blocking") == true
		or isStunned()
		or os.clock() < knockbackEndsAt
	then
		return
	end
	if not ready(heavyReadyAt, "HeavyReadyAt") then
		return
	end
	local root = body()
	if not root then
		return
	end

	chargeToken += 1
	local myToken = chargeToken
	attackHeld = true

	-- Keep normal combo taps instant on Begin; holding past HEAVY_CHARGE_DELAY transitions cleanly
	-- into Heavy Charge once any in-flight lunge/swing reaches cancelAt, and auto-fires at 2 s.
	local function enterCharge()
		if chargeToken ~= myToken or not attackHeld then
			return
		end
		if
			isDowned()
			or player:GetAttribute("Grabbed") == true
			or blocking
			or player:GetAttribute("Blocking") == true
			or isStunned()
			or os.clock() < knockbackEndsAt
		then
			cancelHeavyCharge(false)
			return
		end
		local currentRoot = body()
		if not currentRoot or not ready(heavyReadyAt, "HeavyReadyAt") then
			cancelHeavyCharge(false)
			return
		end
		local clock = os.clock()
		if activeLunge or (activeAction and clock < activeAction.baseCancelAt) then
			task.delay(0.03, enterCharge)
			return
		end

		chargingHeavy = true
		activeAction = nil
		bufferedAction = nil
		Effects.startCharge(currentRoot, classId())
		Remotes.HeavyCharge:FireServer(true)

		local chargeMultAttr = player:GetAttribute("UpgradeHeavyChargeMult")
		local chargeMult = if type(chargeMultAttr) == "number" and chargeMultAttr > 0
			then math.max(chargeMultAttr, Config.MIN_HEAVY_CHARGE_MULT or 0.45)
			else 1
		local remaining = math.max(Config.HEAVY_CHARGE_SECONDS * chargeMult - Config.HEAVY_CHARGE_DELAY, 0)
		task.delay(remaining, function()
			if chargeToken ~= myToken or not chargingHeavy then
				return
			end
			releaseHeavyAttack()
		end)
	end

	task.delay(Config.HEAVY_CHARGE_DELAY, enterCharge)
end

local function dash()
	if isChoosingClass() or player:GetAttribute("Grabbed") == true or isStunned() or os.clock() < knockbackEndsAt then
		return
	end
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end
	local clock = os.clock()
	-- Small guard so a rapid double-tap chains smoothly instead of overlapping two dashes on the same frame.
	if clock - lastDashAt < Config.DASH_DURATION * 0.72 then
		return
	end
	local t = now()
	local maxCharges = Drops.maxDashCharges(player:GetAttribute("SpeedBuffUntil"), t, hasDoubleDash())
	local swiftMult = if player:GetAttribute("HasSwiftDash") == true
		then (Config.SWIFT_DASH_COOLDOWN_MULT or 0.75)
		else 1
	local dashCooldown = math.max(Config.DASH_COOLDOWN * cooldownMult() * swiftMult, 0.28)
	local allowed, nextCharges, nextRechargeAt =
		Drops.consumeDash(dashCharges, dashRechargeAt, maxCharges, t, dashCooldown, 0)
	if not allowed then
		return
	end
	local direction = Melee.flat(humanoid.MoveDirection) or Melee.flat(root.CFrame.LookVector)
	if not direction then
		return
	end
	interruptCombatState({ notifyServerCharge = true, clearLock = false })
	dashCharges = nextCharges
	dashRechargeAt = nextRechargeAt
	lastDashAt = clock
	dashEndsAt = clock + Config.DASH_DURATION
	recordAction({
		actionName = "dash",
		startedAt = clock,
		startupSeconds = 0,
		useWhiffPenalty = false,
	})

	-- Bounded-force horizontal dash monitored every Heartbeat: cancels cleanly on wall/pillar
	-- contact so slamming into an obstacle never flings the player upward or out of the room.
	dashToken += 1
	local myDashToken = dashToken
	local dashDist = Config.DASH_DISTANCE
		* (if player:GetAttribute("HasDashBoost") == true then (Config.DASH_BOOST_DISTANCE_MULT or 1.25) else 1)
	activeDash = startSafeVelocity(root, direction, dashDist / Config.DASH_DURATION)
	task.delay(Config.DASH_DURATION, function()
		if dashToken == myDashToken then
			clearDash(false)
		end
	end)

	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
	syncMovementPolicy(humanoid, clock)
	Effects.dash(root)
	Remotes.Dash:FireServer()
end

type AbilityCastSpec = {
	kind: BufferedKind,
	predictedReadyAt: number,
	readyAttribute: string,
	requireFacing: boolean,
	clearMotion: ("none" | "soft" | "hard")?,
	engageBonusDuration: number?,
}

type PreparedCast = {
	root: BasePart,
	humanoid: Humanoid,
	clock: number,
	pick: Melee.TargetPick?,
	targetBody: BasePart?,
	aim: Vector3?,
	slotLevel: number,
}

-- Shared prelude for offensive abilities (`spin`, `stinger`, `overDrive`, `castClassAbility`):
-- validates CC/cooldown/cancel-window, resolves aim & soft-lock target, clears conflicting charge
-- or motion per caller options, and returns the prepared cast context (or nil if blocked/buffered).
local function prepareAbilityCast(spec: AbilityCastSpec): PreparedCast?
	if isActionBlocked() then
		return nil
	end
	local root, humanoid = body()
	if not root or not humanoid or not ready(spec.predictedReadyAt, spec.readyAttribute) then
		return nil
	end
	local clock = os.clock()
	if not canStartOffensiveAction(clock, spec.kind) then
		return nil
	end

	local moveDir = Melee.flat(humanoid.MoveDirection)
	local fallbackFacing = Melee.flat(root.CFrame.LookVector)
	local facing = moveDir or fallbackFacing
	if spec.requireFacing and (not facing or not fallbackFacing) then
		return nil
	end

	local pick: Melee.TargetPick? = nil
	local targetBody: BasePart? = nil
	if facing and fallbackFacing then
		pick, targetBody = selectTarget(root, moveDir, fallbackFacing, clock)
	end
	local aim = if pick then pick.direction else facing

	cancelHeavyCharge(true)
	if spec.clearMotion == "hard" then
		clearAllMotion(true)
	elseif spec.clearMotion == "soft" then
		clearAllMotion(false)
	end
	parryCounterEndsAt = 0
	if facing and fallbackFacing then
		lockedTarget = targetBody
		lastEngageAt = if targetBody then clock + (spec.engageBonusDuration or 0) else -math.huge
	end
	local _, slotLevel = abilitySlotInfo(AbilityStore.current())

	return {
		root = root,
		humanoid = humanoid,
		clock = clock,
		pick = pick,
		targetBody = targetBody,
		aim = aim,
		slotLevel = slotLevel,
	}
end

local function spin()
	local cast = prepareAbilityCast({
		kind = "spin",
		predictedReadyAt = spinReadyAt,
		readyAttribute = "SpinReadyAt",
		requireFacing = false,
		clearMotion = "none",
	})
	if not cast then
		return
	end
	local root, clock, pick, targetBody, aim = cast.root, cast.clock, cast.pick, cast.targetBody, cast.aim

	if aim then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	end
	spinReadyAt = now() + effectiveCooldown(Config.SPIN_COOLDOWN, cast.slotLevel)

	local function fireSpin()
		local spinClock = os.clock()
		if targetBody and targetBody:IsDescendantOf(workspace) then
			lastEngageAt = spinClock
		end
		recordAction({
			actionName = "spin",
			startedAt = spinClock,
			startupSeconds = 0,
			useWhiffPenalty = true,
			aimDir = aim,
		})
		Effects.spin(root)
		Remotes.Spin:FireServer()
	end

	if pick and targetBody and aim and clock >= dashEndsAt then
		startTrackedLunge({
			root = root,
			targetBody = targetBody,
			targetRadius = pick.radius,
			aim = aim,
			maxDist = Config.SPIN_LUNGE_MAX_DISTANCE,
			stopDist = Config.ATTACK_LUNGE_STOP_DISTANCE,
			speed = Config.ATTACK_LUNGE_SPEED,
			onComplete = function()
				fireSpin()
			end,
			allowMoveAbort = true,
			onAbort = function()
				fireSpin()
			end,
		})
	else
		fireSpin()
	end
end

local function stinger()
	local cast = prepareAbilityCast({
		kind = "stinger",
		predictedReadyAt = stingerReadyAt,
		readyAttribute = "StingerReadyAt",
		requireFacing = true,
		clearMotion = "soft",
		engageBonusDuration = Config.STINGER_DURATION,
	})
	if not cast or not cast.aim then
		return
	end
	local root, humanoid, clock, pick, targetBody, aim =
		cast.root, cast.humanoid, cast.clock, cast.pick, cast.targetBody, cast.aim

	stingerReadyAt = now() + effectiveCooldown(Config.STINGER_COOLDOWN, cast.slotLevel)
	dashEndsAt = clock + Config.STINGER_DURATION
	recordAction({
		actionName = "stinger",
		startedAt = clock,
		startupSeconds = 0,
		useWhiffPenalty = true,
		aimDir = aim,
	})

	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	syncMovementPolicy(humanoid, clock)
	Effects.stinger(root, aim, true)
	Remotes.Stinger:FireServer(aim)

	-- Explosive horizontal piercing thrust (DMC Stinger): brakes cleanly right in sweet-spot
	-- range before a locked target so recovery can cancel straight into combos/skills, or travels
	-- full distance when untargeted.
	local stingerSpeed = Config.STINGER_DISTANCE / math.max(Config.STINGER_DURATION, 0.05)
	startTrackedLunge({
		root = root,
		targetBody = targetBody,
		targetRadius = if pick then pick.radius else 0,
		aim = aim,
		maxDist = Config.STINGER_DISTANCE,
		stopDist = Config.STINGER_STOP_DISTANCE,
		speed = stingerSpeed,
		onComplete = function()
			dashEndsAt = os.clock()
			if targetBody and targetBody:IsDescendantOf(workspace) then
				lastEngageAt = os.clock()
			end
		end,
		allowMoveAbort = false,
	})
end

local function overDrive()
	local cast = prepareAbilityCast({
		kind = "overDrive",
		predictedReadyAt = overDriveReadyAt,
		readyAttribute = "OverDriveReadyAt",
		requireFacing = true,
		clearMotion = "hard",
	})
	if not cast or not cast.aim then
		return
	end
	local root, clock, aim = cast.root, cast.clock, cast.aim

	overDriveReadyAt = now() + effectiveCooldown(Config.OVERDRIVE_COOLDOWN, cast.slotLevel)

	local waveSpec = Config.ANIMATIONS.overdriveWave
	local finalWaveAt = clock
		+ Config.OVERDRIVE_CHARGE_SECONDS
		+ Config.OVERDRIVE_WAVE_INTERVAL * (Config.OVERDRIVE_WAVES - 1)
	local baseCancelAt = finalWaveAt + waveSpec.cancelAt
	activeAction = {
		key = "overdriveWave",
		startedAt = clock,
		activeAt = clock + Config.OVERDRIVE_CHARGE_SECONDS,
		baseCancelAt = baseCancelAt,
		cancelAt = baseCancelAt,
		moveCancelAt = baseCancelAt + Config.ATTACK_MOVE_CANCEL_OFFSET,
		endsAt = finalWaveAt + waveSpec.duration,
		hitConfirmed = true,
		hitstopEndsAt = 0,
		isMeleeSwing = false,
		aimDir = aim,
	}

	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	Remotes.OverDrive:FireServer(aim)
end

local CLASS_ABILITY_ANIM: { [string]: { action: string, step: number? } } = {
	taunt = { action = "taunt" },
	bulwark = { action = "bulwark" },
	execute = { action = "attack", step = Config.COMBO_HITS },
	healPulse = { action = "healPulse" },
	protectField = { action = "protectField" },
	shockwave = { action = "shockwave" },
}

-- Every ability that came with the classes: now unified with the combat state machine so it
-- respects input buffering, clears active lunges/steps, locks MoveDir during commit, and enters
-- cancelable recovery cleanly.
local function castClassAbility(abilityId: string)
	local ability = Config.ABILITIES[abilityId]
	if not ability then
		return
	end
	local cast = prepareAbilityCast({
		kind = abilityId,
		predictedReadyAt = classAbilityReadyAt[abilityId] or 0,
		readyAttribute = ability.readyAttribute,
		requireFacing = true,
		clearMotion = "hard",
	})
	if not cast or not cast.aim then
		return
	end
	local root, humanoid, clock, aim = cast.root, cast.humanoid, cast.clock, cast.aim

	classAbilityReadyAt[abilityId] = now() + effectiveCooldown(ability.cooldown, cast.slotLevel)
	local animInfo = CLASS_ABILITY_ANIM[abilityId]
	recordAction({
		actionName = if animInfo then animInfo.action else abilityId,
		step = if animInfo then animInfo.step else nil,
		startedAt = clock,
		startupSeconds = 0,
		useWhiffPenalty = false,
		aimDir = aim,
	})
	root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	syncMovementPolicy(humanoid, clock)
	Effects.classAbilityLocal(abilityId)
	Remotes.UseAbility:FireServer(abilityId, aim)
end

local function selectAbilitySlot(slot: number)
	AbilityStore.select(slot)
end

-- The selected slot's ability from the player's drafted run slots (`AbilitySlot1..3`).
local function useActiveAbility()
	if isChoosingClass() then
		return
	end
	local abilityId = abilitySlotInfo(AbilityStore.current())
	if abilityId == "spin" then
		spin()
	elseif abilityId == "stinger" then
		stinger()
	elseif abilityId == "overdrive" then
		overDrive()
	elseif abilityId then
		castClassAbility(abilityId)
	end
end

-- Selects `slot` and fires whatever the player's class has in it (the HUD's touch actuators).
local function castAbilitySlot(slot: number)
	AbilityStore.select(slot)
	useActiveAbility()
end

local function setBlock(active: boolean)
	if active then
		if
			isChoosingClass()
			or blocking
			or player:GetAttribute("Grabbed") == true
			or player:GetAttribute("OverDriveCharging") == true
			or isStunned()
			or os.clock() < knockbackEndsAt
		then
			return
		end
		local root, humanoid = body()
		if not root or not humanoid or not ready(blockReadyAt, "BlockReadyAt") then
			return
		end
		interruptCombatState({ notifyServerCharge = true, clearBlocking = false, clearLock = false })
		blocking = true
		syncMovementPolicy(humanoid, os.clock())
		Remotes.Block:FireServer(true)
	else
		if not blocking and player:GetAttribute("Blocking") ~= true then
			return
		end
		blocking = false
		blockReadyAt = now() + Config.BLOCK_COOLDOWN
		Remotes.Block:FireServer(false)
	end
end

local ACTIONS = {
	Dash = {
		run = dash,
		title = "Dash",
		inputs = { Enum.KeyCode.LeftShift, Enum.KeyCode.Q, Enum.KeyCode.ButtonB, Enum.KeyCode.ButtonL2 },
	},
	Ability = {
		run = useActiveAbility,
		title = "Habilidad",
		inputs = { Enum.KeyCode.E, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonR1 },
	},
}

local ABILITY_SLOT_BINDINGS: { { name: string, key: Enum.KeyCode, run: () -> () } } = {
	{
		name = "AbilitySlot1",
		key = Enum.KeyCode.One,
		run = function()
			selectAbilitySlot(1)
		end,
	},
	{
		name = "AbilitySlot2",
		key = Enum.KeyCode.Two,
		run = function()
			selectAbilitySlot(2)
		end,
	},
	{
		name = "AbilitySlot3",
		key = Enum.KeyCode.Three,
		run = function()
			selectAbilitySlot(3)
		end,
	},
	{
		name = "AbilityCyclePrev",
		key = Enum.KeyCode.DPadLeft,
		run = function()
			AbilityStore.cycle(-1)
		end,
	},
	{
		name = "AbilityCycleNext",
		key = Enum.KeyCode.DPadRight,
		run = function()
			AbilityStore.cycle(1)
		end,
	},
}

local ATTACK_INPUTS = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonR2 }
local BLOCK_INPUTS = { Enum.UserInputType.MouseButton2, Enum.KeyCode.F, Enum.KeyCode.ButtonL1 }

local function bindInputs()
	for name, action in pairs(ACTIONS) do
		-- `createTouchButton = false`: mobile touch buttons are rendered by CombatHud's machined
		-- radial Hazard Arc (docs/ui-design-system.md) and call the public hooks below directly.
		ContextActionService:BindActionAtPriority(name, function(_, state: Enum.UserInputState)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			action.run()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, table.unpack(action.inputs))
	end

	-- Switch active swordsman ability with keys 1, 2, 3 (and gamepad D-pad left/right).
	for _, binding in ipairs(ABILITY_SLOT_BINDINGS) do
		ContextActionService:BindActionAtPriority(binding.name, function(_, state: Enum.UserInputState)
			if state ~= Enum.UserInputState.Begin then
				return Enum.ContextActionResult.Pass
			end
			binding.run()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, binding.key)
	end

	-- Attack: tap fires the basic combo immediately; holding continuously for HEAVY_CHARGE_SECONDS
	-- (2 s) charges and unleashes the Heavy Attack. Releasing early cancels the charge cleanly.
	ContextActionService:BindActionAtPriority("Attack", function(_, state: Enum.UserInputState, input: InputObject)
		if state == Enum.UserInputState.Begin then
			if pointerOverGuiButton(input) then
				return Enum.ContextActionResult.Pass
			end
			beginAttackHold()
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			cancelHeavyCharge(true)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(ATTACK_INPUTS))

	-- Hold-to-block action: Begin raises guard (and opens the Parry window), End/Cancel lowers it.
	ContextActionService:BindActionAtPriority("Block", function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			setBlock(true)
			return Enum.ContextActionResult.Sink
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			setBlock(false)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(BLOCK_INPUTS))
end

local function bindStatusListeners()
	-- A new class means a new kit: back to slot 1, with its name on the touch button.
	player:GetAttributeChangedSignal("Class"):Connect(function()
		table.clear(classAbilityReadyAt)
		AbilityStore.reset()
	end)

	-- Clear local charge visuals and ALL active motion immediately on Grab, Stun, or heavy-hit
	-- server charge cancellation.
	player:GetAttributeChangedSignal("ChargingHeavy"):Connect(function()
		if player:GetAttribute("ChargingHeavy") ~= true and chargingHeavy then
			cancelHeavyCharge(false)
		end
	end)
	player:GetAttributeChangedSignal("Grabbed"):Connect(function()
		if player:GetAttribute("Grabbed") == true then
			interruptCombatState()
		end
	end)
	player:GetAttributeChangedSignal("StunnedUntil"):Connect(function()
		if isStunned() then
			interruptCombatState()
		end
	end)
	player:GetAttributeChangedSignal("Downed"):Connect(function()
		if isDowned() then
			interruptCombatState()
			local _, humanoid = body()
			if humanoid then
				syncMovementPolicy(humanoid, os.clock(), false)
			end
		end
	end)

	-- Grant bonus dash charges immediately when picking up a Speed Buff drop or Double Dash passive,
	-- and clamp downward cleanly when a temporary buff expires or a fresh run resets passives.
	local function syncBonusDashCharges()
		local t = now()
		local maxCharges = Drops.maxDashCharges(player:GetAttribute("SpeedBuffUntil"), t, hasDoubleDash())
		if maxCharges >= 2 and dashCharges < maxCharges then
			dashCharges = maxCharges
			dashRechargeAt = 0
		elseif dashCharges > maxCharges then
			dashCharges = maxCharges
		end
	end
	player:GetAttributeChangedSignal("SpeedBuffUntil"):Connect(syncBonusDashCharges)
	player:GetAttributeChangedSignal("HasDoubleDash"):Connect(syncBonusDashCharges)

	-- Auto-focus a newly drafted ability slot whenever the currently selected slot is empty, and
	-- clear any stale local cooldown for a freshly equipped/replaced ability.
	local function onAbilitySlotChanged(slot: number)
		local id = player:GetAttribute(`AbilitySlot{slot}`)
		if type(id) == "string" and id ~= "" then
			if id == "spin" then
				spinReadyAt = 0
			elseif id == "stinger" then
				stingerReadyAt = 0
			elseif id == "overdrive" then
				overDriveReadyAt = 0
			else
				classAbilityReadyAt[id] = nil
			end
			if abilitySlotInfo(AbilityStore.current()) == nil then
				AbilityStore.select(slot)
			end
		end
	end
	for slot = 1, Config.ABILITY_SLOTS do
		player:GetAttributeChangedSignal(`AbilitySlot{slot}`):Connect(function()
			onAbilitySlotChanged(slot)
		end)
	end
end

-- Server-confirmed impact feedback: hitstop freeze, hit-confirm cancelAt upgrade, kill
-- auto-retargeting, parry counter window, and Paso Fantasma unparried flinch interrupt.
local function onCombatVfx(kind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	if kind == "hitConfirm" then
		local tier: CombatState.HitTier = if arg1 == "heavy" or arg1 == "medium" then arg1 else "light"
		local hitPos = if typeof(arg2) == "Vector3" then arg2 else nil
		local anyKilled = arg3 == true
		local allArmored = arg4 == true
		local duration, shake = CombatState.hitstopSpec(tier, allArmored)
		local firstImpact = not (activeAction and activeAction.hitConfirmed)
		if hitPos then
			Effects.hitSpark(hitPos, tier, allArmored)
		end
		if firstImpact then
			PlayerAnimator.hitstop(duration)
			if shakeCamera then
				shakeCamera(shake, duration + 0.06)
			end
		end
		if activeAction then
			activeAction.hitConfirmed = true
			activeAction.cancelAt = CombatState.effectiveCancelAt(activeAction.baseCancelAt, true)
			activeAction.moveCancelAt = activeAction.cancelAt + Config.ATTACK_MOVE_CANCEL_OFFSET
			if firstImpact then
				activeAction.hitstopEndsAt = math.max(activeAction.hitstopEndsAt, os.clock() + duration)
			end
		end
		if anyKilled and (not lockedTarget or not lockedTarget:IsDescendantOf(workspace)) then
			lockedTarget = nil
			Effects.updateLockIndicator(nil)
		end
	elseif kind == "parryConfirm" then
		local clock = os.clock()
		parryCounterCancelAt = clock + Config.PARRY_COUNTER_CANCEL_AT
		parryCounterEndsAt = clock + Config.ANIMATIONS.parry.duration
		if shakeCamera then
			shakeCamera(0.6, 0.1)
		end
	elseif kind == "parryOnlyHit" then
		interruptCombatState({ clearBlocking = false, clearParry = false, clearLock = false })
	end
end

-- Double Jump passive (plans/roadmap.md VS-19): one crisp mid-air jump per ground touch on
-- Space, mobile Jump button, and gamepad ButtonA via UserInputService.JumpRequest.
local function setupDoubleJump(): (Model) -> ()
	local airJumpUsed = false
	local lastGroundJumpAt = -math.huge
	local jumpStateConn: RBXScriptConnection? = nil

	local function trackCharacterJump(character: Model)
		if jumpStateConn then
			jumpStateConn:Disconnect()
			jumpStateConn = nil
		end
		airJumpUsed = false
		lastGroundJumpAt = -math.huge
		local humanoid = character:WaitForChild("Humanoid", 5)
		if not humanoid or not humanoid:IsA("Humanoid") then
			return
		end
		jumpStateConn = humanoid.StateChanged:Connect(function(_old, newState)
			if newState == Enum.HumanoidStateType.Jumping then
				if not airJumpUsed then
					lastGroundJumpAt = os.clock()
				end
			elseif
				newState == Enum.HumanoidStateType.Landed
				or newState == Enum.HumanoidStateType.Running
				or newState == Enum.HumanoidStateType.RunningNoPhysics
				or newState == Enum.HumanoidStateType.Climbing
				or newState == Enum.HumanoidStateType.Swimming
				or newState == Enum.HumanoidStateType.Seated
			then
				airJumpUsed = false
			end
		end)
	end

	if player.Character then
		task.spawn(trackCharacterJump, player.Character)
	end

	UserInputService.JumpRequest:Connect(function()
		if
			player:GetAttribute("HasDoubleJump") ~= true
			or airJumpUsed
			or isChoosingClass()
			or player:GetAttribute("Grabbed") == true
			or isStunned()
		then
			return
		end
		local root, humanoid = body()
		if not root or not humanoid then
			return
		end
		local state = humanoid:GetState()
		local airborne = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
		if not airborne or os.clock() - lastGroundJumpAt < 0.14 then
			return
		end
		airJumpUsed = true
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, Config.DOUBLE_JUMP_POWER, vel.Z)
		humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		Effects.doubleJump(root)
	end)

	return trackCharacterJump
end

-- Returns true when `move` switched roots or hit a wall and should be cancelled by the caller
-- (unless `move.onWall` handled the wall contact directly). Also clamps upward floor rebound when
-- `clampGroundedY` is true.
local function checkActiveMoveWall(
	move: ActiveMove,
	root: BasePart,
	safeDt: number,
	maxDist: number,
	clampGroundedY: boolean
): boolean
	if move.root ~= root then
		return true
	end
	local checkDist = math.clamp(move.speed * safeDt * 1.15, 1.2, maxDist)
	if hitsWallAhead(root, move.direction, checkDist) then
		if move.onWall then
			move.onWall()
			return false
		end
		return true
	end
	if clampGroundedY and root.AssemblyLinearVelocity.Y > 6 then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(v.X, 0, v.Z)
	end
	return false
end

-- Per-frame wall-stop guard for active dashes/lunges + hard arena bounds safety clamp so
-- no physics spike can ever fling the player onto a structure or outside the room.
local function stepWallGuard(dt: number)
	local root, humanoid = body()
	if not root or not humanoid then
		return
	end

	local safeDt = math.min(dt, 1 / 30)
	local grounded = humanoid:GetState() == Enum.HumanoidStateType.Running
	if activeDash and checkActiveMoveWall(activeDash, root, safeDt, 2.6, grounded) then
		dashToken += 1
		clearDash(true)
	end
	if activeLunge and checkActiveMoveWall(activeLunge, root, safeDt, 2.6, grounded) then
		lungeToken += 1
		clearLunge(true)
	end
	if activeStep and checkActiveMoveWall(activeStep, root, safeDt, 2.2, false) then
		stepToken += 1
		clearStep(true)
	end

	-- Arena/Hub bounds safety net: if a physics glitch ever pushes the character past the room
	-- perimeter or above/below the floor shell, pull them cleanly back inside.
	local world = workspace:FindFirstChild("World")
	local inHub = world ~= nil and world:GetAttribute("ServerMode") == "hub"
	local activeSize = if inHub then Config.HUB_ROOM_SIZE else Config.ROOM_SIZE
	local halfX = activeSize.X / 2 - 1.5
	local halfZ = activeSize.Y / 2 - 1.5
	local pos = root.Position
	if math.abs(pos.X) > halfX or math.abs(pos.Z) > halfZ or pos.Y > 33 or pos.Y < -4 then
		local clamped = Waves.clamp(pos, activeSize, 3.5)
		local safe = if inHub
			then clamped
			else Waves.avoidObstacles(
				clamped,
				2.8,
				Config.getArenaObstacles(world and world:GetAttribute("ArenaModel"))
			)
		local safeY = math.clamp(pos.Y, 3.5, 22)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(safe.X, safeY, safe.Z) * root.CFrame.Rotation
	end
end

-- Per-frame DMC combat loop: fires buffered recovery-cancels on frame 1 of recovery, maintains
-- or breaks the soft target lock based on directional input, gently tracks small target recoil
-- to stay in sweet-spot range, and updates the lock-on ground ring.
local function stepCombatFrame(dt: number)
	local clock = os.clock()
	if parryCounterEndsAt > 0 and clock >= parryCounterEndsAt then
		parryCounterEndsAt = 0
	end

	local root, humanoid = body()
	if not root or not humanoid then
		if activeAction and clock >= activeAction.endsAt then
			activeAction = nil
		end
		bufferedAction = nil
		lockedTarget = nil
		Effects.updateLockIndicator(nil)
		return
	end

	if isDowned() or isMovementLockedByRunState() or player:GetAttribute("Grabbed") == true or isStunned() or clock < knockbackEndsAt then
		if isDowned() or isMovementLockedByRunState() or (activeAction and clock >= activeAction.endsAt) then
			activeAction = nil
		end
		bufferedAction = nil
		lockedTarget = nil
		syncMovementPolicy(humanoid, clock, false)
		Effects.updateLockIndicator(nil)
		return
	end

	-- 1. Fire any buffered attack or ability BEFORE expiring activeAction or unlocking
	-- WalkSpeed/AutoRotate so combo transitions never leak a single frame of locomotion.
	if bufferedAction then
		if clock > bufferedAction.expiresAt then
			bufferedAction = nil
		elseif
			not activeLunge
			and (clock >= parryCounterCancelAt or parryCounterEndsAt == 0)
			and (not activeAction or clock >= activeAction.cancelAt)
		then
			local kind = bufferedAction.kind
			local canFire = true
			if kind == "attack" then
				local minInterval = Melee.attackInterval(
					comboStep,
					Config.COMBO_HITS,
					Config.ATTACK_INTERVAL,
					Config.ATTACK_FINISHER_INTERVAL
				)
				canFire = clock - lastSwingAt >= minInterval
			end
			if canFire then
				local bufferedAbilityId = bufferedAction.abilityId
				bufferedAction = nil
				if kind == "attack" then
					attack()
				elseif kind == "spin" then
					spin()
				elseif kind == "stinger" then
					stinger()
				elseif kind == "overDrive" then
					overDrive()
				elseif kind == "ability" and bufferedAbilityId then
					castClassAbility(bufferedAbilityId)
				elseif Config.ABILITIES[kind] then
					castClassAbility(kind)
				end
			end
		end
	end

	-- 2. Only expire Recovery cleanly once it completes with no buffered move chaining out.
	if activeAction and clock >= activeAction.endsAt then
		activeAction = nil
	end

	local moveDirNow = Melee.flat(humanoid.MoveDirection)
	local brokeLockThisFrame = false

	-- 3. Soft target lock check: stay locked on neutral or general-direction input (<=60 deg),
	-- drop immediately when steering outside TARGET_LOCK_CONE.
	if lockedTarget then
		local lockTimedOut = activeAction == nil and (clock - lastEngageAt > Config.TARGET_LOCK_DURATION)
		if lockTimedOut or not lockedTarget:IsDescendantOf(workspace) then
			lockedTarget = nil
		else
			local targetRadius = math.max(lockedTarget.Size.X, lockedTarget.Size.Z) * 0.5
			if not activeLunge then
				lockQuery.origin = root.Position
				lockQuery.targetPosition = lockedTarget.Position
				lockQuery.targetRadius = targetRadius
				lockQuery.moveInput = moveDirNow
				lockQuery.maxRange = Config.TARGET_LOCK_BREAK_RANGE
				lockQuery.lockCone = Config.TARGET_LOCK_CONE
				if not Melee.shouldKeepLock(lockQuery) then
					lockedTarget = nil
					brokeLockThisFrame = moveDirNow ~= nil
				end
			end
		end
	end

	-- 4. Recovery move-cancel: ONLY an opposite/break direction (outside TARGET_LOCK_CONE of
	-- the locked enemy or swing aim) with NO buffered move unlocks WalkSpeed/AutoRotate early.
	-- Neutral or toward-target input stays 100% locked until Recovery ends or next hit chains.
	local phaseNow = currentPhase(clock)
	if activeAction and phaseNow == "recovery" and moveDirNow ~= nil then
		local steeringAway = false
		if brokeLockThisFrame then
			steeringAway = true
		elseif not lockedTarget then
			steeringAway = CombatState.isSteeringAway(activeAction.aimDir, moveDirNow, Config.TARGET_LOCK_CONE)
		end
		if
			CombatState.canMoveCancel(phaseNow, clock, activeAction.moveCancelAt, steeringAway, bufferedAction ~= nil)
		then
			activeAction = nil
			PlayerAnimator.cancelRecovery()
			phaseNow = currentPhase(clock)
		end
	end

	-- 5. Enforce WalkSpeed & AutoRotate for the resolved phase.
	syncMovementPolicy(humanoid, clock, false)

	-- 6. Gentle aerial fall damping during active melee swings so mid-air slashes stay level.
	if
		(phaseNow == "startup" or phaseNow == "active" or phaseNow == "hitstop")
		and humanoid:GetState() == Enum.HumanoidStateType.Freefall
	then
		local v = root.AssemblyLinearVelocity
		if v.Y < -Config.AIR_ATTACK_MAX_FALL_SPEED then
			root.AssemblyLinearVelocity = Vector3.new(v.X, -Config.AIR_ATTACK_MAX_FALL_SPEED, v.Z)
		end
	end

	-- 7. Continuous target-facing rotation while locked (neutral or general direction of enemy)
	-- across Startup, Active, Hitstop, and Recovery — plus gentle magnetic follow in Recovery
	-- so follow-up combo hits always rotate cleanly onto the enemy without WalkSpeed interference.
	if
		lockedTarget
		and lockedTarget:IsDescendantOf(workspace)
		and not activeLunge
		and clock >= dashEndsAt
		and not blocking
		and player:GetAttribute("Blocking") ~= true
		and (activeAction ~= nil or clock - lastEngageAt <= Config.COMBO_WINDOW)
	then
		local toTarget =
			Vector3.new(lockedTarget.Position.X - root.Position.X, 0, lockedTarget.Position.Z - root.Position.Z)
		local dist = toTarget.Magnitude
		if dist > 1e-3 then
			local dir = toTarget / dist
			local nextPos = root.Position
			if phaseNow == "recovery" and not activeStep and not Classes.isRanged(classId()) then
				local targetRadius = math.max(lockedTarget.Size.X, lockedTarget.Size.Z) * 0.5
				local sweetSpot = targetRadius + Config.ATTACK_LUNGE_STOP_DISTANCE
				if dist > sweetSpot + 0.35 and dist <= sweetSpot + Config.TARGET_LOCK_MAGNET_RANGE then
					local stepDist = math.min(dist - sweetSpot, Config.TARGET_LOCK_MAGNET_SPEED * dt)
					if not workspace:Raycast(root.Position, dir * (stepDist + 1.2), wallCastParams()) then
						nextPos = root.Position + dir * stepDist
					end
				end
			end
			root.CFrame = CFrame.lookAt(nextPos, nextPos + dir)
			if activeStep and activeStep.root == root then
				activeStep.direction = dir
				activeStep.velocity.LineDirection = dir
			end
		end
	end

	Effects.updateLockIndicator(lockedTarget)
end

local function resetLocalCombatState(resetSlot: boolean)
	interruptCombatState({ hardStop = false })
	dashEndsAt = 0
	knockbackEndsAt = 0
	parryCounterCancelAt = 0
	lastEngageAt = -math.huge
	comboStep = 0
	lastSwingAt = -math.huge
	dashCharges = Drops.maxDashCharges(nil, now(), hasDoubleDash())
	dashRechargeAt = 0
	lastDashAt = -math.huge
	spinReadyAt = 0
	stingerReadyAt = 0
	overDriveReadyAt = 0
	table.clear(classAbilityReadyAt)
	blockReadyAt = 0
	heavyReadyAt = 0
	if resetSlot then
		AbilityStore.reset()
	end
end

function CombatInput.beginAttack()
	beginAttackHold()
end

function CombatInput.endAttack()
	cancelHeavyCharge(true)
end

function CombatInput.dash()
	dash()
end

-- Fires the class ability in `slot` (1..3).
function CombatInput.castSlot(slot: number)
	castAbilitySlot(slot)
end

-- Slots 1, 2 and 3 under the names they had before the classes, when every player had Giro,
-- Stinger and Over Drive there. They fire *the slot*, whatever the class has in it.
function CombatInput.spin()
	castAbilitySlot(1)
end

function CombatInput.stinger()
	castAbilitySlot(2)
end

function CombatInput.overDrive()
	castAbilitySlot(3)
end

function CombatInput.useAbility()
	useActiveAbility()
end

function CombatInput.beginBlock()
	setBlock(true)
end

function CombatInput.endBlock()
	setBlock(false)
end

-- Called by `Knockback.luau` right before applying a fling so no active lunge, dash, step,
-- startup, charge, or buffer competes with Knockback's LinearVelocity.
function CombatInput.beginKnockback(duration: number)
	interruptCombatState({ hardStop = false })
	knockbackEndsAt = os.clock() + math.max(duration, 0)
end

function CombatInput.endKnockback()
	knockbackEndsAt = 0
end

function CombatInput.start(dependencies: { shake: ((number, number) -> ())? }?)
	shakeCamera = if dependencies then dependencies.shake else nil

	bindInputs()
	bindStatusListeners()
	Remotes.CombatVfx.OnClientEvent:Connect(onCombatVfx)
	local trackCharacterJump = setupDoubleJump()
	RunService.Heartbeat:Connect(stepWallGuard)
	RunService.RenderStepped:Connect(stepCombatFrame)

	-- A fresh run or retry resets local predicted cooldowns & active slot even when the character
	-- stays alive (e.g. RetryRun after Victory in Room 5 does not trigger CharacterAdded).
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		world:GetAttributeChangedSignal("RunStartedAt"):Connect(function()
			local startedAt = world:GetAttribute("RunStartedAt")
			if type(startedAt) == "number" and startedAt > 0 then
				resetLocalCombatState(true)
			end
		end)
	end)

	-- A respawn is a fresh start: no combo carried over, nothing predicted from the last life.
	player.CharacterAdded:Connect(function(character)
		task.spawn(trackCharacterJump, character)
		resetLocalCombatState(false)
	end)
end

return CombatInput
