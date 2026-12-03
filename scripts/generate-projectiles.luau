--!strict
--[[
	Generates medieval Gothic ranged projectile `.rbxmx` models under `assets/models/` using Lune.

	Every projectile model is oriented forward along `-Z` so `CFrame.lookAt(pos, pos + velocity)`
	aims the tip along the flight path, with an explicit `PrimaryPart = Pivot` and `WorldPivot`
	at the origin, zero collision/query overhead, and a built-in `Trail` ribbon.

	Run via:
		lune run scripts/generate-projectiles.luau
]]

local roblox = require("@lune/roblox")

local ModelOutput = require("./lib/model-output")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Color3 = roblox.Color3
local ColorSequence = roblox.ColorSequence
local ColorSequenceKeypoint = roblox.ColorSequenceKeypoint
local NumberSequence = roblox.NumberSequence
local NumberSequenceKeypoint = roblox.NumberSequenceKeypoint
local Enum = roblox.Enum

local OUT_DIR = ModelOutput.outDir()

local function makePart(props: {
	name: string,
	size: any,
	cframe: any,
	color: any,
	material: any?,
	transparency: number?,
	shape: any?,
}): any
	local p = Instance.new("Part")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.Transparency = props.transparency or 0
	if props.shape then
		p.Shape = props.shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function makeWedge(props: {
	name: string,
	size: any,
	cframe: any,
	color: any,
	material: any?,
	transparency: number?,
}): any
	local p = Instance.new("WedgePart")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.Transparency = props.transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	return p
end

local function createBaseModel(
	name: string,
	trailWidth: number,
	trailColorA: any,
	trailColorB: any,
	trailLife: number,
	lightColor: any,
	lightRange: number
): (any, any)
	local model = Instance.new("Model")
	model.Name = name

	local pivot = makePart({
		name = "Pivot",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(255, 255, 255),
		transparency = 1,
	})
	pivot.Parent = model
	model.PrimaryPart = pivot
	model.WorldPivot = CFrame.new(0, 0, 0)

	local a0 = Instance.new("Attachment")
	a0.Name = "TrailA"
	a0.Position = Vector3.new(0, trailWidth * 0.5, 0.6)
	a0.Parent = pivot

	local a1 = Instance.new("Attachment")
	a1.Name = "TrailB"
	a1.Position = Vector3.new(0, -trailWidth * 0.5, 0.6)
	a1.Parent = pivot

	local trail = Instance.new("Trail")
	trail.Name = "FlightTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, trailColorA),
		ColorSequenceKeypoint.new(1, trailColorB),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(0.55, 0.58),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	trail.Lifetime = trailLife
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Parent = pivot

	local light = Instance.new("PointLight")
	light.Color = lightColor
	light.Range = lightRange
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = pivot

	return model, pivot
end

local function writeModel(fileName: string, model: any)
	ModelOutput.write(OUT_DIR, fileName, model)
end

