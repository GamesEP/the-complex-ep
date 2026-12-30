--!strict
--[[
	Admin debug hooks, called only through DebugService: God Mode, No Cooldowns, the damage
	multiplier, self-heal and self-damage, and the combat log hook the dev panel reads. `emit` is
	how the rest of CombatService writes to that log. See docs/debug-tools.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local DropBuffs = require(Shared.features.combat.DropBuffs)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatModifiers = require(script.Parent.CombatModifiers)
local Types = require(script.Parent.Types)

-- Debug tooling range, not game tuning: the panel's damage-multiplier clamp and the default
-- self-damage when the command names no amount.
local DEBUG_DAMAGE_MULT_MIN = 0.1
local DEBUG_DAMAGE_MULT_MAX = 1000
local DEBUG_SELF_DAMAGE_DEFAULT = 25

local CombatDebug = {}

local dashStates: { [Player]: { charges: number, rechargeAt: number } } = nil :: any

local debugLogHook: ((string, string, Types.DebugLogKind, Player?) -> ())? = nil

function CombatDebug.init(context: Types.Context)
	dashStates = context.dashStates
end

function CombatDebug.emit(tag: string, text: string, kind: Types.DebugLogKind, player: Player?)
	if debugLogHook then
		debugLogHook(tag, text, kind, player)
	end
end

function CombatDebug.setDebugLogHook(fn: ((string, string, Types.DebugLogKind, Player?) -> ())?)
	debugLogHook = fn
end

function CombatDebug.debugSetGodMode(player: Player, enabled: boolean): (boolean, string?)
	player:SetAttribute(Attr.Player.DebugGodMode, enabled == true)
	return true, if enabled then "God Mode ON" else "God Mode OFF"
end

function CombatDebug.debugSetNoCooldowns(player: Player, enabled: boolean): (boolean, string?)
	local on = enabled == true
	player:SetAttribute(Attr.Player.DebugNoCooldowns, on)
	if on then
		player:SetAttribute(Attr.Player.DashReadyAt, 0)
		player:SetAttribute(Attr.Player.BlockReadyAt, 0)
		player:SetAttribute(Attr.Player.HeavyReadyAt, 0)
		player:SetAttribute(Attr.Player.SpinReadyAt, 0)
		player:SetAttribute(Attr.Player.StingerReadyAt, 0)
		player:SetAttribute(Attr.Player.OverDriveReadyAt, 0)
		for _, ability in pairs(Config.ABILITIES) do
			if ability.readyAttribute then
				player:SetAttribute(ability.readyAttribute, 0)
			end
		end
		local maxCharges = DropBuffs.maxDashCharges(
			player:GetAttribute(Attr.Player.SpeedBuffUntil),
			CombatCommon.now(),
			CombatModifiers.hasDoubleDash(player)
		)
		dashStates[player] = { charges = maxCharges, rechargeAt = 0 }
		player:SetAttribute(Attr.Player.DashCharges, maxCharges)
	end
	return true, if on then "No Cooldowns ON" else "No Cooldowns OFF"
end

function CombatDebug.debugSetDamageMult(player: Player, mult: number): (boolean, string?)
	local clamped = math.clamp(mult, DEBUG_DAMAGE_MULT_MIN, DEBUG_DAMAGE_MULT_MAX)
	player:SetAttribute(Attr.Player.DebugDamageMult, clamped)
	return true, `Damage Mult -> {clamped}x`
end

function CombatDebug.debugAdjustHealth(
	player: Player,
	mode: "full" | "damage" | "set1",
	amount: number?
): (boolean, string?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, "no living character"
	end
	if mode == "full" then
		humanoid.Health = humanoid.MaxHealth
		return true, `Healed to {math.floor(humanoid.MaxHealth)} HP`
	elseif mode == "set1" then
		humanoid.Health = 1
		return true, "Health -> 1 HP"
	elseif mode == "damage" then
		local dmg = math.max(amount or DEBUG_SELF_DAMAGE_DEFAULT, 1)
		-- Intentionally bypasses God Mode so admins can self-damage to test heals & zero-regen (VS-05).
		humanoid.Health = math.max(humanoid.Health - dmg, 0)
		return true, `Self-damage -{math.floor(dmg)} HP`
	end
	return false, "unknown health mode"
end

return CombatDebug
