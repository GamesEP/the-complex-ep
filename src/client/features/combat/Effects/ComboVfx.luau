--!strict
--[[
	The basic three-hit combo: the blade-trail crescent of each swing, the local windup pose, and the
	impact burst on a confirmed hit.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local CombatAudio = require(Shared.features.combat.CombatAudio)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.Parent.SoundPlayer)

local ComboVfx = {}

-- Hit spark: a glowing core flash, a ForceField ripple, flying sparks, and a brief light flash.
local SPARK_SCALE_HEAVY = 1.55
local SPARK_SCALE_MEDIUM = 1.2
local SPARK_SCALE_LIGHT = 0.9
local SPARK_CORE_ARMORED = Color3.fromRGB(255, 225, 110)
local SPARK_CORE = Color3.fromRGB(255, 248, 220)
local SPARK_RING_ARMORED = Color3.fromRGB(110, 215, 255)
local SPARK_RING = Color3.fromRGB(255, 165, 78)
local SPARK_CORE_SIZE = 1.15
local SPARK_CORE_END_SIZE = 2.8
local SPARK_CORE_TRANSPARENCY = 0.14
local SPARK_CORE_SECONDS = 0.15
local SPARK_RIPPLE_SIZE = 1.5
local SPARK_RIPPLE_END_SIZE = 4.6
local SPARK_RIPPLE_TRANSPARENCY = 0.2
local SPARK_RIPPLE_SECONDS = 0.2
local SPARK_BURST_HEAVY = 22
local SPARK_BURST_MEDIUM = 14
local SPARK_BURST_LIGHT = 9
local SPARK_BURST_SPEED_MIN = 14
local SPARK_BURST_SPEED_MAX = 30
local SPARK_BURST_LIFETIME = NumberRange.new(0.18, 0.38)
local SPARK_BURST_SIZE = 0.45
local SPARK_BURST_GRAVITY = 40
local SPARK_BURST_DRAG = 5
local SPARK_FLASH_RANGE = 10
local SPARK_FLASH_BRIGHTNESS_HEAVY = 4
local SPARK_FLASH_BRIGHTNESS = 2.5
local SPARK_FLASH_SECONDS = 0.18

-- Light slash: a crescent of tapered segments swept across the swing; the finisher is wider.
local SLASH_ARC_DEG = 102
local SLASH_ARC_DEG_FINISHER = 135
local SLASH_RADIUS = 4.3
local SLASH_RADIUS_FINISHER = 5.2
local SLASH_ROLL_FIRST = math.rad(22)
local SLASH_ROLL_SECOND = math.rad(-22)
local SLASH_ROLL_FINISHER = math.rad(4)
local SLASH_OUTER = Color3.fromRGB(175, 225, 255)
local SLASH_OUTER_FINISHER = Color3.fromRGB(255, 195, 95)
local SLASH_CORE = Color3.fromRGB(240, 250, 255)
local SLASH_CORE_FINISHER = Color3.fromRGB(255, 248, 215)
local SLASH_SECONDS = 0.16
local SLASH_SECONDS_FINISHER = 0.2
local SLASH_SEGMENTS = 6
local SLASH_LIFT = 0.15
local SLASH_MIN_TAPER = 0.18
local SLASH_INNER_RADIUS = 0.84
local SLASH_OUTER_RADIUS = 1.12
local SLASH_CHORD_OVERLAP = 1.48
local SLASH_THICKNESS = 0.16
local SLASH_MIN_THICKNESS = 0.05
local SLASH_DEPTH = 0.95
local SLASH_DEPTH_FINISHER = 1.35
local SLASH_END_THICKNESS = 0.06
local SLASH_END_DEPTH = 0.24
local SLASH_TRANSPARENCY = 0.34
local SLASH_TRANSPARENCY_FINISHER = 0.22

-- Soft, silky impact burst on confirmed hitstop: glowing core flash + translucent ForceField
-- ripple + flying spark burst and point-light flash.
function ComboVfx.hitSpark(position: Vector3, tier: string, armored: boolean?)
	local scale = if tier == "heavy"
		then SPARK_SCALE_HEAVY
		elseif tier == "medium" then SPARK_SCALE_MEDIUM
		else SPARK_SCALE_LIGHT
	local coreColor = if armored then SPARK_CORE_ARMORED else SPARK_CORE
	local ringColor = if armored then SPARK_RING_ARMORED else SPARK_RING

	Vfx.spawnTweenedPart({
		size = Vector3.one * (SPARK_CORE_SIZE * scale),
		cframe = CFrame.new(position),
		color = coreColor,
		shape = Enum.PartType.Ball,
		transparency = SPARK_CORE_TRANSPARENCY,
		duration = SPARK_CORE_SECONDS,
		goal = { Size = Vector3.one * (SPARK_CORE_END_SIZE * scale), Transparency = 1 },
	})

	Vfx.spawnTweenedPart({
		size = Vector3.one * (SPARK_RIPPLE_SIZE * scale),
		cframe = CFrame.new(position),
		color = ringColor,
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = SPARK_RIPPLE_TRANSPARENCY,
		duration = SPARK_RIPPLE_SECONDS,
		goal = { Size = Vector3.one * (SPARK_RIPPLE_END_SIZE * scale), Transparency = 1 },
	})

	-- Sparks that fly, slow and drop rather than four rigid streaks, and a flash that lights the
	-- enemy that was struck.
	Vfx.burst({
		position = position,
		color = coreColor,
		fadeTo = ringColor,
		count = if tier == "heavy"
			then SPARK_BURST_HEAVY
			elseif tier == "medium" then SPARK_BURST_MEDIUM
			else SPARK_BURST_LIGHT,
		speed = NumberRange.new(SPARK_BURST_SPEED_MIN * scale, SPARK_BURST_SPEED_MAX * scale),
		lifetime = SPARK_BURST_LIFETIME,
		size = SPARK_BURST_SIZE * scale,
		gravity = SPARK_BURST_GRAVITY,
		drag = SPARK_BURST_DRAG,
	})
	Vfx.flash({
		position = position,
		color = ringColor,
		range = SPARK_FLASH_RANGE * scale,
		brightness = if tier == "heavy" then SPARK_FLASH_BRIGHTNESS_HEAVY else SPARK_FLASH_BRIGHTNESS,
		duration = SPARK_FLASH_SECONDS,
	})
end

-- Plays only the local attack pose (used when a lunge starts so the windup plays during the
-- step-in and the attack audio fires at impact).
function ComboVfx.attackWindup(step: number)
	PlayerAnimator.playLocal("attack", step)
end

-- Sleek, translucent curved blade-trail crescent for basic 3-hit melee combos so every swing feels
-- silky and fluid without obstructing the camera.
local function spawnLightSlashArc(root: BasePart, direction: Vector3, step: number)
	local dir = Vfx.flatUnit(direction)
	local isFinisher = step >= Config.COMBO_HITS
	local arcDeg = if isFinisher then SLASH_ARC_DEG_FINISHER else SLASH_ARC_DEG
	local radius = if isFinisher then SLASH_RADIUS_FINISHER else SLASH_RADIUS
	local roll = if step == 1 then SLASH_ROLL_FIRST elseif step == 2 then SLASH_ROLL_SECOND else SLASH_ROLL_FINISHER
	local outerColor = if isFinisher then SLASH_OUTER_FINISHER else SLASH_OUTER
	local coreColor = if isFinisher then SLASH_CORE_FINISHER else SLASH_CORE
	local duration = if isFinisher then SLASH_SECONDS_FINISHER else SLASH_SECONDS

	local halfSpan = math.rad(arcDeg * 0.5)
	local segCount = SLASH_SEGMENTS
	local stepRad = (halfSpan * 2) / math.max(segCount - 1, 1)
	local origin = root.Position + Vector3.new(0, SLASH_LIFT, 0)
	local baseCf = CFrame.lookAt(origin, origin + dir) * CFrame.Angles(0, 0, roll)

	for i = 1, segCount do
		local frac = (i - 1) / math.max(segCount - 1, 1)
		local theta = -halfSpan + frac * (halfSpan * 2)
		local taper = math.max(math.sin(frac * math.pi), SLASH_MIN_TAPER)
		local r0 = radius * SLASH_INNER_RADIUS
		local r1 = radius * SLASH_OUTER_RADIUS
		local chord0 = r0 * stepRad * SLASH_CHORD_OVERLAP
		local chord1 = r1 * stepRad * SLASH_CHORD_OVERLAP

		local cf0 = baseCf * CFrame.new(math.sin(theta) * r0, 0, -math.cos(theta) * r0) * CFrame.Angles(0, -theta, 0)
		local cf1 = baseCf * CFrame.new(math.sin(theta) * r1, 0, -math.cos(theta) * r1) * CFrame.Angles(0, -theta, 0)
		Vfx.spawnTweenedPart({
			size = Vector3.new(
				chord0,
				SLASH_THICKNESS * taper + SLASH_MIN_THICKNESS,
				(if isFinisher then SLASH_DEPTH_FINISHER else SLASH_DEPTH) * taper
			),
			cframe = cf0,
			color = if frac > 0.3 and frac < 0.7 then coreColor else outerColor,
			smooth = true,
			transparency = if isFinisher then SLASH_TRANSPARENCY_FINISHER else SLASH_TRANSPARENCY,
			duration = duration,
			goal = {
				Size = Vector3.new(chord1, SLASH_END_THICKNESS, SLASH_END_DEPTH * taper),
				CFrame = cf1,
				Transparency = 1,
			},
		})
	end
end

function ComboVfx.slash(root: BasePart, direction: Vector3, step: number, animStarted: boolean?)
	-- Local player's own kit plays non-spatially (nil position) so it is always crisp regardless
	-- of camera distance or respawn timing; teammates receive a 3D broadcast from CombatService.
	SoundPlayer.play(CombatAudio.attackCue(step, Config.COMBO_HITS), nil, step)
	if not animStarted then
		PlayerAnimator.playLocal("attack", step)
	end
	if root and root.Parent then
		spawnLightSlashArc(root, direction, step)
	end
end

return ComboVfx
