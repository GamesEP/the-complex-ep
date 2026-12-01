--!strict
-- Melee enemies: the Enforcer in its four weapon variants, and the thrown battle-axe that shares the axe variant's geometry.
-- Loaded by scripts/generate-models.luau. Generator-owned output: see assets/README.md.

local roblox = require("@lune/roblox")

local Parts = require("../lib/model-parts")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local Enum = roblox.Enum

local makePart = Parts.makePart
local rigJoint = Parts.rigJoint

-- Shared sculpted industrial plasma battle-axe geometry used by BOTH `EnemyMeleeAxe` (rigged to
-- its right arm, with every part prefixed "Axe" so `EnemyAnimator` hides them while thrown) AND
-- the standalone `EnemyBattleAxe.rbxmx` projectile/dropped-weapon model.
--
-- Local space of `baseCF`: shaft runs along Z (pommel at +1.55, head at -1.25), crescent blade
-- sweeps toward -Y, rear armor-piercing war-pick spikes toward +Y.
local function addBattleAxeParts(
	addPart: (
		props: {
			name: string,
			size: any,
			cframe: any,
			color: any,
			material: any?,
			transparency: number?,
			shape: any?,
			castShadow: boolean?,
		}
	) -> (),
	baseCF: any,
	palette: {
		chassis: any,
		steel: any,
		steelLight: any,
		armorDarkRed: any,
		hazard: any,
		bladeGlow: any,
	}
)
	local function localCF(cf: any): any
		return baseCF * cf
	end

	-- Reinforced cylindrical haft + pommel cap + grip bands + inlaid energy conduit.
	addPart({
		name = "AxeShaft",
		size = Vector3.new(3.65, 0.24, 0.24),
		cframe = localCF(CFrame.new(0, 0, 0.05) * CFrame.Angles(0, math.rad(90), 0)),
		color = palette.chassis,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		castShadow = true,
	})
	addPart({
		name = "AxePommel",
		size = Vector3.new(0.28, 0.42, 0.42),
		cframe = localCF(CFrame.new(0, 0, 1.88) * CFrame.Angles(0, math.rad(90), 0)),
		color = palette.steel,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		castShadow = true,
	})
	addPart({
		name = "AxePommelSpike",
		size = Vector3.new(0.22, 0.22, 0.34),
		cframe = localCF(CFrame.new(0, 0, 2.12) * CFrame.Angles(0, 0, math.rad(45))),
		color = palette.steelLight,
		material = Enum.Material.Metal,
	})
	addPart({
		name = "AxeGripBandA",
		size = Vector3.new(0.16, 0.32, 0.32),
		cframe = localCF(CFrame.new(0, 0, 1.15) * CFrame.Angles(0, math.rad(90), 0)),
		color = palette.hazard,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
	})
	addPart({
		name = "AxeGripBandB",
		size = Vector3.new(0.16, 0.32, 0.32),
		cframe = localCF(CFrame.new(0, 0, 0.35) * CFrame.Angles(0, math.rad(90), 0)),
		color = palette.steel,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
	})
	addPart({
		name = "AxeConduit",
		size = Vector3.new(0.28, 0.09, 2.15),
		cframe = localCF(CFrame.new(0, 0, -0.3)),
		color = palette.bladeGlow,
		material = Enum.Material.Neon,
	})

	-- Armored head socket collar + reinforced cheek plates + top cap finial.
	addPart({
		name = "AxeCollar",
		size = Vector3.new(0.46, 0.54, 0.92),
		cframe = localCF(CFrame.new(0, -0.02, -1.2)),
		color = palette.armorDarkRed,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxeCheekPlate",
		size = Vector3.new(0.52, 0.36, 0.56),
		cframe = localCF(CFrame.new(0, -0.14, -1.2) * CFrame.Angles(math.rad(45), 0, 0)),
		color = palette.steel,
		material = Enum.Material.Metal,
	})
	addPart({
		name = "AxeHeadFinial",
		size = Vector3.new(0.24, 0.24, 0.52),
		cframe = localCF(CFrame.new(0, 0, -1.92) * CFrame.Angles(0, 0, math.rad(45))),
		color = palette.steelLight,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Sculpted 3-part bearded crescent battle-axe head (tapered neck + swept upper horn + hooked beard).
	addPart({
		name = "AxeBladeNeck",
		size = Vector3.new(0.22, 0.85, 0.78),
		cframe = localCF(CFrame.new(0, -0.58, -1.22)),
		color = palette.steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxeBladeMid",
		size = Vector3.new(0.18, 0.78, 1.38),
		cframe = localCF(CFrame.new(0, -1.04, -1.26)),
		color = palette.steelLight,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxeBladeUpper",
		size = Vector3.new(0.17, 0.66, 0.88),
		cframe = localCF(CFrame.new(0, -0.88, -1.86) * CFrame.Angles(math.rad(-32), 0, 0)),
		color = palette.steelLight,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxeBladeBeard",
		size = Vector3.new(0.17, 0.72, 0.96),
		cframe = localCF(CFrame.new(0, -0.96, -0.56) * CFrame.Angles(math.rad(34), 0, 0)),
		color = palette.steelLight,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxeBladeFuller",
		size = Vector3.new(0.24, 0.22, 0.92),
		cframe = localCF(CFrame.new(0, -0.82, -1.24)),
		color = palette.armorDarkRed,
		material = Enum.Material.Metal,
	})

	-- Curved 3-segment glowing plasma cutting edge tracing the swept crescent arc.
	addPart({
		name = "AxeEdgeMid",
		size = Vector3.new(0.12, 0.24, 1.28),
		cframe = localCF(CFrame.new(0, -1.46, -1.26)),
		color = palette.bladeGlow,
		material = Enum.Material.Neon,
	})
	addPart({
		name = "AxeEdgeUpper",
		size = Vector3.new(0.12, 0.22, 0.98),
		cframe = localCF(CFrame.new(0, -1.2, -2.02) * CFrame.Angles(math.rad(-34), 0, 0)),
		color = palette.bladeGlow,
		material = Enum.Material.Neon,
	})
	addPart({
		name = "AxeEdgeLower",
		size = Vector3.new(0.12, 0.22, 1.02),
		cframe = localCF(CFrame.new(0, -1.26, -0.44) * CFrame.Angles(math.rad(34), 0, 0)),
		color = palette.bladeGlow,
		material = Enum.Material.Neon,
	})

	-- Rear curved armor-piercing war-pick spike with hazard trim.
	addPart({
		name = "AxePickTrim",
		size = Vector3.new(0.32, 0.22, 0.42),
		cframe = localCF(CFrame.new(0, 0.34, -1.16)),
		color = palette.hazard,
		material = Enum.Material.SmoothPlastic,
	})
	addPart({
		name = "AxePickBase",
		size = Vector3.new(0.2, 0.46, 0.42),
		cframe = localCF(CFrame.new(0, 0.58, -1.1) * CFrame.Angles(math.rad(18), 0, 0)),
		color = palette.steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addPart({
		name = "AxePickTip",
		size = Vector3.new(0.14, 0.56, 0.24),
		cframe = localCF(CFrame.new(0, 0.92, -0.94) * CFrame.Angles(math.rad(34), 0, 0)),
		color = palette.steelLight,
		material = Enum.Material.Metal,
	})
end

-- Standalone `.rbxmx` enemy battle-axe cloned by EnemyService when thrown or embedded on the floor.
local function buildEnemyBattleAxe(): any
	local model = Instance.new("Model")
	model.Name = "EnemyBattleAxe"

	local pivot = makePart({
		name = "Pivot",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(255, 115, 40),
		transparency = 1,
		anchored = true,
		castShadow = false,
	})
	pivot.Parent = model

	addBattleAxeParts(
		function(props)
			local p = makePart({
				name = props.name,
				size = props.size,
				cframe = props.cframe,
				color = props.color,
				material = props.material,
				transparency = props.transparency,
				shape = props.shape,
				anchored = true,
				castShadow = props.castShadow,
			})
			p.Parent = model
		end,
		CFrame.new(0, 0.32, 0.42),
		{
			chassis = Color3.fromRGB(44, 48, 58),
			steel = Color3.fromRGB(78, 86, 100),
			steelLight = Color3.fromRGB(132, 142, 160),
			armorDarkRed = Color3.fromRGB(132, 30, 36),
			hazard = Color3.fromRGB(230, 178, 42),
			bladeGlow = Color3.fromRGB(255, 115, 40),
		}
	)

	model.PrimaryPart = pivot
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Armored industrial melee striker ("Complex Enforcer") facing -Z (CFrame.lookAt forward).
-- Built in 4 weapon variants (`sword`, `dual`, `axe`, `mace`) sharing the same crimson-and-steel
-- chassis with Motor6D joint pivots (`torso`, `head`, `leftLeg`, `rightLeg`, `leftArm`, `rightArm`)
-- so `EnemyAnimator` animates walking, weapon-specific attacks, and death collapses at 60 FPS
-- without a Humanoid rig.
--
-- Fits inside `Config.ENEMY_KINDS.melee.size` (4x5x4) with feet at local Y = -2.5 (ground y = 0
-- when `Body` is placed at Y = 2.5 in EnemyService).
local function buildEnemyMeleeVariant(modelName: string, weapon: string): any
	local model = Instance.new("Model")
	model.Name = modelName

	local armorRed = Color3.fromRGB(198, 52, 52)
	local armorDarkRed = Color3.fromRGB(132, 30, 36)
	local chassis = Color3.fromRGB(44, 48, 58)
	local steel = Color3.fromRGB(78, 86, 100)
	local steelLight = Color3.fromRGB(115, 124, 140)
	local hazard = Color3.fromRGB(230, 178, 42)
	local visorGlow = Color3.fromRGB(255, 95, 50)
	local bladeGlow = if weapon == "dual"
		then Color3.fromRGB(255, 60, 90)
		elseif weapon == "axe" then Color3.fromRGB(255, 115, 40)
		elseif weapon == "mace" then Color3.fromRGB(255, 155, 38)
		else Color3.fromRGB(255, 70, 55)

	-- Joint pivot locations in Body-local coordinates.
	local PIVOT_TORSO = CFrame.new(0, -0.55, 0)
	local PIVOT_HEAD = CFrame.new(0, 0.9, -0.05)
	local PIVOT_LEFT_LEG = CFrame.new(-0.62, -0.85, 0)
	local PIVOT_RIGHT_LEG = CFrame.new(0.62, -0.85, 0)
	local PIVOT_LEFT_ARM = CFrame.new(-1.58, 0.52, 0)
	local PIVOT_RIGHT_ARM = CFrame.new(1.58, 0.52, 0)

	-- PrimaryPart: invisible anchored root centered at origin (pivoted at Y = 2.5 in EnemyService);
	-- visible TorsoCore is rigged to "torso" so the entire chest rotates/crouches/spins cleanly.
	local body = makePart({
		name = "Body",
		size = Vector3.new(2.25, 1.55, 1.55),
		cframe = CFrame.new(0, 0, 0),
		color = armorRed,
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
			transparency: number?,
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
			transparency = props.transparency,
			shape = props.shape,
			anchored = false,
			castShadow = props.castShadow,
		})
		p.Parent = model
		rigJoint(body, p, pivot, group)
	end

	addLimb("torso", PIVOT_TORSO, {
		name = "TorsoCore",
		size = Vector3.new(2.25, 1.55, 1.55),
		cframe = CFrame.new(0, 0, 0),
		color = armorRed,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Pelvis & neutral standing legs (planted flush at local Y = -2.5; walk stride is animated).
	addLimb("torso", PIVOT_TORSO, {
		name = "Pelvis",
		size = Vector3.new(1.75, 0.52, 1.25),
		cframe = CFrame.new(0, -0.82, 0.05),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftLeg",
		size = Vector3.new(0.72, 1.4, 0.8),
		cframe = CFrame.new(-0.62, -1.62, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftKnee",
		size = Vector3.new(0.78, 0.42, 0.35),
		cframe = CFrame.new(-0.62, -1.48, -0.4),
		color = armorDarkRed,
		material = Enum.Material.SmoothPlastic,
	})
	addLimb("leftLeg", PIVOT_LEFT_LEG, {
		name = "LeftFoot",
		size = Vector3.new(0.84, 0.38, 1.25),
		cframe = CFrame.new(-0.62, -2.31, -0.15),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightLeg",
		size = Vector3.new(0.72, 1.4, 0.8),
		cframe = CFrame.new(0.62, -1.62, 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightKnee",
		size = Vector3.new(0.78, 0.42, 0.35),
		cframe = CFrame.new(0.62, -1.48, -0.4),
		color = armorDarkRed,
		material = Enum.Material.SmoothPlastic,
	})
	addLimb("rightLeg", PIVOT_RIGHT_LEG, {
		name = "RightFoot",
		size = Vector3.new(0.84, 0.38, 1.25),
		cframe = CFrame.new(0.62, -2.31, -0.15),
		color = steel,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Torso armor, chest core, dorsal reactor pack, and shoulder pauldrons.
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestPlate",
		size = Vector3.new(2.05, 1.05, 0.45),
		cframe = CFrame.new(0, 0.16, -0.72) * CFrame.Angles(math.rad(-10), 0, 0),
		color = armorDarkRed,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "ChestCore",
		size = Vector3.new(0.62, 0.48, 0.22),
		cframe = CFrame.new(0, 0.2, -0.92),
		color = visorGlow,
		material = Enum.Material.Neon,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackPack",
		size = Vector3.new(1.55, 1.35, 0.72),
		cframe = CFrame.new(0, 0.22, 0.96),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("torso", PIVOT_TORSO, {
		name = "BackVent",
		size = Vector3.new(1.05, 0.35, 0.2),
		cframe = CFrame.new(0, 0.45, 1.32),
		color = visorGlow,
		material = Enum.Material.Neon,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftShoulder",
		size = Vector3.new(1.15, 1.05, 1.5),
		cframe = CFrame.new(-1.55, 0.58, 0) * CFrame.Angles(0, 0, math.rad(14)),
		color = armorRed,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("leftArm", PIVOT_LEFT_ARM, {
		name = "LeftHazardStripe",
		size = Vector3.new(1.18, 0.22, 1.54),
		cframe = CFrame.new(-1.55, 0.88, 0) * CFrame.Angles(0, 0, math.rad(14)),
		color = hazard,
		material = Enum.Material.SmoothPlastic,
	})
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightShoulder",
		size = Vector3.new(1.22, 1.12, 1.55),
		cframe = CFrame.new(1.58, 0.62, -0.05) * CFrame.Angles(0, 0, math.rad(-14)),
		color = armorRed,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	-- Tactical angular helmet + glowing visor facing -Z.
	addLimb("head", PIVOT_HEAD, {
		name = "Head",
		size = Vector3.new(1.38, 1.15, 1.38),
		cframe = CFrame.new(0, 1.42, -0.08),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "HelmetCrest",
		size = Vector3.new(0.42, 0.42, 1.48),
		cframe = CFrame.new(0, 2.02, -0.04),
		color = armorRed,
		material = Enum.Material.Metal,
	})
	addLimb("head", PIVOT_HEAD, {
		name = "Visor",
		size = Vector3.new(1.18, 0.36, 0.24),
		cframe = CFrame.new(0, 1.44, -0.74),
		color = visorGlow,
		material = Enum.Material.Neon,
	})

	-- Left arm + variant off-hand gear (second tapered plasma blade for `dual`, layered buckler otherwise).
	if weapon == "dual" then
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftArm",
			size = Vector3.new(0.75, 1.3, 0.82),
			cframe = CFrame.new(-1.68, -0.16, -0.52) * CFrame.Angles(math.rad(68), math.rad(10), 0),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		local lBase = CFrame.new(-1.78, -0.34, -1.28) * CFrame.Angles(math.rad(-8), 0, 0)
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladePommel",
			size = Vector3.new(0.28, 0.28, 0.34),
			cframe = lBase * CFrame.new(0, 0, 0.42) * CFrame.Angles(0, 0, math.rad(45)),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeGuard",
			size = Vector3.new(0.32, 0.62, 0.28),
			cframe = lBase * CFrame.new(0, 0, -0.05),
			color = armorDarkRed,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeGuardWing",
			size = Vector3.new(0.22, 0.42, 0.22),
			cframe = lBase * CFrame.new(0, -0.4, -0.16) * CFrame.Angles(math.rad(-26), 0, 0),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeSpine",
			size = Vector3.new(0.17, 0.26, 2.05),
			cframe = lBase * CFrame.new(0, 0.08, -1.16),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeBody",
			size = Vector3.new(0.13, 0.34, 2.1),
			cframe = lBase * CFrame.new(0, -0.08, -1.2),
			color = steelLight,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeEdge",
			size = Vector3.new(0.09, 0.16, 2.18),
			cframe = lBase * CFrame.new(0, -0.26, -1.25),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeTip",
			size = Vector3.new(0.12, 0.34, 0.56),
			cframe = lBase * CFrame.new(0, -0.04, -2.42) * CFrame.Angles(math.rad(-32), 0, 0),
			color = steelLight,
			material = Enum.Material.Metal,
		})
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftBladeTipEdge",
			size = Vector3.new(0.09, 0.16, 0.48),
			cframe = lBase * CFrame.new(0, -0.14, -2.5) * CFrame.Angles(math.rad(-32), 0, 0),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
	else
		addLimb("leftArm", PIVOT_LEFT_ARM, {
			name = "LeftArm",
			size = Vector3.new(0.72, 1.25, 0.78),
			cframe = CFrame.new(-1.62, -0.22, -0.35) * CFrame.Angles(math.rad(38), math.rad(14), 0),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		if weapon == "sword" then
			local shCF = CFrame.new(-2.0, -0.35, -0.78) * CFrame.Angles(math.rad(22), math.rad(20), 0)
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftGuard",
				size = Vector3.new(0.24, 1.38, 1.18),
				cframe = shCF,
				color = armorDarkRed,
				material = Enum.Material.Metal,
				castShadow = true,
			})
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftGuardTip",
				size = Vector3.new(0.22, 0.72, 0.72),
				cframe = shCF * CFrame.new(0, -0.72, 0) * CFrame.Angles(math.rad(45), 0, 0),
				color = armorDarkRed,
				material = Enum.Material.Metal,
				castShadow = true,
			})
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftGuardPlate",
				size = Vector3.new(0.18, 0.96, 0.82),
				cframe = shCF * CFrame.new(-0.1, 0.04, 0),
				color = steel,
				material = Enum.Material.Metal,
			})
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftGuardHazard",
				size = Vector3.new(0.2, 0.18, 0.98),
				cframe = shCF * CFrame.new(-0.11, 0.52, 0),
				color = hazard,
				material = Enum.Material.SmoothPlastic,
			})
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftGuardCore",
				size = Vector3.new(0.24, 0.34, 0.34),
				cframe = shCF * CFrame.new(-0.14, -0.04, 0),
				color = bladeGlow,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
			})
		else
			-- Reinforced gauntlet brace for heavy axe/mace units.
			addLimb("leftArm", PIVOT_LEFT_ARM, {
				name = "LeftBracer",
				size = Vector3.new(0.86, 0.72, 0.92),
				cframe = CFrame.new(-1.7, -0.52, -0.78) * CFrame.Angles(math.rad(38), math.rad(14), 0),
				color = steel,
				material = Enum.Material.Metal,
				castShadow = true,
			})
		end
	end

	-- Right arm + main melee weapon (`sword`, `dual`, `axe`, `mace`).
	addLimb("rightArm", PIVOT_RIGHT_ARM, {
		name = "RightArm",
		size = Vector3.new(0.78, 1.3, 0.85),
		cframe = CFrame.new(1.68, -0.16, -0.52) * CFrame.Angles(math.rad(68), math.rad(-10), 0),
		color = chassis,
		material = Enum.Material.Metal,
		castShadow = true,
	})

	if weapon == "axe" then
		-- Heavy sculpted industrial plasma bearded battle-axe (shared geometry with EnemyBattleAxe.rbxmx).
		addBattleAxeParts(
			function(props)
				addLimb("rightArm", PIVOT_RIGHT_ARM, props)
			end,
			CFrame.new(1.78, -0.45, -2.28) * CFrame.Angles(math.rad(-12), 0, 0),
			{
				chassis = chassis,
				steel = steel,
				steelLight = steelLight,
				armorDarkRed = armorDarkRed,
				hazard = hazard,
				bladeGlow = bladeGlow,
			}
		)
	elseif weapon == "mace" then
		-- Heavy sculpted seismic crusher mace: cylindrical banded haft + octagonal spiked head + molten core.
		local mBase = CFrame.new(1.78, -0.36, -2.05) * CFrame.Angles(math.rad(-10), 0, 0)
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceShaft",
			size = Vector3.new(3.55, 0.26, 0.26),
			cframe = mBase * CFrame.Angles(0, math.rad(90), 0),
			color = chassis,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MacePommel",
			size = Vector3.new(0.32, 0.44, 0.44),
			cframe = mBase * CFrame.new(0, 0, 1.82) * CFrame.Angles(0, math.rad(90), 0),
			color = steel,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceCollar",
			size = Vector3.new(0.64, 0.64, 0.34),
			cframe = mBase * CFrame.new(0, 0, -0.82) * CFrame.Angles(0, 0, math.rad(45)),
			color = armorDarkRed,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceHeadA",
			size = Vector3.new(1.18, 1.18, 1.45),
			cframe = mBase * CFrame.new(0, 0, -1.55),
			color = steel,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceHeadB",
			size = Vector3.new(1.18, 1.18, 1.45),
			cframe = mBase * CFrame.new(0, 0, -1.55) * CFrame.Angles(0, 0, math.rad(45)),
			color = armorDarkRed,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceBandRear",
			size = Vector3.new(1.32, 1.32, 0.22),
			cframe = mBase * CFrame.new(0, 0, -1.04) * CFrame.Angles(0, 0, math.rad(45)),
			color = hazard,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceBandFront",
			size = Vector3.new(1.32, 1.32, 0.22),
			cframe = mBase * CFrame.new(0, 0, -2.06) * CFrame.Angles(0, 0, math.rad(45)),
			color = hazard,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceCore",
			size = Vector3.new(1.38, 1.38, 0.32),
			cframe = mBase * CFrame.new(0, 0, -1.55) * CFrame.Angles(0, 0, math.rad(22.5)),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
		for s = 0, 3 do
			local rot = mBase * CFrame.new(0, 0, -1.55) * CFrame.Angles(0, 0, math.rad(s * 90))
			addLimb("rightArm", PIVOT_RIGHT_ARM, {
				name = `MaceSpikeBase_{s + 1}`,
				size = Vector3.new(0.32, 0.36, 0.32),
				cframe = rot * CFrame.new(0, 0.78, 0) * CFrame.Angles(0, math.rad(45), 0),
				color = steelLight,
				material = Enum.Material.Metal,
			})
			addLimb("rightArm", PIVOT_RIGHT_ARM, {
				name = `MaceSpikeTip_{s + 1}`,
				size = Vector3.new(0.16, 0.38, 0.16),
				cframe = rot * CFrame.new(0, 1.06, 0) * CFrame.Angles(0, math.rad(45), 0),
				color = steelLight,
				material = Enum.Material.Metal,
			})
		end
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceTipBase",
			size = Vector3.new(0.46, 0.46, 0.38),
			cframe = mBase * CFrame.new(0, 0, -2.42) * CFrame.Angles(0, 0, math.rad(45)),
			color = steelLight,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "MaceTip",
			size = Vector3.new(0.24, 0.24, 0.44),
			cframe = mBase * CFrame.new(0, 0, -2.74) * CFrame.Angles(0, 0, math.rad(45)),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
	else
		-- `sword` and `dual` right-hand tapered cyber-cleaver blade with swept guard & pointed tip.
		local bladeLen = if weapon == "dual" then 2.05 else 2.25
		local rBase = CFrame.new(1.78, -0.34, -1.28) * CFrame.Angles(math.rad(-8), 0, 0)
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladePommel",
			size = Vector3.new(0.3, 0.3, 0.36),
			cframe = rBase * CFrame.new(0, 0, 0.44) * CFrame.Angles(0, 0, math.rad(45)),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeGuard",
			size = Vector3.new(0.36, 0.68, 0.3),
			cframe = rBase * CFrame.new(0, 0, -0.05),
			color = armorDarkRed,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeGuardWingUp",
			size = Vector3.new(0.22, 0.42, 0.24),
			cframe = rBase * CFrame.new(0, 0.44, -0.18) * CFrame.Angles(math.rad(28), 0, 0),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeGuardWingDown",
			size = Vector3.new(0.22, 0.46, 0.24),
			cframe = rBase * CFrame.new(0, -0.44, -0.18) * CFrame.Angles(math.rad(-28), 0, 0),
			color = steel,
			material = Enum.Material.Metal,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeSpine",
			size = Vector3.new(0.19, 0.28, bladeLen),
			cframe = rBase * CFrame.new(0, 0.1, -(0.18 + bladeLen / 2)),
			color = chassis,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeBody",
			size = Vector3.new(0.14, 0.38, bladeLen + 0.08),
			cframe = rBase * CFrame.new(0, -0.08, -(0.2 + bladeLen / 2)),
			color = steelLight,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeEdge",
			size = Vector3.new(0.1, 0.18, bladeLen + 0.14),
			cframe = rBase * CFrame.new(0, -0.28, -(0.22 + bladeLen / 2)),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeTip",
			size = Vector3.new(0.13, 0.38, 0.62),
			cframe = rBase * CFrame.new(0, -0.04, -(bladeLen + 0.42)) * CFrame.Angles(math.rad(-32), 0, 0),
			color = steelLight,
			material = Enum.Material.Metal,
			castShadow = true,
		})
		addLimb("rightArm", PIVOT_RIGHT_ARM, {
			name = "BladeTipEdge",
			size = Vector3.new(0.1, 0.18, 0.54),
			cframe = rBase * CFrame.new(0, -0.16, -(bladeLen + 0.5)) * CFrame.Angles(math.rad(-32), 0, 0),
			color = bladeGlow,
			material = Enum.Material.Neon,
		})
	end

	model.PrimaryPart = body
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Only the thrown battle-axe prop is still Lune-generated; the four Centinela rigs are Blender-
-- authored Gothic skinned meshes (`docs/combat.md`, "Gothic skinned rigs").
return {
	{ file = "EnemyBattleAxe.rbxmx", build = buildEnemyBattleAxe },
}
