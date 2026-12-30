--!strict
--[[
	Pure rules for the Sobrecarga (plans/gdd/systems.md "Sobrecarga", roadmap CD-08): how much
	meter a style award fills, whether a burst is live, the damage and speed it gives, and the
	Sobrecarga Sincronizada bonus. The server owns the meter (StyleService) and the burst
	(CombatService/CombatOvercharge); both ask these.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Overcharge = {}

local function levelsAbove(level: number): number
	return math.max(level, 1) - 1
end

-- Meter (0..1) gained from `points` of style earned at letter `rank`, by the ability at `level`.
function Overcharge.gain(points: number, rank: number, level: number): number
	if points <= 0 then
		return 0
	end
	local scale = 1 + Config.OVERCHARGE_RANK_STEP * (math.max(rank, 1) - 1)
	local levelScale = 1 + Config.OVERCHARGE_LEVEL_METER_STEP * levelsAbove(level)
	return points * scale * levelScale / Config.OVERCHARGE_METER_POINTS
end

-- How long a burst lasts at `level`.
function Overcharge.seconds(level: number): number
	return Config.OVERCHARGE_SECONDS + Config.OVERCHARGE_LEVEL_SECONDS_STEP * levelsAbove(level)
end

function Overcharge.isActive(untilAt: any, now: number): boolean
	return type(untilAt) == "number" and now < untilAt
end

function Overcharge.damageMult(untilAt: any, bonus: any, now: number): number
	if not Overcharge.isActive(untilAt, now) then
		return 1
	end
	return Config.OVERCHARGE_DAMAGE_MULT + (if type(bonus) == "number" then bonus else 0)
end

function Overcharge.speedMult(untilAt: any, now: number): number
	return if Overcharge.isActive(untilAt, now) then Config.OVERCHARGE_SPEED_MULT else 1
end

-- True when another activation landed within the sync window of `at`.
function Overcharge.isSynced(at: number, others: { number }): boolean
	for _, other in ipairs(others) do
		if math.abs(at - other) <= Config.OVERCHARGE_SYNC_WINDOW then
			return true
		end
	end
	return false
end

function Overcharge.selfTest()
	assert(Overcharge.gain(0, 7, 1) == 0, "no points, no meter")
	assert(
		math.abs(Overcharge.gain(Config.OVERCHARGE_METER_POINTS, 1, 1) - 1) < 1e-9,
		"a full meter of points at D fills it"
	)
	assert(Overcharge.gain(100, 5, 1) > Overcharge.gain(100, 1, 1), "higher letters fill faster")
	local perLevel = 1 + Config.OVERCHARGE_LEVEL_METER_STEP
	assert(
		math.abs(Overcharge.gain(100, 1, 2) - Overcharge.gain(100, 1, 1) * perLevel) < 1e-9,
		"each level fills faster"
	)
	assert(Overcharge.gain(100, 1, 0) == Overcharge.gain(100, 1, 1), "a level below 1 counts as 1")
	assert(Overcharge.seconds(1) == Config.OVERCHARGE_SECONDS, "level 1 is the base burst")
	assert(
		Overcharge.seconds(4) == Config.OVERCHARGE_SECONDS + 3 * Config.OVERCHARGE_LEVEL_SECONDS_STEP,
		"each level lengthens the burst"
	)
	assert(Overcharge.isActive(10, 9.9) and not Overcharge.isActive(10, 10), "live until the end time")
	assert(not Overcharge.isActive(nil, 0), "never activated is not live")
	assert(Overcharge.damageMult(10, 0, 5) == Config.OVERCHARGE_DAMAGE_MULT, "live burst multiplies damage")
	assert(Overcharge.damageMult(10, Config.OVERCHARGE_SYNC_BONUS, 5) > Config.OVERCHARGE_DAMAGE_MULT, "sync adds")
	assert(Overcharge.damageMult(10, 0.15, 11) == 1 and Overcharge.speedMult(10, 11) == 1, "expired burst does nothing")
	assert(Overcharge.isSynced(10, { 11.5 }) and not Overcharge.isSynced(10, { 13 }), "the sync window")
	assert(not Overcharge.isSynced(10, {}), "alone is not synced")
end

return Overcharge
