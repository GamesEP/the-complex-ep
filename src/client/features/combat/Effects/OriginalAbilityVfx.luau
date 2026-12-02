--!strict
--[[
	The three original abilities, which keep their own remotes (docs/abilities.md): Torbellino
	(spin), Estocada (stinger) and Corte Final (overdrive: the channelled aura and the crescent
	waves it fires).
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.Parent.SoundPlayer)
local Common = require(script.Parent.Common)

local OriginalAbilityVfx = {}

-- Spin: a floor shock ring, ember burst, flash, wind dome, and two opposing six-segment blade ribbons.
local SPIN_FLOOR_DROP = 1.8
local SPIN_RING_START_RADIUS = 2.2
local SPIN_RING_MIN_SPAN = 0.5
local SPIN_RING_COLOR = Color3.fromRGB(255, 200, 90)
local SPIN_RING_SECONDS = 0.36
local SPIN_RING_WIDTH = 0.55 * 1.25
local SPIN_EMBER_COLOR = Color3.fromRGB(255, 235, 150)
local SPIN_EMBER_FADE = Color3.fromRGB(255, 120, 40)
local SPIN_EMBER_COUNT = 18
local SPIN_EMBER_SPEED = NumberRange.new(18, 30)
local SPIN_EMBER_LIFETIME = NumberRange.new(0.25, 0.45)
local SPIN_EMBER_SIZE = 0.5
local SPIN_EMBER_SPREAD = 70
local SPIN_EMBER_DRAG = 4
local SPIN_FLASH_COLOR = Color3.fromRGB(255, 190, 90)
local SPIN_FLASH_RANGE_SCALE = 1.6
local SPIN_FLASH_SECONDS = 0.3
local SPIN_DOME_SIZE = 3.2
local SPIN_DOME_COLOR = Color3.fromRGB(255, 215, 120)
local SPIN_DOME_TRANSPARENCY = 0.32
local SPIN_DOME_SECONDS = 0.34
local SPIN_DOME_SPREAD = 1.65
local SPIN_BLADE_SEGMENTS = 6
local SPIN_TIP = Color3.fromRGB(255, 250, 225)
local SPIN_BODY = Color3.fromRGB(255, 205, 90)
local SPIN_TAIL = Color3.fromRGB(255, 130, 48)
local SPIN_SEGMENT_SIZE = Vector3.new(1.2, 0.22, 1.4)
local SPIN_SEGMENT_TRANSPARENCY = 0.14
local SPIN_SECONDS = 0.36
local SPIN_SEGMENT_STEP = math.rad(22)
-- Per frame: the ribbons turn at this rate and grow from 45% of the radius with an ease-out.
local SPIN_TURN_RATE = 20
local SPIN_START_REACH = 0.45
local SPIN_GROW_REACH = 0.55
local SPIN_FADE_FROM = 0.55
local SPIN_FADE_SPAN = 0.45
local SPIN_TAIL_SHRINK = 0.14
local SPIN_WOBBLE = 0.35
local SPIN_CHORD_OVERLAP = 1.38
local SPIN_MIN_CHORD = 0.45
local SPIN_RIBBON_WIDTH = 1.35
local SPIN_RIBBON_WIDTH_TAPER = 0.65
local SPIN_RIBBON_HEIGHT = 0.22
local SPIN_RIBBON_HEIGHT_TAPER = 0.5
local SPIN_RIBBON_TILT_DEG = 14
local SPIN_RIBBON_TRANSPARENCY = 0.1
local SPIN_RIBBON_TAIL_FADE = 0.65
local SPIN_RIBBON_END_FADE = 0.85

-- Stinger: a ribbon trail on the root, a needle glint ahead of the blade, echoes and skid marks.
local STINGER_TRAIL_HALF_HEIGHT = 1.35
local STINGER_TRAIL_HEAD = Color3.fromRGB(255, 235, 190)
local STINGER_TRAIL_MID = Color3.fromRGB(255, 110, 60)
local STINGER_TRAIL_TAIL = Color3.fromRGB(220, 40, 80)
local STINGER_TRAIL_TRANSPARENCY = 0.25
local STINGER_TRAIL_MID_TRANSPARENCY = 0.68
local STINGER_TRAIL_WIDTH_TAIL = 0.05
local STINGER_TRAIL_LIFETIME = 0.28
-- The trail stops emitting just after the thrust ends, then lingers long enough for its tail to fade.
local STINGER_TRAIL_STOP_GRACE = 0.02
local STINGER_TRAIL_DEBRIS_GRACE = 0.36
local STINGER_NEEDLE_SIZE = Vector3.new(0.48, 0.48, 5.2)
local STINGER_NEEDLE_COLOR = Color3.fromRGB(255, 225, 155)
local STINGER_NEEDLE_TRANSPARENCY = 0.14
local STINGER_HALO_SIZE = Vector3.new(1.15, 0.85, 6.2)
local STINGER_HALO_COLOR = Color3.fromRGB(255, 90, 55)
local STINGER_HALO_TRANSPARENCY = 0.48
local STINGER_NEEDLE_SPAWN_LEAD = 3.0
local STINGER_HALO_SPAWN_LEAD = 2.6
local STINGER_SPAWN_AIM = 10
local STINGER_NEEDLE_LEAD = 3.2
local STINGER_HALO_LEAD = 2.8
local STINGER_AIM = 12
local STINGER_NEEDLE_FADE_SECONDS = 0.14
local STINGER_NEEDLE_END_SIZE = Vector3.new(0.08, 0.08, 7.5)
local STINGER_NEEDLE_DEBRIS = 0.18
local STINGER_HALO_FADE_SECONDS = 0.16
local STINGER_HALO_END_SIZE = Vector3.new(0.2, 0.2, 8.5)
local STINGER_HALO_DEBRIS = 0.2
local STINGER_ECHO_COLORS = {
	Color3.fromRGB(255, 145, 70),
	Color3.fromRGB(255, 90, 65),
	Color3.fromRGB(255, 60, 105),
}
local STINGER_ECHO_INTERVAL = 0.048
local STINGER_ECHO_TRANSPARENCY = 0.52
local STINGER_ECHO_FADE = 0.28
local STINGER_SKID_DROP = 2.45
local STINGER_SKID_SIZE = Vector3.new(0.85, 0.06, 2.8)
local STINGER_SKID_TRANSPARENCY = 0.55
local STINGER_SKID_SECONDS = 0.32
local STINGER_SKID_END_SIZE = Vector3.new(0.3, 0.04, 3.6)

-- Over Drive charge: four outer arcs closing in and four inner ones opening out, counter-rotating.
local OD_CHARGE_MIN_SECONDS = 0.1
local OD_CHARGE_ARCS = 4
local OD_CHARGE_OUTER_SIZE = Vector3.new(0.34, 0.18, 2.2)
local OD_CHARGE_OUTER_COLOR = Color3.fromRGB(215, 65, 255)
local OD_CHARGE_OUTER_SPAWN_TRANSPARENCY = 0.38
local OD_CHARGE_INNER_SIZE = Vector3.new(0.24, 0.14, 1.4)
local OD_CHARGE_INNER_COLOR = Color3.fromRGB(255, 195, 255)
local OD_CHARGE_INNER_SPAWN_TRANSPARENCY = 0.28
local OD_CHARGE_FLOOR_DROP = 2.4
local OD_CHARGE_OUTER_RADIUS = 3.8
local OD_CHARGE_OUTER_CLOSE = 1.6
local OD_CHARGE_OUTER_JITTER_RATE = 26
local OD_CHARGE_OUTER_JITTER = 0.28
local OD_CHARGE_INNER_RADIUS = 1.3
local OD_CHARGE_INNER_OPEN = 1.8
local OD_CHARGE_INNER_JITTER_RATE = 30
local OD_CHARGE_INNER_JITTER = 0.18
local OD_CHARGE_OUTER_SPEED = 5.2
local OD_CHARGE_OUTER_SPEED_GAIN = 4.5
local OD_CHARGE_OUTER_WIDTH = 0.32
local OD_CHARGE_OUTER_HEIGHT = 0.18
local OD_CHARGE_OUTER_LENGTH = 1.05
local OD_CHARGE_OUTER_FADE = 0.48
local OD_CHARGE_OUTER_FADE_GAIN = 0.28
local OD_CHARGE_INNER_SPEED = 6.8
local OD_CHARGE_INNER_SPEED_GAIN = 5.0
local OD_CHARGE_INNER_LIFT = 0.08
local OD_CHARGE_INNER_WIDTH = 0.24
local OD_CHARGE_INNER_HEIGHT = 0.14
local OD_CHARGE_INNER_LENGTH = 0.95
local OD_CHARGE_INNER_FADE = 0.42
local OD_CHARGE_INNER_FADE_GAIN = 0.24

-- Over Drive wave: a seven-segment crescent with a ribbon trail between its tips, flying downrange.
local OD_WAVE_FINAL_SCALE = 1.32
local OD_WAVE_SCALE = 0.94
local OD_WAVE_SCALE_STEP = 0.08
local OD_WAVE_ROLL_FIRST = math.rad(34)
local OD_WAVE_ROLL_SECOND = math.rad(-34)
local OD_WAVE_ROLL_FINAL = math.rad(6)
local OD_WAVE_FINAL = Color3.fromRGB(255, 65, 95)
local OD_WAVE_SECOND = Color3.fromRGB(255, 75, 200)
local OD_WAVE_FIRST = Color3.fromRGB(185, 70, 255)
local OD_WAVE_CORE_FINAL = Color3.fromRGB(255, 240, 150)
local OD_WAVE_CORE = Color3.fromRGB(255, 225, 255)
local OD_WAVE_ARC_RADIUS = 4.6
local OD_WAVE_HALF_SPAN = math.rad(58)
local OD_WAVE_SEGMENTS = 7
local OD_WAVE_TRAVEL_SECONDS = 0.46
local OD_WAVE_TIP_REACH = 0.92
local OD_WAVE_TRAIL_MID_AT = 0.35
local OD_WAVE_TRAIL_TRANSPARENCY = 0.35
local OD_WAVE_TRAIL_MID_TRANSPARENCY = 0.78
local OD_WAVE_TRAIL_LIFETIME = 0.16
local OD_WAVE_CHORD_OVERLAP = 1.48
local OD_WAVE_TAPER_RATE = 1.35
local OD_WAVE_MIN_TAPER = 0.18
local OD_WAVE_OUTER_WIDTH = 0.28
local OD_WAVE_OUTER_DEPTH = 2.3
local OD_WAVE_OUTER_TRANSPARENCY = 0.18
local OD_WAVE_CORE_WIDTH = 0.14
local OD_WAVE_CORE_CHORD = 0.94
local OD_WAVE_CORE_DEPTH = 1.05
local OD_WAVE_CORE_TRANSPARENCY = 0.04
local OD_WAVE_CORE_LEAD = 0.35
local OD_WAVE_LIFT = 0.35
local OD_WAVE_START_DISTANCE = 3.0
local OD_WAVE_OUTER_FADE_SPAN = 0.82
local OD_WAVE_CORE_FADE_SPAN = 0.96
local OD_WAVE_FADE_FROM = 0.62
local OD_WAVE_FADE_SPAN = 0.38
local OD_WAVE_DEBRIS = 0.2

-- Positions the twin opposing 6-segment whirlwind blade ribbons for one frame.
local function updateSpinRibbons(segs: { Part }, pos: Vector3, radius: number, elapsed: number, u: number)
	local baseAngle = elapsed * SPIN_TURN_RATE
	local curR = radius * (SPIN_START_REACH + SPIN_GROW_REACH * (1 - (1 - u) * (1 - u)))
	local fade = if u > SPIN_FADE_FROM then (u - SPIN_FADE_FROM) / SPIN_FADE_SPAN else 0
	for bladeIdx = 0, 1 do
		local bladeBase = baseAngle + bladeIdx * math.pi
		local tilt = if bladeIdx == 0 then 1 else -1
		for seg = 1, SPIN_BLADE_SEGMENTS do
			local p = segs[bladeIdx * SPIN_BLADE_SEGMENTS + seg]
			local a0 = bladeBase - (seg - 1) * SPIN_SEGMENT_STEP
			local a1 = bladeBase - seg * SPIN_SEGMENT_STEP
			local frac = (seg - 1) / (SPIN_BLADE_SEGMENTS - 1)
			local rSeg = curR * (1 - frac * SPIN_TAIL_SHRINK)
			local pt0 = Vector3.new(
				pos.X + math.cos(a0) * rSeg,
				pos.Y + math.sin(a0) * SPIN_WOBBLE * tilt,
				pos.Z + math.sin(a0) * rSeg
			)
			local pt1 = Vector3.new(
				pos.X + math.cos(a1) * rSeg,
				pos.Y + math.sin(a1) * SPIN_WOBBLE * tilt,
				pos.Z + math.sin(a1) * rSeg
			)
			local mid = (pt0 + pt1) * 0.5
			local chord = math.max((pt1 - pt0).Magnitude * SPIN_CHORD_OVERLAP, SPIN_MIN_CHORD)
			p.Size = Vector3.new(
				SPIN_RIBBON_WIDTH * (1 - frac * SPIN_RIBBON_WIDTH_TAPER),
				SPIN_RIBBON_HEIGHT * (1 - frac * SPIN_RIBBON_HEIGHT_TAPER),
				chord
			)
			p.CFrame = CFrame.lookAt(mid, pt0) * CFrame.Angles(0, 0, math.rad(SPIN_RIBBON_TILT_DEG * tilt))
			p.Transparency =
				math.clamp(SPIN_RIBBON_TRANSPARENCY + frac * SPIN_RIBBON_TAIL_FADE + fade * SPIN_RIBBON_END_FADE, 0, 1)
		end
	end
end

-- Silky 360° whirlwind spin: twin opposing curved golden-amber blade ribbons + smooth Beam
-- floor shock ring + flying embers, flash, and soft ForceField wind dome.
function OriginalAbilityVfx.spin(root: BasePart)
	local radius = Config.SPIN_RADIUS
	local origin = root.Position - Vector3.new(0, SPIN_FLOOR_DROP, 0)
	Vfx.ring({
		position = origin,
		from = SPIN_RING_START_RADIUS,
		to = math.max(radius, SPIN_RING_START_RADIUS + SPIN_RING_MIN_SPAN),
		color = SPIN_RING_COLOR,
		duration = SPIN_RING_SECONDS,
		width = SPIN_RING_WIDTH,
	})
	-- Embers flung off the blades, flat and outward, so the whirl leaves something in the air.
	Vfx.burst({
		position = root.Position,
		color = SPIN_EMBER_COLOR,
		fadeTo = SPIN_EMBER_FADE,
		count = SPIN_EMBER_COUNT,
		speed = SPIN_EMBER_SPEED,
		lifetime = SPIN_EMBER_LIFETIME,
		size = SPIN_EMBER_SIZE,
		spread = SPIN_EMBER_SPREAD,
		drag = SPIN_EMBER_DRAG,
	})
	Vfx.flash({
		position = root.Position,
		color = SPIN_FLASH_COLOR,
		range = radius * SPIN_FLASH_RANGE_SCALE,
		duration = SPIN_FLASH_SECONDS,
	})

	Vfx.spawnTweenedPart({
		size = Vector3.one * SPIN_DOME_SIZE,
		cframe = CFrame.new(root.Position),
		color = SPIN_DOME_COLOR,
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = SPIN_DOME_TRANSPARENCY,
		duration = SPIN_DOME_SECONDS,
		goal = { Size = Vector3.one * (radius * SPIN_DOME_SPREAD), Transparency = 1 },
	})

	local model = Instance.new("Model")
	model.Name = "PlayerSpinRibbons"
	model.Parent = workspace

	local segs: { Part } = {}
	for i = 1, SPIN_BLADE_SEGMENTS * 2 do
		local segIdx = ((i - 1) % SPIN_BLADE_SEGMENTS) + 1
		local color = if segIdx == 1 then SPIN_TIP elseif segIdx <= 3 then SPIN_BODY else SPIN_TAIL
		local p = Vfx.smoothPart(SPIN_SEGMENT_SIZE, CFrame.new(root.Position), color, SPIN_SEGMENT_TRANSPARENCY)
		p.Parent = model
		table.insert(segs, p)
	end

	local startedAt = os.clock()
	local duration = SPIN_SECONDS
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local u = elapsed / duration
		if u >= 1 or not model.Parent or not root.Parent then
			conn:Disconnect()
			model:Destroy()
			return
		end
		updateSpinRibbons(segs, root.Position, radius, elapsed, u)
	end)

	SoundPlayer.play("playerSpin")
	PlayerAnimator.playLocal("spin")
