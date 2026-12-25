--[[
	Starts the place this client is in. The Lobby and the Run are two places built from one
	source, and each has its own wiring module under `places/` — its own screens, its own input,
	its own camera. The place file says which one it is (`shared/core/Place`). See docs/places.md.

	Nothing else belongs here. What a place starts, and in what order, is its wiring module's.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Place = require(Shared.core.Place)
local Text = require(Shared.core.Text)

local Client = script.Parent
local Diagnostics = require(Client.core.Diagnostics)
local places = Client.places

-- Before any place is required: screens read their words while they load. See docs/localization.md.
Text.setLocale(Players.LocalPlayer.LocaleId)
Text.onMissing = function(what)
	Diagnostics.fault("ui", "missing-text", what)
end

if Place.current() == Place.LOBBY then
	require(places.Lobby).start()
else
	require(places.Run).start()
end
