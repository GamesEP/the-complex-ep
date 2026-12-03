--!strict
--[[
	Client-only VFX handlers for Caballero de la Ventisca, Nigromante del Osario,
	Alquimista de la Peste, and upgraded Gothic/weapon mechanics.
	All effects compose pooled `client/core/Vfx`, `GroundAoE`, and `ImpactVfx` primitives.
]]

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local ImpactVfx = require(Client.core.ImpactVfx)
local Vfx = require(Client.core.Vfx)

local EnemyExpandedVfx = {}

local FROST_LIGHT = Color3.fromRGB(165, 242, 255)
local FROST_DEEP = Color3.fromRGB(64, 178, 255)
local NECRO_GREEN = Color3.fromRGB(78, 255, 138)
local NECRO_VIOLET = Color3.fromRGB(168, 72, 255)
local BONE_IVORY = Color3.fromRGB(224, 214, 188)
local MIASMA_GREEN = Color3.fromRGB(108, 242, 72)
local MIASMA_DARK = Color3.fromRGB(36, 118, 38)
local GOLD_FLASH = Color3.fromRGB(255, 238, 138)
local STEAM_WHITE = Color3.fromRGB(235, 240, 246)

local function bodyPosOf(arg: any): Vector3?
	if typeof(arg) == "Vector3" then
		return arg
	end
	if typeof(arg) == "Instance" and arg:IsA("Model") then
		local primary = arg.PrimaryPart or arg:FindFirstChild("Body")
		if primary and primary:IsA("BasePart") then
			return primary.Position
		end
	end
	return nil
end

