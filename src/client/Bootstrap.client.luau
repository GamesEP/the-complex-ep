--[[
	Starts the place this client is in. The Lobby and the Run are two places built from one
	source, and each has its own wiring module under `places/` — its own screens, its own input,
	its own camera. The place file says which one it is (`shared/core/Place`). See docs/places.md.

	Nothing else belongs here. What a place starts, and in what order, is its wiring module's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Place = require(ReplicatedStorage:WaitForChild("Shared").core.Place)

local places = script.Parent.places

if Place.current() == Place.LOBBY then
	require(places.Lobby).start()
else
	require(places.Run).start()
end
