--!strict
-- Style Rank (plans/gdd/systems.md "Rango de Estilo", roadmap CD-04). The pure rules are
-- shared/features/style/StyleRank.luau; the server half is server/features/style/StyleService.
local Config = {}

Config.STYLE_LETTERS = { "D", "C", "B", "A", "S", "SS", "SSS" }
-- Points needed to reach each letter, in `STYLE_LETTERS` order.
Config.STYLE_THRESHOLDS = { 0, 100, 250, 450, 700, 1000, 1400 }
-- The meter never climbs past the SSS threshold plus this, so falling out of SSS is never far.
Config.STYLE_POINTS_CAP_ABOVE_TOP = 200

-- Points per event. `teamCombo` is a bonus added on top of the hit that earned it.
Config.STYLE_POINTS = {
	hit = 10,
	finisher = 20,
	heavy = 35,
	ability = 30,
	parry = 60,
	perfectDodge = 60,
	armorBreak = 80,
	coupDeGrace = 70,
	teamCombo = 15,
} :: { [string]: number }

-- The last N actions are remembered; repeating one of them earns this fraction of its points.
Config.STYLE_REPEAT_MEMORY = 4
Config.STYLE_REPEAT_FACTOR = 0.25

Config.STYLE_DECAY_DELAY = 2
Config.STYLE_DECAY_PER_SECOND = 40
Config.STYLE_HIT_PENALTY_RANKS = 2

-- From this letter (index into `STYLE_LETTERS`), a kill's drop chance rises by `STYLE_DROP_BONUS`.
Config.STYLE_DROP_BONUS_FROM = 5
Config.STYLE_DROP_BONUS = 0.10

-- How often the server decays the meter and republishes it.
Config.STYLE_TICK_SECONDS = 0.25
-- A hit on an enemy another player put in hitstun within this window is a team combo.
Config.STYLE_TEAM_COMBO_WINDOW = 1.5

return Config
