--!strict
--[[
	Generates the five tracked 180x180 Medieval Gothic cathedral arena `.rbxmx` models under
	`assets/models/ComplexArena*.rbxmx` using Lune (`@lune/roblox`).

	Run whenever arena geometry changes:
		lune run scripts/generate-arena.luau

	Visual theme: Pure Medieval Gothic Fortress Cathedral ("El Complejo") — carved dark stone
	masonry (`Slate`, `Basalt`, `Cobblestone`), weathered cathedral oak (`WoodPlanks`, `Wood`),
	forged wrought iron (`CorrodedMetal`, `Metal`), tarnished bronze/brass, crimson velvet
	tapestries (`Fabric`), flickering iron wall torches, standing braziers, wax-candle shrines,
	pointed lancet & rose stained-glass windows, clustered Gothic stone columns, carved stone
	sarcophagus/altar cover walls, and crenelated castle watchtowers. Zero cyberpunk neon strips.

	Designed for the fixed isometric camera (`CAMERA_YAW = 45`, `CAMERA_PITCH = 50`, at +X/+Z):
	  - North (-Z) and West (-X) are tall Gothic cathedral hero backdrop walls (`H = 26`) with
	    pointed arches, muted leaded stained glass, crimson banners, flaming iron wall torches,
	    stone battlements, the Grand Oak & Iron Cathedral Gate (`BlastDoor`), and the West
	    Rose-Window Apse (`ObservationBay`).
	  - South (+Z) and East (+X) are low cutaway stone castle parapets with wrought-iron spear
	    railings plus invisible full-height containment bounds so the camera stays unobstructed.
	  - Floor footprint is 180x180 studs with top face at y = 0 and all decorative floor inlays
	    non-colliding so dashes and lunges glide smoothly.

	Theme-tracked emissives (read by `client/features/world/ArenaTheme.luau`):
	  - `B >= R` -> tracks active floor theme `primary` (stained-glass windows & gate keystone seal).
	  - `R > B`  -> tracks active floor theme `secondary` (braziers, wall torches, candles, rose hearth).

	Stamps explicit `PrimaryPart` (`Floor`) and `WorldPivot` at the origin (CLAUDE.md).
]]

local roblox = require("@lune/roblox")

local ModelOutput = require("./lib/model-output")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local Color3 = roblox.Color3
local ColorSequence = roblox.ColorSequence
local ColorSequenceKeypoint = roblox.ColorSequenceKeypoint
local NumberSequence = roblox.NumberSequence
local NumberSequenceKeypoint = roblox.NumberSequenceKeypoint
local NumberRange = roblox.NumberRange
local Enum = roblox.Enum

local OUT_DIR = ModelOutput.outDir()
local ROOM = 180
local HALF = ROOM / 2 -- 90
local WALL_T = 3.6
local BACK_WALL_H = 26
local FRONT_CURB_H = 2.8
-- Invisible full-height anti-climb barrier height: stops jumping or double-jumping onto any
-- pillar, shrine, brazier, chest, or perimeter curb while keeping sightlines clear.
local NO_CLIMB_H = 40

-- Pure Medieval Gothic material palette: warm dark stone, weathered oak, wrought iron, aged brass.
local C_STONE_FLOOR = Color3.fromRGB(46, 43, 44)
local C_STONE_DARK = Color3.fromRGB(34, 31, 34)
local C_STONE_WALL = Color3.fromRGB(56, 52, 54)
local C_STONE_CARVED = Color3.fromRGB(74, 68, 66)
local C_STONE_TRIM = Color3.fromRGB(92, 84, 78)
local C_WOOD_DARK = Color3.fromRGB(58, 38, 26)
local C_WOOD_OAK = Color3.fromRGB(82, 56, 36)
local C_IRON = Color3.fromRGB(36, 35, 38)
local C_IRON_MID = Color3.fromRGB(56, 54, 58)
local C_IRON_HIGHLIGHT = Color3.fromRGB(94, 88, 86)
local C_CRIMSON = Color3.fromRGB(118, 22, 28)
local C_CRIMSON_DARK = Color3.fromRGB(72, 16, 20)
local C_BRASS = Color3.fromRGB(168, 132, 68)
local C_WAX = Color3.fromRGB(232, 222, 198)
local C_GLASS_LEAD = Color3.fromRGB(52, 56, 68)
-- Theme-tracked emissives (`ArenaTheme.luau`: B >= R -> primary stained glass, R > B -> secondary fire).
local C_STAINED = Color3.fromRGB(178, 192, 212)
local C_FIRE = Color3.fromRGB(246, 152, 56)

local function folder(name: string, parent: any): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function part(props: {
	name: string,
	size: any,
	cframe: any,
	color: any,
	material: any?,
	transparency: number?,
	shape: any?,
	canCollide: boolean?,
	castShadow: boolean?,
	parent: any,
}): any
	local p = Instance.new("Part")
	p.Name = props.name
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Material = props.material or Enum.Material.Slate
	p.Transparency = props.transparency or 0
	if props.shape then
		p.Shape = props.shape
	end
	p.Anchored = true
	local collide = if props.canCollide ~= nil then props.canCollide else true
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = collide
	p.CastShadow = if props.castShadow ~= nil then props.castShadow else collide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.parent
	return p
end

local function addLight(parent: any, color: any, range: number, brightness: number, shadows: boolean?)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = shadows == true
	light.Parent = parent
end

-- Soft rising medieval fire & embers (braziers, wall torches, turret fire-baskets).
local function addFireParticles(parent: any, rate: number, scale: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "GothicFire"
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 128)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(245, 114, 34)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(112, 24, 18)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.78 * scale),
		NumberSequenceKeypoint.new(0.42, 1.18 * scale),
		NumberSequenceKeypoint.new(1, 0.1 * scale),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(0.62, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.55, 1.15)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(2.6 * scale, 5.4 * scale)
	emitter.SpreadAngle = Vector2.new(16, 16)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.LightEmission = 0.85
	emitter.Parent = parent
end

-- Invisible full-height collision column (`Y = 0..NO_CLIMB_H`) placed over solid structures and
-- props so players cannot walk through them OR jump/double-jump onto them.
local function addNoClimbHull(name: string, sx: number, sz: number, cf: any, parent: any): any
	return part({
		name = name,
		size = Vector3.new(sx, NO_CLIMB_H, sz),
		cframe = cf * CFrame.new(0, NO_CLIMB_H / 2, 0),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = parent,
	})
end

