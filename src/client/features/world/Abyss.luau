--!strict
--[[
	The dark beyond the walls. The walls nearest the camera are low so that they do not cover the room, and
	past them it saw the sky, bright blue. This is a black floor far below, which the camera, always looking
	down, cannot see over.
]]

local Abyss = {}

local DEPTH = 40
-- The largest a part can be; the rooms are at the origin.
local EXTENT = 2048
local COLOR = Color3.fromRGB(9, 8, 11)

function Abyss.start()
	local floor = Instance.new("Part")
	floor.Name = "Abyss"
	floor.Anchored = true
	floor.CanCollide = false
	floor.CanQuery = false
	floor.CanTouch = false
	floor.CastShadow = false
	-- Neon takes no light, so a room's torches do not paint it.
	floor.Material = Enum.Material.Neon
	floor.Color = COLOR
	floor.Size = Vector3.new(EXTENT, 1, EXTENT)
	floor.Position = Vector3.new(0, -DEPTH, 0)
	floor.Parent = workspace
end

return Abyss
