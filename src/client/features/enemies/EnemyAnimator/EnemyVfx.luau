--[[
	One-shot enemy effects: each is spawned by a server `EnemyAnim` event (or by a telegraph),
	plays out on its own tweens and `Debris` lifetime, and is never touched again. Ballistic
	sparks and droplets are advanced per frame by `stepBallistics`.

	Every part goes in the corpse folder, outside `World.Enemies`, so target-locking never latches
	onto an effect. See docs/combat.md.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local Types = require(script.Parent.Types)

local EnemyVfx = {}

local QUAD = Enum.EasingStyle.Quad
local QUART = Enum.EasingStyle.Quart
local OUT = Enum.EasingDirection.Out
local IN = Enum.EasingDirection.In

-- Roblox Cylinders extend along local +X; rotating +90 deg around Y aligns +X with forward (-Z).
local BEAM_CYL_ROT = CFrame.Angles(0, math.rad(90), 0)

-- The one-shot spawners below run once per server event, not per frame, so their tunables are
-- grouped per effect rather than hoisted into individual locals.

-- Artillero / Gon toxic splash: an expanding rim plus acid droplets.
local SPLASH = table.freeze({
	Y = 0.35,
	RIM_COLOR = Color3.fromRGB(165, 255, 65),
	RIM_START_RADIUS = 1.5,
	RIM_REACH = 1.02, -- of the splash radius
	RIM_DURATION = 0.34,
	RIM_WIDTH = 0.85,
	DROPLET_COUNT = 10,
	DROPLET_COLOR_PALE = Color3.fromRGB(195, 255, 85),
	DROPLET_COLOR = Color3.fromRGB(110, 245, 48),
	DROPLET_REACH = 1.45, -- horizontal speed, per stud of splash radius
	DROPLET_UP_MIN = 13,
	DROPLET_UP_SPREAD = 10,
	DROPLET_SIZE_MIN = 0.55,
	DROPLET_SIZE_SPREAD = 0.55,
	DROPLET_GRAVITY = 42,
	DROPLET_LIFE_MIN = 0.45,
	DROPLET_LIFE_SPREAD = 0.25,
})

-- Detonante (`exploder`) blast, one group per layer in spawn order.
local EXPLOSION = table.freeze({
	CENTER_MIN_Y = 1.4,
	FLOOR_Y = 0.32,
	HOT_COLOR = Color3.fromRGB(255, 118, 36),

	CORE_COLOR = Color3.fromRGB(255, 250, 215),
	CORE_SIZE = 2.2,
	CORE_GROWTH = 1.15, -- final diameter, per stud of blast radius
	CORE_TWEEN = TweenInfo.new(0.16, QUAD, OUT),
	CORE_LIFETIME = 0.3,
	LIGHT_COLOR = Color3.fromRGB(255, 168, 62),
	LIGHT_RANGE_SCALE = 2.6,
	LIGHT_MIN_RANGE = 36,
	LIGHT_BRIGHTNESS = 5.5,
	LIGHT_TWEEN = TweenInfo.new(0.26, QUAD, OUT),

	FIREBALL_COUNT = 4,
	FIREBALL_ALT_COLOR = Color3.fromRGB(255, 175, 45),
	FIREBALL_END_COLOR = Color3.fromRGB(165, 42, 16),
	FIREBALL_START_SIZE = 0.26, -- of the blast radius
	FIREBALL_SIZE_MIN = 0.68,
	FIREBALL_SIZE_SPREAD = 0.32,
	FIREBALL_DUR_MIN = 0.32,
	FIREBALL_DUR_SPREAD = 0.16,
	FIREBALL_LINGER = 0.06,

	SMOKE_COUNT = 7,
	SMOKE_COLOR_EMBER = Color3.fromRGB(95, 52, 34),
	SMOKE_COLOR = Color3.fromRGB(48, 44, 48),
	SMOKE_END_COLOR = Color3.fromRGB(26, 26, 30),
	SMOKE_START_SIZE = 0.22, -- of the blast radius
	SMOKE_SIZE_MIN = 0.55,
	SMOKE_SIZE_SPREAD = 0.35,
	SMOKE_DUR_MIN = 0.52,
	SMOKE_DUR_SPREAD = 0.32,
	SMOKE_LINGER = 0.08,

	RIM_START_RADIUS = 1.4,
	RIM_COLOR = Color3.fromRGB(255, 130, 45),
	RIM_DURATION = 0.38,
	RIM_WIDTH = 1.1,
	INNER_RIM_START_RADIUS = 1,
	INNER_RIM_REACH = 0.7,
	INNER_RIM_COLOR = Color3.fromRGB(255, 225, 150),
	INNER_RIM_DURATION = 0.28,
	INNER_RIM_WIDTH = 0.7,

	SHRAPNEL_COUNT = 12,
	SHRAPNEL_COLOR_HOT = Color3.fromRGB(255, 240, 140),
	SHRAPNEL_COLOR = Color3.fromRGB(255, 115, 35),
	SHRAPNEL_SIZE = Vector3.new(0.28, 0.28, 1.55),
	SHRAPNEL_MIN_REACH = 10, -- blast radius floor for shrapnel speed
	SHRAPNEL_UP_MIN = 16,
	SHRAPNEL_UP_SPREAD = 20,
	SHRAPNEL_GRAVITY = 56,
	SHRAPNEL_LIFE_MIN = 0.42,
	SHRAPNEL_LIFE_SPREAD = 0.3,

	EMBER_HOST_SIZE = Vector3.new(2, 1, 2),
	EMBER_COLOR = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 140)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 110, 32)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 36, 40)),
	}),
	EMBER_SIZE = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0.1),
	}),
	EMBER_TRANSPARENCY = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	}),
	EMBER_LIFETIME = NumberRange.new(0.45, 0.9),
	EMBER_SPEED = NumberRange.new(10, 26),
	EMBER_SPREAD = Vector2.new(85, 85),
	EMBER_ACCELERATION = Vector3.new(0, -18, 0),
	EMBER_LIGHT_EMISSION = 0.85,
	EMBER_BURST = 22,
	EMBER_LIFETIME_HOST = 1.1,
})