-- Medieval wrought-iron wall torch mounted on a stone buttress or pier (bracket + wooden shaft +
-- iron flame cage + warm ember core + rising flame particles). Replaces vertical neon lightbars.
local function addWallTorch(name: string, cf: any, parent: any)
	-- Forged iron wall plate & angled support bracket.
	part({
		name = `{name}_Plate`,
		size = Vector3.new(0.95, 2.6, 0.35),
		cframe = cf * CFrame.new(0, -0.4, 0.15),
		color = C_IRON,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Bracket`,
		size = Vector3.new(0.32, 0.32, 1.45),
		cframe = cf * CFrame.new(0, -0.45, 0.78),
		color = C_IRON,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	-- Tilted dark-oak torch shaft & iron fire-cage crown.
	local shaftCf = cf * CFrame.new(0, 0.25, 1.35) * CFrame.Angles(math.rad(16), 0, 0)
	part({
		name = `{name}_Shaft`,
		size = Vector3.new(0.36, 2.6, 0.36),
		cframe = shaftCf,
		color = C_WOOD_DARK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Cage`,
		size = Vector3.new(0.92, 0.78, 0.92),
		cframe = shaftCf * CFrame.new(0, 1.35, 0),
		color = C_IRON_MID,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_BrassBand`,
		size = Vector3.new(0.98, 0.18, 0.98),
		cframe = shaftCf * CFrame.new(0, 1.05, 0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = parent,
	})
	local flame = part({
		name = `{name}_Flame`,
		size = Vector3.new(0.68, 0.85, 0.68),
		cframe = shaftCf * CFrame.new(0, 1.85, 0),
		color = C_FIRE,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
		parent = parent,
	})
	addLight(flame, C_FIRE, 38, 1.15)
	addFireParticles(flame, 10, 0.55)
end

-- Cluster of tall wax candles with tiny warm flames (used on stone shrines & pillar niches).
local function addCandleCluster(name: string, cf: any, parent: any, addPointLight: boolean?)
	local offsets = {
		{ -0.42, 0.95, -0.15, 0.24 },
		{ 0.04, 1.32, 0.12, 0.26 },
		{ 0.44, 0.82, -0.18, 0.22 },
	}
	for i, c in ipairs(offsets) do
		local ox, h, oz, w = c[1], c[2], c[3], c[4]
		part({
			name = `{name}_Wax_{i}`,
			size = Vector3.new(w, h, w),
			cframe = cf * CFrame.new(ox, h / 2, oz),
			color = C_WAX,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = parent,
		})
		local tip = part({
			name = `{name}_Flame_{i}`,
			size = Vector3.new(0.16, 0.26, 0.16),
			cframe = cf * CFrame.new(ox, h + 0.16, oz),
			color = C_FIRE,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			canCollide = false,
			parent = parent,
		})
		if addPointLight and i == 2 then
			addLight(tip, C_FIRE, 24, 0.85)
		end
	end
end

--=============================================================================
-- Cathedral Nave Floor & Carved Flagstone Masonry (all flush, CanCollide = false)
--=============================================================================

local function buildFloorDetails(root: any)
	local f = folder("FloorDetails", root)

	-- Central Carved Stone Sanctuary Dais (26x26 octagonal flagstone & tarnished brass compass).
	part({
		name = "CenterDaisOuter",
		size = Vector3.new(26.4, 0.07, 26.4),
		cframe = CFrame.new(0, 0.018, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})
	part({
		name = "CenterDaisOctagon",
		size = Vector3.new(23.2, 0.08, 23.2),
		cframe = CFrame.new(0, 0.022, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = C_STONE_WALL,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = f,
	})
	part({
		name = "CenterDaisInner",
		size = Vector3.new(17.5, 0.09, 17.5),
		cframe = CFrame.new(0, 0.026, 0),
		color = C_STONE_CARVED,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})
	-- Recessed tarnished brass & crimson stone heraldic cross-star at the heart of the nave.
	for _, rotDeg in ipairs({ 0, 45 }) do
		part({
			name = `CenterSigilStar_{rotDeg}`,
			size = Vector3.new(12.2, 0.10, 1.35),
			cframe = CFrame.new(0, 0.032, 0) * CFrame.Angles(0, math.rad(rotDeg), 0),
			color = if rotDeg == 0 then C_CRIMSON_DARK else C_IRON_MID,
			material = if rotDeg == 0 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = f,
		})
		part({
			name = `CenterSigilCross_{rotDeg}`,
			size = Vector3.new(1.35, 0.10, 12.2),
			cframe = CFrame.new(0, 0.032, 0) * CFrame.Angles(0, math.rad(rotDeg), 0),
			color = if rotDeg == 0 then C_CRIMSON_DARK else C_IRON_MID,
			material = if rotDeg == 0 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = f,
		})
	end
	part({
		name = "CenterBrassSeal",
		size = Vector3.new(4.2, 0.11, 4.2),
		cframe = CFrame.new(0, 0.036, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = f,
	})

	-- Carved stone curbing & brass medallions framing the central sanctuary dais (no neon strips).
	local padEdge = 12.5
	for _, spec in ipairs({
		{ "DaisCurbN", Vector3.new(20, 0.10, 0.9), CFrame.new(0, 0.032, -padEdge) },
		{ "DaisCurbS", Vector3.new(20, 0.10, 0.9), CFrame.new(0, 0.032, padEdge) },
		{ "DaisCurbW", Vector3.new(0.9, 0.10, 20), CFrame.new(-padEdge, 0.032, 0) },
		{ "DaisCurbE", Vector3.new(0.9, 0.10, 20), CFrame.new(padEdge, 0.032, 0) },
	}) do
		part({
			name = spec[1],
			size = spec[2],
			cframe = spec[3],
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = f,
		})
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part({
				name = `DaisMedallion_{sx}_{sz}`,
				size = Vector3.new(3.0, 0.11, 3.0),
				cframe = CFrame.new(sx * 11.8, 0.035, sz * 11.8) * CFrame.Angles(0, math.rad(45), 0),
				color = C_BRASS,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = f,
			})
		end
	end

	-- Grand Nave & Transept Carved Cobblestone Aisles leading to North Gate & West Rose Apse.
	local laneLen = HALF - 16
	part({
		name = "NaveAisleNorth",
		size = Vector3.new(17.5, 0.055, laneLen),
		cframe = CFrame.new(0, 0.01, -(13 + laneLen / 2)),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})
	-- Woven deep crimson cathedral nave carpet runner bordered by tarnished brass strips.
	part({
		name = "NaveCarpetNorth",
		size = Vector3.new(8.6, 0.075, laneLen - 4),
		cframe = CFrame.new(0, 0.02, -(14 + (laneLen - 4) / 2)),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = f,
	})
	part({
		name = "TranseptAisleWest",
		size = Vector3.new(laneLen, 0.055, 16.5),
		cframe = CFrame.new(-(13 + laneLen / 2), 0.01, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})
	part({
		name = "TranseptCarpetWest",
		size = Vector3.new(laneLen - 4, 0.075, 7.2),
		cframe = CFrame.new(-(14 + (laneLen - 4) / 2), 0.02, 0),
		color = C_CRIMSON_DARK,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = f,
	})
	part({
		name = "NaveAisleSouth",
		size = Vector3.new(13.5, 0.055, laneLen),
		cframe = CFrame.new(0, 0.01, 13 + laneLen / 2),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})
	part({
		name = "TranseptAisleEast",
		size = Vector3.new(laneLen, 0.055, 13.5),
		cframe = CFrame.new(13 + laneLen / 2, 0.01, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = f,
	})

	-- Tarnished gold embroidery trim & carved stone curbs flanking the aisles.
	for _, side in ipairs({ -4.55, 4.55 }) do
		part({
			name = `CarpetTrimN_{side}`,
			size = Vector3.new(0.45, 0.08, laneLen - 4),
			cframe = CFrame.new(side, 0.022, -(14 + (laneLen - 4) / 2)),
			color = C_BRASS,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = f,
		})
	end
	for _, side in ipairs({ -8.9, 8.9 }) do
		part({
			name = `AisleCurbN_{side}`,
			size = Vector3.new(0.85, 0.07, laneLen),
			cframe = CFrame.new(side, 0.016, -(13 + laneLen / 2)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = f,
		})
		part({
			name = `AisleCurbW_{side}`,
			size = Vector3.new(laneLen, 0.07, 0.85),
			cframe = CFrame.new(-(13 + laneLen / 2), 0.016, side),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = f,
		})
	end

	-- Carved stone flagstone mortar seams dividing the 180x180 cathedral nave into masonry bays.
	for _, offset in ipairs({ -60, -30, 30, 60 }) do
		part({
			name = `FlagstoneJointX_{offset}`,
			size = Vector3.new(ROOM - 8, 0.035, 0.7),
			cframe = CFrame.new(0, 0.005, offset),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = f,
		})
		part({
			name = `FlagstoneJointZ_{offset}`,
			size = Vector3.new(0.7, 0.035, ROOM - 8),
			cframe = CFrame.new(offset, 0.005, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = f,
		})
	end

	-- Perimeter carved cobblestone cloister border (replaces industrial DiamondPlate grates).
	local borderInset = HALF - 3.6
	for _, spec in ipairs({
		{ "CloisterFlagN", Vector3.new(ROOM - 6, 0.055, 5.4), CFrame.new(0, 0.009, -borderInset) },
		{ "CloisterFlagS", Vector3.new(ROOM - 6, 0.055, 5.4), CFrame.new(0, 0.009, borderInset) },
		{ "CloisterFlagW", Vector3.new(5.4, 0.055, ROOM - 14), CFrame.new(-borderInset, 0.009, 0) },
		{ "CloisterFlagE", Vector3.new(5.4, 0.055, ROOM - 14), CFrame.new(borderInset, 0.009, 0) },
	}) do
		part({
			name = spec[1],
			size = spec[2],
			cframe = spec[3],
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = f,
		})
	end

	-- Four outer quadrant carved stone sanctuary paving squares at (±48, ±48).
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local cx, cz = sx * 48, sz * 48
			part({
				name = `QuadSanctum_{sx}_{sz}`,
				size = Vector3.new(20.5, 0.055, 20.5),
				cframe = CFrame.new(cx, 0.012, cz),
				color = C_STONE_DARK,
				material = Enum.Material.Cobblestone,
				canCollide = false,
				parent = f,
			})
			part({
				name = `QuadStoneInlay_{sx}_{sz}`,
				size = Vector3.new(16, 0.068, 16),
				cframe = CFrame.new(cx, 0.017, cz) * CFrame.Angles(0, math.rad(45), 0),
				color = C_STONE_CARVED,
				material = Enum.Material.Slate,
				canCollide = false,
				parent = f,
			})
		end
	end

	-- Four medieval dark-stone dungeon drainage grates at (±26, ±26) with forged iron bars (no neon).
	for idx, spec in ipairs({
		{ -26, -26 },
		{ 26, -26 },
		{ -26, 26 },
		{ 26, 26 },
	}) do
		local vx, vz = spec[1], spec[2]
		part({
			name = `CryptGrateCurb_{idx}`,
			size = Vector3.new(10.6, 0.06, 10.6),
			cframe = CFrame.new(vx, 0.012, vz),
			color = C_STONE_TRIM,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = f,
		})
		part({
			name = `CryptGratePit_{idx}`,
			size = Vector3.new(8.6, 0.068, 8.6),
			cframe = CFrame.new(vx, 0.016, vz),
			color = Color3.fromRGB(14, 12, 14),
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = f,
		})
		for slat = -2, 2 do
			part({
				name = `CryptGrateBarX_{idx}_{slat}`,
				size = Vector3.new(8.8, 0.082, 0.52),
				cframe = CFrame.new(vx, 0.024, vz + slat * 1.65),
				color = C_IRON_MID,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = f,
			})
			part({
				name = `CryptGrateBarZ_{idx}_{slat}`,
				size = Vector3.new(0.42, 0.08, 8.8),
				cframe = CFrame.new(vx + slat * 1.65, 0.022, vz),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = f,
			})
		end
	end

	-- Carved brass & stone floor medallions along the North nave carpet (replaces neon chevrons).
	for _, dist in ipairs({ 24, 42, 60 }) do
		part({
			name = `NaveBrassCrest_{dist}`,
			size = Vector3.new(3.2, 0.085, 3.2),
			cframe = CFrame.new(0, 0.026, -dist) * CFrame.Angles(0, math.rad(45), 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = f,
		})
	end
end

--=============================================================================
-- Gothic Cathedral Hero Walls: North (-Z) & West (-X)
--=============================================================================

-- Builds a tall Medieval Gothic pointed lancet stained-glass window recessed into stone masonry.
local function addStainedGlassWindow(name: string, cf: any, width: number, height: number, glassColor: any, parent: any)
	-- Deep carved stone recess frame & sill.
	part({
		name = `{name}_Recess`,
		size = Vector3.new(width + 2.0, height + 2.0, 0.9),
		cframe = cf * CFrame.new(0, 0, -0.35),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Sill`,
		size = Vector3.new(width + 2.6, 0.95, 1.8),
		cframe = cf * CFrame.new(0, -height * 0.54, 0.55),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = parent,
	})
	-- Softly backlit leaded stained-glass core (higher transparency so it reads as glass, not LED).
	local pane = part({
		name = `{name}_Glass`,
		size = Vector3.new(width, height, 0.32),
		cframe = cf * CFrame.new(0, 0, 0.1),
		color = glassColor,
		material = Enum.Material.Neon,
		transparency = 0.42,
		canCollide = false,
		parent = parent,
	})
	addLight(pane, glassColor, 32, 0.55)
	-- Pointed Gothic arch apex diamond crown above the lancet.
	part({
		name = `{name}_Apex`,
		size = Vector3.new(width * 0.7, width * 0.7, 0.38),
		cframe = cf * CFrame.new(0, height * 0.5, 0.12) * CFrame.Angles(0, 0, math.rad(45)),
		color = glassColor,
		material = Enum.Material.Neon,
		transparency = 0.40,
		canCollide = false,
		parent = parent,
	})
	-- Outer leaded glass sheen.
	part({
		name = `{name}_LeadPane`,
		size = Vector3.new(width + 0.1, height + 0.1, 0.18),
		cframe = cf * CFrame.new(0, 0, 0.32),
		color = C_GLASS_LEAD,
		material = Enum.Material.Glass,
		transparency = 0.58,
		canCollide = false,
		parent = parent,
	})
	-- Heavy carved stone mullions & wrought-iron Gothic tracery bars.
	for _, ox in ipairs({ -width * 0.52, -width * 0.18, width * 0.18, width * 0.52 }) do
		part({
			name = `{name}_Mullion_{ox}`,
			size = Vector3.new(if math.abs(ox) > width * 0.4 then 0.85 else 0.36, height + 2.4, 1.15),
			cframe = cf * CFrame.new(ox, 0.35, 0.48),
			color = if math.abs(ox) > width * 0.4 then C_STONE_CARVED else C_IRON,
			material = if math.abs(ox) > width * 0.4 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = parent,
		})
	end
	for _, oy in ipairs({ -height * 0.25, 0.05, height * 0.32 }) do
		part({
			name = `{name}_Transom_{oy}`,
			size = Vector3.new(width + 1.4, 0.42, 1.05),
			cframe = cf * CFrame.new(0, oy, 0.48),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = parent,
		})
	end
	-- Angled carved stone pointed-arch hood moldings crowning the lancet.
	for _, side in ipairs({ -1, 1 }) do
		part({
			name = `{name}_ArchCrown_{side}`,
			size = Vector3.new(width * 0.82, 1.05, 1.55),
			cframe = cf
				* CFrame.new(side * width * 0.28, height * 0.57, 0.6)
				* CFrame.Angles(0, 0, math.rad(-side * 42)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = parent,
		})
	end
end

-- Hanging medieval crimson & gold heraldic tapestry banner.
local function addGothicBanner(name: string, cf: any, parent: any)
	part({
		name = `{name}_Rod`,
		size = Vector3.new(4.6, 0.36, 0.36),
		cframe = cf * CFrame.new(0, 4.7, 0.35),
		color = C_WOOD_OAK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = parent,
	})
	for _, sx in ipairs({ -2.35, 2.35 }) do
		part({
			name = `{name}_Finial_{sx}`,
			size = Vector3.new(0.55, 0.55, 0.55),
			cframe = cf * CFrame.new(sx, 4.7, 0.35),
			color = C_BRASS,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			canCollide = false,
			parent = parent,
		})
	end
	part({
		name = `{name}_Cloth`,
		size = Vector3.new(3.5, 9.0, 0.18),
		cframe = cf * CFrame.new(0, 0.1, 0.3),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Tip`,
		size = Vector3.new(2.45, 2.45, 0.18),
		cframe = cf * CFrame.new(0, -4.4, 0.3) * CFrame.Angles(0, 0, math.rad(45)),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	-- Gold embroidered Gothic cross emblem on the tapestry.
	part({
		name = `{name}_CrossV`,
		size = Vector3.new(0.45, 6.2, 0.22),
		cframe = cf * CFrame.new(0, 0.35, 0.33),
		color = C_BRASS,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_CrossH`,
		size = Vector3.new(2.1, 0.45, 0.22),
		cframe = cf * CFrame.new(0, 1.55, 0.33),
		color = C_BRASS,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
end

local function buildHeroWalls(root: any)
	local north = folder("NorthWall", root)
	local west = folder("WestWall", root)

	-- Monolithic aged Gothic cathedral stone masonry walls. North wall is split around the
	-- central Cathedral Gate archway (`X = -9.8..+9.8`, `Y = 0..16.3`) so opening the oak doors
	-- reveals a real recessed stone passage rather than a flat wall.
	local northSpanW = (ROOM + WALL_T * 2) / 2 - 9.8
	local northSpanX = 9.8 + northSpanW / 2
	part({
		name = "NorthSlabWest",
		size = Vector3.new(northSpanW, BACK_WALL_H, WALL_T),
		cframe = CFrame.new(-northSpanX, BACK_WALL_H / 2, -(HALF + WALL_T / 2)),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = north,
	})
	part({
		name = "NorthSlabEast",
		size = Vector3.new(northSpanW, BACK_WALL_H, WALL_T),
		cframe = CFrame.new(northSpanX, BACK_WALL_H / 2, -(HALF + WALL_T / 2)),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = north,
	})
	part({
		name = "NorthSlabLintel",
		size = Vector3.new(19.6, BACK_WALL_H - 16.3, WALL_T),
		cframe = CFrame.new(0, 16.3 + (BACK_WALL_H - 16.3) / 2, -(HALF + WALL_T / 2)),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = north,
	})
	part({
		name = "WestSlab",
		size = Vector3.new(WALL_T, BACK_WALL_H, ROOM + WALL_T * 2),
		cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H / 2, 0),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = west,
	})

	-- Carved stone stringcourse & crenelated castle battlements crowning both hero walls.
	part({
		name = "NorthCornice",
		size = Vector3.new(ROOM + WALL_T * 2 + 2.6, 2.2, WALL_T + 2.6),
		cframe = CFrame.new(0, BACK_WALL_H + 0.8, -(HALF + WALL_T / 2)),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		parent = north,
	})
	part({
		name = "WestCornice",
		size = Vector3.new(WALL_T + 2.6, 2.2, ROOM + WALL_T * 2 + 2.6),
		cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 0.8, 0),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		parent = west,
	})
	for pos = -82, 82, 10 do
		part({
			name = `NorthMerlon_{pos}`,
			size = Vector3.new(5.4, 3.0, 2.8),
			cframe = CFrame.new(pos, BACK_WALL_H + 3.2, -(HALF + WALL_T / 2)),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = north,
		})
		part({
			name = `NorthMerlonCap_{pos}`,
			size = Vector3.new(5.8, 0.55, 3.2),
			cframe = CFrame.new(pos, BACK_WALL_H + 4.85, -(HALF + WALL_T / 2)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = north,
		})
		part({
			name = `WestMerlon_{pos}`,
			size = Vector3.new(2.8, 3.0, 5.4),
			cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 3.2, pos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = west,
		})
		part({
			name = `WestMerlonCap_{pos}`,
			size = Vector3.new(3.2, 0.55, 5.8),
			cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 4.85, pos),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = west,
		})
	end

	-- Stepped carved stone wainscoting dado + stone stringcourse molding along wall bases.
	for _, xSpan in ipairs({ { -53, 72 }, { 53, 72 } }) do
		part({
			name = `NorthDado_{xSpan[1]}`,
			size = Vector3.new(xSpan[2], 4.4, 1.4),
			cframe = CFrame.new(xSpan[1], 2.2, -HALF + 0.6),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = north,
		})
		part({
			name = `NorthDadoLedge_{xSpan[1]}`,
			size = Vector3.new(xSpan[2], 0.65, 1.85),
			cframe = CFrame.new(xSpan[1], 4.55, -HALF + 0.72),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = north,
		})
	end
	part({
		name = "WestDado",
		size = Vector3.new(1.4, 4.4, ROOM - 4),
		cframe = CFrame.new(-HALF + 0.6, 2.2, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = west,
	})
	part({
		name = "WestDadoLedge",
		size = Vector3.new(1.85, 0.65, ROOM - 4),
		cframe = CFrame.new(-HALF + 0.72, 4.55, 0),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = west,
	})

	-- Towering carved Gothic stone buttress piers + wrought-iron flaming wall torches.
	local buttressOffsets = { -74, -46, -20, 20, 46, 74 }
	for i, pos in ipairs(buttressOffsets) do
		-- North stone buttress pier + stepped plinth + carved stone pinnacle + flaming wall torch.
		part({
			name = `NorthButtress_{i}`,
			size = Vector3.new(4.4, BACK_WALL_H + 1.5, 3.8),
			cframe = CFrame.new(pos, (BACK_WALL_H + 1.5) / 2, -HALF + 1.3),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = north,
		})
		part({
			name = `NorthButtressFoot_{i}`,
			size = Vector3.new(5.4, 4.8, 4.8),
			cframe = CFrame.new(pos, 2.4, -HALF + 1.6),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = north,
		})
		part({
			name = `NorthButtressCap_{i}`,
			size = Vector3.new(5.0, 1.3, 4.4),
			cframe = CFrame.new(pos, BACK_WALL_H + 1.9, -HALF + 1.3),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = north,
		})
		part({
			name = `NorthPinnacle_{i}`,
			size = Vector3.new(2.2, 6.2, 2.2),
			cframe = CFrame.new(pos, BACK_WALL_H + 5.4, -HALF + 1.3) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = north,
		})
		addWallTorch(`NorthTorch_{i}`, CFrame.new(pos, 11.4, -HALF + 3.25), north)

		-- West stone buttress pier + stepped plinth + carved stone pinnacle + flaming wall torch.
		part({
			name = `WestButtress_{i}`,
			size = Vector3.new(3.8, BACK_WALL_H + 1.5, 4.4),
			cframe = CFrame.new(-HALF + 1.3, (BACK_WALL_H + 1.5) / 2, pos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = west,
		})
		part({
			name = `WestButtressFoot_{i}`,
			size = Vector3.new(4.8, 4.8, 5.4),
			cframe = CFrame.new(-HALF + 1.6, 2.4, pos),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = west,
		})
		part({
			name = `WestButtressCap_{i}`,
			size = Vector3.new(4.4, 1.3, 5.0),
			cframe = CFrame.new(-HALF + 1.3, BACK_WALL_H + 1.9, pos),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = west,
		})
		part({
			name = `WestPinnacle_{i}`,
			size = Vector3.new(2.2, 6.2, 2.2),
			cframe = CFrame.new(-HALF + 1.3, BACK_WALL_H + 5.4, pos) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = west,
		})
		addWallTorch(`WestTorch_{i}`, CFrame.new(-HALF + 3.25, 11.4, pos) * CFrame.Angles(0, math.rad(90), 0), west)
	end

	-- Stained-glass Gothic lancet windows & crimson tapestry banners nestled between buttresses.
	local windowBays = { -60, -33, 33, 60 }
	for idx, offset in ipairs(windowBays) do
		addStainedGlassWindow(`NorthWindow_{idx}`, CFrame.new(offset, 14.5, -HALF + 0.5), 7.2, 12.5, C_STAINED, north)
		addStainedGlassWindow(
			`WestWindow_{idx}`,
			CFrame.new(-HALF + 0.5, 14.5, offset) * CFrame.Angles(0, math.rad(90), 0),
			7.2,
			12.5,
			C_STAINED,
			west
		)
	end
	for idx, offset in ipairs({ -74, -46, 46, 74 }) do
		addGothicBanner(`NorthBanner_{idx}`, CFrame.new(offset, 18.6, -HALF + 3.3), north)
		addGothicBanner(
			`WestBanner_{idx}`,
			CFrame.new(-HALF + 3.3, 18.6, offset) * CFrame.Angles(0, math.rad(90), 0),
			west
		)
	end

	-- High dark-oak timber cloister gallery beams & stone corbels along upper walls (replaces metal beams).
	local timber = folder("GothicWallTimber", root)
	for idx, py in ipairs({ 21.8, 24.4 }) do
		part({
			name = `NorthOakBeam_{idx}`,
			size = Vector3.new(ROOM - 10, 1.1, 1.3),
			cframe = CFrame.new(0, py, -HALF + 2.2),
			color = if idx == 1 then C_WOOD_DARK else C_STONE_TRIM,
			material = if idx == 1 then Enum.Material.WoodPlanks else Enum.Material.Slate,
			canCollide = false,
			parent = timber,
		})
		part({
			name = `WestOakBeam_{idx}`,
			size = Vector3.new(1.3, 1.1, ROOM - 10),
			cframe = CFrame.new(-HALF + 2.2, py, 0),
			color = if idx == 1 then C_WOOD_DARK else C_STONE_TRIM,
			material = if idx == 1 then Enum.Material.WoodPlanks else Enum.Material.Slate,
			canCollide = false,
			parent = timber,
		})
	end
end

--=============================================================================
-- Hero Landmarks: Grand Oak & Iron Cathedral Gate (`BlastDoor`) & West Rose Apse
--=============================================================================

local function buildLandmarks(root: any)
	-- Grand Medieval Gothic Cathedral Gate (`BlastDoor` preserves `DoorLeft`, `DoorRight`,
	-- `DoorStatusBar` cleanly for `RunService.setBlastDoorOpen`).
	local door = folder("BlastDoor", root)

	-- Twin massive carved stone gatehouse towers framing the pointed archway.
	for _, side in ipairs({ -1, 1 }) do
		local sx = side * 12.2
		part({
			name = if side < 0 then "FrameLeft" else "FrameRight",
			size = Vector3.new(4.8, 22, 5.4),
			cframe = CFrame.new(sx, 11.0, -HALF + 1.9),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = door,
		})
		part({
			name = `GatePlinth_{side}`,
			size = Vector3.new(5.8, 3.2, 6.2),
			cframe = CFrame.new(sx, 1.6, -HALF + 2.1),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = door,
		})
		part({
			name = `GateCapital_{side}`,
			size = Vector3.new(5.6, 1.6, 6.0),
			cframe = CFrame.new(sx, 22.4, -HALF + 1.9),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = door,
		})
		part({
			name = `GateSpire_{side}`,
			size = Vector3.new(2.8, 8.2, 2.8),
			cframe = CFrame.new(sx, 26.8, -HALF + 1.9) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = door,
		})
		-- Pointed stone cathedral arch gables rising to a central cross finial.
		part({
			name = `GateArchGable_{side}`,
			size = Vector3.new(15.8, 2.6, 4.8),
			cframe = CFrame.new(side * 5.8, 22.2, -HALF + 2.0) * CFrame.Angles(0, 0, math.rad(-side * 34)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = door,
		})
	end
	-- Stone Gothic finial cross crowning the gate gable apex.
	part({
		name = "GateApexCrossV",
		size = Vector3.new(0.85, 4.4, 0.85),
		cframe = CFrame.new(0, 27.6, -HALF + 2.0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = door,
	})
	part({
		name = "GateApexCrossH",
		size = Vector3.new(2.8, 0.75, 0.75),
		cframe = CFrame.new(0, 28.4, -HALF + 2.0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = door,
	})
	-- Carved stone arch lintel & raised wrought-iron portcullis spikes overhead.
	part({
		name = "FrameHeader",
		size = Vector3.new(28.8, 3.8, 5.2),
		cframe = CFrame.new(0, 18.2, -HALF + 1.9),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = door,
	})
	-- Recessed vaulted stone cathedral passage behind the gate (`Z = -HALF` to `-HALF - 14`),
	-- revealed when `DoorLeft`/`DoorRight` swing inward and `PortcullisTooth_*` rises.
	part({
		name = "DoorPassageFloor",
		size = Vector3.new(20.6, 2.0, 15.0),
		cframe = CFrame.new(0, -1.0, -HALF - 7.0),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = true,
		parent = door,
	})
	part({
		name = "DoorPassageCeiling",
		size = Vector3.new(22.8, 2.0, 15.0),
		cframe = CFrame.new(0, 17.3, -HALF - 7.0),
		color = C_STONE_DARK,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = door,
	})
	for _, side in ipairs({ -1, 1 }) do
		part({
			name = if side < 0 then "DoorPassageWallLeft" else "DoorPassageWallRight",
			size = Vector3.new(1.6, 17.0, 15.0),
			cframe = CFrame.new(side * 10.6, 8.5, -HALF - 7.0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = true,
			parent = door,
		})
	end
	part({
		name = "DoorPassageBack",
		size = Vector3.new(21.6, 17.5, 1.4),
		cframe = CFrame.new(0, 8.75, -HALF - 14.2),
		color = Color3.fromRGB(10, 15, 14),
		material = Enum.Material.Slate,
		canCollide = true,
		parent = door,
	})
	-- Blessed emerald-gold sanctum portal veil & threshold strip (hidden while closed, illuminated
	-- by `RunService.setBlastDoorOpen` as the cathedral doors swing open).
	local portalGlow = part({
		name = "DoorPortalGlow",
		size = Vector3.new(19.2, 16.0, 0.45),
		cframe = CFrame.new(0, 8.0, -HALF - 4.2),
		color = Color3.fromRGB(78, 224, 146),
		material = Enum.Material.Neon,
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = door,
	})
	addLight(portalGlow, Color3.fromRGB(96, 238, 160), 46, 0)
	part({
		name = "DoorPortalFloor",
		size = Vector3.new(19.2, 0.14, 7.0),
		cframe = CFrame.new(0, 0.06, -HALF + 1.2),
		color = Color3.fromRGB(92, 232, 156),
		material = Enum.Material.Neon,
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = door,
	})

	for ix = -8, 8, 2 do
		part({
			name = `PortcullisTooth_{ix}`,
			size = Vector3.new(0.46, 4.4, 0.46),
			cframe = CFrame.new(ix, 14.3, -HALF + 3.4),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = door,
		})
	end
	-- Heavy weathered dark-oak medieval cathedral double doors (`DoorLeft` / `DoorRight`) with
	-- forged wrought-iron hinge bands & brass ring pulls attached as children so `RunService`
	-- swings the entire ornate leaf cleanly around its outer stone jamb hinge.
	for _, side in ipairs({ -1, 1 }) do
		local leafName = if side < 0 then "DoorLeft" else "DoorRight"
		local leafX = side * 5.0
		local leaf = part({
			name = leafName,
			size = Vector3.new(9.8, 16.2, 1.8),
			cframe = CFrame.new(leafX, 8.1, -HALF + 0.7),
			color = C_WOOD_DARK,
			material = Enum.Material.WoodPlanks,
			canCollide = true,
			parent = door,
		})
		for idx, bandY in ipairs({ 2.4, 8.1, 13.8 }) do
			part({
				name = `{leafName}_Band_{idx}`,
				size = Vector3.new(9.7, 0.72, 2.02),
				cframe = CFrame.new(leafX, bandY, -HALF + 0.7),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = leaf,
			})
		end
		-- Forged vertical stile trim along the inner seam and brass ring pull.
		part({
			name = `{leafName}_Seam`,
			size = Vector3.new(0.65, 16.1, 2.04),
			cframe = CFrame.new(leafX - side * 4.55, 8.1, -HALF + 0.7),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = leaf,
		})
		part({
			name = `{leafName}_Pull`,
			size = Vector3.new(1.15, 1.15, 0.42),
			cframe = CFrame.new(leafX - side * 3.1, 7.2, -HALF + 1.75) * CFrame.Angles(0, 0, math.rad(45)),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = leaf,
		})
	end
	-- Carved stone heraldic keystone crest housing the sanctum seal (`DoorStatusBar`: flips blessed emerald on clear).
	part({
		name = "GateKeystoneFrame",
		size = Vector3.new(6.4, 3.2, 1.1),
		cframe = CFrame.new(0, 18.4, -HALF + 4.35),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = door,
	})
	local headerGlow = part({
		name = "DoorStatusBar",
		size = Vector3.new(4.4, 1.7, 0.45),
		cframe = CFrame.new(0, 18.4, -HALF + 4.78),
		color = C_STAINED,
		material = Enum.Material.Neon,
		transparency = 0.25,
		canCollide = false,
		parent = door,
	})
	addLight(headerGlow, C_STAINED, 44, 1.05)

	-- West Cathedral Rose-Window Apse (`ObservationBay` rebuilt as a pure Gothic stone sanctuary apse).
	local bay = folder("ObservationBay", root)
	part({
		name = "ApseAltarStep",
		size = Vector3.new(5.8, 1.4, 34),
		cframe = CFrame.new(-HALF + 2.4, 0.7, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = bay,
	})
	part({
		name = "ApseSill",
		size = Vector3.new(4.2, 2.4, 34),
		cframe = CFrame.new(-HALF + 1.5, 6.2, 0),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = bay,
	})
	part({
		name = "ApseLintel",
		size = Vector3.new(4.4, 2.4, 35),
		cframe = CFrame.new(-HALF + 1.5, 21.0, 0),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = bay,
	})
	for _, zPos in ipairs({ -16.4, -7.2, 7.2, 16.4 }) do
		part({
			name = `ApseColumn_{zPos}`,
			size = Vector3.new(3.4, 15.2, 2.0),
			cframe = CFrame.new(-HALF + 1.6, 13.5, zPos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = bay,
		})
	end
	part({
		name = "ApseBackShadow",
		size = Vector3.new(0.8, 13.6, 31.4),
		cframe = CFrame.new(-HALF + 0.15, 13.5, 0),
		color = Color3.fromRGB(16, 14, 16),
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = bay,
	})
	-- Circular cathedral stained-glass rose window with carved stone tracery spokes (cylinder + stone wheel).
	local roseGlow = part({
		name = "RoseWindowCore",
		size = Vector3.new(0.45, 12.2, 12.2),
		cframe = CFrame.new(-HALF + 0.85, 13.5, 0),
		color = C_FIRE,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		transparency = 0.42,
		canCollide = false,
		parent = bay,
	})
	addLight(roseGlow, C_FIRE, 44, 0.95)
	for _, zSide in ipairs({ -11.8, 11.8 }) do
		part({
			name = `ApseLancet_{zSide}`,
			size = Vector3.new(0.42, 11.4, 6.4),
			cframe = CFrame.new(-HALF + 0.85, 13.5, zSide),
			color = C_STAINED,
			material = Enum.Material.Neon,
			transparency = 0.44,
			canCollide = false,
			parent = bay,
		})
	end
	-- Heavy carved stone rose-window wheel spokes & hub medallion.
	for _, rotDeg in ipairs({ 0, 30, 60, 90, 120, 150 }) do
		part({
			name = `RoseSpoke_{rotDeg}`,
			size = Vector3.new(0.72, 12.8, 0.45),
			cframe = CFrame.new(-HALF + 1.35, 13.5, 0) * CFrame.Angles(math.rad(rotDeg), 0, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = bay,
		})
	end
	part({
		name = "RoseHubBoss",
		size = Vector3.new(0.9, 2.8, 2.8),
		cframe = CFrame.new(-HALF + 1.45, 13.5, 0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
		parent = bay,
	})
	part({
		name = "ApseLeadedGlass",
		size = Vector3.new(0.28, 13.2, 30.8),
		cframe = CFrame.new(-HALF + 1.85, 13.5, 0),
		color = C_GLASS_LEAD,
		material = Enum.Material.Glass,
		transparency = 0.62,
		canCollide = false,
		parent = bay,
	})
end

--=============================================================================
-- Cutaway Castle Parapets (South +Z & East +X) + Invisible Containment + Towers
--=============================================================================

local function buildCutawayAndCorners(root: any)
	local front = folder("CutawayEdges", root)
	local bounds = folder("Bounds", root)

	-- Low weathered castle stone parapets with coping slabs (zero neon edge strips).
	part({
		name = "SouthParapet",
		size = Vector3.new(ROOM + WALL_T * 2, FRONT_CURB_H, WALL_T),
		cframe = CFrame.new(0, FRONT_CURB_H / 2, HALF + WALL_T / 2),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = front,
	})
	part({
		name = "SouthParapetCoping",
		size = Vector3.new(ROOM + WALL_T * 2 + 0.6, 0.45, WALL_T + 0.6),
		cframe = CFrame.new(0, FRONT_CURB_H + 0.22, HALF + WALL_T / 2),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = front,
	})
	part({
		name = "EastParapet",
		size = Vector3.new(WALL_T, FRONT_CURB_H, ROOM + WALL_T * 2),
		cframe = CFrame.new(HALF + WALL_T / 2, FRONT_CURB_H / 2, 0),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = front,
	})
	part({
		name = "EastParapetCoping",
		size = Vector3.new(WALL_T + 0.6, 0.45, ROOM + WALL_T * 2 + 0.6),
		cframe = CFrame.new(HALF + WALL_T / 2, FRONT_CURB_H + 0.22, 0),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = front,
	})

	-- Carved stone piers & wrought-iron spear finials along South and East cutaway parapets.
	for _, offset in ipairs({ -72, -48, -24, 0, 24, 48, 72 }) do
		part({
			name = `SouthStonePier_{offset}`,
			size = Vector3.new(2.2, FRONT_CURB_H + 1.3, 2.2),
			cframe = CFrame.new(offset, (FRONT_CURB_H + 1.3) / 2, HALF + 1.6),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = front,
		})
		part({
			name = `SouthPostFinial_{offset}`,
			size = Vector3.new(0.75, 1.15, 0.75),
			cframe = CFrame.new(offset, FRONT_CURB_H + 1.9, HALF + 1.6) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = front,
		})
		part({
			name = `EastStonePier_{offset}`,
			size = Vector3.new(2.2, FRONT_CURB_H + 1.3, 2.2),
			cframe = CFrame.new(HALF + 1.6, (FRONT_CURB_H + 1.3) / 2, offset),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = front,
		})
		part({
			name = `EastPostFinial_{offset}`,
			size = Vector3.new(0.75, 1.15, 0.75),
			cframe = CFrame.new(HALF + 1.6, FRONT_CURB_H + 1.9, offset) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = front,
		})
	end

	-- Invisible full-height containment shell (all 4 walls + ceiling at Y = NO_CLIMB_H).
	local boundT = 4
	part({
		name = "NorthBound",
		size = Vector3.new(ROOM + boundT * 2, NO_CLIMB_H, boundT),
		cframe = CFrame.new(0, NO_CLIMB_H / 2, -(HALF + boundT / 2 - 0.5)),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = bounds,
	})
	part({
		name = "WestBound",
		size = Vector3.new(boundT, NO_CLIMB_H, ROOM + boundT * 2),
		cframe = CFrame.new(-(HALF + boundT / 2 - 0.5), NO_CLIMB_H / 2, 0),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = bounds,
	})
	part({
		name = "SouthBound",
		size = Vector3.new(ROOM + boundT * 2, NO_CLIMB_H, boundT),
		cframe = CFrame.new(0, NO_CLIMB_H / 2, HALF + boundT / 2 - 0.5),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = bounds,
	})
	part({
		name = "EastBound",
		size = Vector3.new(boundT, NO_CLIMB_H, ROOM + boundT * 2),
		cframe = CFrame.new(HALF + boundT / 2 - 0.5, NO_CLIMB_H / 2, 0),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = bounds,
	})
	part({
		name = "CeilingBound",
		size = Vector3.new(ROOM + boundT * 2, 4, ROOM + boundT * 2),
		cframe = CFrame.new(0, NO_CLIMB_H + 2, 0),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = bounds,
	})

	-- Corner Medieval Castle Watchtowers on NW, NE, SW (SE stays low stone bastion for open camera).
	local corners = folder("CornerPylons", root)
	for _, spec in ipairs({
		{ "NW", -HALF - 1.0, -HALF - 1.0, BACK_WALL_H + 6.5, true },
		{ "NE", HALF + 1.0, -HALF - 1.0, BACK_WALL_H + 4.5, true },
		{ "SW", -HALF - 1.0, HALF + 1.0, BACK_WALL_H + 4.5, true },
		{ "SE", HALF + 1.0, HALF + 1.0, FRONT_CURB_H + 2.2, false },
	}) do
		local name, x, z, h, hasSpire = spec[1], spec[2], spec[3], spec[4], spec[5]
		part({
			name = `WatchTower_{name}`,
			size = Vector3.new(8.6, h, 8.6),
			cframe = CFrame.new(x, h / 2, z),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = corners,
		})
		part({
			name = `WatchTowerCorbel_{name}`,
			size = Vector3.new(9.8, 1.6, 9.8),
			cframe = CFrame.new(x, h + 0.6, z),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = corners,
		})
		if hasSpire then
			-- Open stone belfry pillars + hanging bronze bell + stepped slate turret spire (no neon cube).
			for _, sx in ipairs({ -3.2, 3.2 }) do
				for _, sz in ipairs({ -3.2, 3.2 }) do
					part({
						name = `BelfryPost_{name}_{sx}_{sz}`,
						size = Vector3.new(1.5, 4.6, 1.5),
						cframe = CFrame.new(x + sx, h + 3.5, z + sz),
						color = C_STONE_CARVED,
						material = Enum.Material.Slate,
						canCollide = false,
						parent = corners,
					})
				end
			end
			part({
				name = `BelfryBell_{name}`,
				size = Vector3.new(2.8, 3.0, 2.8),
				cframe = CFrame.new(x, h + 3.6, z),
				color = C_BRASS,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = corners,
			})
			part({
				name = `BelfryRoofBase_{name}`,
				size = Vector3.new(8.2, 2.2, 8.2),
				cframe = CFrame.new(x, h + 6.8, z) * CFrame.Angles(0, math.rad(45), 0),
				color = C_STONE_DARK,
				material = Enum.Material.Slate,
				canCollide = false,
				parent = corners,
			})
			part({
				name = `BelfrySpire_{name}`,
				size = Vector3.new(4.2, 9.5, 4.2),
				cframe = CFrame.new(x, h + 11.8, z) * CFrame.Angles(0, math.rad(45), 0),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = corners,
			})
		end
	end
end

--=============================================================================
-- Interior Pure Medieval Gothic Structures, Braziers, Shrines, Chests & Sarcophagi
--=============================================================================

type PillarDef = {
	name: string,
	x: number,
	z: number,
	h: number,
	width: number?,
}

type BunkerDef = {
	name: string,
	x: number,
	z: number,
	yaw: number,
	h: number,
}

type ArenaLayoutSpec = {
	name: string,
	pillars: { PillarDef },
	bunkers: { BunkerDef },
	includeOverheadBridges: boolean,
}

local function buildInteriorStructures(root: any, layout: ArenaLayoutSpec)
	local structures = folder("ArenaStructures", root)

	-- 1. Clustered Medieval Gothic Stone Cathedral Columns (solid carved masonry + engaged
	-- colonnettes + iron binding bands + warm candle sconce; zero glowing neon reactor cores!).
	for _, p in ipairs(layout.pillars) do
		local g = folder(`CathedralPillar_{p.name}`, structures)
		local plinthW = p.width or 10.0
		local coreW = plinthW - 2.4
		local capW = plinthW - 0.3
		local colonnetteOff = coreW / 2 + 0.15

		-- Solid carved stone main shaft + full-height anti-climb collision hull.
		part({
			name = "StoneShaft",
			size = Vector3.new(coreW, p.h, coreW),
			cframe = CFrame.new(p.x, p.h / 2, p.z),
			color = C_STONE_WALL,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = g,
		})
		addNoClimbHull(`PillarHull_{p.name}`, plinthW, plinthW, CFrame.new(p.x, 0, p.z), g)

		-- Two-tier stepped medieval stone plinth base.
		part({
			name = "PlinthBottom",
			size = Vector3.new(plinthW, 1.5, plinthW),
			cframe = CFrame.new(p.x, 0.75, p.z),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			castShadow = true,
			parent = g,
		})
		part({
			name = "PlinthStep",
			size = Vector3.new(plinthW - 1.1, 1.2, plinthW - 1.1),
			cframe = CFrame.new(p.x, 2.0, p.z),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = g,
		})

		-- Engaged clustered Gothic stone shafts on all 4 corners + forged iron collar bands.
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				part({
					name = `ClusterShaft_{sx}_{sz}`,
					size = Vector3.new(1.75, p.h - 1.4, 1.75),
					cframe = CFrame.new(p.x + sx * (coreW / 2 - 0.15), (p.h + 1.2) / 2, p.z + sz * (coreW / 2 - 0.15)),
					color = C_STONE_CARVED,
					material = Enum.Material.Slate,
					canCollide = false,
					castShadow = true,
					parent = g,
				})
			end
		end
		-- Cardinal engaged stone ribs creating classic Gothic compound pier cross-section.
		for _, dir in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local ox, oz = dir[1] * colonnetteOff, dir[2] * colonnetteOff
			part({
				name = `CardinalRib_{dir[1]}_{dir[2]}`,
				size = Vector3.new(if dir[1] ~= 0 then 1.15 else 2.2, p.h - 2.2, if dir[2] ~= 0 then 1.15 else 2.2),
				cframe = CFrame.new(p.x + ox, (p.h + 1.4) / 2, p.z + oz),
				color = C_STONE_TRIM,
				material = Enum.Material.Slate,
				canCollide = false,
				parent = g,
			})
		end
		-- Wrought-iron structural binding rings & brass rivets around the stone pier.
		for _, bandFrac in ipairs({ 0.34, 0.68 }) do
			local by = math.max(3.2, p.h * bandFrac)
			part({
				name = `IronBand_{math.floor(bandFrac * 100)}`,
				size = Vector3.new(coreW + 1.4, 0.45, coreW + 1.4),
				cframe = CFrame.new(p.x, by, p.z),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = g,
			})
		end

		-- Flaming iron wall torch mounted on the camera-facing (+Z) face of tall pillars.
		if p.h >= 12 then
			addWallTorch(`PillarTorch_{p.name}`, CFrame.new(p.x, 7.6, p.z + coreW / 2 + 0.45), g)
		end

		-- Carved stepped Gothic stone capital crown + pinnacle (short ruined column on SE/East <= 9).
		part({
			name = "CapitalNeck",
			size = Vector3.new(capW - 0.9, 1.1, capW - 0.9),
			cframe = CFrame.new(p.x, p.h - 0.3, p.z),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = g,
		})
		part({
			name = "CapitalCrown",
			size = Vector3.new(capW, 1.6, capW),
			cframe = CFrame.new(p.x, p.h + 0.8, p.z),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			castShadow = true,
			parent = g,
		})
		if p.h >= 12 then
			part({
				name = "GothicPinnacle",
				size = Vector3.new(2.2, 4.2, 2.2),
				cframe = CFrame.new(p.x, p.h + 3.6, p.z) * CFrame.Angles(0, math.rad(45), 0),
				color = C_STONE_DARK,
				material = Enum.Material.Slate,
				canCollide = false,
				parent = g,
			})
		end
	end

	-- 2. Perimeter Medieval Gothic Props (Braziers, Oak Chests/Barrels, Candle Shrines, Crypts, Tombs).
	local decor = folder("DecorProps", structures)

	local function addBrazier(name: string, x: number, z: number)
		local cf = CFrame.new(x, 0, z)
		part({
			name = `{name}_Base`,
			size = Vector3.new(3.8, 1.2, 3.8),
			cframe = cf * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		addNoClimbHull(`{name}_Hull`, 4.2, 4.2, cf, decor)
		part({
			name = `{name}_Stem`,
			size = Vector3.new(1.7, 3.4, 1.7),
			cframe = cf * CFrame.new(0, 2.8, 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		part({
			name = `{name}_Bowl`,
			size = Vector3.new(3.6, 1.15, 3.6),
			cframe = cf * CFrame.new(0, 4.8, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON_MID,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		part({
			name = `{name}_Rim`,
			size = Vector3.new(3.9, 0.28, 3.9),
			cframe = cf * CFrame.new(0, 5.4, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
		local coals = part({
			name = `{name}_FireCore`,
			size = Vector3.new(2.4, 0.72, 2.4),
			cframe = cf * CFrame.new(0, 5.55, 0),
			color = C_FIRE,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			canCollide = false,
			parent = decor,
		})
		addLight(coals, C_FIRE, 38, 1.35)
		addFireParticles(coals, 14, 0.95)
	end

	-- 8 Flaming Iron Braziers framing the North Gate, West Rose Apse, and cathedral cloisters.
	addBrazier("BrazierGateW", -17.5, -84.2)
	addBrazier("BrazierGateE", 17.5, -84.2)
	addBrazier("BrazierApseN", -84.2, -22.5)
	addBrazier("BrazierApseS", -84.2, 22.5)
	addBrazier("BrazierNaveNW", -48, -84.8)
	addBrazier("BrazierNaveNE", 48, -84.8)
	addBrazier("BrazierWestN", -84.8, -48)
	addBrazier("BrazierWestS", -84.8, 48)

	-- Iron-banded weathered oak supply chests & medieval timber coffers along North & West walls.
	local function addOakChest(
		name: string,
		x: number,
		y: number,
		z: number,
		sx: number,
		sy: number,
		sz: number,
		yawDeg: number,
		accentColor: any
	)
		local cf = CFrame.new(x, y + sy / 2, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		part({
			name = name,
			size = Vector3.new(sx, sy, sz),
			cframe = cf,
			color = C_WOOD_OAK,
			material = Enum.Material.WoodPlanks,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		if y <= 0.1 then
			addNoClimbHull(
				`{name}_Hull`,
				sx + 0.25,
				sz + 0.25,
				CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yawDeg), 0),
				decor
			)
		end
		-- Forged iron reinforcing straps & tarnished brass lock clasp.
		part({
			name = `{name}_IronRim`,
			size = Vector3.new(sx + 0.16, 0.34, sz + 0.16),
			cframe = cf * CFrame.new(0, sy * 0.24, 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_Lid`,
			size = Vector3.new(sx + 0.28, 0.55, sz + 0.28),
			cframe = cf * CFrame.new(0, sy / 2, 0),
			color = C_WOOD_DARK,
			material = Enum.Material.WoodPlanks,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_Clasp`,
			size = Vector3.new(0.75, 0.9, 0.35),
			cframe = cf * CFrame.new(0, sy * 0.18, sz / 2 + 0.12),
			color = accentColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
	end

	addOakChest("ChestNW_A", -68, 0, -84.8, 6.0, 4.0, 4.8, 6, C_BRASS)
	addOakChest("ChestNW_B", -60.5, 0, -85.4, 4.4, 3.2, 4.2, -5, C_BRASS)
	addOakChest("ChestNW_Top", -67.2, 4.0, -84.8, 3.6, 2.5, 3.2, 16, C_BRASS)

	addOakChest("ChestNE_A", 68, 0, -84.8, 6.0, 4.0, 4.8, -8, C_BRASS)
	addOakChest("ChestNE_B", 60.5, 0, -85.4, 4.4, 3.2, 4.2, 7, C_BRASS)
	addOakChest("ChestNE_Top", 68.5, 4.0, -84.8, 3.4, 2.4, 3.2, 10, C_BRASS)

	addOakChest("ChestW_A", -84.8, 0, -64, 4.8, 3.8, 5.8, 4, C_BRASS)
	addOakChest("ChestW_B", -84.8, 0, 64, 4.8, 3.8, 5.8, -6, C_BRASS)
	addOakChest("ChestW_Top", -84.8, 3.8, 64.2, 3.2, 2.4, 3.6, 14, C_BRASS)

	-- Medieval Stone Candle Shrines / Reliquary Altars lining North & West alcoves (replaces neon tablets).
	local function addCandleAltar(name: string, x: number, z: number, yawDeg: number)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		part({
			name = `{name}_Stone`,
			size = Vector3.new(5.6, 4.0, 2.8),
			cframe = cf * CFrame.new(0, 2.0, 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		addNoClimbHull(`{name}_Hull`, 6.0, 3.2, cf, decor)
		part({
			name = `{name}_TableSlab`,
			size = Vector3.new(6.2, 0.55, 3.3),
			cframe = cf * CFrame.new(0, 4.2, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		-- Crimson velvet altar runner cloth draped over the front.
		part({
			name = `{name}_Cloth`,
			size = Vector3.new(2.8, 3.2, 3.45),
			cframe = cf * CFrame.new(0, 2.95, 0.05),
			color = C_CRIMSON,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = decor,
		})
		-- Carved stone reredos cross stele behind the altar + wax candle clusters on both sides.
		part({
			name = `{name}_Stele`,
			size = Vector3.new(3.6, 3.4, 0.65),
			cframe = cf * CFrame.new(0, 6.1, -0.95),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_CrossV`,
			size = Vector3.new(0.45, 2.4, 0.25),
			cframe = cf * CFrame.new(0, 6.2, -0.58),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_CrossH`,
			size = Vector3.new(1.5, 0.42, 0.25),
			cframe = cf * CFrame.new(0, 6.65, -0.58),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
		addCandleCluster(`{name}_CandlesL`, cf * CFrame.new(-1.95, 4.48, 0.25), decor, true)
		addCandleCluster(`{name}_CandlesR`, cf * CFrame.new(1.95, 4.48, 0.25), decor, false)
	end

	addCandleAltar("CandleAltarN_W", -33, -86.2, 0)
	addCandleAltar("CandleAltarN_E", 33, -86.2, 0)
	addCandleAltar("CandleAltarW_N", -86.2, -35, 90)
	addCandleAltar("CandleAltarW_S", -86.2, 35, 90)

	-- Corner Medieval Gothic Memorial Crypt Arches tucked into NW, NE, and SW corners (no neon obelisks).
	local function addGothicCrypt(prefix: string, x: number, z: number, yawDeg: number)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		part({
			name = `{prefix}_Plinth`,
			size = Vector3.new(9.2, 1.5, 5.2),
			cframe = cf * CFrame.new(0, 0.75, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = decor,
		})
		addNoClimbHull(`{prefix}_Hull`, 9.4, 5.4, cf, decor)
		for _, ox in ipairs({ -2.8, 2.8 }) do
			part({
				name = `{prefix}_Pier_{ox}`,
				size = Vector3.new(2.4, 10.6, 2.6),
				cframe = cf * CFrame.new(ox, 6.6, 0),
				color = C_STONE_CARVED,
				material = Enum.Material.Cobblestone,
				canCollide = false,
				castShadow = true,
				parent = decor,
			})
			part({
				name = `{prefix}_Pinnacle_{ox}`,
				size = Vector3.new(1.7, 3.4, 1.7),
				cframe = cf * CFrame.new(ox, 13.4, 0) * CFrame.Angles(0, math.rad(45), 0),
				color = C_STONE_TRIM,
				material = Enum.Material.Slate,
				canCollide = false,
				parent = decor,
			})
		end
		-- Pointed stone shrine gable & central carved stone memorial sword monument.
		part({
			name = `{prefix}_ArchLintel`,
			size = Vector3.new(8.2, 1.5, 3.0),
			cframe = cf * CFrame.new(0, 11.8, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{prefix}_MemorialSwordBlade`,
			size = Vector3.new(0.85, 7.6, 0.42),
			cframe = cf * CFrame.new(0, 5.6, 0),
			color = C_IRON_HIGHLIGHT,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{prefix}_MemorialSwordGuard`,
			size = Vector3.new(3.0, 0.58, 0.65),
			cframe = cf * CFrame.new(0, 7.8, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
	end

	addGothicCrypt("CryptNW", -81.5, -81.5, 45)
	addGothicCrypt("CryptNE", 81.5, -81.5, -45)
	addGothicCrypt("CryptSW", -81.5, 81.5, 135)

	-- Low foreground carved stone tombs & stone mooring bollards hugging South & East curbs
	-- (kept <= 2.4 studs tall visually so the isometric camera at +X/+Z stays unobstructed).
	local function addLowTomb(name: string, x: number, z: number, yawDeg: number)
		local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		part({
			name = `{name}_Slab`,
			size = Vector3.new(5.6, 1.45, 3.6),
			cframe = cf * CFrame.new(0, 0.72, 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = decor,
		})
		addNoClimbHull(`{name}_Hull`, 6.0, 4.2, cf, decor)
		part({
			name = `{name}_Lid`,
			size = Vector3.new(5.2, 0.55, 3.2),
			cframe = cf * CFrame.new(0, 1.72, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_CrossV`,
			size = Vector3.new(3.4, 0.18, 0.52),
			cframe = cf * CFrame.new(0, 2.06, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
		part({
			name = `{name}_CrossH`,
			size = Vector3.new(0.52, 0.18, 1.65),
			cframe = cf * CFrame.new(-0.7, 2.06, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = decor,
		})
	end

	addLowTomb("TombS_W", -34, 85.4, 0)
	addLowTomb("TombS_E", 34, 85.4, 0)
	addLowTomb("TombE_N", 85.4, -34, 90)
	addLowTomb("TombE_S", 85.4, 34, 90)

	for _, offset in ipairs({ -62, -16, 16, 62 }) do
		part({
			name = `BollardS_{offset}`,
			size = Vector3.new(1.6, 2.3, 1.6),
			cframe = CFrame.new(offset, 1.15, HALF - 2.0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		addNoClimbHull(`BollardS_{offset}_Hull`, 2.0, 2.0, CFrame.new(offset, 0, HALF - 2.0), decor)
		part({
			name = `BollardE_{offset}`,
			size = Vector3.new(1.6, 2.3, 1.6),
			cframe = CFrame.new(HALF - 2.0, 1.15, offset) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = decor,
		})
		addNoClimbHull(`BollardE_{offset}_Hull`, 2.0, 2.0, CFrame.new(HALF - 2.0, 0, offset), decor)
	end

	-- 3. Climbable Chest-High Carved Stone Sarcophagi & Gothic Stone Altar Cover Walls.
	-- Solid collider matches actual top height (`spec.h + 0.35`) so players can take cover OR leap atop.
	local bunkers = folder("CoverBunkers", structures)
	for _, spec in ipairs(layout.bunkers) do
		local b = folder(`CoverBunker_{spec.name}`, bunkers)
		local cf = CFrame.new(spec.x, 0, spec.z) * CFrame.Angles(0, math.rad(spec.yaw), 0)
		local solidH = spec.h + 0.35
		-- Stepped stone sarcophagus plinth & main carved stone body.
		part({
			name = "StonePlinth",
			size = Vector3.new(7.2, 0.65, 3.7),
			cframe = cf * CFrame.new(0, 0.32, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			castShadow = true,
			parent = b,
		})
		part({
			name = "StoneAltarCore",
			size = Vector3.new(6.6, spec.h - 0.5, 3.0),
			cframe = cf * CFrame.new(0, 0.4 + (spec.h - 0.5) / 2, 0),
			color = C_STONE_WALL,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = b,
		})
		part({
			name = `BunkerCollider_{spec.name}`,
			size = Vector3.new(7.2, solidH, 3.8),
			cframe = cf * CFrame.new(0, solidH / 2, 0),
			color = C_STONE_WALL,
			transparency = 1,
			canCollide = true,
			castShadow = false,
			parent = b,
		})
		-- Recessed Gothic relief stone panels & central draped crimson cloth banner.
		part({
			name = "CarvedReliefPanel",
			size = Vector3.new(5.2, spec.h - 1.15, 3.22),
			cframe = cf * CFrame.new(0, spec.h * 0.5, 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = b,
		})
		part({
			name = "AltarVelvetRunner",
			size = Vector3.new(1.8, spec.h - 0.55, 3.34),
			cframe = cf * CFrame.new(0, spec.h * 0.56, 0),
			color = C_CRIMSON_DARK,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = b,
		})
		-- Heavy beveled stone sarcophagus lid + brass inlaid Gothic cross on top (zero neon bands!).
		part({
			name = "AltarCopingSlab",
			size = Vector3.new(7.1, 0.44, 3.55),
			cframe = cf * CFrame.new(0, spec.h + 0.14, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = b,
		})
		part({
			name = "LidCrossV",
			size = Vector3.new(3.8, 0.12, 0.42),
			cframe = cf * CFrame.new(0, spec.h + 0.38, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = b,
		})
		part({
			name = "LidCrossH",
			size = Vector3.new(0.42, 0.12, 1.5),
			cframe = cf * CFrame.new(-0.8, spec.h + 0.38, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = b,
		})
		-- Carved corner stone pilasters & forged iron corner brackets.
		for _, sx in ipairs({ -3.2, 3.2 }) do
			part({
				name = `AltarPilaster_{sx}`,
				size = Vector3.new(0.9, spec.h + 0.35, 3.65),
				cframe = cf * CFrame.new(sx, (spec.h + 0.35) / 2, 0),
				color = C_STONE_DARK,
				material = Enum.Material.Slate,
				canCollide = false,
				castShadow = true,
				parent = b,
			})
			part({
				name = `AltarIronCap_{sx}`,
				size = Vector3.new(0.62, 0.28, 0.62),
				cframe = cf * CFrame.new(sx, spec.h + 0.48, 0) * CFrame.Angles(0, math.rad(45), 0),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = b,
			})
		end
	end

	-- 4. Overhead Carved Stone Vault Ribs & Dark Oak Cloister Beams (zero neon glow strips!).
	local rigging = folder("OverheadRigging", structures)
	local riggingParts: { { any } } = {
		{
			"CloisterStoneBeamN",
			Vector3.new(ROOM - 10, 2.2, 2.8),
			CFrame.new(0, 23.8, -HALF + 4.8),
			C_STONE_CARVED,
			Enum.Material.Cobblestone,
		},
		{
			"CloisterOakBeamN",
			Vector3.new(ROOM - 12, 0.7, 3.0),
			CFrame.new(0, 22.4, -HALF + 4.8),
			C_WOOD_DARK,
			Enum.Material.WoodPlanks,
		},
		{
			"CloisterStoneBeamW",
			Vector3.new(2.8, 2.2, ROOM - 10),
			CFrame.new(-HALF + 4.8, 23.8, 0),
			C_STONE_CARVED,
			Enum.Material.Cobblestone,
		},
		{
			"CloisterOakBeamW",
			Vector3.new(3.0, 0.7, ROOM - 12),
			CFrame.new(-HALF + 4.8, 22.4, 0),
			C_WOOD_DARK,
			Enum.Material.WoodPlanks,
		},
	}
	if layout.includeOverheadBridges then
		for _, bridge in ipairs({
			{
				"VaultStoneRibNW_N",
				Vector3.new(2.4, 2.4, 40),
				CFrame.new(-48, 17.8, -68),
				C_STONE_CARVED,
				Enum.Material.Cobblestone,
			},
			{
				"VaultOakTieNW_N",
				Vector3.new(1.0, 0.85, 38),
				CFrame.new(-48, 16.4, -68),
				C_WOOD_DARK,
				Enum.Material.WoodPlanks,
			},
			{
				"VaultStoneRibNE_N",
				Vector3.new(2.4, 2.4, 40),
				CFrame.new(48, 17.8, -68),
				C_STONE_CARVED,
				Enum.Material.Cobblestone,
			},
			{
				"VaultOakTieNE_N",
				Vector3.new(1.0, 0.85, 38),
				CFrame.new(48, 16.4, -68),
				C_WOOD_DARK,
				Enum.Material.WoodPlanks,
			},
			{
				"VaultStoneRibNW_W",
				Vector3.new(40, 2.4, 2.4),
				CFrame.new(-68, 17.8, -48),
				C_STONE_CARVED,
				Enum.Material.Cobblestone,
			},
			{
				"VaultOakTieNW_W",
				Vector3.new(38, 0.85, 1.0),
				CFrame.new(-68, 16.4, -48),
				C_WOOD_DARK,
				Enum.Material.WoodPlanks,
			},
			{
				"VaultStoneRibSW_W",
				Vector3.new(40, 2.4, 2.4),
				CFrame.new(-68, 16.0, 48),
				C_STONE_CARVED,
				Enum.Material.Cobblestone,
			},
			{
				"VaultOakTieSW_W",
				Vector3.new(38, 0.85, 1.0),
				CFrame.new(-68, 14.6, 48),
				C_WOOD_DARK,
				Enum.Material.WoodPlanks,
			},
		}) do
			table.insert(riggingParts, bridge)
		end
	end
	for _, spec in ipairs(riggingParts) do
		part({
			name = spec[1],
			size = spec[2],
			cframe = spec[3],
			color = spec[4],
			material = spec[5],
			canCollide = false,
			castShadow = true,
			parent = rigging,
		})
	end
end

local function buildArenaVariant(layout: ArenaLayoutSpec): any
	local model = Instance.new("Model")
	model.Name = layout.name

	-- PrimaryPart: base carved Medieval Gothic slate floor slab with top face at y = 0.
	local floor = part({
		name = "Floor",
		size = Vector3.new(ROOM, 4, ROOM),
		cframe = CFrame.new(0, -2, 0),
		color = C_STONE_FLOOR,
		material = Enum.Material.Slate,
		parent = model,
	})
	floor.PivotOffset = CFrame.new(0, 2, 0)

	buildFloorDetails(model)
	buildHeroWalls(model)
	buildLandmarks(model)
	buildCutawayAndCorners(model)
	buildInteriorStructures(model, layout)

	model.PrimaryPart = floor
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

-- Five 180x180 Medieval Gothic cathedral tactical layouts for the 5-floor randomized room pool.
-- SE / East pillars near the isometric camera (+X/+Z) stay <= 9.0 studs tall for clear sightlines.
local ARENA_SPECS: { ArenaLayoutSpec } = {
	{
		name = "ComplexArena",
		includeOverheadBridges = true,
		pillars = {
			{ name = "NW", x = -48, z = -48, h = 17.5, width = 10.0 },
			{ name = "NE", x = 48, z = -48, h = 17.5, width = 10.0 },
			{ name = "SW", x = -48, z = 48, h = 15.5, width = 10.0 },
			{ name = "SE", x = 48, z = 48, h = 8.8, width = 10.0 },
		},
		bunkers = {
			{ name = "NW", x = -26, z = -60, yaw = 0, h = 3.6 },
			{ name = "NE", x = 26, z = -60, yaw = 0, h = 3.6 },
			{ name = "W", x = -58, z = 0, yaw = 90, h = 3.6 },
			{ name = "E", x = 58, z = 0, yaw = 90, h = 3.2 },
			{ name = "S", x = 0, z = 56, yaw = 0, h = 3.2 },
		},
	},
	{
		name = "ComplexArenaCross",
		includeOverheadBridges = false,
		pillars = {
			{ name = "NW", x = -32, z = -32, h = 16.5, width = 9.2 },
			{ name = "NE", x = 32, z = -32, h = 16.5, width = 9.2 },
			{ name = "SW", x = -32, z = 32, h = 14.5, width = 9.2 },
			{ name = "SE", x = 32, z = 32, h = 8.5, width = 9.2 },
		},
		bunkers = {
			{ name = "N", x = 0, z = -58, yaw = 0, h = 3.6 },
			{ name = "S", x = 0, z = 58, yaw = 0, h = 3.2 },
			{ name = "W", x = -58, z = 0, yaw = 90, h = 3.6 },
			{ name = "E", x = 58, z = 0, yaw = 90, h = 3.2 },
		},
	},
	{
		name = "ComplexArenaReactor",
		includeOverheadBridges = false,
		pillars = {
			{ name = "WestBelfry", x = -40, z = 0, h = 18.5, width = 12.0 },
			{ name = "EastBelfry", x = 40, z = 0, h = 9.0, width = 12.0 },
		},
		bunkers = {
			{ name = "NW", x = -34, z = -48, yaw = 0, h = 3.6 },
			{ name = "NE", x = 34, z = -48, yaw = 0, h = 3.6 },
			{ name = "SW", x = -34, z = 48, yaw = 0, h = 3.2 },
			{ name = "SE", x = 34, z = 48, yaw = 0, h = 3.2 },
			{ name = "N", x = 0, z = -34, yaw = 0, h = 3.5 },
			{ name = "S", x = 0, z = 34, yaw = 0, h = 3.2 },
		},
	},
	{
		name = "ComplexArenaCorridor",
		includeOverheadBridges = false,
		pillars = {
			{ name = "W1", x = -42, z = -46, h = 16.5, width = 8.8 },
			{ name = "W2", x = -42, z = 0, h = 16.5, width = 8.8 },
			{ name = "W3", x = -42, z = 46, h = 14.5, width = 8.8 },
			{ name = "E1", x = 42, z = -46, h = 15.0, width = 8.8 },
			{ name = "E2", x = 42, z = 0, h = 8.8, width = 8.8 },
			{ name = "E3", x = 42, z = 46, h = 8.2, width = 8.8 },
		},
		bunkers = {
			{ name = "CenterN", x = 0, z = -44, yaw = 0, h = 3.6 },
			{ name = "CenterS", x = 0, z = 44, yaw = 0, h = 3.2 },
			{ name = "MidW", x = -20, z = -20, yaw = 90, h = 3.4 },
			{ name = "MidE", x = 20, z = 20, yaw = 90, h = 3.2 },
		},
	},
	{
		name = "ComplexArenaVault",
		includeOverheadBridges = false,
		pillars = {
			{ name = "NW", x = -58, z = -58, h = 18.5, width = 10.0 },
			{ name = "NE", x = 58, z = -58, h = 18.5, width = 10.0 },
			{ name = "SW", x = -58, z = 58, h = 16.0, width = 10.0 },
			{ name = "SE", x = 58, z = 58, h = 9.0, width = 10.0 },
		},
		bunkers = {
			{ name = "NW", x = -24, z = -64, yaw = 0, h = 3.6 },
			{ name = "NE", x = 24, z = -64, yaw = 0, h = 3.6 },
			{ name = "W", x = -64, z = 0, yaw = 90, h = 3.6 },
			{ name = "E", x = 64, z = 0, yaw = 90, h = 3.2 },
		},
	},
}

for _, layout in ipairs(ARENA_SPECS) do
	local arena = buildArenaVariant(layout)
	ModelOutput.write(OUT_DIR, `{layout.name}.rbxmx`, arena)
end
