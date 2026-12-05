--!strict
--[[
	Multi-place & Private Run Server teleportation (`plans/gdd/technical.md`, `plans/roadmap.md HS-27`).

	Determines whether the current server is running as the isolated Hub (`"hub"`) or a private Run
	server (`"run"`). In published multi-place universes (`RUN_PLACE_ID > 0`), `launchParty` reserves
	a private server with `TeleportService:ReserveServer` and teleports the 1-4 player squad together
	with `{ partyId, difficulty, leaderId, memberIds }`. In Studio or single-place local testing
	(`RUN_PLACE_ID == 0`), seamlessly falls back to local Hub -> Run -> Hub transitions in the same
	server so developers can test the full loop without live TeleportService failures.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local ServerMode = require(Shared.features.hub.ServerMode)

local RunTeleport = {}

export type ServerMode = ServerMode.Mode

export type LaunchPayload = {
	partyId: string?,
	leaderId: number,
	difficulty: string,
	members: { number },
}

local onTeleportFailed: ((Player, string, string) -> ())? = nil
-- LogSink.record: `(area, code, detail, fields?)`. The detail is the one-line summary and the
-- fields table is what makes it actionable; passing the table as the detail loses all of it.
local recordLog: ((string, string, string, { [string]: any }?) -> ())? = nil
local activeTeleports: { [number]: { partyId: string?, leaderId: number } } = {}
local lastAttemptAt: { [number]: number } = {}
local initialized = false

function RunTeleport.currentServerMode(): ServerMode
	local hubPlaceId = Environment.id("HUB_PLACE_ID")
	local runPlaceId = Environment.id("RUN_PLACE_ID")
	return ServerMode.resolve(
		game.PlaceId,
		game.PrivateServerId,
		hubPlaceId,
		runPlaceId,
		RunService:IsStudio(),
		Config.STUDIO_START_IN_HUB
	)
end

function RunTeleport.isMultiPlaceLive(): boolean
	if RunService:IsStudio() then
		return false
	end
	local runPlaceId = Environment.id("RUN_PLACE_ID")
	return runPlaceId > 0 and runPlaceId ~= game.PlaceId
end

function RunTeleport.extractTeleportDifficulty(player: Player): (string?, { number }?)
	local ok, joinData = pcall(function()
		return player:GetJoinData()
	end)
	if not ok or type(joinData) ~= "table" then
		return nil, nil
	end
	local tdata = joinData.TeleportData
	if type(tdata) == "table" then
		local data = tdata :: { [string]: any }
		local difficulty = if type(data.difficulty) == "string" then data.difficulty else nil
		local members: { number }? = nil
		if type(data.memberIds) == "table" then
			local ids: { number } = {}
			for _, id in ipairs(data.memberIds) do
				if type(id) == "number" then
					table.insert(ids, id)
				end
			end
			if #ids > 0 then
				members = ids
			end
		end
		return difficulty, members
	end
	return nil, nil
end

function RunTeleport.start(deps: {
	onTeleportFailed: ((Player, string, string) -> ())?,
	record: ((string, string, string, { [string]: any }?) -> ())?,
})
	onTeleportFailed = deps.onTeleportFailed
	recordLog = deps.record
	if initialized then
		return
	end
	initialized = true

	TeleportService.TeleportInitFailed:Connect(
		function(player: Player, result: Enum.TeleportResult, errorMessage: string)
			local meta = activeTeleports[player.UserId]
			activeTeleports[player.UserId] = nil
			if recordLog then
				recordLog("teleport", "TeleportInitFailed", errorMessage, {
					userId = player.UserId,
					result = tostring(result),
					message = errorMessage,
					partyId = if meta then meta.partyId else nil,
				})
			end
			if onTeleportFailed then
				onTeleportFailed(player, tostring(result), errorMessage)
			end
		end
	)
end

-- Launches `members` into a private Run server (or local Studio fallback via `onLocalFallback`).
function RunTeleport.launchParty(
	payload: LaunchPayload,
	onLocalFallback: (LaunchPayload, { Player }) -> ()
): (boolean, string?)
	local playerList: { Player } = {}
	for _, userId in ipairs(payload.members) do
		local p = Players:GetPlayerByUserId(userId)
		if p then
			table.insert(playerList, p)
		end
	end
	if #playerList == 0 then
		return false, "no_players"
	end

	-- Studio or single-place fallback: transition locally in the same server immediately.
	if not RunTeleport.isMultiPlaceLive() then
		onLocalFallback(payload, playerList)
		return true, "local"
	end

	local nowT = os.clock()
	local prev = lastAttemptAt[payload.leaderId] or 0
	if nowT - prev < Config.TELEPORT_RETRY_COOLDOWN then
		return false, "teleport_cooldown"
	end
	lastAttemptAt[payload.leaderId] = nowT

	local runPlaceId = Environment.id("RUN_PLACE_ID")
	local okReserve, accessCodeOrErr = pcall(function()
		return TeleportService:ReserveServer(runPlaceId)
	end)
	if not okReserve or type(accessCodeOrErr) ~= "string" then
		if recordLog then
			recordLog("teleport", "ReserveServerFailed", tostring(accessCodeOrErr), {
				runPlaceId = runPlaceId,
				error = tostring(accessCodeOrErr),
				partyId = payload.partyId,
			})
		end
		return false, "reserve_failed"
	end

	local options = Instance.new("TeleportOptions")
	-- `globalTypes.d.luau` omits `ReservedServerAccessCode` from `TeleportOptions`, though it is the
	-- live Roblox property used with `ReserveServer`.
	local optionsAny: any = options
	optionsAny.ReservedServerAccessCode = accessCodeOrErr
	options:SetTeleportData({
		partyId = payload.partyId,
		leaderId = payload.leaderId,
		difficulty = payload.difficulty,
		memberIds = payload.members,
	})

	for _, p in ipairs(playerList) do
		activeTeleports[p.UserId] = { partyId = payload.partyId, leaderId = payload.leaderId }
	end

	local okTp, tpErr = pcall(function()
		TeleportService:TeleportAsync(runPlaceId, playerList, options)
	end)
	if not okTp then
		for _, p in ipairs(playerList) do
			activeTeleports[p.UserId] = nil
		end
		if recordLog then
			recordLog("teleport", "TeleportAsyncFailed", tostring(tpErr), {
				runPlaceId = runPlaceId,
				error = tostring(tpErr),
				partyId = payload.partyId,
			})
		end
		return false, "teleport_failed"
	end
	return true, "reserved"
end

function RunTeleport.returnToHub(player: Player, onLocalFallback: (Player) -> ()): boolean
	local hubPlaceId = Environment.id("HUB_PLACE_ID")
	if RunService:IsStudio() or hubPlaceId <= 0 or hubPlaceId == game.PlaceId then
		onLocalFallback(player)
		return true
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(hubPlaceId, { player })
	end)
	if not ok and recordLog then
		recordLog("teleport", "ReturnToHubFailed", tostring(err), {
			userId = player.UserId,
			hubPlaceId = hubPlaceId,
			error = tostring(err),
		})
	end
	return ok
end

function RunTeleport.forget(player: Player)
	activeTeleports[player.UserId] = nil
	lastAttemptAt[player.UserId] = nil
end

return RunTeleport