-- Paso Fantasma finisher: a crescent of arc segments plus radiating sparks.
local PHANTOM_SLASH = table.freeze({
	CENTER_MIN_Y = 2.2,
	SEGS = 8,
	ARC = math.rad(152),
	START_RADIUS = 4.6,
	END_RADIUS = 6.4,
	TILT = 1.35, -- vertical rise across the arc
	END_TILT_SCALE = 1.25,
	CORE_FROM = 0.35, -- the arc's middle band is drawn white-hot
	CORE_TO = 0.72,
	CORE_COLOR = Color3.fromRGB(230, 254, 255),
	EDGE_COLOR = Color3.fromRGB(70, 238, 255),
	END_COLOR = Color3.fromRGB(165, 72, 255),
	START_WIDTH = 1.55,
	START_HEIGHT = 0.24,
	END_WIDTH = 0.35,
	END_HEIGHT = 0.1,
	CHORD_OVERLAP = 1.38,
	MIN_LENGTH = 0.55,
	ROLL = CFrame.Angles(0, 0, math.rad(-14)),
	TWEEN = TweenInfo.new(0.28, QUART, OUT),
	LIFETIME = 0.34,

	SPARK_COUNT = 6,
	SPARK_ARC_SHARE = 0.45,
	SPARK_COLOR_HOT = Color3.fromRGB(255, 245, 160),
	SPARK_COLOR = Color3.fromRGB(75, 245, 255),
	SPARK_SIZE = Vector3.new(0.18, 0.18, 1.35),
	SPARK_RADIUS = 3.8,
	SPARK_SPEED_MIN = 22,
	SPARK_SPEED_SPREAD = 14,
	SPARK_UP_MIN = 7,
	SPARK_UP_SPREAD = 7,
	SPARK_GRAVITY = 38,
	SPARK_LIFE_MIN = 0.28,
	SPARK_LIFE_SPREAD = 0.14,
})

-- Paso Fantasma afterimage silhouettes.
local STEP_GHOST = table.freeze({
	SKIP_TRANSPARENCY = 0.95, -- parts this see-through are already invisible; skip them
	ALPHA = 0.42,
	TWEEN = TweenInfo.new(0.32, QUAD, OUT),
	LIFETIME = 0.36,
})

-- Mace seismic slam: two shock rings, a dome, and tumbling debris.
local SLAM = table.freeze({
	FLOOR_Y = 0.28,
	OUTER_START_RADIUS = 1.8,
	OUTER_DURATION = 0.36,
	OUTER_COLOR = Color3.fromRGB(255, 145, 45),
	OUTER_THICKNESS = 0.65,
	OUTER_SEGS = 14,
	INNER_LIFT = Vector3.new(0, 0.08, 0),
	INNER_START_RADIUS = 1.2,
	INNER_REACH = 0.62, -- of the slam radius
	INNER_DURATION = 0.26,
	INNER_COLOR = Color3.fromRGB(255, 235, 160),
	INNER_THICKNESS = 0.46,
	INNER_SEGS = 12,

	DOME_COLOR = Color3.fromRGB(255, 165, 60),
	DOME_ALPHA = 0.22,
	DOME_SIZE = 3.0,
	DOME_LIFT = Vector3.new(0, 0.6, 0),
	DOME_GROWTH = 1.45, -- final diameter, per stud of slam radius
	DOME_TWEEN = TweenInfo.new(0.32, QUAD, OUT),
	DOME_LIFETIME = 0.36,

	CHUNK_COUNT = 10,
	CHUNK_EMBER_COLOR = Color3.fromRGB(255, 165, 55),
	CHUNK_STONE_COLOR = Color3.fromRGB(78, 82, 92),
	CHUNK_START_MIN = 2.0,
	CHUNK_START_SPREAD = 1.5,
	CHUNK_REACH_MIN = 0.55, -- of the slam radius
	CHUNK_REACH_SPREAD = 0.42,
	CHUNK_PEAK_MIN = 2.4,
	CHUNK_PEAK_SPREAD = 2.2,
	CHUNK_PEAK_SHARE = 0.6, -- of the travel, where the arc tops out
	CHUNK_SIZE_MIN = 0.65,
	CHUNK_SIZE_SPREAD = 0.65,
	CHUNK_START_Y = 0.4,
	CHUNK_END_Y = 0.25,
	-- The fall is scheduled for the moment the rise finishes; keep the delay and the rise equal.
	CHUNK_RISE_SECONDS = 0.22,
	CHUNK_RISE_TWEEN = TweenInfo.new(0.22, QUAD, OUT),
	CHUNK_FALL_TWEEN = TweenInfo.new(0.28, QUAD, IN),
	CHUNK_LIFETIME = 0.54,
})

