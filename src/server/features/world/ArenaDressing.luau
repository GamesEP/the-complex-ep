--!strict
--[[
	Dresses every mounted Medieval Gothic combat arena (`ComplexArena*`) and the Lobby (`ComplexHub`)
	with the 42 Blender-authored modular Gothic props under `ReplicatedStorage.Models.GothicProps`
	(`assets/models/GothicProps/*.rbxmx`), and handles interactive shattering of destructible wooden
	barrels, crates, clay amphorae, and hinged loot chests when struck by player attacks.

	All props live inside a `GothicDressing` folder parented to the arena/hub Model itself, so
	swapping rooms in `WorldBuilder` cleans them up automatically with zero leaks. Tall backdrop
	props (pointed arches, banners, chains, statues, wall niches, arched iron gates) are placed
	exclusively along the North (-Z) and West (-X) hero walls so the isometric camera at (+X, +Z)
	always retains an unobstructed view.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local Assets = require(Shared.core.Assets)
local Melee = require(Shared.features.combat.Melee)

local ArenaDressing = {}

type DestructibleKind = "barrel" | "crate" | "amphora" | "chest"

type PropEntry = {
	model: string,
	x: number,
	y: number,
	z: number,
	yaw: number,
	collide: boolean?,
	destructible: DestructibleKind?,
}

local DRESSING_FOLDER = "GothicDressing"
local DESTRUCTIBLES_FOLDER = "Destructibles"
local PEDESTAL_TOP_Y = 4.22
local CRYPT_DECK_Y = 2.38
local PROP_HIT_RADIUS = 2.4
local CHEST_OPEN_DEGREES = -92
local CHEST_OPEN_SECONDS = 0.32

local BROKEN_REPLACEMENTS: { [string]: { broken: string, fragments: string, sfx: string } } = {
	barrel = {
		broken = "Barrel_Wood_Broken",
		fragments = "Barrel_Wood_Fragments",
		sfx = "enemyAxeEmbed",
	},
	crate = {
		broken = "Crate_Wood_Broken",
		fragments = "Crate_Wood_Fragments",
		sfx = "enemyAxeEmbed",
	},
	amphora = {
		broken = "Amphora_Clay_Broken",
		fragments = "Amphora_Clay_Fragments",
		sfx = "abilityBarrierBreak",
	},
}

local warnedMissingFolder = false

--=============================================================================
-- Hub (`ComplexHub`, 80x80, -40..+40) modular Gothic dressing
--=============================================================================
local HUB_PROPS: { PropEntry } = {
	-- Set 1: Ruined foreground corners & wrought-iron alcove dividers (pointed arches stay arena-only)
	{ model = "Column_Broken_Square", x = 33.5, y = 0, z = 29.0, yaw = 18, collide = true },
	{ model = "Column_Stone_Fragments", x = 30.2, y = 0, z = 32.5, yaw = 42, collide = false },
	{ model = "Column_Broken_Octagonal", x = -28.0, y = 0, z = 32.0, yaw = -15, collide = true },
	{ model = "Column_Fallen_Drums", x = -22.5, y = 0, z = 33.0, yaw = 24, collide = false },
	{ model = "Iron_Fence_Corner", x = -32.2, y = 0, z = -32.2, yaw = 0, collide = true },
	{ model = "Iron_Fence_Corner", x = 32.2, y = 0, z = -32.2, yaw = -90, collide = true },

	-- Set 2: Hero North & West verticality (statues on pedestals, niches, barred gates, banners, chains)
	{ model = "Pedestal_Gothic", x = -12.6, y = 0, z = -35.8, yaw = 0, collide = true },
	{ model = "Statue_Gargoyle_Crouched", x = -12.6, y = PEDESTAL_TOP_Y, z = -35.8, yaw = 180, collide = false },
	{ model = "Pedestal_Gothic", x = 12.6, y = 0, z = -35.8, yaw = 0, collide = true },
	{ model = "Statue_Gargoyle_Crouched", x = 12.6, y = PEDESTAL_TOP_Y, z = -35.8, yaw = 180, collide = false },
	{ model = "Pedestal_Gothic", x = -35.8, y = 0, z = -10.5, yaw = 90, collide = true },
	{ model = "Statue_Headless_Knight", x = -35.8, y = PEDESTAL_TOP_Y, z = -10.5, yaw = -90, collide = false },
	{ model = "Pedestal_Gothic", x = -35.8, y = 0, z = 6.5, yaw = 90, collide = true },
	{ model = "Statue_Headless_Knight", x = -35.8, y = PEDESTAL_TOP_Y, z = 6.5, yaw = -90, collide = false },
	{ model = "Wall_Niche_Ossuary", x = -19.2, y = 0, z = -38.4, yaw = 0, collide = false },
	{ model = "Wall_Niche_Ossuary", x = 19.2, y = 0, z = -38.4, yaw = 0, collide = false },
	{ model = "Wall_Niche_Ossuary", x = -38.4, y = 0, z = -26.5, yaw = 90, collide = false },
	{ model = "Wall_Niche_Ossuary", x = -38.4, y = 0, z = 23.0, yaw = 90, collide = false },
	{ model = "Wall_Gate_Arched_Bars", x = 31.2, y = 0, z = -38.4, yaw = 0, collide = false },
	{ model = "Wall_Gate_Arched_Bars", x = -38.4, y = 0, z = 29.5, yaw = 90, collide = false },
	{ model = "Banner_Gothic_Long", x = -12.6, y = 10.6, z = -38.1, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Long", x = 12.6, y = 10.6, z = -38.1, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Medium", x = -38.1, y = 12.0, z = -14.5, yaw = 90, collide = false },
	{ model = "Banner_Gothic_Medium", x = -38.1, y = 12.0, z = 10.5, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -22.0, y = 17.6, z = -37.2, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = 22.0, y = 17.6, z = -37.2, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -37.2, y = 17.6, z = -20.0, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -37.2, y = 17.6, z = 18.0, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Vertical", x = -16.0, y = 11.5, z = -37.2, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Vertical", x = 16.0, y = 11.5, z = -37.2, yaw = 0, collide = false },

	-- Set 3: Ground details (ritual rugs, grates, cracked slabs, rubble, candles & candelabras)
	{ model = "Rug_Ritual_Long", x = 0, y = 0.04, z = -18.5, yaw = 0, collide = false },
	{ model = "Rug_Ritual_Long", x = -19.0, y = 0.04, z = 4.0, yaw = 90, collide = false },
	{ model = "Rug_Ritual_Long", x = 19.0, y = 0.04, z = 4.0, yaw = 90, collide = false },
	{ model = "Rug_Ritual_Wide", x = 0, y = 0.04, z = 22.5, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = 19.5, y = 0.02, z = 20.5, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = -19.5, y = 0.02, z = -15.5, yaw = 0, collide = false },
	{ model = "Floor_Cracked_Slab", x = -14.0, y = 0.02, z = -24.0, yaw = 14, collide = false },
	{ model = "Floor_Cracked_Slab", x = 15.0, y = 0.02, z = 29.0, yaw = -22, collide = false },
	{ model = "Rubble_Brick_Mound", x = -29.0, y = 0, z = 25.0, yaw = 30, collide = false },
	{ model = "Rubble_Brick_Mound", x = 28.0, y = 0, z = -29.0, yaw = -40, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = -15.2, y = 0, z = -9.5, yaw = 25, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = 15.2, y = 0, z = -9.5, yaw = -25, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = -15.2, y = 0, z = 17.5, yaw = -20, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = 15.2, y = 0, z = 17.5, yaw = 20, collide = false },
	{ model = "Candles_Cluster_Large", x = -9.5, y = 0, z = -33.5, yaw = 15, collide = false },
	{ model = "Candles_Cluster_Large", x = 9.5, y = 0, z = -33.5, yaw = -15, collide = false },
	{ model = "Candles_Cluster_Small", x = -33.5, y = 0, z = -7.0, yaw = 80, collide = false },
	{ model = "Candles_Cluster_Small", x = -33.5, y = 0, z = 3.0, yaw = 100, collide = false },

	-- Set 4: Braziers, articulated loot chests, and destructible supply clusters
	{ model = "Brazier_Stone_Square", x = -14.5, y = 0, z = -15.0, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = 14.5, y = 0, z = -15.0, yaw = 0, collide = true },
	{ model = "Loot_Chest_Complete", x = 20.0, y = 0, z = -33.5, yaw = 0, collide = true, destructible = "chest" },
	{ model = "Loot_Chest_Complete", x = 26.2, y = 0, z = -33.5, yaw = 0, collide = true, destructible = "chest" },
	-- SW destructible stash
	{ model = "Barrel_Wood_Intact", x = -31.0, y = 0, z = 19.0, yaw = 12, collide = true, destructible = "barrel" },
	{ model = "Barrel_Wood_Intact", x = -33.5, y = 0, z = 22.0, yaw = 48, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = -28.5, y = 0, z = 21.0, yaw = -15, collide = true, destructible = "amphora" },
	{ model = "Amphora_Clay_Round", x = -30.5, y = 0, z = 24.0, yaw = 30, collide = true, destructible = "amphora" },
	-- East destructible stash
	{ model = "Crate_Wood_Intact", x = 31.5, y = 0, z = -4.0, yaw = 8, collide = true, destructible = "crate" },
	{ model = "Crate_Wood_Intact", x = 32.0, y = 0, z = 0.0, yaw = -14, collide = true, destructible = "crate" },
	{ model = "Barrel_Wood_Intact", x = 31.0, y = 0, z = 4.2, yaw = 22, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = 28.8, y = 0, z = 2.0, yaw = 50, collide = true, destructible = "amphora" },
}

--=============================================================================
-- Shared Combat Arena (`ComplexArena*`, 180x180, -90..+90) Gothic dressing
--=============================================================================
local ARENA_SHARED_PROPS: { PropEntry } = {
	-- Set 1: NW Elevated Sarcophagus Crypt + Wrought-Iron Fence Alcove (Ref 1), solid & anti-climb
	{ model = "Crypt_Platform_Stepped", x = -46.0, y = 0, z = -82.0, yaw = 0, collide = true },
	{ model = "Sarcophagus_Cross_Broken", x = -52.2, y = CRYPT_DECK_Y, z = -82.2, yaw = 0, collide = true },
	{ model = "Sarcophagus_Cross_Intact", x = -46.0, y = CRYPT_DECK_Y, z = -82.2, yaw = 0, collide = true },
	{ model = "Sarcophagus_Cross_Intact", x = -39.8, y = CRYPT_DECK_Y, z = -82.2, yaw = 0, collide = true },
	{ model = "Iron_Fence_Gate_Arch", x = -46.0, y = 0, z = -74.5, yaw = 0, collide = true },
	{ model = "Iron_Fence_Straight", x = -56.4, y = 0, z = -74.5, yaw = 0, collide = true },
	{ model = "Iron_Fence_Straight", x = -35.6, y = 0, z = -74.5, yaw = 0, collide = true },
	{ model = "Iron_Fence_Corner", x = -59.0, y = 0, z = -78.2, yaw = 0, collide = true },
	{ model = "Iron_Fence_Corner", x = -33.0, y = 0, z = -78.2, yaw = -90, collide = true },

	-- Set 1: Monumental Gothic Pointed Arches along North & West Cathedral Walls
	{ model = "Gothic_Pointed_Arch", x = -46.0, y = 0, z = -88.0, yaw = 0, collide = false },
	{ model = "Gothic_Pointed_Arch", x = -26.0, y = 0, z = -88.0, yaw = 0, collide = false },
	{ model = "Gothic_Pointed_Arch", x = -88.0, y = 0, z = -46.0, yaw = 90, collide = false },
	{ model = "Gothic_Pointed_Arch", x = -88.0, y = 0, z = 46.0, yaw = 90, collide = false },

	-- Set 1: Ruined Broken-Column Vignettes in outer perimeter corners (Ref 1, R > 86 studs)
	{ model = "Column_Broken_Square", x = -68.0, y = 0, z = -66.0, yaw = 14, collide = true },
	{ model = "Column_Fallen_Drums", x = -63.0, y = 0, z = -61.5, yaw = -32, collide = false },
	{ model = "Column_Stone_Fragments", x = -65.5, y = 0, z = -71.0, yaw = 50, collide = false },
	{ model = "Column_Broken_Octagonal", x = 68.0, y = 0, z = -66.0, yaw = -18, collide = true },
	{ model = "Column_Stone_Fragments", x = 64.0, y = 0, z = -61.5, yaw = 25, collide = false },
	{ model = "Column_Broken_Square", x = -68.0, y = 0, z = 66.0, yaw = 28, collide = true },
	{ model = "Column_Fallen_Drums", x = -62.5, y = 0, z = 69.5, yaw = 12, collide = false },
	{ model = "Column_Broken_Octagonal", x = 68.0, y = 0, z = 66.0, yaw = -24, collide = true },
	{ model = "Column_Stone_Fragments", x = 63.5, y = 0, z = 69.0, yaw = 65, collide = false },

	-- Set 2: North & West Cathedral Verticality (Statues, Ossuary Niches, Barred Gates, Banners, Chains)
	{ model = "Pedestal_Gothic", x = -23.0, y = 0, z = -84.6, yaw = 0, collide = true },
	{ model = "Statue_Gargoyle_Crouched", x = -23.0, y = PEDESTAL_TOP_Y, z = -84.6, yaw = 180, collide = false },
	{ model = "Pedestal_Gothic", x = 23.0, y = 0, z = -84.6, yaw = 0, collide = true },
	{ model = "Statue_Gargoyle_Crouched", x = 23.0, y = PEDESTAL_TOP_Y, z = -84.6, yaw = 180, collide = false },
	{ model = "Pedestal_Gothic", x = -84.6, y = 0, z = -28.0, yaw = 90, collide = true },
	{ model = "Statue_Headless_Knight", x = -84.6, y = PEDESTAL_TOP_Y, z = -28.0, yaw = -90, collide = false },
	{ model = "Pedestal_Gothic", x = -84.6, y = 0, z = 28.0, yaw = 90, collide = true },
	{ model = "Statue_Headless_Knight", x = -84.6, y = PEDESTAL_TOP_Y, z = 28.0, yaw = -90, collide = false },

	{ model = "Wall_Niche_Ossuary", x = -35.5, y = 0, z = -88.3, yaw = 0, collide = false },
	{ model = "Wall_Niche_Ossuary", x = 35.5, y = 0, z = -88.3, yaw = 0, collide = false },
	{ model = "Wall_Niche_Ossuary", x = -88.3, y = 0, z = -37.0, yaw = 90, collide = false },
	{ model = "Wall_Niche_Ossuary", x = -88.3, y = 0, z = 37.0, yaw = 90, collide = false },

	{ model = "Wall_Gate_Arched_Bars", x = -72.0, y = 0, z = -88.3, yaw = 0, collide = false },
	{ model = "Wall_Gate_Arched_Bars", x = 72.0, y = 0, z = -88.3, yaw = 0, collide = false },
	{ model = "Wall_Gate_Arched_Bars", x = -88.3, y = 0, z = -72.0, yaw = 90, collide = false },
	{ model = "Wall_Gate_Arched_Bars", x = -88.3, y = 0, z = 72.0, yaw = 90, collide = false },

	{ model = "Banner_Gothic_Long", x = -23.0, y = 12.2, z = -87.9, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Long", x = 23.0, y = 12.2, z = -87.9, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Long", x = -58.0, y = 12.2, z = -87.9, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Long", x = 58.0, y = 12.2, z = -87.9, yaw = 0, collide = false },
	{ model = "Banner_Gothic_Medium", x = -87.9, y = 13.5, z = -28.0, yaw = 90, collide = false },
	{ model = "Banner_Gothic_Medium", x = -87.9, y = 13.5, z = 28.0, yaw = 90, collide = false },
	{ model = "Banner_Gothic_Long", x = -87.9, y = 12.2, z = -58.0, yaw = 90, collide = false },
	{ model = "Banner_Gothic_Long", x = -87.9, y = 12.2, z = 58.0, yaw = 90, collide = false },

	{ model = "Chain_Hanging_Catenary", x = -34.0, y = 19.2, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = 34.0, y = 19.2, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -66.0, y = 19.2, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = 66.0, y = 19.2, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -86.6, y = 19.2, z = -34.0, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Catenary", x = -86.6, y = 19.2, z = 34.0, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Vertical", x = -18.0, y = 13.0, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Vertical", x = 18.0, y = 13.0, z = -86.6, yaw = 0, collide = false },
	{ model = "Chain_Hanging_Vertical", x = -86.6, y = 13.0, z = -20.0, yaw = 90, collide = false },
	{ model = "Chain_Hanging_Vertical", x = -86.6, y = 13.0, z = 20.0, yaw = 90, collide = false },

	-- Set 1: Processional arches over the North carpet aisle to the Gate. Their MeshParts stay
	-- non-colliding while `addArchPierColliders` seals ONLY the left/right stone piers so players
	-- can walk/fight freely through the open archway without ever clipping the stone columns.
	{ model = "Gothic_Pointed_Arch", x = 0, y = 0, z = -33.0, yaw = 0, collide = false },
	{ model = "Gothic_Pointed_Arch", x = 0, y = 0, z = -53.0, yaw = 0, collide = false },

	-- Set 3: Ground Details (Cross-Shaped Crimson Ritual Rugs, Floor Grates, Cracked Slabs, Rubble, Candles)
	{ model = "Rug_Ritual_Long", x = 0, y = 0.04, z = -21.0, yaw = 0, collide = false },
	{ model = "Rug_Ritual_Long", x = 0, y = 0.04, z = 21.0, yaw = 180, collide = false },
	{ model = "Rug_Ritual_Long", x = -21.0, y = 0.04, z = 0, yaw = 90, collide = false },
	{ model = "Rug_Ritual_Long", x = 21.0, y = 0.04, z = 0, yaw = -90, collide = false },
	{ model = "Rug_Ritual_Wide", x = 0, y = 0.04, z = -43.0, yaw = 0, collide = false },
	{ model = "Rug_Ritual_Wide", x = -43.0, y = 0.04, z = 0, yaw = 90, collide = false },
	-- The cross completed South and East (only North and West had their wide ends).
	{ model = "Rug_Ritual_Wide", x = 0, y = 0.04, z = 43.0, yaw = 180, collide = false },
	{ model = "Rug_Ritual_Wide", x = 43.0, y = 0.04, z = 0, yaw = -90, collide = false },

	{ model = "Floor_Grate_Square", x = -24.0, y = 0.02, z = -24.0, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = 24.0, y = 0.02, z = -24.0, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = -24.0, y = 0.02, z = 24.0, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = 24.0, y = 0.02, z = 24.0, yaw = 0, collide = false },

	{ model = "Floor_Cracked_Slab", x = -14.0, y = 0.02, z = -36.0, yaw = 18, collide = false },
	{ model = "Floor_Cracked_Slab", x = 16.0, y = 0.02, z = 36.0, yaw = -24, collide = false },
	{ model = "Floor_Cracked_Slab", x = -38.0, y = 0.02, z = 14.0, yaw = 72, collide = false },
	{ model = "Floor_Cracked_Slab", x = 38.0, y = 0.02, z = -14.0, yaw = -62, collide = false },
	{ model = "Rubble_Brick_Mound", x = -36.0, y = 0, z = -70.0, yaw = 15, collide = false },
	{ model = "Rubble_Brick_Mound", x = 36.0, y = 0, z = -70.0, yaw = -25, collide = false },
	{ model = "Rubble_Brick_Mound", x = -70.0, y = 0, z = -34.0, yaw = 45, collide = false },
	{ model = "Rubble_Brick_Mound", x = -70.0, y = 0, z = 34.0, yaw = -35, collide = false },
	{ model = "Rubble_Brick_Mound", x = 52.0, y = 0, z = 72.0, yaw = 20, collide = false },

	-- The East and South bands were bare. The camera looks from the South-East, so only low pieces go
	-- here (sarcophagi, slabs, grates, rubble, candles): nothing that hides a fight behind it.
	{ model = "Sarcophagus_Cross_Intact", x = 74.0, y = 0, z = -42.0, yaw = 90, collide = true },
	{ model = "Sarcophagus_Cross_Broken", x = 74.0, y = 0, z = 42.0, yaw = 90, collide = true },
	{ model = "Sarcophagus_Cross_Intact", x = -16.0, y = 0, z = 72.0, yaw = 0, collide = true },
	{ model = "Sarcophagus_Cross_Broken", x = 16.0, y = 0, z = 72.0, yaw = 0, collide = true },
	{ model = "Floor_Cracked_Slab", x = 68.0, y = 0.02, z = -24.0, yaw = 35, collide = false },
	{ model = "Floor_Cracked_Slab", x = 66.0, y = 0.02, z = 26.0, yaw = -50, collide = false },
	{ model = "Floor_Cracked_Slab", x = -30.0, y = 0.02, z = 66.0, yaw = 10, collide = false },
	{ model = "Floor_Grate_Square", x = 70.0, y = 0.02, z = 0.0, yaw = 0, collide = false },
	{ model = "Floor_Grate_Square", x = 0, y = 0.02, z = 70.0, yaw = 0, collide = false },
	{ model = "Rubble_Brick_Mound", x = 78.0, y = 0, z = 56.0, yaw = -15, collide = false },
	{ model = "Rubble_Brick_Mound", x = 30.0, y = 0, z = 78.0, yaw = 40, collide = false },
	{ model = "Candles_Cluster_Small", x = 62.0, y = 0, z = -5.5, yaw = 30, collide = false },
	{ model = "Candles_Cluster_Small", x = 62.0, y = 0, z = 5.5, yaw = -30, collide = false },
	{ model = "Candles_Cluster_Large", x = -6.0, y = 0, z = 60.5, yaw = 10, collide = false },
	{ model = "Candles_Cluster_Large", x = 6.0, y = 0, z = 60.5, yaw = -10, collide = false },

	{ model = "Candelabra_Standing_3Arm", x = -31.0, y = 0, z = -72.0, yaw = 10, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = -61.0, y = 0, z = -72.0, yaw = -10, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = -82.0, y = 0, z = -19.0, yaw = 90, collide = false },
	{ model = "Candelabra_Standing_3Arm", x = -82.0, y = 0, z = 19.0, yaw = 90, collide = false },
	{ model = "Candles_Cluster_Large", x = -14.0, y = 0, z = -82.5, yaw = 15, collide = false },
	{ model = "Candles_Cluster_Large", x = 14.0, y = 0, z = -82.5, yaw = -15, collide = false },
	{ model = "Candles_Cluster_Small", x = -40.5, y = 0, z = -72.2, yaw = 0, collide = false },
	{ model = "Candles_Cluster_Small", x = -51.5, y = 0, z = -72.2, yaw = 180, collide = false },
	{ model = "Candles_Cluster_Large", x = 44.5, y = 0, z = -79.5, yaw = 12, collide = false },

	-- Set 5: Landmarks (`blender/arena_pack/build_set5_landmarks.py`). The Runic Obelisk is the
	-- arena's crimson-glowing centrepiece (`SPAWN_OFFSET` lands players 12 studs south of it).
	-- The Ruined Confessional sits in the lower-SW flank rotated so its open front door faces into
	-- the arena/camera (Blender front is -Z at yaw 0 -> yaw -105 faces East-South-East).
	-- Hulls live in `Config/World.luau` (`LANDMARK_OBSTACLES`): move both together.
	{ model = "Obelisk_Runic", x = 0, y = 0.08, z = 0, yaw = 0, collide = true },
	{ model = "Confessional_Ruined", x = -64.0, y = 0, z = 54.0, yaw = -105, collide = true },
	{ model = "Mourner_Statue", x = -68.0, y = 0, z = 16.0, yaw = -90, collide = true },

	-- Set 4: Flaming Stone Braziers (placed cleanly outside crypt fences, chests, & altars),
	-- Articulated Reliquary Chests, & Destructible Supply Clusters
	{ model = "Brazier_Stone_Square", x = -63.5, y = 0, z = -77.5, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = -28.0, y = 0, z = -77.5, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = 36.2, y = 0, z = -82.5, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = 53.6, y = 0, z = -82.5, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = -82.5, y = 0, z = -14.5, yaw = 0, collide = true },
	{ model = "Brazier_Stone_Square", x = -82.5, y = 0, z = 14.5, yaw = 0, collide = true },

	-- Articulated Gothic loot chests in NE Reliquary Alcove (Ref 4) & West Cloister
	{ model = "Loot_Chest_Complete", x = 41.5, y = 0, z = -83.0, yaw = 0, collide = true, destructible = "chest" },
	{ model = "Loot_Chest_Complete", x = 48.0, y = 0, z = -83.0, yaw = 0, collide = true, destructible = "chest" },
	{ model = "Loot_Chest_Complete", x = -83.0, y = 0, z = 41.5, yaw = 90, collide = true, destructible = "chest" },

	-- Destructible Cluster 1: NE Armory Stash (Ref 4)
	{ model = "Crate_Wood_Intact", x = 62.5, y = 0, z = -77.5, yaw = 10, collide = true, destructible = "crate" },
	{ model = "Crate_Wood_Intact", x = 66.2, y = 0, z = -76.5, yaw = -16, collide = true, destructible = "crate" },
	{ model = "Barrel_Wood_Intact", x = 60.0, y = 0, z = -74.5, yaw = 24, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = 64.5, y = 0, z = -73.0, yaw = 40, collide = true, destructible = "amphora" },

	-- Destructible Cluster 2: West-North Cloister Stash
	{ model = "Barrel_Wood_Intact", x = -78.5, y = 0, z = -53.0, yaw = 14, collide = true, destructible = "barrel" },
	{ model = "Barrel_Wood_Intact", x = -79.0, y = 0, z = -49.5, yaw = 62, collide = true, destructible = "barrel" },
	{ model = "Crate_Wood_Intact", x = -75.5, y = 0, z = -51.5, yaw = -12, collide = true, destructible = "crate" },
	{ model = "Amphora_Clay_Round", x = -75.0, y = 0, z = -47.5, yaw = 20, collide = true, destructible = "amphora" },

	-- Destructible Cluster 3: West-South Cloister Stash
	{ model = "Crate_Wood_Intact", x = -78.5, y = 0, z = 51.0, yaw = 18, collide = true, destructible = "crate" },
	{ model = "Barrel_Wood_Intact", x = -78.0, y = 0, z = 55.0, yaw = -24, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = -75.0, y = 0, z = 53.0, yaw = 35, collide = true, destructible = "amphora" },

	-- Destructible Cluster 4: South-West Cutaway Corner
	{ model = "Barrel_Wood_Intact", x = -49.0, y = 0, z = 78.5, yaw = 8, collide = true, destructible = "barrel" },
	{ model = "Crate_Wood_Intact", x = -45.5, y = 0, z = 79.0, yaw = -15, collide = true, destructible = "crate" },
	{ model = "Amphora_Clay_Round", x = -52.0, y = 0, z = 76.5, yaw = 45, collide = true, destructible = "amphora" },

	-- Destructible Cluster 5: South-East Cutaway Corner
	{ model = "Crate_Wood_Intact", x = 47.0, y = 0, z = 78.5, yaw = 12, collide = true, destructible = "crate" },
	{ model = "Barrel_Wood_Intact", x = 51.0, y = 0, z = 78.0, yaw = -30, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = 49.0, y = 0, z = 75.0, yaw = 60, collide = true, destructible = "amphora" },

	-- Destructible Cluster 6: East Flank Supply Barrels
	{ model = "Barrel_Wood_Intact", x = 78.5, y = 0, z = -19.0, yaw = 20, collide = true, destructible = "barrel" },
	{ model = "Amphora_Clay_Tall", x = 78.0, y = 0, z = -15.5, yaw = -10, collide = true, destructible = "amphora" },
	{ model = "Crate_Wood_Intact", x = 78.5, y = 0, z = 19.0, yaw = 15, collide = true, destructible = "crate" },
	{ model = "Amphora_Clay_Round", x = 77.5, y = 0, z = 23.0, yaw = 40, collide = true, destructible = "amphora" },
}

-- Per-layout interior destructible prop clusters tucked flush against each arena's existing
-- cover pillars so combat fights naturally shatter barrels, crates, and clay amphorae.
local ARENA_VARIANT_PROPS: { [string]: { PropEntry } } = {
	ComplexArena = {
		{
			model = "Barrel_Wood_Intact",
			x = -41.5,
			y = 0,
			z = -47.0,
			yaw = 14,
			collide = true,
			destructible = "barrel",
		},
		{
			model = "Amphora_Clay_Tall",
			x = -41.5,
			y = 0,
			z = -50.2,
			yaw = -20,
			collide = true,
			destructible = "amphora",
		},
		{ model = "Crate_Wood_Intact", x = 41.5, y = 0, z = -47.0, yaw = 18, collide = true, destructible = "crate" },
		{
			model = "Barrel_Wood_Intact",
			x = -41.5,
			y = 0,
			z = 47.0,
			yaw = -12,
			collide = true,
			destructible = "barrel",
		},
		{ model = "Crate_Wood_Intact", x = 41.5, y = 0, z = 47.0, yaw = 26, collide = true, destructible = "crate" },
		{ model = "Candles_Cluster_Small", x = -48.0, y = 0, z = -41.5, yaw = 0, collide = false },
		{ model = "Candles_Cluster_Small", x = 48.0, y = 0, z = -41.5, yaw = 0, collide = false },
	},
	ComplexArenaCross = {
		{
			model = "Barrel_Wood_Intact",
			x = -25.8,
			y = 0,
			z = -32.0,
			yaw = 12,
			collide = true,
			destructible = "barrel",
		},
		{ model = "Crate_Wood_Intact", x = 25.8, y = 0, z = -32.0, yaw = -15, collide = true, destructible = "crate" },
		{ model = "Amphora_Clay_Tall", x = -25.8, y = 0, z = 32.0, yaw = 30, collide = true, destructible = "amphora" },
		{ model = "Barrel_Wood_Intact", x = 25.8, y = 0, z = 32.0, yaw = 45, collide = true, destructible = "barrel" },
	},
	ComplexArenaReactor = {
		{ model = "Crate_Wood_Intact", x = -32.5, y = 0, z = 0, yaw = 10, collide = true, destructible = "crate" },
		{ model = "Barrel_Wood_Intact", x = 32.5, y = 0, z = 0, yaw = -18, collide = true, destructible = "barrel" },
		{
			model = "Amphora_Clay_Tall",
			x = -34.0,
			y = 0,
			z = -44.2,
			yaw = 22,
			collide = true,
			destructible = "amphora",
		},
		{
			model = "Amphora_Clay_Round",
			x = 34.0,
			y = 0,
			z = 44.2,
			yaw = -22,
			collide = true,
			destructible = "amphora",
		},
	},
	ComplexArenaCorridor = {
		{
			model = "Barrel_Wood_Intact",
			x = -36.0,
			y = 0,
			z = -46.0,
			yaw = 15,
			collide = true,
			destructible = "barrel",
		},
		{ model = "Crate_Wood_Intact", x = 36.0, y = 0, z = -46.0, yaw = -10, collide = true, destructible = "crate" },
		{ model = "Crate_Wood_Intact", x = -36.0, y = 0, z = 46.0, yaw = 20, collide = true, destructible = "crate" },
		{ model = "Barrel_Wood_Intact", x = 36.0, y = 0, z = 46.0, yaw = -25, collide = true, destructible = "barrel" },
	},
	ComplexArenaVault = {
		{ model = "Crate_Wood_Intact", x = -51.5, y = 0, z = -58.0, yaw = 8, collide = true, destructible = "crate" },
		{
			model = "Barrel_Wood_Intact",
			x = 51.5,
			y = 0,
			z = -58.0,
			yaw = -14,
			collide = true,
			destructible = "barrel",
		},
		{ model = "Amphora_Clay_Tall", x = -51.5, y = 0, z = 58.0, yaw = 35, collide = true, destructible = "amphora" },
		{
			model = "Amphora_Clay_Round",
			x = 51.5,
			y = 0,
			z = 58.0,
			yaw = -40,
			collide = true,
			destructible = "amphora",
		},
	},
}

--=============================================================================
-- Placement helpers
--=============================================================================

local function propTemplates(): Folder?
	local models = ReplicatedStorage:FindFirstChild("Models")
	local folder = models and models:FindFirstChild("GothicProps")
	if folder and folder:IsA("Folder") then
		return folder
	end
	if not warnedMissingFolder then
		warnedMissingFolder = true
		warn("ReplicatedStorage.Models.GothicProps not found — skipping modular Gothic dressing")
	end
	return nil
end

local function cloneProp(
	templates: Folder,
	modelName: string,
	cf: CFrame,
	parent: Instance,
	collideOverride: boolean?
): Model?
	local template = templates:FindFirstChild(modelName)
	if not template or not template:IsA("Model") then
		return nil
	end
	local clone = template:Clone()
	if not clone.PrimaryPart then
		local firstPart = clone:FindFirstChildWhichIsA("BasePart", true)
		if firstPart then
			clone.PrimaryPart = firstPart
		end
	end
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			if collideOverride ~= nil then
				desc.CanCollide = collideOverride
				desc.CanQuery = collideOverride
				desc.CanTouch = collideOverride
			end
		end
	end
	clone:PivotTo(cf)
	clone.Parent = parent
	return clone
end

-- Seals ONLY the left & right stone columns of a `Gothic_Pointed_Arch` (`span_x = ±5.4`,
-- plinth `3.2 x 3.6`, full height `16.5`) while leaving the 7.6-stud-wide archway opening passable.
local ARCH_PIER_SIDES = {
	{ name = "ArchPierL", x = -5.4 },
	{ name = "ArchPierR", x = 5.4 },
}

local function addArchPierColliders(arch: Model, cf: CFrame)
	for _, side in ipairs(ARCH_PIER_SIDES) do
		local pier = Instance.new("Part")
		pier.Name = side.name
		pier.Anchored = true
		pier.CanCollide = true
		pier.CanQuery = true
		pier.CanTouch = true
		pier.CastShadow = false
		pier.Transparency = 1
		pier.Size = Vector3.new(3.1, 16.5, 3.5)
		pier.CFrame = cf * CFrame.new(side.x, 8.25, 0)
		pier.Parent = arch
	end
end

-- Enforces vivid crimson-red Neon runes + crimson PointLight glow on `Obelisk_Runic` (excluded from
-- `ArenaTheme` wave palette overrides so the Obelisk never shifts yellow/amber).
local function styleObeliskGlow(obelisk: Model)
	local glow = obelisk:FindFirstChild("Obelisk_Runic_Glow", true)
	if glow and glow:IsA("BasePart") then
		glow.Material = Enum.Material.Neon
		glow.Color = Color3.fromRGB(255, 28, 38)
		local existing = glow:FindFirstChild("ObeliskRedGlow")
		if existing then
			existing:Destroy()
		end
		local light = Instance.new("PointLight")
		light.Name = "ObeliskRedGlow"
		light.Color = Color3.fromRGB(255, 32, 44)
		light.Brightness = 2.6
		light.Range = 22
		light.Shadows = false
		light.Parent = glow
	end
end

local function mountPropList(rootModel: Model, entries: { PropEntry }, dressing: Folder, destructibles: Folder)
	local templates = propTemplates()
	if not templates then
		return
	end
	local basePivot = rootModel:GetPivot()
	for _, entry in ipairs(entries) do
		local cf = basePivot * CFrame.new(entry.x, entry.y, entry.z) * CFrame.Angles(0, math.rad(entry.yaw), 0)
		local targetParent: Instance = if entry.destructible then destructibles else dressing
		local placed = cloneProp(templates, entry.model, cf, targetParent, entry.collide)
		if placed then
			if entry.model == "Gothic_Pointed_Arch" then
				addArchPierColliders(placed, cf)
			elseif entry.model == "Obelisk_Runic" then
				styleObeliskGlow(placed)
			end
			if entry.destructible then
				placed:SetAttribute(Attr.Map.Destructible, true)
				placed:SetAttribute(Attr.Map.DestructibleKind, entry.destructible)
				if entry.destructible == "chest" then
					placed:SetAttribute(Attr.Map.ChestOpened, false)
				end
			end
		end
	end
end

local function ensureFolders(rootModel: Model): (Folder, Folder)
	local existing = rootModel:FindFirstChild(DRESSING_FOLDER)
	if existing then
		existing:Destroy()
	end
	local dressing = Instance.new("Folder")
	dressing.Name = DRESSING_FOLDER
	dressing.Parent = rootModel

	local destructibles = Instance.new("Folder")
	destructibles.Name = DESTRUCTIBLES_FOLDER
	destructibles.Parent = dressing
	return dressing, destructibles
end

--=============================================================================
-- Interactive destructible shattering & hinged chest opening
--=============================================================================

local function animateChestOpen(chest: Model)
	local lid = chest:FindFirstChild("Loot_Chest_Lid", true)
	if not lid or not lid:IsA("BasePart") then
		return
	end
	local basePivot = lid:GetPivot()
	local targetRad = math.rad(CHEST_OPEN_DEGREES)
	task.spawn(function()
		local elapsed = 0
		while elapsed < CHEST_OPEN_SECONDS and lid.Parent do
			elapsed += RunService.Heartbeat:Wait()
			local alpha = math.clamp(elapsed / CHEST_OPEN_SECONDS, 0, 1)
			-- Smooth cubic ease-out so the iron-banded lid springs open with weight.
			local eased = 1 - (1 - alpha) ^ 3
			lid:PivotTo(basePivot * CFrame.Angles(targetRad * eased, 0, 0))
		end
		if lid.Parent then
			lid:PivotTo(basePivot * CFrame.Angles(targetRad, 0, 0))
		end
	end)
end

local function shatterProp(prop: Model, kind: string, dressing: Folder)
	local spec = BROKEN_REPLACEMENTS[kind]
	local templates = propTemplates()
	local pivot = prop:GetPivot()
	local pos = pivot.Position

	prop:SetAttribute(Attr.Map.Destructible, false)
	prop:Destroy()

	if spec and templates then
		cloneProp(templates, spec.broken, pivot, dressing, false)
		local fragCf = pivot * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
		cloneProp(templates, spec.fragments, fragCf, dressing, false)
		Remotes.CombatSfx:FireAllClients(spec.sfx, pos)
	end
end

local function findActiveDressing(world: Instance): (Folder?, Folder?)
	for _, child in ipairs(world:GetChildren()) do
		if
			child:IsA("Model")
			and (child:GetAttribute(Attr.Map.IsArenaModel) == true or child:GetAttribute(Attr.Map.IsHubModel) == true)
		then
			local dressing = child:FindFirstChild(DRESSING_FOLDER)
			if dressing and dressing:IsA("Folder") then
				local destructibles = dressing:FindFirstChild(DESTRUCTIBLES_FOLDER)
				if destructibles and destructibles:IsA("Folder") then
					return dressing, destructibles
				end
			end
		end
	end
	return nil, nil
end

--=============================================================================
-- Public API
--=============================================================================

-- The Lobby emblem (assets/lobby-emblem.png, made in VectorCraft) on the generator-owned
-- `LobbyEmblem` plate. Until `make sync-assets` (or the staging publish) uploads the PNG its id is 0
-- and the decal stays blank, leaving the dais's carved sigils showing.
local LOBBY_EMBLEM_FILE = "lobby-emblem.png"

local function applyLobbyEmblem(hub: Model)
	local id = Assets.id(LOBBY_EMBLEM_FILE)
	local plate = hub:FindFirstChild("LobbyEmblem", true)
	local decal = plate and plate:FindFirstChild("Emblem")
	if id > 0 and decal and decal:IsA("Decal") then
		decal.Texture = `rbxassetid://{id}`
	end
end

function ArenaDressing.dressHub(hub: Model)
	local dressing, destructibles = ensureFolders(hub)
	mountPropList(hub, HUB_PROPS, dressing, destructibles)
	applyLobbyEmblem(hub)
end

-- Legacy `ComplexArena` perimeter braziers replaced by NW Crypt / NE Reliquary Chests, plus the
-- old black `GothicPinnacle` pillar blocks replaced by `Mourner_Statue` & crouched Gargoyles.
local REPLACED_LEGACY_PREFIXES = { "BrazierNaveNW", "BrazierNaveNE", "GothicPinnacle" }

local function clearConflictingLegacyProps(arena: Model)
	for _, desc in ipairs(arena:GetDescendants()) do
		for _, prefix in ipairs(REPLACED_LEGACY_PREFIXES) do
			if desc.Name:sub(1, #prefix) == prefix then
				desc:Destroy()
				break
			end
		end
	end
end

-- Invisible full-height anti-climb collider sealing the NW fenced sarcophagus crypt so players
-- cannot walk, dash, or jump inside the iron fence enclosure.
local function addCryptEnclosureHull(arena: Model, dressing: Folder)
	local hull = Instance.new("Part")
	hull.Name = "CryptFenceHull"
	hull.Anchored = true
	hull.CanCollide = true
	hull.CanQuery = true
	hull.CanTouch = true
	hull.CastShadow = false
	hull.Transparency = 1
	hull.Size = Vector3.new(27.6, 40, 15.6)
	hull.CFrame = arena:GetPivot() * CFrame.new(-46.0, 20, -82.2)
	hull.Parent = dressing
end

function ArenaDressing.dressArena(arena: Model, arenaName: string)
	clearConflictingLegacyProps(arena)
	local dressing, destructibles = ensureFolders(arena)
	addCryptEnclosureHull(arena, dressing)
	mountPropList(arena, ARENA_SHARED_PROPS, dressing, destructibles)
	local variant = ARENA_VARIANT_PROPS[arenaName]
	if variant then
		mountPropList(arena, variant, dressing, destructibles)
	end
end

-- Breaks any intact destructible props (or pops open articulated chests) intersecting a player
-- melee swing or ability volume. Returns the number of props triggered.
function ArenaDressing.tryBreakInVolume(
	world: Instance,
	player: Player,
	origin: Vector3,
	volume: Melee.HitboxVolume
): number
	local dressing, destructibles = findActiveDressing(world)
	if not dressing or not destructibles then
		return 0
	end
	local triggered = 0
	local firstPos: Vector3? = nil
	for _, child in ipairs(destructibles:GetChildren()) do
		if not child:IsA("Model") or child:GetAttribute(Attr.Map.Destructible) ~= true then
			continue
		end
		local pos = child:GetPivot().Position
		if not Melee.inHitbox(volume, origin, pos, PROP_HIT_RADIUS) then
			continue
		end
		local kind = child:GetAttribute(Attr.Map.DestructibleKind)
		if kind == "chest" then
			if child:GetAttribute(Attr.Map.ChestOpened) ~= true then
				child:SetAttribute(Attr.Map.ChestOpened, true)
				child:SetAttribute(Attr.Map.Destructible, false)
				animateChestOpen(child)
				Remotes.CombatSfx:FireAllClients("dropBuff", pos)
				firstPos = firstPos or pos
				triggered += 1
			end
		elseif type(kind) == "string" and BROKEN_REPLACEMENTS[kind] then
			shatterProp(child, kind, dressing)
			firstPos = firstPos or pos
			triggered += 1
		end
	end
	if triggered > 0 and firstPos then
		Remotes.CombatVfx:FireClient(player, "hitConfirm", "light", firstPos, false, false)
	end
	return triggered
end

return ArenaDressing
