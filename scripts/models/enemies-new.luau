--!strict
--[[
	Tactical combat prop `.rbxmx` models for expanded enemy abilities:
	  - IceWallSegment (Muro de Carámbanos — Caballero de la Ventisca)
	  - SmokeDecoy     (Señuelo de Humo — Inquisidor Sombrío)

	The 3 new Gothic enemies (`EnemyFrostKnight`, `EnemyNecromancer`, `EnemySkeleton`) and the
	reworked Plague Alchemist (`EnemyArea`) are Blender-owned skinned rigs (`BLENDER_OWNED` in
	`scripts/build-models.luau`).
]]

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local addLight = Parts.addLight

--=============================================================================
-- Muro de Carámbanos segment (IceWallSegment.rbxmx)
--=============================================================================

local function buildIceWallSegment(): any
	local model = Instance.new("Model")
	model.Name = "IceWallSegment"

	local iceCore = Color3.fromRGB(115, 222, 255)
	local iceRim = Color3.fromRGB(198, 244, 255)

	local core = makePart({
		name = "Core",
		size = Vector3.new(3.4, 7.2, 2.2),
		cframe = CFrame.new(0, 3.6, 0),
		color = iceCore,
		material = Enum.Material.Ice,
		transparency = 0.14,
		anchored = true,
		castShadow = true,
	})
	core.CanCollide = true
	core.CanQuery = true
	core.Parent = model
	addLight(core, iceCore)

	local spikes = {
		{
			name = "SpikeCenter",
			size = Vector3.new(1.4, 3.2, 1.2),
			cf = CFrame.new(0, 7.9, 0) * CFrame.Angles(0, math.rad(45), 0),
		},
		{
			name = "SpikeLeft",
			size = Vector3.new(1.1, 2.4, 1.0),
			cf = CFrame.new(-1.1, 6.9, 0.1) * CFrame.Angles(0, math.rad(18), math.rad(16)),
		},
		{
			name = "SpikeRight",
			size = Vector3.new(1.1, 2.5, 1.0),
			cf = CFrame.new(1.1, 7.0, -0.1) * CFrame.Angles(0, math.rad(-20), math.rad(-14)),
		},
		{ name = "BaseFrost", size = Vector3.new(4.1, 0.9, 2.9), cf = CFrame.new(0, 0.45, 0) },
	}
	for _, s in ipairs(spikes) do
		local p = makePart({
			name = s.name,
			size = s.size,
			cframe = s.cf,
			color = iceRim,
			material = Enum.Material.Ice,
			transparency = 0.08,
			anchored = true,
			castShadow = true,
		})
		p.Parent = model
	end

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

--=============================================================================
-- Señuelo de Humo del Inquisidor (SmokeDecoy.rbxmx)
--=============================================================================

local function buildSmokeDecoy(): any
	local model = Instance.new("Model")
	model.Name = "SmokeDecoy"

	local smokeDark = Color3.fromRGB(58, 28, 92)
	local smokeGlow = Color3.fromRGB(168, 86, 255)

	local body = makePart({
		name = "Body",
		size = Vector3.new(2.2, 4.4, 1.6),
		cframe = CFrame.new(0, 2.2, 0),
		color = smokeDark,
		material = Enum.Material.ForceField,
		transparency = 0.25,
		anchored = true,
		castShadow = false,
	})
	body.Parent = model

	local cloak = makePart({
		name = "SmokeCloak",
		size = Vector3.new(2.8, 3.8, 1.9),
		cframe = CFrame.new(0, 1.9, 0.1),
		color = smokeDark,
		material = Enum.Material.Neon,
		transparency = 0.48,
		anchored = true,
	})
	cloak.Parent = model

	local head = makePart({
		name = "SmokeHead",
		size = Vector3.new(1.1, 1.15, 1.1),
		cframe = CFrame.new(0, 4.35, -0.05),
		color = smokeGlow,
		material = Enum.Material.Neon,
		transparency = 0.35,
		anchored = true,
	})
	head.Parent = model
	addLight(head, smokeGlow)

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

return {
	{ file = "IceWallSegment.rbxmx", build = buildIceWallSegment },
	{ file = "SmokeDecoy.rbxmx", build = buildSmokeDecoy },
}
