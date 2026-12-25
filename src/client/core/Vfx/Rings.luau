--!strict
--[[
	Smooth Beam floor rings (`ring`, `circle`), one-shot particle bursts (`burst`), and pooled
	point light flashes (`flash`). Driven by `Vfx/init`'s single lazy Heartbeat.
	See docs/combat.md, "Effect primitives".
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local VfxBudget = require(script.Parent.Parent.VfxBudget)
local Types = require(script.Parent.Types)

local Rings = {}

-- Built-in client textures: they ship with every Roblox client, so nothing to upload per universe.
local TEXTURES = {
	spark = "rbxasset://textures/particles/sparkles_main.dds",
	glow = "rbxasset://textures/particles/fire_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
}

-- Bezier handle length that makes four cubic segments a circle to within 0.03%.
local QUARTER_HANDLE = 0.5523
local RING_QUARTERS = 4
local BEAM_SEGMENTS = 20
local CORE_EMISSION = 0.75
local HALO_EMISSION = 1
local HALO_WIDTH_MULT = 3.2
local HALO_OPACITY_SCALE = 0.28
local DEFAULT_RING_WIDTH = 0.5
local DEFAULT_RING_OPACITY = 0.95
local RING_WIDTH_TAPER = 0.65
local RING_HOLD_FRAC = 0.3
local RING_FADE_POWER = 1.4
local MIN_DURATION = 1e-3
local MIN_CIRCLE_RADIUS = 0.1

local DEFAULT_BURST_SIZE = 0.6
local DEFAULT_BURST_LIFETIME = NumberRange.new(0.25, 0.5)
local DEFAULT_BURST_SPEED = NumberRange.new(10, 22)
local DEFAULT_BURST_SPREAD = 180
local DEFAULT_BURST_DRAG = 3
local DEFAULT_BURST_EMISSION = 1
local BURST_ROTATION = NumberRange.new(0, 360)
local BURST_ROT_SPEED = NumberRange.new(-120, 120)
local BURST_DEBRIS_GRACE = 0.1

local DEFAULT_FLASH_BRIGHTNESS = 3
local DEFAULT_FLASH_DURATION = 0.25
local DEFAULT_FLASH_RANGE = 16

type LiveRing = {
	spec: Types.RingSpec,
	startedAt: number,
	attachments: { Attachment },
	core: { Beam },
	halo: { Beam },
}

type LiveFlash = {
	host: Attachment,
	light: PointLight,
	startedAt: number,
	duration: number,
	peak: number,
}

local live: { LiveRing } = {}
local flashes: { LiveFlash } = {}
local ensureHeartbeat: () -> () = nil :: any
local cubicOut = Types.ease.cubicOut

function Rings.init(ctx: Types.Context)
	ensureHeartbeat = ctx.ensureHeartbeat
end

local function newBeam(a0: Attachment, a1: Attachment, color: Color3, emission: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = false
	beam.Segments = BEAM_SEGMENTS
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = emission
	beam.LightInfluence = 0
	beam.Parent = workspace.Terrain
	return beam
end

local function buildRingBeams(color: Color3, withHalo: boolean): ({ Attachment }, { Beam }, { Beam })
	local attachments: { Attachment } = {}
	local core: { Beam } = {}
	local halo: { Beam } = {}
	for i = 1, RING_QUARTERS do
		local att = Instance.new("Attachment")
		att.Parent = workspace.Terrain
		attachments[i] = att
	end
	for i = 1, RING_QUARTERS do
		local a0, a1 = attachments[i], attachments[i % RING_QUARTERS + 1]
		table.insert(core, newBeam(a0, a1, color, CORE_EMISSION))
		if withHalo then
			table.insert(halo, newBeam(a0, a1, color, HALO_EMISSION))
		end
	end
	return attachments, core, halo
end

local function placeRing(ring: LiveRing, radius: number, width: number, transparency: number, yOffset: number)
	local center = ring.spec.position + Vector3.new(0, yOffset, 0)
	for i, att in ipairs(ring.attachments) do
		local angle = (i - 1) * math.pi / 2
		local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		att.WorldPosition = center + radial * radius
		-- The primary axis carries the curve handle; the secondary lays the ribbon flat.
		att.WorldAxis = tangent
		att.WorldSecondaryAxis = radial
	end
	local handle = QUARTER_HANDLE * radius
	local coreT = NumberSequence.new(transparency)
	for _, beam in ipairs(ring.core) do
		beam.CurveSize0 = handle
		beam.CurveSize1 = handle
		beam.Width0 = width
		beam.Width1 = width
		beam.Transparency = coreT
	end
	local haloT = NumberSequence.new(1 - (1 - transparency) * HALO_OPACITY_SCALE)
	local haloW = width * HALO_WIDTH_MULT
	for _, beam in ipairs(ring.halo) do
		beam.CurveSize0 = handle
		beam.CurveSize1 = handle
		beam.Width0 = haloW
		beam.Width1 = haloW
		beam.Transparency = haloT
	end
end

local function destroyRing(ring: LiveRing)
	for _, beam in ipairs(ring.core) do
		beam:Destroy()
	end
	for _, beam in ipairs(ring.halo) do
		beam:Destroy()
	end
	for _, att in ipairs(ring.attachments) do
		att:Destroy()
	end
end

function Rings.step(now: number): boolean
	for i = #live, 1, -1 do
		local ring = live[i]
		local spec = ring.spec
		local u = math.clamp((now - ring.startedAt) / math.max(spec.duration, MIN_DURATION), 0, 1)
		if u >= 1 then
			destroyRing(ring)
			table.remove(live, i)
		else
			local e = cubicOut(u)
			local width = (spec.width or DEFAULT_RING_WIDTH) * (1 - RING_WIDTH_TAPER * e)
			local opacity = spec.opacity or DEFAULT_RING_OPACITY
			-- Holds bright for the first third, then fades out as it reaches full size.
			local fade = if u < RING_HOLD_FRAC
				then 0
				else ((u - RING_HOLD_FRAC) / (1 - RING_HOLD_FRAC)) ^ RING_FADE_POWER
			placeRing(
				ring,
				spec.from + (spec.to - spec.from) * e,
				width,
				1 - opacity * (1 - fade),
				(spec.rise or 0) * e
			)
		end
	end
	for i = #flashes, 1, -1 do
		local flash = flashes[i]
		local u = (now - flash.startedAt) / flash.duration
		if u >= 1 or not flash.host.Parent then
			flash.host:Destroy()
			table.remove(flashes, i)
		else
			flash.light.Brightness = flash.peak * (1 - u) ^ 2
		end
	end
	return #live > 0 or #flashes > 0
end

-- A smooth ring expanding from `from` to `to` studs on the plane at `position.Y`.
function Rings.ring(spec: Types.RingSpec)
	local attachments, core, halo = buildRingBeams(spec.color, spec.halo ~= false)
	local ring: LiveRing = {
		spec = spec,
		startedAt = os.clock(),
		attachments = attachments,
		core = core,
		halo = halo,
	}
	placeRing(ring, spec.from, spec.width or DEFAULT_RING_WIDTH, 1 - (spec.opacity or DEFAULT_RING_OPACITY), 0)
	table.insert(live, ring)
	ensureHeartbeat()
end

-- A persistent smooth ring the caller drives every frame (a pool's edge, a zone's rim).
function Rings.circle(color: Color3, halo: boolean?): Types.Circle
	local attachments, core, haloBeams = buildRingBeams(color, halo == true)
	local ring: LiveRing = {
		spec = { position = Vector3.zero, from = 1, to = 1, color = color, duration = 1 },
		startedAt = 0,
		attachments = attachments,
		core = core,
		halo = haloBeams,
	}
	local circle = {}
	function circle.set(_self: Types.Circle, position: Vector3, radius: number, width: number, transparency: number)
		ring.spec.position = position
		placeRing(ring, math.max(radius, MIN_CIRCLE_RADIUS), width, transparency, 0)
	end
	function circle.destroy(_self: Types.Circle)
		destroyRing(ring)
	end
	return circle :: any
end

-- A one-shot particle burst at `position`.
function Rings.burst(spec: Types.BurstSpec)
	local host = Instance.new("Attachment")
	local direction = spec.direction
	if direction and direction.Magnitude > MIN_DURATION then
		-- The emitter fires down the attachment's -Z ("Front") with the cone opening around it.
		host.WorldCFrame = CFrame.lookAt(spec.position, spec.position + direction)
	else
		host.WorldPosition = spec.position
	end
	host.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	if direction and direction.Magnitude > MIN_DURATION then
		emitter.EmissionDirection = Enum.NormalId.Front
	end
	emitter.Texture = TEXTURES[spec.texture or "spark"]
	emitter.Color = if spec.fadeTo then ColorSequence.new(spec.color, spec.fadeTo) else ColorSequence.new(spec.color)
	local size = spec.size or DEFAULT_BURST_SIZE
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(0.3, size * 0.85),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = spec.lifetime or DEFAULT_BURST_LIFETIME
	emitter.Speed = spec.speed or DEFAULT_BURST_SPEED
	local spread = spec.spread or DEFAULT_BURST_SPREAD
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = Vector3.new(0, -(spec.gravity or 0), 0)
	emitter.Drag = spec.drag or DEFAULT_BURST_DRAG
	emitter.LightEmission = spec.emission or DEFAULT_BURST_EMISSION
	emitter.LightInfluence = 0
	emitter.Rotation = BURST_ROTATION
	emitter.RotSpeed = BURST_ROT_SPEED
	emitter.Enabled = false
	emitter.Parent = host
	emitter:Emit(VfxBudget.count(spec.count))
	Debris:AddItem(host, emitter.Lifetime.Max + BURST_DEBRIS_GRACE)
end

-- A brief point light that lights the floor and anything standing near the effect. At
-- Config.VFX_MAX_LIVE_FLASHES it re-arms the nearest live flash instead of adding a light.
function Rings.flash(spec: Types.FlashSpec)
	if not VfxBudget.allowsLights() then
		return
	end
	local brightness = spec.brightness or DEFAULT_FLASH_BRIGHTNESS
	local duration = spec.duration or DEFAULT_FLASH_DURATION
	if #flashes >= Config.VFX_MAX_LIVE_FLASHES then
		local nearest: LiveFlash? = nil
		local best = math.huge
		for _, flash in ipairs(flashes) do
			local d = (flash.host.WorldPosition - spec.position).Magnitude
			if d < best then
				nearest, best = flash, d
			end
		end
		if nearest then
			nearest.startedAt = os.clock()
			nearest.duration = math.max(duration, nearest.duration)
			nearest.peak = math.max(brightness, nearest.peak)
		end
		return
	end
	local host = Instance.new("Attachment")
	host.WorldPosition = spec.position
	host.Parent = workspace.Terrain
	local light = Instance.new("PointLight")
	light.Color = spec.color
	light.Range = spec.range or DEFAULT_FLASH_RANGE
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = host
	table.insert(
		flashes,
		{ host = host, light = light, startedAt = os.clock(), duration = duration, peak = brightness }
	)
	ensureHeartbeat()
end

return Rings
