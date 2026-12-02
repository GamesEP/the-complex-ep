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

local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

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

-- Rings and flashes share one Heartbeat connection, held only while something is live.
local live: { LiveRing } = {}
local flashes: { LiveFlash } = {}
local heartbeat: RBXScriptConnection? = nil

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

local function step()
	local now = os.clock()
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
	if #live == 0 and #flashes == 0 and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function ensureHeartbeat()
	if not heartbeat then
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
-- self-cleans via Debris. Preserves skinned `MeshPart` bones (for Gothic rigs) and `Part` shapes.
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

return Vfx
