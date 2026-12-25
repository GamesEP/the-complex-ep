--!strict
--[[
	Lanza de Luz (`lightLance`): a pooled beam (`BeamVfx`, preset `lightLance`) as long as the hit,
	a flash at the throwing hand and sparks along the line. See docs/abilities.md.
]]

local Client = script:FindFirstAncestor("Client")
local BeamVfx = require(Client.core.BeamVfx)
local Vfx = require(Client.core.Vfx)

local Common = require(script.Parent.Common)

local LightLanceVfx = {}

local LANCE_COLOR = Color3.fromRGB(255, 236, 170)
local LANCE_CORE = Color3.fromRGB(255, 252, 236)
local LANCE_EMBER = Color3.fromRGB(236, 178, 84)
local CHEST_LIFT = Vector3.new(0, 0.6, 0)

local HAND_NAME = "RightHand"
-- Further than this from the cast, the hand belongs to a body that has moved on or respawned.
local HAND_MAX_DISTANCE = 8
local HAND_BALL_SIZE = Vector3.one * 2.2
local HAND_BALL_END_SIZE = Vector3.one * 0.2
local HAND_BALL_TRANSPARENCY = 0.05
local HAND_BALL_SECONDS = 0.2
local HAND_FLASH_RANGE = 20
local HAND_FLASH_BRIGHTNESS = 4.6
local HAND_FLASH_SECONDS = 0.28

-- Fractions of the range; the last one stops short so its sparks do not fly past the hit's end.
local SPARK_FRACTIONS = { 0.15, 0.4, 0.65, 0.88 }
local SPARK_COUNT = 5
local SPARK_SPEED = NumberRange.new(5, 13)
local SPARK_LIFETIME = NumberRange.new(0.18, 0.34)
local SPARK_SIZE = 0.46
local SPARK_SPREAD = 70
local SPARK_DRAG = 4

local function handPosition(caster: any, origin: Vector3): Vector3
	local root = Common.rootOfPlayer(caster)
	local character = root and root.Parent
	local hand = character and character:FindFirstChild(HAND_NAME)
	if hand and hand:IsA("BasePart") and (hand.Position - origin).Magnitude <= HAND_MAX_DISTANCE then
		return hand.Position
	end
	return origin
end

function LightLanceVfx.play(caster: any, origin: Vector3, facing: Vector3, range: number)
	local dir = Vfx.flatUnit(facing)
	local chest = origin + CHEST_LIFT
	BeamVfx.play("lightLance", chest, chest + dir * range)

	local hand = handPosition(caster, chest)
	Vfx.spawnTweenedPart({
		size = HAND_BALL_SIZE,
		cframe = CFrame.new(hand),
		color = LANCE_CORE,
		smooth = true,
		transparency = HAND_BALL_TRANSPARENCY,
		duration = HAND_BALL_SECONDS,
		goal = { Size = HAND_BALL_END_SIZE, Transparency = 1 },
	})
	Vfx.flash({
		position = hand,
		color = LANCE_COLOR,
		range = HAND_FLASH_RANGE,
		brightness = HAND_FLASH_BRIGHTNESS,
		duration = HAND_FLASH_SECONDS,
	})

	for _, fraction in ipairs(SPARK_FRACTIONS) do
		Vfx.burst({
			position = chest + dir * (range * fraction),
			color = LANCE_COLOR,
			fadeTo = LANCE_EMBER,
			count = SPARK_COUNT,
			speed = SPARK_SPEED,
			lifetime = SPARK_LIFETIME,
			size = SPARK_SIZE,
			spread = SPARK_SPREAD,
			drag = SPARK_DRAG,
			direction = dir,
		})
	end
end

return LightLanceVfx
