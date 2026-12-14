--!strict
--[[
	The dev-only teleport smoke test, server half: a player who joins the Lobby with the smoke
	launch data has their solo party launched automatically, and the Run they land in sends them
	back. One command (`make smoke-teleport`) drives a real client through Lobby -> Run -> Lobby
	and reads these records back, which is the only way to learn that the place split still
	teleports — Studio cannot. See docs/places.md#the-smoke-test.

	The rules (who may trigger it, who may be returned) are `shared/features/travel/SmokePlan`;
	this module only reads the live values and sets the timers. Both halves refuse in production,
	each on its own: the Lobby half because the launch data comes from a link anybody can edit, the
	Run half because the flag crossing the teleport passes through the client.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local SmokePlan = require(Shared.features.travel.SmokePlan)
local TravelPlan = require(Shared.features.travel.TravelPlan)

local SmokeService = {}

type Record = (string, string, string, { [string]: any }?) -> ()

-- Lobby half: players who arrived with the smoke launch data. `Travel.launchParty` asks
-- `isSmokeLaunch` so the flag rides the teleport data to the Run. Keyed by user id, not Player,
-- because the launch payload only names ids.
local smokeUsers: { [number]: boolean } = {}

local function joinLaunchData(player: Player): any
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	return if ok and type(joinData) == "table" then joinData.LaunchData else nil
end

local function report(record: Record, code: string, detail: string, player: Player, extra: { [string]: any }?)
	local fields: { [string]: any } = { userId = player.UserId }
	if extra then
		for key, value in extra do
			fields[key] = value
		end
	end
	record("travel", code, detail, fields)
end

-- True when this launch belongs to a player the smoke link armed.
function SmokeService.isSmokeLaunch(launch: TravelPlan.Launch): boolean
	return smokeUsers[launch.leaderId] == true
end

function SmokeService.forget(player: Player)
	smokeUsers[player.UserId] = nil
end

-- The Lobby: arm the launch for a player who joined through the smoke link.
function SmokeService.startLobby(deps: {
	requestLaunch: (Player) -> (),
	record: Record,
})
	local function onPlayer(player: Player)
		local decision = SmokePlan.lobby(joinLaunchData(player), Environment.isProduction())
		if decision == "ignore" then
			return
		elseif decision == "refused" then
			report(deps.record, "smoke-refused", "smoke launch data refused in production", player)
			return
		end

		smokeUsers[player.UserId] = true
		local delay = Config.SMOKE_LAUNCH_DELAY
		report(deps.record, "smoke-armed", `launching in {delay}s`, player, { delay = delay })
		task.delay(delay, function()
			if player.Parent == nil then
				return
			end
			report(deps.record, "smoke-launch", "requesting the solo party launch", player)
			deps.requestLaunch(player)
		end)
	end

	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

-- The Run: send a flagged arrival back to the Lobby once the run has had time to start.
function SmokeService.startRun(deps: {
	getArrival: (Player) -> TravelPlan.Arrival,
	returnToLobby: (Player) -> (),
	record: Record,
})
	local function onPlayer(player: Player)
		local decision = SmokePlan.run(deps.getArrival(player).smoke, Environment.isProduction())
		if decision == "ignore" then
			return
		elseif decision == "refused" then
			report(deps.record, "smoke-refused", "smoke flag refused in production", player)
			return
		end

		local delay = Config.SMOKE_RETURN_DELAY
		report(deps.record, "smoke-run-armed", `returning in {delay}s`, player, { delay = delay })
		task.delay(delay, function()
			if player.Parent == nil then
				return
			end
			report(deps.record, "smoke-return", "sending the player back to the Lobby", player)
			deps.returnToLobby(player)
		end)
	end

	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return SmokeService
