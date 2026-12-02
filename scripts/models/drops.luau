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

-- Gothic emerald alchemical elixir vial: instantly readable as a heal pickup from the isometric camera.
local function buildDropHeal(): any
	local model = Instance.new("Model")
	model.Name = "DropHeal"
	local green = Color3.fromRGB(72, 232, 134)
	local brass = Color3.fromRGB(196, 152, 74)
	local iron = Color3.fromRGB(46, 42, 54)
	local cork = Color3.fromRGB(122, 78, 46)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.55, 1.55, 1.55),
		cframe = CFrame.new(0, -0.15, 0),
		color = green,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	core.Parent = model
	addLight(core, green)

	local baseCup = makePart({
		name = "BaseFiligree",
		size = Vector3.new(1.25, 0.35, 1.25),
		cframe = CFrame.new(0, -0.92, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = iron,
		material = Enum.Material.Metal,
		anchored = true,
	})
	baseCup.Parent = model

	local neck = makePart({
		name = "FlaskNeck",
		size = Vector3.new(0.62, 0.65, 0.62),
		cframe = CFrame.new(0, 0.72, 0),
		color = brass,
		material = Enum.Material.Metal,
		anchored = true,
	})
	neck.Parent = model

	local collar = makePart({
		name = "BrassCollar",
		size = Vector3.new(0.86, 0.2, 0.86),
		cframe = CFrame.new(0, 0.52, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = brass,
		material = Enum.Material.Metal,
		anchored = true,
	})
	collar.Parent = model

	local stopper = makePart({
		name = "CorkStopper",
		size = Vector3.new(0.46, 0.38, 0.46),
		cframe = CFrame.new(0, 1.15, 0),
		color = cork,
		material = Enum.Material.Wood,
		anchored = true,
	})
	stopper.Parent = model

	-- Subtle luminous alchemical cross emblem floating over the flask belly.
	local crossV = makePart({
		name = "EmblemV",
		size = Vector3.new(0.28, 0.95, 1.62),
		cframe = CFrame.new(0, -0.15, 0),
		color = Color3.fromRGB(220, 255, 232),
		material = Enum.Material.Neon,
		anchored = true,
	})
	crossV.Parent = model
	local crossH = makePart({
		name = "EmblemH",
		size = Vector3.new(0.95, 0.28, 1.62),
		cframe = CFrame.new(0, -0.15, 0),
		color = Color3.fromRGB(220, 255, 232),
		material = Enum.Material.Neon,
		anchored = true,
	})
	crossH.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.75, 2.75, 2.75),
		cframe = CFrame.new(0, 0, 0),
		color = green,
		material = Enum.Material.Neon,
		transparency = 0.76,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Gothic blood-ember ruby relic set in forged dark iron & brass filigree: damage boost pickup.
local function buildDropDamage(): any
	local model = Instance.new("Model")
	model.Name = "DropDamage"
	local crimson = Color3.fromRGB(238, 62, 44)
	local gold = Color3.fromRGB(242, 184, 72)
	local iron = Color3.fromRGB(44, 38, 52)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.25, 1.25, 1.25),
		cframe = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		color = crimson,
		material = Enum.Material.Neon,
		anchored = true,
	})
	core.Parent = model
	addLight(core, crimson)

	local spire = makePart({
		name = "Spire",
		size = Vector3.new(0.46, 2.5, 0.46),
		cframe = CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	spire.Parent = model

	-- Forged iron reliquary cradle framing the ruby ember.
	for _, side in ipairs({ -1, 1 }) do
		local claw = makePart({
			name = `IronClaw_{side}`,
			size = Vector3.new(0.28, 1.75, 0.34),
			cframe = CFrame.new(side * 0.78, -0.05, 0) * CFrame.Angles(0, 0, math.rad(side * 16)),
			color = iron,
			material = Enum.Material.Metal,
			anchored = true,
		})
		claw.Parent = model
	end
	local crownBand = makePart({
		name = "BrassBand",
		size = Vector3.new(1.5, 0.24, 1.5),
		cframe = CFrame.new(0, -0.78, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = gold,
		material = Enum.Material.Metal,
		anchored = true,
	})
	crownBand.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.75, 2.75, 2.75),
		cframe = CFrame.new(0, 0, 0),
		color = crimson,
		material = Enum.Material.Neon,
		transparency = 0.76,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Moonlit silver-azure winged wind relic: movement speed boost pickup.
local function buildDropSpeed(): any
	local model = Instance.new("Model")
	model.Name = "DropSpeed"
	local moonBlue = Color3.fromRGB(132, 202, 248)
	local silver = Color3.fromRGB(224, 232, 244)
	local brass = Color3.fromRGB(198, 158, 78)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.28, 1.28, 1.28),
		cframe = CFrame.new(0, 0, 0),
		color = moonBlue,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	core.Parent = model
	addLight(core, moonBlue)

	local ring = makePart({
		name = "BrassHalo",
		size = Vector3.new(1.55, 0.22, 1.55),
		cframe = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(35), 0, math.rad(25)),
		color = brass,
		material = Enum.Material.Metal,
		anchored = true,
	})
	ring.Parent = model

	-- Layered heraldic silver-moon wing pinions flanking the wind stone.
	for _, side in ipairs({ -1, 1 }) do
		local upperWing = makePart({
			name = `WingUpper_{side}`,
			size = Vector3.new(0.24, 1.55, 0.72),
			cframe = CFrame.new(side * 0.98, 0.24, 0) * CFrame.Angles(0, 0, math.rad(-side * 32)),
			color = silver,
			material = Enum.Material.Neon,
			anchored = true,
		})
		upperWing.Parent = model
		local lowerWing = makePart({
			name = `WingLower_{side}`,
			size = Vector3.new(0.2, 1.05, 0.56),
			cframe = CFrame.new(side * 0.82, -0.32, 0.08) * CFrame.Angles(0, 0, math.rad(-side * 18)),
			color = brass,
			material = Enum.Material.Metal,
			anchored = true,
		})
		lowerWing.Parent = model
	end

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.75, 2.75, 2.75),
		cframe = CFrame.new(0, 0, 0),
		color = moonBlue,
		material = Enum.Material.Neon,
		transparency = 0.76,
		shape = Enum.PartType.Ball,
		anchored = true,
	})
	aura.Parent = model

	model.PrimaryPart = core
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Sanctified forged-iron & burnished-gold medieval heater shield relic: 50% defense buff pickup.
local function buildDropDefense(): any
	local model = Instance.new("Model")
	model.Name = "DropDefense"
	local gold = Color3.fromRGB(238, 192, 82)
	local iron = Color3.fromRGB(48, 44, 62)
	local sanctumBlue = Color3.fromRGB(98, 152, 232)

	local core = makePart({
		name = "Core",
		size = Vector3.new(1.7, 1.9, 0.42),
		cframe = CFrame.new(0, 0.1, 0),
		color = iron,
		material = Enum.Material.Metal,
		anchored = true,
	})
	core.Parent = model
	addLight(core, gold)

	local bottomTip = makePart({
		name = "BottomTip",
		size = Vector3.new(1.2, 1.2, 0.4),
		cframe = CFrame.new(0, -0.78, 0) * CFrame.Angles(0, 0, math.rad(45)),
		color = iron,
		material = Enum.Material.Metal,
		anchored = true,
	})
	bottomTip.Parent = model

	local inlay = makePart({
		name = "ShieldInlay",
		size = Vector3.new(1.28, 1.48, 0.48),
		cframe = CFrame.new(0, 0.08, 0),
		color = sanctumBlue,
		material = Enum.Material.Neon,
		anchored = true,
	})
	inlay.Parent = model

	local trim = makePart({
		name = "Trim",
		size = Vector3.new(0.36, 2.15, 0.56),
		cframe = CFrame.new(0, -0.05, 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	trim.Parent = model

	local crossTrim = makePart({
		name = "CrossTrim",
		size = Vector3.new(1.82, 0.36, 0.56),
		cframe = CFrame.new(0, 0.22, 0),
		color = gold,
		material = Enum.Material.Neon,
		anchored = true,
	})
	crossTrim.Parent = model

	local aura = makePart({
		name = "Aura",
		size = Vector3.new(2.9, 2.9, 2.9),
		cframe = CFrame.new(0, 0, 0),
		color = gold,
		material = Enum.Material.Neon,
		transparency = 0.76,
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