-- Rail-beam discharge: core, halo, twin muzzle rings and a muzzle flash.
local BEAM_BLAST = table.freeze({
	CORE_COLOR = Color3.fromRGB(235, 252, 255),
	CORE_SIZE = 1.85,
	CORE_END_SIZE = 0.12,
	CORE_TWEEN = TweenInfo.new(0.42, QUAD, OUT),
	CORE_LIFETIME = 0.46,

	HALO_COLOR = Color3.fromRGB(55, 215, 255),
	HALO_ALPHA = 0.16,
	HALO_SIZE = 4.0,
	HALO_END_SIZE = 6.2,
	HALO_TWEEN = TweenInfo.new(0.44, QUAD, OUT),
	HALO_LIFETIME = 0.48,

	RING_COUNT = 2,
	RING_SEGS = 10,
	RING_OFFSET = 2.5, -- first ring's distance down the barrel, plus RING_SPACING per ring
	RING_SPACING = 3.5,
	RING_TRAVEL = 6,
	RING_TRAVEL_STEP = 4,
	RING_START_RADIUS = 1.1,
	RING_END_RADIUS = 3.2,
	RING_END_RADIUS_STEP = 0.9,
	RING_COLOR_FIRST = Color3.fromRGB(200, 250, 255),
	RING_COLOR = Color3.fromRGB(70, 225, 255),
	RING_ALPHA = 0.18,
	RING_THICKNESS = 0.28,
	RING_END_THICKNESS = 0.14,
	RING_OVERLAP = 1.4,
	RING_TWEEN = TweenInfo.new(0.32, QUAD, OUT),
	RING_LIFETIME = 0.36,

	MUZZLE_COLOR = Color3.fromRGB(160, 240, 255),
	MUZZLE_ALPHA = 0.12,
	MUZZLE_SIZE = 3.2,
	MUZZLE_END_SIZE = 7.0,
	MUZZLE_OFFSET = 2,
	MUZZLE_TWEEN = TweenInfo.new(0.28, QUAD, OUT),
	MUZZLE_LIFETIME = 0.32,
})

-- Boss frontal cone smash: a slam shockwave pushed forward into the cone.
local CONE_SMASH = table.freeze({
	Y = 0.25,
	REACH = 0.45, -- impact point, as a share of the cone range
	RADIUS = 0.62, -- shockwave radius, as a share of the cone range
})

-- Boss nova / Gon shock ring.
local BOSS_SHOCK_RING = table.freeze({
	COLOR = Color3.fromRGB(85, 255, 145),
	START_RADIUS = 2.0,
	THICKNESS = 0.75,
	SEGS = 16,
})

-- Per-frame: ballistic sparks and droplets.
local BALLISTIC_MIN_DURATION = 0.05
local BALLISTIC_FLOOR_Y = 0.22
local BALLISTIC_BOUNCE_XZ = 0.45
local BALLISTIC_BOUNCE_Y = 0.28
local BALLISTIC_STRETCH_MIN_SPEED = 1
local BALLISTIC_STRETCH_SHRINK_XY = 0.4
local BALLISTIC_STRETCH_SHRINK_Z = 0.35
local BALLISTIC_SHRINK = 0.5
local BALLISTIC_ALPHA = 0.08

local getCorpseFolder: () -> Folder = nil :: any
local makeVfxPart: Types.MakeVfxPart = nil :: any
local ballistics: { Types.BallisticChunk } = nil :: any

function EnemyVfx.init(context: Types.Context)
	getCorpseFolder = context.getCorpseFolder
	makeVfxPart = context.makeVfxPart
	ballistics = context.ballistics
end

type ShockRingSpec = {
	origin: Vector3,
	startRadius: number,
	endRadius: number,
	duration: number,
	color: Color3,
	thickness: number?,
	segCount: number?,
}

-- A smooth expanding floor ring (Vfx.ring). It used to be `segCount` ellipsoids, which read as a
-- jagged polygon from the isometric camera; `segCount` is kept for callers.
local function spawnSmoothShockRing(spec: ShockRingSpec)
	local startR = math.max(spec.startRadius, 1.0)
	Vfx.ring({
		position = Vector3.new(spec.origin.X, math.max(spec.origin.Y, 0.28), spec.origin.Z),
		from = startR,
		to = math.max(spec.endRadius, startR + 1.0),
		color = spec.color,
		duration = spec.duration,
		width = (spec.thickness or 0.58) * 1.3,
	})
end

function EnemyVfx.spawnToxicSplash(origin: Vector3, radius: number)
	local base = Vector3.new(origin.X, SPLASH.Y, origin.Z)
	-- Expanding toxic splash rim, and a green flash on the floor where the shell landed.
	Vfx.ring({
		position = base,
		from = SPLASH.RIM_START_RADIUS,
		to = radius * SPLASH.RIM_REACH,
		color = SPLASH.RIM_COLOR,
		duration = SPLASH.RIM_DURATION,
		width = SPLASH.RIM_WIDTH,
	})
	Vfx.flash({
		position = base + Vector3.new(0, 1, 0),
		color = Color3.fromRGB(150, 255, 70),
		range = radius * 2,
		brightness = 3,
		duration = 0.35,
	})
	Vfx.burst({
		position = base + Vector3.new(0, 0.5, 0),
		color = Color3.fromRGB(210, 255, 120),
		fadeTo = Color3.fromRGB(70, 160, 30),
		count = 16,
		texture = "glow",
		speed = NumberRange.new(8, 16),
		lifetime = NumberRange.new(0.3, 0.55),
		size = 0.9,
		spread = 70,
		gravity = 30,
	})

	-- 10 flying neon-green acid droplets arcing upward and splashing back into the pool.
	local t = os.clock()
	for i = 1, SPLASH.DROPLET_COUNT do
		local angle = (i / SPLASH.DROPLET_COUNT) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local spd = (0.65 + math.random() * 0.75) * radius * SPLASH.DROPLET_REACH
		local up = SPLASH.DROPLET_UP_MIN + math.random() * SPLASH.DROPLET_UP_SPREAD
		local drop = makeVfxPart(
			"ToxicDroplet",
			if i % 2 == 0 then SPLASH.DROPLET_COLOR_PALE else SPLASH.DROPLET_COLOR,
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.1
		)
		local sz = SPLASH.DROPLET_SIZE_MIN + math.random() * SPLASH.DROPLET_SIZE_SPREAD
		drop.Size = Vector3.one * sz
		drop.Position = base + Vector3.new(0, 0.5, 0)
		table.insert(ballistics, {
			part = drop,
			velocity = Vector3.new(math.cos(angle) * spd, up, math.sin(angle) * spd),
			gravity = SPLASH.DROPLET_GRAVITY,
			startedAt = t,
			duration = SPLASH.DROPLET_LIFE_MIN + math.random() * SPLASH.DROPLET_LIFE_SPREAD,
			baseSize = Vector3.one * sz,
			stretch = false,
		})
	end