local function spawnConeMist(origin: Vector3, dir: Vector3, range: number, coreColor: Color3, fadeColor: Color3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	local fwd = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	for i = 1, 3 do
		local dist = range * (0.25 + i * 0.22)
		local spread = (i - 2) * 2.2
		local p = origin + fwd * dist + right * spread + Vector3.new(0, 1.4, 0)
		Vfx.burst({
			position = p,
			color = coreColor,
			fadeTo = fadeColor,
			count = 7,
			speed = NumberRange.new(10, 22),
			lifetime = NumberRange.new(0.24, 0.45),
			size = 1.65,
			spread = 36,
			texture = "smoke",
			direction = fwd,
			drag = 3,
		})
	end
	Vfx.flash({
		position = origin + fwd * 3.5 + Vector3.new(0, 1.8, 0),
		color = coreColor,
		range = 18,
		brightness = 2.6,
		duration = 0.22,
	})
end

function EnemyExpandedVfx.handle(eventKind: string, arg1: any, arg2: any, arg3: any, arg4: any): boolean
	if eventKind == "frostBreath" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		local range = if type(arg3) == "number" then arg3 else 22
		spawnConeMist(arg1, arg2, range, FROST_LIGHT, FROST_DEEP)
		return true
	elseif eventKind == "iceWall" and typeof(arg1) == "Vector3" then
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.5,
			to = 11.5,
			color = FROST_LIGHT,
			duration = 0.38,
			width = 0.6,
			halo = true,
		})
		Vfx.debris({
			origin = arg1 + Vector3.new(0, 1.2, 0),
			count = 10,
			radius = 5.5,
			color = FROST_LIGHT,
			accentColor = FROST_DEEP,
			speed = 18,
			upSpeed = 20,
			duration = 0.55,
			size = 0.65,
		})
		return true
	elseif eventKind == "frostNova" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 13
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.3, arg1.Z),
			from = 1.5,
			to = rad,
			color = FROST_LIGHT,
			duration = 0.45,
			width = 0.85,
			halo = true,
		})
		Vfx.burst({
			position = arg1 + Vector3.new(0, 1.4, 0),
			color = FROST_LIGHT,
			fadeTo = FROST_DEEP,
			count = 20,
			speed = NumberRange.new(12, 26),
			lifetime = NumberRange.new(0.32, 0.62),
			size = 1.2,
			texture = "spark",
			drag = 4,
		})
		Vfx.flash({
			position = arg1 + Vector3.new(0, 2, 0),
			color = FROST_LIGHT,
			range = 26,
			brightness = 4,
			duration = 0.35,
		})
		return true
	elseif eventKind == "reliquaryShatter" and typeof(arg1) == "Vector3" then
		ImpactVfx.play("chainSnap", arg1 + Vector3.new(0, 2.2, 0))
		Vfx.debris({
			origin = arg1 + Vector3.new(0, 2.5, 0),
			count = 14,
			radius = 2.2,
			color = FROST_LIGHT,
			accentColor = FROST_DEEP,
			speed = 24,
			upSpeed = 18,
			duration = 0.65,
			size = 0.6,
		})
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.35, arg1.Z),
			from = 1.2,
			to = 10.5,
			color = FROST_DEEP,
			duration = 0.42,
			width = 0.7,
		})
		return true
	elseif eventKind == "necroSummon" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 9
		GroundAoE.playOneShot("inquisitorShadow", Vector3.new(arg1.X, 0, arg1.Z), rad, 0.55, 0.6)
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.2,
			to = rad,
			color = NECRO_GREEN,
			duration = 0.48,
			width = 0.65,
			halo = true,
		})
		Vfx.burst({
			position = arg1 + Vector3.new(0, 0.8, 0),
			color = NECRO_GREEN,
			fadeTo = NECRO_VIOLET,
			count = 18,
			speed = NumberRange.new(6, 18),
			lifetime = NumberRange.new(0.4, 0.75),
			size = 1.5,
			texture = "smoke",
			drag = 2.5,
		})
		return true
	elseif eventKind == "boneLink" then
		local fromPos = bodyPosOf(arg1)
		local toPos = bodyPosOf(arg2)
		if fromPos and toPos then
			Vfx.tether({
				from = fromPos + Vector3.new(0, 2.2, 0),
				to = toPos + Vector3.new(0, 2.2, 0),
				color = BONE_IVORY,
				coreColor = NECRO_VIOLET,
				duration = 0.7,
				width = 0.9,
				curve = 2.2,
				textureKey = "beamEnergy",
				textureSpeed = 4.2,
				textureLength = 5.5,
			})
			Vfx.ring({
				position = Vector3.new(toPos.X, 0.3, toPos.Z),
				from = 1.2,
				to = 6.2,
				color = BONE_IVORY,
				duration = 0.4,
				width = 0.5,
			})
		end
		return true
	elseif eventKind == "spectralStep" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		local rad = if type(arg3) == "number" then arg3 else 9
		Vfx.burst({
			position = arg1 + Vector3.new(0, 1.8, 0),
			color = NECRO_VIOLET,
			fadeTo = Color3.fromRGB(28, 14, 42),
			count = 24,
			speed = NumberRange.new(4, 14),
			lifetime = NumberRange.new(0.8, 1.5),
			size = 3.2,
			texture = "smoke",
			drag = 3,
		})
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.5,
			to = rad,
			color = NECRO_VIOLET,
			duration = 0.5,
			width = 0.65,
		})
		ImpactVfx.play("shadowPoof", arg2 + Vector3.new(0, 1.4, 0))
		return true
	elseif eventKind == "miasmaSpray" and typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
		local range = if type(arg3) == "number" then arg3 else 18
		spawnConeMist(arg1, arg2, range, MIASMA_GREEN, MIASMA_DARK)
		return true
	elseif eventKind == "sporeCloud" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 10
		Vfx.burst({
			position = arg1 + Vector3.new(0, 1.8, 0),
			color = MIASMA_GREEN,
			fadeTo = MIASMA_DARK,
			count = 26,
			speed = NumberRange.new(5, 16),
			lifetime = NumberRange.new(1.1, 2.0),
			size = 3.6,
			texture = "smoke",
			drag = 2.5,
		})
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.2,
			to = rad,
			color = MIASMA_GREEN,
			duration = 0.55,
			width = 0.7,
		})
		return true
	elseif eventKind == "alchemistChain" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 14
		GroundAoE.playOneShot("artilleroAcid", Vector3.new(arg1.X, 0, arg1.Z), rad, 0.5, 0.65)
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.4, arg1.Z),
			from = 1.6,
			to = rad,
			color = MIASMA_GREEN,
			duration = 0.45,
			width = 1.0,
			halo = true,
		})
		Vfx.debris({
			origin = arg1 + Vector3.new(0, 1.8, 0),
			count = 16,
			radius = 3.5,
			color = MIASMA_GREEN,
			accentColor = Color3.fromRGB(220, 255, 175),
			speed = 26,
			upSpeed = 22,
			duration = 0.65,
			size = 0.65,
		})
		Vfx.flash({
			position = arg1 + Vector3.new(0, 2.2, 0),
			color = MIASMA_GREEN,
			range = 34,
			brightness = 5,
			duration = 0.4,
		})
		return true
	elseif eventKind == "gargoylePetrify" then
		local pos = bodyPosOf(arg1)
		if pos then
			Vfx.ring({
				position = Vector3.new(pos.X, 0.25, pos.Z),
				from = 1.0,
				to = 6.5,
				color = Color3.fromRGB(165, 165, 172),
				duration = 0.35,
				width = 0.55,
			})
			Vfx.debris({
				origin = pos,
				count = 10,
				radius = 2.0,
				color = Color3.fromRGB(115, 115, 122),
				accentColor = Color3.fromRGB(185, 185, 192),
				speed = 14,
				upSpeed = 12,
				duration = 0.48,
				size = 0.55,
			})
		end
		return true
	elseif eventKind == "preacherFlash" and typeof(arg1) == "Vector3" then
		local range = if type(arg3) == "number" then arg3 else 12
		Vfx.flash({
			position = arg1 + Vector3.new(0, 2.6, 0),
			color = GOLD_FLASH,
			range = range * 2.2,
			brightness = 6,
			duration = 0.32,
		})
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.4, arg1.Z),
			from = 1.2,
			to = range,
			color = GOLD_FLASH,
			duration = 0.3,
			width = 0.8,
			halo = true,
		})
		return true
	elseif eventKind == "contactDeathArc" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 6
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.35, arg1.Z),
			from = 1.0,
			to = rad + 1.5,
			color = Color3.fromRGB(60, 235, 255),
			duration = 0.32,
			width = 0.75,
			halo = true,
		})
		Vfx.burst({
			position = arg1 + Vector3.new(0, 1.5, 0),
			color = Color3.fromRGB(140, 248, 255),
			fadeTo = Color3.fromRGB(45, 145, 255),
			count = 16,
			speed = NumberRange.new(12, 24),
			lifetime = NumberRange.new(0.2, 0.42),
			size = 0.85,
			texture = "spark",
		})
		return true
	elseif eventKind == "unstableFuse" and typeof(arg1) == "Vector3" then
		local dur = if type(arg2) == "number" then arg2 else 0.6
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.2,
			to = 10.0,
			color = Color3.fromRGB(255, 118, 38),
			duration = dur,
			width = 0.7,
			halo = true,
		})
		return true
	elseif eventKind == "colossusStomp" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 10.5
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.25, arg1.Z),
			from = 1.4,
			to = rad,
			color = Color3.fromRGB(255, 178, 86),
			duration = 0.38,
			width = 0.75,
			halo = true,
		})
		Vfx.debris({
			origin = Vector3.new(arg1.X, 0.6, arg1.Z),
			count = 10,
			radius = 3.2,
			color = Color3.fromRGB(110, 96, 86),
			accentColor = Color3.fromRGB(255, 165, 65),
			speed = 18,
			upSpeed = 16,
			duration = 0.5,
			size = 0.6,
		})
		return true
	elseif eventKind == "minigunSteam" and typeof(arg1) == "Vector3" then
		local rad = if type(arg2) == "number" then arg2 else 5
		local dur = if type(arg3) == "number" then arg3 else 1.0
		Vfx.ring({
			position = Vector3.new(arg1.X, 0.3, arg1.Z),
			from = 1.0,
			to = rad + 1.2,
			color = STEAM_WHITE,
			duration = math.min(dur, 0.6),
			width = 0.6,
		})
		Vfx.burst({
			position = arg1 + Vector3.new(0, 1.8, 0),
			color = STEAM_WHITE,
			fadeTo = Color3.fromRGB(165, 175, 185),
			count = 20,
			speed = NumberRange.new(6, 15),
			lifetime = NumberRange.new(0.45, 0.85),
			size = 2.4,
			texture = "smoke",
			drag = 3,
		})
		return true
	elseif eventKind == "synergyLink" then
		local fromPos = bodyPosOf(arg1)
		local toPos = bodyPosOf(arg2)
		local tint = if typeof(arg3) == "Color3" then arg3 else GOLD_FLASH
		if fromPos and toPos then
			Vfx.tether({
				from = fromPos + Vector3.new(0, 2.6, 0),
				to = toPos + Vector3.new(0, 2.6, 0),
				color = tint,
				coreColor = Color3.new(1, 1, 1),
				duration = 0.65,
				width = 1.05,
				curve = 3.0,
				textureKey = "beamEnergy",
				textureSpeed = 5.5,
				textureLength = 5.0,
			})
			Vfx.ring({
				position = Vector3.new(fromPos.X, 0.3, fromPos.Z),
				from = 1.2,
				to = 6.2,
				color = tint,
				duration = 0.42,
				width = 0.6,
				halo = true,
			})
			Vfx.ring({
				position = Vector3.new(toPos.X, 0.3, toPos.Z),
				from = 1.2,
				to = 6.8,
				color = tint,
				duration = 0.46,
				width = 0.65,
				halo = true,
			})
			Vfx.flash({
				position = toPos + Vector3.new(0, 2.8, 0),
				color = tint,
				range = 18,
				brightness = 3.0,
				duration = 0.28,
			})
		end
		return true
	end
	local _ = arg4
	return false
end

return EnemyExpandedVfx
