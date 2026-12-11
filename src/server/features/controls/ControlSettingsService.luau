--!strict
--[[
	Loads, publishes, and persists each player's desktop control-scheme preferences across Hub <-> Run
	teleports and future sessions (docs/controls.md).

	Published as replicated Player attributes (`Attr.Player.ControlScheme`, `MouseAimAssist`,
	`MouseDashToCursor`, `CursorReticle`) rather than a request/reply remote, matching `FlagService`.
	Validation and defaults live in `shared/features/controls/ControlSchemes`.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)

local ControlSettingsService = {}

type Dependencies = {
	record: ((area: string, code: string, detail: string, fields: { [string]: any }?) -> ())?,
}

local deps: Dependencies = {}

-- Studio without API access cannot open a DataStore; players still get live in-session switching.
local store: DataStore? = nil
do
	local ok, opened = pcall(function()
		return DataStoreService:GetDataStore(Config.SETTINGS_STORE)
	end)
	store = if ok then opened else nil
end

local currentSettings: { [Player]: ControlSchemes.Settings } = {}
local dirty: { [Player]: boolean } = {}
local saveTokens: { [Player]: number } = {}
local mutatedInSession: { [Player]: boolean } = {}

local function storeKey(userId: number): string
	return `player_{userId}`
end

local function fault(code: string, detail: string, fields: { [string]: any }?)
	if deps.record then
		deps.record("controls", code, detail, fields)
	end
end

local function publish(player: Player, settings: ControlSchemes.Settings)
	currentSettings[player] = settings
	player:SetAttribute(Attr.Player.ControlScheme, settings.scheme)
	player:SetAttribute(Attr.Player.MouseAimAssist, settings.mouseAimAssist)
	player:SetAttribute(Attr.Player.MouseDashToCursor, settings.mouseDashToCursor)
	player:SetAttribute(Attr.Player.CursorReticle, settings.cursorReticle)
end

local function persistNow(userId: number, settings: ControlSchemes.Settings)
	if not store or userId <= 0 then
		return
	end
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync(storeKey(userId), settings)
	end)
	if not ok then
		fault("save-failed", tostring(err), { userId = userId })
	end
end

local function scheduleSave(player: Player)
	dirty[player] = true
	local nextToken = (saveTokens[player] or 0) + 1
	saveTokens[player] = nextToken
	task.delay(Config.SETTINGS_SAVE_DEBOUNCE, function()
		if saveTokens[player] ~= nextToken or not dirty[player] then
			return
		end
		local settings = currentSettings[player]
		dirty[player] = nil
		if settings then
			persistNow(player.UserId, settings)
		end
	end)
end

local function loadForPlayer(player: Player)
	-- Stamp defaults immediately so the client always has valid attributes on frame 1.
	if not currentSettings[player] then
		publish(player, ControlSchemes.defaults())
	end
	if not store or player.UserId <= 0 then
		return
	end
	task.spawn(function()
		local ok, raw = pcall(function()
			return (store :: DataStore):GetAsync(storeKey(player.UserId))
		end)
		if not player.Parent then
			return
		end
		if not ok then
			fault("load-failed", tostring(raw), { userId = player.UserId })
			return
		end
		-- Never overwrite a change the player already made while the DataStore read was in flight.
		if mutatedInSession[player] then
			return
		end
		if raw ~= nil then
			publish(player, ControlSchemes.sanitize(raw))
		end
	end)
end

-- Remote "SetControlSettings": merges and sanitizes a partial or full settings table from the
-- client, updates the replicated attributes immediately, and schedules a debounced save.
function ControlSettingsService.setSettings(player: Player, payload: { [any]: any })
	local base = currentSettings[player] or ControlSchemes.defaults()
	local clean = ControlSchemes.merge(base, payload)
	mutatedInSession[player] = true
	publish(player, clean)
	scheduleSave(player)
end

function ControlSettingsService.forget(player: Player)
	local wasDirty = dirty[player] == true
	local settings = currentSettings[player]
	dirty[player] = nil
	saveTokens[player] = nil
	currentSettings[player] = nil
	mutatedInSession[player] = nil
	if wasDirty and settings then
		task.spawn(persistNow, player.UserId, settings)
	end
end

function ControlSettingsService.start(dependencies: Dependencies?)
	if dependencies then
		deps = dependencies
	end
	Players.PlayerAdded:Connect(loadForPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		loadForPlayer(player)
	end
	game:BindToClose(function()
		for player, isDirty in pairs(dirty) do
			if isDirty then
				local settings = currentSettings[player]
				dirty[player] = nil
				if settings then
					persistNow(player.UserId, settings)
				end
			end
		end
	end)
end

return ControlSettingsService
