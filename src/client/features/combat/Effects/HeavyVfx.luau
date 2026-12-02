--!strict
--[[
	The heavy attack: the orbiting charge aura while the button is held, and the golden crescent
	cleave on release. Owns the one charge in flight, so starting a charge always ends the last.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.Parent.SoundPlayer)

local HeavyVfx = {}

-- Charge: six arcs orbiting a ForceField floor sheen that widens, speeds up and warms as it fills.
local CHARGE_MIN_SECONDS = 0.1
local CHARGE_START_COLOR = Color3.fromRGB(255, 175, 55)
local CHARGE_END_COLOR = Color3.fromRGB(255, 95, 30)
local CHARGE_ARCS = 6
local CHARGE_ARC_SIZE = Vector3.new(0.32, 0.16, 1.6)
local CHARGE_ARC_TRANSPARENCY = 0.42
local CHARGE_SHEEN_SIZE = Vector3.new(4.2, 0.12, 4.2)
local CHARGE_SHEEN_SPAWN_DROP = 2.45
local CHARGE_SHEEN_TRANSPARENCY = 0.78
local CHARGE_MOTE_SIZE =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
local CHARGE_MOTE_TRANSPARENCY =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
local CHARGE_MOTE_LIFETIME = NumberRange.new(0.35, 0.6)
local CHARGE_MOTE_SPEED = NumberRange.new(4, 8)
local CHARGE_MOTE_SPREAD = Vector2.new(20, 20)
local CHARGE_MOTE_RATE = 22
local CHARGE_MOTE_LIGHT_EMISSION = 0.9
-- Per frame: the pulse quickens and the ring widens and brightens as progress goes 0 -> 1.
local CHARGE_PULSE_AMPLITUDE = 0.28
local CHARGE_PULSE_RATE = 7
local CHARGE_PULSE_RATE_GAIN = 10
local CHARGE_RADIUS = 2.3
local CHARGE_RADIUS_GAIN = 1.9
local CHARGE_FLOOR_DROP = 2.42
local CHARGE_SHEEN_THICKNESS = 0.12
local CHARGE_SHEEN_FADE = 0.84
local CHARGE_SHEEN_FADE_GAIN = 0.24
local CHARGE_ORBIT_SPEED = 3.6
local CHARGE_ORBIT_SPEED_GAIN = 4.2
local CHARGE_ARC_LIFT = 0.08
local CHARGE_ARC_WIDTH = 0.28
local CHARGE_ARC_WIDTH_GAIN = 0.16
local CHARGE_ARC_HEIGHT = 0.16
local CHARGE_ARC_HEIGHT_GAIN = 0.08
local CHARGE_ARC_LENGTH = 0.88
local CHARGE_ARC_FADE = 0.5
local CHARGE_ARC_FADE_GAIN = 0.34

-- Crescent cleave: a fan of tapered outer-glow and core segments sweeping outwards from the body.
local CRESCENT_MAX_HALF_DEG = 76
local CRESCENT_HALF_FRACTION = 0.46
local CRESCENT_SEGMENTS = 9
local CRESCENT_START_RADIUS = 3.0
local CRESCENT_REACH = 0.96
local CRESCENT_DROP = 0.25
local CRESCENT_TAPER_RATE = 1.15
local CRESCENT_MIN_TAPER = 0.16
local CRESCENT_OUTER_TRANSPARENCY = 0.16
local CRESCENT_CORE_TRANSPARENCY = 0.04
local CRESCENT_CHORD_OVERLAP = 1.42
local CRESCENT_OUTER_HEIGHT = 0.42
local CRESCENT_OUTER_MIN_HEIGHT = 0.1
local CRESCENT_OUTER_DEPTH = 2.35
local CRESCENT_CORE_WIDTH = 0.94
local CRESCENT_CORE_HEIGHT = 0.18
local CRESCENT_CORE_MIN_HEIGHT = 0.06
local CRESCENT_CORE_DEPTH = 1.05
local CRESCENT_CORE_LIFT = 0.02
local CRESCENT_CORE_LEAD = 0.35
-- The arc holds full opacity for the first part of its sweep, then fades over the rest.
local CRESCENT_FADE_FROM = 0.35
local CRESCENT_FADE_SPAN = 0.65
local CRESCENT_OUTER_FADE_SPAN = 0.84
local CRESCENT_CORE_FADE_SPAN = 0.96

-- Heavy cleave: the ground shock ring under the crescent.
local CLEAVE_GROUND_DROP = 2.2
local CLEAVE_RING_START_RADIUS = 2.2
local CLEAVE_RING_MIN_SPAN = 0.5
local CLEAVE_RING_REACH = 0.84
local CLEAVE_RING_COLOR = Color3.fromRGB(255, 130, 52)
local CLEAVE_RING_SECONDS = 0.28
local CLEAVE_RING_WIDTH = 0.48 * 1.25
local CLEAVE_OUTER = Color3.fromRGB(255, 130, 45)
local CLEAVE_CORE = Color3.fromRGB(255, 240, 165)
local CLEAVE_SECONDS = 0.26

local chargeArcs: { Part }? = nil
local chargeAura: Part? = nil
local chargeConn: RBXScriptConnection? = nil
local chargeSoundStop: (() -> ())? = nil

-- Smooth orbiting energy arcs + soft ForceField floor sheen while charging Heavy Attack.
function HeavyVfx.startCharge(root: BasePart)
	HeavyVfx.stopCharge()
	local startedAt = os.clock()
	local duration = math.max(Config.HEAVY_CHARGE_SECONDS - Config.HEAVY_CHARGE_DELAY, CHARGE_MIN_SECONDS)
	local startColor, endColor = CHARGE_START_COLOR, CHARGE_END_COLOR

	local arcs: { Part } = {}
	for i = 1, CHARGE_ARCS do
		local seg = Vfx.smoothPart(CHARGE_ARC_SIZE, CFrame.new(root.Position), startColor, CHARGE_ARC_TRANSPARENCY)
		seg.Name = `ChargeArc_{i}`
		table.insert(arcs, seg)
	end
	chargeArcs = arcs

	local aura = Vfx.smoothPart(
		CHARGE_SHEEN_SIZE,
		CFrame.new(root.Position - Vector3.new(0, CHARGE_SHEEN_SPAWN_DROP, 0)),
		startColor,
		CHARGE_SHEEN_TRANSPARENCY
	)
	aura.Material = Enum.Material.ForceField
	aura.Name = "ChargeFloorSheen"
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(startColor, endColor)
	motes.Size = CHARGE_MOTE_SIZE
	motes.Transparency = CHARGE_MOTE_TRANSPARENCY
	motes.Lifetime = CHARGE_MOTE_LIFETIME
	motes.Speed = CHARGE_MOTE_SPEED
	motes.SpreadAngle = CHARGE_MOTE_SPREAD
	motes.Rate = CHARGE_MOTE_RATE
	motes.LightEmission = CHARGE_MOTE_LIGHT_EMISSION
	motes.Parent = aura
	chargeAura = aura

	chargeSoundStop = SoundPlayer.play("playerHeavyCharge")

	chargeConn = RunService.RenderStepped:Connect(function()
		if not aura.Parent or not root.Parent then
			HeavyVfx.stopCharge()
			return
		end
		local elapsed = os.clock() - startedAt
		local progress = math.clamp(elapsed / duration, 0, 1)
		local pulse = CHARGE_PULSE_AMPLITUDE
			* math.sin(elapsed * (CHARGE_PULSE_RATE + progress * CHARGE_PULSE_RATE_GAIN))
		local radius = CHARGE_RADIUS + progress * CHARGE_RADIUS_GAIN + pulse
		local tint = startColor:Lerp(endColor, progress)
		local floorPos = root.Position - Vector3.new(0, CHARGE_FLOOR_DROP, 0)

		aura.Size = Vector3.new(radius * 2, CHARGE_SHEEN_THICKNESS, radius * 2)
		aura.CFrame = CFrame.new(floorPos)
		aura.Color = tint
		aura.Transparency = CHARGE_SHEEN_FADE - progress * CHARGE_SHEEN_FADE_GAIN

		for i, seg in ipairs(arcs) do
			if seg.Parent then
				local a = elapsed * (CHARGE_ORBIT_SPEED + progress * CHARGE_ORBIT_SPEED_GAIN)
					+ (i / CHARGE_ARCS) * math.pi * 2
				local pt = Vector3.new(
					floorPos.X + math.cos(a) * radius,
					floorPos.Y + CHARGE_ARC_LIFT,
					floorPos.Z + math.sin(a) * radius
				)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				seg.Size = Vector3.new(
					CHARGE_ARC_WIDTH + progress * CHARGE_ARC_WIDTH_GAIN,
					CHARGE_ARC_HEIGHT + progress * CHARGE_ARC_HEIGHT_GAIN,
					radius * CHARGE_ARC_LENGTH
				)
				seg.CFrame = CFrame.lookAt(pt, pt + tangent)
				seg.Color = tint
				seg.Transparency = CHARGE_ARC_FADE - progress * CHARGE_ARC_FADE_GAIN
			end
		end
	end)
end

function HeavyVfx.stopCharge()
	if chargeSoundStop then
		chargeSoundStop()
		chargeSoundStop = nil
	end
	if chargeConn then
		chargeConn:Disconnect()
		chargeConn = nil
	end
	Vfx.destroyPartList(chargeArcs)
	chargeArcs = nil
	if chargeAura then
		chargeAura:Destroy()
		chargeAura = nil
	end
end

type CrescentArcSpec = {
	origin: Vector3,
	dir: Vector3,
	rollRad: number,
	range: number,
	arcDeg: number,
	outerColor: Color3,
	coreColor: Color3,
	duration: number,
}

-- Helper: curved razor crescent cleave built from smooth tapered ellipsoids (zero boxes).
local function spawnCrescentArc(spec: CrescentArcSpec)
	local arcModel = Instance.new("Model")
	arcModel.Name = "HeavyCleaveArc"
	arcModel.Parent = workspace

	local halfSpan = math.rad(math.min(spec.arcDeg * CRESCENT_HALF_FRACTION, CRESCENT_MAX_HALF_DEG))
	local segmentCount = CRESCENT_SEGMENTS
	local startRadius = CRESCENT_START_RADIUS
	local endRadius = spec.range * CRESCENT_REACH
	local baseCf = CFrame.lookAt(
		Vector3.new(spec.origin.X, spec.origin.Y - CRESCENT_DROP, spec.origin.Z),
		Vector3.new(spec.origin.X + spec.dir.X, spec.origin.Y - CRESCENT_DROP, spec.origin.Z + spec.dir.Z)
	) * CFrame.Angles(0, 0, spec.rollRad)
	local stepRad = (halfSpan * 2) / math.max(segmentCount - 1, 1)

	type ArcSeg = { outer: Part, core: Part, theta: number, taper: number }
	local segs: { ArcSeg } = {}
	for i = 1, segmentCount do
		local frac = (i - 1) / math.max(segmentCount - 1, 1)
		local theta = -halfSpan + frac * (halfSpan * 2)
		local taper = math.max(math.cos(theta * CRESCENT_TAPER_RATE), CRESCENT_MIN_TAPER)

		local outer =
			Vfx.smoothPart(Vector3.new(1, 0.36, 1), CFrame.identity, spec.outerColor, CRESCENT_OUTER_TRANSPARENCY)
		outer.Parent = arcModel
		local core =
			Vfx.smoothPart(Vector3.new(1, 0.16, 1), CFrame.identity, spec.coreColor, CRESCENT_CORE_TRANSPARENCY)
		core.Parent = arcModel

		table.insert(segs, { outer = outer, core = core, theta = theta, taper = taper })
	end

	local function placeArc(radius: number, fade: number)
		local chord = radius * stepRad * CRESCENT_CHORD_OVERLAP
		for _, seg in ipairs(segs) do
			local lx = math.sin(seg.theta) * radius
			local lz = -math.cos(seg.theta) * radius
			local segCf = baseCf * CFrame.new(lx, 0, lz) * CFrame.Angles(0, -seg.theta, 0)
			seg.outer.Size = Vector3.new(
				chord,
				CRESCENT_OUTER_HEIGHT * seg.taper + CRESCENT_OUTER_MIN_HEIGHT,
				CRESCENT_OUTER_DEPTH * seg.taper
			)
			seg.outer.CFrame = segCf
			seg.outer.Transparency = CRESCENT_OUTER_TRANSPARENCY + CRESCENT_OUTER_FADE_SPAN * fade

			seg.core.Size = Vector3.new(
				chord * CRESCENT_CORE_WIDTH,
				CRESCENT_CORE_HEIGHT * seg.taper + CRESCENT_CORE_MIN_HEIGHT,
				CRESCENT_CORE_DEPTH * seg.taper
			)
			seg.core.CFrame = segCf * CFrame.new(0, CRESCENT_CORE_LIFT, -CRESCENT_CORE_LEAD * seg.taper)
			seg.core.Transparency = CRESCENT_CORE_TRANSPARENCY + CRESCENT_CORE_FADE_SPAN * fade
		end
	end

	placeArc(startRadius, 0)

	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - startedAt) / spec.duration
		if u >= 1 or not arcModel.Parent then
			conn:Disconnect()
			arcModel:Destroy()
			return
		end
		local ease = 1 - (1 - u) * (1 - u)
		local radius = startRadius + (endRadius - startRadius) * ease
		local fade = if u > CRESCENT_FADE_FROM then (u - CRESCENT_FADE_FROM) / CRESCENT_FADE_SPAN else 0
		placeArc(radius, fade)
	end)
