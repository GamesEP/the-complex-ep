-- Combat difficulty tiers: Fácil, Normal, Difícil and Zona Muerta (extreme).
-- Scales enemy wave counts, damage, movement speed, and health; bosses (`isBoss = true`) scale
-- their stats but always remain a single boss unit.
local Config = {}

export type DifficultyDef = {
	id: string,
	color: Color3,
	countMultiplier: number,
	damageMultiplier: number,
	speedMultiplier: number,
	healthMultiplier: number,
}

Config.DEFAULT_DIFFICULTY = "normal"

Config.DIFFICULTY_ORDER = { "easy", "normal", "hard", "deadzone" }

Config.DIFFICULTIES = {
	easy = {
		id = "easy",
		color = Color3.fromRGB(68, 227, 123),
		countMultiplier = 0.72,
		damageMultiplier = 0.6,
		speedMultiplier = 0.82,
		healthMultiplier = 0.75,
	},
	normal = {
		id = "normal",
		color = Color3.fromRGB(222, 174, 72),
		countMultiplier = 1.0,
		damageMultiplier = 1.0,
		speedMultiplier = 1.0,
		healthMultiplier = 1.0,
	},
	hard = {
		id = "hard",
		color = Color3.fromRGB(255, 122, 56),
		countMultiplier = 1.35,
		damageMultiplier = 1.25,
		speedMultiplier = 1.12,
		healthMultiplier = 1.2,
	},
	deadzone = {
		id = "deadzone",
		color = Color3.fromRGB(255, 46, 76),
		countMultiplier = 1.7,
		damageMultiplier = 1.55,
		speedMultiplier = 1.22,
		healthMultiplier = 1.4,
	},
} :: { [string]: DifficultyDef }

-- Co-op scaling by active player count (1..4) per `plans/roadmap.md HS-31`.
-- Wave counts still clamp strictly to `Config.MAX_ACTIVE_ENEMIES` (32), and if a teammate leaves
-- mid-run (`HS-03`), subsequent waves & bosses automatically rescale to the remaining count.
Config.COOP_WAVE_COUNT_SCALE = {
	[1] = 1.0,
	[2] = 1.35,
	[3] = 1.7,
	[4] = 2.0,
}

Config.COOP_BOSS_HEALTH_SCALE = {
	[1] = 1.0,
	[2] = 1.65,
	[3] = 2.25,
	[4] = 2.85,
}

return Config
