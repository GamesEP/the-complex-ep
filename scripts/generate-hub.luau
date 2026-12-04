--!strict
--[[
	Generates the tracked 3D Medieval Gothic Hub model `assets/models/ComplexHub.rbxmx` using Lune
	(`@lune/roblox`).

	Run whenever the Hub geometry changes:
		lune run scripts/generate-hub.luau

	Visual theme: Pure Medieval Gothic Cathedral Staging Sanctum ("El Complejo — Vestíbulo del
	Santuario"), sharing the exact stone, oak, iron, brass, candle, and fire language of the 5
	Medieval Gothic combat arenas (`scripts/generate-arena.luau`) with zero cyberpunk neons:
	  - 80x80 carved dark slate floor slab with top face at y = 0 (`PrimaryPart = Floor`,
	    `WorldPivot = origin`).
	  - Central octagonal carved-stone Knight's Sanctuary Dais + woven crimson nave carpet runner
	    leading north to the Grand Oak & Iron Cathedral Gate (`SectorElevator`).
	  - Tall North (-Z) and West (-X) stone masonry walls (`H = 24`) with crenelated battlements,
	    carved stone buttresses with flaming iron wall torches, pointed leaded stained-glass
	    lancets, West circular Rose-Window Apse, hanging crimson heraldic banners, carved stone
	    candle altars, medieval oak weapon racks, iron-banded chests, and 4 flaming braziers.
	  - South (+Z) and East (+X) low cutaway stone castle parapets with wrought-iron spear finials
	    plus full-height invisible containment barriers so `IsoCamera` stays unobstructed.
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
local ROOM = 80
local HALF = ROOM / 2 -- 40
local WALL_T = 3.2
local BACK_WALL_H = 24
local FRONT_CURB_H = 2.6
local NO_CLIMB_H = 40

-- Shared Pure Medieval Gothic palette (matches `scripts/generate-arena.luau`).
local C_STONE_FLOOR = Color3.fromRGB(46, 43, 44)
local C_STONE_DARK = Color3.fromRGB(34, 31, 34)
local C_STONE_WALL = Color3.fromRGB(56, 52, 54)
local C_STONE_CARVED = Color3.fromRGB(74, 68, 66)
local C_STONE_TRIM = Color3.fromRGB(92, 84, 78)
local C_WOOD_DARK = Color3.fromRGB(58, 38, 26)
local C_WOOD_OAK = Color3.fromRGB(82, 56, 36)
local C_IRON = Color3.fromRGB(36, 35, 38)
local C_IRON_MID = Color3.fromRGB(56, 54, 58)
local C_STEEL = Color3.fromRGB(168, 170, 178)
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

local function addLight(parent: any, color: any, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

local function addFireParticles(parent: any, rate: number, scale: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "GothicFire"
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 128)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(245, 114, 34)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(112, 24, 18)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.76 * scale),
		NumberSequenceKeypoint.new(0.42, 1.16 * scale),
		NumberSequenceKeypoint.new(1, 0.1 * scale),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(0.62, 0.52),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.55, 1.15)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(2.5 * scale, 5.2 * scale)
	emitter.SpreadAngle = Vector2.new(16, 16)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.LightEmission = 0.85
	emitter.Parent = parent
end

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

local function addWallTorch(name: string, cf: any, parent: any)
	part({
		name = `{name}_Plate`,
		size = Vector3.new(0.85, 2.3, 0.32),
		cframe = cf * CFrame.new(0, -0.35, 0.15),
		color = C_IRON,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Bracket`,
		size = Vector3.new(0.3, 0.3, 1.3),
		cframe = cf * CFrame.new(0, -0.4, 0.7),
		color = C_IRON,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	local shaftCf = cf * CFrame.new(0, 0.25, 1.2) * CFrame.Angles(math.rad(16), 0, 0)
	part({
		name = `{name}_Shaft`,
		size = Vector3.new(0.34, 2.4, 0.34),
		cframe = shaftCf,
		color = C_WOOD_DARK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Cage`,
		size = Vector3.new(0.84, 0.72, 0.84),
		cframe = shaftCf * CFrame.new(0, 1.25, 0),
		color = C_IRON_MID,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = parent,
	})
	local flame = part({
		name = `{name}_Flame`,
		size = Vector3.new(0.62, 0.78, 0.62),
		cframe = shaftCf * CFrame.new(0, 1.72, 0),
		color = C_FIRE,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		canCollide = false,
		parent = parent,
	})
	addLight(flame, C_FIRE, 34, 1.15)
	addFireParticles(flame, 10, 0.52)
end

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
			addLight(tip, C_FIRE, 24, 0.9)
		end
	end
end

local function addStainedGlassWindow(name: string, cf: any, width: number, height: number, glassColor: any, parent: any)
	part({
		name = `{name}_Recess`,
		size = Vector3.new(width + 1.8, height + 1.8, 0.8),
		cframe = cf * CFrame.new(0, 0, -0.3),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Sill`,
		size = Vector3.new(width + 2.4, 0.85, 1.6),
		cframe = cf * CFrame.new(0, -height * 0.54, 0.5),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = parent,
	})
	local pane = part({
		name = `{name}_Glass`,
		size = Vector3.new(width, height, 0.3),
		cframe = cf * CFrame.new(0, 0, 0.1),
		color = glassColor,
		material = Enum.Material.Neon,
		transparency = 0.42,
		canCollide = false,
		parent = parent,
	})
	addLight(pane, glassColor, 30, 0.58)
	part({
		name = `{name}_Apex`,
		size = Vector3.new(width * 0.7, width * 0.7, 0.35),
		cframe = cf * CFrame.new(0, height * 0.5, 0.12) * CFrame.Angles(0, 0, math.rad(45)),
		color = glassColor,
		material = Enum.Material.Neon,
		transparency = 0.40,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_LeadPane`,
		size = Vector3.new(width + 0.1, height + 0.1, 0.16),
		cframe = cf * CFrame.new(0, 0, 0.3),
		color = C_GLASS_LEAD,
		material = Enum.Material.Glass,
		transparency = 0.58,
		canCollide = false,
		parent = parent,
	})
	for _, ox in ipairs({ -width * 0.52, -width * 0.18, width * 0.18, width * 0.52 }) do
		part({
			name = `{name}_Mullion_{ox}`,
			size = Vector3.new(if math.abs(ox) > width * 0.4 then 0.72 else 0.32, height + 2.2, 1.0),
			cframe = cf * CFrame.new(ox, 0.3, 0.44),
			color = if math.abs(ox) > width * 0.4 then C_STONE_CARVED else C_IRON,
			material = if math.abs(ox) > width * 0.4 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = parent,
		})
	end
	for _, oy in ipairs({ -height * 0.25, 0.05, height * 0.32 }) do
		part({
			name = `{name}_Transom_{oy}`,
			size = Vector3.new(width + 1.2, 0.38, 0.95),
			cframe = cf * CFrame.new(0, oy, 0.44),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = parent,
		})
	end
	for _, side in ipairs({ -1, 1 }) do
		part({
			name = `{name}_ArchCrown_{side}`,
			size = Vector3.new(width * 0.82, 0.95, 1.4),
			cframe = cf
				* CFrame.new(side * width * 0.28, height * 0.56, 0.55)
				* CFrame.Angles(0, 0, math.rad(-side * 42)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = parent,
		})
	end
end

local function addGothicBanner(name: string, cf: any, parent: any)
	part({
		name = `{name}_Rod`,
		size = Vector3.new(4.0, 0.34, 0.34),
		cframe = cf * CFrame.new(0, 4.3, 0.32),
		color = C_WOOD_OAK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = parent,
	})
	for _, sx in ipairs({ -2.05, 2.05 }) do
		part({
			name = `{name}_Finial_{sx}`,
			size = Vector3.new(0.48, 0.48, 0.48),
			cframe = cf * CFrame.new(sx, 4.3, 0.32),
			color = C_BRASS,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			canCollide = false,
			parent = parent,
		})
	end
	part({
		name = `{name}_Cloth`,
		size = Vector3.new(3.0, 8.0, 0.16),
		cframe = cf * CFrame.new(0, 0.1, 0.28),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_Tip`,
		size = Vector3.new(2.1, 2.1, 0.16),
		cframe = cf * CFrame.new(0, -3.9, 0.28) * CFrame.Angles(0, 0, math.rad(45)),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_CrossV`,
		size = Vector3.new(0.4, 5.4, 0.2),
		cframe = cf * CFrame.new(0, 0.35, 0.31),
		color = C_BRASS,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_CrossH`,
		size = Vector3.new(1.85, 0.4, 0.2),
		cframe = cf * CFrame.new(0, 1.45, 0.31),
		color = C_BRASS,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
end

-- Medieval weathered oak weapon rack holding forged steel broadswords & a heraldic shield.
local function addWeaponRack(name: string, x: number, z: number, yawDeg: number, parent: any)
	local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	addNoClimbHull(`{name}_Hull`, 6.2, 2.6, cf, parent)
	-- Base oak sill & vertical posts.
	part({
		name = `{name}_Base`,
		size = Vector3.new(5.8, 0.55, 2.0),
		cframe = cf * CFrame.new(0, 0.28, 0),
		color = C_WOOD_DARK,
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		castShadow = true,
		parent = parent,
	})
	for _, ox in ipairs({ -2.5, 2.5 }) do
		part({
			name = `{name}_Post_{ox}`,
			size = Vector3.new(0.45, 5.4, 0.55),
			cframe = cf * CFrame.new(ox, 2.9, -0.35),
			color = C_WOOD_OAK,
			material = Enum.Material.Wood,
			canCollide = false,
			castShadow = true,
			parent = parent,
		})
	end
	for _, oy in ipairs({ 1.8, 4.4 }) do
		part({
			name = `{name}_Rail_{oy}`,
			size = Vector3.new(5.4, 0.38, 0.42),
			cframe = cf * CFrame.new(0, oy, -0.3),
			color = C_WOOD_OAK,
			material = Enum.Material.Wood,
			canCollide = false,
			parent = parent,
		})
	end
	-- Three resting medieval steel broadswords.
	for i, sx in ipairs({ -1.5, 0, 1.5 }) do
		part({
			name = `{name}_Blade_{i}`,
			size = Vector3.new(0.26, 3.6, 0.12),
			cframe = cf * CFrame.new(sx, 2.4, 0.1) * CFrame.Angles(math.rad(-8), 0, 0),
			color = C_STEEL,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = parent,
		})
		part({
			name = `{name}_Guard_{i}`,
			size = Vector3.new(0.95, 0.16, 0.22),
			cframe = cf * CFrame.new(sx, 4.15, -0.14),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = parent,
		})
		part({
			name = `{name}_Grip_{i}`,
			size = Vector3.new(0.18, 0.85, 0.18),
			cframe = cf * CFrame.new(sx, 4.6, -0.2),
			color = C_CRIMSON_DARK,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = parent,
		})
	end
	-- Mounted heraldic shield leaning against the rack end.
	part({
		name = `{name}_Shield`,
		size = Vector3.new(1.8, 2.4, 0.28),
		cframe = cf * CFrame.new(2.75, 1.75, 0.45) * CFrame.Angles(math.rad(-14), math.rad(-25), 0),
		color = C_IRON_MID,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = parent,
	})
	part({
		name = `{name}_ShieldBoss`,
		size = Vector3.new(0.65, 0.65, 0.35),
		cframe = cf * CFrame.new(2.75, 1.78, 0.55) * CFrame.Angles(math.rad(-14), math.rad(-25), 0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = parent,
	})
end

local function buildComplexHub(): any
	local model = Instance.new("Model")
	model.Name = "ComplexHub"

	-- Primary floor slab: top face sits flush at y = 0.
	local floor = part({
		name = "Floor",
		size = Vector3.new(ROOM, 4, ROOM),
		cframe = CFrame.new(0, -2, 0),
		color = C_STONE_FLOOR,
		material = Enum.Material.Slate,
		parent = model,
	})
	floor.PivotOffset = CFrame.new(0, 2, 0)

	--=========================================================================
	-- Cathedral Sanctum Floor Details (all flush, CanCollide = false, zero neon strips)
	--=========================================================================
	local floorDetail = folder("FloorDetail", model)

	-- Central Carved Stone Knight's Sanctuary Dais (centered around Z = 4, player spawns at Z = 18).
	part({
		name = "StagingDaisOuter",
		size = Vector3.new(28.4, 0.07, 28.4),
		cframe = CFrame.new(0, 0.018, 4),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		castShadow = false,
		parent = floorDetail,
	})
	part({
		name = "StagingDaisOctagon",
		size = Vector3.new(24.2, 0.08, 24.2),
		cframe = CFrame.new(0, 0.022, 4) * CFrame.Angles(0, math.rad(45), 0),
		color = C_STONE_WALL,
		material = Enum.Material.Slate,
		canCollide = false,
		castShadow = false,
		parent = floorDetail,
	})
	part({
		name = "StagingDaisInner",
		size = Vector3.new(18.5, 0.09, 18.5),
		cframe = CFrame.new(0, 0.026, 4),
		color = C_STONE_CARVED,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		castShadow = false,
		parent = floorDetail,
	})
	-- Inlaid Gothic crimson & iron heraldic cross-star at the heart of the staging circle.
	for _, rotDeg in ipairs({ 0, 45 }) do
		part({
			name = `DaisSigilA_{rotDeg}`,
			size = Vector3.new(12.5, 0.10, 1.35),
			cframe = CFrame.new(0, 0.032, 4) * CFrame.Angles(0, math.rad(rotDeg), 0),
			color = if rotDeg == 0 then C_CRIMSON_DARK else C_IRON_MID,
			material = if rotDeg == 0 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = floorDetail,
		})
		part({
			name = `DaisSigilB_{rotDeg}`,
			size = Vector3.new(1.35, 0.10, 12.5),
			cframe = CFrame.new(0, 0.032, 4) * CFrame.Angles(0, math.rad(rotDeg), 0),
			color = if rotDeg == 0 then C_CRIMSON_DARK else C_IRON_MID,
			material = if rotDeg == 0 then Enum.Material.Slate else Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = floorDetail,
		})
	end
	part({
		name = "DaisBrassCenterSeal",
		size = Vector3.new(4.2, 0.11, 4.2),
		cframe = CFrame.new(0, 0.036, 4) * CFrame.Angles(0, math.rad(45), 0),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = floorDetail,
	})
	-- The Lobby emblem (assets/lobby-emblem.png, drawn in VectorCraft by
	-- scripts/vectorcraft/build_lobby_emblem.py) lies on the dais above the sigils. The plate is
	-- invisible and its decal starts blank: ArenaDressing.dressHub sets the texture from the
	-- uploaded asset id, so until the PNG is uploaded the dais shows its carved sigils as before.
	local emblem = part({
		name = "LobbyEmblem",
		size = Vector3.new(22, 0.02, 22),
		-- Rotated 180 deg so the sword pommel/hilt points North (-Z) and tip points South (+Z),
		-- reading right-side up from the isometric camera.
		cframe = CFrame.new(0, 0.09, 4) * CFrame.Angles(0, math.rad(180), 0),
		color = C_STONE_CARVED,
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = floorDetail,
	})
	local emblemDecal = Instance.new("Decal")
	emblemDecal.Name = "Emblem"
	emblemDecal.Face = Enum.NormalId.Top
	emblemDecal.Parent = emblem
	-- Carved stone curbing & tarnished brass corner medallions framing the dais (no neon strips).
	for _, spec in ipairs({
		{ "DaisCurbN", Vector3.new(23, 0.10, 0.9), CFrame.new(0, 0.032, -9.8) },
		{ "DaisCurbS", Vector3.new(23, 0.10, 0.9), CFrame.new(0, 0.032, 17.8) },
		{ "DaisCurbW", Vector3.new(0.9, 0.10, 23), CFrame.new(-13.8, 0.032, 4) },
		{ "DaisCurbE", Vector3.new(0.9, 0.10, 23), CFrame.new(13.8, 0.032, 4) },
	}) do
		part({
			name = spec[1],
			size = spec[2],
			cframe = spec[3],
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			castShadow = false,
			parent = floorDetail,
		})
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part({
				name = `DaisBrassCorner_{sx}_{sz}`,
				size = Vector3.new(3.0, 0.11, 3.0),
				cframe = CFrame.new(sx * 13.0, 0.035, 4 + sz * 13.0) * CFrame.Angles(0, math.rad(45), 0),
				color = C_BRASS,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = floorDetail,
			})
		end
	end

	-- Woven crimson cathedral carpet & carved cobblestone nave runner leading north to the Gate.
	part({
		name = "NaveStoneAisle",
		size = Vector3.new(15.5, 0.055, 28),
		cframe = CFrame.new(0, 0.01, -23.5),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = floorDetail,
	})
	part({
		name = "NaveCrimsonCarpet",
		size = Vector3.new(7.8, 0.075, 26),
		cframe = CFrame.new(0, 0.02, -23.5),
		color = C_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = floorDetail,
	})
	for _, side in ipairs({ -4.2, 4.2 }) do
		part({
			name = `CarpetGoldTrim_{side}`,
			size = Vector3.new(0.42, 0.08, 26),
			cframe = CFrame.new(side, 0.022, -23.5),
			color = C_BRASS,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = floorDetail,
		})
	end
	-- Flagstone mortar joints dividing the floor into cathedral paving bays.
	for _, offset in ipairs({ -22, 22 }) do
		part({
			name = `FloorJointX_{offset}`,
			size = Vector3.new(ROOM - 6, 0.035, 0.65),
			cframe = CFrame.new(0, 0.005, offset),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = floorDetail,
		})
		part({
			name = `FloorJointZ_{offset}`,
			size = Vector3.new(0.65, 0.035, ROOM - 6),
			cframe = CFrame.new(offset, 0.005, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = floorDetail,
		})
	end

	--=========================================================================
	-- Cathedral Stone Perimeter Walls & Cutaway Castle Parapets
	--=========================================================================
	local walls = folder("Walls", model)
	part({
		name = "WallNorth",
		size = Vector3.new(ROOM + 2 * WALL_T, BACK_WALL_H, WALL_T),
		cframe = CFrame.new(0, BACK_WALL_H / 2, -(HALF + WALL_T / 2)),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = walls,
	})
	part({
		name = "WallWest",
		size = Vector3.new(WALL_T, BACK_WALL_H, ROOM + 2 * WALL_T),
		cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H / 2, 0),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = walls,
	})
	-- Carved stone cornice & crenelated castle battlements crowning North & West hero walls.
	part({
		name = "NorthCornice",
		size = Vector3.new(ROOM + 2 * WALL_T + 2.2, 2.0, WALL_T + 2.2),
		cframe = CFrame.new(0, BACK_WALL_H + 0.6, -(HALF + WALL_T / 2)),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		parent = walls,
	})
	part({
		name = "WestCornice",
		size = Vector3.new(WALL_T + 2.2, 2.0, ROOM + 2 * WALL_T + 2.2),
		cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 0.6, 0),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		parent = walls,
	})
	for pos = -34, 34, 10 do
		part({
			name = `NorthMerlon_{pos}`,
			size = Vector3.new(5.0, 2.6, 2.4),
			cframe = CFrame.new(pos, BACK_WALL_H + 2.8, -(HALF + WALL_T / 2)),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `NorthMerlonCap_{pos}`,
			size = Vector3.new(5.4, 0.5, 2.8),
			cframe = CFrame.new(pos, BACK_WALL_H + 4.25, -(HALF + WALL_T / 2)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `WestMerlon_{pos}`,
			size = Vector3.new(2.4, 2.6, 5.0),
			cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 2.8, pos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `WestMerlonCap_{pos}`,
			size = Vector3.new(2.8, 0.5, 5.4),
			cframe = CFrame.new(-(HALF + WALL_T / 2), BACK_WALL_H + 4.25, pos),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = walls,
		})
	end
	-- Stone wainscoting dado plinth & carved ledge molding along North & West walls.
	part({
		name = "NorthDadoL",
		size = Vector3.new(28, 3.8, 1.3),
		cframe = CFrame.new(-26, 1.9, -HALF + 0.55),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = walls,
	})
	part({
		name = "NorthDadoR",
		size = Vector3.new(28, 3.8, 1.3),
		cframe = CFrame.new(26, 1.9, -HALF + 0.55),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = walls,
	})
	part({
		name = "WestDado",
		size = Vector3.new(1.3, 3.8, ROOM - 4),
		cframe = CFrame.new(-HALF + 0.55, 1.9, 0),
		color = C_STONE_DARK,
		material = Enum.Material.Basalt,
		canCollide = false,
		parent = walls,
	})

	-- Buttress wall piers & flaming wrought-iron wall torches framing North & West hero walls.
	for i, pos in ipairs({ -32, -16, 16, 32 }) do
		part({
			name = `NorthButtress_{i}`,
			size = Vector3.new(3.2, BACK_WALL_H, 2.6),
			cframe = CFrame.new(pos, BACK_WALL_H / 2, -HALF + 0.8),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = walls,
		})
		addWallTorch(`NorthTorch_{i}`, CFrame.new(pos, 10.6, -HALF + 2.15), walls)
	end
	for i, pos in ipairs({ -28, 24 }) do
		part({
			name = `WestButtress_{i}`,
			size = Vector3.new(2.6, BACK_WALL_H, 3.2),
			cframe = CFrame.new(-HALF + 0.8, BACK_WALL_H / 2, pos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = walls,
		})
		addWallTorch(`WestTorch_{i}`, CFrame.new(-HALF + 2.15, 10.6, pos) * CFrame.Angles(0, math.rad(90), 0), walls)
	end

	-- Low cutaway castle stone parapets + stone piers & wrought-iron finials on South & East (zero neon).
	part({
		name = "CurbSouth",
		size = Vector3.new(ROOM + 2 * WALL_T, FRONT_CURB_H, WALL_T),
		cframe = CFrame.new(0, FRONT_CURB_H / 2, HALF + WALL_T / 2),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = walls,
	})
	part({
		name = "CurbSouthCoping",
		size = Vector3.new(ROOM + 2 * WALL_T + 0.5, 0.42, WALL_T + 0.5),
		cframe = CFrame.new(0, FRONT_CURB_H + 0.21, HALF + WALL_T / 2),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = walls,
	})
	part({
		name = "CurbEast",
		size = Vector3.new(WALL_T, FRONT_CURB_H, ROOM + 2 * WALL_T),
		cframe = CFrame.new(HALF + WALL_T / 2, FRONT_CURB_H / 2, 0),
		color = C_STONE_WALL,
		material = Enum.Material.Cobblestone,
		parent = walls,
	})
	part({
		name = "CurbEastCoping",
		size = Vector3.new(WALL_T + 0.5, 0.42, ROOM + 2 * WALL_T + 0.5),
		cframe = CFrame.new(HALF + WALL_T / 2, FRONT_CURB_H + 0.21, 0),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = walls,
	})
	for _, offset in ipairs({ -28, -14, 0, 14, 28 }) do
		part({
			name = `SouthPost_{offset}`,
			size = Vector3.new(1.9, FRONT_CURB_H + 1.2, 1.9),
			cframe = CFrame.new(offset, (FRONT_CURB_H + 1.2) / 2, HALF + 1.3),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `SouthPostFinial_{offset}`,
			size = Vector3.new(0.7, 1.05, 0.7),
			cframe = CFrame.new(offset, FRONT_CURB_H + 1.75, HALF + 1.3) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `EastPost_{offset}`,
			size = Vector3.new(1.9, FRONT_CURB_H + 1.2, 1.9),
			cframe = CFrame.new(HALF + 1.3, (FRONT_CURB_H + 1.2) / 2, offset),
			color = C_STONE_CARVED,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = walls,
		})
		part({
			name = `EastPostFinial_{offset}`,
			size = Vector3.new(0.7, 1.05, 0.7),
			cframe = CFrame.new(HALF + 1.3, FRONT_CURB_H + 1.75, offset) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = walls,
		})
	end

	-- Invisible full-height containment barriers + ceiling.
	addNoClimbHull("BarrierNorth", ROOM + 2 * WALL_T, WALL_T, CFrame.new(0, 0, -(HALF + WALL_T / 2)), walls)
	addNoClimbHull("BarrierWest", WALL_T, ROOM + 2 * WALL_T, CFrame.new(-(HALF + WALL_T / 2), 0, 0), walls)
	addNoClimbHull("BarrierSouth", ROOM + 2 * WALL_T, WALL_T, CFrame.new(0, 0, HALF + WALL_T / 2), walls)
	addNoClimbHull("BarrierEast", WALL_T, ROOM + 2 * WALL_T, CFrame.new(HALF + WALL_T / 2, 0, 0), walls)
	part({
		name = "CeilingBound",
		size = Vector3.new(ROOM + 8, 4, ROOM + 8),
		cframe = CFrame.new(0, NO_CLIMB_H + 2, 0),
		color = C_STONE_WALL,
		transparency = 1,
		canCollide = true,
		castShadow = false,
		parent = walls,
	})

	--=========================================================================
	-- North Hero Landmark: Grand Oak & Iron Gothic Cathedral Gate (`SectorElevator`)
	--=========================================================================
	local elevator = folder("SectorElevator", model)
	local bayZ = -(HALF - 1.4)
	part({
		name = "FrameTop",
		size = Vector3.new(25.4, 3.4, 4.6),
		cframe = CFrame.new(0, 16.8, bayZ),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		parent = elevator,
	})
	for _, side in ipairs({ -1, 1 }) do
		part({
			name = if side < 0 then "FrameLeft" else "FrameRight",
			size = Vector3.new(4.2, 19.5, 4.6),
			cframe = CFrame.new(side * 11.0, 9.75, bayZ),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			parent = elevator,
		})
		part({
			name = `GateCapital_{side}`,
			size = Vector3.new(4.8, 1.4, 5.2),
			cframe = CFrame.new(side * 11.0, 19.8, bayZ),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = elevator,
		})
		part({
			name = `GateSpire_{side}`,
			size = Vector3.new(2.4, 6.8, 2.4),
			cframe = CFrame.new(side * 11.0, 23.8, bayZ) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = elevator,
		})
		part({
			name = `GateArchGable_{side}`,
			size = Vector3.new(14.0, 2.2, 4.2),
			cframe = CFrame.new(side * 5.2, 20.4, bayZ) * CFrame.Angles(0, 0, math.rad(-side * 34)),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = elevator,
		})
		-- Weathered dark-oak cathedral double doors with forged iron hinge straps.
		part({
			name = if side < 0 then "DoorLeft" else "DoorRight",
			size = Vector3.new(8.8, 15.0, 1.6),
			cframe = CFrame.new(side * 4.5, 7.5, bayZ - 0.5),
			color = C_WOOD_DARK,
			material = Enum.Material.WoodPlanks,
			parent = elevator,
		})
		for _, hy in ipairs({ 3.8, 7.5, 11.2 }) do
			part({
				name = `DoorHingeStrap_{side}_{hy}`,
				size = Vector3.new(7.4, 0.42, 0.24),
				cframe = CFrame.new(side * 4.5, hy, bayZ + 0.35),
				color = C_IRON,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				parent = elevator,
			})
		end
		part({
			name = `DoorRing_{side}`,
			size = Vector3.new(0.85, 0.85, 0.25),
			cframe = CFrame.new(side * 1.4, 6.8, bayZ + 0.42),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = elevator,
		})
	end
	-- Raised wrought-iron portcullis teeth & brass gable cross above the cathedral doors.
	for ix = -7, 7, 2 do
		part({
			name = `PortcullisSpike_{ix}`,
			size = Vector3.new(0.38, 2.2, 0.38),
			cframe = CFrame.new(ix, 14.6, bayZ + 1.4),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = elevator,
		})
	end
	part({
		name = "GateApexCrossV",
		size = Vector3.new(0.75, 3.8, 0.75),
		cframe = CFrame.new(0, 25.0, bayZ),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = elevator,
	})
	part({
		name = "GateApexCrossH",
		size = Vector3.new(2.4, 0.65, 0.65),
		cframe = CFrame.new(0, 25.7, bayZ),
		color = C_BRASS,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = elevator,
	})
	-- Carved stone heraldic keystone crest housing the sanctum seal (`ElevatorStatusBar`).
	part({
		name = "GateKeystoneCrest",
		size = Vector3.new(5.8, 2.8, 0.95),
		cframe = CFrame.new(0, 16.9, bayZ + 2.2),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = elevator,
	})
	local statusBar = part({
		name = "ElevatorStatusBar",
		size = Vector3.new(3.8, 1.45, 0.42),
		cframe = CFrame.new(0, 16.9, bayZ + 2.58),
		color = C_STAINED,
		material = Enum.Material.Neon,
		transparency = 0.28,
		canCollide = false,
		parent = elevator,
	})
	addLight(statusBar, C_STAINED, 38, 0.95)

	-- Twin Stained-Glass Gothic Lancet Windows & Crimson Tapestry Banners flanking the North Gate.
	addStainedGlassWindow("NorthWindowL", CFrame.new(-24.5, 13.5, -HALF + 0.5), 6.2, 11.0, C_STAINED, walls)
	addStainedGlassWindow("NorthWindowR", CFrame.new(24.5, 13.5, -HALF + 0.5), 6.2, 11.0, C_STAINED, walls)
	addGothicBanner("NorthBannerL", CFrame.new(-17.2, 16.5, -HALF + 1.0), walls)
	addGothicBanner("NorthBannerR", CFrame.new(17.2, 16.5, -HALF + 1.0), walls)

	--=========================================================================
	-- West Hero Landmark: Circular Rose-Window Apse, Candle Altars, Weapon Racks & Braziers
	--=========================================================================
	local props = folder("HubProps", model)
	local westX = -(HALF - 1.2)
	part({
		name = "ApseAltarStep",
		size = Vector3.new(4.8, 1.1, 26),
		cframe = CFrame.new(westX + 1.0, 0.55, -2),
		color = C_STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = props,
	})
	part({
		name = "ApseSill",
		size = Vector3.new(3.4, 2.0, 26),
		cframe = CFrame.new(westX, 6.2, -2),
		color = C_STONE_CARVED,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = props,
	})
	part({
		name = "ApseLintel",
		size = Vector3.new(3.6, 2.0, 27),
		cframe = CFrame.new(westX, 18.8, -2),
		color = C_STONE_TRIM,
		material = Enum.Material.Slate,
		canCollide = false,
		parent = props,
	})
	for _, zPos in ipairs({ -14.2, -6.4, 2.4, 10.2 }) do
		part({
			name = `ApseColumn_{zPos}`,
			size = Vector3.new(2.8, 12.6, 1.7),
			cframe = CFrame.new(westX, 12.5, zPos),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			parent = props,
		})
	end
	local roseCore = part({
		name = "WestRoseCore",
		size = Vector3.new(0.42, 10.2, 10.2),
		cframe = CFrame.new(westX - 0.3, 12.5, -2),
		color = C_FIRE,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		transparency = 0.42,
		canCollide = false,
		parent = props,
	})
	addLight(roseCore, C_FIRE, 38, 0.95)
	for _, zSide in ipairs({ -10.2, 6.2 }) do
		part({
			name = `WestApseLancet_{zSide}`,
			size = Vector3.new(0.38, 10.0, 5.4),
			cframe = CFrame.new(westX - 0.35, 12.5, zSide),
			color = C_STAINED,
			material = Enum.Material.Neon,
			transparency = 0.44,
			canCollide = false,
			parent = props,
		})
	end
	for _, rotDeg in ipairs({ 0, 30, 60, 90, 120, 150 }) do
		part({
			name = `WestRoseSpoke_{rotDeg}`,
			size = Vector3.new(0.65, 10.8, 0.42),
			cframe = CFrame.new(westX + 0.15, 12.5, -2) * CFrame.Angles(math.rad(rotDeg), 0, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = props,
		})
	end
	part({
		name = "WestRoseHubBoss",
		size = Vector3.new(0.85, 2.4, 2.4),
		cframe = CFrame.new(westX + 0.22, 12.5, -2),
		color = C_BRASS,
		material = Enum.Material.Metal,
		shape = Enum.PartType.Cylinder,
		canCollide = false,
		parent = props,
	})
	part({
		name = "ObsGlass",
		size = Vector3.new(0.28, 11.4, 24.4),
		cframe = CFrame.new(westX + 0.55, 12.5, -2),
		color = C_GLASS_LEAD,
		material = Enum.Material.Glass,
		transparency = 0.62,
		canCollide = false,
		parent = props,
	})
	addGothicBanner("WestBannerN", CFrame.new(-HALF + 1.0, 16.5, -23) * CFrame.Angles(0, math.rad(90), 0), props)
	addGothicBanner("WestBannerS", CFrame.new(-HALF + 1.0, 16.5, 21) * CFrame.Angles(0, math.rad(90), 0), props)

	-- Two Carved Stone & Crimson Velvet Candle Altars along the West wall (replaces neon tablets).
	for idx, zPos in ipairs({ -18, 14 }) do
		local cf = CFrame.new(-(HALF - 3.6), 0, zPos)
		part({
			name = `CandleAltarBase_{idx}`,
			size = Vector3.new(3.8, 3.8, 7.2),
			cframe = cf * CFrame.new(0, 1.9, 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = props,
		})
		part({
			name = `CandleAltarSlab_{idx}`,
			size = Vector3.new(4.3, 0.52, 7.8),
			cframe = cf * CFrame.new(0, 4.05, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = props,
		})
		part({
			name = `CandleAltarCloth_{idx}`,
			size = Vector3.new(4.45, 3.1, 3.0),
			cframe = cf * CFrame.new(0.05, 2.75, 0),
			color = C_CRIMSON,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = props,
		})
		part({
			name = `CandleAltarStele_{idx}`,
			size = Vector3.new(0.65, 3.2, 4.2),
			cframe = cf * CFrame.new(-1.25, 5.8, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = props,
		})
		part({
			name = `CandleAltarCrossV_{idx}`,
			size = Vector3.new(0.24, 2.2, 0.42),
			cframe = cf * CFrame.new(-0.88, 5.9, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = props,
		})
		part({
			name = `CandleAltarCrossH_{idx}`,
			size = Vector3.new(0.24, 0.4, 1.45),
			cframe = cf * CFrame.new(-0.88, 6.35, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = props,
		})
		addCandleCluster(`HubAltarCandlesN_{idx}`, cf * CFrame.new(0.35, 4.32, -2.2), props, true)
		addCandleCluster(`HubAltarCandlesS_{idx}`, cf * CFrame.new(0.35, 4.32, 2.2), props, false)
		addNoClimbHull(`ConsoleHull_{idx}`, 4.6, 8.2, cf, props)
	end

	-- Medieval Oak Weapon Racks & Supply Chests along the North alcoves (authentic Knight staging hall).
	addWeaponRack("NorthWeaponRackW", -25.5, -36.8, 0, props)
	addWeaponRack("NorthWeaponRackE", 25.5, -36.8, 0, props)

	-- Iron-banded oak chest tucked neatly by the NE wall.
	local chestCf = CFrame.new(33.5, 0, -25.0) * CFrame.Angles(0, math.rad(-90), 0)
	part({
		name = "HubOakChestBody",
		size = Vector3.new(4.8, 2.8, 3.2),
		cframe = chestCf * CFrame.new(0, 1.4, 0),
		color = C_WOOD_OAK,
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		castShadow = true,
		parent = props,
	})
	part({
		name = "HubOakChestLid",
		size = Vector3.new(5.0, 0.5, 3.4),
		cframe = chestCf * CFrame.new(0, 2.95, 0),
		color = C_WOOD_DARK,
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		parent = props,
	})
	part({
		name = "HubOakChestBand",
		size = Vector3.new(5.1, 0.3, 3.45),
		cframe = chestCf * CFrame.new(0, 2.2, 0),
		color = C_IRON,
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = props,
	})
	addNoClimbHull("HubOakChestHull", 5.2, 3.6, chestCf, props)

	-- Four Flaming Forged-Iron Standing Braziers framing the North Gate & Staging Sanctum.
	local function addBrazier(name: string, x: number, z: number)
		local cf = CFrame.new(x, 0, z)
		part({
			name = `{name}_Base`,
			size = Vector3.new(3.4, 1.1, 3.4),
			cframe = cf * CFrame.new(0, 0.55, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_STONE_DARK,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = props,
		})
		addNoClimbHull(`{name}_Hull`, 3.8, 3.8, cf, props)
		part({
			name = `{name}_Stem`,
			size = Vector3.new(1.55, 3.1, 1.55),
			cframe = cf * CFrame.new(0, 2.55, 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = true,
			parent = props,
		})
		part({
			name = `{name}_Bowl`,
			size = Vector3.new(3.3, 1.0, 3.3),
			cframe = cf * CFrame.new(0, 4.4, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON_MID,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = true,
			parent = props,
		})
		part({
			name = `{name}_Rim`,
			size = Vector3.new(3.6, 0.26, 3.6),
			cframe = cf * CFrame.new(0, 4.95, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = props,
		})
		local coals = part({
			name = `{name}_FireCore`,
			size = Vector3.new(2.2, 0.68, 2.2),
			cframe = cf * CFrame.new(0, 5.1, 0),
			color = C_FIRE,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			canCollide = false,
			parent = props,
		})
		addLight(coals, C_FIRE, 36, 1.35)
		addFireParticles(coals, 14, 0.9)
	end

	addBrazier("BrazierGateW", -16.5, -34.5)
	addBrazier("BrazierGateE", 16.5, -34.5)
	addBrazier("BrazierSanctumSW", -24, 24)
	addBrazier("BrazierSanctumNE", 24, -18)

	-- Three Towering Medieval Stone Belfry Corner Columns (NW, NE, SW; open arches + bronze bell, no neon cubes).
	local cornerPositions = {
		{ -HALF + 4.2, -HALF + 4.2 },
		{ HALF - 4.2, -HALF + 4.2 },
		{ -HALF + 4.2, HALF - 4.2 },
	}
	for idx, cp in ipairs(cornerPositions) do
		local x, z = cp[1], cp[2]
		local cf = CFrame.new(x, 0, z)
		part({
			name = `Column_{idx}`,
			size = Vector3.new(5.4, BACK_WALL_H + 1.5, 5.4),
			cframe = cf * CFrame.new(0, (BACK_WALL_H + 1.5) / 2, 0),
			color = C_STONE_CARVED,
			material = Enum.Material.Cobblestone,
			canCollide = false,
			castShadow = true,
			parent = props,
		})
		part({
			name = `ColumnPlinth_{idx}`,
			size = Vector3.new(6.4, 2.2, 6.4),
			cframe = cf * CFrame.new(0, 1.1, 0),
			color = C_STONE_DARK,
			material = Enum.Material.Basalt,
			canCollide = false,
			parent = props,
		})
		part({
			name = `ColumnCorbel_{idx}`,
			size = Vector3.new(6.6, 1.3, 6.6),
			cframe = cf * CFrame.new(0, BACK_WALL_H + 1.9, 0),
			color = C_STONE_TRIM,
			material = Enum.Material.Slate,
			canCollide = false,
			parent = props,
		})
		for _, sx in ipairs({ -2.0, 2.0 }) do
			for _, sz in ipairs({ -2.0, 2.0 }) do
				part({
					name = `ColumnArchPost_{idx}_{sx}_{sz}`,
					size = Vector3.new(1.0, 3.6, 1.0),
					cframe = cf * CFrame.new(sx, BACK_WALL_H + 4.3, sz),
					color = C_STONE_CARVED,
					material = Enum.Material.Slate,
					canCollide = false,
					parent = props,
				})
			end
		end
		part({
			name = `ColumnBell_{idx}`,
			size = Vector3.new(1.9, 2.2, 1.9),
			cframe = cf * CFrame.new(0, BACK_WALL_H + 4.3, 0),
			color = C_BRASS,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = props,
		})
		part({
			name = `ColumnSpire_{idx}`,
			size = Vector3.new(3.2, 7.6, 3.2),
			cframe = cf * CFrame.new(0, BACK_WALL_H + 9.4, 0) * CFrame.Angles(0, math.rad(45), 0),
			color = C_IRON,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			parent = props,
		})
		addNoClimbHull(`ColumnHull_{idx}`, 6.4, 6.4, cf, props)
	end

	-- High Gothic stone & dark-oak cloister beams along North & West walls.
	part({
		name = "HubCloisterBeamN",
		size = Vector3.new(ROOM - 8, 1.9, 2.3),
		cframe = CFrame.new(0, 21.8, -HALF + 3.8),
		color = C_STONE_CARVED,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = props,
	})
	part({
		name = "HubCloisterOakN",
		size = Vector3.new(ROOM - 10, 0.7, 2.5),
		cframe = CFrame.new(0, 20.6, -HALF + 3.8),
		color = C_WOOD_DARK,
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		parent = props,
	})
	part({
		name = "HubCloisterBeamW",
		size = Vector3.new(2.3, 1.9, ROOM - 8),
		cframe = CFrame.new(-HALF + 3.8, 21.8, 0),
		color = C_STONE_CARVED,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = props,
	})
	part({
		name = "HubCloisterOakW",
		size = Vector3.new(2.5, 0.7, ROOM - 10),
		cframe = CFrame.new(-HALF + 3.8, 20.6, 0),
		color = C_WOOD_DARK,
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		parent = props,
	})

	model.PrimaryPart = floor
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

local hubModel = buildComplexHub()
ModelOutput.write(OUT_DIR, "ComplexHub.rbxmx", hubModel)
