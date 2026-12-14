--!strict
--[[
	Moving players between the two places: a party from the Lobby into a private Run server, and
	a player from a Run back to the Lobby (`plans/gdd/systems.md`, Grupos).

	Both directions live here because both places need one half each and the two halves share the
	failure handling. The rules — can a teleport happen from here, what an arrival may be believed
	about — are `shared/features/travel/TravelPlan`. See docs/places.md.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local TravelPlan = require(Shared.features.travel.TravelPlan)

local Travel = {}

type Record = (string, string, string, { [string]: any }?) -> ()

local onLaunchFailed: ((Player, string) -> ())? = nil
local isSmokeLaunch: ((TravelPlan.Launch) -> boolean)? = nil
local record: Record? = nil
local lastAttemptAt: { [number]: number } = {}
local arrivals: { [Player]: TravelPlan.Arrival } = {}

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
	options:SetTeleportData(TravelPlan.launchData(launch, nowMs(), smoke))

	local ok, err = teleport(runPlaceId, players, options)
	if not ok then
		report("launch-failed", err or "", { runPlaceId = runPlaceId, partyId = launch.partyId })
		return false, "teleport_failed"
	end
	return true, nil
end

-- Sends one player back to a public Lobby server. `false, "unavailable"` where there is no Lobby
-- to go to (a place file in Studio, an unregistered universe), so the caller can fall back.
function Travel.returnToLobby(player: Player): (boolean, string?)
	local lobbyPlaceId = Environment.id("LOBBY_PLACE_ID")
	if not TravelPlan.canTeleport(lobbyPlaceId, game.PlaceId, game.GameId) then
		return false, "unavailable"
	end
	local ok, err = teleport(lobbyPlaceId, { player }, nil)
	if not ok then
		report("return-failed", err or "", { userId = player.UserId, lobbyPlaceId = lobbyPlaceId })
		return false, "teleport_failed"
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
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	local arrival = TravelPlan.parseArrival(if ok and type(joinData) == "table" then joinData.TeleportData else nil)
	arrivals[player] = arrival

	-- The one number that says whether the place split is fast enough, from the only side that
	-- can measure it: Lobby send to Run join, per player. Read with `make logs`.
	local tripMs = TravelPlan.tripMs(arrival.sentAtMs, nowMs())
	if tripMs then
		report("arrived", `{tripMs} ms`, { userId = player.UserId, tripMs = tripMs, partyId = arrival.partyId })
	end
	return arrival
end

function Travel.forget(player: Player)
	lastAttemptAt[player.UserId] = nil
	arrivals[player] = nil
end

function Travel.start(deps: {
	record: Record?,
	onLaunchFailed: ((Player, string) -> ())?,
	isSmokeLaunch: ((TravelPlan.Launch) -> boolean)?,
})
	record = deps.record
	onLaunchFailed = deps.onLaunchFailed
	isSmokeLaunch = deps.isSmokeLaunch

	TeleportService.TeleportInitFailed:Connect(
		function(player: Player, result: Enum.TeleportResult, errorMessage: string)
			report("init-failed", errorMessage, { userId = player.UserId, result = tostring(result) })
			if onLaunchFailed then
				onLaunchFailed(player, errorMessage)
			end
		end
	)
end

return Travel
