--!strict
--[[
	One-shot boss VFX spawned by server `EnemyAnim` events for Oh, My, Gon, and OhMyGon:
	cone smash eruptions, plasma nova bursts, phase-shift storms, photonic blade flares,
	gravity bursts, and expanding boss shock rings. See docs/combat.md.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local Types = require(script.Parent.Types)

local EnemyBossVfx = {}

local QUART_OUT = TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

-- Oh / OhMyGon Titanic Maul cone smash.
local CONE_FLOOR_Y = 0.28
local CONE_HALF_ARC = math.rad(56)
local CONE_RAY_COUNT = 5
local CONE_FLASH_COLOR = Color3.fromRGB(255, 110, 35)
local CONE_RING_COLOR = Color3.fromRGB(255, 95, 32)
local CONE_CENTER_COLOR = Color3.fromRGB(255, 235, 145)
local CONE_FISSURE_END_COLOR = Color3.fromRGB(165, 32, 16)
local CONE_GEYSER_COLOR = Color3.fromRGB(255, 88, 30)
local CONE_GEYSER_CORE = Color3.fromRGB(255, 235, 155)
local CONE_DEBRIS_STONE = Color3.fromRGB(78, 74, 82)
local CONE_DEBRIS_EMBER = Color3.fromRGB(255, 145, 42)
local CONE_CENTER_SPEC: Types.PartSpec = {
	name = "BossConeFissure",
	color = CONE_CENTER_COLOR,
	material = Enum.Material.Neon,
	transparency = 0.06,
}
local CONE_SIDE_SPEC: Types.PartSpec = {
	name = "BossConeFissure",
	color = CONE_RING_COLOR,
	material = Enum.Material.Neon,
	transparency = 0.06,
}

-- Boss Nova burst.
local NOVA_FLOOR_Y = 0.3
local NOVA_OUTER_COLOR = Color3.fromRGB(255, 105, 45)
local NOVA_INNER_COLOR = Color3.fromRGB(220, 75, 255)
local NOVA_FLASH_COLOR = Color3.fromRGB(255, 115, 55)
local NOVA_BURST_CORE = Color3.fromRGB(255, 235, 165)
local NOVA_BURST_END = Color3.fromRGB(220, 65, 255)

-- Boss Phase Shift.
local PHASE_DEFAULT_ACCENT = Color3.fromRGB(255, 55, 85)
local PHASE_FLOOR_Y = 0.32
local PHASE_CORE_COLOR = Color3.fromRGB(255, 235, 245)
local PHASE_VIOLET = Color3.fromRGB(195, 75, 255)
local PHASE_LIGHTNING_ALT = Color3.fromRGB(220, 75, 255)
local PHASE_LIGHTNING_CORE = Color3.fromRGB(255, 245, 255)
local PHASE_DEBRIS_ACCENT = Color3.fromRGB(255, 225, 145)

-- Boss My blades flare.
local MY_BLADE_COLOR = Color3.fromRGB(184, 78, 255)
local MY_BLADE_CORE = Color3.fromRGB(224, 218, 255)

-- Boss Gon gravity burst & shock ring.
local GON_FLOOR_Y = 0.3
local GON_PILLAR_COLOR = Color3.fromRGB(68, 255, 145)
local GON_CORE_COLOR = Color3.fromRGB(230, 255, 135)
local GON_RING_COLOR = Color3.fromRGB(85, 255, 145)
local GON_DEBRIS_COLOR = Color3.fromRGB(115, 255, 95)
local SHOCK_INNER_COLOR = Color3.fromRGB(245, 255, 240)
local SHOCK_RING_FLOOR_Y = 0.28
local SHOCK_RING_INNER_Y = 0.36

local makeVfxPart: Types.MakeVfxPart = nil :: any

function EnemyBossVfx.init(context: Types.Context)
	makeVfxPart = context.makeVfxPart
end

-- Boss Oh / OhMyGon directional Titanic Maul cone eruption: 5 molten fissure rays + magma geysers + debris.
function EnemyBossVfx.spawnConeSmash(origin: Vector3, direction: Vector3, range: number)
	local dir = Vfx.flatUnit(direction)
	local base = Vector3.new(origin.X, CONE_FLOOR_Y, origin.Z)

	Vfx.flash({
		position = base + dir * (range * 0.45) + Vector3.new(0, 2, 0),
		color = CONE_FLASH_COLOR,
		range = range * 2.0,
		brightness = 5.5,
		duration = 0.42,
	})
	Vfx.ring({
		position = base + dir * (range * 0.38),
		from = 2.0,
		to = range * 0.72,
		color = CONE_RING_COLOR,
		duration = 0.38,
		width = 0.95,
	})

	for i = 1, CONE_RAY_COUNT do
		local frac = (i - 1) / (CONE_RAY_COUNT - 1)
		local theta = -CONE_HALF_ARC + frac * (CONE_HALF_ARC * 2)
		local c, s = math.cos(theta), math.sin(theta)
		local rayDir = Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
		local mid = base + rayDir * (range * 0.5)
		local fissure = makeVfxPart(if i == 3 then CONE_CENTER_SPEC else CONE_SIDE_SPEC)
		fissure.Size = Vector3.new(if i == 3 then 1.8 else 1.25, 0.32, range * 0.95)
		fissure.CFrame = CFrame.lookAt(mid, mid + rayDir)
		TweenService:Create(fissure, QUART_OUT, {
			Size = Vector3.new(0.18, 0.08, range * 1.05),
			Color = CONE_FISSURE_END_COLOR,
			Transparency = 1,
		}):Play()
		Debris:AddItem(fissure, 0.46)

		if i == 1 or i == 3 or i == 5 then
			local geyserPos = base + rayDir * (range * 0.68)
			task.delay(0.06 * math.abs(i - 3), function()
				Vfx.pillar({
					position = geyserPos,
					radius = 2.2,
					height = 12,
					color = CONE_GEYSER_COLOR,
					coreColor = CONE_GEYSER_CORE,
					duration = 0.34,
					rings = 1,
				})
			end)
		end
	end

	Vfx.debris({
		origin = base + dir * (range * 0.45),
		count = 14,
		radius = range * 0.25,
		color = CONE_DEBRIS_STONE,
		accentColor = CONE_DEBRIS_EMBER,
		speed = 26,
		upSpeed = 24,
		duration = 0.6,
		size = 0.85,
		material = Enum.Material.Concrete,
	})
end

function EnemyBossVfx.spawnBossNovaBurst(origin: Vector3)
	local ground = Vector3.new(origin.X, NOVA_FLOOR_Y, origin.Z)
	Vfx.ring({
		position = ground,
		from = 2.0,
		to = 18,
		color = NOVA_OUTER_COLOR,
		duration = 0.36,
		width = 0.9,
	})
	Vfx.ring({
		position = ground + Vector3.new(0, 0.2, 0),
		from = 1.5,
		to = 12,
		color = NOVA_INNER_COLOR,
		duration = 0.28,
		width = 0.6,
		halo = false,
	})
	Vfx.flash({
		position = origin,
		color = NOVA_FLASH_COLOR,
		range = 34,
		brightness = 5.5,
		duration = 0.36,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 1.2, 0),
		color = NOVA_BURST_CORE,
		fadeTo = NOVA_BURST_END,
		count = 26,
		speed = NumberRange.new(18, 36),
		lifetime = NumberRange.new(0.28, 0.5),
		size = 0.65,
		spread = 85,
		drag = 4,
	})
end

function EnemyBossVfx.spawnBossPhaseShift(origin: Vector3, accent: Color3?)
	local col = accent or PHASE_DEFAULT_ACCENT
	local ground = Vector3.new(origin.X, PHASE_FLOOR_Y, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = 5.5,
		height = 42,
		color = col,
		coreColor = PHASE_CORE_COLOR,
		duration = 0.95,
		rings = 3,
	})
	Vfx.flash({ position = origin + Vector3.new(0, 4, 0), color = col, range = 56, brightness = 7.0, duration = 0.85 })
	for i = 0, 2 do
		task.delay(i * 0.14, function()
			Vfx.ring({
				position = ground + Vector3.new(0, i * 0.4, 0),
				from = 2.5,
				to = 32 + i * 10,
				color = if i % 2 == 0 then col else PHASE_VIOLET,
				duration = 0.55,
				width = 1.15,
			})
		end)
	end
	for k = 1, 4 do
		local a = (k / 4) * math.pi * 2 + math.random() * 0.4
		Vfx.lightning({
			from = origin + Vector3.new(0, 3.0, 0),
			to = origin + Vector3.new(math.cos(a) * 14, 24 + math.random() * 10, math.sin(a) * 14),
			color = if k % 2 == 0 then PHASE_LIGHTNING_ALT else col,
			coreColor = PHASE_LIGHTNING_CORE,
			duration = 0.65,
			segments = 8,
			jitter = 2.6,
			thickness = 0.48,
			branches = 3,
		})
	end
	Vfx.debris({
		origin = ground,
		count = 18,
		radius = 4.0,
		color = col,
		accentColor = PHASE_DEBRIS_ACCENT,
		speed = 32,
		upSpeed = 28,
		duration = 0.72,
		size = 0.68,
		stretch = true,
	})
