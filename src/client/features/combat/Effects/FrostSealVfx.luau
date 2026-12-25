--!strict
--[[
	Sello de Escarcha (`frostSeal`): a pooled `GroundAoE` rune seal the size of the slowing zone,
	with a burst of ice on cast. It skips the telegraph beat on purpose: a rim that fills up is how
	the enemies warn, and this floor is safe to stand on. See docs/abilities.md.
]]

local RunService = game:GetService("RunService")

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local Vfx = require(Client.core.Vfx)

local FrostSealVfx = {}

-- Where `runeCircle`'s outer line lands inside a GroundAoE of radius 1 (0.873 of a layer drawn at
-- 1.04). Dividing by it puts that line, not the texture's empty border, on the zone's edge.
local RUNE_EDGE = 0.908
local FADE_SECONDS = 0.5
local PULSE_INTERVAL = 1.25
local PULSE_FADE_CUTOFF = 0.2

local SEAL_COLOR = Color3.fromRGB(120, 205, 255)
local ICE_CORE = Color3.fromRGB(232, 248, 255)
local ICE_DEEP = Color3.fromRGB(64, 138, 214)
local CAST_LIFT = Vector3.new(0, 0.8, 0)
local SHARD_COUNT = 8
local SHARD_RADIUS = 2.2
local SHARD_SPEED = 15
local SHARD_UP_SPEED = 13
local SHARD_SECONDS = 0.45
local SHARD_SIZE = 0.42
local SPARK_COUNT = 14
local SPARK_SPEED = NumberRange.new(12, 24)
local SPARK_LIFETIME = NumberRange.new(0.22, 0.42)
local SPARK_SIZE = 0.46
local FLASH_RANGE = 20
local FLASH_BRIGHTNESS = 3.6
local FLASH_SECONDS = 0.3

type ActiveSeal = {
	handle: GroundAoE.Handle,
	conn: RBXScriptConnection,
}
local activeSeals: { ActiveSeal } = {}

local function castBurst(ground: Vector3)
	Vfx.debris({
		origin = ground,
		count = SHARD_COUNT,
		radius = SHARD_RADIUS,
		color = SEAL_COLOR,
		accentColor = ICE_CORE,
		material = Enum.Material.Ice,
		speed = SHARD_SPEED,
		upSpeed = SHARD_UP_SPEED,
		duration = SHARD_SECONDS,
		size = SHARD_SIZE,
		stretch = true,
	})
	Vfx.burst({
		position = ground + CAST_LIFT,
		color = ICE_CORE,
		fadeTo = ICE_DEEP,
		count = SPARK_COUNT,
		speed = SPARK_SPEED,
		lifetime = SPARK_LIFETIME,
		size = SPARK_SIZE,
	})
	Vfx.flash({
		position = ground + CAST_LIFT,
		color = SEAL_COLOR,
		range = FLASH_RANGE,
		brightness = FLASH_BRIGHTNESS,
		duration = FLASH_SECONDS,
	})
end

function FrostSealVfx.play(position: Vector3, radius: number, seconds: number)
	local ground = Vector3.new(position.X, 0, position.Z)
	castBurst(ground)

	local handle = GroundAoE.acquire("frostSeal", ground, radius / RUNE_EDGE)
	if not handle then
		return
	end
	local startedAt = os.clock()
	handle:detonate(startedAt)
	handle:step(0, startedAt, 1, true, 0)

	local fadeFrom = math.max(seconds - FADE_SECONDS, 0)
	local lastPulseAt = 0
	local entry: ActiveSeal
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local clock = os.clock()
		local elapsed = clock - startedAt
		if elapsed >= seconds then
			conn:Disconnect()
			handle:release()
			local index = table.find(activeSeals, entry)
			if index then
				table.remove(activeSeals, index)
			end
			return
		end
		local fade = math.max(elapsed - fadeFrom, 0) / FADE_SECONDS
		if elapsed - lastPulseAt >= PULSE_INTERVAL and fade < PULSE_FADE_CUTOFF then
			lastPulseAt = elapsed
			handle:pulseShock(clock)
		end
		handle:step(dt, clock, 1, true, fade)
	end)
	entry = { handle = handle, conn = conn }
	table.insert(activeSeals, entry)
end

function FrostSealVfx.clear()
	for _, seal in ipairs(activeSeals) do
		seal.conn:Disconnect()
		seal.handle:release()
	end
	table.clear(activeSeals)
end

return FrostSealVfx
