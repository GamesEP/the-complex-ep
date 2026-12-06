--!strict
--[[
	The ability button and the slot keys: which drafted ability the selected slot holds, and the
	predicted cast of each (Giro, Stinger, Over Drive, and every ability on the shared `UseAbility`
	remote). Each cast goes through the same prelude as an attack, so it buffers, cancels and
	locks on the way an attack does. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Melee = require(Shared.features.combat.Melee)

local Context = require(script.Parent.Context)
local Status = require(script.Parent.Status)
local TargetLock = require(script.Parent.TargetLock)
local CombatMotion = require(script.Parent.CombatMotion)
local ActionState = require(script.Parent.ActionState)

local Effects = require(script.Parent.Parent.Effects)
local AbilityStore = require(script.Parent.Parent.stores.AbilityStore)

local AbilityInput = {}

-- Guards the Stinger's speed (distance / duration) against a zero or tiny tuned duration.
local STINGER_MIN_DURATION = 0.05

local ctx: Context.Context = nil :: any

local body = Status.body
local now = Status.now
local ready = Status.ready
local isInputGated = Status.isInputGated
local isActionBlocked = Status.isActionBlocked
local abilitySlotInfo = Status.abilitySlotInfo
local effectiveCooldown = Status.effectiveCooldown
local syncMovementPolicy = Status.syncMovementPolicy
local startTrackedLunge = CombatMotion.startTrackedLunge
local recordAction = ActionState.recordAction
local canStartOffensiveAction = ActionState.canStartOffensiveAction
local cancelHeavyCharge = ActionState.cancelHeavyCharge
local cancelRecoveryForChain = ActionState.cancelRecoveryForChain

function AbilityInput.init(context: Context.Context)
	ctx = context
end

type AbilityCastSpec = {
	kind: Context.BufferedKind,
	predictedReadyAt: number,
	readyAttribute: string,
	requireFacing: boolean,
	clearMotion: ("soft" | "hard")?,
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

-- Shared prelude for offensive abilities (`spin`, `stinger`, `overDrive`, `castSharedAbility`):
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
		pick, targetBody = TargetLock.selectTarget(root, moveDir, fallbackFacing, clock)
	end
	local aim = if pick then pick.direction else facing

	cancelHeavyCharge(true)
	cancelRecoveryForChain(spec.clearMotion == "hard")
	if facing and fallbackFacing then
		ctx.lockedTarget = targetBody
		ctx.lastEngageAt = if targetBody then clock + (spec.engageBonusDuration or 0) else -math.huge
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

function AbilityInput.spin()
	local cast = prepareAbilityCast({
		kind = "spin",
		predictedReadyAt = ctx.spinReadyAt,
		readyAttribute = Attr.Player.SpinReadyAt,
		requireFacing = false,
		clearMotion = "soft",
	})
	if not cast then
		return
	end
	local root, humanoid, clock, pick, targetBody, aim =
		cast.root, cast.humanoid, cast.clock, cast.pick, cast.targetBody, cast.aim

	if aim then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + aim)
	end
	ctx.spinReadyAt = now() + effectiveCooldown(Config.SPIN_COOLDOWN, cast.slotLevel)

	local function fireSpin()
		local spinClock = os.clock()
		if targetBody and targetBody:IsDescendantOf(workspace) then
			ctx.lastEngageAt = spinClock
		end
		recordAction({
			actionName = "spin",
			startedAt = spinClock,
			startupSeconds = 0,
			useWhiffPenalty = true,
			aimDir = aim,
		})
		syncMovementPolicy(humanoid, spinClock)
		Effects.spin(root)
		Remotes.Spin:FireServer()
	end

	if pick and targetBody and aim and clock >= ctx.dashEndsAt then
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
		syncMovementPolicy(humanoid, clock)
	else
		fireSpin()
	end
end

function AbilityInput.stinger()
	local cast = prepareAbilityCast({
		kind = "stinger",
		predictedReadyAt = ctx.stingerReadyAt,
		readyAttribute = Attr.Player.StingerReadyAt,
		requireFacing = true,
		clearMotion = "soft",
		engageBonusDuration = Config.STINGER_DURATION,
	})
	if not cast or not cast.aim then
		return
	end
	local root, humanoid, clock, pick, targetBody, aim =
		cast.root, cast.humanoid, cast.clock, cast.pick, cast.targetBody, cast.aim

	ctx.stingerReadyAt = now() + effectiveCooldown(Config.STINGER_COOLDOWN, cast.slotLevel)
	ctx.dashEndsAt = clock + Config.STINGER_DURATION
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
	local stingerSpeed = Config.STINGER_DISTANCE / math.max(Config.STINGER_DURATION, STINGER_MIN_DURATION)
	startTrackedLunge({
		root = root,
		targetBody = targetBody,
		targetRadius = if pick then pick.radius else 0,
		aim = aim,
		maxDist = Config.STINGER_DISTANCE,
		stopDist = Config.STINGER_STOP_DISTANCE,
		speed = stingerSpeed,
		onComplete = function()
			ctx.dashEndsAt = os.clock()
			if targetBody and targetBody:IsDescendantOf(workspace) then
				ctx.lastEngageAt = os.clock()
			end
		end,
		allowMoveAbort = false,
	})
end

function AbilityInput.overDrive()
	local cast = prepareAbilityCast({
		kind = "overDrive",
		predictedReadyAt = ctx.overDriveReadyAt,
		readyAttribute = Attr.Player.OverDriveReadyAt,
		requireFacing = true,
		clearMotion = "hard",
	})
	if not cast or not cast.aim then
		return
	end
	local root, clock, aim = cast.root, cast.clock, cast.aim

	ctx.overDriveReadyAt = now() + effectiveCooldown(Config.OVERDRIVE_COOLDOWN, cast.slotLevel)

	local waveSpec = Config.ANIMATIONS.overdriveWave
	local finalWaveAt = clock
		+ Config.OVERDRIVE_CHARGE_SECONDS
		+ Config.OVERDRIVE_WAVE_INTERVAL * (Config.OVERDRIVE_WAVES - 1)
	local baseCancelAt = finalWaveAt + waveSpec.cancelAt
	ctx.activeAction = {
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

local SHARED_ABILITY_ANIM: { [string]: { action: string, step: number? } } = {
	taunt = { action = "taunt" },
	bulwark = { action = "bulwark" },
	execute = { action = "attack", step = Config.COMBO_HITS },
	healPulse = { action = "healPulse" },
	protectField = { action = "protectField" },
	shockwave = { action = "shockwave" },
}

-- Every drafted ability on the shared `UseAbility` remote: unified with the combat state machine so
-- it respects input buffering, clears active lunges/steps, locks MoveDir during commit, and enters
-- cancelable recovery cleanly.
function AbilityInput.castSharedAbility(abilityId: string)
	local ability = Config.ABILITIES[abilityId]
	if not ability then
		return
	end
	local cast = prepareAbilityCast({
		kind = abilityId,
		predictedReadyAt = ctx.sharedAbilityReadyAt[abilityId] or 0,
		readyAttribute = ability.readyAttribute,
		requireFacing = true,
		clearMotion = "hard",
	})
	if not cast or not cast.aim then
		return
	end
	local root, humanoid, clock, aim = cast.root, cast.humanoid, cast.clock, cast.aim

	ctx.sharedAbilityReadyAt[abilityId] = now() + effectiveCooldown(ability.cooldown, cast.slotLevel)
	local animInfo = SHARED_ABILITY_ANIM[abilityId]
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
	Effects.sharedAbilityLocal(abilityId)
	Remotes.UseAbility:FireServer(abilityId, aim)
end

function AbilityInput.selectAbilitySlot(slot: number)
	AbilityStore.select(slot)
end

-- The selected slot's ability from the player's drafted run slots (`AbilitySlot1..3`).
function AbilityInput.useActiveAbility()
	if isInputGated() then
		return
	end
	local abilityId = abilitySlotInfo(AbilityStore.current())
	if abilityId == "spin" then
		AbilityInput.spin()
	elseif abilityId == "stinger" then
		AbilityInput.stinger()
	elseif abilityId == "overdrive" then
		AbilityInput.overDrive()
	elseif abilityId then
		AbilityInput.castSharedAbility(abilityId)
	end
end

-- Selects `slot` and fires whatever the player drafted into it (the HUD's touch actuators).
function AbilityInput.castAbilitySlot(slot: number)
	AbilityStore.select(slot)
	AbilityInput.useActiveAbility()
end

-- Sobrecarga (CD-08): asks the server to spend a full meter. The meter and the passive are the
-- server's; this only skips a request that would certainly be refused.
function AbilityInput.overcharge()
	local player = game:GetService("Players").LocalPlayer
	if isInputGated() or player:GetAttribute(Attr.Player.HasOvercharge) ~= true then
		return
	end
	local meter = player:GetAttribute(Attr.Player.OverchargeMeter)
	if type(meter) == "number" and meter >= 1 then
		Remotes.Overcharge:FireServer()
	end
end

return AbilityInput
