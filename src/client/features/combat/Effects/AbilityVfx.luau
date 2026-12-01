--[[
	Drafted abilities on the shared `UseAbility` remote (docs/abilities.md).

	Drawn from the server's CombatVfx broadcast, the caster included, so every player sees the same
	thing and the caster never sees it twice. The caster's own pose is the one local part.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Abilities = require(Shared.features.combat.Abilities)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local Common = require(script.Parent.Common)

local rootOfPlayer = Common.rootOfPlayer

local AbilityVfx = {}

-- Floor ring: the smooth Beam ring and ForceField pulse every area ability draws at its radius.
local RING_FLOOR_Y = 0.22
local RING_MIN_START_RADIUS = 0.75
local RING_MAX_START_RADIUS = 1.4
local RING_START_FRACTION = 0.2
local RING_MIN_SPAN = 0.5
local RING_WIDTH = 0.46 * 1.25
local RING_PULSE_SIZE = Vector3.new(2.2, 0.14, 2.2)
local RING_PULSE_TRANSPARENCY = 0.62
local RING_PULSE_END_THICKNESS = 0.1
local RING_PULSE_LINGER = 0.05

-- Aura shell: fades out over the last this-many seconds of its life.
local SHELL_FADE_SECONDS = 0.35

-- Rugido (taunt): three staggered roar rings, ember burst, flash, and a rising shock halo.
local TAUNT_RING_FIRST = Color3.fromRGB(255, 175, 55)
local TAUNT_RING_FIRST_SECONDS = 0.45
local TAUNT_RING_SECOND_DELAY = 0.09
local TAUNT_RING_SECOND = Color3.fromRGB(255, 85, 65)
local TAUNT_RING_SECOND_REACH = 0.88
local TAUNT_RING_SECOND_SECONDS = 0.42
local TAUNT_RING_THIRD_DELAY = 0.18
local TAUNT_RING_THIRD = Color3.fromRGB(255, 235, 130)
local TAUNT_RING_THIRD_REACH = 0.65
local TAUNT_RING_THIRD_SECONDS = 0.38
local TAUNT_BURST_LIFT = 1
local TAUNT_BURST_COLOR = Color3.fromRGB(255, 220, 120)
local TAUNT_BURST_FADE = Color3.fromRGB(255, 70, 40)
local TAUNT_BURST_COUNT = 26
local TAUNT_BURST_SPEED = NumberRange.new(16, 32)
local TAUNT_BURST_LIFETIME = NumberRange.new(0.35, 0.6)
local TAUNT_BURST_SIZE = 0.6
local TAUNT_BURST_SPREAD = 80
local TAUNT_BURST_GRAVITY = 18
local TAUNT_BURST_DRAG = 3
local TAUNT_FLASH_COLOR = Color3.fromRGB(255, 140, 50)
local TAUNT_FLASH_RANGE_SCALE = 1.8
local TAUNT_FLASH_BRIGHTNESS = 4
local TAUNT_FLASH_SECONDS = 0.4
local TAUNT_HALO_SIZE = 3.5
local TAUNT_HALO_COLOR = Color3.fromRGB(255, 200, 80)
local TAUNT_HALO_TRANSPARENCY = 0.25
local TAUNT_HALO_SECONDS = 0.38
local TAUNT_HALO_SPREAD = 1.4

-- Coraza (bulwark): a blue floor ring, rising shards, flash, and an armoured shell for the buff's duration.
local BULWARK_RING_RADIUS = 7.5
local BULWARK_RING_COLOR = Color3.fromRGB(115, 190, 255)
local BULWARK_RING_SECONDS = 0.36
local BULWARK_BURST_DROP = 1.5
local BULWARK_BURST_COLOR = Color3.fromRGB(215, 240, 255)
local BULWARK_BURST_FADE = Color3.fromRGB(70, 150, 255)
local BULWARK_BURST_COUNT = 16
local BULWARK_BURST_SPEED = NumberRange.new(6, 12)
local BULWARK_BURST_LIFETIME = NumberRange.new(0.4, 0.7)
local BULWARK_BURST_SIZE = 0.55
local BULWARK_BURST_SPREAD = 35
local BULWARK_BURST_GRAVITY = -6
local BULWARK_BURST_DRAG = 2
local BULWARK_FLASH_COLOR = Color3.fromRGB(110, 185, 255)
local BULWARK_FLASH_RANGE = 14
local BULWARK_FLASH_SECONDS = 0.35
local BULWARK_SHELL_COLOR = Color3.fromRGB(125, 200, 255)
local BULWARK_SHELL_TRANSPARENCY = 0.18
local BULWARK_SHELL_DIAMETER = 7.2

-- Boomerang: two crossed blades and two arc glints spinning around a glowing trail hub.
local BOOMERANG_BLADE_A_SIZE = Vector3.new(0.38, 0.2, 4.4)
local BOOMERANG_BLADE_A_COLOR = Color3.fromRGB(255, 65, 110)
local BOOMERANG_BLADE_B_SIZE = Vector3.new(4.4, 0.2, 0.38)
local BOOMERANG_BLADE_B_COLOR = Color3.fromRGB(255, 195, 225)
local BOOMERANG_BLADE_TRANSPARENCY = 0.08
local BOOMERANG_ARC_SIZE = Vector3.new(0.36, 0.16, 3.2)
local BOOMERANG_ARC_A_COLOR = Color3.fromRGB(255, 75, 130)
local BOOMERANG_ARC_B_COLOR = Color3.fromRGB(255, 175, 220)
local BOOMERANG_ARC_TRANSPARENCY = 0.26
local BOOMERANG_TRAIL_HALF_WIDTH = 1.8
local BOOMERANG_TRAIL_HEAD = Color3.fromRGB(255, 220, 235)
local BOOMERANG_TRAIL_MID = Color3.fromRGB(255, 55, 110)
local BOOMERANG_TRAIL_TAIL = Color3.fromRGB(165, 30, 145)
local BOOMERANG_TRAIL_TRANSPARENCY = 0.2
local BOOMERANG_TRAIL_LIFETIME = 0.22
local BOOMERANG_GLOW_COLOR = Color3.fromRGB(255, 70, 130)
local BOOMERANG_GLOW_RANGE = 12
local BOOMERANG_GLOW_BRIGHTNESS = 2.5
local BOOMERANG_SHED_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local BOOMERANG_SHED_COLOR = ColorSequence.new(Color3.fromRGB(255, 215, 235), Color3.fromRGB(255, 50, 120))
local BOOMERANG_SHED_SIZE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
local BOOMERANG_SHED_TRANSPARENCY =
	NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
local BOOMERANG_SHED_LIFETIME = NumberRange.new(0.2, 0.35)
local BOOMERANG_SHED_RATE = 70
local BOOMERANG_SHED_SPEED = NumberRange.new(1, 4)
local BOOMERANG_SHED_SPREAD = Vector2.new(180, 180)
local BOOMERANG_LAUNCH_COLOR = Color3.fromRGB(255, 220, 240)
local BOOMERANG_LAUNCH_FADE = Color3.fromRGB(255, 60, 130)
local BOOMERANG_LAUNCH_COUNT = 12
local BOOMERANG_LAUNCH_SPEED = NumberRange.new(10, 20)
local BOOMERANG_LAUNCH_SIZE = 0.45
-- Guards the progress divisions against a zero-length leg.
local BOOMERANG_MIN_LEG_SECONDS = 0.05
-- The return leg homes on the caster at this height rather than at their root.
local BOOMERANG_CATCH_HEIGHT = 2.4
local BOOMERANG_SPIN_RATE = 26
local BOOMERANG_ARC_OFFSET = 2.35
local BOOMERANG_DEBRIS = 0.24

-- Santuario (heal zone): a floor veil, twelve orbiting rim arcs, and rising glowing motes.
local HEAL_RING_COLOR = Color3.fromRGB(85, 245, 145)
local HEAL_RING_SECONDS = 0.45
local HEAL_VEIL_THICKNESS = 0.14
local HEAL_VEIL_Y = 0.14
local HEAL_VEIL_COLOR = Color3.fromRGB(70, 235, 135)
local HEAL_VEIL_TRANSPARENCY = 0.76
local HEAL_ARCS = 12
local HEAL_ARC_LIGHT = Color3.fromRGB(155, 255, 195)
local HEAL_ARC_DARK = Color3.fromRGB(80, 245, 145)
local HEAL_ARC_SIZE = Vector3.new(0.38, 0.18, 2.2)
local HEAL_ARC_Y = 0.22
local HEAL_ARC_SPAWN_TRANSPARENCY = 0.28
local HEAL_FADE_SECONDS = 0.35
local HEAL_DEBRIS = 0.4
local HEAL_VEIL_PULSE_RATE = 5.2
local HEAL_VEIL_FADE = 0.72
local HEAL_VEIL_FADE_PULSE = 0.12
local HEAL_ARC_LENGTH_OVERLAP = 1.18
local HEAL_ORBIT_SPEED = 0.65
local HEAL_WOBBLE_RATE = 4.2
local HEAL_WOBBLE = 0.18
local HEAL_BOB_RATE = 3
local HEAL_BOB = 0.05
local HEAL_ARC_WIDTH = 0.38
local HEAL_ARC_HEIGHT = 0.18
local HEAL_ARC_FADE = 0.24
local HEAL_ARC_FADE_PULSE = 0.16
local HEAL_ARC_FADE_RATE = 5
local HEAL_MOTE_INTERVAL = 0.22
local HEAL_MOTE_SPREAD = 0.85
local HEAL_MOTE_Y = 0.5
local HEAL_MOTE_COLOR = Color3.fromRGB(190, 255, 210)
local HEAL_MOTE_FADE = Color3.fromRGB(60, 235, 130)
local HEAL_MOTE_COUNT = 2
local HEAL_MOTE_SPEED = NumberRange.new(3, 5)
local HEAL_MOTE_LIFETIME = NumberRange.new(0.8, 1.1)
local HEAL_MOTE_SIZE = 0.7
local HEAL_MOTE_CONE = 12
local HEAL_MOTE_GRAVITY = -1.5
local HEAL_MOTE_DRAG = 0.5

-- Barrera (protect buff): a cyan ring, rising sparkles, and a shield bubble on every living player.
local PROTECT_RING_RADIUS = 8
local PROTECT_COLOR = Color3.fromRGB(90, 215, 255)
local PROTECT_RING_SECONDS = 0.42
local PROTECT_BURST_COLOR = Color3.fromRGB(220, 250, 255)
local PROTECT_BURST_FADE = Color3.fromRGB(70, 200, 255)
local PROTECT_BURST_COUNT = 12
local PROTECT_BURST_SPEED = NumberRange.new(5, 10)
local PROTECT_BURST_LIFETIME = NumberRange.new(0.4, 0.7)
local PROTECT_BURST_SIZE = 0.45
local PROTECT_BURST_GRAVITY = -4
local PROTECT_SHELL_TRANSPARENCY = 0.38
local PROTECT_SHELL_DIAMETER = 6.8

-- Repulsión (shockwave): two shock rings, outward mote burst, flash, and an expanding dome.
local SHOCK_RING_COLOR = Color3.fromRGB(205, 170, 255)
local SHOCK_RING_SECONDS = 0.34
local SHOCK_RING_SECOND_DELAY = 0.08
local SHOCK_RING_SECOND = Color3.fromRGB(240, 240, 255)
local SHOCK_RING_SECOND_REACH = 0.85
local SHOCK_RING_SECOND_SECONDS = 0.32
local SHOCK_BURST_Y = 1
local SHOCK_BURST_COLOR = Color3.fromRGB(245, 235, 255)
local SHOCK_BURST_FADE = Color3.fromRGB(165, 110, 255)
local SHOCK_BURST_COUNT = 30
local SHOCK_BURST_SPEED_MIN_SCALE = 2.2
local SHOCK_BURST_SPEED_MAX_SCALE = 3.4
local SHOCK_BURST_LIFETIME = NumberRange.new(0.25, 0.4)
local SHOCK_BURST_SIZE = 0.5
local SHOCK_BURST_SPREAD = 90
local SHOCK_BURST_DRAG = 6
local SHOCK_FLASH_COLOR = Color3.fromRGB(190, 150, 255)
local SHOCK_FLASH_RANGE_SCALE = 1.8
local SHOCK_FLASH_BRIGHTNESS = 3.5
local SHOCK_FLASH_SECONDS = 0.3
local SHOCK_DOME_SIZE = 4
local SHOCK_DOME_Y = 1.5
local SHOCK_DOME_COLOR = Color3.fromRGB(190, 160, 255)
local SHOCK_DOME_TRANSPARENCY = 0.2
local SHOCK_DOME_SECONDS = 0.36

function AbilityVfx.sharedAbilityLocal(abilityId: string)
	if abilityId == "execute" then
		PlayerAnimator.playLocal("attack", Config.COMBO_HITS)
	elseif
		abilityId == "taunt"
		or abilityId == "bulwark"
		or abilityId == "healPulse"
		or abilityId == "protectField"
		or abilityId == "shockwave"
	then
		PlayerAnimator.playLocal(abilityId)
	end
end

-- A smooth expanding Beam ring on the floor plus subtle ForceField pulse: reads area abilities
-- crisply without ever drawing a flat solid neon pancake.
local function floorRing(position: Vector3, radius: number, color: Color3, seconds: number)
	local ground = Vector3.new(position.X, RING_FLOOR_Y, position.Z)
	local startR = math.max(math.min(RING_MAX_START_RADIUS, radius * RING_START_FRACTION), RING_MIN_START_RADIUS)
	Vfx.ring({
		position = ground,
		from = startR,
		to = math.max(radius, startR + RING_MIN_SPAN),
		color = color,
		duration = seconds,
		width = RING_WIDTH,
	})

	Vfx.spawnTweenedPart({
		size = RING_PULSE_SIZE,
		cframe = CFrame.new(ground),
		color = color,
		smooth = true,
		material = Enum.Material.ForceField,
		transparency = RING_PULSE_TRANSPARENCY,
		duration = seconds,
		goal = { Size = Vector3.new(radius * 2, RING_PULSE_END_THICKNESS, radius * 2), Transparency = 1 },
		lifetime = seconds + RING_PULSE_LINGER,
	})
end

type AuraShellSpec = {
	root: BasePart,
	name: string,
	color: Color3,
	transparency: number,
	diameter: number,
	seconds: number,
}

-- Welds a translucent ForceField sphere around a player's root that fades out cleanly at expiry.
local function spawnAuraShell(spec: AuraShellSpec)
	local shell = Instance.new("Part")
	shell.Name = spec.name
	shell.Shape = Enum.PartType.Ball
	shell.Anchored = false
	shell.Massless = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.ForceField
	shell.Color = spec.color
	shell.Transparency = spec.transparency
	shell.Size = Vector3.one * spec.diameter
	shell.CFrame = spec.root.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = spec.root
	weld.Part1 = shell
	weld.Parent = shell
	shell.Parent = spec.root.Parent
	task.delay(math.max(spec.seconds - SHELL_FADE_SECONDS, 0), function()
		if shell.Parent then
			TweenService:Create(shell, TweenInfo.new(SHELL_FADE_SECONDS), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(shell, spec.seconds)
end

-- Rugido (taunt): triple expanding golden-amber & crimson sonic roar rings + rising shock halo.
function AbilityVfx.taunt(target: any, radius: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local origin = root.Position
	floorRing(origin, radius, TAUNT_RING_FIRST, TAUNT_RING_FIRST_SECONDS)
	task.delay(TAUNT_RING_SECOND_DELAY, function()
		floorRing(origin, radius * TAUNT_RING_SECOND_REACH, TAUNT_RING_SECOND, TAUNT_RING_SECOND_SECONDS)
	end)
	task.delay(TAUNT_RING_THIRD_DELAY, function()
		floorRing(origin, radius * TAUNT_RING_THIRD_REACH, TAUNT_RING_THIRD, TAUNT_RING_THIRD_SECONDS)
	end)
	-- The roar's breath: hot embers thrown up and out, and the floor lit orange for a beat.
	Vfx.burst({
		position = origin + Vector3.new(0, TAUNT_BURST_LIFT, 0),
		color = TAUNT_BURST_COLOR,
		fadeTo = TAUNT_BURST_FADE,
		count = TAUNT_BURST_COUNT,
		speed = TAUNT_BURST_SPEED,
		lifetime = TAUNT_BURST_LIFETIME,
		size = TAUNT_BURST_SIZE,
		spread = TAUNT_BURST_SPREAD,
		gravity = TAUNT_BURST_GRAVITY,
		drag = TAUNT_BURST_DRAG,
	})
	Vfx.flash({
		position = origin,
		color = TAUNT_FLASH_COLOR,
		range = radius * TAUNT_FLASH_RANGE_SCALE,
		brightness = TAUNT_FLASH_BRIGHTNESS,
		duration = TAUNT_FLASH_SECONDS,
	})
	Vfx.spawnTweenedPart({
		size = Vector3.one * TAUNT_HALO_SIZE,
		cframe = CFrame.new(origin),
		color = TAUNT_HALO_COLOR,
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = TAUNT_HALO_TRANSPARENCY,
		duration = TAUNT_HALO_SECONDS,
		goal = { Size = Vector3.one * (radius * TAUNT_HALO_SPREAD), Transparency = 1 },
	})
end

-- Coraza (-75% all incoming damage): sleek pulsing armored ForceField shell hugging the caster.
function AbilityVfx.bulwark(target: any, seconds: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	floorRing(root.Position, BULWARK_RING_RADIUS, BULWARK_RING_COLOR, BULWARK_RING_SECONDS)
	-- Plates locking on: steel-blue shards drawn up around the body.
	Vfx.burst({
		position = root.Position - Vector3.new(0, BULWARK_BURST_DROP, 0),
		color = BULWARK_BURST_COLOR,
		fadeTo = BULWARK_BURST_FADE,
		count = BULWARK_BURST_COUNT,
		speed = BULWARK_BURST_SPEED,
		lifetime = BULWARK_BURST_LIFETIME,
		size = BULWARK_BURST_SIZE,
		spread = BULWARK_BURST_SPREAD,
		gravity = BULWARK_BURST_GRAVITY,
		drag = BULWARK_BURST_DRAG,
	})
	Vfx.flash({
		position = root.Position,
		color = BULWARK_FLASH_COLOR,
		range = BULWARK_FLASH_RANGE,
		duration = BULWARK_FLASH_SECONDS,
	})
	spawnAuraShell({
		root = root,
		name = "BulwarkAura",
		color = BULWARK_SHELL_COLOR,
		transparency = BULWARK_SHELL_TRANSPARENCY,
		diameter = BULWARK_SHELL_DIAMETER,
		seconds = seconds,
	})
end

-- Attaches the boomerang's ribbon trail, point light, and dual tip spark emitters to `hub`.
local function attachBoomerangTrailAndGlow(hub: Part): (Trail, PointLight, ParticleEmitter, ParticleEmitter)
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(-BOOMERANG_TRAIL_HALF_WIDTH, 0, 0)
	att0.Parent = hub
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(BOOMERANG_TRAIL_HALF_WIDTH, 0, 0)
	att1.Parent = hub
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, BOOMERANG_TRAIL_HEAD),
		ColorSequenceKeypoint.new(0.5, BOOMERANG_TRAIL_MID),
		ColorSequenceKeypoint.new(1, BOOMERANG_TRAIL_TAIL),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, BOOMERANG_TRAIL_TRANSPARENCY),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = BOOMERANG_TRAIL_LIFETIME
	trail.LightEmission = 1
	trail.Parent = hub

	-- The blades light what they pass over, and shed sparks along the flight.
	local glow = Instance.new("PointLight")
	glow.Color = BOOMERANG_GLOW_COLOR
	glow.Range = BOOMERANG_GLOW_RANGE
	glow.Brightness = BOOMERANG_GLOW_BRIGHTNESS
	glow.Shadows = false
	glow.Parent = hub
	local shed = Instance.new("ParticleEmitter")
	shed.Texture = BOOMERANG_SHED_TEXTURE
	shed.Color = BOOMERANG_SHED_COLOR
	shed.Size = BOOMERANG_SHED_SIZE
	shed.Transparency = BOOMERANG_SHED_TRANSPARENCY
	shed.Lifetime = BOOMERANG_SHED_LIFETIME
	shed.Rate = BOOMERANG_SHED_RATE
	shed.Speed = BOOMERANG_SHED_SPEED
	shed.SpreadAngle = BOOMERANG_SHED_SPREAD
	shed.LightEmission = 1
	shed.LightInfluence = 0
	shed.Parent = att0
	local shed2 = shed:Clone()
	shed2.Parent = att1
	return trail, glow, shed, shed2
end

-- Damage Boomerang Daggers: twin spinning glowing blades flying out and curving back to the caster.
function AbilityVfx.boomerang(caster: any, startPos: Vector3, apexPos: Vector3)
	local model = Instance.new("Model")
	model.Name = "BoomerangDaggers"
	model.Parent = workspace

	local hub = Instance.new("Part")
	hub.Anchored = true
	hub.CanCollide = false
	hub.CanQuery = false
	hub.CanTouch = false
	hub.CastShadow = false
	hub.Transparency = 1
	hub.Size = Vector3.one * 0.2
	hub.CFrame = CFrame.new(startPos)
	hub.Parent = model

	local startCf = CFrame.new(startPos)
	local bladeA =
		Vfx.smoothPart(BOOMERANG_BLADE_A_SIZE, startCf, BOOMERANG_BLADE_A_COLOR, BOOMERANG_BLADE_TRANSPARENCY)
	bladeA.Parent = model
	local bladeB =
		Vfx.smoothPart(BOOMERANG_BLADE_B_SIZE, startCf, BOOMERANG_BLADE_B_COLOR, BOOMERANG_BLADE_TRANSPARENCY)
	bladeB.Parent = model
	local arcA = Vfx.smoothPart(BOOMERANG_ARC_SIZE, startCf, BOOMERANG_ARC_A_COLOR, BOOMERANG_ARC_TRANSPARENCY)
	arcA.Parent = model
	local arcB = Vfx.smoothPart(BOOMERANG_ARC_SIZE, startCf, BOOMERANG_ARC_B_COLOR, BOOMERANG_ARC_TRANSPARENCY)
	arcB.Parent = model

	local trail, glow, shed, shed2 = attachBoomerangTrailAndGlow(hub)
	Vfx.burst({
		position = startPos,
		color = BOOMERANG_LAUNCH_COLOR,
		fadeTo = BOOMERANG_LAUNCH_FADE,
		count = BOOMERANG_LAUNCH_COUNT,
		speed = BOOMERANG_LAUNCH_SPEED,
		size = BOOMERANG_LAUNCH_SIZE,
	})

	local startedAt = os.clock()
	local outSec = Config.BOOMERANG_OUT_SECONDS
	local retSec = Config.BOOMERANG_RETURN_SECONDS
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local progress = if elapsed <= outSec
			then elapsed / math.max(outSec, BOOMERANG_MIN_LEG_SECONDS)
			else 1 + (elapsed - outSec) / math.max(retSec, BOOMERANG_MIN_LEG_SECONDS)
		if progress >= 2 or not model.Parent then
			conn:Disconnect()
			trail.Enabled = false
			shed.Enabled = false
			shed2.Enabled = false
			glow.Enabled = false
			bladeA.Transparency = 1
			bladeB.Transparency = 1
			arcA.Transparency = 1
			arcB.Transparency = 1
			Debris:AddItem(model, BOOMERANG_DEBRIS)
			return
		end
		local casterRoot = rootOfPlayer(caster)
		local livePos = if casterRoot
			then Vector3.new(casterRoot.Position.X, BOOMERANG_CATCH_HEIGHT, casterRoot.Position.Z)
			else startPos
		local pos = Abilities.boomerangPosition(startPos, apexPos, livePos, progress)
		local spinAngle = elapsed * BOOMERANG_SPIN_RATE
		local spinCf = CFrame.new(pos) * CFrame.Angles(0, spinAngle, 0)
		hub.CFrame = spinCf
		bladeA.CFrame = spinCf
		bladeB.CFrame = spinCf
		arcA.CFrame = spinCf * CFrame.new(BOOMERANG_ARC_OFFSET, 0, 0)
		arcB.CFrame = spinCf * CFrame.new(-BOOMERANG_ARC_OFFSET, 0, 0)
	end)
end

type ActiveHealZone = {
	model: Model,
	conn: RBXScriptConnection,
}
-- Every heal zone still drawing, so the server's `clearZones` (a run ending) can stop them early.
local activeHealZones: { ActiveHealZone } = {}

function AbilityVfx.clearHealZones()
	for _, zone in ipairs(activeHealZones) do
		zone.conn:Disconnect()
		if zone.model.Parent then
			zone.model:Destroy()
		end
	end
	table.clear(activeHealZones)
end

-- Soft glowing motes drifting up at a random point inside the zone.
local function spawnHealMote(position: Vector3, radius: number)
	local angle = math.random() * math.pi * 2
	local dist = math.sqrt(math.random()) * (radius * HEAL_MOTE_SPREAD)
	local startP = Vector3.new(position.X + math.cos(angle) * dist, HEAL_MOTE_Y, position.Z + math.sin(angle) * dist)
	-- Soft glowing motes drifting up rather than solid neon balls sliding on a tween.
	Vfx.burst({
		position = startP,
		color = HEAL_MOTE_COLOR,
		fadeTo = HEAL_MOTE_FADE,
		count = HEAL_MOTE_COUNT,
		texture = "glow",
		speed = HEAL_MOTE_SPEED,
		lifetime = HEAL_MOTE_LIFETIME,
		size = HEAL_MOTE_SIZE,
		spread = HEAL_MOTE_CONE,
		gravity = HEAL_MOTE_GRAVITY,
		drag = HEAL_MOTE_DRAG,
	})
end

-- Santuario persistent 10 s Healing Zone: soft ForceField emerald floor veil + smooth orbiting
-- curved perimeter arcs + gently rising healing motes (zero flat solid neon pancake).
function AbilityVfx.healZone(position: Vector3, radius: number, seconds: number)
	floorRing(position, radius, HEAL_RING_COLOR, HEAL_RING_SECONDS)

	local model = Instance.new("Model")
	model.Name = "SupportHealZone"
	model.Parent = workspace

	local veil = Vfx.smoothPart(
		Vector3.new(radius * 2, HEAL_VEIL_THICKNESS, radius * 2),
		CFrame.new(position.X, HEAL_VEIL_Y, position.Z),
		HEAL_VEIL_COLOR,
		HEAL_VEIL_TRANSPARENCY
	)
	veil.Material = Enum.Material.ForceField
	veil.Parent = model

	local arcCount = HEAL_ARCS
	local rimArcs: { Part } = {}
	for i = 1, arcCount do
		local col = if i % 2 == 0 then HEAL_ARC_LIGHT else HEAL_ARC_DARK
		local seg = Vfx.smoothPart(
			HEAL_ARC_SIZE,
			CFrame.new(position.X, HEAL_ARC_Y, position.Z),
			col,
			HEAL_ARC_SPAWN_TRANSPARENCY
		)
		seg.Parent = model
		table.insert(rimArcs, seg)
	end

	local startedAt = os.clock()
	local lastParticleAt = -1
	local entry: ActiveHealZone
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= seconds or not model.Parent then
			conn:Disconnect()
			local idx = table.find(activeHealZones, entry)
			if idx then
				table.remove(activeHealZones, idx)
			end
			for _, p in ipairs(model:GetChildren()) do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(HEAL_FADE_SECONDS), { Transparency = 1 }):Play()
				end
			end
			Debris:AddItem(model, HEAL_DEBRIS)
			return
		end
		local pulse = 0.5 + 0.5 * math.sin(elapsed * HEAL_VEIL_PULSE_RATE)
		veil.Transparency = HEAL_VEIL_FADE + HEAL_VEIL_FADE_PULSE * pulse
		local rimLen = (2 * math.pi * radius) / arcCount * HEAL_ARC_LENGTH_OVERLAP
		for i, seg in ipairs(rimArcs) do
			local a = elapsed * HEAL_ORBIT_SPEED + (i / arcCount) * math.pi * 2
			local rWobble = radius + math.sin(elapsed * HEAL_WOBBLE_RATE + i) * HEAL_WOBBLE
			local pt = Vector3.new(
				position.X + math.cos(a) * rWobble,
				HEAL_ARC_Y + math.sin(elapsed * HEAL_BOB_RATE + i) * HEAL_BOB,
				position.Z + math.sin(a) * rWobble
			)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			seg.Size = Vector3.new(HEAL_ARC_WIDTH, HEAL_ARC_HEIGHT, rimLen)
			seg.CFrame = CFrame.lookAt(pt, pt + tangent)
			seg.Transparency = HEAL_ARC_FADE + HEAL_ARC_FADE_PULSE * math.sin(elapsed * HEAL_ARC_FADE_RATE + i)
		end

		if elapsed - lastParticleAt >= HEAL_MOTE_INTERVAL then
			lastParticleAt = elapsed
			spawnHealMote(position, radius)
		end
	end)
	entry = { model = model, conn = conn }
	table.insert(activeHealZones, entry)
end

-- Barrera squad shield: expanding cyan aura + protective ForceField bubble on EVERY living player.
function AbilityVfx.protectBuff(seconds: number)
	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		local root = rootOfPlayer(targetPlayer)
		if root then
			floorRing(root.Position, PROTECT_RING_RADIUS, PROTECT_COLOR, PROTECT_RING_SECONDS)
			Vfx.burst({
				position = root.Position,
				color = PROTECT_BURST_COLOR,
				fadeTo = PROTECT_BURST_FADE,
				count = PROTECT_BURST_COUNT,
				speed = PROTECT_BURST_SPEED,
				lifetime = PROTECT_BURST_LIFETIME,
				size = PROTECT_BURST_SIZE,
				gravity = PROTECT_BURST_GRAVITY,
			})
			spawnAuraShell({
				root = root,
				name = "SquadProtectAura",
				color = PROTECT_COLOR,
				transparency = PROTECT_SHELL_TRANSPARENCY,
				diameter = PROTECT_SHELL_DIAMETER,
				seconds = seconds,
			})
		end
	end
end

-- Repulsión (stun + push): twin violet-white shock rings + expanding translucent dome.
function AbilityVfx.shockwave(position: Vector3, radius: number)
	floorRing(position, radius, SHOCK_RING_COLOR, SHOCK_RING_SECONDS)
	task.delay(SHOCK_RING_SECOND_DELAY, function()
		floorRing(position, radius * SHOCK_RING_SECOND_REACH, SHOCK_RING_SECOND, SHOCK_RING_SECOND_SECONDS)
	end)
	-- The push itself: a flat ring of motes blown outward along the floor.
	Vfx.burst({
		position = Vector3.new(position.X, SHOCK_BURST_Y, position.Z),
		color = SHOCK_BURST_COLOR,
		fadeTo = SHOCK_BURST_FADE,
		count = SHOCK_BURST_COUNT,
		speed = NumberRange.new(radius * SHOCK_BURST_SPEED_MIN_SCALE, radius * SHOCK_BURST_SPEED_MAX_SCALE),
		lifetime = SHOCK_BURST_LIFETIME,
		size = SHOCK_BURST_SIZE,
		spread = SHOCK_BURST_SPREAD,
		drag = SHOCK_BURST_DRAG,
	})
	Vfx.flash({
		position = position,
		color = SHOCK_FLASH_COLOR,
		range = radius * SHOCK_FLASH_RANGE_SCALE,
		brightness = SHOCK_FLASH_BRIGHTNESS,
		duration = SHOCK_FLASH_SECONDS,
	})
	Vfx.spawnTweenedPart({
		size = Vector3.one * SHOCK_DOME_SIZE,
		cframe = CFrame.new(position.X, SHOCK_DOME_Y, position.Z),
		color = SHOCK_DOME_COLOR,
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = SHOCK_DOME_TRANSPARENCY,
		duration = SHOCK_DOME_SECONDS,
		goal = { Size = Vector3.one * (radius * 2), Transparency = 1 },
	})
end

return AbilityVfx