end

-- Attach a clean, tapered ribbon Trail to the lunging character for the duration of the thrust.
local function attachStingerTrail(root: BasePart, duration: number)
	local topAtt = Instance.new("Attachment")
	topAtt.Position = Vector3.new(0, STINGER_TRAIL_HALF_HEIGHT, 0)
	topAtt.Parent = root

	local botAtt = Instance.new("Attachment")
	botAtt.Position = Vector3.new(0, -STINGER_TRAIL_HALF_HEIGHT, 0)
	botAtt.Parent = root

	local trail = Instance.new("Trail")
	trail.Attachment0 = topAtt
	trail.Attachment1 = botAtt
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, STINGER_TRAIL_HEAD),
		ColorSequenceKeypoint.new(0.45, STINGER_TRAIL_MID),
		ColorSequenceKeypoint.new(1, STINGER_TRAIL_TAIL),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, STINGER_TRAIL_TRANSPARENCY),
		NumberSequenceKeypoint.new(0.6, STINGER_TRAIL_MID_TRANSPARENCY),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, STINGER_TRAIL_WIDTH_TAIL),
	})
	trail.Lifetime = STINGER_TRAIL_LIFETIME
	trail.LightEmission = 1
	trail.FaceCamera = false
	trail.Parent = root

	task.delay(duration + STINGER_TRAIL_STOP_GRACE, function()
		if trail.Parent then
			trail.Enabled = false
		end
	end)
	Debris:AddItem(trail, duration + STINGER_TRAIL_DEBRIS_GRACE)
	Debris:AddItem(topAtt, duration + STINGER_TRAIL_DEBRIS_GRACE)
	Debris:AddItem(botAtt, duration + STINGER_TRAIL_DEBRIS_GRACE)