end

-- 1. Blinding white-gold detonation core + brief arena PointLight flash.
local function spawnExplosionCore(center: Vector3, blastRadius: number)
	local core = makeVfxPart("ExploderCoreFlash", EXPLOSION.CORE_COLOR, Enum.Material.Neon, Enum.PartType.Ball, 0.0)
	core.Size = Vector3.one * EXPLOSION.CORE_SIZE
	core.Position = center
	local light = Instance.new("PointLight")
	light.Color = EXPLOSION.LIGHT_COLOR
	light.Range = math.max(blastRadius * EXPLOSION.LIGHT_RANGE_SCALE, EXPLOSION.LIGHT_MIN_RANGE)
	light.Brightness = EXPLOSION.LIGHT_BRIGHTNESS
	light.Shadows = false
	light.Parent = core
	TweenService:Create(core, EXPLOSION.CORE_TWEEN, {
		Size = Vector3.one * (blastRadius * EXPLOSION.CORE_GROWTH),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, EXPLOSION.LIGHT_TWEEN, {
		Brightness = 0,
	}):Play()
	Debris:AddItem(core, EXPLOSION.CORE_LIFETIME)
end

-- 2. Staggered inner fiery fireball puffs expanding rapidly outward.
local function spawnExplosionFireballs(center: Vector3, blastRadius: number, hotColor: Color3)
	for i = 1, EXPLOSION.FIREBALL_COUNT do
		local a = (i / EXPLOSION.FIREBALL_COUNT) * math.pi * 2 + math.random() * 0.8
		local rOff = blastRadius * (0.18 + math.random() * 0.2)
		local startPos = center + Vector3.new(math.cos(a) * 1.2, (math.random() - 0.3) * 1.4, math.sin(a) * 1.2)
		local endPos = center + Vector3.new(math.cos(a) * rOff, 2.2 + math.random() * 2.8, math.sin(a) * rOff)
		local puff = makeVfxPart(
			"ExploderFireball",
			if i % 2 == 0 then EXPLOSION.FIREBALL_ALT_COLOR else hotColor,
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.12
		)
		puff.Size = Vector3.one * (blastRadius * EXPLOSION.FIREBALL_START_SIZE)
		puff.Position = startPos
		local targetDiam = blastRadius * (EXPLOSION.FIREBALL_SIZE_MIN + math.random() * EXPLOSION.FIREBALL_SIZE_SPREAD)
		local dur = EXPLOSION.FIREBALL_DUR_MIN + math.random() * EXPLOSION.FIREBALL_DUR_SPREAD
		TweenService:Create(puff, TweenInfo.new(dur, QUART, OUT), {
			Size = Vector3.one * targetDiam,
			Position = endPos,
			Color = EXPLOSION.FIREBALL_END_COLOR,
			Transparency = 1,
		}):Play()
		Debris:AddItem(puff, dur + EXPLOSION.FIREBALL_LINGER)
	end
end

-- 3. Billowing dark smoke clouds rolling outward and rising from the blast.
local function spawnExplosionSmoke(floorBase: Vector3, blastRadius: number)
	for i = 1, EXPLOSION.SMOKE_COUNT do
		local a = (i / EXPLOSION.SMOKE_COUNT) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local rEnd = blastRadius * (0.42 + math.random() * 0.36)
		local startPos = floorBase + Vector3.new(math.cos(a) * 1.5, 0.8, math.sin(a) * 1.5)
		local endPos = floorBase + Vector3.new(math.cos(a) * rEnd, 3.8 + math.random() * 4.5, math.sin(a) * rEnd)
		local smoke = makeVfxPart(
			"ExploderSmoke",
			if i % 3 == 0 then EXPLOSION.SMOKE_COLOR_EMBER else EXPLOSION.SMOKE_COLOR,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			0.22
		)
		smoke.Size = Vector3.one * (blastRadius * EXPLOSION.SMOKE_START_SIZE)
		smoke.Position = startPos
		local targetDiam = blastRadius * (EXPLOSION.SMOKE_SIZE_MIN + math.random() * EXPLOSION.SMOKE_SIZE_SPREAD)
		local dur = EXPLOSION.SMOKE_DUR_MIN + math.random() * EXPLOSION.SMOKE_DUR_SPREAD
		TweenService:Create(smoke, TweenInfo.new(dur, QUAD, OUT), {
			Size = Vector3.one * targetDiam,
			Position = endPos,
			Color = EXPLOSION.SMOKE_END_COLOR,
			Transparency = 1,
		}):Play()
		Debris:AddItem(smoke, dur + EXPLOSION.SMOKE_LINGER)
	end
end

-- 4. Ground shockwave racing across the floor to blastRadius: a hot outer ring and a
-- white-gold inner one just behind it.
local function spawnExplosionShockRim(floorBase: Vector3, blastRadius: number)
	Vfx.ring({
		position = floorBase,
		from = EXPLOSION.RIM_START_RADIUS,
		to = blastRadius,
		color = EXPLOSION.RIM_COLOR,
		duration = EXPLOSION.RIM_DURATION,
		width = EXPLOSION.RIM_WIDTH,
	})
	Vfx.ring({
		position = floorBase + Vector3.new(0, 0.05, 0),
		from = EXPLOSION.INNER_RIM_START_RADIUS,
		to = blastRadius * EXPLOSION.INNER_RIM_REACH,
		color = EXPLOSION.INNER_RIM_COLOR,
		duration = EXPLOSION.INNER_RIM_DURATION,
		width = EXPLOSION.INNER_RIM_WIDTH,
		halo = false,
	})
end

-- 5. 12 incandescent flying shrapnel / spark streaks launched in 3D ballistic arcs.
local function spawnExplosionShrapnel(center: Vector3, blastRadius: number, t: number)
	for i = 1, EXPLOSION.SHRAPNEL_COUNT do
		local angle = (i / EXPLOSION.SHRAPNEL_COUNT) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local horizSpeed = (1.6 + math.random() * 1.8) * math.max(blastRadius, EXPLOSION.SHRAPNEL_MIN_REACH)
		local upSpeed = EXPLOSION.SHRAPNEL_UP_MIN + math.random() * EXPLOSION.SHRAPNEL_UP_SPREAD
		local spark = makeVfxPart(
			"ExploderShrapnel",
			if i % 2 == 0 then EXPLOSION.SHRAPNEL_COLOR_HOT else EXPLOSION.SHRAPNEL_COLOR,
			Enum.Material.Neon,
			nil,
			0.05
		)
		local baseSz = EXPLOSION.SHRAPNEL_SIZE
		spark.Size = baseSz
		spark.Position = center
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(math.cos(angle) * horizSpeed, upSpeed, math.sin(angle) * horizSpeed),
			gravity = EXPLOSION.SHRAPNEL_GRAVITY,
			startedAt = t,
			duration = EXPLOSION.SHRAPNEL_LIFE_MIN + math.random() * EXPLOSION.SHRAPNEL_LIFE_SPREAD,
			baseSize = baseSz,
			stretch = true,
		})
	end
