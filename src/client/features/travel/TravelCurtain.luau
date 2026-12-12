--!strict
--[[
	Hands the loading curtain to TeleportService, so leaving this place shows the game's own
	curtain instead of Roblox's loading screen — and the destination's `First.Loader` adopts the
	same GUI on arrival. The trip reads as one curtain from button to room. See docs/places.md.
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")

local Curtain = require(ReplicatedFirst:WaitForChild("First"):WaitForChild("Curtain"))

local TravelCurtain = {}

-- Set once, up front: a teleport starts on the server, and by the time this client hears about
-- it the GUI has to be in TeleportService's hands already.
function TravelCurtain.start(subtitle: string)
	TeleportService:SetTeleportGui(Curtain.build(subtitle))
end

return TravelCurtain