-- 1. Cazador de Brujas (Ballestero): Spectral-cyan Gothic Crossbow Bolt / Arrow.
local function buildCrossbowBolt(): any
	local cyan = Color3.fromRGB(112, 242, 255)
	local brightCyan = Color3.fromRGB(220, 252, 255)
	local oak = Color3.fromRGB(82, 54, 38)
	local brass = Color3.fromRGB(204, 162, 72)
	local silver = Color3.fromRGB(190, 204, 218)

	local model = createBaseModel("ProjectileCrossbowBolt", 0.34, brightCyan, cyan, 0.16, cyan, 10)

	-- Wooden bolt shaft & antique brass ferrule collar.
	makePart({
		name = "Shaft",
		size = Vector3.new(0.16, 0.16, 2.75),
		cframe = CFrame.new(0, 0, 0.15),
		color = oak,
		material = Enum.Material.Wood,
	}).Parent =
		model
	makePart({
		name = "Collar",
		size = Vector3.new(0.24, 0.24, 0.22),
		cframe = CFrame.new(0, 0, -1.08),
		color = brass,
		material = Enum.Material.Metal,
	}).Parent =
		model

	-- Sharp glowing spectral-cyan diamond broadhead arrowhead pointing along -Z!
	makePart({
		name = "TipCore",
		size = Vector3.new(0.18, 0.18, 0.96),
		cframe = CFrame.new(0, 0, -1.58) * CFrame.Angles(0, 0, math.rad(45)),
		color = brightCyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	-- Twin swept broadhead barb blades (horizontal & vertical) forming an unmistakable arrow silhouette.
	makeWedge({
		name = "BladeRight",
		size = Vector3.new(0.08, 0.42, 1.15),
		cframe = CFrame.new(0.22, 0, -1.56) * CFrame.Angles(0, 0, math.rad(-90)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "BladeLeft",
		size = Vector3.new(0.08, 0.42, 1.15),
		cframe = CFrame.new(-0.22, 0, -1.56) * CFrame.Angles(0, 0, math.rad(90)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "BladeTop",
		size = Vector3.new(0.08, 0.32, 1.05),
		cframe = CFrame.new(0, 0.16, -1.54),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "BladeBot",
		size = Vector3.new(0.08, 0.32, 1.05),
		cframe = CFrame.new(0, -0.16, -1.54) * CFrame.Angles(0, 0, math.rad(180)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model

	-- Rear feathered fletching vanes so the bolt reads crisply as an arrow from top-down camera!
	makeWedge({
		name = "FletchRight",
		size = Vector3.new(0.05, 0.38, 0.78),
		cframe = CFrame.new(0.22, 0, 1.16) * CFrame.Angles(0, 0, math.rad(-90)),
		color = silver,
		material = Enum.Material.SmoothPlastic,
	}).Parent =
		model
	makeWedge({
		name = "FletchLeft",
		size = Vector3.new(0.05, 0.38, 0.78),
		cframe = CFrame.new(-0.22, 0, 1.16) * CFrame.Angles(0, 0, math.rad(90)),
		color = silver,
		material = Enum.Material.SmoothPlastic,
	}).Parent =
		model
	makeWedge({
		name = "FletchTop",
		size = Vector3.new(0.05, 0.34, 0.72),
		cframe = CFrame.new(0, 0.18, 1.16),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makePart({
		name = "Nock",
		size = Vector3.new(0.20, 0.20, 0.16),
		cframe = CFrame.new(0, 0, 1.54),
		color = brass,
		material = Enum.Material.Metal,
	}).Parent =
		model

	return model
end

-- 2. Mago de Vitral: Faceted Stained-Glass Arcane Crystal Lance.
local function buildArcaneShard(): any
	local cyan = Color3.fromRGB(110, 238, 255)
	local violet = Color3.fromRGB(172, 74, 245)
	local gold = Color3.fromRGB(224, 178, 76)

	local model = createBaseModel("ProjectileArcaneShard", 0.56, cyan, violet, 0.22, cyan, 12)

	-- Luminous inner crystal spire core.
	makePart({
		name = "CrystalCore",
		size = Vector3.new(0.36, 0.36, 2.35),
		cframe = CFrame.new(0, 0, -0.15) * CFrame.Angles(0, 0, math.rad(45)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	-- Leading tapered crystal spear tips (front & back diamond crystal facets).
	makeWedge({
		name = "FrontFacetR",
		size = Vector3.new(0.22, 0.38, 0.95),
		cframe = CFrame.new(0.18, 0, -1.52) * CFrame.Angles(0, 0, math.rad(-90)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "FrontFacetL",
		size = Vector3.new(0.22, 0.38, 0.95),
		cframe = CFrame.new(-0.18, 0, -1.52) * CFrame.Angles(0, 0, math.rad(90)),
		color = cyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	-- Outer amethyst-violet stained-glass ForceField mantle + cathedral brass ring collar.
	makePart({
		name = "StainedMantle",
		size = Vector3.new(0.76, 0.76, 1.95),
		cframe = CFrame.new(0, 0, 0.05) * CFrame.Angles(0, 0, math.rad(45)),
		color = violet,
		material = Enum.Material.ForceField,
		transparency = 0.16,
	}).Parent =
		model
	makePart({
		name = "BrassCollar",
		size = Vector3.new(0.62, 0.62, 0.18),
		cframe = CFrame.new(0, 0, 0.35) * CFrame.Angles(0, 0, math.rad(45)),
		color = gold,
		material = Enum.Material.Metal,
	}).Parent =
		model

	return model
end

-- 3. Inquisidor de Trabuco: Blessed Silver-Cyan Blunderbuss Shrapnel Dart.
local function buildBlunderbussDart(): any
	local iceCyan = Color3.fromRGB(122, 238, 255)
	local hotWhite = Color3.fromRGB(235, 250, 255)
	local darkIron = Color3.fromRGB(48, 52, 62)

	local model = createBaseModel("ProjectileBlunderbussDart", 0.32, hotWhite, iceCyan, 0.14, iceCyan, 8)

	makePart({
		name = "ShrapnelBody",
		size = Vector3.new(0.22, 0.22, 1.55),
		cframe = CFrame.new(0, 0, 0.25) * CFrame.Angles(0, 0, math.rad(45)),
		color = darkIron,
		material = Enum.Material.Metal,
	}).Parent =
		model
	makePart({
		name = "FlameCore",
		size = Vector3.new(0.26, 0.26, 1.35),
		cframe = CFrame.new(0, 0, -0.55) * CFrame.Angles(0, 0, math.rad(45)),
		color = iceCyan,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "TipRight",
		size = Vector3.new(0.10, 0.28, 0.85),
		cframe = CFrame.new(0.14, 0, -1.18) * CFrame.Angles(0, 0, math.rad(-90)),
		color = hotWhite,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "TipLeft",
		size = Vector3.new(0.10, 0.28, 0.85),
		cframe = CFrame.new(-0.14, 0, -1.18) * CFrame.Angles(0, 0, math.rad(90)),
		color = hotWhite,
		material = Enum.Material.Neon,
	}).Parent =
		model

	return model
end

-- 4. Artillero de Órgano: Molten Ember Hand-Cannon Slug.
local function buildOrganSlug(): any
	local emberGold = Color3.fromRGB(255, 198, 72)
	local emberOrange = Color3.fromRGB(255, 96, 36)
	local forgedIron = Color3.fromRGB(54, 48, 52)

	local model = createBaseModel("ProjectileOrganSlug", 0.30, emberGold, emberOrange, 0.14, emberOrange, 9)

	makePart({
		name = "IronCasing",
		size = Vector3.new(0.24, 0.24, 1.05),
		cframe = CFrame.new(0, 0, 0.45) * CFrame.Angles(0, 0, math.rad(45)),
		color = forgedIron,
		material = Enum.Material.Metal,
	}).Parent =
		model
	makePart({
		name = "MoltenCore",
		size = Vector3.new(0.28, 0.28, 1.55),
		cframe = CFrame.new(0, 0, -0.45) * CFrame.Angles(0, 0, math.rad(45)),
		color = emberGold,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "NoseR",
		size = Vector3.new(0.12, 0.26, 0.72),
		cframe = CFrame.new(0.12, 0, -1.24) * CFrame.Angles(0, 0, math.rad(-90)),
		color = emberOrange,
		material = Enum.Material.Neon,
	}).Parent =
		model
	makeWedge({
		name = "NoseL",
		size = Vector3.new(0.12, 0.26, 0.72),
		cframe = CFrame.new(-0.12, 0, -1.24) * CFrame.Angles(0, 0, math.rad(90)),
		color = emberOrange,
		material = Enum.Material.Neon,
	}).Parent =
		model

	return model
end

-- 5. Centinela de Doble Hoja: Crossed X-shaped crimson energy air-slash projectile.
local function buildCrossSlash(): any
	local hotWhite = Color3.fromRGB(255, 230, 240)
	local slashCrimson = Color3.fromRGB(255, 58, 114)
	local slashDeep = Color3.fromRGB(168, 22, 68)

	local model = createBaseModel("ProjectileCrossSlash", 1.85, hotWhite, slashCrimson, 0.18, slashCrimson, 14)

	-- Two crossed forward-swept crescent blades at +42° and -42° around the flight axis (-Z).
	-- Each blade is composed of a forward curved center edge + two swept outer wing segments +
	-- tapered razor wedge tips so it reads unmistakably as an X-shaped cutting shockwave.
	for idx, rollDeg in ipairs({ 42, -42 }) do
		local roll = CFrame.Angles(0, 0, math.rad(rollDeg))
		local tag = if idx == 1 then "A" else "B"

		-- Bright white-hot leading cutting edge (center of crescent, swept forward at -Z).
		makePart({
			name = `SlashEdgeCenter{tag}`,
			size = Vector3.new(2.1, 0.14, 0.34),
			cframe = roll * CFrame.new(0, 0, -0.78),
			color = hotWhite,
			material = Enum.Material.Neon,
		}).Parent =
			model

		-- Crimson main blade arc directly behind the leading edge.
		makePart({
			name = `SlashArcCenter{tag}`,
			size = Vector3.new(2.4, 0.22, 0.72),
			cframe = roll * CFrame.new(0, 0, -0.44),
			color = slashCrimson,
			material = Enum.Material.Neon,
			transparency = 0.08,
		}).Parent =
			model

		-- Deep translucent wake behind the crescent blade.
		makePart({
			name = `SlashWakeCenter{tag}`,
			size = Vector3.new(1.9, 0.18, 0.85),
			cframe = roll * CFrame.new(0, 0, 0.12),
			color = slashDeep,
			material = Enum.Material.Neon,
			transparency = 0.45,
		}).Parent =
			model

		-- Swept-back left & right crescent horns + razor tips forming the sharp X arms.
		for _, side in ipairs({ -1, 1 }) do
			local sideTag = if side < 0 then "L" else "R"
			local sweepYaw = CFrame.Angles(0, math.rad(side * -28), 0)
			local armCF = roll * CFrame.new(side * 1.45, 0, -0.34) * sweepYaw
			makePart({
				name = `SlashHornEdge{tag}{sideTag}`,
				size = Vector3.new(1.45, 0.12, 0.24),
				cframe = armCF * CFrame.new(0, 0, -0.14),
				color = hotWhite,
				material = Enum.Material.Neon,
			}).Parent =
				model
			makePart({
				name = `SlashHornBody{tag}{sideTag}`,
				size = Vector3.new(1.6, 0.18, 0.48),
				cframe = armCF * CFrame.new(0, 0, 0.06),
				color = slashCrimson,
				material = Enum.Material.Neon,
				transparency = 0.14,
			}).Parent =
				model
			local tipRoll = CFrame.Angles(0, 0, math.rad(if side > 0 then -90 else 90))
			makeWedge({
				name = `SlashTip{tag}{sideTag}`,
				size = Vector3.new(0.14, 0.95, 0.42),
				cframe = roll * CFrame.new(side * 2.25, 0, 0.12) * CFrame.Angles(0, math.rad(side * -38), 0) * tipRoll,
				color = hotWhite,
				material = Enum.Material.Neon,
			}).Parent =
				model
		end
	end

	-- White-hot core spark at the X intersection.
	makePart({
		name = "CrossCore",
		size = Vector3.new(0.52, 0.52, 0.52),
		cframe = CFrame.new(0, 0, -0.68) * CFrame.Angles(math.rad(45), math.rad(45), 0),
		color = hotWhite,
		material = Enum.Material.Neon,
	}).Parent =
		model

	return model
end

writeModel("ProjectileCrossbowBolt.rbxmx", buildCrossbowBolt())
writeModel("ProjectileArcaneShard.rbxmx", buildArcaneShard())
writeModel("ProjectileBlunderbussDart.rbxmx", buildBlunderbussDart())
writeModel("ProjectileOrganSlug.rbxmx", buildOrganSlug())
writeModel("ProjectileCrossSlash.rbxmx", buildCrossSlash())
print("All 5 Gothic projectile .rbxmx models generated.")
