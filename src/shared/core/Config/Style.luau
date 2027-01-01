--!strict
-- Style Rank (plans/gdd/systems.md "Rango de Estilo", roadmap CD-04). The pure rules are
-- shared/features/style/StyleRank.luau; the server half is server/features/style/StyleService.
local Config = {}

Config.STYLE_LETTERS = { "D", "C", "B", "A", "S", "SS", "SSS" }
-- In the same order: cold at D and hot at SSS.
Config.STYLE_LETTER_COLORS = {
	Color3.fromRGB(150, 156, 170),
	Color3.fromRGB(110, 190, 255),
	Color3.fromRGB(90, 225, 170),
	Color3.fromRGB(255, 214, 80),
	Color3.fromRGB(255, 150, 50),
	Color3.fromRGB(255, 80, 70),
	Color3.fromRGB(255, 60, 200),
}
-- Points needed to reach each letter, in `STYLE_LETTERS` order. Tuned after playtest feedback
-- (letters climbed too slowly and fell too fast): one clean 3-hit combo plus a heavy reaches C,
-- and S asks for a varied fight rather than a long one.
Config.STYLE_THRESHOLDS = { 0, 50, 130, 240, 380, 560, 780 }
-- The meter never climbs past the SSS threshold plus this, so falling out of SSS is never far.
Config.STYLE_POINTS_CAP_ABOVE_TOP = 150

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
Config.STYLE_REPEAT_MEMORY = 3
Config.STYLE_REPEAT_FACTOR = 0.5

-- Idle for the delay, the meter drains at this rate. At 12/s a whole letter takes 7-18 s of doing
-- nothing to lose, so a breather between waves costs a little, not everything.
Config.STYLE_DECAY_DELAY = 4
Config.STYLE_DECAY_PER_SECOND = 12
Config.STYLE_HIT_PENALTY_RANKS = 2

-- From this letter (index into `STYLE_LETTERS`), a kill's drop chance rises by `STYLE_DROP_BONUS`.
Config.STYLE_DROP_BONUS_FROM = 5
Config.STYLE_DROP_BONUS = 0.10

-- How often the server decays the meter and republishes it.
Config.STYLE_TICK_SECONDS = 0.25
-- A hit on an enemy another player put in hitstun within this window is a team combo.
Config.STYLE_TEAM_COMBO_WINDOW = 1.5

-- Sobrecarga (plans/gdd/systems.md "Sobrecarga", roadmap CD-08), a passive card. The meter fills
-- from style points while the card is owned: `OVERCHARGE_METER_POINTS` at D, faster per letter.
Config.OVERCHARGE_METER_POINTS = 400
Config.OVERCHARGE_RANK_STEP = 0.15
Config.OVERCHARGE_SECONDS = 8
-- Each ability level above 1 fills the meter this much faster and adds this many seconds of burst.
Config.OVERCHARGE_LEVEL_METER_STEP = 0.15
Config.OVERCHARGE_LEVEL_SECONDS_STEP = 1
Config.OVERCHARGE_DAMAGE_MULT = 1.3
Config.OVERCHARGE_SPEED_MULT = 1.2
Config.OVERCHARGE_REGEN = 3
-- Two or more players activating within this window all get the extra damage bonus.
Config.OVERCHARGE_SYNC_WINDOW = 2
Config.OVERCHARGE_SYNC_BONUS = 0.15

return Config