end

-- DMC-style Stinger piercing thrust: leaves crisp character afterimage echoes, a silky tapered
-- ribbon trail, a slim needle-tip glint ahead of the blade, and faint floor skid marks (no boxes).
function OriginalAbilityVfx.stinger(root: BasePart, direction: Vector3, isLocal: boolean?)
	local dir = Vfx.flatUnit(direction)
	local duration = Config.STINGER_DURATION
	local character = root.Parent

	if root.Parent then
		attachStingerTrail(root, duration)
	end

	-- Slim tapered energy needle gliding right at the blade tip during the thrust.
	local needle = Vfx.smoothPart(
		STINGER_NEEDLE_SIZE,
		CFrame.lookAt(root.Position + dir * STINGER_NEEDLE_SPAWN_LEAD, root.Position + dir * STINGER_SPAWN_AIM),
		STINGER_NEEDLE_COLOR,
		STINGER_NEEDLE_TRANSPARENCY
	)
	local halo = Vfx.smoothPart(
		STINGER_HALO_SIZE,
		CFrame.lookAt(root.Position + dir * STINGER_HALO_SPAWN_LEAD, root.Position + dir * STINGER_SPAWN_AIM),
		STINGER_HALO_COLOR,
		STINGER_HALO_TRANSPARENCY
	)

	-- Sample clean translucent silhouette echoes + faint floor skid marks along the thrust path.
	local startedAt = os.clock()
	local lastEchoAt = -1
	local echoIndex = 0
	local echoColors = STINGER_ECHO_COLORS

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= duration or not root.Parent then
			conn:Disconnect()
			TweenService:Create(
				needle,
				TweenInfo.new(STINGER_NEEDLE_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = STINGER_NEEDLE_END_SIZE, Transparency = 1 }
			):Play()
			TweenService:Create(
				halo,
				TweenInfo.new(STINGER_HALO_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = STINGER_HALO_END_SIZE, Transparency = 1 }
			):Play()
			Debris:AddItem(needle, STINGER_NEEDLE_DEBRIS)
			Debris:AddItem(halo, STINGER_HALO_DEBRIS)
			return
		end

		local curPos = root.Position
		local aimDir = Vfx.flatUnit(root.CFrame.LookVector, dir)
		needle.CFrame = CFrame.lookAt(curPos + aimDir * STINGER_NEEDLE_LEAD, curPos + aimDir * STINGER_AIM)
		halo.CFrame = CFrame.lookAt(curPos + aimDir * STINGER_HALO_LEAD, curPos + aimDir * STINGER_AIM)

		if elapsed - lastEchoAt >= STINGER_ECHO_INTERVAL then
			lastEchoAt = elapsed
			echoIndex += 1
			local tint = echoColors[((echoIndex - 1) % #echoColors) + 1]
			if character and character:IsA("Model") then
				Common.spawnCharacterEcho(character, tint, STINGER_ECHO_TRANSPARENCY, STINGER_ECHO_FADE)
			end
			-- Faint ground footprint / skid streak left behind the lunge.
			local skidPos = curPos - Vector3.new(0, STINGER_SKID_DROP, 0)
			Vfx.spawnTweenedPart({
				size = STINGER_SKID_SIZE,
				cframe = CFrame.lookAt(skidPos, skidPos + aimDir),
				color = tint,
				smooth = true,
				transparency = STINGER_SKID_TRANSPARENCY,
				duration = STINGER_SKID_SECONDS,
				goal = { Size = STINGER_SKID_END_SIZE, Transparency = 1 },
			})
		end
	end)

	if isLocal ~= false then
		SoundPlayer.play("playerDash")
		SoundPlayer.play("playerAttackHeavy")
		PlayerAnimator.playLocal("stinger")
	end
end

-- DMC-style Over Drive channeling aura: sleek converging counter-rotating curved energy arcs
-- around the swordsman (zero solid neon discs).
function OriginalAbilityVfx.playOverDriveCharge(root: BasePart, duration: number)
	local startedAt = os.clock()
	local dur = math.max(duration, OD_CHARGE_MIN_SECONDS)
	local model = Instance.new("Model")
	model.Name = "OverDriveChargeAura"
	model.Parent = workspace

	local outerArcs: { Part } = {}
	local innerArcs: { Part } = {}
	for _ = 1, OD_CHARGE_ARCS do
		local o = Vfx.smoothPart(
			OD_CHARGE_OUTER_SIZE,
			CFrame.new(root.Position),
			OD_CHARGE_OUTER_COLOR,
			OD_CHARGE_OUTER_SPAWN_TRANSPARENCY
		)
		o.Parent = model
		table.insert(outerArcs, o)
		local n = Vfx.smoothPart(
			OD_CHARGE_INNER_SIZE,
			CFrame.new(root.Position),
			OD_CHARGE_INNER_COLOR,
			OD_CHARGE_INNER_SPAWN_TRANSPARENCY
		)
		n.Parent = model
		table.insert(innerArcs, n)
	end

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= dur or not root.Parent or not model.Parent then
			conn:Disconnect()
			model:Destroy()
			return
		end
		local p = math.clamp(elapsed / dur, 0, 1)
		local floorY = root.Position.Y - OD_CHARGE_FLOOR_DROP
		local outerR = OD_CHARGE_OUTER_RADIUS
			- p * OD_CHARGE_OUTER_CLOSE
			+ math.sin(elapsed * OD_CHARGE_OUTER_JITTER_RATE) * OD_CHARGE_OUTER_JITTER
		local innerR = OD_CHARGE_INNER_RADIUS
			+ p * OD_CHARGE_INNER_OPEN
			+ math.cos(elapsed * OD_CHARGE_INNER_JITTER_RATE) * OD_CHARGE_INNER_JITTER
		-- The outer arcs warm from violet to rose as the channel fills.
		local outerCol = Color3.fromRGB(255, math.round(65 + p * 85), math.round(245 - p * 165))
		for i = 1, OD_CHARGE_ARCS do
			local oa = elapsed * (OD_CHARGE_OUTER_SPEED + p * OD_CHARGE_OUTER_SPEED_GAIN) + (i - 1) * (math.pi * 0.5)
			local opt =
				Vector3.new(root.Position.X + math.cos(oa) * outerR, floorY, root.Position.Z + math.sin(oa) * outerR)
			local otan = Vector3.new(-math.sin(oa), 0, math.cos(oa))
			outerArcs[i].Size =
				Vector3.new(OD_CHARGE_OUTER_WIDTH, OD_CHARGE_OUTER_HEIGHT, outerR * OD_CHARGE_OUTER_LENGTH)
			outerArcs[i].CFrame = CFrame.lookAt(opt, opt + otan)
			outerArcs[i].Color = outerCol
			outerArcs[i].Transparency = OD_CHARGE_OUTER_FADE - p * OD_CHARGE_OUTER_FADE_GAIN

			local ia = -elapsed * (OD_CHARGE_INNER_SPEED + p * OD_CHARGE_INNER_SPEED_GAIN)
				+ (i - 1) * (math.pi * 0.5)
				+ math.pi * 0.25
			local ipt = Vector3.new(
				root.Position.X + math.cos(ia) * innerR,
				floorY + OD_CHARGE_INNER_LIFT,
				root.Position.Z + math.sin(ia) * innerR
			)
			local itan = Vector3.new(-math.sin(ia), 0, math.cos(ia))
			innerArcs[i].Size =
				Vector3.new(OD_CHARGE_INNER_WIDTH, OD_CHARGE_INNER_HEIGHT, innerR * OD_CHARGE_INNER_LENGTH)
			innerArcs[i].CFrame = CFrame.lookAt(ipt, ipt + itan)
			innerArcs[i].Transparency = OD_CHARGE_INNER_FADE - p * OD_CHARGE_INNER_FADE_GAIN
		end
	end)
