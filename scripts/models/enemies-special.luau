--!strict
-- Single-model enemy kinds: historical record of the pre-Gothic part-built exploder, grabber,
-- area (Artillero) and contact (Voltaico). No longer loaded by scripts/generate-models.luau: all
-- four are Blender-authored Gothic skinned rigs (`docs/combat.md`, "Gothic skinned rigs").

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local rigJoint = Parts.rigJoint

-- Compact, frenetic explosive runner with strapped C4 satchel, red TNT bundle, wiring, and
-- flashing detonator beacon. Fits inside `Config.ENEMY_KINDS.exploder.size` (3.5x4.0x3.5) with
-- feet flush at local Y = -2.0 (ground y = 0 when `Body` sits at Y = 2.0).
local function buildEnemyExploder(): any
	local model = Instance.new("Model")
	model.Name = "EnemyExploder"

	local armorOrange = Color3.fromRGB(235, 138, 32)
	local chassis = Color3.fromRGB(42, 44, 52)
	local steel = Color3.fromRGB(82, 86, 98)
	local tntRed = Color3.fromRGB(215, 42, 36)
	local c4Tan = Color3.fromRGB(196, 178, 128)
	local strapDark = Color3.fromRGB(26, 28, 34)
	local fuseGlow = Color3.fromRGB(255, 190, 48)
	local blinkRed = Color3.fromRGB(255, 55, 35)

	local PIVOT_TORSO = CFrame.new(0, -0.35, 0)
	local PIVOT_HEAD = CFrame.new(0, 0.85, -0.08)
	local PIVOT_LEFT_LEG = CFrame.new(-0.52, -0.62, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.52, -0.62, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-1.18, 0.35, 0)
	local PIVOT_RIGHT_ARM = CFrame.new(1.18, 0.35, 0)

	local body = makePart({
		name = "Body",
		size = Vector3.new(1.75, 1.35, 1.35),
		cframe = CFrame.new(0, 0, 0),
		color = armorOrange,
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
		size = Vector3.new(1.75, 1.35, 1.35),
		cframe = CFrame.new(0, 0, 0),
		color = armorOrange,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Fast runner legs (feet flush at local Y = -2.0).
	addLimb("torso", PIVOT_TORSO, {
		name = "Pelvis",
		size = Vector3.new(1.42, 0.42, 1.05),
		cframe = CFrame.new(0, -0.66, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftLeg",
		size = Vector3.new(0.54, 1.1, 0.62),
		cframe = CFrame.new(-0.52, -1.28, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftFoot",
		size = Vector3.new(0.64, 0.3, 1.02),
		cframe = CFrame.new(-0.52, -1.85, -0.14),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightLeg",
		size = Vector3.new(0.54, 1.1, 0.62),
		cframe = CFrame.new(0.52, -1.28, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightFoot",
		size = Vector3.new(0.64, 0.3, 1.02),
		cframe = CFrame.new(0.52, -1.85, -0.14),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Front strapped C4 brick + timer screen + blinking detonator LED + harness straps.
	addLimb("torso", PIVOT_TORSO, {
		name = "HarnessStrap",
		size = Vector3.new(1.88, 0.28, 1.56),
		cframe = CFrame.new(0, 0.05, 0),
		color = strapDark,
		material = Enum.Material.SmoothPlastic,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "C4Block",
		size = Vector3.new(1.38, 0.88, 0.42),
		cframe = CFrame.new(0, 0.08, -0.82),
		color = c4Tan,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "C4Keypad",
		size = Vector3.new(0.62, 0.44, 0.14),
		cframe = CFrame.new(-0.22, 0.1, -1.04),
		color = strapDark,
		material = Enum.Material.Metal,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "C4TimerGlow",
		size = Vector3.new(0.46, 0.2, 0.16),
		cframe = CFrame.new(-0.22, 0.16, -1.07),
		color = fuseGlow,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "C4Beacon",
		size = Vector3.new(0.28, 0.28, 0.22),
		cframe = CFrame.new(0.38, 0.14, -1.05),
		color = blinkRed,
		material = Enum.Material.Neon,
	})

	-- Back bundle of 3 red TNT dynamite sticks strapped tightly across the spine (super readable from behind/iso).
	for i, xOff in ipairs({ -0.46, 0, 0.46 }) do
		addLimb("torso", PIVOT_TORSO, {
			name = `TntStick{i}`,
			size = Vector3.new(0.42, 1.48, 0.42),
			cframe = CFrame.new(xOff, 0.16, 0.88),
			color = tntRed,
			material = Enum.Material.SmoothPlastic,
			castShadow = true,
		})
	end
	addLimb("torso", PIVOT_TORSO, {
		name = "TntBandTop",
		size = Vector3.new(1.46, 0.18, 0.52),
		cframe = CFrame.new(0, 0.52, 0.88),
		color = strapDark,
		material = Enum.Material.Metal,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "TntBandBot",
		size = Vector3.new(1.46, 0.18, 0.52),
		cframe = CFrame.new(0, -0.2, 0.88),
		color = strapDark,
		material = Enum.Material.Metal,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "TntSpark",
		size = Vector3.new(0.42, 0.42, 0.42),
		cframe = CFrame.new(0, 1.02, 0.88),
		color = fuseGlow,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
	})

	-- Head with hazard dome + flashing beacon antenna.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.12, 0.96, 1.12),
		cframe = CFrame.new(0, 1.24, -0.08),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Visor",
		size = Vector3.new(0.92, 0.34, 0.2),
		cframe = CFrame.new(0, 1.24, -0.62),
		color = fuseGlow,
		material = Enum.Material.Neon,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "HazardBeacon",
		size = Vector3.new(0.46, 0.38, 0.46),
		cframe = CFrame.new(0, 1.88, -0.08),
		color = blinkRed,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
	})

	-- Arms clutching / flailing forward in frantic sprint stance.
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftArm",
		size = Vector3.new(0.52, 1.12, 0.56),
		cframe = CFrame.new(-1.18, -0.1, -0.25) * CFrame.Angles(math.rad(28), 0, math.rad(14)),
		color = armorOrange,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightArm",
		size = Vector3.new(0.52, 1.12, 0.56),
		cframe = CFrame.new(1.18, -0.1, -0.25) * CFrame.Angles(math.rad(28), 0, math.rad(-14)),
		color = armorOrange,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Huge muscular biomechanical juggernaut grabber facing -Z (CFrame.lookAt forward).
-- Fits inside `Config.ENEMY_KINDS.grabber.size` (4.8x6.2x4.2) with feet flush at local Y = -3.1
-- (ground y = 0 when `Body` sits at Y = 3.1). Rigged with Motor6D joints so `EnemyAnimator` drives
-- heavy stomping walk, lunge charge, rhythmic player-squeezing hold, and colossal death collapse.
local function buildEnemyGrabber(): any
	local model = Instance.new("Model")
	model.Name = "EnemyGrabber"

	local musclePurple = Color3.fromRGB(142, 42, 195)
	local muscleDark = Color3.fromRGB(88, 24, 130)
	local armorDark = Color3.fromRGB(36, 30, 48)
	local steel = Color3.fromRGB(72, 68, 88)
	local glowMagenta = Color3.fromRGB(255, 80, 230)

	local PIVOT_TORSO = CFrame.new(0, -0.65, 0)
	local PIVOT_HEAD = CFrame.new(0, 1.38, -0.35)
	local PIVOT_LEFT_LEG = CFrame.new(-0.88, -1.05, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.88, -1.05, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-2.15, 0.92, -0.1)
	local PIVOT_RIGHT_ARM = CFrame.new(2.15, 0.92, -0.1)

	-- Invisible anchored root centered at origin (pivoted at Y = 3.1 in EnemyService); visible
	-- muscular TorsoCore is rigged to "torso" so pecs, traps, and arms move together as one body.
	local body = makePart({
		name = "Body",
		size = Vector3.new(3.25, 2.2, 2.25),
		cframe = CFrame.new(0, 0, 0),
		color = musclePurple,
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
		size = Vector3.new(3.25, 2.2, 2.25),
		cframe = CFrame.new(0, 0, 0),
		color = musclePurple,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})

	-- Sculpted muscular pecs, bulging traps, dorsal mutagen canisters, and heavy waist.
	addLimb("torso", PIVOT_TORSO, {
		name = "PecLeft",
		size = Vector3.new(1.48, 1.15, 0.72),
		cframe = CFrame.new(-0.82, 0.35, -1.02) * CFrame.Angles(math.rad(-8), math.rad(10), 0),
		color = muscleDark,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "PecRight",
		size = Vector3.new(1.48, 1.15, 0.72),
		cframe = CFrame.new(0.82, 0.35, -1.02) * CFrame.Angles(math.rad(-8), math.rad(-10), 0),
		color = muscleDark,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestVein",
		size = Vector3.new(0.55, 1.15, 0.25),
		cframe = CFrame.new(0, 0.28, -1.28),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "Traps",
		size = Vector3.new(2.75, 0.85, 1.75),
		cframe = CFrame.new(0, 1.32, 0.18) * CFrame.Angles(math.rad(12), 0, 0),
		color = musclePurple,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackTankLeft",
		size = Vector3.new(0.75, 1.65, 0.75),
		cframe = CFrame.new(-0.68, 0.45, 1.35),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackTankRight",
		size = Vector3.new(0.75, 1.65, 0.75),
		cframe = CFrame.new(0.68, 0.45, 1.35),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "WaistBelt",
		size = Vector3.new(2.45, 0.72, 1.75),
		cframe = CFrame.new(0, -1.12, 0.05),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Hulking tree-trunk legs (feet planted flush at local Y = -3.1).
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftThigh",
		size = Vector3.new(1.12, 1.65, 1.18),
		cframe = CFrame.new(-0.88, -1.92, 0),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftFoot",
		size = Vector3.new(1.22, 0.56, 1.72),
		cframe = CFrame.new(-0.88, -2.82, -0.22),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightThigh",
		size = Vector3.new(1.12, 1.65, 1.18),
		cframe = CFrame.new(0.88, -1.92, 0),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightFoot",
		size = Vector3.new(1.22, 0.56, 1.72),
		cframe = CFrame.new(0.88, -2.82, -0.22),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Low-set juggernaut head tucked forward between massive traps, glowing angry magenta visor.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.42, 1.28, 1.48),
		cframe = CFrame.new(0, 1.62, -0.58),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Visor",
		size = Vector3.new(1.22, 0.42, 0.28),
		cframe = CFrame.new(0, 1.64, -1.28),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "JawPlate",
		size = Vector3.new(1.28, 0.44, 0.42),
		cframe = CFrame.new(0, 1.16, -1.22),
		color = steel,
		material = Enum.Material.Metal,
	})

	-- Colossal muscular arms (huge deltoid boulders + thick biceps + oversized grasping forearms & claws).
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftDeltoid",
		size = Vector3.new(1.65, 1.55, 1.75),
		cframe = CFrame.new(-2.22, 0.92, -0.05) * CFrame.Angles(0, 0, math.rad(16)),
		color = musclePurple,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftBicep",
		size = Vector3.new(1.25, 1.5, 1.32),
		cframe = CFrame.new(-2.45, -0.15, -0.45) * CFrame.Angles(math.rad(32), 0, math.rad(8)),
		color = muscleDark,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftArm",
		size = Vector3.new(1.38, 1.38, 2.25),
		cframe = CFrame.new(-2.35, -0.68, -1.78) * CFrame.Angles(math.rad(10), math.rad(-10), 0),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftClaw",
		size = Vector3.new(0.95, 1.15, 1.35),
		cframe = CFrame.new(-1.95, -0.68, -3.15) * CFrame.Angles(0, math.rad(-28), 0),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})

	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightDeltoid",
		size = Vector3.new(1.65, 1.55, 1.75),
		cframe = CFrame.new(2.22, 0.92, -0.05) * CFrame.Angles(0, 0, math.rad(-16)),
		color = musclePurple,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightBicep",
		size = Vector3.new(1.25, 1.5, 1.32),
		cframe = CFrame.new(2.45, -0.15, -0.45) * CFrame.Angles(math.rad(32), 0, math.rad(-8)),
		color = muscleDark,
		material = Enum.Material.SmoothPlastic,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightArm",
		size = Vector3.new(1.38, 1.38, 2.25),
		cframe = CFrame.new(2.35, -0.68, -1.78) * CFrame.Angles(math.rad(10), math.rad(10), 0),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightClaw",
		size = Vector3.new(0.95, 1.15, 1.35),
		cframe = CFrame.new(1.95, -0.68, -3.15) * CFrame.Angles(0, math.rad(28), 0),
		color = glowMagenta,
		material = Enum.Material.Neon,
	})

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Rigged artillery area-denial specialist ("Artillero", `area`): olive-slate & dark bronze
-- tactical chassis carrying a twin-tube dorsal plasma mortar backpack and amber-lime hazard optics.
-- Fits inside `Config.ENEMY_KINDS.area.size` (3.6 x 5.2 x 3.6) with feet planted at local Y = -2.6.
local function buildEnemyArea(): any
	local model = Instance.new("Model")
	model.Name = "EnemyArea"

	local armorOlive = Color3.fromRGB(76, 94, 62)
	local armorDark = Color3.fromRGB(46, 56, 42)
	local chassis = Color3.fromRGB(36, 40, 46)
	local steel = Color3.fromRGB(92, 98, 108)
	local hazard = Color3.fromRGB(235, 185, 42)
	local limeGlow = Color3.fromRGB(145, 255, 65)
	local amberGlow = Color3.fromRGB(255, 170, 42)

	local PIVOT_TORSO = CFrame.new(0, -0.5, 0)
	local PIVOT_HEAD = CFrame.new(0, 1.0, -0.06)
	local PIVOT_LEFT_LEG = CFrame.new(-0.62, -0.84, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.62, -0.84, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-1.42, 0.45, -0.04)
	local PIVOT_RIGHT_ARM = CFrame.new(1.42, 0.45, -0.04)

	local body = makePart({
		name = "Body",
		size = Vector3.new(2.1, 1.6, 1.5),
		cframe = CFrame.new(0, 0, 0),
		color = armorOlive,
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

	-- Core torso & reinforced stabilizer hips.
	addLimb("torso", PIVOT_TORSO, {
		name = "TorsoCore",
		size = Vector3.new(2.05, 1.55, 1.48),
		cframe = CFrame.new(0, 0, 0),
		color = armorOlive,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestPlate",
		size = Vector3.new(1.88, 1.02, 0.46),
		cframe = CFrame.new(0, 0.14, -0.7) * CFrame.Angles(math.rad(-10), 0, 0),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestHazard",
		size = Vector3.new(1.72, 0.24, 0.5),
		cframe = CFrame.new(0, -0.28, -0.68),
		color = hazard,
		material = Enum.Material.SmoothPlastic,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestCore",
		size = Vector3.new(0.54, 0.42, 0.2),
		cframe = CFrame.new(0, 0.2, -0.9),
		color = limeGlow,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "Pelvis",
		size = Vector3.new(1.75, 0.54, 1.24),
		cframe = CFrame.new(0, -0.82, 0.04),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Dorsal Twin Mortar Launcher Pack (unmistakable artillery silhouette from isometric camera).
	addLimb("torso", PIVOT_TORSO, {
		name = "MortarPack",
		size = Vector3.new(1.92, 1.62, 1.02),
		cframe = CFrame.new(0, 0.34, 1.08),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "MortarCanister",
		size = Vector3.new(1.45, 0.62, 0.62),
		cframe = CFrame.new(0, -0.24, 1.56),
		color = limeGlow,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
	})
	for side = -1, 1, 2 do
		local tag = if side < 0 then "Left" else "Right"
		local tubeCF = CFrame.new(side * 0.62, 1.48, 0.88) * CFrame.Angles(math.rad(-26), 0, math.rad(side * -8))
		addLimb("torso", PIVOT_TORSO, {
			name = `{tag}MortarTube`,
			size = Vector3.new(2.05, 0.62, 0.62),
			cframe = tubeCF * CFrame.Angles(0, 0, math.rad(90)),
			color = steel,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("torso", PIVOT_TORSO, {
			name = `{tag}MortarCollar`,
			size = Vector3.new(0.28, 0.78, 0.78),
			cframe = tubeCF * CFrame.new(0, 0.72, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = hazard,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("torso", PIVOT_TORSO, {
			name = `{tag}MortarMuzzle`,
			size = Vector3.new(0.22, 0.54, 0.54),
			cframe = tubeCF * CFrame.new(0, 0.98, 0) * CFrame.Angles(0, 0, math.rad(90)),
			color = limeGlow,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Cylinder,
		})
	end

	-- Braced wide artillery legs & heavy recoil boots (planted flush at local Y = -2.6).
	for side = -1, 1, 2 do
		local grp = if side < 0 then "leftLeg" else "rightLeg"
		local pvt = if side < 0 then PIVOT_LEFT_LEG else PIVOT_RIGHT_LEG
		local tag = if side < 0 then "Left" else "Right"
		addLimb(grp, pvt, {
			name = `{tag}Leg`,
			size = Vector3.new(0.74, 1.48, 0.82),
			cframe = CFrame.new(side * 0.64, -1.66, 0),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb(grp, pvt, {
			name = `{tag}KneeGuard`,
			size = Vector3.new(0.8, 0.44, 0.36),
			cframe = CFrame.new(side * 0.64, -1.5, -0.42),
			color = armorOlive,
			material = Enum.Material.Metal,
		})
		addLimb(grp, pvt, {
			name = `{tag}Foot`,
			size = Vector3.new(0.92, 0.4, 1.38),
			cframe = CFrame.new(side * 0.64, -2.4, -0.18),
			color = steel,
			material = Enum.Material.Metal,
			castShadow = true,
		})
	end

	-- Armored dome sensor head with bright amber-lime rangefinder optic.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.36, 1.08, 1.36),
		cframe = CFrame.new(0, 1.46, -0.1),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "SensorAntenna",
		size = Vector3.new(0.14, 0.72, 0.14),
		cframe = CFrame.new(-0.56, 2.24, 0.08),
		color = steel,
		material = Enum.Material.Metal,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "VisorBand",
		size = Vector3.new(1.16, 0.32, 0.24),
		cframe = CFrame.new(0, 1.48, -0.74),
		color = amberGlow,
		material = Enum.Material.Neon,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "RangefinderLens",
		size = Vector3.new(0.38, 0.38, 0.28),
		cframe = CFrame.new(0.32, 1.5, -0.82),
		color = limeGlow,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
	})

	-- Arms: left targeting console gauntlet, right plasma mortar controller pod.
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftShoulder",
		size = Vector3.new(1.04, 0.96, 1.36),
		cframe = CFrame.new(-1.48, 0.56, 0) * CFrame.Angles(0, 0, math.rad(12)),
		color = armorOlive,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftArm",
		size = Vector3.new(0.7, 1.24, 0.76),
		cframe = CFrame.new(-1.58, -0.2, -0.45) * CFrame.Angles(math.rad(55), math.rad(14), 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftHoloPad",
		size = Vector3.new(0.52, 0.14, 0.72),
		cframe = CFrame.new(-1.52, -0.34, -1.04) * CFrame.Angles(math.rad(12), math.rad(14), 0),
		color = limeGlow,
		material = Enum.Material.Neon,
	})

	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightShoulder",
		size = Vector3.new(1.04, 0.96, 1.36),
		cframe = CFrame.new(1.48, 0.56, 0) * CFrame.Angles(0, 0, math.rad(-12)),
		color = armorOlive,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightArm",
		size = Vector3.new(0.7, 1.24, 0.76),
		cframe = CFrame.new(1.58, -0.2, -0.45) * CFrame.Angles(math.rad(55), math.rad(-14), 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightStabilizer",
		size = Vector3.new(0.48, 0.48, 1.15),
		cframe = CFrame.new(1.62, -0.38, -1.16),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightStabilizerGlow",
		size = Vector3.new(0.28, 0.28, 0.24),
		cframe = CFrame.new(1.62, -0.38, -1.74),
		color = amberGlow,
		material = Enum.Material.Neon,
	})

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Rigged high-voltage contact hazard unit ("Voltaico", `contact`): sleek dark-titanium & indigo
-- chassis armed with twin shoulder Tesla arc pylons, glowing chest dynamo, and forearm discharge prongs.
-- Fits inside `Config.ENEMY_KINDS.contact.size` (3.8 x 4.8 x 3.8) with feet planted at local Y = -2.4.
local function buildEnemyContact(): any
	local model = Instance.new("Model")
	model.Name = "EnemyContact"

	local armorIndigo = Color3.fromRGB(48, 54, 96)
	local armorDark = Color3.fromRGB(28, 32, 54)
	local chassis = Color3.fromRGB(34, 38, 48)
	local copper = Color3.fromRGB(178, 118, 56)
	local steel = Color3.fromRGB(108, 120, 140)
	local voltCyan = Color3.fromRGB(55, 240, 255)
	local voltYellow = Color3.fromRGB(255, 232, 78)

	local PIVOT_TORSO = CFrame.new(0, -0.45, 0)
	local PIVOT_HEAD = CFrame.new(0, 0.92, -0.1)
	local PIVOT_LEFT_LEG = CFrame.new(-0.58, -0.78, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.58, -0.78, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-1.38, 0.46, -0.05)
	local PIVOT_RIGHT_ARM = CFrame.new(1.38, 0.46, -0.05)

	local body = makePart({
		name = "Body",
		size = Vector3.new(2.0, 1.5, 1.4),
		cframe = CFrame.new(0, 0, 0),
		color = armorIndigo,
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

	-- Sleek dynamo torso & glowing chest arc sphere.
	addLimb("torso", PIVOT_TORSO, {
		name = "TorsoCore",
		size = Vector3.new(1.96, 1.48, 1.38),
		cframe = CFrame.new(0, 0, 0),
		color = armorIndigo,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestCowl",
		size = Vector3.new(1.76, 0.96, 0.42),
		cframe = CFrame.new(0, 0.12, -0.64),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestArcCore",
		size = Vector3.new(0.76, 0.76, 0.76),
		cframe = CFrame.new(0, 0.14, -0.78),
		color = voltCyan,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackDynamo",
		size = Vector3.new(1.42, 1.32, 0.76),
		cframe = CFrame.new(0, 0.24, 0.92),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackDynamoRing",
		size = Vector3.new(0.32, 1.18, 1.18),
		cframe = CFrame.new(0, 0.26, 1.32) * CFrame.Angles(0, math.rad(90), 0),
		color = voltYellow,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "Pelvis",
		size = Vector3.new(1.56, 0.48, 1.12),
		cframe = CFrame.new(0, -0.76, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Twin angled dorsal Tesla coil pylons (signature high-voltage silhouette from above).
	for side = -1, 1, 2 do
		local tag = if side < 0 then "Left" else "Right"
		local pylonCF = CFrame.new(side * 1.08, 1.42, 0.44) * CFrame.Angles(math.rad(-14), 0, math.rad(side * -26))
		addLimb("torso", PIVOT_TORSO, {
			name = `{tag}TeslaRod`,
			size = Vector3.new(1.85, 0.34, 0.34),
			cframe = pylonCF * CFrame.Angles(0, 0, math.rad(90)),
			color = copper,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		for r = 1, 3 do
			addLimb("torso", PIVOT_TORSO, {
				name = `{tag}TeslaRing_{r}`,
				size = Vector3.new(0.16, 0.68 - r * 0.06, 0.68 - r * 0.06),
				cframe = pylonCF * CFrame.new(0, -0.45 + r * 0.42, 0) * CFrame.Angles(0, 0, math.rad(90)),
				color = if r == 2 then voltYellow else voltCyan,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Cylinder,
			})
		end
		addLimb("torso", PIVOT_TORSO, {
			name = `{tag}TeslaOrb`,
			size = Vector3.new(0.56, 0.56, 0.56),
			cframe = pylonCF * CFrame.new(0, 1.04, 0),
			color = voltCyan,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
		})
	end

	-- Agile sprinter legs (feet planted flush at local Y = -2.4).
	for side = -1, 1, 2 do
		local grp = if side < 0 then "leftLeg" else "rightLeg"
		local pvt = if side < 0 then PIVOT_LEFT_LEG else PIVOT_RIGHT_LEG
		local tag = if side < 0 then "Left" else "Right"
		addLimb(grp, pvt, {
			name = `{tag}Leg`,
			size = Vector3.new(0.62, 1.38, 0.72),
			cframe = CFrame.new(side * 0.58, -1.56, 0),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb(grp, pvt, {
			name = `{tag}ShinSpark`,
			size = Vector3.new(0.24, 0.85, 0.24),
			cframe = CFrame.new(side * 0.66, -1.6, -0.34),
			color = voltCyan,
			material = Enum.Material.Neon,
		})
		addLimb(grp, pvt, {
			name = `{tag}Foot`,
			size = Vector3.new(0.74, 0.34, 1.24),
			cframe = CFrame.new(side * 0.58, -2.23, -0.16),
			color = steel,
			material = Enum.Material.Metal,
			castShadow = true,
		})
	end

	-- Angular visor-mask head with glowing electric eye chevron.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.24, 1.04, 1.28),
		cframe = CFrame.new(0, 1.36, -0.12),
		color = armorDark,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "HeadFin",
		size = Vector3.new(0.22, 0.44, 1.36),
		cframe = CFrame.new(0, 1.96, -0.06),
		color = voltCyan,
		material = Enum.Material.Neon,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Visor",
		size = Vector3.new(1.06, 0.32, 0.24),
		cframe = CFrame.new(0, 1.38, -0.74),
		color = voltYellow,
		material = Enum.Material.Neon,
	})

	-- Arms with twin forearm arc discharge prongs.
	for side = -1, 1, 2 do
		local grp = if side < 0 then "leftArm" else "rightArm"
		local pvt = if side < 0 then PIVOT_LEFT_ARM else PIVOT_RIGHT_ARM
		local tag = if side < 0 then "Left" else "Right"
		addLimb(grp, pvt, {
			name = `{tag}Shoulder`,
			size = Vector3.new(0.96, 0.88, 1.24),
			cframe = CFrame.new(side * 1.44, 0.52, -0.04) * CFrame.Angles(0, 0, math.rad(side * -16)),
			color = armorIndigo,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb(grp, pvt, {
			name = `{tag}Arm`,
			size = Vector3.new(0.64, 1.2, 0.72),
			cframe = CFrame.new(side * 1.62, -0.2, -0.44) * CFrame.Angles(math.rad(62), math.rad(side * -14), 0),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb(grp, pvt, {
			name = `{tag}ArcProngTop`,
			size = Vector3.new(0.16, 0.16, 1.38),
			cframe = CFrame.new(side * 1.72, -0.22, -1.48),
			color = voltCyan,
			material = Enum.Material.Neon,
		})
		addLimb(grp, pvt, {
			name = `{tag}ArcProngBot`,
			size = Vector3.new(0.14, 0.14, 1.12),
			cframe = CFrame.new(side * 1.72, -0.5, -1.36),
			color = voltYellow,
			material = Enum.Material.Neon,
		})
	end

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

return {
	{ file = "EnemyExploder.rbxmx", build = buildEnemyExploder },
	{ file = "EnemyGrabber.rbxmx", build = buildEnemyGrabber },
	{ file = "EnemyArea.rbxmx", build = buildEnemyArea },
	{ file = "EnemyContact.rbxmx", build = buildEnemyContact },
}