end

-- 6. One-shot rising glowing ember & ash burst.
local function spawnExplosionEmbers(center: Vector3, hotColor: Color3)
	local emitterHost = makeVfxPart("ExploderEmberHost", hotColor, Enum.Material.SmoothPlastic, nil, 1, false)
	emitterHost.Size = EXPLOSION.EMBER_HOST_SIZE
	emitterHost.Position = center
	local embers = Instance.new("ParticleEmitter")
	embers.Color = EXPLOSION.EMBER_COLOR
	embers.Size = EXPLOSION.EMBER_SIZE
	embers.Transparency = EXPLOSION.EMBER_TRANSPARENCY
	embers.Lifetime = EXPLOSION.EMBER_LIFETIME
	embers.Speed = EXPLOSION.EMBER_SPEED
	embers.SpreadAngle = EXPLOSION.EMBER_SPREAD
	embers.Acceleration = EXPLOSION.EMBER_ACCELERATION
	embers.LightEmission = EXPLOSION.EMBER_LIGHT_EMISSION
	embers.Enabled = false
	embers.Parent = emitterHost
	embers:Emit(EXPLOSION.EMBER_BURST)
	Debris:AddItem(emitterHost, EXPLOSION.EMBER_LIFETIME_HOST)
end

-- Multi-layered cinematic explosion for Detonante (`exploder`): blinding core flash + dynamic
-- light + fireball puffs + billowing dark smoke clouds + hollow ground shockwave rim + flying
-- incandescent shrapnel arcs + rising ember ash burst.
function EnemyVfx.spawnExplosion(origin: Vector3, blastRadius: number, accentColor: Color3?)
	local center = Vector3.new(origin.X, math.max(origin.Y, EXPLOSION.CENTER_MIN_Y), origin.Z)
	local floorBase = Vector3.new(origin.X, EXPLOSION.FLOOR_Y, origin.Z)
	local hotColor = accentColor or EXPLOSION.HOT_COLOR
	local t = os.clock()

	spawnExplosionCore(center, blastRadius)
	spawnExplosionFireballs(center, blastRadius, hotColor)
	spawnExplosionSmoke(floorBase, blastRadius)
	spawnExplosionShockRim(floorBase, blastRadius)
	spawnExplosionShrapnel(center, blastRadius, t)
	spawnExplosionEmbers(center, hotColor)
end

-- Bright cyan-white spark streaks radiating from the cut.
local function spawnPhantomSlashSparks(center: Vector3, baseAngle: number)
	local P = PHANTOM_SLASH
	local t = os.clock()
	for i = 1, P.SPARK_COUNT do
		local a = baseAngle + ((i - 3.5) / 3.5) * (P.ARC * P.SPARK_ARC_SHARE)
		local spd = P.SPARK_SPEED_MIN + math.random() * P.SPARK_SPEED_SPREAD
		local spark = makeVfxPart(
			"PhantomSlashSpark",
			if i % 2 == 0 then P.SPARK_COLOR_HOT else P.SPARK_COLOR,
			Enum.Material.Neon,
			nil,
			0.08
		)
		local baseSz = P.SPARK_SIZE
		spark.Size = baseSz
		spark.Position = center + Vector3.new(math.cos(a) * P.SPARK_RADIUS, 0.2, math.sin(a) * P.SPARK_RADIUS)
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(
				math.cos(a) * spd,
				P.SPARK_UP_MIN + math.random() * P.SPARK_UP_SPREAD,
				math.sin(a) * spd
			),
			gravity = P.SPARK_GRAVITY,
			startedAt = t,
			duration = P.SPARK_LIFE_MIN + math.random() * P.SPARK_LIFE_SPREAD,
			baseSize = baseSz,
			stretch = true,
		})
	end
