--!strict
--[[
	The ground lock-on ring under the locked enemy. CombatInput calls `update` every frame with the
	current target (or nil), so the parts are built once and moved, never rebuilt.
]]

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local LockIndicator = {}

-- Four outer brackets orbit one way, four inner ones the other, over a faint floor glow.
local LOCK_BRACKETS = 4
local LOCK_OUTER = Color3.fromRGB(255, 92, 92)
local LOCK_INNER = Color3.fromRGB(255, 228, 120)
local LOCK_SEGMENT_SIZE = Vector3.new(0.28, 0.14, 1.4)
local LOCK_SEGMENT_TRANSPARENCY = 0.25
local LOCK_GLOW_SIZE = Vector3.new(2, 0.08, 2)
local LOCK_GLOW = Color3.fromRGB(255, 110, 95)
local LOCK_GLOW_TRANSPARENCY = 0.78
local LOCK_PULSE_AMPLITUDE = 0.16
local LOCK_PULSE_RATE = 9
local LOCK_OUTER_GAP = 1.15
local LOCK_INNER_GAP = 0.55
local LOCK_FLOOR_LIFT = 0.16
local LOCK_OUTER_SPEED = 2.2
local LOCK_OUTER_WIDTH = 0.34
local LOCK_OUTER_HEIGHT = 0.16
local LOCK_OUTER_LENGTH = 0.92
local LOCK_OUTER_MIN_LENGTH = 1.6
local LOCK_OUTER_TRANSPARENCY = 0.24
local LOCK_INNER_SPEED = 3.0
local LOCK_INNER_LIFT = 0.04
local LOCK_INNER_WIDTH = 0.24
local LOCK_INNER_HEIGHT = 0.12
local LOCK_INNER_LENGTH = 0.78
local LOCK_INNER_MIN_LENGTH = 1.15
local LOCK_INNER_TRANSPARENCY = 0.18
local LOCK_GLOW_SPREAD = 1.95
local LOCK_GLOW_THICKNESS = 0.1
local LOCK_GLOW_SINK = 0.02

local lockArcs: { Part }? = nil
local lockCenterGlow: Part? = nil

-- Client-only DMC-style ground lock-on indicator beneath the currently locked enemy body:
-- 4 smooth curved orbiting bracket arcs + faint ForceField floor sheen (hollow center, no flat
-- solid pancake). Parented directly to `workspace` so target picking never latches onto it.
function LockIndicator.update(targetBody: BasePart?)
	if not targetBody or not targetBody:IsDescendantOf(workspace) then
		Vfx.destroyPartList(lockArcs)
		lockArcs = nil
		if lockCenterGlow then
			lockCenterGlow:Destroy()
			lockCenterGlow = nil
		end
		return
	end

	local arcs: { Part }
	if lockArcs then
		arcs = lockArcs
	else
		arcs = {}
		for i = 1, LOCK_BRACKETS * 2 do
			local isOuter = i <= LOCK_BRACKETS
			local col = if isOuter then LOCK_OUTER else LOCK_INNER
			local seg = Vfx.smoothPart(LOCK_SEGMENT_SIZE, CFrame.identity, col, LOCK_SEGMENT_TRANSPARENCY)
			seg.Name = `TargetLockArc_{i}`
			table.insert(arcs, seg)
		end
		lockArcs = arcs
	end

	local glow = lockCenterGlow
	if not glow or not glow.Parent then
		local created = Vfx.smoothPart(LOCK_GLOW_SIZE, CFrame.identity, LOCK_GLOW, LOCK_GLOW_TRANSPARENCY)
		created.Material = Enum.Material.ForceField
		created.Name = "TargetLockGlow"
		glow = created
		lockCenterGlow = created
	end

	local pos = targetBody.Position
	local baseRadius = math.max(targetBody.Size.X, targetBody.Size.Z) * 0.5
	local t = os.clock()
	local pulse = LOCK_PULSE_AMPLITUDE * math.sin(t * LOCK_PULSE_RATE)
	local outerR = baseRadius + LOCK_OUTER_GAP + pulse
	local innerR = baseRadius + LOCK_INNER_GAP - pulse * 0.5
	local floorY = math.max(pos.Y - targetBody.Size.Y * 0.5 + LOCK_FLOOR_LIFT, LOCK_FLOOR_LIFT)

	for i = 1, LOCK_BRACKETS do
		local outerSeg = arcs[i]
		if outerSeg and outerSeg.Parent then
			local a = t * LOCK_OUTER_SPEED + (i - 1) * (math.pi * 0.5)
			local pt = Vector3.new(pos.X + math.cos(a) * outerR, floorY, pos.Z + math.sin(a) * outerR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			outerSeg.Size = Vector3.new(
				LOCK_OUTER_WIDTH,
				LOCK_OUTER_HEIGHT,
				math.max(outerR * LOCK_OUTER_LENGTH, LOCK_OUTER_MIN_LENGTH)
			)
			outerSeg.CFrame = CFrame.lookAt(pt, pt + tangent)
			outerSeg.Transparency = LOCK_OUTER_TRANSPARENCY
		end
		local innerSeg = arcs[i + LOCK_BRACKETS]
		if innerSeg and innerSeg.Parent then
			local a = -t * LOCK_INNER_SPEED + (i - 1) * (math.pi * 0.5) + math.pi * 0.25
			local pt = Vector3.new(pos.X + math.cos(a) * innerR, floorY + LOCK_INNER_LIFT, pos.Z + math.sin(a) * innerR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			innerSeg.Size = Vector3.new(
				LOCK_INNER_WIDTH,
				LOCK_INNER_HEIGHT,
				math.max(innerR * LOCK_INNER_LENGTH, LOCK_INNER_MIN_LENGTH)
			)
			innerSeg.CFrame = CFrame.lookAt(pt, pt + tangent)
			innerSeg.Transparency = LOCK_INNER_TRANSPARENCY
		end
	end
	if glow and glow.Parent then
		local diam = outerR * LOCK_GLOW_SPREAD
		glow.Size = Vector3.new(diam, LOCK_GLOW_THICKNESS, diam)
		glow.CFrame = CFrame.new(pos.X, floorY - LOCK_GLOW_SINK, pos.Z)
	end
end

return LockIndicator
