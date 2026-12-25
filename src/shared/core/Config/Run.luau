-- Single-floor Vertical Slice run loop (plans/gdd/loop.md, plans/roadmap.md VS-10..VS-14).
-- Five authored rooms on Floor 1 ending with Boss "Oh" in Room 5; clearing Rooms 1..4 opens the
-- North Blast Door so the player steps through manually into the next room.
local Config = {}

Config.ROOMS_PER_FLOOR = 5
-- Full 5-floor run (Floor 1 warm-up; Floors 2..5 ending with Oh, My, Gon, OhMyGon — HS-12/HS-13).
Config.FLOORS_PER_RUN = 5

-- The vote at the end of a run (docs/run.md): how long a group has to answer, and how long those who
-- stay wait for one leaver to be gone before their next run starts anyway.
Config.REPLAY_VOTE_SECONDS = 30
Config.REPLAY_DEPART_SECONDS = 20
-- How long a line of news stays up (`RunNews`). Longer than another toast: nothing else says it.
Config.RUN_NEWS_SECONDS = 8

-- North Gothic Gate doorway trigger zone (arena-local coordinates in the 180x180 ComplexArena* maps).
Config.BLAST_DOOR_TRIGGER_Z = -80
Config.BLAST_DOOR_TRIGGER_HALF_X = 13
Config.BLAST_DOOR_SLIDE_DISTANCE = 9.4
Config.BLAST_DOOR_SWING_DEG = 98
Config.BLAST_DOOR_PORTCULLIS_LIFT = 4.4
Config.BLAST_DOOR_ANIM_SECONDS = 1.15
Config.DOOR_GUIDE_ORBIT_RADIUS = 5.8
Config.DOOR_GUIDE_HIDE_DISTANCE = 11

-- Authored 5-room progression for Floor 1 (Vertical Slice). Each room holds 1..2 waves; non-boss
-- enemy counts scale with the active Difficulty tier (`Config.DIFFICULTIES`).
Config.FLOOR_ROOMS = {
	-- Room 1: Warm-up atrium — melee Centinelas then crossfire Cazadores.
	{
		name = "PORTAL NORTE",
		waves = {
			{ melee = 3 },
			{ melee = 3, ranged = 2 },
		},
	},
	-- Room 2: Crossfire, Detonantes & Artillero/Voltaico intro.
	{
		name = "CLAUSTRO HELADO",
		waves = {
			{ melee = 2, ranged = 2, exploder = 1, area = 1 },
			{ melee = 3, ranged = 2, contact = 1, area = 1 },
		},
	},
	-- Room 3: Heavy breach — introduces the Coloso alongside Voltaico & Artillero pressure.
	{
		name = "CÁMARA DE CAMPANAS",
		waves = {
			{ melee = 3, ranged = 2, exploder = 1, contact = 2 },
			{ melee = 2, ranged = 2, area = 1, grabber = 1 },
		},
	},
	-- Room 4: Pre-boss gauntlet — all 6 enemy archetypes active together before Oh's throne.
	{
		name = "ANTESALA DE OH",
		waves = {
			{ melee = 3, ranged = 2, exploder = 1, area = 2, contact = 1, grabber = 1 },
			{ melee = 3, ranged = 2, exploder = 1, area = 1, contact = 2, grabber = 1 },
		},
	},
	-- Room 5: Floor Boss — Oh (first part of OhMyGon).
	{
		name = "TRONO DE OH",
		isBossRoom = true,
		waves = {
			{ bossOh = 1 },
		},
	},
} :: { { name: string, isBossRoom: boolean?, waves: { { [string]: number } } } }

return Config