end

-- Dramatic curved cyan-white crescent slash arc spawned when Paso Fantasma executes its
-- hyper-speed ambush finisher cut.
function EnemyVfx.spawnPhantomSlash(origin: Vector3, facing: Vector3)
	local P = PHANTOM_SLASH
	local dir = Vector3.new(facing.X, 0, facing.Z)
	if dir.Magnitude < 1e-3 then
		dir = Vector3.new(0, 0, -1)
	else
		dir = dir.Unit
	end
	local baseAngle = math.atan2(dir.Z, dir.X)
	local center = Vector3.new(origin.X, math.max(origin.Y, P.CENTER_MIN_Y), origin.Z)
	local segCount = P.SEGS
	local totalArc = P.ARC
	local startRadius = P.START_RADIUS
	local endRadius = P.END_RADIUS

	for i = 1, segCount do
		local frac0 = (i - 1) / segCount
		local frac1 = i / segCount
		local midFrac = (frac0 + frac1) * 0.5
		local a0 = baseAngle - totalArc * 0.5 + frac0 * totalArc
		local a1 = baseAngle - totalArc * 0.5 + frac1 * totalArc

		local taper = math.sin(midFrac * math.pi)
		local yTilt = (midFrac - 0.5) * P.TILT
		local p0 = center + Vector3.new(math.cos(a0) * startRadius, yTilt, math.sin(a0) * startRadius)
		local p1 = center + Vector3.new(math.cos(a1) * startRadius, yTilt, math.sin(a1) * startRadius)
		local midStart = (p0 + p1) * 0.5
		local chordStart = (p1 - p0).Magnitude

		local endTilt = yTilt * P.END_TILT_SCALE
		local e0 = center + Vector3.new(math.cos(a0) * endRadius, endTilt, math.sin(a0) * endRadius)
		local e1 = center + Vector3.new(math.cos(a1) * endRadius, endTilt, math.sin(a1) * endRadius)
		local midEnd = (e0 + e1) * 0.5
		local chordEnd = (e1 - e0).Magnitude

		local color = if midFrac > P.CORE_FROM and midFrac < P.CORE_TO then P.CORE_COLOR else P.EDGE_COLOR
		local seg = makeVfxPart("PhantomSlashArc", color, Enum.Material.Neon, nil, 0.05)
		seg.Size = Vector3.new(
			P.START_WIDTH * math.max(taper, 0.25),
			P.START_HEIGHT,
			math.max(chordStart * P.CHORD_OVERLAP, P.MIN_LENGTH)
		)
		seg.CFrame = CFrame.lookAt(midStart, p1) * P.ROLL
		TweenService:Create(seg, P.TWEEN, {
			Size = Vector3.new(
				P.END_WIDTH * math.max(taper, 0.2),
				P.END_HEIGHT,
				math.max(chordEnd * P.CHORD_OVERLAP, P.MIN_LENGTH)
			),
			CFrame = CFrame.lookAt(midEnd, e1) * P.ROLL,
			Color = P.END_COLOR,
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, P.LIFETIME)
	end

	spawnPhantomSlashSparks(center, baseAngle)
end

-- Spawns a Paso Fantasma (Phantom Step) neon afterimage silhouette of the enemy's current pose in
-- `_EnemyCorpses` so target-locking never selects afterimages.
function EnemyVfx.spawnPhantomStepGhost(model: Model, tint: Color3)
	local ghost = Instance.new("Model")
	ghost.Name = "PhantomStepGhost"
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Transparency < STEP_GHOST.SKIP_TRANSPARENCY then
			local copy: BasePart
			if desc:IsA("MeshPart") then
				local clonedMesh = desc:Clone()
				for _, ch in ipairs(clonedMesh:GetChildren()) do
					if not ch:IsA("Bone") then
						ch:Destroy()
					end
				end
				clonedMesh.TextureID = ""
				copy = clonedMesh
			else
				local p = Instance.new("Part")
				if desc:IsA("Part") then
					p.Shape = desc.Shape
				end
				p.Size = desc.Size
				copy = p
			end
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = false
			copy.Material = Enum.Material.Neon
			copy.Color = tint
			copy.Transparency = STEP_GHOST.ALPHA
			copy.CFrame = desc.CFrame
			copy.Parent = ghost
			TweenService:Create(copy, STEP_GHOST.TWEEN, { Transparency = 1 }):Play()
		end
	end
	ghost.Parent = getCorpseFolder()
	Debris:AddItem(ghost, STEP_GHOST.LIFETIME)
end

-- Tumbling rounded stone/ember floor debris thrown out by a slam: each chunk rises to a peak,
-- then a second tween drops it to the floor as it fades.
local function spawnSlamDebris(origin: Vector3, radius: number)
	local S = SLAM
	local chunkCount = S.CHUNK_COUNT
	for i = 1, chunkCount do
		local angle = (i / chunkCount) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dirX, dirZ = math.cos(angle), math.sin(angle)
		local rStart = S.CHUNK_START_MIN + math.random() * S.CHUNK_START_SPREAD
		local rEnd = radius * (S.CHUNK_REACH_MIN + math.random() * S.CHUNK_REACH_SPREAD)
		local peakY = S.CHUNK_PEAK_MIN + math.random() * S.CHUNK_PEAK_SPREAD
		local isEmber = i % 3 == 0
		local chunk = makeVfxPart(
			"MaceSlamDebris",
			if isEmber then S.CHUNK_EMBER_COLOR else S.CHUNK_STONE_COLOR,
			if isEmber then Enum.Material.Neon else Enum.Material.Concrete,
			nil,
			0,
			true
		)
		local s = S.CHUNK_SIZE_MIN + math.random() * S.CHUNK_SIZE_SPREAD
		chunk.Size = Vector3.new(s, s * 0.78, s * 1.05)
		local peakR = rEnd * S.CHUNK_PEAK_SHARE
		local startPos = Vector3.new(origin.X + dirX * rStart, S.CHUNK_START_Y, origin.Z + dirZ * rStart)
		local peakPos = Vector3.new(origin.X + dirX * peakR, peakY, origin.Z + dirZ * peakR)
		local endPos = Vector3.new(origin.X + dirX * rEnd, S.CHUNK_END_Y, origin.Z + dirZ * rEnd)
		chunk.CFrame = CFrame.new(startPos) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)

		local spinCf = CFrame.Angles(math.random() * 4, math.random() * 4, math.random() * 4)
		TweenService:Create(chunk, S.CHUNK_RISE_TWEEN, { CFrame = CFrame.new(peakPos) * spinCf }):Play()
		task.delay(S.CHUNK_RISE_SECONDS, function()
			if chunk.Parent then
				TweenService
					:Create(
						chunk,
						S.CHUNK_FALL_TWEEN,
						{ CFrame = CFrame.new(endPos) * spinCf * spinCf, Transparency = 1 }
					)
					:Play()
			end
		end)
		Debris:AddItem(chunk, S.CHUNK_LIFETIME)
	end
