--!strict
--[[
	Loads, publishes, and persists what each player chose in the settings window — the desktop control
	scheme, and the sound and picture preferences — across Hub <-> Run teleports and future sessions
	(docs/controls.md).

	Published as replicated Player attributes rather than a request/reply remote, matching
	`FlagService`. Validation and defaults live in `shared/features/controls/ControlSchemes` and
	`Preferences`. It has its own store and not a place in the profile, because it must work before the
	profile is ready and when it never is.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Preferences = require(Shared.features.controls.Preferences)

local ControlSettingsService = {}

type Dependencies = {
	record: ((area: string, code: string, detail: string, fields: { [string]: any }?) -> ())?,
}

type Saved = {
	controls: ControlSchemes.Settings,
	preferences: Preferences.Values,
}

-- Longer than any scheme id, the only setting that is a string.
local MAX_VALUE_LENGTH = 32

local deps: Dependencies = {}

-- Studio without API access cannot open a DataStore; players still get live in-session switching.
local store: DataStore? = nil
do
	local ok, opened = pcall(function()
		return DataStoreService:GetDataStore(Config.SETTINGS_STORE)
	end)
	store = if ok then opened else nil
end

local currentSettings: { [Player]: Saved } = {}
local dirty: { [Player]: boolean } = {}
local saveTokens: { [Player]: number } = {}
-- The patches that arrived while the saved table was still being read. They are applied again on top
-- of it: keeping only them would save the defaults over every field the player had not touched.
local loading: { [Player]: { any } } = {}
-- Whose saved table could not be read. What they change lasts the session and is not saved, for the
-- same reason.
local unreadable: { [Player]: boolean } = {}

local function storeKey(userId: number): string
	return `player_{userId}`
end

local function fault(code: string, detail: string, fields: { [string]: any }?)
	if deps.record then
		deps.record("controls", code, detail, fields)
	end
end

local function sanitize(raw: any): Saved
	return { controls = ControlSchemes.sanitize(raw), preferences = Preferences.sanitize(raw) }
end

local function merge(base: Saved, patch: any): Saved
	return {
		controls = ControlSchemes.merge(base.controls, patch),
		preferences = Preferences.merge(base.preferences, patch),
	}
end

-- One flat table, as it was before the preferences existed, so an old save needs no migration.
local function flatten(settings: Saved): { [string]: any }
	local flat: { [string]: any } = {}
	for key, value in pairs(settings.controls :: any) do
		flat[key] = value
	end
	for key, value in pairs(settings.preferences :: any) do
		flat[key] = value
	end
	return flat
end

-- The fields of `payload` that a setting reads, so what waits for the read is never bigger than that.
local function knownFields(payload: { [any]: any }): { [string]: any }
	local known: { [string]: any } = {}
	for field in pairs(flatten(sanitize(nil))) do
		local value = payload[field]
		if type(value) ~= "table" and (type(value) ~= "string" or #value <= MAX_VALUE_LENGTH) then
			known[field] = value
		end
	end
	return known
end

local function publish(player: Player, settings: Saved)
	currentSettings[player] = settings
	local controls = settings.controls
	player:SetAttribute(Attr.Player.ControlScheme, controls.scheme)
	player:SetAttribute(Attr.Player.MouseAimAssist, controls.mouseAimAssist)
	player:SetAttribute(Attr.Player.MouseDashToCursor, controls.mouseDashToCursor)
	player:SetAttribute(Attr.Player.CursorReticle, controls.cursorReticle)
	for field, name in pairs(Preferences.ATTRIBUTES) do
		player:SetAttribute(name, (settings.preferences :: any)[field])
	end
end

local function persistNow(userId: number, settings: Saved)
	if not store or userId <= 0 then
		return
	end
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync(storeKey(userId), flatten(settings))
	end)
	if not ok then
		fault("save-failed", tostring(err), { userId = userId })
	end
end

local function scheduleSave(player: Player)
	if unreadable[player] then
		return
	end
	dirty[player] = true
	local nextToken = (saveTokens[player] or 0) + 1
	saveTokens[player] = nextToken
	task.delay(Config.SETTINGS_SAVE_DEBOUNCE, function()
		-- Still being read: `loadForPlayer` schedules the save once it knows what was there.
		if saveTokens[player] ~= nextToken or not dirty[player] or loading[player] then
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
		publish(player, sanitize(nil))
	end
	if not store or player.UserId <= 0 then
		return
	end
	local patches: { any } = {}
	loading[player] = patches
	task.spawn(function()
		local ok, raw
		for attempt = 1, Config.SETTINGS_LOAD_ATTEMPTS do
			ok, raw = pcall(function()
				return (store :: DataStore):GetAsync(storeKey(player.UserId))
			end)
			if ok or not player.Parent then
				break
			end
			if attempt < Config.SETTINGS_LOAD_ATTEMPTS then
				task.wait(Config.SETTINGS_LOAD_RETRY_DELAY)
			end
		end
		if not player.Parent then
			return
		end
		loading[player] = nil
		if not ok then
			fault("load-failed", tostring(raw), { userId = player.UserId })
			unreadable[player] = true
			dirty[player] = nil
			return
		end
		local settings = sanitize(raw)
		for _, patch in ipairs(patches) do
			settings = merge(settings, patch)
		end
		publish(player, settings)
		if #patches > 0 then
			scheduleSave(player)
		end
	end)
end

-- Remote "SetControlSettings": merges a partial or full settings table from the client, updates the
-- replicated attributes immediately, and schedules a debounced save.
function ControlSettingsService.setSettings(player: Player, payload: { [any]: any })
	local patches = loading[player]
	if patches then
		table.insert(patches, knownFields(payload))
	end
	publish(player, merge(currentSettings[player] or sanitize(nil), payload))
	scheduleSave(player)
end

function ControlSettingsService.forget(player: Player)
	-- Leaving before the read answered saves nothing: it would write the defaults over the rest.
	local wasDirty = dirty[player] == true and loading[player] == nil
	local settings = currentSettings[player]
	dirty[player] = nil
	saveTokens[player] = nil
	currentSettings[player] = nil
	loading[player] = nil
	unreadable[player] = nil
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
			if isDirty and not loading[player] then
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
