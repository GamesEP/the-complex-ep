--!strict
--[[
	The combat state machine's bookkeeping: recording the action in flight and its cancel window,
	buffering an input pressed too early, and tearing it all down on an interrupt. Also the
	server's confirmations (`CombatVfx`), which upgrade that window on a hit and open the parry
	counter. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAnim = require(Shared.features.combat.CombatAnim)
local CombatState = require(Shared.features.combat.CombatState)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Melee = require(Shared.features.combat.Melee)

local Context = require(script.Parent.Context)
local CombatMotion = require(script.Parent.CombatMotion)
local Status = require(script.Parent.Status)

local Effects = require(script.Parent.Parent.Effects)
local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)

local ActionState = {}

-- How long a buffered input outlives the moment it was waiting for, so a press landing on the
-- exact cancel frame is not lost to frame timing.
ActionState.BUFFER_GRACE = 0.08
local BUFFER_GRACE = ActionState.BUFFER_GRACE
-- Camera shake on a confirmed parry, and how much longer than the hitstop a hit's shake lasts.
local PARRY_SHAKE_INTENSITY = 0.6
local PARRY_SHAKE_DURATION = 0.1
-- Golpe de Gracia (CD-07): a heavier shake than a parry and a short freeze on the blow.
local COUP_SHAKE_SCALE = 1.8
local COUP_HITSTOP_SECONDS = 0.09
local HIT_SHAKE_TAIL = 0.06

local player = Players.LocalPlayer
local ctx: Context.Context = nil :: any
local clearAllMotion = CombatMotion.clearAllMotion

function ActionState.init(context: Context.Context)
	ctx = context
end

export type ActionRecord = {
	actionName: string,
	step: number?,
	startedAt: number,
	startupSeconds: number,
	useWhiffPenalty: boolean,
	aimDir: Vector3?,
}

function ActionState.recordAction(spec: ActionRecord)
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
	ctx.activeAction = {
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

function ActionState.canStartOffensiveAction(clock: number, kind: Context.BufferedKind, abilityId: string?): boolean
	if ctx.activeLunge then
		ctx.bufferedAction = { kind = kind, abilityId = abilityId, expiresAt = clock + Config.COMBO_INPUT_BUFFER }
		return false
	end
	if clock < ctx.parryCounterEndsAt and clock < ctx.parryCounterCancelAt then
		ctx.bufferedAction = { kind = kind, expiresAt = ctx.parryCounterCancelAt + BUFFER_GRACE }
		return false
	end
	local activeAction = ctx.activeAction
	if activeAction and clock < activeAction.cancelAt then
		if activeAction.cancelAt - clock <= Config.COMBO_INPUT_BUFFER then
			ctx.bufferedAction =
				{ kind = kind, abilityId = abilityId, expiresAt = activeAction.cancelAt + BUFFER_GRACE }
		end
		return false
	end
	ctx.bufferedAction = nil
	return true
end

function ActionState.cancelHeavyCharge(notifyServer: boolean)
	ctx.chargeToken += 1
	ctx.attackHeld = false
	if ctx.chargingHeavy then
		ctx.chargingHeavy = false
		Effects.stopCharge()
		if notifyServer then
			Remotes.HeavyCharge:FireServer(false)
		end
	elseif notifyServer and not ctx.heavyInFlight and player:GetAttribute(Attr.Player.ChargingHeavy) == true then
		Effects.stopCharge()
		Remotes.HeavyCharge:FireServer(false)
	end
end
local cancelHeavyCharge = ActionState.cancelHeavyCharge

export type InterruptOpts = {
	notifyServerCharge: boolean?,
	hardStop: boolean?,
	clearBlocking: boolean?,
	clearParry: boolean?,
	clearLock: boolean?,
}

-- Tears down an active action's recovery state, leftover cleave/startup motion, and procedural
-- recovery pose so a chain into a lunge, startup, ability, or Heavy Charge starts on a clean slate
-- without the old recovery animation or velocity competing with the next move.
function ActionState.cancelRecoveryForChain(hardStop: boolean?)
	ctx.heavyInFlight = false
	clearAllMotion(hardStop == true)
	ctx.activeAction = nil
	ctx.bufferedAction = nil
	ctx.parryCounterEndsAt = 0
	PlayerAnimator.cancelRecovery()
end

-- Cancels active charge, velocity, and buffered/in-flight combat state. Defaults match a full CC
-- interrupt (`hardStop = true`, clears guard/parry/lock); callers override flags when preserving
-- knockback momentum (`hardStop = false`) or keeping guard/lock intact (`parryOnlyHit`).
function ActionState.interruptCombatState(opts: InterruptOpts?)
	local notifyServerCharge = opts ~= nil and opts.notifyServerCharge == true
	local hardStop = opts == nil or opts.hardStop ~= false
	local clearBlocking = opts == nil or opts.clearBlocking ~= false
	local clearParry = opts == nil or opts.clearParry ~= false
	local clearLock = opts == nil or opts.clearLock ~= false

	-- An interrupted heavy is not coming, so the server has to hear about this one.
	ctx.heavyInFlight = false
	cancelHeavyCharge(notifyServerCharge)
	clearAllMotion(hardStop)
	if clearBlocking then
		ctx.blocking = false
	end
	ctx.activeAction = nil
	ctx.bufferedAction = nil
	PlayerAnimator.cancelRecovery()
	if clearParry then
		ctx.parryCounterEndsAt = 0
	end
	if clearLock then
		ctx.lockedTarget = nil
		Effects.updateLockIndicator(nil)
	end
end
local interruptCombatState = ActionState.interruptCombatState

-- Server-confirmed impact feedback: hitstop freeze, hit-confirm cancelAt upgrade, kill
-- auto-retargeting, parry counter window, and Paso Fantasma unparried flinch interrupt.
function ActionState.onCombatVfx(kind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	local shakeCamera = ctx.shakeCamera
	if kind == "hitConfirm" then
		local tier: CombatState.HitTier = if arg1 == "heavy" or arg1 == "medium" then arg1 else "light"
		local hitPos = if typeof(arg2) == "Vector3" then arg2 else nil
		local anyKilled = arg3 == true
		local allArmored = arg4 == true
		local duration, shake = CombatState.hitstopSpec(tier, allArmored)
		local activeAction = ctx.activeAction
		local firstImpact = not (activeAction and activeAction.hitConfirmed)
		if hitPos then
			Effects.hitSpark(hitPos, tier, allArmored)
		end
		if firstImpact then
			PlayerAnimator.hitstop(duration)
			if shakeCamera then
				shakeCamera(shake, duration + HIT_SHAKE_TAIL)
			end
		end
		if activeAction then
			activeAction.hitConfirmed = true
			if firstImpact and duration > 0 then
				-- Shift recovery timestamps by the hitstop freeze so CombatInput stays 1:1 with
				-- PlayerAnimator (`rig.anim.startedAt += dt` during hitstop).
				activeAction.baseCancelAt += duration
				activeAction.endsAt += duration
				activeAction.hitstopEndsAt = math.max(activeAction.hitstopEndsAt, os.clock() + duration)
			end
			activeAction.cancelAt = CombatState.effectiveCancelAt(activeAction.baseCancelAt, true)
			activeAction.moveCancelAt = activeAction.cancelAt + Config.ATTACK_MOVE_CANCEL_OFFSET
		end
		local lockedTarget = ctx.lockedTarget
		if anyKilled and (not lockedTarget or not lockedTarget:IsDescendantOf(workspace)) then
			ctx.lockedTarget = nil
			Effects.updateLockIndicator(nil)
		end
	elseif kind == "parryConfirm" then
		local clock = os.clock()
		ctx.parryCounterCancelAt = clock + Config.PARRY_COUNTER_CANCEL_AT
		ctx.parryCounterEndsAt = clock + Config.ANIMATIONS.parry.duration
		local char = player and player.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			Effects.parryFlash(root.Position)
		end
		if shakeCamera then
			shakeCamera(PARRY_SHAKE_INTENSITY, PARRY_SHAKE_DURATION)
		end
	elseif kind == "perfectDodge" then
		-- The server refunded the Dash; the prediction follows so the next press is not refused here.
		ctx.dashCharges = DropBuffs.maxDashCharges(
			player:GetAttribute(Attr.Player.SpeedBuffUntil),
			Status.now(),
			Status.hasDoubleDash()
		)
		ctx.dashRechargeAt = 0
		if typeof(arg1) == "Vector3" then
			Effects.perfectDodgeFlash(arg1)
		end
	elseif kind == "coupConfirm" then
		if shakeCamera then
			shakeCamera(PARRY_SHAKE_INTENSITY * COUP_SHAKE_SCALE, PARRY_SHAKE_DURATION * COUP_SHAKE_SCALE)
		end
		PlayerAnimator.hitstop(COUP_HITSTOP_SECONDS)
	elseif kind == "parryOnlyHit" then
		interruptCombatState({ clearBlocking = false, clearParry = false, clearLock = false })
	end
end

return ActionState