end

function EnemyBossVfx.spawnMyBladesFlare(origin: Vector3, direction: Vector3)
	local dir = Vfx.flatUnit(direction)
	Vfx.flash({
		position = origin + dir * 2,
		color = MY_BLADE_COLOR,
		range = 20,
		brightness = 4.2,
		duration = 0.22,
	})
	Vfx.burst({
		position = origin + dir * 2.2,
		color = MY_BLADE_CORE,
		fadeTo = MY_BLADE_COLOR,
		count = 20,
		speed = NumberRange.new(20, 40),
		lifetime = NumberRange.new(0.2, 0.38),
		size = 0.55,
		spread = 48,
		drag = 4,
		direction = dir,
	})
end

function EnemyBossVfx.spawnGonGravityBurst(origin: Vector3, radius: number)
	local ground = Vector3.new(origin.X, GON_FLOOR_Y, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = radius * 0.35,
		height = 22,
		color = GON_PILLAR_COLOR,
		coreColor = GON_CORE_COLOR,
		duration = 0.42,
		rings = 2,
	})
	Vfx.ring({
		position = ground,
		from = 1.8,
		to = radius * 1.15,
		color = GON_RING_COLOR,
		duration = 0.38,
		width = 0.95,
	})
	Vfx.flash({
		position = ground + Vector3.new(0, 2, 0),
		color = GON_RING_COLOR,
		range = radius * 2.2,
		brightness = 5.0,
		duration = 0.4,
	})
	Vfx.debris({
		origin = ground,
		count = 12,
		radius = radius * 0.3,
		color = GON_DEBRIS_COLOR,
		accentColor = GON_CORE_COLOR,
		speed = 22,
		upSpeed = 20,
		duration = 0.52,
		size = 0.58,
	})
end

function EnemyBossVfx.spawnBossShockRing(origin: Vector3, radius: number, duration: number, color: Color3?)
	local col = color or GON_RING_COLOR
	Vfx.ring({
		position = Vector3.new(origin.X, math.max(origin.Y, SHOCK_RING_FLOOR_Y), origin.Z),
		from = 2.0,
		to = math.max(radius, 3.0),
		color = col,
		duration = duration,
		width = 0.9 * 1.3,
	})
	Vfx.ring({
		position = Vector3.new(origin.X, SHOCK_RING_INNER_Y, origin.Z),
		from = 1.6,
		to = radius * 0.72,
		color = SHOCK_INNER_COLOR,
		duration = duration * 0.8,
		width = 0.45,
		halo = false,
	})
	Vfx.flash({ position = origin + Vector3.new(0, 1.5, 0), color = col, range = 28, brightness = 4.2, duration = 0.35 })
end

return EnemyBossVfx
