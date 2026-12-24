--!strict
--[[
	Pure rules for the Style Rank (plans/gdd/systems.md "Rango de Estilo", roadmap CD-04): points
	per event with a penalty for repeating a recent action, decay while idle, the two-letter drop
	when hit, the time-weighted average letter for RunResult, the squad letter, and the drop bonus.

	Pure, with the clock passed in, so `make test` asserts every rule offline. The server half that
	owns one state per player is server/features/style/StyleService.luau.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local StyleRank = {}

export type State = {
	points: number,
	-- The last `STYLE_REPEAT_MEMORY` action keys, newest last.
	recent: { string },
	lastGainAt: number,
	lastTickAt: number,
	-- Rank index integrated over time, for the average letter.
	rankTime: number,
	elapsed: number,
	best: number,
}

function StyleRank.initial(now: number): State
	return { points = 0, recent = {}, lastGainAt = now, lastTickAt = now, rankTime = 0, elapsed = 0, best = 1 }
end

-- Letter index (1 = D .. 7 = SSS) for `points`.
function StyleRank.rankOf(points: number): number
	local thresholds = Config.STYLE_THRESHOLDS
	local rank = 1
	for i, threshold in ipairs(thresholds) do
		if points >= threshold then
			rank = i
		end
	end
	return rank
end

function StyleRank.letter(rank: number): string
	local letters = Config.STYLE_LETTERS
	return letters[math.clamp(math.round(rank), 1, #letters)]
end

-- Progress (0..1) from the current letter's threshold to the next; 1 at SSS.
function StyleRank.meter(points: number): number
	local thresholds = Config.STYLE_THRESHOLDS
	local rank = StyleRank.rankOf(points)
	local nextThreshold = thresholds[rank + 1]
	if not nextThreshold then
		return 1
	end
	local base = thresholds[rank]
	return math.clamp((points - base) / (nextThreshold - base), 0, 1)
end

local function maxPoints(): number
	local thresholds = Config.STYLE_THRESHOLDS
	return thresholds[#thresholds] + Config.STYLE_POINTS_CAP_ABOVE_TOP
end

-- Decays the meter for the time since the last tick and integrates the letter over that time.
-- Call before reading or changing a state, with a clock that never goes backwards.
function StyleRank.tick(state: State, now: number)
	local dt = math.max(now - state.lastTickAt, 0)
	if dt <= 0 then
		return
	end
	state.rankTime += StyleRank.rankOf(state.points) * dt
	state.elapsed += dt
	local decayFrom = math.max(state.lastTickAt, state.lastGainAt + Config.STYLE_DECAY_DELAY)
	local decayTime = math.max(now - decayFrom, 0)
	if decayTime > 0 then
		state.points = math.max(state.points - Config.STYLE_DECAY_PER_SECOND * decayTime, 0)
	end
	state.lastTickAt = now
end

-- Awards `event` (a `Config.STYLE_POINTS` key). `key` names the action for the repeat penalty —
-- the combo's hit 1 and hit 2 are different actions, two Torbellinos in a row are the same one;
-- it defaults to the event. `gainMult` scales the points (1 when absent). Returns the points earned.
function StyleRank.award(state: State, event: string, now: number, key: string?, gainMult: number?): number
	local base = Config.STYLE_POINTS[event]
	if not base then
		return 0
	end
	StyleRank.tick(state, now)
	local action = key or event
	local repeated = table.find(state.recent, action) ~= nil
	local gained = (if repeated then base * Config.STYLE_REPEAT_FACTOR else base) * (gainMult or 1)
	state.points = math.min(state.points + gained, maxPoints())
	state.lastGainAt = now
	table.insert(state.recent, action)
	while #state.recent > Config.STYLE_REPEAT_MEMORY do
		table.remove(state.recent, 1)
	end
	state.best = math.max(state.best, StyleRank.rankOf(state.points))
	return gained
end

-- Taking damage drops the letter by `STYLE_HIT_PENALTY_RANKS`, to the bottom of that letter.
function StyleRank.hurt(state: State, now: number)
	StyleRank.tick(state, now)
	local rank = StyleRank.rankOf(state.points)
	local dropped = math.max(rank - Config.STYLE_HIT_PENALTY_RANKS, 1)
	state.points = if dropped <= 1 then 0 else Config.STYLE_THRESHOLDS[dropped]
	table.clear(state.recent)
end

-- The time-weighted average letter index (1 when nothing has elapsed).
function StyleRank.average(state: State): number
	if state.elapsed <= 0 then
		return 1
	end
	return state.rankTime / state.elapsed
end

-- The squad letter: the rounded mean of the players' letter indices (1 with nobody).
function StyleRank.squad(ranks: { number }): number
	if #ranks == 0 then
		return 1
	end
	local sum = 0
	for _, rank in ipairs(ranks) do
		sum += rank
	end
	return math.clamp(math.round(sum / #ranks), 1, #Config.STYLE_LETTERS)
end

-- Extra drop chance for a kill made at letter `rank`.
function StyleRank.dropBonus(rank: number?): number
	if rank and rank >= Config.STYLE_DROP_BONUS_FROM then
		return Config.STYLE_DROP_BONUS
	end
	return 0
end

--=============================================================================
-- Self test
--=============================================================================

local function testLettersAndMeter()
	local th = Config.STYLE_THRESHOLDS
	assert(#th == #Config.STYLE_LETTERS, "a threshold per letter")
	assert(StyleRank.rankOf(0) == 1 and StyleRank.letter(1) == "D", "start at D")
	assert(StyleRank.rankOf(th[2] - 1) == 1 and StyleRank.rankOf(th[2]) == 2, "C at its threshold")
	assert(StyleRank.letter(StyleRank.rankOf(th[#th])) == "SSS", "SSS at the top threshold")
	assert(math.abs(StyleRank.meter((th[2] + th[3]) / 2) - 0.5) < 1e-9, "halfway from C to B")
	assert(StyleRank.meter(th[#th] * 10) == 1, "the meter is full at SSS")
	-- The balance the thresholds were tuned for: a clean combo plus a heavy reaches C.
	local P = Config.STYLE_POINTS
	assert(P.hit * 2 + P.finisher + P.heavy >= th[2], "combo + heavy reaches C")
end

local function testAwardRepeatAndDecay()
	local P = Config.STYLE_POINTS
	local s = StyleRank.initial(0)
	assert(StyleRank.award(s, "hit", 0, "combo1") == P.hit, "a fresh action earns full points")
	assert(StyleRank.award(s, "hit", 0.3, "combo2") == P.hit, "the next combo hit is a different action")
	assert(StyleRank.award(s, "hit", 0.6, "combo1") == P.hit * Config.STYLE_REPEAT_FACTOR, "a recent repeat earns less")
	assert(StyleRank.award(s, "unknown", 0.7) == 0, "unknown events earn nothing")
	for i = 1, Config.STYLE_REPEAT_MEMORY do
		StyleRank.award(s, "ability", 1 + i * 0.1, `distinct{i}`)
	end
	assert(StyleRank.award(s, "hit", 1.6, "combo1") == P.hit, "an action older than the memory is fresh again")

	local boosted = StyleRank.initial(0)
	local gained = StyleRank.award(boosted, "hit", 0, "combo1", 1.08)
	assert(math.abs(gained - P.hit * 1.08) < 1e-9 and boosted.points == gained, "a gain bonus earns 8% more")
	local again = StyleRank.award(boosted, "hit", 0.1, "combo1", 1.08)
	assert(math.abs(again - P.hit * Config.STYLE_REPEAT_FACTOR * 1.08) < 1e-9, "a repeat's points too")

	local d = StyleRank.initial(0)
	StyleRank.award(d, "armorBreak", 0)
	StyleRank.tick(d, Config.STYLE_DECAY_DELAY)
	assert(d.points == P.armorBreak, "no decay inside the delay")
	StyleRank.tick(d, Config.STYLE_DECAY_DELAY + 1)
	assert(d.points == P.armorBreak - Config.STYLE_DECAY_PER_SECOND, "decays per second after the delay")
	StyleRank.tick(d, 1000)
	assert(d.points == 0, "decay stops at zero")

	local cap = StyleRank.initial(0)
	for i = 1, 60 do
		StyleRank.award(cap, "armorBreak", i * 0.01, `k{i}`)
	end
	local th = Config.STYLE_THRESHOLDS
	assert(cap.points == th[#th] + Config.STYLE_POINTS_CAP_ABOVE_TOP, "capped")
	assert(cap.best == #Config.STYLE_LETTERS, "best remembers SSS")
end

local function testHurtAverageSquadDrops()
	local th = Config.STYLE_THRESHOLDS
	local s = StyleRank.initial(0)
	s.points = th[5] + 10 -- S
	StyleRank.hurt(s, 0)
	assert(StyleRank.letter(StyleRank.rankOf(s.points)) == "B" and s.points == th[3], "S -> B at B's floor")
	s.points = th[2] + 10 -- C
	StyleRank.hurt(s, 0)
	assert(s.points == 0, "below B, a hit drops to D")

	local a = StyleRank.initial(0)
	StyleRank.tick(a, 10) -- 10 s at D
	a.points = th[5]
	a.lastGainAt = 10
	StyleRank.tick(a, 11) -- 1 s at S, inside the decay delay
	assert(math.abs(StyleRank.average(a) - (10 * 1 + 1 * 5) / 11) < 1e-9, "average is weighted by time")
	assert(StyleRank.average(StyleRank.initial(0)) == 1, "no time, D")

	assert(StyleRank.squad({ 5, 3, 1 }) == 3, "squad is the rounded mean")
	assert(StyleRank.squad({}) == 1, "no players, D")
	assert(StyleRank.dropBonus(5) == Config.STYLE_DROP_BONUS and StyleRank.dropBonus(4) == 0, "drop bonus from S")
	assert(StyleRank.dropBonus(nil) == 0, "no killer, no bonus")
end

function StyleRank.selfTest()
	testLettersAndMeter()
	testAwardRepeatAndDecay()
	testHurtAverageSquadDrops()
end

return StyleRank
