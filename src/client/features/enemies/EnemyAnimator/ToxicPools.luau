--!strict
--[[
	The bubbling acid pools layered over every hazard zone the server places (Artillero mortar
	puddles, Gon's toxic floor): a vapour emitter, counter-rotating surface swirls, an undulating
	rim and rising bubbles. The server part is only the hitbox; everything a player sees of the
	pool is built and animated here.

	Pools are keyed by their server part, built on attach and torn down when that part leaves
	`World.Enemies` or loses its parent. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local Types = require(script.Parent.Types)

type ToxicBubble = Types.ToxicBubble
type ToxicPoolRig = Types.ToxicPoolRig

local ToxicPools = {}

-- Pool surface.
local POOL_SURFACE_Y = 0.25

-- Rising acid vapour.
local VAPOR_ANCHOR_COLOR = Color3.fromRGB(115, 255, 65)
local VAPOR_ANCHOR_SPREAD = 1.45 -- anchor footprint, as a multiple of the pool radius
local VAPOR_ANCHOR_HEIGHT = 0.2
local VAPOR_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 255, 70)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(82, 225, 45)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 90, 22)),
})
local VAPOR_SIZE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.65),
	NumberSequenceKeypoint.new(0.45, 1.55),
	NumberSequenceKeypoint.new(1, 2.2),
})
local VAPOR_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.82),
	NumberSequenceKeypoint.new(0.35, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})
local VAPOR_LIFETIME = NumberRange.new(0.9, 1.5)
local VAPOR_RATE = 16
local VAPOR_SPEED = NumberRange.new(2.2, 4.8)
local VAPOR_SPREAD_ANGLE = Vector2.new(22, 22)
local VAPOR_ROT_SPEED = NumberRange.new(-45, 45)
local VAPOR_LIGHT_EMISSION = 0.55
-- Vapour stops once the pool is this far through its server-driven fade-out.
local VAPOR_FADE_CUTOFF = 0.75

-- Surface swirls: counter-rotating currents on three concentric rings.
local SWIRL_COUNT = 6
local SWIRL_COLOR_LIGHT = Color3.fromRGB(150, 255, 62)
local SWIRL_COLOR_DARK = Color3.fromRGB(72, 210, 38)
local SWIRL_SPAWN_LENGTH = 0.65 -- of the radius; overwritten on the first animated frame
local SWIRL_Y = 0.24
local SWIRL_SPIN_BASE = 1.3
local SWIRL_SPIN_STEP = 0.35
local SWIRL_PHASE_STEP = 1.05
local SWIRL_RING_INNER = 0.28 -- of the radius
local SWIRL_RING_STEP = 0.24
local SWIRL_LENGTH_BASE = 0.52 -- of the radius
local SWIRL_LENGTH_WAVE = 0.16
local SWIRL_WIDTH_BASE = 0.85
local SWIRL_WIDTH_WAVE = 0.25
local SWIRL_HEIGHT = 0.14

-- Breathing outer rim (one smooth Beam circle).
local RIM_COLOR = Color3.fromRGB(130, 255, 55)
local RIM_Y = 0.22
local RIM_INIT_WIDTH = 0.7
local RIM_BREATHE_FREQ = 3.1
local RIM_RADIUS_BASE = 0.97 -- of the radius
local RIM_RADIUS_AMP = 0.025
local RIM_WIDTH_BASE = 0.6
local RIM_WIDTH_AMP = 0.12
local RIM_ALPHA_BASE = 0.3
local RIM_ALPHA_FADE = 0.7

-- Rising and popping bubbles.
local BUBBLE_COUNT = 9
local BUBBLE_COLOR_PALE = Color3.fromRGB(210, 255, 115)
local BUBBLE_COLOR = Color3.fromRGB(135, 255, 58)
local BUBBLE_DIST_MIN = 0.14 -- of the radius
local BUBBLE_DIST_SPREAD = 0.72
local BUBBLE_SPEED_MIN = 0.85 -- rise cycles per second
local BUBBLE_SPEED_SPREAD = 0.75
local BUBBLE_SIZE_MIN = 0.75
local BUBBLE_SIZE_SPREAD = 0.85
local BUBBLE_RISE_MIN = 1.1
local BUBBLE_RISE_SPREAD = 1.4
local BUBBLE_POP_AT = 0.82 -- share of the cycle spent rising before the pop
local BUBBLE_POP_SPAN = 0.18 -- the rest of the cycle: 1 - BUBBLE_POP_AT
local BUBBLE_POP_SWELL = 0.45
local BUBBLE_MIN_DIAMETER = 0.15
local BUBBLE_DRIFT_SPEED = 0.35
local BUBBLE_WOBBLE_FREQ = 5
local BUBBLE_WOBBLE_AMP = 0.25
local BUBBLE_ALPHA = 0.22

