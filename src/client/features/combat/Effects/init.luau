--!strict
--[[
	The local player's own swing, dash and spin, drawn the instant they press — before the server
	has heard about it. Client-only parts: nobody else sees them, and nothing collides with them.

	Kept apart from CombatInput so the input code reads as decisions and this reads as visuals.
	This module is the public surface and the CombatVfx listener; each effect family lives in its
	own child module, and owns whatever state it keeps. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)

local AbilityVfx = require(script.AbilityVfx)
local BarrierVfx = require(script.BarrierVfx)
local BulwarkVfx = require(script.BulwarkVfx)
local ComboVfx = require(script.ComboVfx)
local Common = require(script.Common)
local CursorAimIndicator = require(script.CursorAimIndicator)
local FrostSealVfx = require(script.FrostSealVfx)
local HeavyVfx = require(script.HeavyVfx)
local LightLanceVfx = require(script.LightLanceVfx)
local LockIndicator = require(script.LockIndicator)
local MovementVfx = require(script.MovementVfx)
local OriginalAbilityVfx = require(script.OriginalAbilityVfx)
local PlagueScytheVfx = require(script.PlagueScytheVfx)

local rootOfPlayer = Common.rootOfPlayer

local Effects = {}

-- The basic combo.
Effects.hitSpark = ComboVfx.hitSpark
Effects.parryFlash = ComboVfx.parryFlash
Effects.perfectDodgeFlash = ComboVfx.perfectDodgeFlash
Effects.attackWindup = ComboVfx.attackWindup
Effects.slash = ComboVfx.slash

-- Movement.
Effects.dash = MovementVfx.dash
Effects.doubleJump = MovementVfx.doubleJump

-- The heavy attack and its charge.
Effects.startCharge = HeavyVfx.startCharge
Effects.stopCharge = HeavyVfx.stopCharge
Effects.heavyAttack = HeavyVfx.heavyAttack

-- Lock-on & Mouse Aim reticle.
Effects.updateLockIndicator = LockIndicator.update
Effects.updateCursorAim = CursorAimIndicator.update

-- The three original abilities.
Effects.spin = OriginalAbilityVfx.spin
Effects.stinger = OriginalAbilityVfx.stinger
Effects.playOverDriveCharge = OriginalAbilityVfx.playOverDriveCharge
Effects.overDriveWave = OriginalAbilityVfx.overDriveWave

-- The drafted abilities on the shared `UseAbility` remote.
Effects.sharedAbilityLocal = AbilityVfx.sharedAbilityLocal

Remotes.CombatVfx.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	if kind == "stinger" then
		-- Local player already predicted their own Stinger trail & echoes immediately on input.
		if typeof(arg1) == "Instance" and arg1 == Players.LocalPlayer then
			return
		end
		if typeof(arg3) == "Vector3" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.stinger(root, arg3, false)
			end
		end
	elseif kind == "heavyAttack" then
		if typeof(arg1) == "Instance" and arg1 == Players.LocalPlayer then
			return
		end
		if typeof(arg3) == "Vector3" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.heavyAttack(root, arg3, false)
			end
		end
	elseif kind == "overdriveCharge" then
		if type(arg2) == "number" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.playOverDriveCharge(root, arg2, if type(arg3) == "table" then arg3 else nil)
			end
		end
	elseif kind == "overdriveWave" then
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" and type(arg3) == "number" then
			Effects.overDriveWave(arg1, arg2, arg3)
		end
	elseif kind == "taunt" then
		if type(arg2) == "number" then
			AbilityVfx.taunt(arg1, arg2)
		end
	elseif kind == "bulwark" then
		if type(arg2) == "number" then
			BulwarkVfx.play(arg1, arg2)
		end
	elseif kind == "boomerang" then
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" then
			AbilityVfx.boomerang(arg1, arg2, arg3)
		end
	elseif kind == "healZone" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
			AbilityVfx.healZone(arg1, arg2, arg3)
		end
	elseif kind == "protectBuff" then
		if type(arg1) == "number" then
			BarrierVfx.play(arg1, arg2)
		end
	elseif kind == "protectHit" then
		if type(arg2) == "number" and type(arg3) == "number" then
			BarrierVfx.hit(arg1, arg2, arg3, if typeof(arg4) == "Vector3" then arg4 else nil)
		end
	elseif kind == "protectBreak" then
		BarrierVfx.shatter(arg1, if typeof(arg2) == "Vector3" then arg2 else nil)
	elseif kind == "shockwave" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			AbilityVfx.shockwave(arg1, arg2, if type(arg3) == "table" then arg3 else nil)
		end
	elseif kind == "lightLance" then
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			LightLanceVfx.play(arg1, arg2, arg3, arg4)
		end
	elseif kind == "frostSeal" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
			FrostSealVfx.play(arg1, arg2, arg3)
		end
	elseif kind == "plagueScythe" then
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			PlagueScytheVfx.play(arg1, arg2, arg3, arg4)
		end
	elseif kind == "coupDeGrace" then
		if typeof(arg1) == "Vector3" then
			ComboVfx.coupDeGraceFlash(arg1)
		end
	elseif kind == "clearZones" then
		AbilityVfx.clearHealZones()
		FrostSealVfx.clear()
		GroundAoE.clearOneShots()
	end
end)

return Effects
