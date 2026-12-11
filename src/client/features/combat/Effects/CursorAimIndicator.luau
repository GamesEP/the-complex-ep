--!strict
--[[
	Pooled ground aim indicator for Mouse Aim mode: a crisp gothic ground reticle at the cursor's
	floor-plane point plus a subtle directional chevron at the player's feet pointing along the
	live cursor aim vector.

	Built once and moved in `RenderStepped` (zero per-frame allocations, matching `LockIndicator`).
	Parented directly to `workspace` so target picking never sees it. See docs/controls.md.
]]

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local CursorAimIndicator = {}

local RETICLE_TICKS = 4
local RETICLE_COLOR = Color3.fromRGB(235, 190, 105)
local RETICLE_CORE_COLOR = Color3.fromRGB(255, 130, 75)
local CHEVRON_COLOR = Color3.fromRGB(235, 175, 90)
local RETICLE_RADIUS = 1.05
local RETICLE_TICK_SIZE = Vector3.new(0.16, 0.08, 0.62)
local RETICLE_CORE_SIZE = Vector3.new(0.32, 0.08, 0.32)
local RETICLE_SPIN_SPEED = 1.4
local RETICLE_TRANSPARENCY = 0.28
local CORE_TRANSPARENCY = 0.22
local CHEVRON_OFFSET = 3.1
local CHEVRON_WING_SIZE = Vector3.new(0.18, 0.08, 1.05)
local CHEVRON_WING_ANGLE = math.rad(34)
local CHEVRON_WING_SPREAD = 0.36
local CHEVRON_TRANSPARENCY = 0.32
local FLOOR_LIFT = 0.14
local ROOT_HALF_HEIGHT = 2.8

local reticleParts: { Part }? = nil
local corePart: Part? = nil
local chevronParts: { Part }? = nil

local function clearAll()
	Vfx.destroyPartList(reticleParts)
	reticleParts = nil
	Vfx.destroyPartList(chevronParts)
	chevronParts = nil
	if corePart then
		corePart:Destroy()
		corePart = nil
	end
end

local function buildParts(count: number, size: Vector3, color: Color3, transparency: number, name: string): { Part }
	local list: { Part } = {}
	for i = 1, count do
		local seg = Vfx.smoothPart(size, CFrame.identity, color, transparency)
		seg.Name = `{name}_{i}`
		table.insert(list, seg)
	end
	return list
end

local function ensureParts(): ({ Part }, Part, { Part })
	local ticks: { Part } = reticleParts
		or buildParts(RETICLE_TICKS, RETICLE_TICK_SIZE, RETICLE_COLOR, RETICLE_TRANSPARENCY, "CursorReticleTick")
	reticleParts = ticks

	local existingCore = corePart
	local core: Part = if existingCore and existingCore.Parent
		then existingCore
		else Vfx.smoothPart(RETICLE_CORE_SIZE, CFrame.identity, RETICLE_CORE_COLOR, CORE_TRANSPARENCY)
	core.Name = "CursorReticleCore"
	corePart = core

	local wings: { Part } = chevronParts
		or buildParts(2, CHEVRON_WING_SIZE, CHEVRON_COLOR, CHEVRON_TRANSPARENCY, "CursorAimChevron")
	chevronParts = wings

	return ticks, core, wings
end

function CursorAimIndicator.update(root: BasePart?, cursorPoint: Vector3?, cursorDir: Vector3?)
	if not root or not cursorPoint or not cursorDir or not root:IsDescendantOf(workspace) then
		clearAll()
		return
	end

	local ticks, core, wings = ensureParts()
	local floorY = math.max(root.Position.Y - ROOT_HALF_HEIGHT + FLOOR_LIFT, FLOOR_LIFT)
	local t = os.clock()

	-- Four orbiting reticle ticks around the cursor floor intersection.
	for i = 1, RETICLE_TICKS do
		local seg = ticks[i]
		if seg and seg.Parent then
			local angle = t * RETICLE_SPIN_SPEED + (i - 1) * (math.pi * 0.5)
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local pos = Vector3.new(cursorPoint.X, floorY, cursorPoint.Z) + radial * RETICLE_RADIUS
			seg.CFrame = CFrame.lookAt(pos, pos + radial)
		end
	end
	if core and core.Parent then
		core.CFrame = CFrame.new(cursorPoint.X, floorY, cursorPoint.Z) * CFrame.Angles(0, math.rad(45) + t * 2, 0)
	end

	-- Two-wing directional chevron just ahead of the character pointing along `cursorDir`.
	local side = Vector3.new(-cursorDir.Z, 0, cursorDir.X)
	local apex = Vector3.new(root.Position.X, floorY, root.Position.Z) + cursorDir * CHEVRON_OFFSET
	local leftWing = wings[1]
	if leftWing and leftWing.Parent then
		local pos = apex - cursorDir * 0.35 - side * CHEVRON_WING_SPREAD
		leftWing.CFrame = CFrame.lookAt(pos, pos + cursorDir) * CFrame.Angles(0, CHEVRON_WING_ANGLE, 0)
	end
	local rightWing = wings[2]
	if rightWing and rightWing.Parent then
		local pos = apex - cursorDir * 0.35 + side * CHEVRON_WING_SPREAD
		rightWing.CFrame = CFrame.lookAt(pos, pos + cursorDir) * CFrame.Angles(0, -CHEVRON_WING_ANGLE, 0)
	end
end

return CursorAimIndicator