end

type WaveSegment = {
	outer: Part,
	core: Part,
	localCf: CFrame,
}

-- Invisible anchor carrier for the crescent's silky ribbon Trail from upper tip to lower tip.
local function buildWaveCarrier(
	waveModel: Model,
	halfSpan: number,
	arcRadius: number,
	primaryColor: Color3,
	coreColor: Color3
): (Part, Trail)
	local carrier = Instance.new("Part")
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.CastShadow = false
	carrier.Transparency = 1
	carrier.Size = Vector3.one * 0.2
	carrier.Parent = waveModel

	local topTip = Instance.new("Attachment")
	topTip.Position =
		Vector3.new(0, math.sin(halfSpan) * arcRadius * OD_WAVE_TIP_REACH, (1 - math.cos(halfSpan)) * arcRadius)
	topTip.Parent = carrier

	local botTip = Instance.new("Attachment")
	botTip.Position =
		Vector3.new(0, -math.sin(halfSpan) * arcRadius * OD_WAVE_TIP_REACH, (1 - math.cos(halfSpan)) * arcRadius)
	botTip.Parent = carrier

	local trail = Instance.new("Trail")
	trail.Attachment0 = topTip
	trail.Attachment1 = botTip
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, coreColor),
		ColorSequenceKeypoint.new(OD_WAVE_TRAIL_MID_AT, primaryColor),
		ColorSequenceKeypoint.new(1, primaryColor),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, OD_WAVE_TRAIL_TRANSPARENCY),
		NumberSequenceKeypoint.new(0.65, OD_WAVE_TRAIL_MID_TRANSPARENCY),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = OD_WAVE_TRAIL_LIFETIME
	trail.LightEmission = 1
	trail.Parent = carrier

	return carrier, trail