local makeVfxPart: Types.MakeVfxPart = nil :: any
local toxicPools: { [BasePart]: ToxicPoolRig } = nil :: any

function ToxicPools.init(context: Types.Context)
	makeVfxPart = context.makeVfxPart
	toxicPools = context.toxicPools
end

function ToxicPools.detach(source: BasePart)
	local pool = toxicPools[source]
	if not pool then
		return
	end
	toxicPools[source] = nil
	Vfx.destroyPartList(pool.swirls)
	pool.rim:destroy()
	for _, b in ipairs(pool.bubbles) do
		if b.part.Parent then
			b.part:Destroy()
		end
	end
	if pool.anchor.Parent then
		pool.anchor:Destroy()
	end
end

local function makeVaporEmitter(source: BasePart, anchor: Part): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = VAPOR_COLOR
	emitter.Size = VAPOR_SIZE
	emitter.Transparency = VAPOR_TRANSPARENCY
	emitter.Lifetime = VAPOR_LIFETIME
	emitter.Rate = VAPOR_RATE
	emitter.Speed = VAPOR_SPEED
	emitter.SpreadAngle = VAPOR_SPREAD_ANGLE
	emitter.RotSpeed = VAPOR_ROT_SPEED
	emitter.LightEmission = VAPOR_LIGHT_EMISSION
	emitter.Enabled = source:GetAttribute(Attr.Hazard.HazardActive) == true
	emitter.Parent = anchor
	return emitter
end

function ToxicPools.attach(source: BasePart)
	if toxicPools[source] then
		return
	end
	local radAttr = source:GetAttribute(Attr.Hazard.HazardRadius)
	local radius = if type(radAttr) == "number" and radAttr > 0 then radAttr else (source.Size.X * 0.5)
	local center = Vector3.new(source.Position.X, POOL_SURFACE_Y, source.Position.Z)

	local anchor = makeVfxPart("ToxicPoolVaporAnchor", VAPOR_ANCHOR_COLOR, Enum.Material.SmoothPlastic, nil, 1, false)
	anchor.Size = Vector3.new(radius * VAPOR_ANCHOR_SPREAD, VAPOR_ANCHOR_HEIGHT, radius * VAPOR_ANCHOR_SPREAD)
	anchor.CFrame = CFrame.new(center)
	local emitter = makeVaporEmitter(source, anchor)

	-- Organic swirling acid currents rotating across the sludge surface.
	local swirls: { Part } = {}
	for i = 1, SWIRL_COUNT do
		local c = if i % 2 == 0 then SWIRL_COLOR_LIGHT else SWIRL_COLOR_DARK
		local p = makeVfxPart(`ToxicSwirl_{i}`, c, Enum.Material.Neon, nil, 1)
		p.Size = Vector3.new(radius * SWIRL_SPAWN_LENGTH, 0.12, 0.6)
		table.insert(swirls, p)
	end

	-- The puddle's edge: one smooth ring (it was 10 segments chasing round, which read as a
	-- jagged decagon from the isometric camera).
	local rim = Vfx.circle(RIM_COLOR, true)
	rim:set(center, radius, RIM_INIT_WIDTH, 1)

	-- Rising & popping translucent toxic acid bubbles across the puddle.
	local bubbles: { ToxicBubble } = {}
	for i = 1, BUBBLE_COUNT do
		local c = if i % 3 == 0 then BUBBLE_COLOR_PALE else BUBBLE_COLOR
		local bPart = makeVfxPart(`ToxicBubble_{i}`, c, Enum.Material.Neon, Enum.PartType.Ball, 1)
		table.insert(bubbles, {
			part = bPart,
			angle = (i / BUBBLE_COUNT) * math.pi * 2 + math.random() * 0.5,
			distFrac = BUBBLE_DIST_MIN + math.random() * BUBBLE_DIST_SPREAD,
			speed = BUBBLE_SPEED_MIN + math.random() * BUBBLE_SPEED_SPREAD,
			phase = math.random(),
			maxSize = BUBBLE_SIZE_MIN + math.random() * BUBBLE_SIZE_SPREAD,
			maxRise = BUBBLE_RISE_MIN + math.random() * BUBBLE_RISE_SPREAD,
		})
	end

	toxicPools[source] = {
		source = source,
		radius = radius,
		anchor = anchor,
		swirls = swirls,
		rim = rim,
		bubbles = bubbles,
		emitter = emitter,
	}
end

