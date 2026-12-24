--!strict
--[[
	The dev-only teleport smoke test, server half: a player who joins the Lobby with the smoke
	launch data has their solo party launched automatically, and the Run they land in sends them
	back. One command (`make smoke-teleport`) drives a real client through Lobby -> Run -> Lobby
	and reads these records back, which is the only way to learn that the place split still
	teleports — Studio cannot. Each leg also changes the saved profile without saving it, so the
	trip proves that the save made on leaving reaches the next server. See
	docs/places.md#the-smoke-test.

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
type ProfileDeps = {
	isProfileSettled: (Player) -> boolean,
	updateProfile: (Player, (any) -> ()) -> boolean,
	record: Record,
}

-- Lobby half: players who arrived with the smoke launch data. `Travel.launchParty` asks
-- `isSmokeLaunch` so the flag rides the teleport data to the Run. Keyed by user id, not Player,
-- because the launch payload only names ids.
local smokeUsers: { [number]: boolean } = {}

local function joinLaunchData(player: Player): any
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil
	end
	-- Coming back from the Run is not a new test, whatever launch data the client still carries.
	local cameFromPlace = (joinData.SourcePlaceId or 0) ~= 0
	return if cameFromPlace then nil else joinData.LaunchData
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

-- Raises the profile's `revision` without saving, so only the save made on leaving can carry it to
-- the next place. Waits for a profile that is still loading, but not past `settleBy`. A refusal is
-- recorded and the trip goes on: the script fails on it, and still learns whether we teleport.
local function raiseRevision(deps: ProfileDeps, player: Player, settleBy: number)
	while player.Parent ~= nil and not deps.isProfileSettled(player) and os.clock() < settleBy do
		task.wait()
	end
	if player.Parent == nil then
		return
	end
	local revision: number? = nil
	local raised = deps.updateProfile(player, function(data)
		data.revision += 1
		revision = data.revision
	end)
	if raised then
		report(deps.record, "smoke-raised", "raised the profile's revision, unsaved", player, { revision = revision })
	else
		local why = if deps.isProfileSettled(player)
			then "the profile did not load, or refused the change"
			else "the profile was still loading"
		report(deps.record, "smoke-not-raised", why, player)
	end
end

-- Both halves: after `delay`, change the profile, then `depart` if the player is still here.
local function departAfter(deps: ProfileDeps, player: Player, delay: number, depart: () -> ())
	-- Counted from the join, like the load limit it matches, so a slow load adds no second wait.
	local settleBy = os.clock() + Config.PROFILE_LOAD_SECONDS
	task.delay(delay, function()
		raiseRevision(deps, player, settleBy)
		if player.Parent ~= nil then
			depart()
		end
	end)
end

-- True when this launch belongs to a player the smoke link armed.
function SmokeService.isSmokeLaunch(launch: TravelPlan.Launch): boolean
	return smokeUsers[launch.leaderId] == true
end

function SmokeService.forget(player: Player)
	smokeUsers[player.UserId] = nil
end

-- The Lobby: arm the launch for a player who joined through the smoke link.
function SmokeService.startLobby(deps: ProfileDeps & { requestLaunch: (Player) -> () })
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
		departAfter(deps, player, delay, function()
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
function SmokeService.startRun(deps: ProfileDeps & {
	getArrival: (Player) -> TravelPlan.Arrival,
	returnToLobby: (Player) -> (),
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
		departAfter(deps, player, delay, function()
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
