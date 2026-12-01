--!strict
-- Ranged enemies: historical record of the pre-Gothic part-built trooper variants.
-- No longer loaded by scripts/generate-models.luau: the four Cazadores are Blender-authored
-- Gothic skinned rigs (`docs/combat.md`, "Gothic skinned rigs"; see assets/README.md).

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local rigJoint = Parts.rigJoint

-- Rigged cobalt-and-steel ranged trooper in 3 energy weapon variants (`rifle`, `shotgun`, `plasma`).
-- Fits inside `Config.ENEMY_KINDS.ranged.size` (3x5x3) with feet flush at local Y = -2.5 (ground y = 0
-- when `Body` sits at Y = 2.5). Uses the same `Group`-tagged Motor6D pivots so `EnemyAnimator` drives
-- walking/strafing, weapon recoil on fire, and death collapses cleanly.
local function buildEnemyRangedVariant(modelName: string, weapon: string): any
	local model = Instance.new("Model")
	model.Name = modelName

	local armorBlue = Color3.fromRGB(58, 118, 218)
	local armorDarkBlue = Color3.fromRGB(34, 68, 138)
	local chassis = Color3.fromRGB(38, 44, 56)
	local steel = Color3.fromRGB(82, 92, 110)
	local steelLight = Color3.fromRGB(132, 146, 168)
	local cyanGlow = if weapon == "shotgun"
		then Color3.fromRGB(95, 240, 255)
		elseif weapon == "plasma" then Color3.fromRGB(120, 195, 255)
		elseif weapon == "minigun" then Color3.fromRGB(255, 195, 55)
		else Color3.fromRGB(70, 220, 255)

	local PIVOT_TORSO = CFrame.new(0, -0.5, 0)
	local PIVOT_HEAD = CFrame.new(0, 0.92, -0.04)
	local PIVOT_LEFT_LEG = CFrame.new(-0.5, -0.82, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.5, -0.82, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-1.26, 0.48, -0.05)
	local PIVOT_RIGHT_ARM = CFrame.new(1.26, 0.48, -0.05)

	local body = makePart({
		name = "Body",
		size = Vector3.new(1.85, 1.5, 1.3),
		cframe = CFrame.new(0, 0, 0),
		color = armorBlue,
		transparency = 1,
		anchored = true,
		castShadow = false,
	})
	body.Parent = model

	local function addLimb(
		group: string,
		pivot: any,
		props: {
			name: string,
			size: any,
			cframe: any,
			color: any,
			material: any?,
			shape: any?,
			castShadow: boolean?,
		}
	)
		local p = makePart({
			name = props.name,
			size = props.size,
			cframe = props.cframe,
			color = props.color,
			material = props.material,
			shape = props.shape,
			anchored = false,
			castShadow = props.castShadow,
		})
		p.Parent = model
		rigJoint(body, p, pivot, group)
	end

	addLimb("torso", PIVOT_TORSO, {
		name = "TorsoCore",
		size = Vector3.new(1.85, 1.5, 1.3),
		cframe = CFrame.new(0, 0, 0),
		color = armorBlue,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Sleek tactical legs (feet flush at local Y = -2.5).
	addLimb("torso", PIVOT_TORSO, {
		name = "Pelvis",
		size = Vector3.new(1.48, 0.48, 1.08),
		cframe = CFrame.new(0, -0.8, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftLeg",
		size = Vector3.new(0.58, 1.44, 0.68),
		cframe = CFrame.new(-0.5, -1.62, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftFoot",
		size = Vector3.new(0.68, 0.34, 1.12),
		cframe = CFrame.new(-0.5, -2.33, -0.14),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightLeg",
		size = Vector3.new(0.58, 1.44, 0.68),
		cframe = CFrame.new(0.5, -1.62, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightFoot",
		size = Vector3.new(0.68, 0.34, 1.12),
		cframe = CFrame.new(0.5, -2.33, -0.14),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Torso armor + dorsal energy capacitor cell + shoulder pads.
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestPlate",
		size = Vector3.new(1.72, 0.96, 0.38),
		cframe = CFrame.new(0, 0.16, -0.62),
		color = armorDarkBlue,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestCore",
		size = Vector3.new(0.42, 0.42, 0.18),
		cframe = CFrame.new(0, 0.18, -0.8),
		color = cyanGlow,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "EnergyPack",
		size = Vector3.new(1.25, 1.35, 0.68),
		cframe = CFrame.new(0, 0.2, 0.85),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "PackCoil",
		size = Vector3.new(0.52, 0.95, 0.24),
		cframe = CFrame.new(0, 0.22, 1.22),
		color = cyanGlow,
		material = Enum.Material.Neon,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftShoulder",
		size = Vector3.new(0.78, 0.78, 1.15),
		cframe = CFrame.new(-1.25, 0.54, 0) * CFrame.Angles(0, 0, math.rad(12)),
		color = armorBlue,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightShoulder",
		size = Vector3.new(0.82, 0.82, 1.18),
		cframe = CFrame.new(1.25, 0.54, 0) * CFrame.Angles(0, 0, math.rad(-12)),
		color = armorBlue,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Recon/sniper helmet with glowing cyan optic visor & comms antenna.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.18, 1.1, 1.28),
		cframe = CFrame.new(0, 1.4, -0.06),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "HelmetTop",
		size = Vector3.new(0.95, 0.26, 1.32),
		cframe = CFrame.new(0, 1.98, -0.02),
		color = armorBlue,
		material = Enum.Material.Metal,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Visor",
		size = Vector3.new(1.02, 0.34, 0.22),
		cframe = CFrame.new(0, 1.42, -0.68),
		color = cyanGlow,
		material = Enum.Material.Neon,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Antenna",
		size = Vector3.new(0.12, 0.88, 0.12),
		cframe = CFrame.new(-0.56, 2.08, 0.28),
		color = steelLight,
		material = Enum.Material.Metal,
	})

	-- Left support arm angled toward the weapon foregrip.
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftArm",
		size = Vector3.new(0.56, 1.15, 0.62),
		cframe = CFrame.new(-1.12, -0.06, -0.65) * CFrame.Angles(math.rad(72), math.rad(28), 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Right firing arm + variant energy firearm extending forward along -Z.
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightArm",
		size = Vector3.new(0.6, 1.18, 0.66),
		cframe = CFrame.new(1.18, -0.04, -0.58) * CFrame.Angles(math.rad(78), math.rad(-10), 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	if weapon == "minigun" then
		-- Heavy rotary machine gun: armored housing, top carry handle, cylindrical ammo drum,
		-- 4 cylindrical rotary barrels with dual clamp rings, and glowing muzzle flash cage.
		local ammoYellow = Color3.fromRGB(235, 182, 42)
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunHousing",
			size = Vector3.new(0.74, 0.72, 1.95),
			cframe = CFrame.new(1.02, -0.18, -1.72),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "CarryHandle",
			size = Vector3.new(0.16, 0.14, 1.15),
			cframe = CFrame.new(1.02, 0.36, -1.7),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "AmmoDrum",
			size = Vector3.new(0.72, 0.92, 0.92),
			cframe = CFrame.new(1.5, -0.46, -1.65) * CFrame.Angles(0, math.rad(90), 0),
			color = ammoYellow,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		-- 4 cylindrical rotary barrels with mid & front cooling clamp rings.
		for i, off in ipairs({ { -0.16, 0.16 }, { 0.16, 0.16 }, { -0.16, -0.16 }, { 0.16, -0.16 } }) do
			addLimb("rightArm", PIVOT_RIGHT_ARM, {
				name = `MinigunBarrel{i}`,
				size = Vector3.new(2.35, 0.16, 0.16),
				cframe = CFrame.new(1.02 + off[1], -0.16 + off[2], -3.72) * CFrame.Angles(0, math.rad(90), 0),
				color = steelLight,
				material = Enum.Material.Metal,
				shape = Enum.PartType.Cylinder,
				castShadow = true,
			})
		end
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BarrelClampMid",
			size = Vector3.new(0.24, 0.64, 0.64),
			cframe = CFrame.new(1.02, -0.16, -3.35) * CFrame.Angles(0, math.rad(90), 0),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BarrelClampFront",
			size = Vector3.new(0.28, 0.68, 0.68),
			cframe = CFrame.new(1.02, -0.16, -4.38) * CFrame.Angles(0, math.rad(90), 0),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MuzzleFlashPort",
			size = Vector3.new(0.2, 0.56, 0.56),
			cframe = CFrame.new(1.02, -0.16, -4.92) * CFrame.Angles(0, math.rad(90), 0),
			color = cyanGlow,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
		})
	elseif weapon == "shotgun" then
		-- Sculpted twin-barrel energy scattergun: heavy stock, contoured receiver, twin cylindrical
		-- barrels, glowing pump grip, and wide slotted energy muzzle choke.
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunStock",
			size = Vector3.new(0.42, 0.48, 0.95),
			cframe = CFrame.new(0.92, -0.16, -0.68),
			color = chassis,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunBody",
			size = Vector3.new(0.64, 0.56, 1.95),
			cframe = CFrame.new(0.92, -0.08, -1.9),
			color = steel,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunTopRail",
			size = Vector3.new(0.32, 0.14, 1.65),
			cframe = CFrame.new(0.92, 0.24, -1.95),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BarrelLeft",
			size = Vector3.new(1.55, 0.24, 0.24),
			cframe = CFrame.new(0.75, 0.04, -3.22) * CFrame.Angles(0, math.rad(90), 0),
			color = chassis,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BarrelRight",
			size = Vector3.new(1.55, 0.24, 0.24),
			cframe = CFrame.new(1.09, 0.04, -3.22) * CFrame.Angles(0, math.rad(90), 0),
			color = chassis,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "PumpGlow",
			size = Vector3.new(0.68, 0.26, 0.98),
			cframe = CFrame.new(0.92, -0.24, -2.65),
			color = cyanGlow,
			material = Enum.Material.Neon,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MuzzleChoke",
			size = Vector3.new(0.72, 0.34, 0.28),
			cframe = CFrame.new(0.92, 0.04, -3.96),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MuzzleGlow",
			size = Vector3.new(0.6, 0.2, 0.16),
			cframe = CFrame.new(0.92, 0.04, -4.12),
			color = cyanGlow,
			material = Enum.Material.Neon,
		})
	elseif weapon == "plasma" then
		-- Sculpted heavy plasma cannon: contoured chassis, 3 cooling radiator fins, cylindrical
		-- accelerator shroud, glowing core chamber, and suspended plasma muzzle orb.
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunBody",
			size = Vector3.new(0.76, 0.78, 2.35),
			cframe = CFrame.new(1.02, -0.06, -1.92),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "PlasmaCore",
			size = Vector3.new(0.86, 0.34, 1.4),
			cframe = CFrame.new(1.02, 0.02, -2.02),
			color = cyanGlow,
			material = Enum.Material.Neon,
		})
		for f = 1, 3 do
			addLimb("rightArm", PIVOT_RIGHT_ARM, {
				name = `PlasmaFin{f}`,
				size = Vector3.new(0.96, 0.56, 0.16),
				cframe = CFrame.new(1.02, 0.02, -1.42 - f * 0.42),
				color = steel,
				material = Enum.Material.Metal,
			})
		end
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "PlasmaShroud",
			size = Vector3.new(1.05, 0.58, 0.58),
			cframe = CFrame.new(1.02, -0.02, -3.38) * CFrame.Angles(0, math.rad(90), 0),
			color = steelLight,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MuzzleOrb",
			size = Vector3.new(0.5, 0.5, 0.5),
			cframe = CFrame.new(1.02, -0.02, -3.96),
			color = cyanGlow,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
		})
	else
		-- Default `rifle`: precision plasma rail-rifle with stock, angled cell mag, twin rail
		-- prongs, cylindrical barrel, cylindrical sniper optic scope, and muzzle brake.
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "RifleStock",
			size = Vector3.new(0.32, 0.42, 0.85),
			cframe = CFrame.new(0.92, -0.14, -0.62),
			color = chassis,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "GunBody",
			size = Vector3.new(0.42, 0.48, 2.35),
			cframe = CFrame.new(0.92, -0.08, -2.02),
			color = steel,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "RifleMag",
			size = Vector3.new(0.24, 0.62, 0.34),
			cframe = CFrame.new(0.92, -0.46, -1.92) * CFrame.Angles(math.rad(14), 0, 0),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "RifleBarrel",
			size = Vector3.new(1.95, 0.2, 0.2),
			cframe = CFrame.new(0.92, 0.02, -3.9) * CFrame.Angles(0, math.rad(90), 0),
			color = chassis,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "RifleRail",
			size = Vector3.new(0.14, 0.14, 3.35),
			cframe = CFrame.new(0.92, 0.15, -2.92),
			color = cyanGlow,
			material = Enum.Material.Neon,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "RifleScope",
			size = Vector3.new(1.12, 0.26, 0.26),
			cframe = CFrame.new(0.92, 0.38, -1.78) * CFrame.Angles(0, math.rad(90), 0),
			color = armorDarkBlue,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "ScopeLens",
			size = Vector3.new(0.12, 0.22, 0.22),
			cframe = CFrame.new(0.92, 0.38, -2.36) * CFrame.Angles(0, math.rad(90), 0),
			color = cyanGlow,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MuzzleTip",
			size = Vector3.new(0.32, 0.32, 0.32),
			cframe = CFrame.new(0.92, 0.02, -4.92),
			color = cyanGlow,
			material = Enum.Material.Neon,
		})
	end

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

return {
	{
		file = "EnemyRanged.rbxmx",
		build = function()
			return buildEnemyRangedVariant("EnemyRanged", "rifle")
		end,
	},
	{
		file = "EnemyRangedShotgun.rbxmx",
		build = function()
			return buildEnemyRangedVariant("EnemyRangedShotgun", "shotgun")
		end,
	},
	{
		file = "EnemyRangedCarbine.rbxmx",
		build = function()
			return buildEnemyRangedVariant("EnemyRangedCarbine", "plasma")
		end,
	},
	{
		file = "EnemyRangedMinigun.rbxmx",
		build = function()
			return buildEnemyRangedVariant("EnemyRangedMinigun", "minigun")
		end,
	},
}
