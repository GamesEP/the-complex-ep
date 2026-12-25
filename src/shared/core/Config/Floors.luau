-- Five-floor randomized room encounter pools for the Horizontal Slice (plans/gdd/content.md,
-- plans/roadmap.md HS-12). Floor 1 is a 5-room warm-up with no boss; Floors 2..5 draw 4 random
-- rooms from their floor pool (zero back-to-back repeats) and lock Room 5 to Oh, My, Gon, and
-- 2-phase OhMyGon respectively.
local Config = {}

export type RoomPoolEntry = {
	id: string,
	arena: string,
	isBossRoom: boolean?,
	bossKind: string?,
	waves: { { [string]: number } },
}

export type FloorDef = {
	floor: number,
	pool: { RoomPoolEntry },
	bossRoom: RoomPoolEntry?,
}

Config.MAX_ACTIVE_ENEMIES = 32

Config.FLOORS = {
	-- Floor 1: Warm-up cathedral atrium (5 normal rooms, no boss). Introduces core & Gothic specialist squads gradually.
	[1] = {
		floor = 1,
		pool = {
			{
				id = "f1_intake",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, hound = 3 },
					{ melee = 4, ranged = 2, preacher = 1 },
				},
			},
			{
				id = "f1_coolant",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, exploder = 1 },
					{ melee = 3, ranged = 2, area = 1, gargoyle = 1 },
				},
			},
			{
				id = "f1_conduit",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 3 },
					{ melee = 3, ranged = 2, contact = 1, jailer = 1 },
				},
			},
			{
				id = "f1_turbine",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, exploder = 2, preacher = 1 },
					{ melee = 3, ranged = 2, area = 1, inquisitor = 1 },
				},
			},
			{
				id = "f1_staging",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 4 },
					{ melee = 3, ranged = 2, area = 1, contact = 1, gargoyle = 1 },
				},
			},
			{
				id = "f1_relay",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, preacher = 1, contact = 1 },
					{ melee = 3, ranged = 2, exploder = 2, inquisitor = 1 },
				},
			},
		},
	},
	-- Floor 2: Executioner's Forge — introduces Coloso + Carcelero synergies and ends with Boss Oh in Room 5.
	[2] = {
		floor = 2,
		pool = {
			{
				id = "f2_smelter",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 1, exploder = 1, jailer = 1 },
					{ melee = 3, ranged = 2, frostKnight = 1, preacher = 1 },
				},
			},
			{
				id = "f2_press",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 4, contact = 1 },
					{ melee = 3, ranged = 2, area = 1, grabber = 1, gargoyle = 1 },
				},
			},
			{
				id = "f2_forge",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, jailer = 1 },
					{ melee = 3, ranged = 2, frostKnight = 1, inquisitor = 1, necromancer = 1 },
				},
			},
			{
				id = "f2_slag",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, area = 1, contact = 1, gargoyle = 2 },
					{ melee = 3, ranged = 2, exploder = 1, preacher = 1, grabber = 1 },
				},
			},
			{
				id = "f2_anvil",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 3, jailer = 1, preacher = 1 },
					{ melee = 3, ranged = 2, area = 1, contact = 1, inquisitor = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f2_boss_oh",
			arena = "ComplexArena",
			isBossRoom = true,
			bossKind = "bossOh",
			waves = {
				{ bossOh = 1 },
			},
		},
	},
	-- Floor 3: Eclipse Tower — Gárgolas, Inquisidores Sombríos, Voltaicos & Cazadores ending with Boss My.
	[3] = {
		floor = 3,
		pool = {
			{
				id = "f3_coil",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, contact = 2, gargoyle = 2 },
					{ melee = 3, ranged = 2, contact = 2, preacher = 1, inquisitor = 1 },
				},
			},
			{
				id = "f3_cryo",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, frostKnight = 1, inquisitor = 1 },
					{ melee = 3, ranged = 2, contact = 2, necromancer = 1, grabber = 1 },
				},
			},
			{
				id = "f3_capacitor",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, area = 1, contact = 2, gargoyle = 2 },
					{ melee = 3, ranged = 2, frostKnight = 1, necromancer = 1, contact = 2 },
				},
			},
			{
				id = "f3_switchyard",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, inquisitor = 2, exploder = 2 },
					{ melee = 3, ranged = 2, area = 1, contact = 2, jailer = 1, grabber = 1 },
				},
			},
			{
				id = "f3_prism",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 3, gargoyle = 2, preacher = 1 },
					{ melee = 3, ranged = 2, hound = 4, contact = 1, inquisitor = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f3_boss_my",
			arena = "ComplexArena",
			isBossRoom = true,
			bossKind = "bossMy",
			waves = {
				{ bossMy = 1 },
			},
		},
	},
	-- Floor 4: Plague Catacombs — Artilleros, Carceleros, Predicadores & Colosos ending with Boss Gon.
	[4] = {
		floor = 4,
		pool = {
			{
				id = "f4_vat",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 2, necromancer = 1, jailer = 1 },
					{ melee = 3, ranged = 2, area = 2, frostKnight = 1, gargoyle = 2, grabber = 1 },
				},
			},
			{
				id = "f4_silo",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, area = 2, hound = 4, inquisitor = 1, necromancer = 1 },
					{ melee = 3, ranged = 2, area = 2, exploder = 2, frostKnight = 1, grabber = 1 },
				},
			},
			{
				id = "f4_quarantine",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 2, preacher = 2 },
					{ melee = 3, ranged = 2, exploder = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f4_purge",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, gargoyle = 2, contact = 2 },
					{ melee = 3, ranged = 2, area = 2, jailer = 2, grabber = 1 },
				},
			},
			{
				id = "f4_lock",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 2, preacher = 1, hound = 4, grabber = 1 },
					{ melee = 3, ranged = 2, exploder = 2, area = 2, gargoyle = 2, jailer = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f4_boss_gon",
			arena = "ComplexArena",
			isBossRoom = true,
			bossKind = "bossGon",
			waves = {
				{ bossGon = 1 },
			},
		},
	},
	-- Floor 5: Profane Sanctum — full-roster Gothic gauntlets ending with 2-phase OhMyGon in Room 5.
	[5] = {
		floor = 5,
		pool = {
			{
				id = "f5_breach",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 2, frostKnight = 1, gargoyle = 2, grabber = 1 },
					{ melee = 3, ranged = 2, exploder = 2, jailer = 2, necromancer = 1, grabber = 1 },
				},
			},
			{
				id = "f5_nexus",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 3, hound = 4, frostKnight = 1, necromancer = 1 },
					{ melee = 3, ranged = 2, exploder = 2, area = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f5_gauntlet",
				arena = "ComplexArena",
				waves = {
					{ melee = 4, ranged = 2, exploder = 2, jailer = 2, contact = 2 },
					{ melee = 3, ranged = 2, area = 2, preacher = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f5_overdrive",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, hound = 4, contact = 1, jailer = 1, grabber = 1 },
					{ melee = 3, ranged = 3, area = 2, gargoyle = 2, preacher = 1, contact = 2, grabber = 1 },
				},
			},
			{
				id = "f5_sanctum",
				arena = "ComplexArena",
				waves = {
					{
						melee = 3,
						ranged = 2,
						exploder = 2,
						area = 1,
						preacher = 1,
						gargoyle = 2,
						jailer = 1,
						grabber = 1,
					},
					{ melee = 4, ranged = 2, hound = 4, inquisitor = 2, preacher = 1, jailer = 1, grabber = 2 },
				},
			},
		},
		bossRoom = {
			id = "f5_boss_ohmygon",
			arena = "ComplexArena",
			isBossRoom = true,
			bossKind = "bossOhMyGon",
			waves = {
				{ bossOhMyGon = 1 },
			},
		},
	},
} :: { [number]: FloorDef }

return Config