end

-- Renders the heavy Mace seismic ground-slam shockwave: hollow smooth 3D shock rings +
-- translucent ForceField impact dome + tumbling rounded stone/ember floor debris.
function EnemyVfx.spawnSlamShockwave(origin: Vector3, radius: number)
	local S = SLAM
	local floorPos = Vector3.new(origin.X, S.FLOOR_Y, origin.Z)

	spawnSmoothShockRing({
		origin = floorPos,
		startRadius = S.OUTER_START_RADIUS,
		endRadius = radius,
		duration = S.OUTER_DURATION,
		color = S.OUTER_COLOR,
		thickness = S.OUTER_THICKNESS,
		segCount = S.OUTER_SEGS,
	})
	spawnSmoothShockRing({
		origin = floorPos + S.INNER_LIFT,
		startRadius = S.INNER_START_RADIUS,
		endRadius = radius * S.INNER_REACH,
		duration = S.INNER_DURATION,
		color = S.INNER_COLOR,
		thickness = S.INNER_THICKNESS,
		segCount = S.INNER_SEGS,
	})

	-- The floor lit by the impact, and grit kicked up off it.
	Vfx.flash({
		position = floorPos + Vector3.new(0, 1.5, 0),
		color = Color3.fromRGB(255, 150, 60),
		range = radius * 2,
		brightness = 4,
		duration = 0.35,
	})
	Vfx.burst({
		position = floorPos + Vector3.new(0, 0.4, 0),
		color = Color3.fromRGB(170, 160, 150),
		fadeTo = Color3.fromRGB(70, 66, 64),
		count = 14,
		texture = "smoke",
		speed = NumberRange.new(radius * 1.2, radius * 2),
		lifetime = NumberRange.new(0.45, 0.8),
		size = 2.2,
		spread = 85,
		drag = 5,
		emission = 0,
	})

	local dome = makeVfxPart("MaceSlamDome", S.DOME_COLOR, Enum.Material.ForceField, Enum.PartType.Ball, S.DOME_ALPHA)
	dome.Size = Vector3.one * S.DOME_SIZE
	dome.Position = floorPos + S.DOME_LIFT
	TweenService:Create(dome, S.DOME_TWEEN, { Size = Vector3.one * (radius * S.DOME_GROWTH), Transparency = 1 }):Play()
	Debris:AddItem(dome, S.DOME_LIFETIME)

	spawnSlamDebris(origin, radius)
end

-- Twin hollow smooth plasma shock-rings expanding perpendicular to the rail-beam muzzle.
local function spawnBeamMuzzleRings(origin: Vector3, unit: Vector3)
	local B = BEAM_BLAST
	local basis = CFrame.lookAt(origin, origin + unit)
	for i = 1, B.RING_COUNT do
		local ringStart = origin + unit * (B.RING_OFFSET + i * B.RING_SPACING)
		local ringEnd = ringStart + unit * (B.RING_TRAVEL + i * B.RING_TRAVEL_STEP)
		local segCount = B.RING_SEGS
		local r0 = B.RING_START_RADIUS
		local r1 = B.RING_END_RADIUS + i * B.RING_END_RADIUS_STEP
		local col = if i == 1 then B.RING_COLOR_FIRST else B.RING_COLOR
		for k = 1, segCount do
			local a = (k / segCount) * math.pi * 2
			local radVec = basis.RightVector * math.cos(a) + basis.UpVector * math.sin(a)
			local tanVec = -basis.RightVector * math.sin(a) + basis.UpVector * math.cos(a)
			local p0 = ringStart + radVec * r0
			local p1 = ringEnd + radVec * r1
			local seg = makeVfxPart("RailBeamRing", col, Enum.Material.Neon, nil, B.RING_ALPHA)
			seg.Size = Vector3.new(B.RING_THICKNESS, B.RING_THICKNESS, (2 * math.pi * r0) / segCount * B.RING_OVERLAP)
			seg.CFrame = CFrame.lookAt(p0, p0 + tanVec)
			TweenService:Create(seg, B.RING_TWEEN, {
				Size = Vector3.new(
					B.RING_END_THICKNESS,
					B.RING_END_THICKNESS,
					(2 * math.pi * r1) / segCount * B.RING_OVERLAP
				),
				CFrame = CFrame.lookAt(p1, p1 + tanVec),
				Transparency = 1,
			}):Play()
			Debris:AddItem(seg, B.RING_LIFETIME)
		end
	end