local function hidePool(pool: ToxicPoolRig, center: Vector3, radius: number)
	for _, p in ipairs(pool.swirls) do
		p.Transparency = 1
	end
	pool.rim:set(Vector3.new(center.X, RIM_Y, center.Z), radius, RIM_INIT_WIDTH, 1)
	for _, b in ipairs(pool.bubbles) do
		b.part.Transparency = 1
	end
end

-- Counter-rotating organic toxic currents churning across the acid puddle.
local function animateSwirls(pool: ToxicPoolRig, center: Vector3, radius: number, fade: number, clock: number)
	for i, p in ipairs(pool.swirls) do
		if p.Parent then
			local dirSign = if i % 2 == 0 then 1 else -1
			local a = clock * (SWIRL_SPIN_BASE + (i % 3) * SWIRL_SPIN_STEP) * dirSign + i * SWIRL_PHASE_STEP
			local ringR = radius * (SWIRL_RING_INNER + ((i - 1) % 3) * SWIRL_RING_STEP)
			local pt = Vector3.new(center.X + math.cos(a) * ringR, SWIRL_Y, center.Z + math.sin(a) * ringR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local waveLen = radius * (SWIRL_LENGTH_BASE + SWIRL_LENGTH_WAVE * math.sin(clock * 4.5 + i))
			p.Size = Vector3.new(SWIRL_WIDTH_BASE + SWIRL_WIDTH_WAVE * math.sin(clock * 6 + i), SWIRL_HEIGHT, waveLen)
			p.CFrame = CFrame.lookAt(pt, pt + tangent)
			p.Transparency = 0.42 + 0.58 * fade
		end
	end
end

-- The edge breathes: a slow pulse in radius and width as the acid churns.
local function animateRim(pool: ToxicPoolRig, center: Vector3, radius: number, fade: number, clock: number)
	local breathe = math.sin(clock * RIM_BREATHE_FREQ)
	pool.rim:set(
		Vector3.new(center.X, RIM_Y, center.Z),
		radius * (RIM_RADIUS_BASE + RIM_RADIUS_AMP * breathe),
		RIM_WIDTH_BASE + RIM_WIDTH_AMP * breathe,
		RIM_ALPHA_BASE + RIM_ALPHA_FADE * fade
	)
end

-- Rising, swelling, and popping acid bubbles across the puddle.
local function animateBubbles(pool: ToxicPoolRig, center: Vector3, radius: number, fade: number, clock: number)
	for _, b in ipairs(pool.bubbles) do
		if b.part.Parent then
			local u = (clock * b.speed + b.phase) % 1
			local popAlpha = if u > BUBBLE_POP_AT then (u - BUBBLE_POP_AT) / BUBBLE_POP_SPAN else 0
			local grow = math.sin(math.min(u / BUBBLE_POP_AT, 1) * math.pi * 0.5)
			local diam =
				math.max(b.maxSize * (0.25 + 0.75 * grow) * (1 + popAlpha * BUBBLE_POP_SWELL), BUBBLE_MIN_DIAMETER)
			local r = radius * b.distFrac
			local drift = clock * BUBBLE_DRIFT_SPEED + b.angle
			local wobblePhase = clock * BUBBLE_WOBBLE_FREQ + b.phase * 12
			local bx = center.X + math.cos(drift) * r + math.sin(wobblePhase) * BUBBLE_WOBBLE_AMP
			local bz = center.Z + math.sin(drift) * r + math.cos(wobblePhase) * BUBBLE_WOBBLE_AMP
			local by = POOL_SURFACE_Y + u * b.maxRise
			b.part.Size = Vector3.one * diam
			b.part.Position = Vector3.new(bx, by, bz)
			b.part.Transparency = math.clamp(BUBBLE_ALPHA + popAlpha * 0.78 + fade * 0.78, 0, 1)
		end
	end
end

-- Animate active Artillero / Gon bubbling swirling toxic pools on the floor.
function ToxicPools.step(clock: number)
	for source, pool in pairs(toxicPools) do
		if not source.Parent then
			ToxicPools.detach(source)
			continue
		end
		local active = source:GetAttribute(Attr.Hazard.HazardActive) == true
		local fadeAttr = source:GetAttribute(Attr.Hazard.HazardFade)
		local fade = if type(fadeAttr) == "number" then math.clamp(fadeAttr, 0, 1) else 0
		pool.emitter.Enabled = active and fade < VAPOR_FADE_CUTOFF

		local center = source.Position
		local radius = pool.radius
		if not active then
			hidePool(pool, center, radius)
			continue
		end
		animateSwirls(pool, center, radius, fade, clock)
		animateRim(pool, center, radius, fade, clock)
		animateBubbles(pool, center, radius, fade, clock)
	end
end

return ToxicPools
