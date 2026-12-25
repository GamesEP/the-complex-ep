--!strict
--[[
	Dynamic VFX primitives driven by `Vfx/init`'s single shared Heartbeat: branching jagged
	`lightning` bolts, vertical energy `pillar`s, curved Beam `tether`s, and ballistic `debris`.
	See docs/combat.md, "Effect primitives".
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local VfxBudget = require(script.Parent.Parent.VfxBudget)
local Parts = require(script.Parent.Parts)
local Types = require(script.Parent.Types)

local Dynamic = {}

-- Roblox Cylinders extend along local +X; rotating +90 deg around Z stands +X straight up (+Y).
local CYL_UP_ROT = CFrame.Angles(0, 0, math.rad(90))
local MIN_DURATION = 1e-3
local MIN_LENGTH = 1e-3

local BOLT_DEFAULT_COLOR = Color3.fromRGB(235, 250, 255)
local BOLT_DEFAULT_DURATION = 0.28
local BOLT_DEFAULT_JITTER = 1.45
local BOLT_DEFAULT_THICKNESS = 0.32
local BOLT_DEFAULT_RESEED = 0.055
local BOLT_HOLD_FRAC = 0.35
local BOLT_FADE_POWER = 1.3
local BOLT_SEG_OVERLAP = 1.12

local PILLAR_FLOOR_Y = 0.22
local PILLAR_DEFAULT_CORE = Color3.fromRGB(245, 252, 255)
local PILLAR_MIN_DURATION = 0.12
local PILLAR_DEBRIS_GRACE = 0.06
local PILLAR_RING_WIDTH = 0.55

local TETHER_DEFAULT_CORE = Color3.fromRGB(240, 252, 255)
local TETHER_DEFAULT_CURVE = 2.8
local TETHER_DEFAULT_WIDTH = 0.7
local TETHER_DEFAULT_TEX_SPEED = 4.0
local TETHER_DEFAULT_TEX_LENGTH = 4.0
local TETHER_SEGMENTS = 14
local TETHER_HOLD_FRAC = 0.25
local TETHER_FADE_POWER = 1.25

local DEBRIS_FLOOR_Y = 0.24
local DEBRIS_BOUNCE_XZ = 0.48
local DEBRIS_BOUNCE_Y = 0.3
local DEBRIS_STRETCH_MIN_SPEED = 1.5
local DEBRIS_SHRINK = 0.55
local DEBRIS_STRETCH_Z_SHRINK = 0.3
local DEBRIS_ALPHA_BASE = 0.06
local DEBRIS_MIN_DURATION = 0.05

type LiveTether = {
	from: Vector3 | BasePart,
	to: Vector3 | BasePart,
	a0: Attachment,
	a1: Attachment,
	beams: { Beam },
	width: number,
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

local bolts: { LiveBolt } = {}
local tethers: { LiveTether } = {}
local debrisList: { LiveDebris } = {}
local ensureHeartbeat: () -> () = nil :: any
local spawnRing: (spec: Types.RingSpec) -> () = nil :: any

function Dynamic.init(ctx: Types.Context)
	ensureHeartbeat = ctx.ensureHeartbeat
	spawnRing = ctx.ring
end

local function makeTerrainSphere(name: string, color: Color3, transparency: number, material: Enum.Material?): Part
	return Parts.part({
		parent = workspace.Terrain,
		name = name,
		color = color,
		material = material or Enum.Material.Neon,
		transparency = transparency,
		smooth = true,
	})
end

local function placeBoltSegment(part: Part, p0: Vector3, p1: Vector3, thickness: number)
	local delta = p1 - p0
	local len = delta.Magnitude
	if len < MIN_LENGTH then
		part.Size = Vector3.new(thickness, thickness, 0.05)
		part.CFrame = CFrame.new(p0)
		return
	end
	part.Size = Vector3.new(thickness, thickness, len * BOLT_SEG_OVERLAP)
	part.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1)
end

local function reseedBolt(bolt: LiveBolt)
	local from, to = bolt.from, bolt.to
	local segs = bolt.segments
	local delta = to - from
	local len = delta.Magnitude
	if len < MIN_LENGTH then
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
		local j = bolt.jitter * math.sin(frac * math.pi)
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
	Parts.destroyPartList(bolt.coreParts)
	Parts.destroyPartList(bolt.glowParts)
	Parts.destroyPartList(bolt.branchParts)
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
	Parts.destroyPartList(tether.beams)
	if tether.a0.Parent then
		tether.a0:Destroy()
	end
	if tether.a1.Parent then
		tether.a1:Destroy()
	end
end

local function stepBolts(now: number)
	for i = #bolts, 1, -1 do
		local bolt = bolts[i]
		local u = (now - bolt.startedAt) / math.max(bolt.duration, MIN_DURATION)
		if u >= 1 then
			destroyBolt(bolt)
			table.remove(bolts, i)
		else
			if now >= bolt.nextReseedAt then
				bolt.nextReseedAt = now + bolt.reseedInterval
				reseedBolt(bolt)
			end
			local fade = if u < BOLT_HOLD_FRAC
				then 0
				else ((u - BOLT_HOLD_FRAC) / (1 - BOLT_HOLD_FRAC)) ^ BOLT_FADE_POWER
			local coreT = math.clamp(0.02 + 0.98 * fade, 0, 1)
			local glowT = math.clamp(0.38 + 0.62 * fade, 0, 1)
			local branchT = math.clamp(0.18 + 0.82 * fade, 0, 1)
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
					p.Transparency = branchT
				end
			end
		end
	end
end

local function stepTethers(now: number)
	for i = #tethers, 1, -1 do
		local tether = tethers[i]
		local u = (now - tether.startedAt) / math.max(tether.duration, MIN_DURATION)
		local p0 = resolveEndpoint(tether.from)
		local p1 = resolveEndpoint(tether.to)
		if u >= 1 or not p0 or not p1 then
			destroyTether(tether)
			table.remove(tethers, i)
		else
			tether.a0.WorldPosition = p0
			tether.a1.WorldPosition = p1
			local fade = if u < TETHER_HOLD_FRAC
				then 0
				else ((u - TETHER_HOLD_FRAC) / (1 - TETHER_HOLD_FRAC)) ^ TETHER_FADE_POWER
			local w = tether.width * (1 - 0.55 * u)
			for idx, b in ipairs(tether.beams) do
				local isCore = idx == 1
				b.Width0 = if isCore then w * 0.45 else w * 1.45
				b.Width1 = if isCore then w * 0.35 else w * 1.15
				b.Transparency = NumberSequence.new(math.clamp((if isCore then 0.05 else 0.42) + fade * 0.95, 0, 1))
			end
		end
	end
end

local function stepDebris(now: number, dt: number)
	for i = #debrisList, 1, -1 do
		local d = debrisList[i]
		local u = (now - d.startedAt) / math.max(d.duration, DEBRIS_MIN_DURATION)
		if u >= 1 or not d.part.Parent then
			if d.part.Parent then
				d.part:Destroy()
			end
			table.remove(debrisList, i)
		else
			local vel = d.velocity + Vector3.new(0, -d.gravity * dt, 0)
			local nextPos = d.part.Position + vel * dt
			if nextPos.Y < DEBRIS_FLOOR_Y then
				nextPos = Vector3.new(nextPos.X, DEBRIS_FLOOR_Y, nextPos.Z)
				vel = Vector3.new(vel.X * DEBRIS_BOUNCE_XZ, math.abs(vel.Y) * DEBRIS_BOUNCE_Y, vel.Z * DEBRIS_BOUNCE_XZ)
			end
			d.velocity = vel
			local shrink = 1 - u * DEBRIS_SHRINK
			if d.stretch and vel.Magnitude > DEBRIS_STRETCH_MIN_SPEED then
				d.part.CFrame = CFrame.lookAt(nextPos, nextPos + vel)
				d.part.Size = Vector3.new(
					d.baseSize.X * shrink,
					d.baseSize.Y * shrink,
					d.baseSize.Z * (1 - u * DEBRIS_STRETCH_Z_SHRINK)
				)
			else
				d.part.CFrame = CFrame.new(nextPos)
					* d.part.CFrame.Rotation
					* CFrame.Angles(d.rotSpeed.X * dt, d.rotSpeed.Y * dt, d.rotSpeed.Z * dt)
				d.part.Size = d.baseSize * shrink
			end
			d.part.Transparency = math.clamp(DEBRIS_ALPHA_BASE + (1 - DEBRIS_ALPHA_BASE) * (u * u), 0, 1)
		end
	end
end

function Dynamic.step(now: number, dt: number): boolean
	stepBolts(now)
	stepTethers(now)
	stepDebris(now, dt)
	return #bolts > 0 or #tethers > 0 or #debrisList > 0
end

-- Dynamic multi-segment jagged electric bolt between `from` and `to` with optional side forks.
function Dynamic.lightning(spec: Types.LightningSpec)
	local segs = math.clamp(spec.segments or 6, 3, 12)
	local branches = math.clamp(spec.branches or 2, 0, 5)
	local coreColor = spec.coreColor or BOLT_DEFAULT_COLOR
	local reseedInterval = spec.reseedInterval or BOLT_DEFAULT_RESEED
	local coreParts: { Part } = {}
	local glowParts: { Part } = {}
	local branchParts: { Part } = {}

	for i = 1, segs do
		table.insert(coreParts, makeTerrainSphere(`VfxBoltCore_{i}`, coreColor, 0.02))
		table.insert(glowParts, makeTerrainSphere(`VfxBoltGlow_{i}`, spec.color, 0.42))
	end
	for b = 1, branches do
		table.insert(branchParts, makeTerrainSphere(`VfxBoltFork_{b}`, spec.color, 0.2))
	end

	local now = os.clock()
	local bolt: LiveBolt = {
		from = spec.from,
		to = spec.to,
		segments = segs,
		jitter = spec.jitter or BOLT_DEFAULT_JITTER,
		thickness = spec.thickness or BOLT_DEFAULT_THICKNESS,
		startedAt = now,
		duration = spec.duration or BOLT_DEFAULT_DURATION,
		reseedInterval = reseedInterval,
		nextReseedAt = now + reseedInterval,
		coreParts = coreParts,
		glowParts = glowParts,
		branchParts = branchParts,
	}
	reseedBolt(bolt)
	table.insert(bolts, bolt)
	ensureHeartbeat()
end

-- Dramatic vertical energy column (inner incandescent core + ForceField shell + ascending rings).
function Dynamic.pillar(spec: Types.PillarSpec)
	local ground = Vector3.new(spec.position.X, PILLAR_FLOOR_Y, spec.position.Z)
	local mid = ground + Vector3.new(0, spec.height * 0.5, 0)
	local coreColor = spec.coreColor or PILLAR_DEFAULT_CORE
	local dur = math.max(spec.duration, PILLAR_MIN_DURATION)

	local core = Parts.part({
		parent = workspace.Terrain,
		name = "VfxPillarCore",
		shape = Enum.PartType.Cylinder,
		material = Enum.Material.Neon,
		color = coreColor,
		transparency = 0.08,
		size = Vector3.new(spec.height, spec.radius * 0.72, spec.radius * 0.72),
		cframe = CFrame.new(mid) * CYL_UP_ROT,
	})
	TweenService:Create(core, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(spec.height * 1.12, 0.14, 0.14),
		Transparency = 1,
	}):Play()
	Debris:AddItem(core, dur + PILLAR_DEBRIS_GRACE)

	local shell = Parts.part({
		parent = workspace.Terrain,
		name = "VfxPillarShell",
		shape = Enum.PartType.Cylinder,
		material = Enum.Material.ForceField,
		color = spec.color,
		transparency = 0.22,
		size = Vector3.new(spec.height * 0.85, spec.radius * 1.65, spec.radius * 1.65),
		cframe = CFrame.new(mid) * CYL_UP_ROT,
	})
	TweenService:Create(shell, TweenInfo.new(dur * 1.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(spec.height * 1.05, spec.radius * 2.8, spec.radius * 2.8),
		Transparency = 1,
	}):Play()
	Debris:AddItem(shell, dur * 1.15 + PILLAR_DEBRIS_GRACE)

	local ringCount = spec.rings or 2
	for r = 1, ringCount do
		spawnRing({
			position = ground + Vector3.new(0, (r - 1) * 0.6, 0),
			from = spec.radius * 0.6,
			to = spec.radius * (2.2 + r * 0.65),
			color = if r == 1 then coreColor else spec.color,
			duration = dur * (0.85 + r * 0.18),
			width = PILLAR_RING_WIDTH,
			rise = spec.height * (0.18 * r),
		})
	end
end

-- Curved glowing Beam arc connecting two world points or live BaseParts (squad links, pull chains).
function Dynamic.tether(spec: Types.TetherSpec)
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

	local curve = spec.curve or TETHER_DEFAULT_CURVE
	local width = spec.width or TETHER_DEFAULT_WIDTH
	local coreColor = spec.coreColor or TETHER_DEFAULT_CORE
	local texUri = Types.resolveTextureUri(spec.textureKey)
	local texSpeed = spec.textureSpeed or TETHER_DEFAULT_TEX_SPEED
	local texLength = spec.textureLength or TETHER_DEFAULT_TEX_LENGTH
	local beams: { Beam } = {}
	for idx, col in ipairs({ coreColor, spec.color }) do
		local b = Instance.new("Beam")
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = TETHER_SEGMENTS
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
		startedAt = os.clock(),
		duration = math.max(spec.duration, 0.08),
	})
	ensureHeartbeat()
end

-- Ballistic tumbling debris / spark shards stepped on the single shared Heartbeat loop.
function Dynamic.debris(spec: Types.DebrisSpec)
	local now = os.clock()
	local count = VfxBudget.count(math.clamp(spec.count, 1, 24))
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
		local p = makeTerrainSphere("VfxDebris", col, 0.08, mat)
		local sz = baseSz * (0.65 + math.random() * 0.7)
		local sizeVec = if stretch
			then Vector3.new(sz * 0.42, sz * 0.42, sz * 2.6)
			else Vector3.new(sz, sz * 0.82, sz * 1.15)
		p.Size = sizeVec
		p.Position = spec.origin
			+ Vector3.new(
				math.cos(angle) * radius * math.random(),
				0.35 + math.random() * 0.6,
				math.sin(angle) * radius * math.random()
			)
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

return Dynamic
