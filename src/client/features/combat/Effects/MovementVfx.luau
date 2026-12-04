--!strict
--[[
	Evasive movement: the dash's moonlit-silver afterimages and wind ribbon, and the acrobatic
	double jump's dual vortex rings, silver flash, and billowing puffs.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local Common = require(script.Parent.Common)

local MovementVfx = {}

-- Dash: two moonlit-silver afterimages and a ribbon trail on the root.
local DASH_ECHO_FIRST = Color3.fromRGB(178, 214, 248)
local DASH_ECHO_FIRST_TRANSPARENCY = 0.5
local DASH_ECHO_FIRST_FADE = 0.22
local DASH_ECHO_SECOND = Color3.fromRGB(132, 168, 224)
local DASH_ECHO_SECOND_TRANSPARENCY = 0.6
local DASH_ECHO_SECOND_FADE = 0.2
local DASH_ECHO_SECOND_AT = 0.48
local DASH_TRAIL_HALF_HEIGHT = 1.2
local DASH_TRAIL_HEAD = Color3.fromRGB(244, 242, 236)
local DASH_TRAIL_MID = Color3.fromRGB(168, 206, 244)
local DASH_TRAIL_TAIL = Color3.fromRGB(108, 128, 188)
local DASH_TRAIL_TRANSPARENCY = 0.35
local DASH_TRAIL_WIDTH_HEAD = 0.9
local DASH_TRAIL_WIDTH_TAIL = 0.05
local DASH_TRAIL_LIFETIME = 0.2
local DASH_TRAIL_STOP_GRACE = 0.02
local DASH_TRAIL_DEBRIS_GRACE = 0.26

-- Double jump: dual moonlit vortex rings, brief flash, upward sparks, and six billowing puffs.
local JUMP_FEET_DROP = 2.2
local JUMP_RING_OUTER_COLOR = Color3.fromRGB(168, 212, 246)
local JUMP_RING_INNER_COLOR = Color3.fromRGB(246, 242, 232)
local JUMP_FLASH_COLOR = Color3.fromRGB(178, 214, 248)
local JUMP_BURST_CORE = Color3.fromRGB(246, 244, 236)
local JUMP_BURST_END = Color3.fromRGB(142, 188, 236)
local JUMP_PUFFS = 6
local JUMP_PUFF_YAW_JITTER = 0.35
local JUMP_PUFF_SIZE = 0.65
local JUMP_PUFF_SIZE_JITTER = 0.3
local JUMP_PUFF_START = 0.9
local JUMP_PUFF_LIGHT = Color3.fromRGB(244, 242, 234)
local JUMP_PUFF_DARK = Color3.fromRGB(168, 206, 240)
local JUMP_PUFF_TRANSPARENCY = 0.34
local JUMP_PUFF_SECONDS = 0.26
local JUMP_PUFF_REACH = 2.8
local JUMP_PUFF_REACH_JITTER = 0.8
local JUMP_PUFF_SINK = 0.85
local JUMP_PUFF_END_SIZE = 1.45

function MovementVfx.dash(root: BasePart)
	local character = root.Parent
	local duration = Config.DASH_DURATION

	if character and character:IsA("Model") then
		Common.spawnCharacterEcho(character, DASH_ECHO_FIRST, DASH_ECHO_FIRST_TRANSPARENCY, DASH_ECHO_FIRST_FADE)
		task.delay(duration * DASH_ECHO_SECOND_AT, function()
			if character.Parent then
				Common.spawnCharacterEcho(
					character,
					DASH_ECHO_SECOND,
					DASH_ECHO_SECOND_TRANSPARENCY,
					DASH_ECHO_SECOND_FADE
				)
			end
		end)
	end

	if root.Parent then
		local topAtt = Instance.new("Attachment")
		topAtt.Position = Vector3.new(0, DASH_TRAIL_HALF_HEIGHT, 0)
		topAtt.Parent = root

		local botAtt = Instance.new("Attachment")
		botAtt.Position = Vector3.new(0, -DASH_TRAIL_HALF_HEIGHT, 0)
		botAtt.Parent = root

		local trail = Instance.new("Trail")
		trail.Attachment0 = topAtt
		trail.Attachment1 = botAtt
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, DASH_TRAIL_HEAD),
			ColorSequenceKeypoint.new(0.5, DASH_TRAIL_MID),
			ColorSequenceKeypoint.new(1, DASH_TRAIL_TAIL),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, DASH_TRAIL_TRANSPARENCY),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, DASH_TRAIL_WIDTH_HEAD),
			NumberSequenceKeypoint.new(1, DASH_TRAIL_WIDTH_TAIL),
		})
		trail.Lifetime = DASH_TRAIL_LIFETIME
		trail.LightEmission = 1
		trail.Parent = root

		task.delay(duration + DASH_TRAIL_STOP_GRACE, function()
			if trail.Parent then
				trail.Enabled = false
			end
		end)
		Debris:AddItem(trail, duration + DASH_TRAIL_DEBRIS_GRACE)
		Debris:AddItem(topAtt, duration + DASH_TRAIL_DEBRIS_GRACE)
		Debris:AddItem(botAtt, duration + DASH_TRAIL_DEBRIS_GRACE)
	end

	SoundPlayer.play("playerDash")
	PlayerAnimator.playLocal("dash")
end

function MovementVfx.doubleJump(root: BasePart)
	local origin = root.Position - Vector3.new(0, JUMP_FEET_DROP, 0)
	Vfx.ring({
		position = origin,
		from = 0.8,
		to = 4.6,
		color = JUMP_RING_OUTER_COLOR,
		duration = 0.28,
		width = 0.52,
	})
	Vfx.ring({
		position = origin + Vector3.new(0, 0.35, 0),
		from = 0.5,
		to = 3.1,
		color = JUMP_RING_INNER_COLOR,
		duration = 0.22,
		width = 0.34,
		halo = false,
	})
	Vfx.flash({
		position = origin + Vector3.new(0, 0.8, 0),
		color = JUMP_FLASH_COLOR,
		range = 12,
		brightness = 2.4,
		duration = 0.2,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 0.4, 0),
		color = JUMP_BURST_CORE,
		fadeTo = JUMP_BURST_END,
		count = 14,
		speed = NumberRange.new(10, 20),
		lifetime = NumberRange.new(0.18, 0.34),
		size = 0.42,
		spread = 70,
		drag = 5,
		gravity = -6,
	})

	for i = 1, JUMP_PUFFS do
		local a = (i / JUMP_PUFFS) * math.pi * 2 + math.random() * JUMP_PUFF_YAW_JITTER
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		Vfx.spawnTweenedPart({
			size = Vector3.one * (JUMP_PUFF_SIZE + math.random() * JUMP_PUFF_SIZE_JITTER),
			cframe = CFrame.new(origin + dir * JUMP_PUFF_START),
			color = if i % 2 == 0 then JUMP_PUFF_LIGHT else JUMP_PUFF_DARK,
			shape = Enum.PartType.Ball,
			transparency = JUMP_PUFF_TRANSPARENCY,
			duration = JUMP_PUFF_SECONDS,
			goal = {
				Position = origin
					+ dir * (JUMP_PUFF_REACH + math.random() * JUMP_PUFF_REACH_JITTER)
					- Vector3.new(0, JUMP_PUFF_SINK, 0),
				Size = Vector3.one * JUMP_PUFF_END_SIZE,
				Transparency = 1,
			},
		})
	end

	SoundPlayer.play("doubleJump")
	PlayerAnimator.playLocal("doubleJump")
end

return MovementVfx
