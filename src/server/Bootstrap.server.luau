--[[
	Starts the place this server is. The game is two places built from one source — the Lobby and
	the Run — and each has its own wiring module under `places/`; the place file says which one it
	is (`shared/core/Place`). See docs/places.md.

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
