--!strict
--[[
	When a Hazaña is met, and what meeting it changes in a profile (plans/gdd/progression.md, roadmap
	RP-32). Pure: who is in the run, who fell and saving are the server's. The list is `Config.FEATS`.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Feats = {}

-- What a profile knows about them.
export type Saved = { feats: { [string]: boolean }, featRevives: number }

-- What one moment gives a player.
export type Outcome = {
	earned: { Config.FeatDef },
	cenizas: number,
	-- The new counter of rescued teammates.
	featRevives: number,
	-- False when there is nothing to save.
	isChanged: boolean,
}

-- Finished runs in a row by the same players. `group` is "" with nobody or one player.
export type Streak = { group: string, runs: number }

export type FinishedRun = {
	isWon: boolean,
	difficulty: string,
	-- How many are in the run as it ends.
	present: number,
	-- Somebody was downed or died at some point of it.
	hasFallen: boolean,
	-- Runs in a row by this group, this one included.
	streak: number,
}

local REVIVES_ID = "nobody_left_behind"
local STREAK_ID = "together_again"

local BOSS_FEATS = {
	bossOh = "fall_oh",
	bossMy = "fall_my",
	bossGon = "fall_gon",
	bossOhMyGon = "fortress_purged",
} :: { [string]: string }

local BY_ID: { [string]: Config.FeatDef } = {}
for _, def in ipairs(Config.FEATS) do
	BY_ID[def.id] = def
end

local function targetOf(id: string): number
	return BY_ID[id].target or 1
end

-- The next four name the feats a moment meets, for everyone in the run at that moment.

function Feats.ofFloor(floor: number): { string }
	return if floor == 1 then { "first_descent" } else {}
end

-- `hasFallen`: somebody was downed or died since the boss's room began.
function Feats.ofBoss(boss: string, present: number, hasFallen: boolean): { string }
	local ids: { string } = {}
	if BOSS_FEATS[boss] then
		table.insert(ids, BOSS_FEATS[boss])
	end
	if present >= Config.FEAT_GROUP_MIN and not hasFallen then
		table.insert(ids, "united_edge")
	end
	return ids
end

function Feats.ofRun(run: FinishedRun): { string }
	local ids: { string } = {}
	if run.streak >= targetOf(STREAK_ID) then
		table.insert(ids, STREAK_ID)
	end
	if not run.isWon then
		return ids
	end
	if run.difficulty == "deadzone" then
		table.insert(ids, "dead_zone")
	end
	if run.present >= Config.PARTY_MAX_PLAYERS then
		table.insert(ids, "full_company")
	end
	if run.present >= Config.FEAT_GROUP_MIN and not run.hasFallen then
		table.insert(ids, "unbroken_oath")
	end
	return ids
end

-- For whoever completes the rescue.
function Feats.ofRevive(): { string }
	return { "helping_hand", REVIVES_ID }
end

-- What meeting `ids` changes for one player. What is already saved is never earned again.
function Feats.advance(saved: Saved, ids: { string }): Outcome
	local outcome: Outcome = { earned = {}, cenizas = 0, featRevives = saved.featRevives, isChanged = false }
	for _, id in ipairs(ids) do
		local isMet = not saved.feats[id]
		if isMet and id == REVIVES_ID then
			local target = targetOf(id)
			outcome.featRevives = math.min(saved.featRevives + 1, target)
			outcome.isChanged = true
			isMet = outcome.featRevives >= target
		end
		if isMet then
			table.insert(outcome.earned, BY_ID[id])
			outcome.cenizas += BY_ID[id].reward
			outcome.isChanged = true
		end
	end
	return outcome
end

-- The streak after a run finished by `userIds`. Any change in the group starts it again at 1.
function Feats.nextStreak(streak: Streak, userIds: { number }): Streak
	if #userIds < Config.FEAT_GROUP_MIN then
		return { group = "", runs = 0 }
	end
	local sorted = table.clone(userIds)
	table.sort(sorted)
	local group = table.concat(sorted, ",")
	return { group = group, runs = if group == streak.group then streak.runs + 1 else 1 }
end

-- How far a counted feat is, or nil for one that takes a single time. The runs in a row are not saved:
-- they belong to the Run's server, and leaving it starts them again.
function Feats.progress(def: Config.FeatDef, saved: Saved): number?
	local target = def.target
	if not target then
		return nil
	elseif saved.feats[def.id] then
		return target
	end
	return if def.id == REVIVES_ID then math.min(saved.featRevives, target) else 0
end

--=============================================================================
-- Self test
--=============================================================================

local function has(ids: { string }, id: string): boolean
	return table.find(ids, id) ~= nil
end

local function testCatalogue()
	local total = 0
	local badges = 0
	local seen: { [string]: boolean } = {}
	for _, def in ipairs(Config.FEATS) do
		assert(not seen[def.id], `{def.id} is listed once`)
		seen[def.id] = true
		total += def.reward
		local key = def.badgeKey
		if key then
			badges += 1
			for environment, ids in pairs(Config.ENV_IDS) do
				assert(ids[key], `ENV_IDS.{environment} has no {key}`)
			end
		end
	end
	assert(#Config.FEATS == 12 and total == 1500 and badges == 4, "12 feats, 1500 Cenizas and 4 badges")
	for _, floor in ipairs(Config.FLOORS) do
		local boss = floor.bossRoom and floor.bossRoom.bossKind
		assert(not boss or BOSS_FEATS[boss], `beating {boss} is a feat`)
	end
	-- Every id a moment can name is in the list, and every one in the list can be met.
	local met = Feats.ofRevive()
	table.move(Feats.ofFloor(1), 1, 1, #met + 1, met)
	for boss in pairs(BOSS_FEATS) do
		for _, id in ipairs(Feats.ofBoss(boss, 2, false)) do
			table.insert(met, id)
		end
	end
	for _, id in
		ipairs(Feats.ofRun({ isWon = true, difficulty = "deadzone", present = 4, hasFallen = false, streak = 3 }))
	do
		table.insert(met, id)
	end
	for _, id in ipairs(met) do
		assert(BY_ID[id], `{id} is not in Config.FEATS`)
		seen[id] = nil
	end
	assert(next(seen) == nil, `{next(seen)} can never be met`)
end

local function testMoments()
	assert(#Feats.ofFloor(2) == 0, "only the first floor is a feat")
	assert(not has(Feats.ofBoss("bossOh", 1, false), "united_edge"), "alone is not a group")
	assert(not has(Feats.ofBoss("bossOh", 2, true), "united_edge"), "nor does it count if somebody fell")
	assert(has(Feats.ofBoss("bossOh", 2, true), "fall_oh"), "but the boss itself does")

	local function finish(change: (FinishedRun) -> ()): { string }
		local run: FinishedRun = { isWon = true, difficulty = "normal", present = 2, hasFallen = false, streak = 1 }
		change(run)
		return Feats.ofRun(run)
	end
	assert(table.concat(finish(function() end), ",") == "unbroken_oath", "two win with nobody down")
	assert(#finish(function(run)
		run.hasFallen = true
	end) == 0, "one fall breaks the oath")
	assert(#finish(function(run)
		run.present = 1
	end) == 0, "and there is none alone")
	assert(not has(
		finish(function(run)
			run.present = 3
		end),
		"full_company"
	), "three are not the full company")
	local lost = finish(function(run)
		run.isWon, run.difficulty, run.present, run.streak = false, "deadzone", 4, 3
	end)
	assert(table.concat(lost, ",") == "together_again", "a lost run only counts for playing together")
end

local function testAdvance()
	local saved: Saved = { feats = { retired = true }, featRevives = 0 }
	local balance = 0
	local function rescue(): Outcome
		local outcome = Feats.advance(saved, Feats.ofRevive())
		for _, def in ipairs(outcome.earned) do
			saved.feats[def.id] = true
		end
		saved.featRevives = outcome.featRevives
		balance += outcome.cenizas
		return outcome
	end
	assert(rescue().earned[1].id == "helping_hand" and balance == 50, "the first rescue is a feat")
	for _ = 2, 24 do
		assert(#rescue().earned == 0, "the ones in between only count")
	end
	assert(saved.featRevives == 24 and rescue().earned[1].id == "nobody_left_behind", "the 25th is the other")
	local after = rescue()
	assert(not after.isChanged and after.featRevives == 25 and balance == 150, "and neither is paid again")

	local both = Feats.advance({ feats = { fall_oh = true }, featRevives = 0 }, { "fall_oh", "united_edge" })
	assert(#both.earned == 1 and both.cenizas == 100, "one already done does not stop the other")
end

local function testStreak()
	local streak: Streak = { group = "", runs = 0 }
	local function finish(userIds: { number }): number
		streak = Feats.nextStreak(streak, userIds)
		return streak.runs
	end
	assert(finish({ 1, 2 }) == 1 and finish({ 2, 1 }) == 2 and finish({ 1, 2 }) == 3, "the same group, in any order")
	assert(finish({ 1, 2, 3 }) == 1, "one more player is another group")
	assert(finish({ 1, 2 }) == 1, "and going back to the first starts again")
	assert(finish({ 1 }) == 0, "alone there is no group")
	assert(finish({ 1 }) == 0, "nor playing again")
end

local function testProgress()
	local revives, single = BY_ID[REVIVES_ID], BY_ID.fall_oh
	assert(Feats.progress(revives, { feats = {}, featRevives = 7 }) == 7, "the rescues are the saved ones")
	assert(Feats.progress(single, { feats = {}, featRevives = 7 }) == nil, "a single one has no count")
	assert(Feats.progress(BY_ID[STREAK_ID], { feats = { [STREAK_ID] = true }, featRevives = 0 }) == 3, "done is full")
end

function Feats.selfTest()
	testCatalogue()
	testMoments()
	testAdvance()
	testStreak()
	testProgress()
end

return Feats
