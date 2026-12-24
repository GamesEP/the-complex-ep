--!strict
--[[
	The North Blast Door of the active arena: finds its parts by name, tweens it open and shut,
	and remembers when it last opened (docs/run.md). `init.luau` owns the `DoorOpen` attribute.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local BlastDoor = {}

export type Context = {
	getActiveArena: () -> Model?,
	setAttribute: (open: boolean) -> (),
}

local ctx: Context = nil :: any

-- Cached closed CFrames & hardware offsets for the active arena's `BlastDoor` (cleared on swap).
type TrimOffset = { part: BasePart, offset: CFrame }
type PortcullisSpike = { part: BasePart, closed: CFrame }

local doorArenaRef: Instance? = nil
local doorLeftClosed: CFrame? = nil
local doorRightClosed: CFrame? = nil
local doorLeftTrims: { TrimOffset } = {}
local doorRightTrims: { TrimOffset } = {}
local doorPortcullis: { PortcullisSpike } = {}
local doorAnimConn: RBXScriptConnection? = nil
local doorOpenAlpha = 0
local doorStatusBaseColor: Color3? = nil
local doorOpenedAt = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

function BlastDoor.init(context: Context)
	ctx = context
end

-- Server time of the last open, 0 while shut.
function BlastDoor.openedAt(): number
	return doorOpenedAt
end

local function cancelDoorAnim()
	if doorAnimConn then
		doorAnimConn:Disconnect()
		doorAnimConn = nil
	end
end

local function collectTrimOffsets(leaf: BasePart, closedCF: CFrame): { TrimOffset }
	local out: { TrimOffset } = {}
	for _, child in ipairs(leaf:GetChildren()) do
		if child:IsA("BasePart") then
			table.insert(out, {
				part = child,
				offset = closedCF:ToObjectSpace(child.CFrame),
			})
		end
	end
	return out
end

local function swingLeafCFrame(closedCF: CFrame, size: Vector3, side: number, swingRad: number): CFrame
	-- Rotate around the outer stone-jamb hinge (`X = ±size.X/2, Z = -size.Z/2`) inward into the
	-- recessed northern cathedral passage (`side = -1` -> `+swingRad`, `side = +1` -> `-swingRad`).
	local hingeLocal = Vector3.new(side * (size.X * 0.5), 0, -size.Z * 0.5)
	local hingeWorld = closedCF * CFrame.new(hingeLocal)
	return hingeWorld * CFrame.Angles(0, -side * swingRad, 0) * CFrame.new(-hingeLocal)
end

local function applyBlastDoorPose(blastDoor: Instance, alpha: number)
	local clamped = math.clamp(alpha, 0, 1)
	doorOpenAlpha = clamped

	-- Stage 1 (0.00..0.45): heavy iron portcullis spikes rise cleanly into the stone header.
	local portT = math.clamp(clamped / 0.45, 0, 1)
	local portEase = 1 - (1 - portT) ^ 3
	local lift = (Config.BLAST_DOOR_PORTCULLIS_LIFT or 4.4) * portEase
	for _, spike in ipairs(doorPortcullis) do
		if spike.part.Parent then
			spike.part.CFrame = spike.closed + Vector3.new(0, lift, 0)
		end
	end

	-- Stage 2 (0.12..1.00): heavy oak double doors swing inward on their outer stone hinges.
	local leafT = math.clamp((clamped - 0.12) / 0.88, 0, 1)
	local leafEase = if leafT < 0.5 then 4 * leafT * leafT * leafT else 1 - ((-2 * leafT + 2) ^ 3) / 2
	local swingRad = math.rad(Config.BLAST_DOOR_SWING_DEG or 98) * leafEase
	local isBlocked = clamped < 0.25

	local left = blastDoor:FindFirstChild("DoorLeft")
	if left and left:IsA("BasePart") and doorLeftClosed then
		local cf = swingLeafCFrame(doorLeftClosed, left.Size, -1, swingRad)
		left.CFrame = cf
		left.CanCollide = isBlocked
		for _, trim in ipairs(doorLeftTrims) do
			if trim.part.Parent then
				trim.part.CFrame = cf * trim.offset
			end
		end
	end

	local right = blastDoor:FindFirstChild("DoorRight")
	if right and right:IsA("BasePart") and doorRightClosed then
		local cf = swingLeafCFrame(doorRightClosed, right.Size, 1, swingRad)
		right.CFrame = cf
		right.CanCollide = isBlocked
		for _, trim in ipairs(doorRightTrims) do
			if trim.part.Parent then
				trim.part.CFrame = cf * trim.offset
			end
		end
	end

	-- Stage 3 (0.18..1.00): reveal the glowing emerald sanctum portal veil & floor threshold.
	local glowT = math.clamp((clamped - 0.18) / 0.82, 0, 1)
	local portalGlow = blastDoor:FindFirstChild("DoorPortalGlow")
	if portalGlow and portalGlow:IsA("BasePart") then
		portalGlow.Transparency = 1 - 0.76 * glowT
		local portalLight = portalGlow:FindFirstChildOfClass("PointLight")
		if portalLight then
			portalLight.Brightness = 3.6 * glowT
		end
	end
	local portalFloor = blastDoor:FindFirstChild("DoorPortalFloor")
	if portalFloor and portalFloor:IsA("BasePart") then
		portalFloor.Transparency = 1 - 0.72 * glowT
	end

	local statusBar = blastDoor:FindFirstChild("DoorStatusBar")
	if statusBar and statusBar:IsA("BasePart") then
		local closedColor = doorStatusBaseColor or Color3.fromRGB(224, 174, 82)
		local openColor = Color3.fromRGB(84, 232, 148)
		local color = closedColor:Lerp(openColor, clamped)
		statusBar.Color = color
		local light = statusBar:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = color
			light.Brightness = 1.05 + 1.35 * clamped
		end
	end
end

function BlastDoor.setOpen(open: boolean, instant: boolean?)
	doorOpenedAt = if open then now() else 0
	ctx.setAttribute(open)
	cancelDoorAnim()
	local arena = ctx.getActiveArena()
	if arena ~= doorArenaRef then
		doorArenaRef = arena
		doorLeftClosed = nil
		doorRightClosed = nil
		doorLeftTrims = {}
		doorRightTrims = {}
		doorPortcullis = {}
		doorStatusBaseColor = nil
		doorOpenAlpha = 0
	end
	local blastDoor = arena and arena:FindFirstChild("BlastDoor")
	if not blastDoor then
		return
	end
	local left = blastDoor:FindFirstChild("DoorLeft")
	local right = blastDoor:FindFirstChild("DoorRight")
	local statusBar = blastDoor:FindFirstChild("DoorStatusBar")

	if left and left:IsA("BasePart") and not doorLeftClosed then
		doorLeftClosed = left.CFrame
		doorLeftTrims = collectTrimOffsets(left, left.CFrame)
	end
	if right and right:IsA("BasePart") and not doorRightClosed then
		doorRightClosed = right.CFrame
		doorRightTrims = collectTrimOffsets(right, right.CFrame)
	end
	if #doorPortcullis == 0 then
		for _, child in ipairs(blastDoor:GetChildren()) do
			if child:IsA("BasePart") and string.sub(child.Name, 1, 16) == "PortcullisTooth_" then
				table.insert(doorPortcullis, { part = child, closed = child.CFrame })
			end
		end
	end
	if statusBar and statusBar:IsA("BasePart") and not doorStatusBaseColor then
		doorStatusBaseColor = statusBar.Color
	end

	local targetAlpha = if open then 1 else 0
	local dur = if instant then 0 else (Config.BLAST_DOOR_ANIM_SECONDS or 1.15)
	if dur <= 0 or math.abs(doorOpenAlpha - targetAlpha) < 0.001 then
		applyBlastDoorPose(blastDoor, targetAlpha)
		return
	end

	local startAlpha = doorOpenAlpha
	local elapsed = 0
	local capturedArena = arena
	doorAnimConn = RunService.Heartbeat:Connect(function(dt: number)
		if capturedArena ~= doorArenaRef or not blastDoor.Parent then
			cancelDoorAnim()
			return
		end
		elapsed += dt
		local t = math.clamp(elapsed / dur, 0, 1)
		local alpha = startAlpha + (targetAlpha - startAlpha) * t
		applyBlastDoorPose(blastDoor, alpha)
		if t >= 1 then
			cancelDoorAnim()
		end
	end)
end

return BlastDoor