end

-- Heavy attack: curved golden horizontal crescent cleave + smooth Beam ground shock ring.
local function heavyCleaveVfx(origin: Vector3, dir: Vector3)
	local groundPos = origin - Vector3.new(0, CLEAVE_GROUND_DROP, 0)
	Vfx.ring({
		position = groundPos,
		from = CLEAVE_RING_START_RADIUS,
		to = math.max(Config.HEAVY_ATTACK_RANGE * CLEAVE_RING_REACH, CLEAVE_RING_START_RADIUS + CLEAVE_RING_MIN_SPAN),
		color = CLEAVE_RING_COLOR,
		duration = CLEAVE_RING_SECONDS,
		width = CLEAVE_RING_WIDTH,
	})

	spawnCrescentArc({
		origin = origin,
		dir = dir,
		rollRad = 0,
		range = Config.HEAVY_ATTACK_RANGE,
		arcDeg = Config.HEAVY_ATTACK_ARC,
		outerColor = CLEAVE_OUTER,
		coreColor = CLEAVE_CORE,
		duration = CLEAVE_SECONDS,
	})
end

function HeavyVfx.heavyAttack(root: BasePart, direction: Vector3, isLocal: boolean?)
	if isLocal ~= false then
		HeavyVfx.stopCharge()
	end
	local dir = Vfx.flatUnit(direction)
	local origin = root.Position

	heavyCleaveVfx(origin, dir)

	if isLocal ~= false then
		SoundPlayer.play("playerHeavyAttack")
		PlayerAnimator.playLocal("heavyAttack")
	end
end

return HeavyVfx