end

-- Build the smooth curved crescent moon slash: 7 overlapping tapered razor ellipsoids (outer
-- glow + incandescent leading cutting edge), widest at the bow and needle-sharp at both tips.
local function buildWaveSegments(
	waveModel: Model,
	halfSpan: number,
	arcRadius: number,
	scale: number,
	primaryColor: Color3,
	coreColor: Color3
): { WaveSegment }
	local segmentCount = OD_WAVE_SEGMENTS
	local segments: { WaveSegment } = {}
	local stepRad = (halfSpan * 2) / math.max(segmentCount - 1, 1)
	local segChord = arcRadius * stepRad * OD_WAVE_CHORD_OVERLAP

	for i = 1, segmentCount do
		local frac = (i - 1) / math.max(segmentCount - 1, 1) -- 0..1
		local theta = -halfSpan + frac * (halfSpan * 2)
		-- Smooth bell taper: full depth in the center of the crescent, razor-thin at both tips.
		local taper = math.max(math.cos(theta * OD_WAVE_TAPER_RATE), OD_WAVE_MIN_TAPER)
		local localY = math.sin(theta) * arcRadius
		local localZ = (1 - math.cos(theta)) * arcRadius
		-- Tilt each segment tangent to the curve in the Y-Z plane (leading bow faces -Z).
		local localCf = CFrame.new(0, localY, localZ) * CFrame.Angles(-theta, 0, 0)

		local outer = Vfx.smoothPart(
			Vector3.new(OD_WAVE_OUTER_WIDTH * scale, segChord, OD_WAVE_OUTER_DEPTH * scale * taper),
			CFrame.identity,
			primaryColor,
			OD_WAVE_OUTER_TRANSPARENCY
		)
		outer.Parent = waveModel

		local core = Vfx.smoothPart(
			Vector3.new(OD_WAVE_CORE_WIDTH * scale, segChord * OD_WAVE_CORE_CHORD, OD_WAVE_CORE_DEPTH * scale * taper),
			CFrame.identity,
			coreColor,
			OD_WAVE_CORE_TRANSPARENCY
		)
		core.Parent = waveModel

		table.insert(segments, {
			outer = outer,
			core = core,
			localCf = localCf,
		})
	end

	return segments
