--!strict
--[[
	What each moment of the game is called in Roblox's analytics, and what goes with it (docs/analytics.md).
	Pure: sending is `server/features/analytics/EventReporter`.

	A field is "Name - value", so that a chart says what it is broken down by. None may say who a player is.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local PlayEvents = {}

export type Event =
	{ kind: "funnel", funnel: string, step: number, stepName: string, fields: { string }? }
	| { kind: "custom", name: string, fields: { string } }
	| {
		kind: "economy",
		isSource: boolean,
		currency: string,
		amount: number,
		balance: number,
		transaction: string,
		sku: string,
	}

export type Source = "run" | "feat" | "trial"
export type Sink = "node" | "ability" | "perk"
-- How a run begins: after a trip from the Lobby, or by staying in the same server.
export type Way = "lobby" | "again"
export type Card = { id: string, abilityId: string?, rarity: string }

local WAYS: { [Way]: string } = { lobby = "Start - From the Lobby", again = "Start - Play again" }
local ALONE, SAME_GROUP, OTHER_GROUP = "Group - Alone", "Group - Same", "Group - Changed"
local UNKNOWN_ENEMY = "Enemy - none"

-- Roblox's limits, per experience (docs/analytics.md#the-limits).
local MAX_FIELDS = 3
local MAX_FIELD_COMBINATIONS = 8000
local MAX_STEPS = 100
local MAX_TRANSACTION_TYPES = 20
local MAX_SKUS = 100

local function difficultyField(difficulty: string): string
	return `Difficulty - {difficulty}`
end

local function lobbyStep(step: number, fields: { string }?): Event
	return {
		kind = "funnel",
		funnel = Config.ANALYTICS_LOBBY_FUNNEL,
		step = step,
		stepName = Config.ANALYTICS_LOBBY_STEPS[step],
		fields = fields,
	}
end

local function runStep(step: number, fields: { string }?): Event
	return {
		kind = "funnel",
		funnel = Config.ANALYTICS_RUN_FUNNEL,
		step = step,
		stepName = Config.ANALYTICS_RUN_STEPS[step],
		fields = fields,
	}
end

function PlayEvents.lobbyJoined(isBackFromRun: boolean): Event
	return lobbyStep(1, { if isBackFromRun then "From - A run" else "From - Outside" })
end

function PlayEvents.runLaunched(): Event
	return lobbyStep(2)
end

-- The fields go with the first step because Roblox breaks a funnel down by those of its first step only.
function PlayEvents.runStarted(difficulty: string, groupSize: number, way: Way): { Event }
	local fields = { difficultyField(difficulty), `Size - {groupSize}`, WAYS[way] }
	return {
		runStep(1, fields),
		{ kind = "custom", name = Config.ANALYTICS_EVENTS.runStarted, fields = fields },
	}
end

-- Nil for the rooms that are no step.
function PlayEvents.roomCleared(floor: number, room: number): Event?
	if room >= Config.ROOMS_PER_FLOOR then
		return runStep(2 + floor)
	end
	return if floor == 1 and room == 1 then runStep(2) else nil
end

-- Clearing it is the victory.
function PlayEvents.isLastRoom(floor: number, room: number): boolean
	return floor >= Config.FLOORS_PER_RUN and room >= Config.ROOMS_PER_FLOOR
end

-- `enemy` is the kind that downed the last player, nil if no enemy did (a fall, a reset).
function PlayEvents.runLost(floor: number, room: number, difficulty: string, enemy: string?): Event
	return {
		kind = "custom",
		name = Config.ANALYTICS_EVENTS.runLost,
		fields = {
			`Place - F{floor} R{room}`,
			difficultyField(difficulty),
			if enemy then `Enemy - {enemy}` else UNKNOWN_ENEMY,
		},
	}
end

-- Whether those who start a run now are exactly those of the last one.
local function groupField(before: { number }, now: { number }): string
	if #before ~= #now then
		return OTHER_GROUP
	end
	for _, userId in ipairs(now) do
		if not table.find(before, userId) then
			return OTHER_GROUP
		end
	end
	return if #now == 1 then ALONE else SAME_GROUP
end

-- One more run without leaving the game. `before` and `now`: who was in the last one and who is in this.
function PlayEvents.runRepeated(way: Way, before: { number }, now: { number }, difficulty: string): Event
	return {
		kind = "custom",
		name = Config.ANALYTICS_EVENTS.runRepeated,
		fields = { WAYS[way], groupField(before, now), difficultyField(difficulty) },
	}
end

function PlayEvents.productBought(product: string, place: string): Event
	return {
		kind = "custom",
		name = Config.ANALYTICS_EVENTS.productBought,
		fields = { `Product - {product}`, `Place - {place}` },
	}
end

-- One event per card, the ones passed over too: how often a card is taken means nothing without how
-- often it was offered.
function PlayEvents.cardsOffered(cards: { Card }, pickedIndex: number): { Event }
	local events: { Event } = {}
	for index, card in ipairs(cards) do
		table.insert(events, {
			kind = "custom",
			name = Config.ANALYTICS_EVENTS.cardOffered,
			fields = {
				-- An ability is one card, whether it is new or a level more.
				`Card - {card.abilityId or card.id}`,
				`Rarity - {card.rarity}`,
				if index == pickedIndex then "Choice - Taken" else "Choice - Passed",
			},
		})
	end
	return events
end

-- `sku` is the feat, or the source itself.
function PlayEvents.earned(source: Source, sku: string, amount: number, balance: number): Event
	return {
		kind = "economy",
		isSource = true,
		currency = Config.ANALYTICS_CURRENCY,
		amount = amount,
		balance = balance,
		transaction = Config.ANALYTICS_SOURCES[source],
		sku = sku,
	}
end

function PlayEvents.spent(sink: Sink, id: string, cost: number, balance: number): Event
	return {
		kind = "economy",
		isSource = false,
		currency = Config.ANALYTICS_CURRENCY,
		amount = cost,
		balance = balance,
		transaction = Config.ANALYTICS_SINKS[sink],
		sku = id,
	}
end

--=============================================================================
-- Self test
--=============================================================================

local function fieldsOf(event: Event): string
	return if event.kind == "economy" then "" else table.concat(event.fields or {}, ", ")
end

-- A whole run logs every step once and in order.
local function testRunFunnel()
	local steps: { number } = { 1 }
	for floor = 1, Config.FLOORS_PER_RUN do
		for room = 1, Config.ROOMS_PER_FLOOR do
			local event = PlayEvents.roomCleared(floor, room)
			if event and event.kind == "funnel" then
				assert(type(event.stepName) == "string", `step {event.step} has no name`)
				table.insert(steps, event.step)
			end
			local isVictory = steps[#steps] == #Config.ANALYTICS_RUN_STEPS
			assert(PlayEvents.isLastRoom(floor, room) == isVictory, "the last room, and no other, is the victory")
		end
	end
	for index, step in ipairs(steps) do
		assert(step == index, `step {step} comes in place {index}`)
	end
	assert(#steps == #Config.ANALYTICS_RUN_STEPS, "every named step is reached, and no other")
	assert(#steps <= MAX_STEPS, "a funnel has too many steps")
end

local function testRepeated()
	local function group(before: { number }, now: { number }): string
		local event = PlayEvents.runRepeated("again", before, now, "hard")
		return if event.kind == "custom" then event.fields[2] else ""
	end
	assert(group({ 1, 2 }, { 2, 1 }) == SAME_GROUP, "the same players, in any order")
	assert(group({ 1 }, { 1 }) == ALONE, "alone both times")
	assert(group({ 1, 2 }, { 1 }) == OTHER_GROUP, "somebody did not come back")
	assert(group({ 1 }, { 1, 2 }) == OTHER_GROUP, "somebody joined")
	assert(group({ 1, 2 }, { 1, 3 }) == OTHER_GROUP, "one for another")
end

local function testFields()
	assert(fieldsOf(PlayEvents.runLost(2, 3, "hard", "melee")) == "Place - F2 R3, Difficulty - hard, Enemy - melee")
	assert(fieldsOf(PlayEvents.runLost(1, 1, "easy")) == "Place - F1 R1, Difficulty - easy, Enemy - none")
	local cards: { Card } = {
		{ id = "newAbility_spin", abilityId = "spin", rarity = "rare" },
		{ id = "damage", rarity = "common" },
	}
	local events = PlayEvents.cardsOffered(cards, 2)
	assert(fieldsOf(events[1]) == "Card - spin, Rarity - rare, Choice - Passed", "an ability goes by its own id")
	assert(fieldsOf(events[2]) == "Card - damage, Rarity - common, Choice - Taken", "and the picked one is taken")
	for _, event in ipairs(PlayEvents.runStarted("easy", 4, "lobby")) do
		assert(event.kind ~= "economy" and event.fields and #event.fields <= MAX_FIELDS, "too many fields")
	end
end

local function count(list: { [any]: any }): number
	local total = 0
	for _ in pairs(list) do
		total += 1
	end
	return total
end

-- Roblox groups what is over a limit as "Other", without a word. Whoever adds content finds out here.
local function testLimits()
	local difficulties = #Config.DIFFICULTY_ORDER
	local rooms = Config.FLOORS_PER_RUN * Config.ROOMS_PER_FLOOR
	local cards = #Config.UPGRADE_ABILITY_ORDER
		+ #Config.STAT_UPGRADES
		+ #Config.PASSIVE_UPGRADES
		+ count(Config.INFUSIONS)
		+ count(Config.INFUSION_DUOS)
	local combinations = rooms * difficulties * (count(Config.ENEMY_KINDS) + 1) -- RunLost
		+ difficulties * Config.PARTY_MAX_PLAYERS * count(WAYS) -- RunStarted and the Run funnel
		+ difficulties * count(WAYS) * 3 -- RunRepeated
		+ count(Config.PRODUCTS) * 2 -- ProductBought
		+ cards * #Config.UPGRADE_RARITY_ORDER * 2 -- CardOffered
		+ 2 -- the Lobby funnel
	assert(combinations <= MAX_FIELD_COMBINATIONS, `{combinations} combinations of fields`)

	local skus = #Config.TREE_NODES + #Config.ABILITY_UNLOCKS + #Config.RUN_PERKS + #Config.FEATS + 2
	assert(skus <= MAX_SKUS, `{skus} things to earn or spend Cenizas on`)
	assert(count(Config.ANALYTICS_SOURCES) + count(Config.ANALYTICS_SINKS) <= MAX_TRANSACTION_TYPES)
end

function PlayEvents.selfTest()
	testRunFunnel()
	testRepeated()
	testFields()
	testLimits()
end

return PlayEvents
