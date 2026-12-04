--!strict
--[[
	Diegetic navigation arrow & open-gate beacon (`plans/gdd/loop.md`, `plans/gdd/ui.md`).

	Activates whenever all waves in a room are cleared and the North Cathedral Gate opens
	(`DoorOpen == true` and `RunState == "transition"` outside the Hub):
	  1. A glowing 3D directional arrow orbiting the local player's feet and pulsing toward the
	     open doorway (fading smoothly once the player arrives within `DOOR_GUIDE_HIDE_DISTANCE`).
	  2. Sequential animated floor chevrons along the North nave leading into the open archway.
	  3. An overhead Gothic waypoint sign (`▼ SIGUIENTE SALA ▼` / `▼ SIGUIENTE PISO ▼`) and
	     rising sanctum sparks at the open threshold.

	Tears down all visual instances immediately when the door closes or the next room begins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local DoorGuide = {}

local COLOR_PRIMARY = Color3.fromRGB(96, 242, 160)
local COLOR_GOLD = Color3.fromRGB(244, 214, 124)
local COLOR_DARK = Color3.fromRGB(16, 22, 20)
local COLOR_SPARK_TIP = Color3.fromRGB(180, 255, 220)

local RUNWAY_Z = { -42, -54, -66, -78 }
local SHAFT_SIZE = Vector3.new(0.46, 0.22, 2.3)
local WING_SIZE = Vector3.new(0.46, 0.24, 1.85)
local TAIL_SIZE = Vector3.new(0.32, 0.18, 1.25)
local CHEVRON_SIZE = Vector3.new(0.68, 0.14, 3.8)
local BEACON_ANCHOR_SIZE = Vector3.new(0.5, 0.5, 0.5)
local SPARKS_ANCHOR_SIZE = Vector3.new(16.0, 0.5, 3.0)
local WING_ANGLE_RAD = math.rad(42)
local HEAD_ANGLE_RAD = math.rad(40)

type GuideRig = {
	folder: Folder,
	-- Player-orbiting 3D arrow (head wings + shaft + trailing chevron)
	shaft: Part,
	wingL: Part,
	wingR: Part,
	tailL: Part,
	tailR: Part,
	arrowLight: PointLight,
	-- Floor runway chevrons leading into the North Gate
	runway: { { left: Part, right: Part, z: number } },
	-- Gate overhead beacon + rising threshold sparks
	beaconAnchor: Part,
	titleLabel: TextLabel,
	sparksAnchor: Part,
}

local activeWorld: Instance? = nil
local activeRig: GuideRig? = nil
local renderConn: RBXScriptConnection? = nil
local elapsedClock = 0

local function makeNeonBar(parent: Instance, name: string, size: Vector3, color: Color3, transparency: number): Part
	return Vfx.part({
		parent = parent,
		name = name,
		color = color,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Block,
		transparency = transparency,
		size = size,
	})
end

local function getActiveArenaPivot(): CFrame
	if not activeWorld then
		return CFrame.identity
	end
	local activeName = activeWorld:GetAttribute(Attr.World.ArenaModel)
	if type(activeName) == "string" and activeName ~= "" then
		local named = activeWorld:FindFirstChild(activeName)
		if named and named:IsA("Model") then
			return named:GetPivot()
		end
	end
	local fallback = activeWorld:FindFirstChild(Config.ARENA_MODEL)
	if fallback and fallback:IsA("Model") then
		return fallback:GetPivot()
	end
	return CFrame.identity
end

local function isGuideActive(): boolean
	if not activeWorld then
		return false
	end
	if activeWorld:GetAttribute(Attr.World.ServerMode) == "hub" then
		return false
	end
	return activeWorld:GetAttribute(Attr.World.DoorOpen) == true
		and activeWorld:GetAttribute(Attr.World.RunState) == "transition"
end

local function nextDestinationTitle(): string
	if not activeWorld then
		return "▼  SIGUIENTE SALA  ▼"
	end
	local room = tonumber(activeWorld:GetAttribute(Attr.World.Room)) or 1
	local roomCount = tonumber(activeWorld:GetAttribute(Attr.World.RoomCount)) or Config.ROOMS_PER_FLOOR
	local floor = tonumber(activeWorld:GetAttribute(Attr.World.Floor)) or 1
	local floorCount = tonumber(activeWorld:GetAttribute(Attr.World.FloorCount)) or Config.FLOORS_PER_RUN
	if room >= roomCount and floor < floorCount then
		return "▼  SIGUIENTE PISO  ▼"
	end
	return "▼  SIGUIENTE SALA  ▼"
end

local function destroyRig()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	if activeRig then
		if activeRig.folder.Parent then
			activeRig.folder:Destroy()
		end
		activeRig = nil
	end
end

local function createBeaconBillboard(container: Folder): (Part, TextLabel)
	local beaconAnchor = Vfx.part({
		parent = container,
		name = "DoorBeaconAnchor",
		color = COLOR_DARK,
		shape = Enum.PartType.Block,
		transparency = 1,
		size = BEACON_ANCHOR_SIZE,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NextRoomBeacon"
	billboard.Size = UDim2.fromOffset(220, 56)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 260
	billboard.Adornee = beaconAnchor
	billboard.Parent = beaconAnchor

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = COLOR_DARK
	frame.BackgroundTransparency = 0.16
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_PRIMARY
	stroke.Thickness = 2
	stroke.Parent = frame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -12, 0, 28)
	titleLabel.Position = UDim2.fromOffset(6, 4)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextSize = 15
	titleLabel.TextColor3 = COLOR_PRIMARY
	titleLabel.TextStrokeTransparency = 0.45
	titleLabel.Text = nextDestinationTitle()
	titleLabel.Parent = frame

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.new(1, -12, 0, 18)
	subLabel.Position = UDim2.fromOffset(6, 32)
	subLabel.BackgroundTransparency = 1
	subLabel.Font = Enum.Font.GothamMedium
	subLabel.TextSize = 12
	subLabel.TextColor3 = COLOR_GOLD
	subLabel.Text = "Cruza el portón abierto"
	subLabel.Parent = frame

	return beaconAnchor, titleLabel
end

local function createThresholdSparks(container: Folder): Part
	local sparksAnchor = Vfx.part({
		parent = container,
		name = "DoorThresholdSparks",
		color = COLOR_PRIMARY,
		shape = Enum.PartType.Block,
		transparency = 1,
		size = SPARKS_ANCHOR_SIZE,
	})

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, COLOR_GOLD),
		ColorSequenceKeypoint.new(0.5, COLOR_PRIMARY),
		ColorSequenceKeypoint.new(1, COLOR_SPARK_TIP),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(1.1, 2.0)
	emitter.Rate = 24
	emitter.Speed = NumberRange.new(4, 8)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.85
	emitter.Parent = sparksAnchor
	return sparksAnchor
end

local function createRig(): GuideRig
	local container = Instance.new("Folder")
	container.Name = "DoorGuideVisuals"
	container.Parent = workspace

	-- Player-orbiting 3D glowing arrow parts.
	local shaft = makeNeonBar(container, "ArrowShaft", SHAFT_SIZE, COLOR_GOLD, 0.14)
	local wingL = makeNeonBar(container, "ArrowWingL", WING_SIZE, COLOR_PRIMARY, 0.08)
	local wingR = makeNeonBar(container, "ArrowWingR", WING_SIZE, COLOR_PRIMARY, 0.08)
	local tailL = makeNeonBar(container, "ArrowTailL", TAIL_SIZE, COLOR_GOLD, 0.35)
	local tailR = makeNeonBar(container, "ArrowTailR", TAIL_SIZE, COLOR_GOLD, 0.35)

	local arrowLight = Instance.new("PointLight")
	arrowLight.Color = COLOR_PRIMARY
	arrowLight.Range = 14
	arrowLight.Brightness = 1.6
	arrowLight.Parent = shaft

	-- Sequential floor chevrons leading straight into the open North Cathedral Gate.
	local runway: { { left: Part, right: Part, z: number } } = {}
	for idx, zPos in ipairs(RUNWAY_Z) do
		local cLeft = makeNeonBar(container, `RunwayChevronL_{idx}`, CHEVRON_SIZE, COLOR_PRIMARY, 0.4)
		local cRight = makeNeonBar(container, `RunwayChevronR_{idx}`, CHEVRON_SIZE, COLOR_PRIMARY, 0.4)
		table.insert(runway, { left = cLeft, right = cRight, z = zPos })
	end

	local beaconAnchor, titleLabel = createBeaconBillboard(container)
	local sparksAnchor = createThresholdSparks(container)

	return {
		folder = container,
		shaft = shaft,
		wingL = wingL,
		wingR = wingR,
		tailL = tailL,
		tailR = tailR,
		arrowLight = arrowLight,
		runway = runway,
		beaconAnchor = beaconAnchor,
		titleLabel = titleLabel,
		sparksAnchor = sparksAnchor,
	}
end

local function stepRig(dt: number)
	local rig = activeRig
	if not rig then
		return
	end
	if not isGuideActive() then
		destroyRig()
		return
	end

	elapsedClock += dt
	local pivot = getActiveArenaPivot()
	local gateLocalZ = (Config.BLAST_DOOR_TRIGGER_Z or -80) - 6
	local gateWorld = pivot:PointToWorldSpace(Vector3.new(0, 0, gateLocalZ))

	-- Overhead waypoint sign gently bobbing above the open archway.
	local bob = math.sin(elapsedClock * 3.2) * 0.65
	rig.beaconAnchor.CFrame = pivot * CFrame.new(0, 14.2 + bob, gateLocalZ - 1.5)
	rig.sparksAnchor.CFrame = pivot * CFrame.new(0, 0.4, gateLocalZ - 2.0)
	rig.titleLabel.Text = nextDestinationTitle()

	-- Sequential glowing runway chevrons flowing northward into the open gate.
	local count = #rig.runway
	for i, chev in ipairs(rig.runway) do
		local wave = (elapsedClock * 1.9 - (i - 1) * (1 / count)) % 1
		-- Smooth bell peak as each chevron lights up in sequence toward the door.
		local glow = math.max(0, math.sin(wave * math.pi))
		local baseCF = pivot * CFrame.new(0, 0.22, chev.z - glow * 0.9)
		chev.left.CFrame = baseCF * CFrame.new(-1.22, 0, 1.32) * CFrame.Angles(0, -WING_ANGLE_RAD, 0)
		chev.right.CFrame = baseCF * CFrame.new(1.22, 0, 1.32) * CFrame.Angles(0, WING_ANGLE_RAD, 0)
		local tr = 0.72 - 0.62 * glow
		local color = COLOR_GOLD:Lerp(COLOR_PRIMARY, glow)
		chev.left.Transparency = tr
		chev.right.Transparency = tr
		chev.left.Color = color
		chev.right.Color = color
	end

	-- Player-orbiting 3D directional arrow pointing straight toward the open gate.
	local localPlayer = Players.LocalPlayer
	local character = localPlayer and localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local showArrow = false
	if root and root:IsA("BasePart") then
		local rootPos = root.Position
		local flat = Vector3.new(gateWorld.X - rootPos.X, 0, gateWorld.Z - rootPos.Z)
		local dist = flat.Magnitude
		local hideDist = Config.DOOR_GUIDE_HIDE_DISTANCE or 11
		if dist > 2.5 then
			local dir = flat / dist
			-- Fade arrow smoothly as player approaches within `hideDist` studs of the open gate.
			local vis = math.clamp((dist - hideDist * 0.55) / (hideDist * 0.45), 0, 1)
			if vis > 0.02 then
				showArrow = true
				local orbit = Config.DOOR_GUIDE_ORBIT_RADIUS or 5.8
				local pulse = 0.5 + 0.5 * math.sin(elapsedClock * 5.2)
				local forwardPush = pulse * 1.15
				local hoverY = pivot.Position.Y + 0.85 + math.sin(elapsedClock * 4.0) * 0.14
				local center = Vector3.new(rootPos.X, hoverY, rootPos.Z) + dir * (orbit + forwardPush)
				local arrowCF = CFrame.lookAt(center, center + dir)

				-- Main arrowhead + glowing shaft (left wing turns -Y so its front tip meets the apex).
				rig.shaft.CFrame = arrowCF * CFrame.new(0, 0, 0.95)
				rig.wingL.CFrame = arrowCF * CFrame.new(-0.58, 0, -0.35) * CFrame.Angles(0, -HEAD_ANGLE_RAD, 0)
				rig.wingR.CFrame = arrowCF * CFrame.new(0.58, 0, -0.35) * CFrame.Angles(0, HEAD_ANGLE_RAD, 0)

				-- Secondary trailing chevron flowing forward toward the arrowhead.
				local tailPhase = (elapsedClock * 2.1) % 1
				local tailOffset = 2.65 - tailPhase * 1.15
				local tailFade = math.sin(tailPhase * math.pi)
				rig.tailL.CFrame = arrowCF * CFrame.new(-0.40, 0, tailOffset) * CFrame.Angles(0, -HEAD_ANGLE_RAD, 0)
				rig.tailR.CFrame = arrowCF * CFrame.new(0.40, 0, tailOffset) * CFrame.Angles(0, HEAD_ANGLE_RAD, 0)

				local headTr = 1 - (0.86 + 0.12 * pulse) * vis
				local shaftTr = 1 - (0.78 + 0.16 * pulse) * vis
				local tailTr = 1 - (0.68 * tailFade) * vis
				rig.shaft.Transparency = shaftTr
				rig.wingL.Transparency = headTr
				rig.wingR.Transparency = headTr
				rig.tailL.Transparency = tailTr
				rig.tailR.Transparency = tailTr
				rig.arrowLight.Brightness = (1.3 + 0.7 * pulse) * vis
			end
		end
	end

	if not showArrow then
		rig.shaft.Transparency = 1
		rig.wingL.Transparency = 1
		rig.wingR.Transparency = 1
		rig.tailL.Transparency = 1
		rig.tailR.Transparency = 1
		rig.arrowLight.Brightness = 0
	end
end

local function refresh()
	if isGuideActive() then
		if not activeRig then
			elapsedClock = 0
			activeRig = createRig()
			renderConn = RunService.RenderStepped:Connect(stepRig)
		end
	else
		destroyRig()
	end
end

function DoorGuide.start()
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		activeWorld = world
		world:GetAttributeChangedSignal(Attr.World.DoorOpen):Connect(refresh)
		world:GetAttributeChangedSignal(Attr.World.RunState):Connect(refresh)
		world:GetAttributeChangedSignal(Attr.World.ServerMode):Connect(refresh)
		world:GetAttributeChangedSignal(Attr.World.Room):Connect(refresh)
		refresh()
	end)
end

return DoorGuide
