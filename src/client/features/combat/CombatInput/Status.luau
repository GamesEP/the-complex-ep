--!strict
--[[
	What CombatInput asks before acting: is the player stunned, downed, gated out of combat, which
	phase of the combat state machine they are in, and the WalkSpeed/AutoRotate that phase allows.
	Reads player and World attributes plus the shared context; changes nothing but the Humanoid in
	`syncMovementPolicy`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local Abilities = require(Shared.features.combat.Abilities)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local Context = require(script.Parent.Context)

local Status = {}

-- WalkSpeed and JumpPower are written only when they move by more than this, so a steady phase
-- does not touch the Humanoid every frame.
local HUMANOID_WRITE_EPSILON = 0.05

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any

function Status.init(context: Context.Context)
	ctx = context
end

function Status.now(): number
	return workspace:GetServerTimeNow()
end
local now = Status.now

function Status.isStunned(): boolean
	local stunnedUntil = player:GetAttribute(Attr.Player.StunnedUntil)
	return type(stunnedUntil) == "number" and now() < stunnedUntil
end
local isStunned = Status.isStunned

function Status.isDowned(): boolean
	return player:GetAttribute(Attr.Player.Downed) == true
end
local isDowned = Status.isDowned

-- Locks locomotion during the wipe-revive countdown and on the defeat screen so a living character
-- (e.g. downed at 1 HP or admin-forced defeat) can never walk around behind the modal.
function Status.isMovementLockedByRunState(): boolean
	local world = workspace:FindFirstChild("World")
	if not world then
		return false
	end
	if world:GetAttribute(Attr.World.WipeReviveActive) == true then
		return true
	end
	return world:GetAttribute(Attr.World.RunState) == "defeat"
end
local isMovementLockedByRunState = Status.isMovementLockedByRunState

local guardSnap: CombatState.GuardSnapshot = {
	paused = false,
	downed = false,
	grabbed = false,
	stunned = false,
	knockback = false,
	blocking = false,
	overDriveCharging = false,
}

function Status.canPerform(action: CombatState.ActionKind): boolean
	guardSnap.paused = false
	guardSnap.downed = isDowned()
	guardSnap.grabbed = player:GetAttribute(Attr.Player.Grabbed) == true
	guardSnap.stunned = isStunned()
	guardSnap.knockback = os.clock() < ctx.knockbackEndsAt
	guardSnap.blocking = ctx.blocking or player:GetAttribute(Attr.Player.Blocking) == true
	guardSnap.overDriveCharging = player:GetAttribute(Attr.Player.OverDriveCharging) == true
	return CombatState.canPerformAction(action, guardSnap)
end

function Status.isActionBlocked(): boolean
	return not Status.canPerform("attack")
end

function Status.blockCooldown(): number
	return CombatState.blockCooldown(
		Config.BLOCK_COOLDOWN,
		PermanentStats.of(player).blockCooldown,
		player:GetAttribute(Attr.Player.DebugNoCooldowns) == true
	)
end

function Status.hasDoubleDash(): boolean
	return player:GetAttribute(Attr.Player.HasDoubleDash) == true
end

function Status.cooldownMult(): number
	return CombatModifiers.flooredMultiplier(
		player:GetAttribute(Attr.Player.UpgradeCooldownMult),
		Config.MIN_COOLDOWN_MULTIPLIER
	)
end
local cooldownMult = Status.cooldownMult

function Status.dashCooldown(): number
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true then
		return 0.05
	end
	local swiftMult = if player:GetAttribute(Attr.Player.HasSwiftDash) == true
		then (Config.SWIFT_DASH_COOLDOWN_MULT or 0.75)
		else 1
	return CombatModifiers.dashCooldown(Config.DASH_COOLDOWN, cooldownMult(), swiftMult, Config.DASH_MIN_COOLDOWN)
end

function Status.abilitySlotInfo(slot: number): (string?, number)
	local attr = player:GetAttribute(Attr.abilitySlot(slot))
	if type(attr) == "string" and attr ~= "" then
		return attr, CombatModifiers.abilityLevel(player:GetAttribute(Attr.abilityLevel(slot)))
	end
	return nil, 0
end

function Status.effectiveCooldown(baseCooldown: number, level: number): number
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true then
		return 0
	end
	local _, lvCd = Abilities.levelMultipliers(math.max(level, 1))
	-- The same floor CombatService applies, so the predicted cooldown cannot run ahead of the server's.
	return CombatModifiers.abilityCooldown(
		baseCooldown,
		lvCd,
		cooldownMult(),
		PermanentStats.of(player).abilityCooldown,
		Config.ABILITY_MIN_COOLDOWN
	)
end

-- The combat input gate. Matches RunDirector.isPaused(): blocks combat inputs while in the Hub,
-- while downed in co-op, or on the pre-run / end-of-run screens, while allowing full combat during
-- `"fighting"` and `"transition"`.
function Status.isInputGated(): boolean
	if player:GetAttribute(Attr.Player.Downed) == true then
		return true
	end
	local world = workspace:FindFirstChild("World")
	if world and world:GetAttribute(Attr.World.WipeReviveActive) == true then
		return true
	end
	local runState = world and world:GetAttribute(Attr.World.RunState)
	if type(runState) == "string" then
		return runState ~= "fighting" and runState ~= "transition"
	end
	return true
end

-- True when a desktop mouse click lands on an active GuiButton (e.g. ability actuator or menu
-- button) so clicking UI never also fires a basic attack or starts charging a heavy attack.
function Status.pointerOverGuiButton(input: InputObject?): boolean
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

function Status.body(): (BasePart?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil, nil
	end
	return root, humanoid
end

function Status.ready(predicted: number, attribute: string): boolean
	local t = now()
	local confirmed = player:GetAttribute(attribute)
	return t >= predicted and (type(confirmed) ~= "number" or t >= confirmed)
end

function Status.currentPhase(clock: number): CombatState.Phase
	if isDowned() or isMovementLockedByRunState() then
		return "downed"
	end
	if player:GetAttribute(Attr.Player.Grabbed) == true then
		return "grabbed"
	end
	if clock < ctx.knockbackEndsAt then
		return "knockback"
	end
	if isStunned() then
		return "stunned"
	end
	if ctx.activeDash ~= nil or clock < ctx.dashEndsAt then
		return "dash"
	end
	if ctx.blocking or player:GetAttribute(Attr.Player.Blocking) == true then
		return "guard"
	end
	if
		ctx.chargingHeavy
		or (player:GetAttribute(Attr.Player.ChargingHeavy) == true and not ctx.heavyInFlight)
		or player:GetAttribute(Attr.Player.OverDriveCharging) == true
	then
		return "charge"
	end
	if ctx.activeLunge ~= nil then
		return "lunge"
	end
	local activeAction = ctx.activeAction
	if activeAction ~= nil then
		if clock < activeAction.hitstopEndsAt then
			return "hitstop"
		end
		if clock < activeAction.activeAt then
			return "startup"
		end
		if clock < activeAction.cancelAt then
			return if activeAction.isMeleeSwing then "active" else "ability"
		end
		return "recovery"
	end
	if clock < ctx.parryCounterEndsAt then
		return "parryCounter"
	end
	return "locomotion"
end
local currentPhase = Status.currentPhase

-- Reused per-frame scratch table for the `RenderStepped` movement-policy query so the 60 fps
-- combat loop allocates zero tables per frame.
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

-- Enforces `CombatState.movementPolicy` on the local Humanoid every frame so MoveDir never causes
-- sideways/backward skating during Startup, Active, Lunge, Hitstop, Ability, Dash, or Recovery.
-- Only exits Recovery early when `allowRecoveryMoveCancel` is explicitly true (steering away with
-- no buffered action), preventing any WalkSpeed/AutoRotate leak between combo attacks.
function Status.syncMovementPolicy(humanoid: Humanoid, clock: number, allowRecoveryMoveCancel: boolean?, dt: number?)
	local phase: CombatState.Phase = currentPhase(clock)
	local canUnlockRecovery = allowRecoveryMoveCancel == true and ctx.bufferedAction == nil
	local policy = CombatState.movementPolicy(phase, canUnlockRecovery)
	if humanoid.AutoRotate ~= policy.autoRotate then
		humanoid.AutoRotate = policy.autoRotate
	end

	local t = now()
	local baseSpeed = CombatModifiers.baseMoveSpeed(
		player:GetAttribute(Attr.Player.UpgradeSpeedMult),
		player:GetAttribute(Attr.Player.OverchargeUntil),
		t
	)
	local chargingOverDrive = player:GetAttribute(Attr.Player.OverDriveCharging) == true
	local chargingHeavyAttr = ctx.chargingHeavy or player:GetAttribute(Attr.Player.ChargingHeavy) == true
	local chargeMult = if chargingOverDrive
		then Config.OVERDRIVE_CHARGE_MOVE_MULTIPLIER
		else Config.HEAVY_CHARGE_MOVE_MULTIPLIER
	walkSpeedCtx.baseSpeed = baseSpeed
	walkSpeedCtx.now = t
	walkSpeedCtx.speedBuffUntil = player:GetAttribute(Attr.Player.SpeedBuffUntil)
	walkSpeedCtx.speedMultiplier = Config.BUFF_SPEED_MULTIPLIER
	walkSpeedCtx.blocking = ctx.blocking or player:GetAttribute(Attr.Player.Blocking) == true
	walkSpeedCtx.blockMultiplier = Config.BLOCK_MOVE_MULTIPLIER
	walkSpeedCtx.grabbed = player:GetAttribute(Attr.Player.Grabbed) == true
	walkSpeedCtx.charging = chargingOverDrive or chargingHeavyAttr
	walkSpeedCtx.chargeMultiplier = chargeMult
	walkSpeedCtx.stunned = isStunned()
	walkSpeedCtx.attackLocked = not policy.allowMoveInput
	walkSpeedCtx.frostStacks = player:GetAttribute(Attr.Player.FrostStacks)
	walkSpeedCtx.frostUntil = player:GetAttribute(Attr.Player.FrostUntil)
	walkSpeedCtx.slowUntil = player:GetAttribute(Attr.Player.SlowUntil)
	walkSpeedCtx.slowFactor = player:GetAttribute(Attr.Player.SlowFactor) :: number?
	local targetSpeed = Defense.walkSpeed(walkSpeedCtx)
	if math.abs(humanoid.WalkSpeed - targetSpeed) > HUMANOID_WRITE_EPSILON then
		humanoid.WalkSpeed = targetSpeed
	end
	local targetJump = if phase == "downed" or phase == "dead" then 0 else Config.JUMP_POWER
	if math.abs(humanoid.JumpPower - targetJump) > HUMANOID_WRITE_EPSILON then
		humanoid.JumpPower = targetJump
	end
	local iceSlipUntil = player:GetAttribute(Attr.Player.IceSlipUntil)
	local root = humanoid.RootPart
	if
		root
		and phase == "locomotion"
		and type(iceSlipUntil) == "number"
		and t < iceSlipUntil
		and humanoid:GetState() ~= Enum.HumanoidStateType.Freefall
	then
		-- Carry a slice of horizontal momentum on frozen stone (Caballero de la Ventisca Nova).
		local vel = root.AssemblyLinearVelocity
		local horiz = Vector3.new(vel.X, 0, vel.Z)
		if horiz.Magnitude > 1.5 and targetSpeed > 0 then
			local moveDir = humanoid.MoveDirection
			local desired = Vector3.new(moveDir.X, 0, moveDir.Z) * targetSpeed
			local slipAlpha = 1 - math.exp(-5 * math.clamp(dt or (1 / 60), 0, 0.1))
			local blended = horiz:Lerp(desired, slipAlpha)
			local maxSlip = targetSpeed * 1.1
			if blended.Magnitude > maxSlip then
				blended = blended.Unit * maxSlip
			end
			root.AssemblyLinearVelocity = Vector3.new(blended.X, vel.Y, blended.Z)
		end
	end
end

return Status
