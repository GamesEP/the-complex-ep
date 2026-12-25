--!strict
--[[
	Tells Roblox's analytics what players do: how far runs get, whether they play another and what they buy
	(roadmap RP-24, docs/analytics.md). Every moment is reported by whoever decides it, through the place's
	wiring; `PlayEvents` has the names.

	Nothing here may cost a player anything: no handler yields, and an error stops at `guarded`.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Environment = require(Shared.core.Environment)
local PlayEvents = require(Shared.features.analytics.PlayEvents)

local EventReporter = {}

export type Dependencies = {
	-- `Place.LOBBY` or `Place.RUN`.
	place: string,
	-- The flag `ANALYTICS`.
	isEnabled: (Player) -> boolean,
	record: (string, string, string, { [string]: any }?) -> (),
	-- Lobby: who was in the run this player has just come back from, nil if they come from elsewhere.
	previousGroup: ((Player) -> { number }?)?,
	-- Run: the kind of enemy whose hit is landing right now.
	attackerKind: (() -> string?)?,
}

-- One stay of a player in the Lobby.
type Visit = { session: string, previousGroup: { number }?, hasLaunched: boolean }
type Run = {
	session: string,
	difficulty: string,
	way: PlayEvents.Way,
	-- By user id, so somebody who drops and reconnects does not start it twice.
	entered: { [number]: boolean },
	isOver: boolean,
}

local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}

local deps: Dependencies
local hasFailed = false

local visits: { [Player]: Visit } = {}

local run: Run? = nil
-- What downed the last player to fall in this run.
local lastFallBy: string? = nil
-- False once an admin command has touched this server: what follows was not played.
local isPlayed = true

-- Once per server: whatever makes one event fail makes them all fail.
local function reportFailure(err: any)
	if not hasFailed then
		hasFailed = true
		deps.record("analytics", "send-failed", tostring(err))
	end
end

local function guarded<Args...>(handler: (Args...) -> ()): (Args...) -> ()
	return function(...: Args...)
		xpcall(handler, reportFailure, ...)
	end
end

local function customFields(values: { string }?): { [string]: string }?
	if not values then
		return nil
	end
	local fields: { [string]: string } = {}
	for index, value in ipairs(values) do
		fields[FIELD_KEYS[index]] = value
	end
	return fields
end

local function log(player: Player, event: PlayEvents.Event, session: string?)
	if event.kind == "funnel" then
		AnalyticsService:LogFunnelStepEvent(
			player,
			event.funnel,
			session :: string,
			event.step,
			event.stepName,
			customFields(event.fields) :: any
		)
	elseif event.kind == "custom" then
		AnalyticsService:LogCustomEvent(player, event.name, 1, customFields(event.fields) :: any)
	else
		AnalyticsService:LogEconomyEvent(
			player,
			if event.isSource then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			event.currency,
			event.amount,
			event.balance,
			event.transaction,
			event.sku
		)
	end
end

-- `session` is only for the steps of a funnel.
local function send(player: Player, event: PlayEvents.Event, session: string?)
	-- Roblox takes no events from Studio.
	if Environment.isStudio() or not deps.isEnabled(player) then
		return
	end
	-- Here too, so that failing for one player does not cost the others theirs.
	xpcall(log, reportFailure, player, event, session)
end

--=============================================================================
-- The Lobby
--=============================================================================

local function beginVisit(player: Player)
	local before = if deps.previousGroup then deps.previousGroup(player) else nil
	local visit: Visit = {
		session = HttpService:GenerateGUID(false),
		previousGroup = before,
		hasLaunched = false,
	}
	visits[player] = visit
	send(player, PlayEvents.lobbyJoined(before ~= nil), visit.session)
end

-- Roblox accepted the teleport of these players to a run.
EventReporter.onLaunched = guarded(function(players: { Player }, difficulty: string)
	local userIds: { number } = {}
	for _, player in ipairs(players) do
		table.insert(userIds, player.UserId)
	end
	for _, player in ipairs(players) do
		local visit = visits[player]
		-- A trip that failed is launched again from the same visit.
		if visit and not visit.hasLaunched then
			visit.hasLaunched = true
			send(player, PlayEvents.runLaunched(), visit.session)
			if visit.previousGroup then
				send(player, PlayEvents.runRepeated("lobby", visit.previousGroup, userIds, difficulty))
			end
		end
	end
end)

--=============================================================================
-- The Run
--=============================================================================

-- Who is taking part in the run, downed or not. Whoever is on their way home is not.
local function present(): { Player }
	local list: { Player } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute(Attr.Player.ReturnTrip) ~= "going" then
			table.insert(list, player)
		end
	end
	return list
end

local function enter(player: Player, current: Run, groupSize: number)
	if current.entered[player.UserId] then
		return
	end
	current.entered[player.UserId] = true
	for _, event in ipairs(PlayEvents.runStarted(current.difficulty, groupSize, current.way)) do
		send(player, event, if event.kind == "funnel" then current.session else nil)
	end
end

EventReporter.onRunStarted = guarded(function(difficulty: string)
	if not isPlayed then
		return
	end
	local before: { number }? = nil
	if run then
		before = {}
		for userId in pairs(run.entered) do
			table.insert(before :: { number }, userId)
		end
	end
	local current: Run = {
		session = HttpService:GenerateGUID(false),
		difficulty = difficulty,
		way = if before then "again" else "lobby",
		entered = {},
		isOver = false,
	}
	run = current
	lastFallBy = nil

	local players = present()
	local userIds: { number } = {}
	for _, player in ipairs(players) do
		table.insert(userIds, player.UserId)
	end
	for _, player in ipairs(players) do
		enter(player, current, #players)
		if before and table.find(before, player.UserId) then
			send(player, PlayEvents.runRepeated("again", before, userIds, difficulty))
		end
	end
end)

EventReporter.onRoomCleared = guarded(function(floor: number, room: number)
	local current = run
	if not isPlayed or not current or current.isOver then
		return
	end
	current.isOver = PlayEvents.isLastRoom(floor, room)
	local event = PlayEvents.roomCleared(floor, room)
	if event then
		local players = present()
		for _, player in ipairs(players) do
			-- Whoever was on their way home at the start, and stayed after all.
			enter(player, current, #players)
			send(player, event, current.session)
		end
	end
end)

-- Somebody was downed, or died without being downed. Called while the hit that did it is landing.
EventReporter.onFall = guarded(function()
	lastFallBy = if deps.attackerKind then deps.attackerKind() else nil
end)

EventReporter.onRunLost = guarded(function(floor: number, room: number, difficulty: string)
	local current = run
	if not isPlayed or not current or current.isOver then
		return
	end
	current.isOver = true
	local event = PlayEvents.runLost(floor, room, difficulty, lastFallBy)
	-- Whoever closes the game on the revive screen is still here, and did lose it.
	for _, player in ipairs(present()) do
		send(player, event)
	end
end)

-- The player chose one of the cards (`UpgradePool.UpgradeCard`) of an offer. Not told of those the server
-- picks for them.
EventReporter.onCardPicked = guarded(function(player: Player, cards: { any }, pickedIndex: number)
	if isPlayed then
		for _, event in ipairs(PlayEvents.cardsOffered(cards, pickedIndex)) do
			send(player, event)
		end
	end
end)

-- An admin command is about to act on this server's run. For good: what it changes can outlast the run.
function EventReporter.stopCounting()
	isPlayed = false
end

--=============================================================================
-- Both places
--=============================================================================

-- Cenizas went into the saved profile. `balance` is what it has after them.
EventReporter.onEarned = guarded(
	function(player: Player, source: PlayEvents.Source, sku: string, amount: number, balance: number)
		if isPlayed then
			send(player, PlayEvents.earned(source, sku, amount, balance))
		end
	end
)

EventReporter.onSpent = guarded(
	function(player: Player, sink: PlayEvents.Sink, id: string, cost: number, balance: number)
		send(player, PlayEvents.spent(sink, id, cost, balance))
	end
)

-- A Robux product went into the saved profile, once per purchase.
EventReporter.onProductBought = guarded(function(player: Player, product: string)
	send(player, PlayEvents.productBought(product, deps.place))
end)

function EventReporter.forget(player: Player)
	visits[player] = nil
end

local function eachPlayer(handler: (Player) -> ())
	Players.PlayerAdded:Connect(handler)
	for _, player in ipairs(Players:GetPlayers()) do
		handler(player)
	end
end

function EventReporter.startLobby(dependencies: Dependencies)
	deps = dependencies
	eachPlayer(guarded(beginVisit))
end

function EventReporter.startRun(dependencies: Dependencies)
	deps = dependencies
	-- A member of the group whose trip took longer than the others waited.
	eachPlayer(guarded(function(player: Player)
		if isPlayed and run and not run.isOver then
			enter(player, run, #present())
		end
	end))
end

return EventReporter
