-- Five-floor randomized room encounter pools for the Horizontal Slice (plans/gdd/content.md,
-- plans/roadmap.md HS-12). Floor 1 is a 5-room warm-up with no boss; Floors 2..5 draw 4 random
-- rooms from their floor pool (zero back-to-back repeats) and lock Room 5 to Oh, My, Gon, and
-- 2-phase OhMyGon respectively.
local Config = {}

export type RoomPoolEntry = {
	id: string,
	name: string,
	arena: string,
	isBossRoom: boolean?,
	bossKind: string?,
	waves: { { [string]: number } },
}

export type FloorDef = {
	floor: number,
	name: string,
	pool: { RoomPoolEntry },
	bossRoom: RoomPoolEntry?,
}

Config.MAX_ACTIVE_ENEMIES = 32

Config.FLOORS = {
	-- Floor 1: Warm-up cathedral atrium (5 normal rooms, no boss). Introduces core & Gothic specialist squads gradually.
	[1] = {
		floor = 1,
		name = "ATRIO DE CENIZA",
		pool = {
			{
				id = "f1_intake",
				name = "PORTAL NORTE",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, hound = 3 },
					{ melee = 4, ranged = 2, preacher = 1 },
				},
			},
			{
				id = "f1_coolant",
				name = "CLAUSTRO HELADO",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, ranged = 2, exploder = 1 },
					{ melee = 3, ranged = 2, area = 1, gargoyle = 1 },
				},
			},
			{
				id = "f1_conduit",
				name = "GALERÍA DE CADENAS",
				arena = "ComplexArenaCorridor",
				waves = {
					{ melee = 3, ranged = 2, hound = 3 },
					{ melee = 3, ranged = 2, contact = 1, jailer = 1 },
				},
			},
			{
				id = "f1_turbine",
				name = "CÁMARA DE CAMPANAS",
				arena = "ComplexArenaReactor",
				waves = {
					{ melee = 3, exploder = 2, preacher = 1 },
					{ melee = 3, ranged = 2, area = 1, inquisitor = 1 },
				},
			},
			{
				id = "f1_staging",
				name = "NAVE DE VIGILIA",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 4 },
					{ melee = 3, ranged = 2, area = 1, contact = 1, gargoyle = 1 },
				},
			},
			{
				id = "f1_relay",
				name = "CRUCE DE RELIQUIAS",
				arena = "ComplexArenaCross",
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
		name = "FORJA DEL VERDUGO",
		pool = {
			{
				id = "f2_smelter",
				name = "HORNOS DE SANGRE",
				arena = "ComplexArenaReactor",
				waves = {
					{ melee = 3, ranged = 2, area = 1, exploder = 1, jailer = 1 },
					{ melee = 3, ranged = 2, frostKnight = 1, preacher = 1 },
				},
			},
			{
				id = "f2_press",
				name = "YUNQUE DE HIERRO",
				arena = "ComplexArenaCorridor",
				waves = {
					{ melee = 3, ranged = 2, hound = 4, contact = 1 },
					{ melee = 3, ranged = 2, area = 1, grabber = 1, gargoyle = 1 },
				},
			},
			{
				id = "f2_forge",
				name = "CRISOL PROFANO",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, jailer = 1 },
					{ melee = 3, ranged = 2, frostKnight = 1, inquisitor = 1, necromancer = 1 },
				},
			},
			{
				id = "f2_slag",
				name = "FOSO DE BRASAS",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, area = 1, contact = 1, gargoyle = 2 },
					{ melee = 3, ranged = 2, exploder = 1, preacher = 1, grabber = 1 },
				},
			},
			{
				id = "f2_anvil",
				name = "ANTESALA DE OH",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, hound = 3, jailer = 1, preacher = 1 },
					{ melee = 3, ranged = 2, area = 1, contact = 1, inquisitor = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f2_boss_oh",
			name = "TRONO DE OH",
			arena = "ComplexArenaVault",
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
		name = "TORRE DEL ECLIPSE",
		pool = {
			{
				id = "f3_coil",
				name = "RELICARIO DEL RAYO",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, ranged = 2, contact = 2, gargoyle = 2 },
					{ melee = 3, ranged = 2, contact = 2, preacher = 1, inquisitor = 1 },
				},
			},
			{
				id = "f3_cryo",
				name = "CRIPTA LUNAR",
				arena = "ComplexArenaCorridor",
				waves = {
					{ melee = 3, ranged = 2, frostKnight = 1, inquisitor = 1 },
					{ melee = 3, ranged = 2, contact = 2, necromancer = 1, grabber = 1 },
				},
			},
			{
				id = "f3_capacitor",
				name = "NAVE DE LA TORMENTA",
				arena = "ComplexArenaReactor",
				waves = {
					{ melee = 3, area = 1, contact = 2, gargoyle = 2 },
					{ melee = 3, ranged = 2, frostKnight = 1, necromancer = 1, contact = 2 },
				},
			},
			{
				id = "f3_switchyard",
				name = "GALERÍA ESPECTRAL",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, inquisitor = 2, exploder = 2 },
					{ melee = 3, ranged = 2, area = 1, contact = 2, jailer = 1, grabber = 1 },
				},
			},
			{
				id = "f3_prism",
				name = "PUENTE DE SOMBRAS",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, ranged = 3, gargoyle = 2, preacher = 1 },
					{ melee = 3, ranged = 2, hound = 4, contact = 1, inquisitor = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f3_boss_my",
			name = "CAPILLA DE MY",
			arena = "ComplexArenaCross",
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
		name = "CATACUMBAS DE LA PLAGA",
		pool = {
			{
				id = "f4_vat",
				name = "OSARIO SÉPTICO",
				arena = "ComplexArenaReactor",
				waves = {
					{ melee = 3, ranged = 2, area = 2, necromancer = 1, jailer = 1 },
					{ melee = 3, ranged = 2, area = 2, frostKnight = 1, gargoyle = 2, grabber = 1 },
				},
			},
			{
				id = "f4_silo",
				name = "FOSO DE ALQUIMIA",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, area = 2, hound = 4, inquisitor = 1, necromancer = 1 },
					{ melee = 3, ranged = 2, area = 2, exploder = 2, frostKnight = 1, grabber = 1 },
				},
			},
			{
				id = "f4_quarantine",
				name = "CRIPTA DE CUARENTENA",
				arena = "ComplexArenaCorridor",
				waves = {
					{ melee = 3, ranged = 2, area = 2, preacher = 2 },
					{ melee = 3, ranged = 2, exploder = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f4_purge",
				name = "CÁMARA DE PURGA",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, gargoyle = 2, contact = 2 },
					{ melee = 3, ranged = 2, area = 2, jailer = 2, grabber = 1 },
				},
			},
			{
				id = "f4_lock",
				name = "UMBRAL DE GON",
				arena = "ComplexArenaVault",
				waves = {
					{ melee = 3, ranged = 2, area = 2, preacher = 1, hound = 4, grabber = 1 },
					{ melee = 3, ranged = 2, exploder = 2, area = 2, gargoyle = 2, jailer = 1, grabber = 1 },
				},
			},
		},
		bossRoom = {
			id = "f4_boss_gon",
			name = "ALTAR DE GON",
			arena = "ComplexArenaReactor",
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
		name = "SANCTUM PROFANO",
		pool = {
			{
				id = "f5_breach",
				name = "BRECHA CARMESÍ",
				arena = "ComplexArena",
				waves = {
					{ melee = 3, ranged = 2, area = 2, frostKnight = 1, gargoyle = 2, grabber = 1 },
					{ melee = 3, ranged = 2, exploder = 2, jailer = 2, necromancer = 1, grabber = 1 },
				},
			},
			{
				id = "f5_nexus",
				name = "NEXO DEL ECLIPSE",
				arena = "ComplexArenaCross",
				waves = {
					{ melee = 3, ranged = 3, hound = 4, frostKnight = 1, necromancer = 1 },
					{ melee = 3, ranged = 2, exploder = 2, area = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f5_gauntlet",
				name = "NAVE DE LOS CAÍDOS",
				arena = "ComplexArenaCorridor",
				waves = {
					{ melee = 4, ranged = 2, exploder = 2, jailer = 2, contact = 2 },
					{ melee = 3, ranged = 2, area = 2, preacher = 2, inquisitor = 2, grabber = 1 },
				},
			},
			{
				id = "f5_overdrive",
				name = "ALTAR DE CENIZA",
				arena = "ComplexArenaReactor",
				waves = {
					{ melee = 3, ranged = 2, exploder = 2, hound = 4, contact = 1, jailer = 1, grabber = 1 },
					{ melee = 3, ranged = 3, area = 2, gargoyle = 2, preacher = 1, contact = 2, grabber = 1 },
				},
			},
			{
				id = "f5_sanctum",
				name = "UMBRAL DE OHMYGON",
				arena = "ComplexArenaVault",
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
			name = "SANCTUM DE OHMYGON",
			arena = "ComplexArenaVault",
			isBossRoom = true,
			bossKind = "bossOhMyGon",
			waves = {
				{ bossOhMyGon = 1 },
			},
		},
	},
} :: { [number]: FloorDef }

return Config
