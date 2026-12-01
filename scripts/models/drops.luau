--!strict
-- Buff pickups dropped by enemies: heal, damage, speed and defense.
-- Loaded by scripts/generate-models.luau. Generator-owned output: see assets/README.md.

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local addLight = Parts.addLight

-- Emerald glowing cross: instantly readable as a heal pickup from the isometric camera.
local function buildDropHeal(): any
	local model = Instance.new("Model")
	model.Name = "DropHeal"
	local green = Color3.fromRGB(80, 245, 130)

	local core = makePart({
		name = "Core",
		size = Vector3.new(0.65, 2.0, 0.65),
		cframe = CFrame.new(0, 0, 0),
		color = green,
		material = Enum.Material.Neon,
		anchored = true,
	})
	core.Parent = model
	addLight(core, green)

	local crossBar = makePart({
		name = "CrossBar",
		size = Vector3.new(2.0, 0.65, 0.65),
		cframe = CFrame.new(0, 0, 0),
		color = green,
		material = Enum.Material.Neon,
		anchored = true,
	})
	crossBar.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.7, 2.7, 2.7),
		cframe = CFrame.new(0, 0, 0),
		color = green,
		material = Enum.Material.Neon,
		transparency = 0.75,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Fiery orange-red diamond crystal: damage boost pickup.
local function buildDropDamage(): any
	local model = Instance.new("Model")
	model.Name = "DropDamage"
	local orange = Color3.fromRGB(255, 95, 55)
	local gold = Color3.fromRGB(255, 190, 75)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.25, 1.25, 1.25),
		cframe = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		color = orange,
		material = Enum.Material.Neon,
		anchored = true,
	})
	core.Parent = model
	addLight(core, orange)

	local spike = makePart({
		name = "Spike",
		size = Vector3.new(0.55, 2.4, 0.55),
		cframe = CFrame.new(0, 0, 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	spike.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.7, 2.7, 2.7),
		cframe = CFrame.new(0, 0, 0),
		color = orange,
		material = Enum.Material.Neon,
		transparency = 0.75,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Electric cyan winged orb: movement speed boost pickup.
local function buildDropSpeed(): any
	local model = Instance.new("Model")
	model.Name = "DropSpeed"
	local cyan = Color3.fromRGB(70, 225, 255)
	local ice = Color3.fromRGB(190, 245, 255)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.35, 1.35, 1.35),
		cframe = CFrame.new(0, 0, 0),
		color = cyan,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	core.Parent = model
	addLight(core, cyan)

	local wingLeft = makePart({
		name = "WingLeft",
		size = Vector3.new(0.28, 1.35, 0.85),
		cframe = CFrame.new(-0.95, 0.15, 0) * CFrame.Angles(0, 0, math.rad(28)),
		color = ice,
		material = Enum.Material.Neon,
		anchored = true,
	})
	wingLeft.Parent = model

	local wingRight = makePart({
		name = "WingRight",
		size = Vector3.new(0.28, 1.35, 0.85),
		cframe = CFrame.new(0.95, 0.15, 0) * CFrame.Angles(0, 0, math.rad(-28)),
		color = ice,
		material = Enum.Material.Neon,
		anchored = true,
	})
	wingRight.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.7, 2.7, 2.7),
		cframe = CFrame.new(0, 0, 0),
		color = cyan,
		material = Enum.Material.Neon,
		transparency = 0.75,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Royal blue & gold shield emblem: periodic 50% defense buff pickup.
local function buildDropDefense(): any
	local model = Instance.new("Model")
	model.Name = "DropDefense"
	local royal = Color3.fromRGB(75, 145, 255)
	local gold = Color3.fromRGB(255, 215, 95)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.65, 1.85, 0.45),
		cframe = CFrame.new(0, 0.1, 0),
		color = royal,
		material = Enum.Material.Neon,
		anchored = true,
	})
	core.Parent = model
	addLight(core, royal)

	local bottomTip = makePart({
		name = "BottomTip",
		size = Vector3.new(1.15, 1.15, 0.42),
		cframe = CFrame.new(0, -0.75, 0) * CFrame.Angles(0, 0, math.rad(45)),
		color = royal,
		material = Enum.Material.Neon,
		anchored = true,
	})
	bottomTip.Parent = model

	local trim = makePart({
		name = "Trim",
		size = Vector3.new(0.42, 2.05, 0.56),
		cframe = CFrame.new(0, -0.05, 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	trim.Parent = model

	local crossTrim = makePart({
		name = "CrossTrim",
		size = Vector3.new(1.8, 0.38, 0.56),
		cframe = CFrame.new(0, 0.2, 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	crossTrim.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.9, 2.9, 2.9),
		cframe = CFrame.new(0, 0, 0),
		color = royal,
		material = Enum.Material.Neon,
		transparency = 0.74,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

return {
	{ file = "DropHeal.rbxmx", build = buildDropHeal },
	{ file = "DropDamage.rbxmx", build = buildDropDamage },
	{ file = "DropSpeed.rbxmx", build = buildDropSpeed },
	{ file = "DropDefense.rbxmx", build = buildDropDefense },
}