end

-- Renders the devastating rail-beam discharge using smooth cylindrical plasma beams + hollow
-- smooth barrel shock rings + soft ForceField outer halo.
function EnemyVfx.spawnBeamBlast(origin: Vector3, direction: Vector3, length: number)
	local B = BEAM_BLAST
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 or length <= 0 then
		return
	end
	local unit = flat.Unit
	local mid = origin + unit * (length * 0.5)
	-- Muzzle discharge: the barrel throws sparks forward and lights the Cazador and the floor.
	Vfx.flash({ position = origin, color = Color3.fromRGB(110, 230, 255), range = 22, brightness = 5, duration = 0.4 })
	Vfx.burst({
		position = origin,
		color = Color3.fromRGB(235, 252, 255),
		fadeTo = Color3.fromRGB(55, 200, 255),
		count = 20,
		speed = NumberRange.new(14, 28),
		lifetime = NumberRange.new(0.2, 0.4),
		size = 0.5,
		spread = 30,
		drag = 4,
		direction = unit,
	})
	local cylOrient = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT

	local core = makeVfxPart("RailBeamCore", B.CORE_COLOR, Enum.Material.Neon, Enum.PartType.Cylinder, 0)
	core.Size = Vector3.new(length, B.CORE_SIZE, B.CORE_SIZE)
	core.CFrame = cylOrient
	TweenService
		:Create(core, B.CORE_TWEEN, { Size = Vector3.new(length, B.CORE_END_SIZE, B.CORE_END_SIZE), Transparency = 1 })
		:Play()
	Debris:AddItem(core, B.CORE_LIFETIME)

	local outer =
		makeVfxPart("RailBeamHalo", B.HALO_COLOR, Enum.Material.ForceField, Enum.PartType.Cylinder, B.HALO_ALPHA)
	outer.Size = Vector3.new(length, B.HALO_SIZE, B.HALO_SIZE)
	outer.CFrame = cylOrient
	TweenService
		:Create(outer, B.HALO_TWEEN, { Size = Vector3.new(length, B.HALO_END_SIZE, B.HALO_END_SIZE), Transparency = 1 })
		:Play()
	Debris:AddItem(outer, B.HALO_LIFETIME)

	spawnBeamMuzzleRings(origin, unit)

	local flash = makeVfxPart("RailBeamMuzzle", B.MUZZLE_COLOR, Enum.Material.Neon, Enum.PartType.Ball, B.MUZZLE_ALPHA)
	flash.Size = Vector3.one * B.MUZZLE_SIZE
	flash.Position = origin + unit * B.MUZZLE_OFFSET
	TweenService:Create(flash, B.MUZZLE_TWEEN, { Size = Vector3.one * B.MUZZLE_END_SIZE, Transparency = 1 }):Play()
	Debris:AddItem(flash, B.MUZZLE_LIFETIME)
end

-- A boss's frontal cone smash lands as a slam shockwave pushed forward into the cone.
function EnemyVfx.spawnConeSmash(origin: Vector3, facing: Vector3, range: number)
	local flat = Vector3.new(facing.X, 0, facing.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local impact = Vector3.new(origin.X, CONE_SMASH.Y, origin.Z) + dir * (range * CONE_SMASH.REACH)
	EnemyVfx.spawnSlamShockwave(impact, range * CONE_SMASH.RADIUS)
end

function EnemyVfx.spawnBossShockRing(origin: Vector3, radius: number, duration: number, color: Color3?)
	spawnSmoothShockRing({
		origin = origin,
		startRadius = BOSS_SHOCK_RING.START_RADIUS,
		endRadius = radius,
		duration = duration,
		color = color or BOSS_SHOCK_RING.COLOR,
		thickness = BOSS_SHOCK_RING.THICKNESS,
		segCount = BOSS_SHOCK_RING.SEGS,
	})
end

-- Advance ballistic explosion shrapnel & toxic acid droplets with real gravity.
function EnemyVfx.stepBallistics(dt: number, clock: number)
	for i = #ballistics, 1, -1 do
		local c = ballistics[i]
		local u = (clock - c.startedAt) / math.max(c.duration, BALLISTIC_MIN_DURATION)
		if u >= 1 or not c.part.Parent then
			if c.part.Parent then
				c.part:Destroy()
			end
			table.remove(ballistics, i)
		else
			local vel = c.velocity + Vector3.new(0, -c.gravity * dt, 0)
			local nextPos = c.part.Position + vel * dt
			if nextPos.Y < BALLISTIC_FLOOR_Y then
				nextPos = Vector3.new(nextPos.X, BALLISTIC_FLOOR_Y, nextPos.Z)
				vel = Vector3.new(
					vel.X * BALLISTIC_BOUNCE_XZ,
					math.abs(vel.Y) * BALLISTIC_BOUNCE_Y,
					vel.Z * BALLISTIC_BOUNCE_XZ
				)
			end
			c.velocity = vel
			if c.stretch and vel.Magnitude > BALLISTIC_STRETCH_MIN_SPEED then
				c.part.CFrame = CFrame.lookAt(nextPos, nextPos + vel)
				c.part.Size = Vector3.new(
					c.baseSize.X * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Y * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Z * (1 - u * BALLISTIC_STRETCH_SHRINK_Z)
				)
			else
				c.part.Position = nextPos
				c.part.Size = c.baseSize * (1 - u * BALLISTIC_SHRINK)
			end
			c.part.Transparency = BALLISTIC_ALPHA + 0.92 * (u * u)
		end
	end
end

return EnemyVfx
