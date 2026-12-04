-- The combat room: tracked 180x180 Medieval Gothic cathedral arena `.rbxmx` models
-- (`assets/models/ComplexArena*.rbxmx`, mounted at `ReplicatedStorage.Models.ComplexArena*`)
-- cloned by WorldBuilder on boot and swapped per room.
--
-- Spawns are offsets from the arena's pivot, never hardcoded world coordinates (CLAUDE.md,
-- "Two kinds of world").
local Config = {}

Config.ARENA_MODEL = "ComplexArena"

-- The playable floor footprint in studs (must match ComplexArena*.rbxmx's Floor slab).
Config.ROOM_SIZE = Vector2.new(180, 180)
Config.ROOM_WALL_HEIGHT = 26
Config.ROOM_FLOOR_COLOR = Color3.fromRGB(46, 43, 44)
Config.ROOM_WALL_COLOR = Color3.fromRGB(56, 52, 54)
Config.ROOM_FLOOR_MATERIAL = Enum.Material.Slate

-- Offset from the arena's pivot where players arrive: on the centre dais, just South of the Runic
-- Obelisk that stands on its seal (`ArenaDressing`, Set 5). At z = 0 a player spawned inside it.
Config.SPAWN_OFFSET = CFrame.new(0, 4, 12)

-- Shared perimeter prop obstacles present on every 180x180 Gothic arena model (`scripts/generate-arena.luau`).
local PERIMETER_OBSTACLES = {
	-- 3 corner Gothic reliquary crypts (rotated 45 deg, 9.4 x 5.4)
	{ x = -81.5, z = -81.5, halfX = 5.2, halfZ = 5.2 },
	{ x = 81.5, z = -81.5, halfX = 5.2, halfZ = 5.2 },
	{ x = -81.5, z = 81.5, halfX = 5.2, halfZ = 5.2 },
	-- North & West carved stone coffer stacks
	{ x = -68, z = -84.8, halfX = 3.3, halfZ = 2.8 },
	{ x = -60.5, z = -85.4, halfX = 2.5, halfZ = 2.4 },
	{ x = 68, z = -84.8, halfX = 3.3, halfZ = 2.8 },
	{ x = 60.5, z = -85.4, halfX = 2.5, halfZ = 2.4 },
	{ x = -84.8, z = -64, halfX = 2.8, halfZ = 3.2 },
	{ x = -84.8, z = 64, halfX = 2.8, halfZ = 3.2 },
	-- 8 flaming wrought-iron braziers flanking the Gate, Rose Apse, and cloister walls
	-- (`BrazierNaveNW`/`NE` at ±48, -84.8 are replaced by the NW Crypt & NE Reliquary Alcoves)
	{ x = -17.5, z = -84.2, radius = 2.2 },
	{ x = 17.5, z = -84.2, radius = 2.2 },
	{ x = -84.2, z = -22.5, radius = 2.2 },
	{ x = -84.2, z = 22.5, radius = 2.2 },
	{ x = -84.8, z = -48, radius = 2.2 },
	{ x = -84.8, z = 48, radius = 2.2 },
	-- NW Fenced Sarcophagus Crypt & NE Reliquary Chests (`ArenaDressing.luau`)
	{ x = -46.0, z = -82.2, halfX = 14.0, halfZ = 8.0 },
	{ x = 44.8, z = -83.0, halfX = 5.8, halfZ = 2.2 },
	-- Illuminated Gothic rune altars lining North & West alcoves
	{ x = -33, z = -86.2, halfX = 3.0, halfZ = 1.6 },
	{ x = 33, z = -86.2, halfX = 3.0, halfZ = 1.6 },
	{ x = -86.2, z = -35, halfX = 1.6, halfZ = 3.0 },
	{ x = -86.2, z = 35, halfX = 1.6, halfZ = 3.0 },
	-- Low foreground carved stone tombs along South & East cutaway curbs
	{ x = -34, z = 85.4, halfX = 3.0, halfZ = 2.1 },
	{ x = 34, z = 85.4, halfX = 3.0, halfZ = 2.1 },
	{ x = 85.4, z = -34, halfX = 2.1, halfZ = 3.0 },
	{ x = 85.4, z = 34, halfX = 2.1, halfZ = 3.0 },
	-- South & East wrought-iron Gothic finial bollards
	{ x = -62, z = 88.0, radius = 1.1 },
	{ x = -16, z = 88.0, radius = 1.1 },
	{ x = 16, z = 88.0, radius = 1.1 },
	{ x = 62, z = 88.0, radius = 1.1 },
	{ x = 88.0, z = -62, radius = 1.1 },
	{ x = 88.0, z = -16, radius = 1.1 },
	{ x = 88.0, z = 16, radius = 1.1 },
	{ x = 88.0, z = 62, radius = 1.1 },
}

-- Set 5 landmarks & freestanding aisle arch piers placed on every layout by `ArenaDressing`:
-- move both together.
local LANDMARK_OBSTACLES = {
	{ x = 0, z = 0, halfX = 2.3, halfZ = 2.3 }, -- Runic Obelisk plinth
	{ x = -64, z = 54, halfX = 2.8, halfZ = 3.4 }, -- Ruined Confessional (lower-SW flank)
	{ x = -68, z = 16, halfX = 1.4, halfZ = 1.4 }, -- Mourner statue plinth
	-- Freestanding North-aisle `Gothic_Pointed_Arch` stone legs (center archway stays open)
	{ x = -5.4, z = -33.0, halfX = 1.6, halfZ = 1.8 },
	{ x = 5.4, z = -33.0, halfX = 1.6, halfZ = 1.8 },
	{ x = -5.4, z = -53.0, halfX = 1.6, halfZ = 1.8 },
	{ x = 5.4, z = -53.0, halfX = 1.6, halfZ = 1.8 },
}

local function mergeObstacles(interior: { any }): { any }
	local out = table.clone(interior)
	for _, list in ipairs({ PERIMETER_OBSTACLES, LANDMARK_OBSTACLES }) do
		for _, obs in ipairs(list) do
			table.insert(out, obs)
		end
	end
	return out
end

-- Exact obstacle tables for all 5 tracked 180x180 Gothic `.rbxmx` arena layouts, matching every
-- `addNoClimbHull` and `BunkerCollider` in `scripts/generate-arena.luau`.
Config.ARENA_LAYOUTS = {
	ComplexArena = mergeObstacles({
		{ x = -48, z = -48, halfX = 5.0, halfZ = 5.0 },
		{ x = 48, z = -48, halfX = 5.0, halfZ = 5.0 },
		{ x = -48, z = 48, halfX = 5.0, halfZ = 5.0 },
		{ x = 48, z = 48, halfX = 5.0, halfZ = 5.0 },
		{ x = -26, z = -60, halfX = 3.6, halfZ = 1.9 },
		{ x = 26, z = -60, halfX = 3.6, halfZ = 1.9 },
		{ x = -58, z = 0, halfX = 1.9, halfZ = 3.6 },
		{ x = 58, z = 0, halfX = 1.9, halfZ = 3.6 },
		{ x = 0, z = 56, halfX = 3.6, halfZ = 1.9 },
	}),
	ComplexArenaCross = mergeObstacles({
		{ x = -32, z = -32, halfX = 4.6, halfZ = 4.6 },
		{ x = 32, z = -32, halfX = 4.6, halfZ = 4.6 },
		{ x = -32, z = 32, halfX = 4.6, halfZ = 4.6 },
		{ x = 32, z = 32, halfX = 4.6, halfZ = 4.6 },
		{ x = 0, z = -58, halfX = 3.6, halfZ = 1.9 },
		{ x = 0, z = 58, halfX = 3.6, halfZ = 1.9 },
		{ x = -58, z = 0, halfX = 1.9, halfZ = 3.6 },
		{ x = 58, z = 0, halfX = 1.9, halfZ = 3.6 },
	}),
	ComplexArenaReactor = mergeObstacles({
		{ x = -40, z = 0, halfX = 6.0, halfZ = 6.0 },
		{ x = 40, z = 0, halfX = 6.0, halfZ = 6.0 },
		{ x = -34, z = -48, halfX = 3.6, halfZ = 1.9 },
		{ x = 34, z = -48, halfX = 3.6, halfZ = 1.9 },
		{ x = -34, z = 48, halfX = 3.6, halfZ = 1.9 },
		{ x = 34, z = 48, halfX = 3.6, halfZ = 1.9 },
		{ x = 0, z = -34, halfX = 3.6, halfZ = 1.9 },
		{ x = 0, z = 34, halfX = 3.6, halfZ = 1.9 },
	}),
	ComplexArenaCorridor = mergeObstacles({
		{ x = -42, z = -46, halfX = 4.4, halfZ = 4.4 },
		{ x = -42, z = 0, halfX = 4.4, halfZ = 4.4 },
		{ x = -42, z = 46, halfX = 4.4, halfZ = 4.4 },
		{ x = 42, z = -46, halfX = 4.4, halfZ = 4.4 },
		{ x = 42, z = 0, halfX = 4.4, halfZ = 4.4 },
		{ x = 42, z = 46, halfX = 4.4, halfZ = 4.4 },
		{ x = 0, z = -44, halfX = 3.6, halfZ = 1.9 },
		{ x = 0, z = 44, halfX = 3.6, halfZ = 1.9 },
		{ x = -20, z = -20, halfX = 1.9, halfZ = 3.6 },
		{ x = 20, z = 20, halfX = 1.9, halfZ = 3.6 },
	}),
	ComplexArenaVault = mergeObstacles({
		{ x = -58, z = -58, halfX = 5.0, halfZ = 5.0 },
		{ x = 58, z = -58, halfX = 5.0, halfZ = 5.0 },
		{ x = -58, z = 58, halfX = 5.0, halfZ = 5.0 },
		{ x = 58, z = 58, halfX = 5.0, halfZ = 5.0 },
		{ x = -24, z = -64, halfX = 3.6, halfZ = 1.9 },
		{ x = 24, z = -64, halfX = 3.6, halfZ = 1.9 },
		{ x = -64, z = 0, halfX = 1.9, halfZ = 3.6 },
		{ x = 64, z = 0, halfX = 1.9, halfZ = 3.6 },
	}),
}

-- Default arena obstacle table (kept for legacy callers; live combat resolves `ARENA_LAYOUTS[ArenaModel]`).
Config.ARENA_PILLARS = Config.ARENA_LAYOUTS.ComplexArena

function Config.getArenaObstacles(arenaName: any): { any }
	if type(arenaName) == "string" and Config.ARENA_LAYOUTS[arenaName] then
		return Config.ARENA_LAYOUTS[arenaName]
	end
	return Config.ARENA_PILLARS
end

-- Medieval Gothic cathedral torchlit dusk & atmospheric haze applied on server start so Studio
-- Play matches `default.project.json` even if Rojo patched Lighting late (CLAUDE.md).
Config.LIGHTING_AMBIENT = Color3.fromRGB(60, 54, 52)
Config.LIGHTING_OUTDOOR_AMBIENT = Color3.fromRGB(78, 70, 66)
Config.LIGHTING_BRIGHTNESS = 1.55
Config.LIGHTING_CLOCK_TIME = 16.8
Config.LIGHTING_SHADOW_SOFTNESS = 0.36
Config.LIGHTING_ENV_DIFFUSE = 0.78
Config.LIGHTING_ENV_SPECULAR = 0.72
Config.LIGHTING_COLOR_SHIFT_BOTTOM = Color3.fromRGB(32, 25, 24)

Config.ATMOSPHERE_DENSITY = 0.25
Config.ATMOSPHERE_OFFSET = 0.18
Config.ATMOSPHERE_GLARE = 0.12
Config.ATMOSPHERE_HAZE = 1.45
Config.ATMOSPHERE_COLOR = Color3.fromRGB(68, 60, 58)
Config.ATMOSPHERE_DECAY = Color3.fromRGB(28, 22, 22)

export type WaveTheme = {
	primary: Color3,
	secondary: Color3,
	ambient: Color3,
	outdoorAmbient: Color3,
	shiftTop: Color3,
	hazeColor: Color3?,
	hazeDecay: Color3?,
}

-- Per-wave / debug medieval cathedral color themes smoothly tweened across stained glass (`primary`),
-- torch/brazier/candle hearth (`secondary`), and atmospheric haze (`ArenaTheme.luau`).
Config.WAVE_THEME_TRANSITION_SECONDS = 1.05
Config.WAVE_THEMES = {
	-- Wave 1: Moonlit Nave (pale silver-slate glass & warm torch amber)
	[1] = {
		primary = Color3.fromRGB(178, 192, 212),
		secondary = Color3.fromRGB(246, 152, 56),
		ambient = Color3.fromRGB(60, 54, 52),
		outdoorAmbient = Color3.fromRGB(78, 70, 66),
		shiftTop = Color3.fromRGB(228, 206, 182),
		hazeColor = Color3.fromRGB(68, 60, 58),
		hazeDecay = Color3.fromRGB(28, 22, 22),
	},
	-- Wave 2: Plague Catacombs (muted verdigris stained glass & tallow candle ochre)
	[2] = {
		primary = Color3.fromRGB(112, 178, 134),
		secondary = Color3.fromRGB(224, 174, 72),
		ambient = Color3.fromRGB(54, 62, 54),
		outdoorAmbient = Color3.fromRGB(70, 80, 68),
		shiftTop = Color3.fromRGB(198, 216, 188),
		hazeColor = Color3.fromRGB(56, 68, 56),
		hazeDecay = Color3.fromRGB(22, 26, 20),
	},
	-- Wave 3: Executioner's Forge (molten hearth amber & deep iron ember)
	[3] = {
		primary = Color3.fromRGB(236, 156, 68),
		secondary = Color3.fromRGB(228, 88, 38),
		ambient = Color3.fromRGB(72, 54, 46),
		outdoorAmbient = Color3.fromRGB(92, 68, 56),
		shiftTop = Color3.fromRGB(242, 202, 162),
		hazeColor = Color3.fromRGB(80, 56, 46),
		hazeDecay = Color3.fromRGB(34, 20, 18),
	},
	-- Wave 4: Eclipse Tower (dusky cathedral amethyst & pale candlelit silver)
	[4] = {
		primary = Color3.fromRGB(158, 118, 196),
		secondary = Color3.fromRGB(232, 178, 96),
		ambient = Color3.fromRGB(58, 48, 68),
		outdoorAmbient = Color3.fromRGB(76, 64, 88),
		shiftTop = Color3.fromRGB(214, 196, 228),
		hazeColor = Color3.fromRGB(64, 52, 76),
		hazeDecay = Color3.fromRGB(26, 18, 32),
	},
	-- Wave 5: Blood-Moon Cloister (stained blood crimson & burnished torch gold)
	[5] = {
		primary = Color3.fromRGB(198, 56, 62),
		secondary = Color3.fromRGB(236, 146, 56),
		ambient = Color3.fromRGB(72, 46, 46),
		outdoorAmbient = Color3.fromRGB(92, 58, 56),
		shiftTop = Color3.fromRGB(236, 182, 172),
		hazeColor = Color3.fromRGB(78, 46, 46),
		hazeDecay = Color3.fromRGB(34, 16, 18),
	},
	-- Wave 6: Profane Boss Sanctum (deep blood crimson & sacred gold flame)
	[6] = {
		primary = Color3.fromRGB(214, 46, 48),
		secondary = Color3.fromRGB(244, 182, 68),
		ambient = Color3.fromRGB(80, 44, 42),
		outdoorAmbient = Color3.fromRGB(102, 56, 50),
		shiftTop = Color3.fromRGB(244, 188, 152),
		hazeColor = Color3.fromRGB(88, 46, 42),
		hazeDecay = Color3.fromRGB(38, 16, 16),
	},
} :: { [number]: WaveTheme }

Config.CLEARED_THEME = {
	primary = Color3.fromRGB(118, 198, 142),
	secondary = Color3.fromRGB(244, 188, 86),
	ambient = Color3.fromRGB(64, 68, 62),
	outdoorAmbient = Color3.fromRGB(82, 88, 78),
	shiftTop = Color3.fromRGB(224, 232, 206),
	hazeColor = Color3.fromRGB(64, 74, 66),
	hazeDecay = Color3.fromRGB(24, 28, 24),
} :: WaveTheme

-- Per-floor Medieval Gothic cathedral visual & lighting identities for the 5 floors:
-- Floor 1 Atrio de Ceniza, Floor 2 Forja del Verdugo (Oh), Floor 3 Torre del Eclipse (My),
-- Floor 4 Catacumbas de la Plaga (Gon), Floor 5 Sanctum Profano (OhMyGon).
export type FloorTheme = {
	normal: WaveTheme,
	boss: WaveTheme,
}

Config.FLOOR_THEMES = {
	[1] = {
		normal = {
			primary = Color3.fromRGB(178, 192, 212),
			secondary = Color3.fromRGB(246, 152, 56),
			ambient = Color3.fromRGB(60, 54, 52),
			outdoorAmbient = Color3.fromRGB(78, 70, 66),
			shiftTop = Color3.fromRGB(228, 206, 182),
			hazeColor = Color3.fromRGB(68, 60, 58),
			hazeDecay = Color3.fromRGB(28, 22, 22),
		},
		boss = {
			primary = Color3.fromRGB(196, 204, 222),
			secondary = Color3.fromRGB(250, 166, 64),
			ambient = Color3.fromRGB(64, 58, 56),
			outdoorAmbient = Color3.fromRGB(84, 76, 72),
			shiftTop = Color3.fromRGB(234, 214, 192),
			hazeColor = Color3.fromRGB(72, 64, 62),
			hazeDecay = Color3.fromRGB(28, 22, 24),
		},
	},
	[2] = {
		normal = {
			primary = Color3.fromRGB(236, 156, 68),
			secondary = Color3.fromRGB(228, 88, 38),
			ambient = Color3.fromRGB(72, 54, 46),
			outdoorAmbient = Color3.fromRGB(92, 68, 56),
			shiftTop = Color3.fromRGB(242, 202, 162),
			hazeColor = Color3.fromRGB(80, 56, 46),
			hazeDecay = Color3.fromRGB(34, 20, 18),
		},
		boss = {
			primary = Color3.fromRGB(218, 66, 44),
			secondary = Color3.fromRGB(246, 182, 68),
			ambient = Color3.fromRGB(82, 46, 40),
			outdoorAmbient = Color3.fromRGB(104, 58, 50),
			shiftTop = Color3.fromRGB(244, 188, 152),
			hazeColor = Color3.fromRGB(90, 46, 40),
			hazeDecay = Color3.fromRGB(38, 16, 16),
		},
	},
	[3] = {
		normal = {
			primary = Color3.fromRGB(158, 118, 196),
			secondary = Color3.fromRGB(232, 178, 96),
			ambient = Color3.fromRGB(58, 48, 68),
			outdoorAmbient = Color3.fromRGB(76, 64, 88),
			shiftTop = Color3.fromRGB(214, 196, 228),
			hazeColor = Color3.fromRGB(64, 52, 76),
			hazeDecay = Color3.fromRGB(26, 18, 32),
		},
		boss = {
			primary = Color3.fromRGB(184, 108, 214),
			secondary = Color3.fromRGB(224, 196, 148),
			ambient = Color3.fromRGB(68, 48, 82),
			outdoorAmbient = Color3.fromRGB(88, 62, 104),
			shiftTop = Color3.fromRGB(226, 198, 240),
			hazeColor = Color3.fromRGB(74, 52, 92),
			hazeDecay = Color3.fromRGB(30, 18, 38),
		},
	},
	[4] = {
		normal = {
			primary = Color3.fromRGB(112, 178, 134),
			secondary = Color3.fromRGB(224, 174, 72),
			ambient = Color3.fromRGB(54, 62, 54),
			outdoorAmbient = Color3.fromRGB(70, 80, 68),
			shiftTop = Color3.fromRGB(198, 216, 188),
			hazeColor = Color3.fromRGB(56, 68, 56),
			hazeDecay = Color3.fromRGB(22, 26, 20),
		},
		boss = {
			primary = Color3.fromRGB(134, 196, 112),
			secondary = Color3.fromRGB(236, 168, 58),
			ambient = Color3.fromRGB(58, 70, 50),
			outdoorAmbient = Color3.fromRGB(76, 90, 64),
			shiftTop = Color3.fromRGB(212, 226, 176),
			hazeColor = Color3.fromRGB(62, 74, 52),
			hazeDecay = Color3.fromRGB(24, 28, 18),
		},
	},
	[5] = {
		normal = {
			primary = Color3.fromRGB(198, 56, 62),
			secondary = Color3.fromRGB(236, 146, 56),
			ambient = Color3.fromRGB(72, 46, 46),
			outdoorAmbient = Color3.fromRGB(92, 58, 56),
			shiftTop = Color3.fromRGB(236, 182, 172),
			hazeColor = Color3.fromRGB(78, 46, 46),
			hazeDecay = Color3.fromRGB(34, 16, 18),
		},
		boss = {
			primary = Color3.fromRGB(214, 42, 48),
			secondary = Color3.fromRGB(244, 186, 72),
			ambient = Color3.fromRGB(84, 42, 42),
			outdoorAmbient = Color3.fromRGB(108, 52, 50),
			shiftTop = Color3.fromRGB(244, 180, 152),
			hazeColor = Color3.fromRGB(92, 42, 40),
			hazeDecay = Color3.fromRGB(40, 14, 16),
		},
	},
} :: { [number]: FloorTheme }

return Config
