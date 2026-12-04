--!strict
--[[
	The heavy attack: the orbiting charge aura while the button is held, and the pooled molten-gold
	textured crescent cleave (`SlashVfx`) + ground shockwave + ember debris on release.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local SlashVfx = require(Client.core.SlashVfx)
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)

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

local CLEAVE_FLOOR_Y = 0.26
local CLEAVE_ECHO_DELAY = 0.05
local CLEAVE_ECHO_LIFT = Vector3.new(0, 0.45, 0)
local CLEAVE_ECHO_RADIUS = 7.2
local CLEAVE_ECHO_ROLL = math.rad(-10)
local CLEAVE_RING_COLOR = Color3.fromRGB(255, 130, 45)
local CLEAVE_BURST_CORE = Color3.fromRGB(255, 248, 210)
local CLEAVE_DEBRIS_COLOR = Color3.fromRGB(255, 175, 55)
local CLEAVE_DEBRIS_ACCENT = Color3.fromRGB(255, 245, 185)

local chargeArcs: { Part }? = nil
local chargeAura: Part? = nil
local chargeConn: RBXScriptConnection? = nil
local chargeSoundStop: (() -> ())? = nil

function HeavyVfx.startCharge(root: BasePart, visibleSeconds: number?)
	HeavyVfx.stopCharge()
	local startedAt = os.clock()
	local duration = math.max(
		if type(visibleSeconds) == "number" and visibleSeconds > 0
			then visibleSeconds
			else (Config.HEAVY_CHARGE_SECONDS - Config.HEAVY_CHARGE_DELAY),
		CHARGE_MIN_SECONDS
	)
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
		if not aura.Parent or not root:IsDescendantOf(workspace) then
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

-- Heavy attack: directional forward molten-gold crescent cleave + staggered echo + forward cone sparks & debris.
local function heavyCleaveVfx(origin: Vector3, dir: Vector3)
	local groundPos = Vector3.new(origin.X, CLEAVE_FLOOR_Y, origin.Z)
	SlashVfx.play({
		preset = "defaultHeavy",
		origin = origin,
		direction = dir,
	})
	task.delay(CLEAVE_ECHO_DELAY, function()
		SlashVfx.play({
			preset = "defaultHeavy",
			origin = origin + CLEAVE_ECHO_LIFT,
			direction = dir,
			radius = CLEAVE_ECHO_RADIUS,
			rollRad = CLEAVE_ECHO_ROLL,
		})
	end)
	Vfx.burst({
		position = origin + dir * 3.8,
		color = CLEAVE_BURST_CORE,
		fadeTo = CLEAVE_RING_COLOR,
		count = 22,
		speed = NumberRange.new(22, 42),
		lifetime = NumberRange.new(0.18, 0.36),
		size = 0.52,
		spread = 46,
		drag = 4.2,
		direction = dir,
	})
	Vfx.flash({
		position = origin + dir * 4.5,
		color = CLEAVE_RING_COLOR,
		range = 20,
		brightness = 4.4,
		duration = 0.26,
	})
	Vfx.debris({
		origin = groundPos + dir * 5.2,
		count = 8,
		radius = 2.2,
		color = CLEAVE_DEBRIS_COLOR,
		accentColor = CLEAVE_DEBRIS_ACCENT,
		speed = 24,
		upSpeed = 16,
		duration = 0.44,
		size = 0.38,
		stretch = true,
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
