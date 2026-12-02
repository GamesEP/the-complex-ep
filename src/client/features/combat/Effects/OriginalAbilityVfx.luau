--!strict
--[[
	The three original abilities, which keep their own remotes (docs/abilities.md): Torbellino
	(pooled spiral cyclone via `SlashVfx.playFollow`), Estocada (stinger thrust with Mach rings
	and echoes) and Corte Final (overdrive channelled aura and crescent waves).
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local SlashVfx = require(Client.core.SlashVfx)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.Parent.SoundPlayer)
local Common = require(script.Parent.Common)

local OriginalAbilityVfx = {}

-- Stinger: a ribbon trail on the root, a needle glint ahead of the blade, echoes and Mach rings.
local STINGER_TRAIL_HALF_HEIGHT = 1.35
local STINGER_TRAIL_HEAD = Color3.fromRGB(255, 235, 190)
local STINGER_TRAIL_MID = Color3.fromRGB(255, 110, 60)
local STINGER_TRAIL_TAIL = Color3.fromRGB(220, 40, 80)
local STINGER_TRAIL_TRANSPARENCY = 0.25
local STINGER_TRAIL_MID_TRANSPARENCY = 0.68
local STINGER_TRAIL_WIDTH_TAIL = 0.05
local STINGER_TRAIL_LIFETIME = 0.28
local STINGER_TRAIL_STOP_GRACE = 0.02
local STINGER_TRAIL_DEBRIS_GRACE = 0.36
local STINGER_NEEDLE_SIZE = Vector3.new(0.54, 0.54, 6.2)
local STINGER_NEEDLE_COLOR = Color3.fromRGB(255, 240, 185)
local STINGER_NEEDLE_TRANSPARENCY = 0.08
local STINGER_HALO_SIZE = Vector3.new(1.45, 1.05, 7.2)
local STINGER_HALO_COLOR = Color3.fromRGB(255, 85, 48)
local STINGER_HALO_TRANSPARENCY = 0.42
local STINGER_NEEDLE_SPAWN_LEAD = 3.2
local STINGER_HALO_SPAWN_LEAD = 2.8
local STINGER_SPAWN_AIM = 12
local STINGER_NEEDLE_LEAD = 3.4
local STINGER_HALO_LEAD = 2.9
local STINGER_AIM = 12
local STINGER_NEEDLE_FADE_SECONDS = 0.14
local STINGER_NEEDLE_END_SIZE = Vector3.new(0.08, 0.08, 8.5)
local STINGER_NEEDLE_DEBRIS = 0.18
local STINGER_HALO_FADE_SECONDS = 0.16
local STINGER_HALO_END_SIZE = Vector3.new(0.25, 0.25, 9.5)
local STINGER_HALO_DEBRIS = 0.2
local STINGER_ECHO_COLORS = {
	Color3.fromRGB(255, 145, 70),
	Color3.fromRGB(255, 85, 58),
	Color3.fromRGB(255, 50, 95),
}
local STINGER_ECHO_INTERVAL = 0.048
local STINGER_ECHO_TRANSPARENCY = 0.48
local STINGER_ECHO_FADE = 0.28
local STINGER_SKID_DROP = 2.45
local STINGER_SKID_SIZE = Vector3.new(1.05, 0.07, 3.2)
local STINGER_SKID_TRANSPARENCY = 0.45
local STINGER_SKID_SECONDS = 0.34
local STINGER_SKID_END_SIZE = Vector3.new(0.32, 0.04, 4.0)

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

-- Dynamic 360° whirlwind cyclone (`Torbellino`): pooled 3-layer spiral cyclone prefab
-- (`VfxSlashArc` with `whirlwindSwirl`) following the player + floor shock ring + ember debris.
function OriginalAbilityVfx.spin(root: BasePart)
	local radius = Config.SPIN_RADIUS
	local origin = Vector3.new(root.Position.X, 0.26, root.Position.Z)

	SlashVfx.playFollow(root, "spinWhirlwind", radius)
	Vfx.ring({
		position = origin,
		from = 2.0,
		to = radius * 1.05,
		color = Color3.fromRGB(255, 195, 65),
		duration = 0.38,
		width = 0.78,
		rise = 0.85,
	})
	Vfx.debris({
		origin = root.Position,
		count = 10,
		radius = radius * 0.4,
		color = Color3.fromRGB(255, 185, 65),
		accentColor = Color3.fromRGB(255, 248, 200),
		speed = 24,
		upSpeed = 12,
		duration = 0.38,
		size = 0.34,
		stretch = true,
	})

	SoundPlayer.play("playerSpin")
	PlayerAnimator.playLocal("spin")
end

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

-- DMC-style Stinger piercing thrust: ignition flash, supersonic Mach collar rings, echoes, trail.
function OriginalAbilityVfx.stinger(root: BasePart, direction: Vector3, isLocal: boolean?)
	local dir = Vfx.flatUnit(direction)
	local duration = Config.STINGER_DURATION
	local character = root.Parent

	if root.Parent then
		attachStingerTrail(root, duration)
	end

	Vfx.flash({
		position = root.Position,
		color = Color3.fromRGB(255, 115, 55),
		range = 18,
		brightness = 4.2,
		duration = 0.28,
	})
	Vfx.burst({
		position = root.Position,
		color = Color3.fromRGB(255, 240, 185),
		fadeTo = Color3.fromRGB(255, 60, 40),
		count = 20,
		speed = NumberRange.new(16, 32),
		lifetime = NumberRange.new(0.2, 0.4),
		size = 0.5,
		spread = 45,
		drag = 4,
		direction = -dir,
	})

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
	halo.Material = Enum.Material.ForceField

	local startedAt = os.clock()
	local lastEchoAt = -1
	local echoIndex = 0
	local echoColors = STINGER_ECHO_COLORS

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= duration or not root.Parent then
			conn:Disconnect()
			if root.Parent then
				local endPos = root.Position + dir * 3.5
				Vfx.ring({
					position = Vector3.new(endPos.X, 0.28, endPos.Z),
					from = 1.2,
					to = 6.2,
					color = Color3.fromRGB(255, 115, 55),
					duration = 0.24,
					width = 0.55,
				})
				Vfx.burst({
					position = endPos,
					color = Color3.fromRGB(255, 240, 175),
					fadeTo = Color3.fromRGB(255, 65, 45),
					count = 16,
					speed = NumberRange.new(14, 28),
					lifetime = NumberRange.new(0.18, 0.35),
					size = 0.45,
					spread = 55,
					drag = 4,
					direction = dir,
				})
			end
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
			if echoIndex % 2 == 1 then
				Vfx.spawnTweenedPart({
					size = Vector3.new(2.2, 2.2, 0.28),
					cframe = CFrame.lookAt(curPos + aimDir * 1.4, curPos + aimDir * 8),
					color = Color3.fromRGB(255, 210, 125),
					smooth = true,
					material = Enum.Material.ForceField,
					transparency = 0.2,
					duration = 0.2,
					goal = { Size = Vector3.new(5.2, 5.2, 0.12), Transparency = 1 },
				})
			end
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

function OriginalAbilityVfx.playOverDriveCharge(root: BasePart, duration: number): () -> ()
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

	local conn: RBXScriptConnection? = nil
	local function cleanup()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if model.Parent then
			model:Destroy()
		end
	end

	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= dur or not root:IsDescendantOf(workspace) or not model.Parent then
			cleanup()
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
	return cleanup
end

type WaveSegment = {
	outer: Part,
	core: Part,
	localCf: CFrame,
}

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
		local frac = (i - 1) / math.max(segmentCount - 1, 1)
		local theta = -halfSpan + frac * (halfSpan * 2)
		local taper = math.max(math.cos(theta * OD_WAVE_TAPER_RATE), OD_WAVE_MIN_TAPER)
		local localY = math.sin(theta) * arcRadius
		local localZ = (1 - math.cos(theta)) * arcRadius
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

function OriginalAbilityVfx.overDriveWave(origin: Vector3, direction: Vector3, waveIndex: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local dir = flat.Unit
	local range = Config.OVERDRIVE_WAVE_RANGE
	local isFinal = waveIndex >= Config.OVERDRIVE_WAVES
	local scale = if isFinal then OD_WAVE_FINAL_SCALE else (OD_WAVE_SCALE + waveIndex * OD_WAVE_SCALE_STEP)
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

	local waveLight = Instance.new("PointLight")
	waveLight.Color = primaryColor
	waveLight.Range = 18 * scale
	waveLight.Brightness = 3.5
	waveLight.Shadows = false
	waveLight.Parent = carrier

	Vfx.flash({
		position = origin + dir * 3,
		color = primaryColor,
		range = 20 * scale,
		brightness = 4.5,
		duration = 0.24,
	})
	Vfx.burst({
		position = origin + dir * 2.5,
		color = coreColor,
		fadeTo = primaryColor,
		count = if isFinal then 24 else 14,
		speed = NumberRange.new(18, 36),
		lifetime = NumberRange.new(0.2, 0.4),
		size = 0.55 * scale,
		spread = 45,
		drag = 4,
		direction = dir,
	})

	placeAt(OD_WAVE_START_DISTANCE, 0)

	local startedAt = os.clock()
	local lastScorchAt = -1
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local u = elapsed / travelTime
		if u >= 1 or not waveModel.Parent then
			conn:Disconnect()
			trail.Enabled = false
			waveLight.Enabled = false
			if isFinal then
				local endPos = origin + dir * range
				Vfx.ring({
					position = Vector3.new(endPos.X, 0.28, endPos.Z),
					from = 2.0,
					to = 11.5,
					color = primaryColor,
					duration = 0.36,
					width = 0.85,
				})
				Vfx.debris({
					origin = endPos,
					count = 10,
					radius = 1.6,
					color = primaryColor,
					accentColor = coreColor,
					speed = 24,
					upSpeed = 16,
					duration = 0.42,
					size = 0.42,
					stretch = true,
				})
			end
			for _, seg in ipairs(segments) do
				seg.outer.Transparency = 1
				seg.core.Transparency = 1
			end
			Debris:AddItem(waveModel, OD_WAVE_DEBRIS)
			return
		end
		local ease = 1 - (1 - u) * (1 - u)
		local dist = OD_WAVE_START_DISTANCE + (range - OD_WAVE_START_DISTANCE) * ease
		local fade = if u > OD_WAVE_FADE_FROM then (u - OD_WAVE_FADE_FROM) / OD_WAVE_FADE_SPAN else 0
		placeAt(dist, fade)
		if elapsed - lastScorchAt >= 0.065 then
			lastScorchAt = elapsed
			local gp = Vector3.new(origin.X + dir.X * dist, 0.24, origin.Z + dir.Z * dist)
			Vfx.burst({
				position = gp,
				color = coreColor,
				fadeTo = primaryColor,
				count = 4,
				speed = NumberRange.new(8, 18),
				lifetime = NumberRange.new(0.18, 0.32),
				size = 0.42 * scale,
				spread = 50,
				gravity = 26,
				drag = 3,
			})
		end
	end)
end

return OriginalAbilityVfx
