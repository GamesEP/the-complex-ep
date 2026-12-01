--!strict
-- Player weapons: the test sword everyone fights with (Pillar 1), and the unused legacy greatsword.
-- Loaded by scripts/generate-models.luau. Generator-owned output: see assets/README.md.

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local weld = Parts.weld

-- Test sword equipped in the player's right hand. Grip sits at the origin with the blade extending
-- along -Z; CombatService mounts it pitched forward by `Config.SWORD_GRIP_PITCH` so the blade is
-- held out in front rather than hanging along the forearm.
--
-- Scaled by SWORD_SCALE as a whole. At full size (5.4 studs) the blade reached 2 studs *under* the
-- floor in idle, because the right hand of an R15 character rests only ~2 studs up; 0.8 together
-- with the grip pitch keeps the tip above the floor through idle, walking and the combo.
local SWORD_SCALE = 0.8

local function buildTestSword(): any
	local model = Instance.new("Model")
	model.Name = "TestSword"

	local function size(x: number, y: number, z: number): any
		return Vector3.new(x, y, z) * SWORD_SCALE
	end
	local function at(z: number): any
		return CFrame.new(0, 0, z * SWORD_SCALE)
	end

	local grip = makePart({
		name = "Grip",
		size = size(0.26, 0.26, 1.15),
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(40, 44, 54),
		material = Enum.Material.SmoothPlastic,
		anchored = false,
	})
	grip.Parent = model

	local parts = {
		makePart({
			name = "Pommel",
			size = size(0.42, 0.42, 0.42),
			cframe = at(0.65),
			color = Color3.fromRGB(220, 185, 95),
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			anchored = false,
		}),
		makePart({
			name = "Guard",
			size = size(1.45, 0.28, 0.34),
			cframe = at(-0.62),
			color = Color3.fromRGB(230, 195, 105),
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
		makePart({
			name = "Blade",
			size = size(0.42, 0.14, 3.6),
			cframe = at(-2.55),
			color = Color3.fromRGB(215, 225, 240),
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
		makePart({
			name = "BladeCore",
			size = size(0.16, 0.18, 3.2),
			cframe = at(-2.45),
			color = Color3.fromRGB(115, 210, 255),
			material = Enum.Material.Neon,
			anchored = false,
		}),
		makePart({
			name = "BladeTip",
			size = size(0.32, 0.13, 0.65),
			cframe = at(-4.45) * CFrame.Angles(0, math.rad(45), 0),
			color = Color3.fromRGB(215, 225, 240),
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
	}

	for _, part in ipairs(parts) do
		part.Parent = model
		weld(grip, part)
	end

	model.PrimaryPart = grip
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Any weapon besides the test sword. Same convention as the test sword: `Grip` at the origin, the
-- weapon extending along -Z. CombatService welds `Grip` to a hand's grip attachment turned by the
-- model's `GripPitch` / `GripYaw` / `GripRoll` attributes (degrees), so each weapon carries the way
-- it is held instead of a table of angles in code.
local function assembleWeapon(name: string, grip: any, parts: { any }, pitch: number, yaw: number?, roll: number?): any
	local model = Instance.new("Model")
	model.Name = name
	grip.Parent = model
	for _, part in ipairs(parts) do
		part.Parent = model
		weld(grip, part)
	end
	model.PrimaryPart = grip
	model.WorldPivot = CFrame.new(0, 0, 0)
	model:SetAttribute("GripPitch", pitch)
	model:SetAttribute("GripYaw", yaw or 0)
	model:SetAttribute("GripRoll", roll or 0)
	return model
end

local STEEL = Color3.fromRGB(205, 214, 228)
local DARK = Color3.fromRGB(36, 40, 50)
local GOLD = Color3.fromRGB(230, 190, 95)
local CORE_BLUE = Color3.fromRGB(85, 195, 255)

-- Legacy heavy greatsword, kept for reference: nothing equips it.
local function buildGreatsword(): any
	local grip = makePart({
		name = "Grip",
		size = Vector3.new(0.3, 0.3, 1.1),
		cframe = CFrame.new(0, 0, 0),
		color = DARK,
		anchored = false,
	})
	return assembleWeapon("WeaponGreatsword", grip, {
		makePart({
			name = "Pommel",
			size = Vector3.new(0.42, 0.42, 0.42),
			cframe = CFrame.new(0, 0, 0.62),
			color = GOLD,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			anchored = false,
		}),
		makePart({
			name = "Guard",
			size = Vector3.new(1.7, 0.32, 0.36),
			cframe = CFrame.new(0, 0, -0.6),
			color = GOLD,
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
		makePart({
			name = "Blade",
			size = Vector3.new(0.62, 0.18, 2.9),
			cframe = CFrame.new(0, 0, -2.2),
			color = STEEL,
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
		makePart({
			name = "BladeCore",
			size = Vector3.new(0.2, 0.22, 2.5),
			cframe = CFrame.new(0, 0, -2.1),
			color = CORE_BLUE,
			material = Enum.Material.Neon,
			anchored = false,
		}),
		makePart({
			name = "BladeTip",
			size = Vector3.new(0.44, 0.17, 0.55),
			cframe = CFrame.new(0, 0, -3.78) * CFrame.Angles(0, math.rad(45), 0),
			color = STEEL,
			material = Enum.Material.Metal,
			anchored = false,
			castShadow = true,
		}),
	}, 70)
end

return {
	{ file = "TestSword.rbxmx", build = buildTestSword },
	{ file = "WeaponGreatsword.rbxmx", build = buildGreatsword },
}
