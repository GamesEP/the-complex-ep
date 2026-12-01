--!strict
--[[
	Part, weld, rig-joint and light helpers shared by every model family under `scripts/models/`.
	A change here changes every generated model: run `make models-check` before and after.
]]

local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Enum = roblox.Enum

local function makePart(props: {
	name: string,
	size: any,
	cframe: any,
	color: any,
	material: any?,
	transparency: number?,
	shape: any?,
	anchored: boolean,
	castShadow: boolean?,
}): any
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	if props.shape then
		part.Shape = props.shape
	end
	part.Anchored = props.anchored
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = not props.anchored
	part.CastShadow = if props.castShadow ~= nil then props.castShadow else false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function weld(part0: any, part1: any)
	local constraint = Instance.new("WeldConstraint")
	constraint.Name = `Weld_{part1.Name}`
	constraint.Part0 = part0
	constraint.Part1 = part1
	constraint.Parent = part0
end

-- Connects a non-anchored enemy limb part to its anchored `Body` root via a Motor6D whose `C0`
-- sits at the anatomical joint pivot (`pivot`, in Body-local space). Modifying `motor.C0` on the
-- client (`restC0 * animDelta`) rotates every part sharing the same `group` rigidly around the
-- shoulder/hip/neck pivot at 60 FPS without Humanoid overhead or server replication jitter.
local function rigJoint(root: any, part: any, pivot: any, group: string)
	local motor = Instance.new("Motor6D")
	motor.Name = `Joint_{part.Name}`
	motor.Part0 = root
	motor.Part1 = part
	motor.C0 = pivot
	motor.C1 = part.CFrame:Inverse() * pivot
	motor:SetAttribute("Group", group)
	motor.Parent = root
end

local function addLight(parent: any, color: any)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 1.6
	light.Shadows = false
	light.Parent = parent
end

return {
	makePart = makePart,
	weld = weld,
	rigJoint = rigJoint,
	addLight = addLight,
}