end

-- Curved razor-sharp DMC Over Drive crescent energy slash rocketing downrange (composed of
-- smooth tapered ellipsoid arc segments + silky Trail ribbon — zero rectangular blocks).
function OriginalAbilityVfx.overDriveWave(origin: Vector3, direction: Vector3, waveIndex: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local dir = flat.Unit
	local range = Config.OVERDRIVE_WAVE_RANGE
	local isFinal = waveIndex >= Config.OVERDRIVE_WAVES
	local scale = if isFinal then OD_WAVE_FINAL_SCALE else (OD_WAVE_SCALE + waveIndex * OD_WAVE_SCALE_STEP)
	-- Wave 1: diagonal right slash, Wave 2: diagonal left slash, Wave 3: towering vertical cleave.
	local roll = if waveIndex == 1
		then OD_WAVE_ROLL_FIRST
		elseif waveIndex == 2 then OD_WAVE_ROLL_SECOND
		else OD_WAVE_ROLL_FINAL
	local primaryColor = if isFinal then OD_WAVE_FINAL elseif waveIndex == 2 then OD_WAVE_SECOND else OD_WAVE_FIRST
	local coreColor = if isFinal then OD_WAVE_CORE_FINAL else OD_WAVE_CORE

	local arcRadius = OD_WAVE_ARC_RADIUS * scale
	local halfSpan = OD_WAVE_HALF_SPAN
	local travelTime = OD_WAVE_TRAVEL_SECONDS

	local waveModel = Instance.new("Model")
	waveModel.Name = "OverDriveCrescent"
	waveModel.Parent = workspace

	local carrier, trail = buildWaveCarrier(waveModel, halfSpan, arcRadius, primaryColor, coreColor)
	local segments = buildWaveSegments(waveModel, halfSpan, arcRadius, scale, primaryColor, coreColor)

	-- Position immediately on frame 0 so the Trail never stretches from world origin.
	local function placeAt(distance: number, fade: number)
		local pos = origin + dir * distance + Vector3.new(0, OD_WAVE_LIFT, 0)
		local baseCf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, roll)
		carrier.CFrame = baseCf
		for _, seg in ipairs(segments) do
			local worldCf = baseCf * seg.localCf
			seg.outer.CFrame = worldCf
			seg.core.CFrame = worldCf * CFrame.new(0, 0, -OD_WAVE_CORE_LEAD * scale)
			if fade > 0 then
				seg.outer.Transparency = OD_WAVE_OUTER_TRANSPARENCY + OD_WAVE_OUTER_FADE_SPAN * fade
				seg.core.Transparency = OD_WAVE_CORE_TRANSPARENCY + OD_WAVE_CORE_FADE_SPAN * fade
			end
		end
	end

	placeAt(OD_WAVE_START_DISTANCE, 0)

	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - startedAt) / travelTime
		if u >= 1 or not waveModel.Parent then
			conn:Disconnect()
			trail.Enabled = false
			for _, seg in ipairs(segments) do
				seg.outer.Transparency = 1
				seg.core.Transparency = 1
			end
			Debris:AddItem(waveModel, OD_WAVE_DEBRIS)
			return
		end
		-- Explosive initial slash velocity easing smoothly across the arena.
		local ease = 1 - (1 - u) * (1 - u)
		local dist = OD_WAVE_START_DISTANCE + (range - OD_WAVE_START_DISTANCE) * ease
		local fade = if u > OD_WAVE_FADE_FROM then (u - OD_WAVE_FADE_FROM) / OD_WAVE_FADE_SPAN else 0
		placeAt(dist, fade)
	end)
end

return OriginalAbilityVfx
