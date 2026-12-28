--!strict
--[[
	Moving players between the two places: a party from the Lobby into a private Run server, and
	a group from a Run back to the Lobby it left (`plans/gdd/systems.md`, Grupos).

	Each place needs one half. The rules are `shared/features/travel`: `TravelPlan` says whether a
	teleport can happen from here and what teleport data may be believed about, `ReturnTrips` who
	is on the way home and what is tried after a failure. See docs/places.md.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local ReturnTrips = require(Shared.features.travel.ReturnTrips)
local TravelPlan = require(Shared.features.travel.TravelPlan)

local OpenLobbies = require(script.Parent.OpenLobbies)

local Travel = {}

type Record = (string, string, string, { [string]: any }?) -> ()

-- How often a Run with somebody on the way home looks for a retry that is due.
local RETRY_POLL_SECONDS = 0.25

local onLaunchFailed: ((Player, string) -> ())? = nil
-- Roblox accepted the trip of these players to a run of this difficulty.
local onLaunched: (({ Player }, string) -> ())? = nil
local isSmokeLaunch: ((TravelPlan.Launch) -> boolean)? = nil
local record: Record? = nil
local lastAttemptAt: { [number]: number } = {}
local arrivals: { [Player]: TravelPlan.Arrival } = {}

-- The Run's half. `seen` keeps players who left: early and late returners must list each other.
local seen: { TravelPlan.Arrived } = {}
local trips: ReturnTrips.State = ReturnTrips.new()
local isRetrying = false
local getDifficulty: (() -> string)? = nil
local payLeaver: ((Player) -> ())? = nil

local function nowMs(): number
	return DateTime.now().UnixTimestampMillis
end

local function report(code: string, detail: string, fields: { [string]: any })
	if record then
		record("travel", code, detail, fields)
	end
end

local function teleport(placeId: number, players: { Player }, options: TeleportOptions?): (boolean, string?)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(placeId, players, options)
	end)
	return ok, if ok then nil else tostring(err)
end

local function joinDataOf(player: Player): { [string]: any }
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	return if ok and type(joinData) == "table" then joinData :: any else {}
end

local function teleportDataOf(player: Player): any
	return joinDataOf(player).TeleportData
end

-- Sends `launch.members` into one fresh private Run server. `false, reason` when it did not start;
-- a teleport that starts and then fails per player arrives through `onLaunchFailed` instead.
function Travel.launchParty(launch: TravelPlan.Launch): (boolean, string?)
	local players: { Player } = {}
	for _, userId in ipairs(launch.members) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			table.insert(players, player)
		end
	end
	if #players == 0 then
		return false, "no_players"
	end

	local runPlaceId = Environment.id("RUN_PLACE_ID")
	if not TravelPlan.canTeleport(runPlaceId, game.PlaceId, game.GameId) then
		return false, "unavailable"
	end

	local now = os.clock()
	if now - (lastAttemptAt[launch.leaderId] or 0) < Config.TELEPORT_RETRY_COOLDOWN then
		return false, "teleport_cooldown"
	end
	lastAttemptAt[launch.leaderId] = now

	local options = Instance.new("TeleportOptions")
	-- A reserved server is named by an id we make up: the first teleport that uses it creates the
	-- server. No `ReserveServer` round trip stands between the button and the loading screen.
	-- `globalTypes.d.luau` predates the property.
	local routed: any = options
	routed.ReservedServerId = HttpService:GenerateGUID(false)
	-- The smoke flag rides the teleport data so the Run knows to send the party back; the Run
	-- asks `SmokePlan` before believing it. See docs/places.md#the-smoke-test.
	local smoke = isSmokeLaunch ~= nil and isSmokeLaunch(launch)
	options:SetTeleportData(TravelPlan.launchData(launch, nowMs(), smoke, game.JobId))

	local ok, err = teleport(runPlaceId, players, options)
	if not ok then
		report("launch-failed", err or "", { runPlaceId = runPlaceId, partyId = launch.partyId })
		return false, "teleport_failed"
	end
	if onLaunched then
		onLaunched(players, launch.difficulty)
	end
	return true, nil
end

-- The player stays here: `ReturnTrip` is what tells them, and lets them ask again.
local function giveUp(player: Player, result: string, message: string)
	player:SetAttribute(Attr.Player.ReturnTrip, "failed")
	report("return-failed", message, { userId = player.UserId, result = result })
end

-- One teleport home for everyone in `send` who is still here.
local function sendHome(send: ReturnTrips.Send)
	-- Before the players are looked up, because it yields.
	local home = if send.toHome then TravelPlan.homeServer(seen) else nil
	if home and OpenLobbies.isClosed(home) then
		ReturnTrips.homeClosed(send, os.clock())
		report("home-closed", "everybody had left it, so a public one instead", { serverId = home })
		home = nil
	end

	local players: { Player } = {}
	-- Asked now: meanwhile they may have left, been given up on, or been taken along by the group.
	for _, userId in ipairs(ReturnTrips.travelersOf(send)) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			-- Before every attempt: a retry can start well after the first, with the run still going
			-- and more to pay. Once it starts, the next server may hold the profile.
			if payLeaver then
				payLeaver(player)
			end
			table.insert(players, player)
		end
	end
	if #players == 0 then
		return
	end

	local difficulty = if getDifficulty then getDifficulty() else Config.DEFAULT_DIFFICULTY
	local ticket = TravelPlan.ticketFor(game.JobId, seen, difficulty)
	local options = Instance.new("TeleportOptions")
	if home then
		options.ServerInstanceId = home
	end
	options:SetTeleportData(TravelPlan.returnData(ticket, nowMs()))

	ReturnTrips.depart(send)
	local fields = { count = #players, to = if home then "home" else "public", serverId = home }
	local ok, err = teleport(Environment.id("LOBBY_PLACE_ID"), players, options)
	if ok then
		report("returned", `{#players} sent to the Lobby`, fields)
		return
	end
	report("return-failed", err or "", fields)
	-- An error names no result and no player: it is a plain failure of everyone in the call.
	for _, player in ipairs(players) do
		if ReturnTrips.fail(trips, player.UserId, "Failure", os.clock(), home ~= nil, send.trip) == "over" then
			giveUp(player, "Failure", err or "")
		end
	end
end

-- Runs while anybody is on the way home. Each teleport has its own thread, because the call yields
-- and another trip's retry must not wait for it.
local function watchTrips()
	if isRetrying then
		return
	end
	isRetrying = true
	task.spawn(function()
		while next(trips) ~= nil do
			task.wait(RETRY_POLL_SECONDS)
			local sends, silent = ReturnTrips.step(trips, os.clock())
			for _, userId in ipairs(silent) do
				local player = Players:GetPlayerByUserId(userId)
				if player then
					giveUp(player, "Silent", "the teleport neither left nor failed")
				end
			end
			for _, send in ipairs(sends) do
				task.spawn(sendHome, send)
			end
		end
		isRetrying = false
	end)
end

-- Sends `players` back together to the Lobby server they left from, or to a public one. Does not
-- wait for the teleport: `Attr.Player.ReturnTrip` says how each player's trip goes. Whoever is
-- already on the way, or gone, is left alone. `false, "unavailable"` where there is no Lobby to go
-- to (a place file in Studio, an unregistered universe), so the caller can fall back.
function Travel.returnToLobby(players: { Player }): (boolean, string?)
	if not TravelPlan.canTeleport(Environment.id("LOBBY_PLACE_ID"), game.PlaceId, game.GameId) then
		return false, "unavailable"
	end
	local userIds: { number } = {}
	for _, player in ipairs(players) do
		if player.Parent ~= nil then
			table.insert(userIds, player.UserId)
		end
	end
	if #userIds == 0 then
		return false, "no_players"
	end
	local send = ReturnTrips.begin(trips, userIds, TravelPlan.homeServer(seen) ~= nil, os.clock())
	if send then
		for _, userId in ipairs(send.userIds) do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				player:SetAttribute(Attr.Player.ReturnTrip, "going")
			end
		end
		task.spawn(sendHome, send)
		watchTrips()
	end
	return true, nil
end

-- What this player's teleport data says about the party they arrived with. Parsed once: join data
-- does not change, and a Run reads it for every arriving member.
function Travel.arrival(player: Player): TravelPlan.Arrival
	local cached = arrivals[player]
	if cached then
		return cached
	end
	local arrival = TravelPlan.parseArrival(teleportDataOf(player))
	arrivals[player] = arrival

	-- The one number that says whether the place split is fast enough, from the only side that
	-- can measure it: Lobby send to Run join, per player. Read with `make logs`.
	local tripMs = TravelPlan.tripMs(arrival.sentAtMs, nowMs())
	if tripMs then
		report("arrived", `{tripMs} ms`, { userId = player.UserId, tripMs = tripMs, partyId = arrival.partyId })
	end
	return arrival
end

-- The ticket a player came back from a run with, if they did.
function Travel.ticket(player: Player): TravelPlan.Ticket?
	return TravelPlan.parseTicket(teleportDataOf(player))
end

-- Who was in the run a player has just come back from, themselves included; nil if they come from anywhere
-- else. Roblox vouches for the place, and only a group carries a ticket.
function Travel.previousGroup(player: Player): { number }?
	local runPlaceId = Environment.id("RUN_PLACE_ID")
	if runPlaceId == 0 or joinDataOf(player).SourcePlaceId ~= runPlaceId then
		return nil
	end
	local ticket = Travel.ticket(player)
	return if ticket then ticket.members else { player.UserId }
end

-- Who leads the group in this Run, if anybody does, and everyone it saw, oldest first. Those who left
-- are in it too.
function Travel.roster(): (number?, { number })
	return TravelPlan.roster(seen)
end

-- Tells the clients who leads and in what order, as the Lobby does: the result screen needs both to
-- know whose blessing fills a slot.
local function publishRoster()
	local leaderId, order = Travel.roster()
	for index, userId in ipairs(order) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			player:SetAttribute(Attr.Player.PartyRole, if userId == leaderId then "leader" else "member")
			player:SetAttribute(Attr.Player.PartyOrder, index)
		end
	end
end

local function see(player: Player)
	for _, arrived in ipairs(seen) do
		if arrived.userId == player.UserId then
			-- Somebody back after a dropped connection is a new `Player`, with none of it.
			if player:GetAttribute(Attr.Player.PartyOrder) == nil then
				publishRoster()
			end
			return
		end
	end
	table.insert(seen, { userId = player.UserId, arrival = Travel.arrival(player) })
	publishRoster()
end

-- What the run is to be played with, as the group's leader brought it (`TravelPlan.launchArrival`).
function Travel.launchArrival(): TravelPlan.Arrival?
	-- Whoever asks may hear of an arrival before the handler below does.
	for _, player in ipairs(Players:GetPlayers()) do
		see(player)
	end
	return TravelPlan.launchArrival(seen)
end

function Travel.forget(player: Player)
	lastAttemptAt[player.UserId] = nil
	arrivals[player] = nil
	ReturnTrips.remove(trips, player.UserId)
end

local function eachPlayer(callback: (Player) -> ())
	Players.PlayerAdded:Connect(callback)
	for _, player in Players:GetPlayers() do
		task.spawn(callback, player)
	end
end

-- The Lobby's half of the trip home: calls `onReturned` for each player who joins with a ticket.
function Travel.watchTickets(onReturned: (Player, TravelPlan.Ticket) -> ())
	eachPlayer(function(player: Player)
		local ticket = Travel.ticket(player)
		if ticket then
			onReturned(player, ticket)
		end
	end)
end

-- The Run's half: remembers who arrives, for the ticket they go home with. `payLeaver` settles what
-- the run owes a player, and is called before each teleport.
function Travel.startReturns(deps: { getDifficulty: () -> string, payLeaver: (Player) -> () })
	getDifficulty = deps.getDifficulty
	payLeaver = deps.payLeaver
	eachPlayer(see)
end

function Travel.start(deps: {
	record: Record?,
	onLaunchFailed: ((Player, string) -> ())?,
	onLaunched: (({ Player }, string) -> ())?,
	isSmokeLaunch: ((TravelPlan.Launch) -> boolean)?,
})
	record = deps.record
	onLaunched = deps.onLaunched
	onLaunchFailed = deps.onLaunchFailed
	isSmokeLaunch = deps.isSmokeLaunch

	TeleportService.TeleportInitFailed:Connect(
		function(
			player: Player,
			result: Enum.TeleportResult,
			errorMessage: string,
			_placeId: number,
			options: TeleportOptions?
		)
			report("init-failed", errorMessage, { userId = player.UserId, result = result.Name })
			-- The Lobby only launches and the Run only returns, so a place has one of the two.
			if onLaunchFailed then
				onLaunchFailed(player, errorMessage)
				return
			end
			local wasHome = if options then options.ServerInstanceId ~= "" else nil
			if ReturnTrips.fail(trips, player.UserId, result.Name, os.clock(), wasHome) == "over" then
				giveUp(player, result.Name, errorMessage)
			end
		end
	)
end

return Travel
