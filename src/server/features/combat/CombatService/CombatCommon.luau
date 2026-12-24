--!strict
--[[
	The helpers every part of CombatService reaches for: the server clock, the living root, the
	teammate broadcasts, the stun check, WalkSpeed, healing, and cancelling a heavy charge or an
	Over Drive channel. `init(ctx)` hands it the per-player tables those cancels clear. See
	docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatState = require(Shared.features.combat.CombatState)
local Defense = require(Shared.features.combat.Defense)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Rules = require(Shared.features.combat.CombatModifiers)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local Types = require(script.Parent.Types)

local CombatCommon = {}

local ctx: Types.Context = nil :: any
local heavyCharges: { [Player]: number } = nil :: any
local overDriveTokens: { [Player]: number } = nil :: any

function CombatCommon.init(context: Types.Context)
	ctx = context
	heavyCharges = context.heavyCharges
	overDriveTokens = context.overDriveTokens
end

-- `isPaused` arrives in `start`, after `init`, so it is read through the context every call.
function CombatCommon.paused(): boolean
	local isPaused = ctx.isPaused
	return isPaused ~= nil and isPaused()
end

local function now(): number
	return workspace:GetServerTimeNow()
end
CombatCommon.now = now

-- The triggering client already played its own predicted swing/spin/dash locally with zero
-- latency; only teammates need the server broadcast so co-op actions are audible and visible
-- without double-playing.
function CombatCommon.broadcastOthers(source: Player, cue: string, position: Vector3, step: number?)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= source then
			Remotes.CombatSfx:FireClient(other, cue, position, step)
		end
	end
end

function CombatCommon.broadcastAnimOthers(source: Player, action: string, step: number?)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= source then
			Remotes.CombatAnim:FireClient(other, source, action, step)
		end
	end
end

function CombatCommon.rootOf(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function isStunned(player: Player, t: number?): boolean
	local stunnedUntil = player:GetAttribute(Attr.Player.StunnedUntil)
	return type(stunnedUntil) == "number" and (t or now()) < stunnedUntil
end
CombatCommon.isStunned = isStunned

-- Evaluates the shared `CombatState.canPerformAction` guard against server-authoritative player
-- attributes so client prediction and server validation never diverge.
function CombatCommon.canPerform(
	player: Player,
	action: CombatState.ActionKind,
	checkPaused: boolean?,
	t: number?
): boolean
	return CombatState.canPerformAction(action, {
		paused = checkPaused == true and CombatCommon.paused(),
		downed = player:GetAttribute(Attr.Player.Downed) == true,
		grabbed = player:GetAttribute(Attr.Player.Grabbed) == true,
		stunned = isStunned(player, t),
		knockback = false,
		blocking = player:GetAttribute(Attr.Player.Blocking) == true,
		overDriveCharging = player:GetAttribute(Attr.Player.OverDriveCharging) == true,
	})
end

function CombatCommon.refreshWalkSpeed(player: Player, humanoid: Humanoid?)
	local targetHumanoid = humanoid
	if not targetHumanoid then
		local character = player.Character
		targetHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	end
	if not targetHumanoid or targetHumanoid.Health <= 0 then
		return
	end
	if player:GetAttribute(Attr.Player.Downed) == true then
		targetHumanoid.WalkSpeed = 0
		targetHumanoid.JumpPower = 0
		return
	end
	local t = now()
	local stunned = isStunned(player, t)
	local chargingOverDrive = player:GetAttribute(Attr.Player.OverDriveCharging) == true
	local chargingHeavy = player:GetAttribute(Attr.Player.ChargingHeavy) == true
	local chargeMultiplier = if chargingOverDrive
		then Config.OVERDRIVE_CHARGE_MOVE_MULTIPLIER
		else Config.HEAVY_CHARGE_MOVE_MULTIPLIER
	local baseSpeed = Rules.baseMoveSpeed(
		player:GetAttribute(Attr.Player.UpgradeSpeedMult),
		player:GetAttribute(Attr.Player.OverchargeUntil),
		t
	)
	targetHumanoid.WalkSpeed = Defense.walkSpeed({
		baseSpeed = baseSpeed,
		now = t,
		speedBuffUntil = player:GetAttribute(Attr.Player.SpeedBuffUntil),
		speedMultiplier = Config.BUFF_SPEED_MULTIPLIER,
		blocking = player:GetAttribute(Attr.Player.Blocking) == true,
		blockMultiplier = Config.BLOCK_MOVE_MULTIPLIER,
		grabbed = player:GetAttribute(Attr.Player.Grabbed) == true,
		charging = chargingOverDrive or chargingHeavy,
		chargeMultiplier = chargeMultiplier,
		stunned = stunned,
		frostStacks = player:GetAttribute(Attr.Player.FrostStacks),
		frostUntil = player:GetAttribute(Attr.Player.FrostUntil),
		slowUntil = player:GetAttribute(Attr.Player.SlowUntil),
		slowFactor = player:GetAttribute(Attr.Player.SlowFactor) :: number?,
	})
end

-- The one way a fight gives health back, so the skill tree's healing counts in every heal. `healer`
-- is whoever caused it, if it was a player; they may have left since. Returns whether it healed: not
-- someone downed, dead or at full health. A max-health card and a revive set health themselves.
function CombatCommon.heal(target: Player, amount: number, healer: Player?): boolean
	if target:GetAttribute(Attr.Player.Downed) == true then
		return false
	end
	local character = target.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return false
	end
	local taken = PermanentStats.of(target).healingTaken
	local given = if healer then PermanentStats.of(healer).healingGiven else 0
	local healsOther = healer ~= nil and healer ~= target
	local total = Rules.healAmount(amount, taken, given, healsOther)
	local health, healed = DropBuffs.heal(humanoid.Health, humanoid.MaxHealth, total)
	if healed then
		humanoid.Health = health
	end
	return healed
end

function CombatCommon.cancelOverDrive(player: Player)
	overDriveTokens[player] = (overDriveTokens[player] or 0) + 1
	if player:GetAttribute(Attr.Player.OverDriveCharging) == true then
		player:SetAttribute(Attr.Player.OverDriveCharging, false)
		player:SetAttribute(Attr.Player.OverDriveChargeStart, 0)
		CombatCommon.refreshWalkSpeed(player)
	end
end

function CombatCommon.cancelCharge(player: Player)
	heavyCharges[player] = nil
	if player:GetAttribute(Attr.Player.ChargingHeavy) == true then
		player:SetAttribute(Attr.Player.ChargingHeavy, false)
		player:SetAttribute(Attr.Player.HeavyChargeStart, 0)
		CombatCommon.refreshWalkSpeed(player)
	end
end

return CombatCommon
