--!strict
--[[
	The shared effect primitives the combat and enemy features draw with:
	- Smooth Beam floor rings (`ring`, `circle`), particle bursts (`burst`), and pooled point
	  light flashes (`flash`) — client-only, self-cleaning, driven by one lazy Heartbeat.
	- Anchored, collision-free, query-free VFX parts (`smoothPart`, `makeVfxPart`,
	  `spawnTweenedPart`) and line/list helpers (`flatUnit`, `positionSegment`, `destroyPartList`).

	The Beam rings replace part loops where a clean circle reads better from the isometric camera.
	See docs/combat.md, "Effect primitives".
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local function resolveBeamTex(key: string?): string
	if not key or key == "" then
		return ""
	end
	local resolvedUri = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	if type(resolvedUri) == "string" and resolvedUri ~= "" then
		return resolvedUri
	end
	local spec = VfxTextures.spec(key)
	local id = if spec then Assets.id(spec.file) else 0
	return VfxTextures.resolveSpec(spec, id).uri
end

local Vfx = {}

-- Built-in client textures: they ship with every Roblox client, so nothing to upload per universe.
local TEXTURES = {
	spark = "rbxasset://textures/particles/sparkles_main.dds",
	glow = "rbxasset://textures/particles/fire_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
}

-- Bezier handle length that makes four cubic segments a circle to within 0.03%.
local QUARTER_HANDLE = 0.5523

export type RingSpec = {
	position: Vector3,
	from: number,
	to: number,
	color: Color3,
	duration: number,
	width: number?,
	-- Height the ring rises by over its life (a dome reads better rising a little).
	rise: number?,
	-- A wide faint second ring under the core one: the soft edge glow.
	halo: boolean?,
	-- Starting opacity, 0 transparent .. 1 solid (default 0.95).
	opacity: number?,
}

export type Circle = {
	-- Moves and resizes the ring; `transparency` 1 hides it.
	set: (self: Circle, position: Vector3, radius: number, width: number, transparency: number) -> (),
	destroy: (self: Circle) -> (),
}

export type BurstSpec = {
	position: Vector3,
	color: Color3,
	count: number,
	speed: NumberRange?,
	lifetime: NumberRange?,
	size: number?,
	spread: number?,
	texture: ("spark" | "glow" | "smoke")?,
	gravity: number?,
	drag: number?,
	emission: number?,
	-- Second colour the particles fade towards.
	fadeTo: Color3?,
	-- Axis the `spread` cone opens around (default straight up).
	direction: Vector3?,
}

export type FlashSpec = {
	position: Vector3,
	color: Color3,
	range: number?,
	brightness: number?,
	duration: number?,
}

export type TweenedPartSpec = {
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	smooth: boolean?,
	transparency: number?,
	material: Enum.Material?,
	duration: number,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	goal: { [string]: any },
	lifetime: number?,
}

export type SilhouetteSpec = {
	model: Model,
	name: string,
	color: Color3,
	transparency: number,
	duration: number,
	parent: Instance?,
	skipName: string?,
	skipTransparency: number?,
	lifetime: number?,
}

export type TetherSpec = {
	from: Vector3 | BasePart,
	to: Vector3 | BasePart,
	color: Color3,
	coreColor: Color3?,
	duration: number,
	width: number?,
	curve: number?,
	textureKey: string?,
	textureSpeed: number?,
	textureLength: number?,
}

export type LightningSpec = {
	from: Vector3,
	to: Vector3,
	color: Color3,
	coreColor: Color3?,
	duration: number?,
	segments: number?,
	jitter: number?,
	thickness: number?,
	branches: number?,
	reseedInterval: number?,
}

export type DebrisSpec = {
	origin: Vector3,
	count: number,
	radius: number?,
	color: Color3,
	accentColor: Color3?,
	speed: number?,
	upSpeed: number?,
	gravity: number?,
	duration: number?,
	size: number?,
	stretch: boolean?,
	material: Enum.Material?,
}

type LiveRing = {
	spec: RingSpec,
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

type LiveTether = {
	from: Vector3 | BasePart,
	to: Vector3 | BasePart,
	a0: Attachment,
	a1: Attachment,
	beams: { Beam },
	width: number,
	curve: number,
	startedAt: number,
	duration: number,
}

type LiveBolt = {
	from: Vector3,
	to: Vector3,
	segments: number,
	jitter: number,
	thickness: number,
	startedAt: number,
	duration: number,
	reseedInterval: number,
	nextReseedAt: number,
	coreParts: { Part },
	glowParts: { Part },
	branchParts: { Part },
}

type LiveDebris = {
	part: Part,
	velocity: Vector3,
	rotSpeed: Vector3,
	gravity: number,
	startedAt: number,
	duration: number,
	baseSize: Vector3,
	stretch: boolean,
}

-- Rings, flashes, bolts, tethers and debris share one Heartbeat connection while anything is live.
local live: { LiveRing } = {}
local flashes: { LiveFlash } = {}
local bolts: { LiveBolt } = {}
local tethers: { LiveTether } = {}
local debrisList: { LiveDebris } = {}
local heartbeat: RBXScriptConnection? = nil
local lastStepClock = os.clock()

local function easeOut(u: number): number
	return 1 - (1 - u) ^ 3
end

local function newBeam(a0: Attachment, a1: Attachment, color: Color3, emission: number): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.FaceCamera = false
	beam.Segments = 20
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = emission
	beam.LightInfluence = 0
	beam.Parent = workspace.Terrain
	return beam
end

local function place(ring: LiveRing, radius: number, width: number, transparency: number, y: number)
	local center = ring.spec.position + Vector3.new(0, y, 0)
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
	local haloT = NumberSequence.new(1 - (1 - transparency) * 0.28)
	for _, beam in ipairs(ring.halo) do
		beam.CurveSize0 = handle
		beam.CurveSize1 = handle
		beam.Width0 = width * 3.2
		beam.Width1 = width * 3.2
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

local function makeSmoothTerrainPart(name: string, color: Color3, transparency: number, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = material or Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = workspace.Terrain
	return part
end

local function placeBoltSegment(part: Part, p0: Vector3, p1: Vector3, thickness: number)
	local delta = p1 - p0
	local len = delta.Magnitude
	if len < 1e-3 then
		part.Size = Vector3.new(thickness, thickness, 0.05)
		part.CFrame = CFrame.new(p0)
		return
	end
	part.Size = Vector3.new(thickness, thickness, len * 1.12)
	part.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1)
end

local function reseedBolt(bolt: LiveBolt)
	local from, to = bolt.from, bolt.to
	local segs = bolt.segments
	local delta = to - from
	local len = delta.Magnitude
	if len < 1e-3 then
		return
	end
	local forward = delta / len
	local refUp = if math.abs(forward.Y) > 0.92 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	local right = forward:Cross(refUp).Unit
	local up = right:Cross(forward).Unit

	local pts: { Vector3 } = table.create(segs + 1)
	pts[1] = from
	pts[segs + 1] = to
	for i = 2, segs do
		local frac = (i - 1) / segs
		local env = math.sin(frac * math.pi)
		local j = bolt.jitter * env
		local offset = right * ((math.random() - 0.5) * 2 * j) + up * ((math.random() - 0.5) * 2 * j)
		pts[i] = from:Lerp(to, frac) + offset
	end

	for i = 1, segs do
		local p0, p1 = pts[i], pts[i + 1]
		local core = bolt.coreParts[i]
		if core and core.Parent then
			placeBoltSegment(core, p0, p1, bolt.thickness * 0.55)
		end
		local glow = bolt.glowParts[i]
		if glow and glow.Parent then
			placeBoltSegment(glow, p0, p1, bolt.thickness * 1.45)
		end
	end

	for _, bp in ipairs(bolt.branchParts) do
		if bp.Parent then
			local anchorIdx = math.clamp(math.random(2, math.max(segs, 2)), 2, segs)
			local startP = pts[anchorIdx]
			local forkDir = (
				forward * (0.35 + math.random() * 0.5)
				+ right * ((math.random() - 0.5) * 1.6)
				+ up * ((math.random() - 0.5) * 1.2)
			).Unit
			local forkLen = math.max(len * (0.14 + math.random() * 0.16), 1.4)
			placeBoltSegment(bp, startP, startP + forkDir * forkLen, bolt.thickness * 0.48)
		end
	end
end

local function destroyBolt(bolt: LiveBolt)
	for _, p in ipairs(bolt.coreParts) do
		if p.Parent then
			p:Destroy()
		end
	end
	for _, p in ipairs(bolt.glowParts) do
		if p.Parent then
			p:Destroy()
		end
	end
	for _, p in ipairs(bolt.branchParts) do
		if p.Parent then
			p:Destroy()
		end
	end
end

local function resolveEndpoint(ep: Vector3 | BasePart): Vector3?
	if typeof(ep) == "Vector3" then
		return ep
	elseif typeof(ep) == "Instance" and ep:IsA("BasePart") and ep:IsDescendantOf(workspace) then
		return ep.Position
	end
	return nil
end

local function destroyTether(tether: LiveTether)
	for _, b in ipairs(tether.beams) do
		if b.Parent then
			b:Destroy()
		end
	end
	if tether.a0.Parent then
		tether.a0:Destroy()
	end
	if tether.a1.Parent then
		tether.a1:Destroy()
	end
end

local function step()
	local now = os.clock()
	local dt = math.clamp(now - lastStepClock, 0, 0.05)
	lastStepClock = now

	for i = #live, 1, -1 do
		local ring = live[i]
		local spec = ring.spec
		local u = math.clamp((now - ring.startedAt) / math.max(spec.duration, 1e-3), 0, 1)
		if u >= 1 then
			destroyRing(ring)
			table.remove(live, i)
		else
			local e = easeOut(u)
			local width = (spec.width or 0.5) * (1 - 0.65 * e)
			local opacity = spec.opacity or 0.95
			-- Holds bright for the first third, then fades out as it reaches full size.
			local fade = if u < 0.3 then 0 else ((u - 0.3) / 0.7) ^ 1.4
			place(ring, spec.from + (spec.to - spec.from) * e, width, 1 - opacity * (1 - fade), (spec.rise or 0) * e)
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
	for i = #bolts, 1, -1 do
		local bolt = bolts[i]
		local u = (now - bolt.startedAt) / math.max(bolt.duration, 1e-3)
		if u >= 1 then
			destroyBolt(bolt)
			table.remove(bolts, i)
		else
			if now >= bolt.nextReseedAt then
				bolt.nextReseedAt = now + bolt.reseedInterval
				reseedBolt(bolt)
			end
			local fade = if u < 0.35 then 0 else ((u - 0.35) / 0.65) ^ 1.3
			local coreT = math.clamp(0.02 + 0.98 * fade, 0, 1)
			local glowT = math.clamp(0.38 + 0.62 * fade, 0, 1)
			for _, p in ipairs(bolt.coreParts) do
				if p.Parent then
					p.Transparency = coreT
				end
			end
			for _, p in ipairs(bolt.glowParts) do
				if p.Parent then
					p.Transparency = glowT
				end
			end
			for _, p in ipairs(bolt.branchParts) do
				if p.Parent then
					p.Transparency = math.clamp(0.18 + 0.82 * fade, 0, 1)
				end
			end
		end
	end
	for i = #tethers, 1, -1 do
		local tether = tethers[i]
		local u = (now - tether.startedAt) / math.max(tether.duration, 1e-3)
		local p0 = resolveEndpoint(tether.from)
		local p1 = resolveEndpoint(tether.to)
		if u >= 1 or not p0 or not p1 then
			destroyTether(tether)
			table.remove(tethers, i)
		else
			tether.a0.WorldPosition = p0
			tether.a1.WorldPosition = p1
			local fade = if u < 0.25 then 0 else ((u - 0.25) / 0.75) ^ 1.25
			local w = tether.width * (1 - 0.55 * u)
			for idx, b in ipairs(tether.beams) do
				local isCore = idx == 1
				b.Width0 = if isCore then w * 0.45 else w * 1.45
				b.Width1 = if isCore then w * 0.35 else w * 1.15
				b.Transparency = NumberSequence.new(math.clamp((if isCore then 0.05 else 0.42) + fade * 0.95, 0, 1))
			end
		end
	end
	for i = #debrisList, 1, -1 do
		local d = debrisList[i]
		local u = (now - d.startedAt) / math.max(d.duration, 0.05)
		if u >= 1 or not d.part.Parent then
			if d.part.Parent then
				d.part:Destroy()
			end
			table.remove(debrisList, i)
		else
			local vel = d.velocity + Vector3.new(0, -d.gravity * dt, 0)
			local nextPos = d.part.Position + vel * dt
			if nextPos.Y < 0.24 then
				nextPos = Vector3.new(nextPos.X, 0.24, nextPos.Z)
				vel = Vector3.new(vel.X * 0.48, math.abs(vel.Y) * 0.3, vel.Z * 0.48)
			end
			d.velocity = vel
			local shrink = 1 - u * 0.55
			if d.stretch and vel.Magnitude > 1.5 then
				d.part.CFrame = CFrame.lookAt(nextPos, nextPos + vel)
				d.part.Size = Vector3.new(d.baseSize.X * shrink, d.baseSize.Y * shrink, d.baseSize.Z * (1 - u * 0.3))
			else
				d.part.CFrame = CFrame.new(nextPos)
					* d.part.CFrame.Rotation
					* CFrame.Angles(d.rotSpeed.X * dt, d.rotSpeed.Y * dt, d.rotSpeed.Z * dt)
				d.part.Size = d.baseSize * shrink
			end
			d.part.Transparency = math.clamp(0.06 + 0.94 * (u * u), 0, 1)
		end
	end
	if #live == 0 and #flashes == 0 and #bolts == 0 and #tethers == 0 and #debrisList == 0 and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function ensureHeartbeat()
	if not heartbeat then
		lastStepClock = os.clock()
		heartbeat = RunService.Heartbeat:Connect(step)
	end
end

-- A smooth ring expanding from `from` to `to` studs on the plane at `position.Y`.
function Vfx.ring(spec: RingSpec)
	local ring: LiveRing = {
		spec = spec,
		startedAt = os.clock(),
		attachments = {},
		core = {},
		halo = {},
	}
	for i = 1, 4 do
		local att = Instance.new("Attachment")
		att.Parent = workspace.Terrain
		ring.attachments[i] = att
	end
	for i = 1, 4 do
		local a0, a1 = ring.attachments[i], ring.attachments[i % 4 + 1]
		table.insert(ring.core, newBeam(a0, a1, spec.color, 0.75))
		if spec.halo ~= false then
			table.insert(ring.halo, newBeam(a0, a1, spec.color, 1))
		end
	end
	place(ring, spec.from, spec.width or 0.5, 1 - (spec.opacity or 0.95), 0)
	table.insert(live, ring)
	ensureHeartbeat()
end

-- A persistent smooth ring the caller drives every frame (a pool's edge, a zone's rim).
function Vfx.circle(color: Color3, halo: boolean?): Circle
	local ring: LiveRing = {
		spec = { position = Vector3.zero, from = 1, to = 1, color = color, duration = 1 },
		startedAt = 0,
		attachments = {},
		core = {},
		halo = {},
	}
	for i = 1, 4 do
		local att = Instance.new("Attachment")
		att.Parent = workspace.Terrain
		ring.attachments[i] = att
	end
	for i = 1, 4 do
		local a0, a1 = ring.attachments[i], ring.attachments[i % 4 + 1]
		table.insert(ring.core, newBeam(a0, a1, color, 0.75))
		if halo then
			table.insert(ring.halo, newBeam(a0, a1, color, 1))
		end
	end
	local circle = {}
	function circle.set(_self: Circle, position: Vector3, radius: number, width: number, transparency: number)
		ring.spec.position = position
		place(ring, math.max(radius, 0.1), width, transparency, 0)
	end
	function circle.destroy(_self: Circle)
		destroyRing(ring)
	end
	return circle :: any
end

-- A one-shot particle burst at `position`.
function Vfx.burst(spec: BurstSpec)
	local host = Instance.new("Attachment")
	local direction = spec.direction
	if direction and direction.Magnitude > 1e-3 then
		-- The emitter fires down the attachment's -Z ("Front") with the cone opening around it.
		host.WorldCFrame = CFrame.lookAt(spec.position, spec.position + direction)
	else
		host.WorldPosition = spec.position
	end
	host.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	if direction and direction.Magnitude > 1e-3 then
		emitter.EmissionDirection = Enum.NormalId.Front
	end
	emitter.Texture = TEXTURES[spec.texture or "spark"]
	emitter.Color = if spec.fadeTo then ColorSequence.new(spec.color, spec.fadeTo) else ColorSequence.new(spec.color)
	local size = spec.size or 0.6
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
	emitter.Lifetime = spec.lifetime or NumberRange.new(0.25, 0.5)
	emitter.Speed = spec.speed or NumberRange.new(10, 22)
	local spread = spec.spread or 180
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.Acceleration = Vector3.new(0, -(spec.gravity or 0), 0)
	emitter.Drag = spec.drag or 3
	emitter.LightEmission = spec.emission or 1
	emitter.LightInfluence = 0
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Enabled = false
	emitter.Parent = host
	emitter:Emit(spec.count)
	Debris:AddItem(host, emitter.Lifetime.Max + 0.1)
end

-- A brief point light that lights the floor and anything standing near the effect. At
-- Config.VFX_MAX_LIVE_FLASHES it re-arms the nearest live flash instead of adding a light.
function Vfx.flash(spec: FlashSpec)
	local brightness = spec.brightness or 3
	local duration = spec.duration or 0.25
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
	light.Range = spec.range or 16
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = host
	table.insert(
		flashes,
		{ host = host, light = light, startedAt = os.clock(), duration = duration, peak = brightness }
	)
	ensureHeartbeat()
end

--=============================================================================
-- Part and line helpers
--=============================================================================

-- The flags every VFX part shares. CanQuery off is load-bearing, not tidiness: without it a
-- raycast or spatial query lands on the effect instead of whatever is behind it.
local function inertPart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

function Vfx.flatUnit(direction: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else (fallback or Vector3.new(0, 0, -1))
end

local function ghost(size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = inertPart()
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.25
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Parent = workspace
	return part
end

-- Spawns a smooth tapered ellipsoid part (zero boxy or pointed edges) for silky arcs, trails,
-- shockwave rims, and energy streaks.
function Vfx.smoothPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = inertPart()
	part.Shape = Enum.PartType.Block
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = workspace
	return part
end

function Vfx.spawnTweenedPart(spec: TweenedPartSpec): Part
	local part = if spec.smooth
		then Vfx.smoothPart(
			spec.size,
			spec.cframe,
			spec.color,
			if spec.transparency ~= nil then spec.transparency else 0.25
		)
		else ghost(spec.size, spec.cframe, spec.color, spec.shape)
	if spec.material then
		part.Material = spec.material
	end
	if not spec.smooth and spec.transparency ~= nil then
		part.Transparency = spec.transparency
	end
	local info =
		TweenInfo.new(spec.duration, spec.style or Enum.EasingStyle.Quad, spec.direction or Enum.EasingDirection.Out)
	TweenService:Create(part, info, spec.goal):Play()
	Debris:AddItem(part, spec.lifetime or (spec.duration + 0.04))
	return part
end

-- A named VFX part in `parent`, smooth (sphere-meshed) unless a shape is given or `smooth` is
-- false. Size and CFrame are the caller's to set.
function Vfx.makeVfxPart(
	parent: Instance,
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?
): Part
	local p = inertPart()
	p.Name = name
	p.Material = material or Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency or 0
	if shape then
		p.Shape = shape
	elseif smooth ~= false then
		-- Smooth tapered ellipsoid mesh eliminates sharp 90-degree boxy edges on ribbons,
		-- lightning bolts, shockwave rims, sparks, and slash arcs.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = parent
	return p
end

-- Stretches `part` along the segment p0 -> p1 (its local Z), `thickness` square in cross-section.
function Vfx.positionSegment(part: Part, p0: Vector3, p1: Vector3, thickness: number)
	local delta = p1 - p0
	local len = delta.Magnitude
	if len < 1e-3 then
		part.Size = Vector3.new(thickness, thickness, 0.05)
		part.CFrame = CFrame.new(p0)
		return
	end
	local mid = (p0 + p1) * 0.5
	part.Size = Vector3.new(thickness, thickness, len)
	part.CFrame = CFrame.lookAt(mid, p1)
end

-- Spawns a translucent neon silhouette of a model's current pose that fades to transparent and
-- self-cleans via Debris. Preserves skinned `MeshPart` bones and live `Bone.Transform` poses
-- (for Gothic rigs) as well as `Part` shapes.
function Vfx.silhouette(spec: SilhouetteSpec)
	local skipAlpha = spec.skipTransparency or 0.95
	local skipName = spec.skipName
	local tweenInfo = TweenInfo.new(spec.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local ghost = Instance.new("Model")
	ghost.Name = spec.name
	for _, desc in ipairs(spec.model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Transparency < skipAlpha and desc.Name ~= skipName then
			local copy: BasePart
			if desc:IsA("MeshPart") then
				local boneTransforms: { [string]: CFrame } = {}
				for _, b in ipairs(desc:GetDescendants()) do
					if b:IsA("Bone") then
						boneTransforms[b.Name] = b.Transform
					end
				end
				local clonedMesh = desc:Clone()
				for _, ch in ipairs(clonedMesh:GetChildren()) do
					if not ch:IsA("Bone") then
						ch:Destroy()
					end
				end
				for _, b in ipairs(clonedMesh:GetDescendants()) do
					if b:IsA("Bone") then
						local tf = boneTransforms[b.Name]
						if tf then
							b.Transform = tf
						end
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
			copy.Color = spec.color
			copy.Transparency = spec.transparency
			copy.CFrame = desc.CFrame
			copy.Parent = ghost
			TweenService:Create(copy, tweenInfo, { Transparency = 1 }):Play()
		end
	end
	ghost.Parent = spec.parent or workspace
	Debris:AddItem(ghost, spec.lifetime or (spec.duration + 0.05))
end

-- Destroys every part in `list` that is still parented. Leaves the list itself alone; clearing
-- the caller's reference is the caller's job.
function Vfx.destroyPartList(list: { any }?)
	if not list then
		return
	end
	for _, p in ipairs(list) do
		if p.Parent then
			p:Destroy()
		end
	end
end

export type PillarSpec = {
	position: Vector3,
	radius: number,
	height: number,
	color: Color3,
	coreColor: Color3?,
	duration: number,
	rings: number?,
}

-- Roblox Cylinders extend along local +X; rotating +90 deg around Z stands +X straight up (+Y).
local CYL_UP_ROT = CFrame.Angles(0, 0, math.rad(90))

-- Dynamic multi-segment jagged electric bolt between `from` and `to` with optional side forks.
-- Re-seeds its geometry every `reseedInterval` seconds so arcs crackle alive instead of freezing.
function Vfx.lightning(spec: LightningSpec)
	local segs = math.clamp(spec.segments or 6, 3, 12)
	local branches = math.clamp(spec.branches or 2, 0, 5)
	local coreColor = spec.coreColor or Color3.fromRGB(235, 250, 255)
	local duration = spec.duration or 0.28
	local coreParts: { Part } = {}
	local glowParts: { Part } = {}
	local branchParts: { Part } = {}

	for i = 1, segs do
		table.insert(coreParts, makeSmoothTerrainPart(`VfxBoltCore_{i}`, coreColor, 0.02))
		table.insert(glowParts, makeSmoothTerrainPart(`VfxBoltGlow_{i}`, spec.color, 0.42))
	end
	for b = 1, branches do
		table.insert(branchParts, makeSmoothTerrainPart(`VfxBoltFork_{b}`, spec.color, 0.2))
	end

	local now = os.clock()
	local bolt: LiveBolt = {
		from = spec.from,
		to = spec.to,
		segments = segs,
		jitter = spec.jitter or 1.45,
		thickness = spec.thickness or 0.32,
		startedAt = now,
		duration = duration,
		reseedInterval = spec.reseedInterval or 0.055,
		nextReseedAt = now + (spec.reseedInterval or 0.055),
		coreParts = coreParts,
		glowParts = glowParts,
		branchParts = branchParts,
	}
	reseedBolt(bolt)
	table.insert(bolts, bolt)
	ensureHeartbeat()
end

-- Dramatic vertical energy column (inner incandescent core + ForceField shell + ascending rings).
function Vfx.pillar(spec: PillarSpec)
	local ground = Vector3.new(spec.position.X, 0.22, spec.position.Z)
	local mid = ground + Vector3.new(0, spec.height * 0.5, 0)
	local coreColor = spec.coreColor or Color3.fromRGB(245, 252, 255)
	local dur = math.max(spec.duration, 0.12)

	local core = inertPart()
	core.Name = "VfxPillarCore"
	core.Shape = Enum.PartType.Cylinder
	core.Material = Enum.Material.Neon
	core.Color = coreColor
	core.Transparency = 0.08
	core.Size = Vector3.new(spec.height, spec.radius * 0.72, spec.radius * 0.72)
	core.CFrame = CFrame.new(mid) * CYL_UP_ROT
	core.Parent = workspace.Terrain
	TweenService:Create(core, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(spec.height * 1.12, 0.14, 0.14),
		Transparency = 1,
	}):Play()
	Debris:AddItem(core, dur + 0.06)

	local shell = inertPart()
	shell.Name = "VfxPillarShell"
	shell.Shape = Enum.PartType.Cylinder
	shell.Material = Enum.Material.ForceField
	shell.Color = spec.color
	shell.Transparency = 0.22
	shell.Size = Vector3.new(spec.height * 0.85, spec.radius * 1.65, spec.radius * 1.65)
	shell.CFrame = CFrame.new(mid) * CYL_UP_ROT
	shell.Parent = workspace.Terrain
	TweenService:Create(shell, TweenInfo.new(dur * 1.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(spec.height * 1.05, spec.radius * 2.8, spec.radius * 2.8),
		Transparency = 1,
	}):Play()
	Debris:AddItem(shell, dur * 1.15 + 0.06)

	local ringCount = spec.rings or 2
	for r = 1, ringCount do
		Vfx.ring({
			position = ground + Vector3.new(0, (r - 1) * 0.6, 0),
			from = spec.radius * 0.6,
			to = spec.radius * (2.2 + r * 0.65),
			color = if r == 1 then coreColor else spec.color,
			duration = dur * (0.85 + r * 0.18),
			width = 0.55,
			rise = spec.height * (0.18 * r),
		})
	end
end

-- Curved glowing Beam arc connecting two world points or live BaseParts (squad links, pull chains).
function Vfx.tether(spec: TetherSpec)
	local p0 = resolveEndpoint(spec.from)
	local p1 = resolveEndpoint(spec.to)
	if not p0 or not p1 then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.WorldPosition = p0
	a0.Parent = workspace.Terrain
	local a1 = Instance.new("Attachment")
	a1.WorldPosition = p1
	a1.Parent = workspace.Terrain

	local curve = spec.curve or 2.8
	local width = spec.width or 0.7
	local coreColor = spec.coreColor or Color3.fromRGB(240, 252, 255)
	local texUri = resolveBeamTex(spec.textureKey)
	local texSpeed = spec.textureSpeed or 4.0
	local texLength = spec.textureLength or 4.0
	local beams: { Beam } = {}
	for idx, col in ipairs({ coreColor, spec.color }) do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 14
		b.CurveSize0 = curve
		b.CurveSize1 = -curve
		b.Color = ColorSequence.new(col)
		b.Width0 = if idx == 1 then width * 0.55 else width * 1.45
		b.Width1 = if idx == 1 then width * 0.45 else width * 1.15
		b.LightEmission = if idx == 1 then 1 else 0.85
		b.LightInfluence = 0
		b.Brightness = if idx == 1 then 2.8 else 2.0
		if texUri ~= "" then
			b.Texture = texUri
			b.TextureMode = Enum.TextureMode.Wrap
			b.TextureLength = texLength
			b.TextureSpeed = if idx == 1 then texSpeed else texSpeed * 0.75
		end
		b.Transparency = NumberSequence.new(if idx == 1 then 0.05 else 0.42)
		b.Parent = workspace.Terrain
		table.insert(beams, b)
	end

	table.insert(tethers, {
		from = spec.from,
		to = spec.to,
		a0 = a0,
		a1 = a1,
		beams = beams,
		width = width,
		curve = curve,
		startedAt = os.clock(),
		duration = math.max(spec.duration, 0.08),
	})
	ensureHeartbeat()
end

-- Ballistic tumbling debris / spark shards stepped on the single shared Heartbeat loop.
function Vfx.debris(spec: DebrisSpec)
	local now = os.clock()
	local count = math.clamp(spec.count, 1, 24)
	local radius = spec.radius or 1.2
	local baseSpd = spec.speed or 18
	local baseUp = spec.upSpeed or 16
	local grav = spec.gravity or 48
	local baseDur = spec.duration or 0.52
	local baseSz = spec.size or 0.5
	local stretch = spec.stretch == true

	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.5
		local isAccent = spec.accentColor ~= nil and (i % 2 == 0)
		local col = if isAccent then spec.accentColor :: Color3 else spec.color
		local mat = if isAccent then Enum.Material.Neon else (spec.material or Enum.Material.Neon)
		local p = makeSmoothTerrainPart("VfxDebris", col, 0.08, mat)
		local sz = baseSz * (0.65 + math.random() * 0.7)
		local sizeVec = if stretch
			then Vector3.new(sz * 0.42, sz * 0.42, sz * 2.6)
			else Vector3.new(sz, sz * 0.82, sz * 1.15)
		p.Size = sizeVec
		local startPos = spec.origin
			+ Vector3.new(
				math.cos(angle) * radius * math.random(),
				0.35 + math.random() * 0.6,
				math.sin(angle) * radius * math.random()
			)
		p.Position = startPos
		local spd = baseSpd * (0.6 + math.random() * 0.85)
		local up = baseUp * (0.65 + math.random() * 0.8)
		table.insert(debrisList, {
			part = p,
			velocity = Vector3.new(math.cos(angle) * spd, up, math.sin(angle) * spd),
			rotSpeed = Vector3.new((math.random() - 0.5) * 14, (math.random() - 0.5) * 14, (math.random() - 0.5) * 14),
			gravity = grav,
			startedAt = now,
			duration = baseDur * (0.75 + math.random() * 0.5),
			baseSize = sizeVec,
			stretch = stretch,
		})
	end
	ensureHeartbeat()
end

return Vfx
