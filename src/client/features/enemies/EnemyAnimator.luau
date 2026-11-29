--[[
	Client-side procedural animator for rigged `.rbxmx` enemies (walking, weapon-specific attack
	windup/strike, and client-side death collapse clones).

	Drives `Motor6D.C0` on `RenderStepped` for every enemy model in `World.Enemies` whose `Body`
	carries `Group`-tagged Motor6Ds (`torso`, `head`, `leftLeg`, `rightLeg`, `leftArm`, `rightArm`).
	Because the server only updates `Body.CFrame` (and phase attributes), limb animation runs at
	60 FPS with zero Humanoid overhead and zero server-replication jitter.

	Death animations clone the `.rbxmx` template into a client-only folder outside `World.Enemies`
	so target-locking (`CombatInput`) never latches onto a collapsing enemy. See docs/combat.md.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local EnemyAnim = require(Shared.features.enemies.EnemyAnim)
local GothicRig = require(Shared.features.enemies.GothicRig)

local EnemyAnimator = {}

type JointEntry = {
	motor: Motor6D,
	restC0: CFrame,
	group: string,
}

type BoneEntry = {
	bone: Bone,
	name: string,
	restRot: CFrame,
	restRotInv: CFrame,
}

type Rig = {
	model: Model,
	body: BasePart,
	kind: string,
	weapon: string,
	joints: { JointEntry },
	seenMotors: { [Motor6D]: boolean },
	bones: { BoneEntry },
	seenBones: { [Bone]: boolean },
	boneScale: number,
	-- The skinned Gothic rig's clip profile, from the model's `SkinnedRig` attribute (nil for the
	-- Motor6D rigs). See shared/features/enemies/GothicRig.
	gothic: GothicRig.Profile?,
	currentBonePose: GothicRig.BonePose,
	boneIdleTime: number,
	boneWalkCycles: number,
	-- The windup phase seen last, so a strike after a slam or throw windup plays that tail.
	lastWindupPhase: string?,
	connections: { RBXScriptConnection },
	lastPos: Vector3,
	walkPhase: number,
	speedFactor: number,
	currentPose: EnemyAnim.LimbPose,
	strikeStartedAt: number,
	fireStartedAt: number,
	lastHitCount: number,
	hitstunStartedAt: number,
	spinRing: Part?,
	spinTrails: { Part }?,
	spinSparks: { Part }?,
	spinRimSegs: { Part }?,
	beamGuide: Part?,
	beamOrb: Part?,
	parryGlint: Part?,
	slamOuter: Part?,
	slamInner: Part?,
	bossConeArc: { Part }?,
	bossLeapOuter: Part?,
	bossLeapInner: Part?,
	bossNovaRing: Part?,
	alertGui: BillboardGui?,
	stunOrbs: { Part }?,
	contactAura: Part?,
	contactArcs: { Part }?,
	contactBolts: { Part }?,
	contactSparks: { Part }?,
	contactRingSegs: { Part }?,
	contactLight: PointLight?,
	nextBoltReseedAt: number,
	boltSeeds: { { angle: number, distFrac: number, jitter1: Vector3, jitter2: Vector3, colorIdx: number } },
	bossSweepBeam: Part?,
	bossDashLine: Part?,
	phantomBodyTrail: Trail?,
	phantomBladeTrail: Trail?,
	phantomTrailAttachments: { Attachment }?,
	lastAfterimageAt: number,
	afterimageIndex: number,
}

type ToxicBubble = {
	part: Part,
	angle: number,
	distFrac: number,
	speed: number,
	phase: number,
	maxSize: number,
	maxRise: number,
}

type ToxicPoolRig = {
	source: BasePart,
	radius: number,
	anchor: Part,
	swirls: { Part },
	rimSegs: { Part },
	bubbles: { ToxicBubble },
	emitter: ParticleEmitter,
}

type BallisticChunk = {
	part: Part,
	velocity: Vector3,
	gravity: number,
	startedAt: number,
	duration: number,
	baseSize: Vector3,
	stretch: boolean,
}

type DeathAnim = {
	model: Model,
	body: BasePart,
	baseCFrame: CFrame,
	joints: { JointEntry },
	bones: { BoneEntry },
	gothic: GothicRig.Profile?,
	boneScale: number,
	parts: { { part: BasePart, baseTransparency: number } },
	startedAt: number,
	duration: number,
}

type ConcentricDiscSpec = {
	outerField: string,
	outerName: string,
	outerColor: Color3,
	outerThickness: number,
	outerBaseAlpha: number,
	outerPulseAmp: number,
	outerPulseFreq: number,
	innerField: string,
	innerName: string,
	innerColor: Color3,
	innerThickness: number,
	innerMinDiam: number,
	innerBaseAlpha: number,
	innerFillSlope: number,
}

type SmoothShockRingSpec = {
	origin: Vector3,
	startRadius: number,
	endRadius: number,
	duration: number,
	color: Color3,
	thickness: number?,
	segCount: number?,
}

local rigs: { [Model]: Rig } = {}
local toxicPools: { [BasePart]: ToxicPoolRig } = {}
local ballistics: { BallisticChunk } = {}
local deaths: { DeathAnim } = {}
local corpseFolder: Folder? = nil
local boltPoints: { Vector3 } = table.create(5)

local BEAM_CYL_ROT = CFrame.Angles(0, math.rad(90), 0)

local RIG_SINGLE_VFX_FIELDS = {
	"spinRing",
	"beamGuide",
	"beamOrb",
	"parryGlint",
	"slamOuter",
	"slamInner",
	"bossLeapOuter",
	"bossLeapInner",
	"bossNovaRing",
	"alertGui",
	"contactAura",
	"contactLight",
	"bossSweepBeam",
	"bossDashLine",
	"phantomBodyTrail",
	"phantomBladeTrail",
}

local RIG_LIST_VFX_FIELDS = {
	"spinTrails",
	"spinSparks",
	"spinRimSegs",
	"bossConeArc",
	"stunOrbs",
	"contactArcs",
	"contactBolts",
	"contactSparks",
	"contactRingSegs",
	"phantomTrailAttachments",
}

local SLAM_DISC_SPEC: ConcentricDiscSpec = {
	outerField = "slamOuter",
	outerName = "MaceSlamOuter",
	outerColor = Color3.fromRGB(255, 115, 45),
	outerThickness = 0.24,
	outerBaseAlpha = 0.58,
	outerPulseAmp = 0.18,
	outerPulseFreq = 18,
	innerField = "slamInner",
	innerName = "MaceSlamInner",
	innerColor = Color3.fromRGB(255, 200, 65),
	innerThickness = 0.3,
	innerMinDiam = 1.5,
	innerBaseAlpha = 0.52,
	innerFillSlope = 0.34,
}

local BOSS_LEAP_DISC_SPEC: ConcentricDiscSpec = {
	outerField = "bossLeapOuter",
	outerName = "BossLeapOuter",
	outerColor = Color3.fromRGB(255, 55, 65),
	outerThickness = 0.26,
	outerBaseAlpha = 0.56,
	outerPulseAmp = 0.18,
	outerPulseFreq = 20,
	innerField = "bossLeapInner",
	innerName = "BossLeapInner",
	innerColor = Color3.fromRGB(255, 165, 65),
	innerThickness = 0.32,
	innerMinDiam = 2.5,
	innerBaseAlpha = 0.52,
	innerFillSlope = 0.34,
}

local function getCorpseFolder(): Folder
	if corpseFolder and corpseFolder.Parent then
		return corpseFolder
	end
	local existing = workspace:FindFirstChild("_EnemyCorpses")
	if existing and existing:IsA("Folder") then
		corpseFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_EnemyCorpses"
	f.Parent = workspace
	corpseFolder = f
	return f
end

local function collectJoints(model: Model, body: BasePart): { JointEntry }
	local entries: { JointEntry } = {}
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("Motor6D") then
			-- Self-heal Part0/Part1 if Rojo live-sync ever dropped Instance Refs on a clone.
			if not child.Part0 then
				child.Part0 = body
			end
			if not child.Part1 and child.Name:sub(1, 6) == "Joint_" then
				local target = model:FindFirstChild(child.Name:sub(7))
				if target and target:IsA("BasePart") then
					child.Part1 = target
				end
			end
			local group = child:GetAttribute("Group")
			if type(group) == "string" and child.Part1 then
				table.insert(entries, {
					motor = child,
					restC0 = child.C0,
					group = group,
				})
			end
		end
	end
	return entries
end

local function applyPose(joints: { JointEntry }, pose: EnemyAnim.LimbPose)
	local rootDelta = pose.root or CFrame.identity
	-- Resolve the rig's torso pivot so head and shoulders follow `pose.torso` hierarchically
	-- (preventing floating detached arms/heads during crouches, twists, leaps, and recoil).
	local torsoPivot = CFrame.identity
	for _, entry in ipairs(joints) do
		if entry.group == "torso" then
			torsoPivot = entry.restC0
			break
		end
	end
	local torsoShift = torsoPivot * pose.torso * torsoPivot:Inverse()
	local hipDrop = CFrame.new(0, pose.torso.Position.Y * 0.45, 0)

	for _, entry in ipairs(joints) do
		local delta = (pose :: any)[entry.group]
		if delta and entry.motor.Parent then
			if entry.group == "torso" then
				entry.motor.C0 = rootDelta * entry.restC0 * delta
			elseif entry.group == "head" or entry.group == "leftArm" or entry.group == "rightArm" then
				entry.motor.C0 = rootDelta * torsoShift * entry.restC0 * delta
			else
				entry.motor.C0 = rootDelta * hipDrop * entry.restC0 * delta
			end
		end
	end
end

local function computeBoneRestRot(bone: Bone): CFrame
	-- Walk static Bone.CFrame chain (never Bone.Transform) so rest orientation stays exact even
	-- if Bones replicate lazily out of order mid-animation.
	local acc = CFrame.identity
	local cur: Instance? = bone
	while cur and cur:IsA("Bone") do
		acc = cur.CFrame * acc
		cur = cur.Parent
	end
	return acc.Rotation
end

local function collectBones(model: Model): { BoneEntry }
	local entries: { BoneEntry } = {}
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("Bone") then
			local restRot = computeBoneRestRot(desc)
			table.insert(entries, {
				bone = desc,
				name = desc.Name,
				restRot = restRot,
				restRotInv = restRot:Inverse(),
			})
		end
	end
	return entries
end

local function registerBone(rig: Rig, inst: Instance)
	if not inst:IsA("Bone") or rig.seenBones[inst] then
		return
	end
	rig.seenBones[inst] = true
	local restRot = computeBoneRestRot(inst)
	table.insert(rig.bones, {
		bone = inst,
		name = inst.Name,
		restRot = restRot,
		restRotInv = restRot:Inverse(),
	})
end

local function applyBonePose(bones: { BoneEntry }, pose: GothicRig.BonePose, boneScale: number)
	for _, entry in ipairs(bones) do
		local delta = pose[entry.name]
		if delta and entry.bone.Parent then
			if boneScale ~= 1 and delta.Position.Magnitude > 1e-5 then
				delta = CFrame.new(delta.Position * boneScale) * delta.Rotation
			end
			entry.bone.Transform = entry.restRotInv * delta * entry.restRot
		end
	end
end

local function registerMotor(model: Model, body: BasePart, rig: Rig, child: Instance)
	if not child:IsA("Motor6D") or rig.seenMotors[child] then
		return
	end
	if not child.Part0 then
		child.Part0 = body
	end
	if not child.Part1 and child.Name:sub(1, 6) == "Joint_" then
		local target = model:FindFirstChild(child.Name:sub(7))
		if target and target:IsA("BasePart") then
			child.Part1 = target
		end
	end
	local group = child:GetAttribute("Group")
	if type(group) == "string" and child.Part1 then
		rig.seenMotors[child] = true
		table.insert(rig.joints, {
			motor = child,
			restC0 = child.C0,
			group = group,
		})
	end
end

local function makeVfxPart(
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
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
	p.Parent = getCorpseFolder()
	return p
end

-- Spawns a silky, hollow expanding 3D ring built from overlapping smooth tapered ellipsoids
-- (zero flat solid neon pancake cylinders).
local function spawnSmoothShockRing(spec: SmoothShockRingSpec)
	local count = spec.segCount or 14
	local thick = spec.thickness or 0.58
	local startR = math.max(spec.startRadius, 1.0)
	local endR = math.max(spec.endRadius, startR + 1.0)
	local startChord = (2 * math.pi * startR) / count * 1.42
	local endChord = (2 * math.pi * endR) / count * 1.42
	local base = Vector3.new(spec.origin.X, math.max(spec.origin.Y, 0.28), spec.origin.Z)

	for i = 1, count do
		local angle = (i / count) * math.pi * 2
		local cosA, sinA = math.cos(angle), math.sin(angle)
		local dir = Vector3.new(cosA, 0, sinA)
		local tangent = Vector3.new(-sinA, 0, cosA)
		local pStart = base + dir * startR
		local pEnd = base + dir * endR
		local seg = makeVfxPart("SmoothShockRim", spec.color, Enum.Material.Neon, nil, 0.14)
		seg.Size = Vector3.new(thick, thick * 0.62, startChord)
		seg.CFrame = CFrame.lookAt(pStart, pStart + tangent)
		TweenService:Create(seg, TweenInfo.new(spec.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(thick * 0.45, thick * 0.36, endChord),
			CFrame = CFrame.lookAt(pEnd, pEnd + tangent),
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, spec.duration + 0.06)
	end
end

local function positionSegment(part: Part, p0: Vector3, p1: Vector3, thickness: number)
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

local function destroyPartList(list: { any }?)
	if not list then
		return
	end
	for _, p in ipairs(list) do
		if p.Parent then
			p:Destroy()
		end
	end
end

local function ensureRigPart(
	rig: Rig,
	field: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local existing = (rig :: any)[field]
	if existing and existing.Parent then
		return existing
	end
	local part = makeVfxPart(name, color, material, shape, transparency);
	(rig :: any)[field] = part
	return part
end

local function clearRigPart(rig: Rig, field: string)
	local inst = (rig :: any)[field]
	if inst then
		if inst.Parent then
			inst:Destroy()
		end
		(rig :: any)[field] = nil
	end
end

local function clearRigPartList(rig: Rig, field: string)
	local list = (rig :: any)[field]
	if list then
		destroyPartList(list);
		(rig :: any)[field] = nil
	end
end

local function detachToxicPool(source: BasePart)
	local pool = toxicPools[source]
	if not pool then
		return
	end
	toxicPools[source] = nil
	destroyPartList(pool.swirls)
	destroyPartList(pool.rimSegs)
	for _, b in ipairs(pool.bubbles) do
		if b.part.Parent then
			b.part:Destroy()
		end
	end
	if pool.anchor.Parent then
		pool.anchor:Destroy()
	end
end

local function attachToxicPool(source: BasePart)
	if toxicPools[source] then
		return
	end
	local radAttr = source:GetAttribute("HazardRadius")
	local radius = if type(radAttr) == "number" and radAttr > 0 then radAttr else (source.Size.X * 0.5)
	local center = Vector3.new(source.Position.X, 0.25, source.Position.Z)

	local anchor =
		makeVfxPart("ToxicPoolVaporAnchor", Color3.fromRGB(115, 255, 65), Enum.Material.SmoothPlastic, nil, 1, false)
	anchor.Size = Vector3.new(radius * 1.45, 0.2, radius * 1.45)
	anchor.CFrame = CFrame.new(center)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(165, 255, 70)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(82, 225, 45)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(28, 90, 22)),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(0.45, 1.55),
		NumberSequenceKeypoint.new(1, 2.2),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.82),
		NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.9, 1.5)
	emitter.Rate = 16
	emitter.Speed = NumberRange.new(2.2, 4.8)
	emitter.SpreadAngle = Vector2.new(22, 22)
	emitter.RotSpeed = NumberRange.new(-45, 45)
	emitter.LightEmission = 0.55
	emitter.Enabled = source:GetAttribute("HazardActive") == true
	emitter.Parent = anchor

	-- Organic swirling acid currents rotating across the sludge surface.
	local swirls: { Part } = {}
	for i = 1, 6 do
		local c = if i % 2 == 0 then Color3.fromRGB(150, 255, 62) else Color3.fromRGB(72, 210, 38)
		local p = makeVfxPart(`ToxicSwirl_{i}`, c, Enum.Material.Neon, nil, 1)
		p.Size = Vector3.new(radius * 0.65, 0.12, 0.6)
		table.insert(swirls, p)
	end

	-- Bubbling outer edge slime ring segments undulating around the puddle perimeter.
	local rimSegs: { Part } = {}
	for i = 1, 10 do
		local p = makeVfxPart(`ToxicRim_{i}`, Color3.fromRGB(130, 255, 55), Enum.Material.Neon, nil, 1)
		table.insert(rimSegs, p)
	end

	-- Rising & popping translucent toxic acid bubbles across the puddle.
	local bubbles: { ToxicBubble } = {}
	for i = 1, 9 do
		local c = if i % 3 == 0 then Color3.fromRGB(210, 255, 115) else Color3.fromRGB(135, 255, 58)
		local bPart = makeVfxPart(`ToxicBubble_{i}`, c, Enum.Material.Neon, Enum.PartType.Ball, 1)
		table.insert(bubbles, {
			part = bPart,
			angle = (i / 9) * math.pi * 2 + math.random() * 0.5,
			distFrac = 0.14 + math.random() * 0.72,
			speed = 0.85 + math.random() * 0.75,
			phase = math.random(),
			maxSize = 0.75 + math.random() * 0.85,
			maxRise = 1.1 + math.random() * 1.4,
		})
	end

	toxicPools[source] = {
		source = source,
		radius = radius,
		anchor = anchor,
		swirls = swirls,
		rimSegs = rimSegs,
		bubbles = bubbles,
		emitter = emitter,
	}
end

local function spawnToxicSplash(origin: Vector3, radius: number)
	local base = Vector3.new(origin.X, 0.35, origin.Z)
	-- Expanding hollow toxic splash rim (12 smooth arc segments).
	local segCount = 12
	local arcLen = (2 * math.pi * radius) / segCount * 1.34
	for i = 1, segCount do
		local angle = (i / segCount) * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local seg = makeVfxPart("ToxicSplashRim", Color3.fromRGB(165, 255, 65), Enum.Material.Neon, nil, 0.15)
		local startPos = base + dir * 1.5
		local endPos = base + dir * (radius * 1.02)
		seg.Size = Vector3.new(0.72, 0.34, 1.45)
		seg.CFrame = CFrame.lookAt(startPos, startPos + tangent)
		TweenService:Create(seg, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.42, 0.14, arcLen),
			CFrame = CFrame.lookAt(endPos, endPos + tangent),
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, 0.38)
	end

	-- 10 flying neon-green acid droplets arcing upward and splashing back into the pool.
	local t = os.clock()
	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + (math.random() - 0.5) * 0.4
		local spd = (0.65 + math.random() * 0.75) * radius * 1.45
		local up = 13 + math.random() * 10
		local drop = makeVfxPart(
			"ToxicDroplet",
			if i % 2 == 0 then Color3.fromRGB(195, 255, 85) else Color3.fromRGB(110, 245, 48),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.1
		)
		local sz = 0.55 + math.random() * 0.55
		drop.Size = Vector3.one * sz
		drop.Position = base + Vector3.new(0, 0.5, 0)
		table.insert(ballistics, {
			part = drop,
			velocity = Vector3.new(math.cos(angle) * spd, up, math.sin(angle) * spd),
			gravity = 42,
			startedAt = t,
			duration = 0.45 + math.random() * 0.25,
			baseSize = Vector3.one * sz,
			stretch = false,
		})
	end
end

-- Multi-layered cinematic explosion for Detonante (`exploder`): blinding core flash + dynamic
-- light + fireball puffs + billowing dark smoke clouds + hollow ground shockwave rim + flying
-- incandescent shrapnel arcs + rising ember ash burst.
local function spawnExplosion(origin: Vector3, blastRadius: number, accentColor: Color3?)
	local center = Vector3.new(origin.X, math.max(origin.Y, 1.4), origin.Z)
	local floorBase = Vector3.new(origin.X, 0.32, origin.Z)
	local hotColor = accentColor or Color3.fromRGB(255, 118, 36)
	local t = os.clock()

	-- 1. Blinding white-gold detonation core + brief arena PointLight flash.
	local core =
		makeVfxPart("ExploderCoreFlash", Color3.fromRGB(255, 250, 215), Enum.Material.Neon, Enum.PartType.Ball, 0.0)
	core.Size = Vector3.one * 2.2
	core.Position = center
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 168, 62)
	light.Range = math.max(blastRadius * 2.6, 36)
	light.Brightness = 5.5
	light.Shadows = false
	light.Parent = core
	TweenService:Create(core, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * (blastRadius * 1.15),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
	}):Play()
	Debris:AddItem(core, 0.3)

	-- 2. Staggered inner fiery fireball puffs expanding rapidly outward.
	for i = 1, 4 do
		local a = (i / 4) * math.pi * 2 + math.random() * 0.8
		local rOff = blastRadius * (0.18 + math.random() * 0.2)
		local startPos = center + Vector3.new(math.cos(a) * 1.2, (math.random() - 0.3) * 1.4, math.sin(a) * 1.2)
		local endPos = center + Vector3.new(math.cos(a) * rOff, 2.2 + math.random() * 2.8, math.sin(a) * rOff)
		local puff = makeVfxPart(
			"ExploderFireball",
			if i % 2 == 0 then Color3.fromRGB(255, 175, 45) else hotColor,
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.12
		)
		puff.Size = Vector3.one * (blastRadius * 0.26)
		puff.Position = startPos
		local targetDiam = blastRadius * (0.68 + math.random() * 0.32)
		local dur = 0.32 + math.random() * 0.16
		TweenService:Create(puff, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.one * targetDiam,
			Position = endPos,
			Color = Color3.fromRGB(165, 42, 16),
			Transparency = 1,
		}):Play()
		Debris:AddItem(puff, dur + 0.06)
	end

	-- 3. Billowing dark smoke clouds rolling outward and rising from the blast.
	for i = 1, 7 do
		local a = (i / 7) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local rEnd = blastRadius * (0.42 + math.random() * 0.36)
		local startPos = floorBase + Vector3.new(math.cos(a) * 1.5, 0.8, math.sin(a) * 1.5)
		local endPos = floorBase + Vector3.new(math.cos(a) * rEnd, 3.8 + math.random() * 4.5, math.sin(a) * rEnd)
		local smoke = makeVfxPart(
			"ExploderSmoke",
			if i % 3 == 0 then Color3.fromRGB(95, 52, 34) else Color3.fromRGB(48, 44, 48),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			0.22
		)
		smoke.Size = Vector3.one * (blastRadius * 0.22)
		smoke.Position = startPos
		local targetDiam = blastRadius * (0.55 + math.random() * 0.35)
		local dur = 0.52 + math.random() * 0.32
		TweenService:Create(smoke, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.one * targetDiam,
			Position = endPos,
			Color = Color3.fromRGB(26, 26, 30),
			Transparency = 1,
		}):Play()
		Debris:AddItem(smoke, dur + 0.08)
	end

	-- 4. Hollow smooth segmented ground shockwave ring racing across the floor to blastRadius.
	local segCount = 14
	local segWidth = (2 * math.pi * blastRadius) / segCount * 1.38
	for i = 1, segCount do
		local angle = (i / segCount) * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
		local startPos = floorBase + dir * 1.4
		local endPos = floorBase + dir * blastRadius
		local rim = makeVfxPart("ExploderShockRim", Color3.fromRGB(255, 195, 72), Enum.Material.Neon, nil, 0.1)
		rim.Size = Vector3.new(0.85, 0.48, 1.55)
		rim.CFrame = CFrame.lookAt(startPos, startPos + tangent)
		TweenService:Create(rim, TweenInfo.new(0.34, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.48, 0.16, segWidth),
			CFrame = CFrame.lookAt(endPos, endPos + tangent),
			Color = Color3.fromRGB(255, 72, 28),
			Transparency = 1,
		}):Play()
		Debris:AddItem(rim, 0.4)
	end

	-- 5. 12 incandescent flying shrapnel / spark streaks launched in 3D ballistic arcs.
	for i = 1, 12 do
		local angle = (i / 12) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local horizSpeed = (1.6 + math.random() * 1.8) * math.max(blastRadius, 10)
		local upSpeed = 16 + math.random() * 20
		local spark = makeVfxPart(
			"ExploderShrapnel",
			if i % 2 == 0 then Color3.fromRGB(255, 240, 140) else Color3.fromRGB(255, 115, 35),
			Enum.Material.Neon,
			nil,
			0.05
		)
		local baseSz = Vector3.new(0.28, 0.28, 1.55)
		spark.Size = baseSz
		spark.Position = center
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(math.cos(angle) * horizSpeed, upSpeed, math.sin(angle) * horizSpeed),
			gravity = 56,
			startedAt = t,
			duration = 0.42 + math.random() * 0.3,
			baseSize = baseSz,
			stretch = true,
		})
	end

	-- 6. One-shot rising glowing ember & ash burst.
	local emitterHost = makeVfxPart("ExploderEmberHost", hotColor, Enum.Material.SmoothPlastic, nil, 1, false)
	emitterHost.Size = Vector3.new(2, 1, 2)
	emitterHost.Position = center
	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 140)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 110, 32)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 36, 40)),
	})
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	embers.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	embers.Lifetime = NumberRange.new(0.45, 0.9)
	embers.Speed = NumberRange.new(10, 26)
	embers.SpreadAngle = Vector2.new(85, 85)
	embers.Acceleration = Vector3.new(0, -18, 0)
	embers.LightEmission = 0.85
	embers.Enabled = false
	embers.Parent = emitterHost
	embers:Emit(22)
	Debris:AddItem(emitterHost, 1.1)
end

local function ensurePhantomTrails(rig: Rig)
	if rig.phantomBodyTrail and rig.phantomBodyTrail.Parent then
		return
	end
	local attachments: { Attachment } = {}

	-- 1. Continuous speed ribbon behind the body tracing every Paso Fantasma zigzag hop.
	local a0 = Instance.new("Attachment")
	a0.Name = "PhantomBodyTrailTop"
	a0.Position = Vector3.new(0, 1.45, 0)
	a0.Parent = rig.body
	local a1 = Instance.new("Attachment")
	a1.Name = "PhantomBodyTrailBot"
	a1.Position = Vector3.new(0, -0.85, 0)
	a1.Parent = rig.body
	table.insert(attachments, a0)
	table.insert(attachments, a1)

	local bodyTrail = Instance.new("Trail")
	bodyTrail.Name = "PhantomBodyRibbon"
	bodyTrail.Attachment0 = a0
	bodyTrail.Attachment1 = a1
	bodyTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 252, 255)),
		ColorSequenceKeypoint.new(0.28, Color3.fromRGB(65, 240, 255)),
		ColorSequenceKeypoint.new(0.7, Color3.fromRGB(185, 78, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(70, 25, 145)),
	})
	bodyTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.45, 0.34),
		NumberSequenceKeypoint.new(1, 1),
	})
	bodyTrail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.65),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	bodyTrail.Lifetime = 0.36
	bodyTrail.MinLength = 0.08
	bodyTrail.LightEmission = 0.92
	bodyTrail.FaceCamera = false
	bodyTrail.Enabled = false
	bodyTrail.Parent = rig.body
	rig.phantomBodyTrail = bodyTrail

	-- 2. Razor-sharp sword-blade ribbon attached along the single sword (`BladeBody` -> `BladeTip`,
	-- or directly along the skinned `Sword` Bone for the single-mesh Gothic Sentinel).
	local bladeBody = rig.model:FindFirstChild("BladeBody")
	local bladeTip = rig.model:FindFirstChild("BladeTip")
	local swordBone = rig.model:FindFirstChild("Sword", true)
	if bladeBody and bladeBody:IsA("BasePart") then
		local b0 = Instance.new("Attachment")
		b0.Name = "PhantomBladeTrailHilt"
		b0.Position = Vector3.new(0, 0, 0.65)
		b0.Parent = bladeBody
		local b1 = Instance.new("Attachment")
		b1.Name = "PhantomBladeTrailTip"
		if bladeTip and bladeTip:IsA("BasePart") then
			b1.Position = Vector3.new(0, 0, -0.35)
			b1.Parent = bladeTip
		else
			b1.Position = Vector3.new(0, 0, -1.6)
			b1.Parent = bladeBody
		end
		table.insert(attachments, b0)
		table.insert(attachments, b1)

		local bladeTrail = Instance.new("Trail")
		bladeTrail.Name = "PhantomBladeRibbon"
		bladeTrail.Attachment0 = b0
		bladeTrail.Attachment1 = b1
		bladeTrail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(75, 245, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 65, 255)),
		})
		bladeTrail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.02),
			NumberSequenceKeypoint.new(0.55, 0.38),
			NumberSequenceKeypoint.new(1, 1),
		})
		bladeTrail.Lifetime = 0.28
		bladeTrail.MinLength = 0.05
		bladeTrail.LightEmission = 1
		bladeTrail.Enabled = false
		bladeTrail.Parent = bladeBody
		rig.phantomBladeTrail = bladeTrail
	elseif swordBone and swordBone:IsA("Bone") then
		local bs = rig.boneScale
		local b0 = Instance.new("Attachment")
		b0.Name = "PhantomBladeTrailHilt"
		b0.Position = Vector3.new(0, 0.2 * bs, -0.2 * bs)
		b0.Parent = swordBone
		local b1 = Instance.new("Attachment")
		b1.Name = "PhantomBladeTrailTip"
		b1.Position = Vector3.new(0, 1.85 * bs, -2.55 * bs)
		b1.Parent = swordBone
		table.insert(attachments, b0)
		table.insert(attachments, b1)

		local bladeTrail = Instance.new("Trail")
		bladeTrail.Name = "PhantomBladeRibbon"
		bladeTrail.Attachment0 = b0
		bladeTrail.Attachment1 = b1
		bladeTrail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 210)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 72, 48)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 35, 190)),
		})
		bladeTrail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.02),
			NumberSequenceKeypoint.new(0.55, 0.38),
			NumberSequenceKeypoint.new(1, 1),
		})
		bladeTrail.Lifetime = 0.28
		bladeTrail.MinLength = 0.05
		bladeTrail.LightEmission = 1
		bladeTrail.Enabled = false
		bladeTrail.Parent = rig.body
		rig.phantomBladeTrail = bladeTrail
	end

	rig.phantomTrailAttachments = attachments
end

-- Dramatic curved cyan-white crescent slash arc spawned when Paso Fantasma executes its
-- hyper-speed ambush finisher cut.
local function spawnPhantomSlash(origin: Vector3, facing: Vector3)
	local dir = Vector3.new(facing.X, 0, facing.Z)
	if dir.Magnitude < 1e-3 then
		dir = Vector3.new(0, 0, -1)
	else
		dir = dir.Unit
	end
	local baseAngle = math.atan2(dir.Z, dir.X)
	local center = Vector3.new(origin.X, math.max(origin.Y, 2.2), origin.Z)
	local segCount = 8
	local totalArc = math.rad(152)
	local startRadius = 4.6
	local endRadius = 6.4

	for i = 1, segCount do
		local frac0 = (i - 1) / segCount
		local frac1 = i / segCount
		local midFrac = (frac0 + frac1) * 0.5
		local a0 = baseAngle - totalArc * 0.5 + frac0 * totalArc
		local a1 = baseAngle - totalArc * 0.5 + frac1 * totalArc

		local taper = math.sin(midFrac * math.pi)
		local yTilt = (midFrac - 0.5) * 1.35
		local p0 = center + Vector3.new(math.cos(a0) * startRadius, yTilt, math.sin(a0) * startRadius)
		local p1 = center + Vector3.new(math.cos(a1) * startRadius, yTilt, math.sin(a1) * startRadius)
		local midStart = (p0 + p1) * 0.5
		local chordStart = (p1 - p0).Magnitude

		local e0 = center + Vector3.new(math.cos(a0) * endRadius, yTilt * 1.25, math.sin(a0) * endRadius)
		local e1 = center + Vector3.new(math.cos(a1) * endRadius, yTilt * 1.25, math.sin(a1) * endRadius)
		local midEnd = (e0 + e1) * 0.5
		local chordEnd = (e1 - e0).Magnitude

		local color = if midFrac > 0.35 and midFrac < 0.72
			then Color3.fromRGB(230, 254, 255)
			else Color3.fromRGB(70, 238, 255)
		local seg = makeVfxPart("PhantomSlashArc", color, Enum.Material.Neon, nil, 0.05)
		seg.Size = Vector3.new(1.55 * math.max(taper, 0.25), 0.24, math.max(chordStart * 1.38, 0.55))
		seg.CFrame = CFrame.lookAt(midStart, p1) * CFrame.Angles(0, 0, math.rad(-14))
		TweenService:Create(seg, TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.35 * math.max(taper, 0.2), 0.1, math.max(chordEnd * 1.38, 0.55)),
			CFrame = CFrame.lookAt(midEnd, e1) * CFrame.Angles(0, 0, math.rad(-14)),
			Color = Color3.fromRGB(165, 72, 255),
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, 0.34)
	end

	-- Bright cyan-white spark streaks radiating from the cut.
	local t = os.clock()
	for i = 1, 6 do
		local a = baseAngle + ((i - 3.5) / 3.5) * (totalArc * 0.45)
		local spd = 22 + math.random() * 14
		local spark = makeVfxPart(
			"PhantomSlashSpark",
			if i % 2 == 0 then Color3.fromRGB(255, 245, 160) else Color3.fromRGB(75, 245, 255),
			Enum.Material.Neon,
			nil,
			0.08
		)
		local baseSz = Vector3.new(0.18, 0.18, 1.35)
		spark.Size = baseSz
		spark.Position = center + Vector3.new(math.cos(a) * 3.8, 0.2, math.sin(a) * 3.8)
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(math.cos(a) * spd, 7 + math.random() * 7, math.sin(a) * spd),
			gravity = 38,
			startedAt = t,
			duration = 0.28 + math.random() * 0.14,
			baseSize = baseSz,
			stretch = true,
		})
	end
end

local function detachEnemy(inst: Instance)
	if inst:IsA("BasePart") then
		detachToxicPool(inst)
		return
	end
	if not inst:IsA("Model") then
		return
	end
	local rig = rigs[inst]
	if rig then
		for _, field in ipairs(RIG_SINGLE_VFX_FIELDS) do
			clearRigPart(rig, field)
		end
		for _, field in ipairs(RIG_LIST_VFX_FIELDS) do
			clearRigPartList(rig, field)
		end
		for _, conn in ipairs(rig.connections) do
			conn:Disconnect()
		end
		rigs[inst] = nil
	end
end

local function attachEnemy(inst: Instance)
	if inst:IsA("BasePart") and (inst.Name == "AreaHazardOuter" or inst:GetAttribute("HazardZone") == true) then
		attachToxicPool(inst)
		return
	end
	if not inst:IsA("Model") or rigs[inst] then
		return
	end
	-- Descendants (`Body` and its Motor6D joints) can finish replicating after `ChildAdded` fires
	-- on the client (CLAUDE.md), so wait briefly for `Body` and subscribe to late-arriving joints.
	task.spawn(function()
		local body = inst:WaitForChild("Body", 5)
		if not body or not body:IsA("BasePart") or not inst.Parent or rigs[inst] then
			return
		end
		local kindAttr = inst:GetAttribute("Kind")
		local weaponAttr = inst:GetAttribute("Weapon")
		local scaleAttr = inst:GetAttribute("BoneScale")
		local gothic = GothicRig.profile(inst:GetAttribute("SkinnedRig"))
		local rig: Rig = {
			model = inst,
			body = body,
			kind = if type(kindAttr) == "string" then kindAttr else inst.Name,
			weapon = if type(weaponAttr) == "string" then weaponAttr else "sword",
			joints = {},
			seenMotors = {},
			bones = {},
			seenBones = {},
			boneScale = if type(scaleAttr) == "number" and scaleAttr > 0 then scaleAttr else 1,
			gothic = gothic,
			currentBonePose = if gothic then GothicRig.neutral(gothic) else {},
			boneIdleTime = math.random() * 2,
			boneWalkCycles = math.random(),
			lastWindupPhase = nil,
			connections = {},
			lastPos = body.Position,
			walkPhase = math.random() * math.pi * 2,
			speedFactor = 0,
			currentPose = EnemyAnim.neutral(),
			strikeStartedAt = -math.huge,
			fireStartedAt = -math.huge,
			lastHitCount = 0,
			hitstunStartedAt = -math.huge,
			spinRing = nil,
			spinTrails = nil,
			spinSparks = nil,
			spinRimSegs = nil,
			beamGuide = nil,
			beamOrb = nil,
			parryGlint = nil,
			slamOuter = nil,
			slamInner = nil,
			bossConeArc = nil,
			bossLeapOuter = nil,
			bossLeapInner = nil,
			bossNovaRing = nil,
			alertGui = nil,
			stunOrbs = nil,
			contactAura = nil,
			contactArcs = nil,
			contactBolts = nil,
			contactSparks = nil,
			contactRingSegs = nil,
			contactLight = nil,
			nextBoltReseedAt = 0,
			boltSeeds = {},
			bossSweepBeam = nil,
			bossDashLine = nil,
			phantomBodyTrail = nil,
			phantomBladeTrail = nil,
			phantomTrailAttachments = nil,
			lastAfterimageAt = 0,
			afterimageIndex = 0,
		}
		for _, child in ipairs(body:GetChildren()) do
			registerMotor(inst, body, rig, child)
		end
		for _, desc in ipairs(inst:GetDescendants()) do
			if desc:IsA("Bone") then
				registerBone(rig, desc)
			end
		end
		table.insert(
			rig.connections,
			body.ChildAdded:Connect(function(child)
				registerMotor(inst, body, rig, child)
			end)
		)
		table.insert(
			rig.connections,
			inst.DescendantAdded:Connect(function(desc)
				if desc:IsA("Bone") then
					registerBone(rig, desc)
				end
			end)
		)
		table.insert(
			rig.connections,
			inst:GetAttributeChangedSignal("Weapon"):Connect(function()
				local nextWeapon = inst:GetAttribute("Weapon")
				if type(nextWeapon) == "string" then
					rig.weapon = nextWeapon
				end
			end)
		)
		rigs[inst] = rig
	end)
end

-- Overhead yellow warning triangle with exclamation mark (`!`) shown above the head of grabbers
-- and single-sword Paso Fantasma units when activating their abilities.
local function createAlertGui(body: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyAlertIcon"
	gui.Size = UDim2.fromOffset(56, 56)
	gui.StudsOffset = Vector3.new(0, body.Size.Y / 2 + 3.4, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = body
	gui.LightInfluence = 0

	local outline = Instance.new("TextLabel")
	outline.Name = "TriangleOutline"
	outline.AnchorPoint = Vector2.new(0.5, 0.5)
	outline.Position = UDim2.fromScale(0.5, 0.5)
	outline.Size = UDim2.fromScale(1, 1)
	outline.BackgroundTransparency = 1
	outline.Font = Enum.Font.GothamBold
	outline.Text = "▲"
	outline.TextSize = 54
	outline.TextColor3 = Color3.fromRGB(22, 24, 30)
	outline.ZIndex = 1
	outline.Parent = gui

	local fill = Instance.new("TextLabel")
	fill.Name = "TriangleFill"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.51)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundTransparency = 1
	fill.Font = Enum.Font.GothamBold
	fill.Text = "▲"
	fill.TextSize = 44
	fill.TextColor3 = Color3.fromRGB(255, 212, 38)
	fill.ZIndex = 2
	fill.Parent = gui

	local mark = Instance.new("TextLabel")
	mark.Name = "Exclamation"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.57)
	mark.Size = UDim2.fromScale(0.6, 0.6)
	mark.BackgroundTransparency = 1
	mark.Font = Enum.Font.GothamBlack
	mark.Text = "!"
	mark.TextSize = 24
	mark.TextColor3 = Color3.fromRGB(20, 22, 28)
	mark.ZIndex = 3
	mark.Parent = gui

	gui.Parent = body
	return gui
end

local PHANTOM_STEP_COLORS = {
	Color3.fromRGB(55, 235, 255),
	Color3.fromRGB(85, 255, 145),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(255, 65, 190),
}

-- Spawns a Paso Fantasma (Phantom Step) neon afterimage silhouette of the enemy's current pose in
-- `_EnemyCorpses` so target-locking never selects afterimages.
local function spawnPhantomStepGhost(model: Model, tint: Color3)
	local ghost = Instance.new("Model")
	ghost.Name = "PhantomStepGhost"
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Transparency < 0.95 then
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
			copy.Transparency = 0.42
			copy.CFrame = desc.CFrame
			copy.Parent = ghost
			TweenService
				:Create(
					copy,
					TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Transparency = 1 }
				)
				:Play()
		end
	end
	ghost.Parent = getCorpseFolder()
	Debris:AddItem(ghost, 0.36)
end

-- Renders the heavy Mace seismic ground-slam shockwave: hollow smooth 3D shock rings +
-- translucent ForceField impact dome + tumbling rounded stone/ember floor debris.
local function spawnSlamShockwave(origin: Vector3, radius: number)
	local floorPos = Vector3.new(origin.X, 0.28, origin.Z)

	spawnSmoothShockRing({
		origin = floorPos,
		startRadius = 1.8,
		endRadius = radius,
		duration = 0.36,
		color = Color3.fromRGB(255, 145, 45),
		thickness = 0.65,
		segCount = 14,
	})
	spawnSmoothShockRing({
		origin = floorPos + Vector3.new(0, 0.08, 0),
		startRadius = 1.2,
		endRadius = radius * 0.62,
		duration = 0.26,
		color = Color3.fromRGB(255, 235, 160),
		thickness = 0.46,
		segCount = 12,
	})

	local dome =
		makeVfxPart("MaceSlamDome", Color3.fromRGB(255, 165, 60), Enum.Material.ForceField, Enum.PartType.Ball, 0.22)
	dome.Size = Vector3.one * 3.0
	dome.Position = floorPos + Vector3.new(0, 0.6, 0)
	TweenService:Create(
		dome,
		TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * (radius * 1.45), Transparency = 1 }
	):Play()
	Debris:AddItem(dome, 0.36)

	local chunkCount = 10
	for i = 1, chunkCount do
		local angle = (i / chunkCount) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dirX, dirZ = math.cos(angle), math.sin(angle)
		local rStart = 2.0 + math.random() * 1.5
		local rEnd = radius * (0.55 + math.random() * 0.42)
		local peakY = 2.4 + math.random() * 2.2
		local isEmber = i % 3 == 0
		local chunk = makeVfxPart(
			"MaceSlamDebris",
			if isEmber then Color3.fromRGB(255, 165, 55) else Color3.fromRGB(78, 82, 92),
			if isEmber then Enum.Material.Neon else Enum.Material.Concrete,
			nil,
			0,
			true
		)
		local s = 0.65 + math.random() * 0.65
		chunk.Size = Vector3.new(s, s * 0.78, s * 1.05)
		local startPos = Vector3.new(origin.X + dirX * rStart, 0.4, origin.Z + dirZ * rStart)
		local peakPos = Vector3.new(origin.X + dirX * (rEnd * 0.6), peakY, origin.Z + dirZ * (rEnd * 0.6))
		local endPos = Vector3.new(origin.X + dirX * rEnd, 0.25, origin.Z + dirZ * rEnd)
		chunk.CFrame = CFrame.new(startPos) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)

		local spinCf = CFrame.Angles(math.random() * 4, math.random() * 4, math.random() * 4)
		TweenService:Create(
			chunk,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(peakPos) * spinCf }
		):Play()
		task.delay(0.22, function()
			if chunk.Parent then
				TweenService:Create(
					chunk,
					TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ CFrame = CFrame.new(endPos) * spinCf * spinCf, Transparency = 1 }
				):Play()
			end
		end)
		Debris:AddItem(chunk, 0.54)
	end
end

-- Renders the devastating rail-beam discharge using smooth cylindrical plasma beams + hollow
-- smooth barrel shock rings + soft ForceField outer halo.
local function spawnBeamBlast(origin: Vector3, direction: Vector3, length: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 or length <= 0 then
		return
	end
	local unit = flat.Unit
	local mid = origin + unit * (length * 0.5)
	-- Roblox Cylinders extend along local +X; rotating +90 deg around Y aligns +X with forward (-Z).
	local cylOrient = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT

	local core =
		makeVfxPart("RailBeamCore", Color3.fromRGB(235, 252, 255), Enum.Material.Neon, Enum.PartType.Cylinder, 0)
	core.Size = Vector3.new(length, 1.85, 1.85)
	core.CFrame = cylOrient
	TweenService:Create(
		core,
		TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(length, 0.12, 0.12), Transparency = 1 }
	):Play()
	Debris:AddItem(core, 0.46)

	local outer = makeVfxPart(
		"RailBeamHalo",
		Color3.fromRGB(55, 215, 255),
		Enum.Material.ForceField,
		Enum.PartType.Cylinder,
		0.16
	)
	outer.Size = Vector3.new(length, 4.0, 4.0)
	outer.CFrame = cylOrient
	TweenService:Create(
		outer,
		TweenInfo.new(0.44, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(length, 6.2, 6.2), Transparency = 1 }
	):Play()
	Debris:AddItem(outer, 0.48)

	-- Twin hollow smooth plasma shock-rings expanding perpendicular to the rail-beam muzzle.
	local basis = CFrame.lookAt(origin, origin + unit)
	for i = 1, 2 do
		local ringStart = origin + unit * (2.5 + i * 3.5)
		local ringEnd = ringStart + unit * (6 + i * 4)
		local segCount = 10
		local r0 = 1.1
		local r1 = 3.2 + i * 0.9
		local col = if i == 1 then Color3.fromRGB(200, 250, 255) else Color3.fromRGB(70, 225, 255)
		for k = 1, segCount do
			local a = (k / segCount) * math.pi * 2
			local radVec = basis.RightVector * math.cos(a) + basis.UpVector * math.sin(a)
			local tanVec = -basis.RightVector * math.sin(a) + basis.UpVector * math.cos(a)
			local p0 = ringStart + radVec * r0
			local p1 = ringEnd + radVec * r1
			local seg = makeVfxPart("RailBeamRing", col, Enum.Material.Neon, nil, 0.18)
			seg.Size = Vector3.new(0.28, 0.28, (2 * math.pi * r0) / segCount * 1.4)
			seg.CFrame = CFrame.lookAt(p0, p0 + tanVec)
			TweenService:Create(seg, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.14, 0.14, (2 * math.pi * r1) / segCount * 1.4),
				CFrame = CFrame.lookAt(p1, p1 + tanVec),
				Transparency = 1,
			}):Play()
			Debris:AddItem(seg, 0.36)
		end
	end

	local flash =
		makeVfxPart("RailBeamMuzzle", Color3.fromRGB(160, 240, 255), Enum.Material.Neon, Enum.PartType.Ball, 0.12)
	flash.Size = Vector3.one * 3.2
	flash.Position = origin + unit * 2
	TweenService:Create(
		flash,
		TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 7.0, Transparency = 1 }
	):Play()
	Debris:AddItem(flash, 0.32)
end

local function spawnDeathCollapse(modelName: string, cframe: CFrame)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if not template or not template:IsA("Model") then
		return
	end
	local clone = template:Clone()
	local body = clone.PrimaryPart or clone:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		clone:Destroy()
		return
	end
	clone.PrimaryPart = body
	body.CFrame = cframe
	clone.Parent = getCorpseFolder()

	local joints = collectJoints(clone, body)
	local bones = collectBones(clone)
	local parts: { { part: BasePart, baseTransparency: number } } = {}
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			-- Extinguish glowing visors/blades on death so fallen units read immediately as defeated.
			if desc.Material == Enum.Material.Neon then
				desc.Material = Enum.Material.SmoothPlastic
				desc.Color = Color3.fromRGB(70, 35, 35)
			end
			local sa = desc:FindFirstChildWhichIsA("SurfaceAppearance")
			if sa then
				sa.Color = Color3.fromRGB(120, 100, 100)
			end
			table.insert(parts, { part = desc, baseTransparency = desc.Transparency })
		end
	end

	local deathScaleAttr = clone:GetAttribute("BoneScale")
	local deathGothic = GothicRig.profile(clone:GetAttribute("SkinnedRig"))
	table.insert(deaths, {
		model = clone,
		body = body,
		baseCFrame = cframe,
		joints = joints,
		bones = bones,
		gothic = deathGothic,
		boneScale = if type(deathScaleAttr) == "number" and deathScaleAttr > 0 then deathScaleAttr else 1,
		parts = parts,
		startedAt = os.clock(),
		duration = Config.ENEMY_DEATH_ANIM_SECONDS,
	})
end

local function resolveTargetPose(
	rig: Rig,
	phase: any,
	attackPose: any,
	phaseProgress: number,
	duration: any,
	hitCount: number,
	strikeElapsed: number,
	fireElapsed: number,
	isStunned: boolean,
	clock: number
): EnemyAnim.LimbPose
	if isStunned then
		return EnemyAnim.stunPose(clock)
	elseif phase == "bossPhaseShift" then
		return EnemyAnim.bossPhaseShiftPose(phaseProgress, clock)
	elseif phase == "holding" then
		return EnemyAnim.grabHoldPose(clock)
	elseif phase == "hitstun" then
		local stunDur = if type(duration) == "number" and duration > 0 then duration else Config.ENEMY_HITSTUN_LIGHT
		local stunU = math.clamp((clock - rig.hitstunStartedAt) / math.max(stunDur, 0.1), 0, 1)
		return EnemyAnim.hitstunPose(stunU, hitCount)
	elseif phase == "axeRetrieve" then
		return EnemyAnim.axeRetrievePose(rig.walkPhase)
	end

	-- Attack-specific poses (declared on `Config.ENEMY_ATTACKS` and replicated via `AttackPose`)
	-- take priority over recoil animations, except generic windups which yield to active strikes.
	local hasAttackPose = type(attackPose) == "string" and attackPose ~= ""
	local isGenericWindup = attackPose == "windup" or attackPose == "grabWindup"
	if hasAttackPose and not isGenericWindup then
		local evaluated = EnemyAnim.evaluateAttackPose(attackPose, phaseProgress, clock, rig.walkPhase, rig.weapon)
		if evaluated then
			return evaluated
		end
	end

	if strikeElapsed >= 0 and strikeElapsed < Config.ENEMY_STRIKE_ANIM_SECONDS then
		return EnemyAnim.strikePose(strikeElapsed / Config.ENEMY_STRIKE_ANIM_SECONDS, rig.weapon)
	elseif fireElapsed >= 0 and fireElapsed < Config.ENEMY_FIRE_ANIM_SECONDS then
		return EnemyAnim.firePose(fireElapsed / Config.ENEMY_FIRE_ANIM_SECONDS, rig.weapon)
	elseif hasAttackPose then
		local evaluated = EnemyAnim.evaluateAttackPose(attackPose, phaseProgress, clock, rig.walkPhase, rig.weapon)
		if evaluated then
			return evaluated
		end
	elseif phase == "windup" then
		if rig.kind == "grabber" then
			return EnemyAnim.grabWindupPose(phaseProgress)
		end
		return EnemyAnim.windupPose(phaseProgress, rig.weapon)
	end

	return EnemyAnim.walkPose(rig.walkPhase, rig.speedFactor, rig.weapon, rig.kind)
end

local function updateConcentricDiscs(
	rig: Rig,
	spec: ConcentricDiscSpec,
	centerX: number,
	centerZ: number,
	diameter: number,
	fillFrac: number,
	clock: number
)
	local outer = ensureRigPart(
		rig,
		spec.outerField,
		spec.outerName,
		spec.outerColor,
		Enum.Material.ForceField,
		nil,
		spec.outerBaseAlpha
	)
	outer.Size = Vector3.new(diameter, spec.outerThickness, diameter)
	outer.CFrame = CFrame.new(centerX, 0.16, centerZ)
	outer.Transparency = spec.outerBaseAlpha - spec.outerPulseAmp * math.abs(math.sin(clock * spec.outerPulseFreq))

	local inner = ensureRigPart(
		rig,
		spec.innerField,
		spec.innerName,
		spec.innerColor,
		Enum.Material.ForceField,
		nil,
		spec.innerBaseAlpha
	)
	local fillDiam = math.max(diameter * fillFrac, spec.innerMinDiam)
	inner.Size = Vector3.new(fillDiam, spec.innerThickness, fillDiam)
	inner.CFrame = CFrame.new(centerX, 0.22, centerZ)
	inner.Transparency = spec.innerBaseAlpha - spec.innerFillSlope * fillFrac
end

-- Client-only targeting laser line + growing muzzle charge orb while overcharging rail-beam.
local function updateBeamTelegraph(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	clock: number
)
	if phase ~= "beamCharge" then
		clearRigPart(rig, "beamGuide")
		clearRigPart(rig, "beamOrb")
		return
	end

	local dirAttr = model:GetAttribute("BeamDir")
	if typeof(dirAttr) ~= "Vector3" or dirAttr.Magnitude <= 1e-3 then
		return
	end

	local guide = ensureRigPart(
		rig,
		"beamGuide",
		"EnemyBeamGuide",
		Color3.fromRGB(90, 235, 255),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	local orb = ensureRigPart(
		rig,
		"beamOrb",
		"EnemyBeamChargeOrb",
		Color3.fromRGB(160, 245, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball,
		0.2
	)

	local unit = Vector3.new(dirAttr.X, 0, dirAttr.Z).Unit
	local rangeAttr = model:GetAttribute("BeamRange")
	local range = if type(rangeAttr) == "number" and rangeAttr > 0 then rangeAttr else 65
	local origin = Vector3.new(pos.X, 2.4, pos.Z)
	local locked = model:GetAttribute("BeamLocked") == true

	local mid = origin + unit * (range * 0.5)
	local thickness = if locked then 0.42 + 0.16 * math.abs(math.sin(clock * 36)) else 0.22 + phaseProgress * 0.2
	guide.Size = Vector3.new(range, thickness, thickness)
	guide.CFrame = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT
	guide.Color = if locked then Color3.fromRGB(255, 70, 70) else Color3.fromRGB(90, 235, 255)
	guide.Transparency = if locked then 0.08 else 0.34 - phaseProgress * 0.2

	local sz = 0.68 + phaseProgress * 1.45 + 0.2 * math.sin(clock * 28)
	orb.Size = Vector3.one * sz
	orb.Position = origin + unit * 3.8
	orb.Color = if locked then Color3.fromRGB(255, 120, 120) else Color3.fromRGB(160, 245, 255)
	orb.Transparency = 0.2
end

-- Client-only seismic ground danger zone while a heavy Mace enemy winds up its ground slam
-- (soft translucent ForceField ellipsoid dome instead of a harsh flat neon pancake).
local function updateSlamTelegraph(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	clock: number
)
	if phase ~= "slamWindup" then
		clearRigPart(rig, "slamOuter")
		clearRigPart(rig, "slamInner")
		return
	end

	local radiusAttr = model:GetAttribute("SlamRadius")
	local slamDiameter = (if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else 15.5) * 2
	updateConcentricDiscs(rig, SLAM_DISC_SPEC, pos.X, pos.Z, slamDiameter, phaseProgress, clock)
end

-- Dual-blade whirling sword-slash trails (2 opposing curved tapered crimson/white blade
-- ribbons + tangential metallic sparks + subtle slim perimeter edge dashes for hitbox read).
local function updateSpinTrails(rig: Rig, pos: Vector3, phase: any, clock: number)
	if phase ~= "spin" then
		clearRigPart(rig, "spinRing")
		clearRigPartList(rig, "spinTrails")
		clearRigPartList(rig, "spinSparks")
		clearRigPartList(rig, "spinRimSegs")
		return
	end

	local trails = rig.spinTrails
	if not trails then
		trails = {}
		for i = 1, 12 do
			local segIdx = ((i - 1) % 6) + 1
			local color = if segIdx == 1
				then Color3.fromRGB(255, 235, 245)
				elseif segIdx <= 3 then Color3.fromRGB(255, 58, 118)
				else Color3.fromRGB(185, 22, 72)
			table.insert(trails, makeVfxPart(`DualSpinTrail_{i}`, color, Enum.Material.Neon, nil, 0.1))
		end
		rig.spinTrails = trails
	end
	local sparks = rig.spinSparks
	if not sparks then
		sparks = {}
		for i = 1, 4 do
			local col = if i % 2 == 0 then Color3.fromRGB(255, 230, 145) else Color3.fromRGB(255, 110, 155)
			table.insert(sparks, makeVfxPart(`DualSpinSpark_{i}`, col, Enum.Material.Neon, nil, 0.15))
		end
		rig.spinSparks = sparks
	end
	local rimSegs = rig.spinRimSegs
	if not rimSegs then
		rimSegs = {}
		for i = 1, 10 do
			table.insert(
				rimSegs,
				makeVfxPart(`DualSpinRim_{i}`, Color3.fromRGB(255, 65, 110), Enum.Material.Neon, nil, 0.68)
			)
		end
		rig.spinRimSegs = rimSegs
	end

	local spinRadius = 7.4
	local baseAngle = clock * 19.5
	local segStep = math.rad(22)
	for bladeIdx = 0, 1 do
		local bladeBase = baseAngle + bladeIdx * math.pi
		local bladeY = pos.Y + (if bladeIdx == 0 then 0.25 else -0.25)
		local tiltDir = if bladeIdx == 0 then 1 else -1
		for seg = 1, 6 do
			local p = trails[bladeIdx * 6 + seg]
			if p and p.Parent then
				local a0 = bladeBase - (seg - 1) * segStep
				local a1 = bladeBase - seg * segStep
				local frac = (seg - 1) / 5
				local rOuter = spinRadius * (1.0 - frac * 0.16)
				local y0 = bladeY + math.sin(a0) * 0.45 * tiltDir
				local y1 = bladeY + math.sin(a1) * 0.45 * tiltDir
				local pt0 = Vector3.new(pos.X + math.cos(a0) * rOuter, y0, pos.Z + math.sin(a0) * rOuter)
				local pt1 = Vector3.new(pos.X + math.cos(a1) * rOuter, y1, pos.Z + math.sin(a1) * rOuter)
				local mid = (pt0 + pt1) * 0.5
				local chord = (pt1 - pt0).Magnitude
				local ribbonWidth = 1.65 * (1 - frac * 0.72)
				local ribbonHeight = 0.26 * (1 - frac * 0.55)
				p.Size = Vector3.new(ribbonWidth, ribbonHeight, math.max(chord * 1.38, 0.55))
				p.CFrame = CFrame.lookAt(mid, pt0) * CFrame.Angles(0, 0, math.rad(14 * tiltDir))
				p.Transparency = 0.08 + frac * 0.76
			end
		end
	end

	-- Tangential steel spark streaks spinning off the outer edge of the blades.
	for k, sp in ipairs(sparks) do
		if sp.Parent then
			local cycle = (clock * 3.8 + k * 0.25) % 1
			local a = baseAngle * 0.55 + k * (math.pi * 0.5) + cycle * 0.8
			local r = spinRadius * (0.88 + cycle * 0.32)
			local pt = Vector3.new(pos.X + math.cos(a) * r, pos.Y + (cycle - 0.5) * 1.2, pos.Z + math.sin(a) * r)
			local tangent = Vector3.new(-math.sin(a), 0.12, math.cos(a)).Unit
			sp.Size = Vector3.new(0.16, 0.16, 1.45 * (1 - cycle * 0.5))
			sp.CFrame = CFrame.lookAt(pt, pt + tangent)
			sp.Transparency = 0.15 + cycle * 0.82
		end
	end

	-- Subtle slim floor perimeter arcs (combined cleanly with blade trails so hitbox stays readable).
	local rimR = 7.75
	for k, seg in ipairs(rimSegs) do
		if seg.Parent then
			local a = -clock * 4.5 + (k / 10) * math.pi * 2
			local pt = Vector3.new(pos.X + math.cos(a) * rimR, 0.18, pos.Z + math.sin(a) * rimR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			seg.Size = Vector3.new(0.28, 0.1, 2.3)
			seg.CFrame = CFrame.lookAt(pt, pt + tangent)
			seg.Transparency = 0.58 + 0.14 * math.sin(clock * 18 + k)
		end
	end
end

-- Boss Oh / My / OhMyGon telegraphs: smooth tapered frontal cone rays, soft ForceField leap
-- landing zone, smooth 360 nova charge field, sweeping photonic laser beam, and dash guide line.
local function updateBossTelegraphs(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	clock: number
)
	if phase == "bossConeWindup" then
		local dirAttr = model:GetAttribute("BossConeDir")
		local coneRange = model:GetAttribute("BossConeRange")
		local coneArc = model:GetAttribute("BossConeArc")
		if typeof(dirAttr) == "Vector3" and dirAttr.Magnitude > 1e-3 then
			local dir = Vector3.new(dirAttr.X, 0, dirAttr.Z).Unit
			local range = if type(coneRange) == "number" then coneRange else 24
			local halfArc = math.rad((if type(coneArc) == "number" then coneArc else 115) * 0.5)
			local fan = rig.bossConeArc
			if not fan then
				fan = {}
				for i = 1, 5 do
					local color = if i == 1 or i == 5 then Color3.fromRGB(255, 70, 50) else Color3.fromRGB(255, 155, 50)
					table.insert(fan, makeVfxPart(`BossConeGuide_{i}`, color, Enum.Material.Neon, nil, 0.55))
				end
				rig.bossConeArc = fan
			end
			for i, ray in ipairs(fan) do
				if ray.Parent then
					local frac = (i - 1) / 4
					local theta = -halfArc + frac * (halfArc * 2)
					local c, s = math.cos(theta), math.sin(theta)
					local rayDir = Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
					local len = range * (0.45 + 0.55 * phaseProgress)
					local mid = Vector3.new(pos.X, 0.2, pos.Z) + rayDir * (len * 0.5)
					ray.Size = Vector3.new(if i == 1 or i == 5 then 0.62 else 1.5, 0.18, len)
					ray.CFrame = CFrame.lookAt(mid, mid + rayDir)
					ray.Transparency = 0.65 - 0.36 * phaseProgress
				end
			end
		end
	else
		clearRigPartList(rig, "bossConeArc")
	end

	local leapTarget = model:GetAttribute("BossLeapTarget")
	if (phase == "bossLeapWindup" or phase == "bossLeap") and typeof(leapTarget) == "Vector3" then
		local radiusAttr = model:GetAttribute("BossLeapRadius")
		local leapDiam = (if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else 18) * 2
		local fillFrac = if phase == "bossLeapWindup" then phaseProgress * 0.45 else 0.45 + phaseProgress * 0.55
		updateConcentricDiscs(rig, BOSS_LEAP_DISC_SPEC, leapTarget.X, leapTarget.Z, leapDiam, fillFrac, clock)
	else
		clearRigPart(rig, "bossLeapOuter")
		clearRigPart(rig, "bossLeapInner")
	end

	if phase == "bossNovaWindup" then
		local ring = ensureRigPart(
			rig,
			"bossNovaRing",
			"BossNovaCharge",
			Color3.fromRGB(220, 85, 255),
			Enum.Material.ForceField,
			nil,
			0.45
		)
		local diam = 14 + 14 * (1 - phaseProgress) + math.sin(clock * 28) * 0.8
		ring.Size = Vector3.new(diam, 0.34, diam)
		ring.CFrame = CFrame.new(pos.X, 0.24, pos.Z)
		ring.Transparency = 0.55 - 0.35 * phaseProgress
	else
		clearRigPart(rig, "bossNovaRing")
	end

	local sweepDir = model:GetAttribute("SweepDir")
	if
		(phase == "mySweepWindup" or phase == "mySweep")
		and typeof(sweepDir) == "Vector3"
		and sweepDir.Magnitude > 1e-3
	then
		local beam = ensureRigPart(
			rig,
			"bossSweepBeam",
			"BossMySweepBeam",
			Color3.fromRGB(224, 78, 255),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		local unit = Vector3.new(sweepDir.X, 0, sweepDir.Z).Unit
		local rangeAttr = model:GetAttribute("SweepRange")
		local range = if type(rangeAttr) == "number" and rangeAttr > 0 then rangeAttr else 42
		local active = phase == "mySweep" or model:GetAttribute("SweepActive") == true
		local thickness = if active then 2.2 + 0.35 * math.sin(clock * 32) else 0.32 + phaseProgress * 0.3
		local origin = Vector3.new(pos.X, 2.4, pos.Z)
		local mid = origin + unit * (range * 0.5)
		beam.Size = Vector3.new(range, thickness, thickness)
		beam.CFrame = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT
		beam.Color = if active then Color3.fromRGB(85, 245, 255) else Color3.fromRGB(224, 78, 255)
		beam.Transparency = if active then 0.08 else 0.45 - 0.25 * phaseProgress
	else
		clearRigPart(rig, "bossSweepBeam")
	end

	local dashDir = model:GetAttribute("MyDashDir")
	if phase == "myDashWindup" and typeof(dashDir) == "Vector3" and dashDir.Magnitude > 1e-3 then
		local line = ensureRigPart(
			rig,
			"bossDashLine",
			"BossMyDashGuide",
			Color3.fromRGB(224, 78, 255),
			Enum.Material.Neon,
			nil,
			0.55
		)
		local unit = Vector3.new(dashDir.X, 0, dashDir.Z).Unit
		local len = 26 * (0.4 + 0.6 * phaseProgress)
		local mid = Vector3.new(pos.X, 0.22, pos.Z) + unit * (len * 0.5)
		line.Size = Vector3.new(1.85, 0.18, len)
		line.CFrame = CFrame.lookAt(mid, mid + unit)
		line.Transparency = 0.64 - 0.38 * phaseProgress
	else
		clearRigPart(rig, "bossDashLine")
	end
end

-- Voltaico (`contact`) jagged multi-segment lightning bolts + crackling ground spark nodes
-- + slim dashed danger perimeter (real jagged electricity, never a flat solid neon circle).
local function updateVoltaicArcs(rig: Rig, model: Model, pos: Vector3, phase: any, phaseProgress: number, clock: number)
	if phase ~= "contactWindup" and phase ~= "contactActive" then
		clearRigPart(rig, "contactAura")
		clearRigPartList(rig, "contactArcs")
		clearRigPartList(rig, "contactBolts")
		clearRigPartList(rig, "contactSparks")
		clearRigPartList(rig, "contactRingSegs")
		clearRigPart(rig, "contactLight")
		return
	end

	local radiusAttr = model:GetAttribute("ContactRadius")
	local contactRadius = if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else 5.5
	local isActive = phase == "contactActive"
	local boltCount = 5
	local segsPerBolt = 4

	local bolts = rig.contactBolts
	if not bolts then
		bolts = {}
		for i = 1, boltCount * segsPerBolt do
			table.insert(
				bolts,
				makeVfxPart(`VoltaicBolt_{i}`, Color3.fromRGB(90, 245, 255), Enum.Material.Neon, nil, 0.1)
			)
		end
		rig.contactBolts = bolts
	end
	local sparks = rig.contactSparks
	if not sparks then
		sparks = {}
		for i = 1, boltCount do
			table.insert(
				sparks,
				makeVfxPart(
					`VoltaicSpark_{i}`,
					Color3.fromRGB(230, 252, 255),
					Enum.Material.Neon,
					Enum.PartType.Ball,
					0.2
				)
			)
		end
		rig.contactSparks = sparks
	end
	local ringSegs = rig.contactRingSegs
	if not ringSegs then
		ringSegs = {}
		for i = 1, 12 do
			table.insert(
				ringSegs,
				makeVfxPart(`VoltaicPerimeter_{i}`, Color3.fromRGB(70, 240, 255), Enum.Material.Neon, nil, 0.55)
			)
		end
		rig.contactRingSegs = ringSegs
	end
	if not rig.contactLight or not rig.contactLight.Parent then
		local pl = Instance.new("PointLight")
		pl.Name = "VoltaicArcLight"
		pl.Color = Color3.fromRGB(85, 240, 255)
		pl.Range = contactRadius * 2.4
		pl.Brightness = 1.6
		pl.Shadows = false
		pl.Parent = rig.body
		rig.contactLight = pl
	end

	-- Re-seed sharp zig-zag lightning geometry ~18 times per second for authentic electric crackle.
	if clock >= rig.nextBoltReseedAt or #rig.boltSeeds ~= boltCount then
		rig.nextBoltReseedAt = clock + (if isActive then 0.055 else 0.085)
		table.clear(rig.boltSeeds)
		for b = 1, boltCount do
			table.insert(rig.boltSeeds, {
				angle = (b / boltCount) * math.pi * 2 + (math.random() - 0.5) * 0.95,
				distFrac = if isActive then (0.72 + math.random() * 0.34) else (0.32 + math.random() * 0.32),
				jitter1 = Vector3.new(
					(math.random() - 0.5) * 2.6,
					(math.random() - 0.35) * 2.2,
					(math.random() - 0.5) * 2.6
				),
				jitter2 = Vector3.new(
					(math.random() - 0.5) * 2.8,
					(math.random() - 0.45) * 1.9,
					(math.random() - 0.5) * 2.8
				),
				colorIdx = math.random(1, 3),
			})
		end
	end

	if rig.contactLight then
		rig.contactLight.Color = if isActive then Color3.fromRGB(90, 245, 255) else Color3.fromRGB(255, 232, 95)
		rig.contactLight.Brightness = if isActive then (2.2 + math.random() * 1.4) else (0.8 + phaseProgress * 1.1)
	end

	local originBody = Vector3.new(pos.X, pos.Y + 0.6, pos.Z)
	for b = 1, boltCount do
		local seed = rig.boltSeeds[b]
		local rEnd = contactRadius * seed.distFrac * (if isActive then 1 else (0.45 + 0.55 * phaseProgress))
		local endPt: Vector3
		local startPt: Vector3
		if isActive and b == boltCount then
			-- One perimeter-to-perimeter chain arc snapping horizontally around the outside.
			local s1 = rig.boltSeeds[1]
			local s2 = rig.boltSeeds[3]
			startPt = Vector3.new(
				pos.X + math.cos(s1.angle) * contactRadius * 0.92,
				1.4,
				pos.Z + math.sin(s1.angle) * contactRadius * 0.92
			)
			endPt = Vector3.new(
				pos.X + math.cos(s2.angle) * contactRadius * 0.92,
				1.4,
				pos.Z + math.sin(s2.angle) * contactRadius * 0.92
			)
		else
			startPt = originBody
				+ Vector3.new(math.cos(seed.angle) * 0.9, (b % 2 - 0.5) * 0.9, math.sin(seed.angle) * 0.9)
			endPt = Vector3.new(
				pos.X + math.cos(seed.angle) * rEnd,
				if isActive then 0.35 else (1.2 + (b % 2) * 1.1),
				pos.Z + math.sin(seed.angle) * rEnd
			)
		end

		boltPoints[1] = startPt
		boltPoints[2] = startPt:Lerp(endPt, 0.28) + seed.jitter1 * (if isActive then 0.85 else 0.45)
		boltPoints[3] = startPt:Lerp(endPt, 0.56) + seed.jitter2 * (if isActive then 0.95 else 0.5)
		boltPoints[4] = startPt:Lerp(endPt, 0.82) - seed.jitter1 * (if isActive then 0.55 else 0.3)
		boltPoints[5] = endPt

		local boltColor = if not isActive
			then Color3.fromRGB(255, 232, 95)
			elseif seed.colorIdx == 1 then Color3.fromRGB(220, 252, 255)
			elseif seed.colorIdx == 2 then Color3.fromRGB(70, 242, 255)
			else Color3.fromRGB(255, 245, 120)
		local baseThick = if isActive then 0.24 else 0.15

		for s = 1, segsPerBolt do
			local segPart = bolts[(b - 1) * segsPerBolt + s]
			if segPart and segPart.Parent then
				positionSegment(segPart, boltPoints[s], boltPoints[s + 1], baseThick * (1.1 - s * 0.14))
				segPart.Color = boltColor
				segPart.Transparency = if isActive then 0.05 else 0.25
			end
		end

		local sp = sparks[b]
		if sp and sp.Parent then
			local sz = if isActive then (0.45 + math.random() * 0.55) else (0.25 + phaseProgress * 0.25)
			sp.Size = Vector3.one * sz
			sp.Position = endPt
			sp.Color = boltColor
			sp.Transparency = if isActive then 0.12 else 0.45
		end
	end

	-- Subtle slim dashed outer perimeter so the exact electric danger range stays legible.
	local perimR = contactRadius * (if isActive then 1 else (0.5 + 0.5 * phaseProgress))
	for k, seg in ipairs(ringSegs) do
		if seg.Parent then
			local a = clock * (if isActive then 3.2 else 1.6) + (k / 12) * math.pi * 2
			local pt = Vector3.new(pos.X + math.cos(a) * perimR, 0.16, pos.Z + math.sin(a) * perimR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			seg.Size = Vector3.new(0.22, 0.1, if isActive then 1.35 else 0.9)
			seg.CFrame = CFrame.lookAt(pt, pt + tangent)
			seg.Color = if isActive then Color3.fromRGB(75, 245, 255) else Color3.fromRGB(255, 228, 85)
			seg.Transparency = if isActive
				then (0.42 + 0.22 * math.sin(clock * 26 + k))
				else (0.7 - 0.25 * phaseProgress)
		end
	end
end

-- Paso Fantasma continuous neon speed ribbon + sword blade trail + neon afterimages.
-- Runs after `applyPose` so afterimage snapshots capture the current frame's limb pose.
local function updatePhantomTrails(
	rig: Rig,
	model: Model,
	phase: any,
	strikeElapsed: number,
	parryTelegraph: boolean,
	clock: number
)
	local phantomActive = phase == "phantomStep"
	local phantomBladeActive = phantomActive
		or parryTelegraph
		or (rig.weapon == "sword" and strikeElapsed >= 0 and strikeElapsed < 0.28)
	if phantomActive or phantomBladeActive then
		ensurePhantomTrails(rig)
	end
	if rig.phantomBodyTrail then
		rig.phantomBodyTrail.Enabled = phantomActive
	end
	if rig.phantomBladeTrail then
		rig.phantomBladeTrail.Enabled = phantomBladeActive
	end

	if phantomActive and clock - rig.lastAfterimageAt >= 0.042 then
		rig.lastAfterimageAt = clock
		rig.afterimageIndex = (rig.afterimageIndex % #PHANTOM_STEP_COLORS) + 1
		spawnPhantomStepGhost(model, PHANTOM_STEP_COLORS[rig.afterimageIndex])
	end
end

local function updateStatusOverlays(
	rig: Rig,
	model: Model,
	pos: Vector3,
	isStunned: boolean,
	parryTelegraph: boolean,
	clock: number
)
	-- Overhead yellow warning triangle (`!`) for Grabber and single-sword Paso Fantasma abilities.
	if model:GetAttribute("AlertIcon") == true then
		local alert = rig.alertGui
		if not alert or not alert.Parent then
			alert = createAlertGui(rig.body)
			rig.alertGui = alert
		end
		if alert then
			local baseY = rig.body.Size.Y / 2 + 3.4
			alert.StudsOffset = Vector3.new(0, baseY + 0.32 * math.abs(math.sin(clock * 14)), 0)
		end
	else
		clearRigPart(rig, "alertGui")
	end

	-- Spinning golden stun halo (3 orbiting stars above head) while stunned.
	if isStunned then
		local orbs = rig.stunOrbs
		if not orbs then
			orbs = {}
			for i = 1, 3 do
				local color = if i == 1 then Color3.fromRGB(255, 240, 120) else Color3.fromRGB(255, 195, 45)
				local star = makeVfxPart("EnemyStunStar", color, Enum.Material.Neon, Enum.PartType.Ball, 0.1)
				star.Size = Vector3.one * 0.48
				table.insert(orbs, star)
			end
			rig.stunOrbs = orbs
		end
		local haloY = pos.Y + rig.body.Size.Y / 2 + 1.45
		local orbitR = math.max(rig.body.Size.X * 0.45, 1.35)
		for i, star in ipairs(orbs) do
			if star.Parent then
				local angle = clock * 5.2 + (i - 1) * (math.pi * 2 / 3)
				local bob = math.sin(clock * 9 + i) * 0.14
				star.Position =
					Vector3.new(pos.X + math.cos(angle) * orbitR, haloY + bob, pos.Z + math.sin(angle) * orbitR)
			end
		end
	else
		clearRigPartList(rig, "stunOrbs")
	end

	-- Hide every part of the axe enemy's in-hand battle-axe while its thrown axe is flying or
	-- embedded in the floor (prefix match covers all detailed weapon parts automatically).
	if rig.weapon == "axe" then
		local axeHidden = model:GetAttribute("AxeThrown") == true
		local targetAlpha = if axeHidden then 1 else 0
		for _, child in ipairs(model:GetChildren()) do
			if child:IsA("BasePart") and child.Name:sub(1, 3) == "Axe" and child.Transparency ~= targetAlpha then
				child.Transparency = targetAlpha
			end
		end
	end

	-- Vivid pulsing parry-only glint while the Paso Fantasma finisher is winding up.
	if parryTelegraph then
		local glint = ensureRigPart(
			rig,
			"parryGlint",
			"PhantomStepParryGlint",
			Color3.fromRGB(70, 245, 255),
			Enum.Material.Neon,
			Enum.PartType.Ball,
			0.2
		)
		local pulse = 1.2 + 0.75 * math.abs(math.sin(clock * 32))
		glint.Size = Vector3.one * pulse
		glint.Color = if math.sin(clock * 36) > 0 then Color3.fromRGB(70, 245, 255) else Color3.fromRGB(255, 230, 85)
		glint.Transparency = 0.2
		glint.Position = pos + Vector3.new(0, 2.2, 0) + rig.body.CFrame.LookVector * 1.4
	else
		clearRigPart(rig, "parryGlint")
	end
end

local function stepRig(model: Model, rig: Rig, dt: number, clock: number, serverNow: number, blendRate: number)
	if not model.Parent or not rig.body.Parent then
		detachEnemy(model)
		return
	end
	if #rig.joints == 0 and #rig.bones == 0 then
		return
	end

	local pos = rig.body.Position
	local deltaXZ = Vector3.new(pos.X - rig.lastPos.X, 0, pos.Z - rig.lastPos.Z)
	rig.lastPos = pos
	local instSpeed = if dt > 1e-4 then deltaXZ.Magnitude / dt else 0
	local targetFactor = math.clamp(instSpeed / 12, 0, 1)
	rig.speedFactor += (targetFactor - rig.speedFactor) * math.clamp(dt * 10, 0, 1)
	rig.walkPhase += dt * Config.ENEMY_WALK_CYCLE_HZ * math.pi * 2 * math.max(rig.speedFactor, 0.35)
	rig.boneIdleTime += dt
	rig.boneWalkCycles += dt * Config.ENEMY_WALK_CYCLE_HZ * math.max(rig.speedFactor, 0.35)

	local phase = model:GetAttribute("Phase")
	local attackPose = model:GetAttribute("AttackPose")
	local startedAt = model:GetAttribute("PhaseStartedAt")
	local duration = model:GetAttribute("PhaseDuration")
	local phaseProgress = if type(startedAt) == "number"
			and type(duration) == "number"
			and duration > 0
		then math.clamp((serverNow - startedAt) / duration, 0, 1)
		else 1

	local hitCountAttr = model:GetAttribute("HitCount")
	local hitCount = if type(hitCountAttr) == "number" then hitCountAttr else 0
	if hitCount ~= rig.lastHitCount then
		rig.lastHitCount = hitCount
		rig.hitstunStartedAt = clock
	end

	local strikeElapsed = clock - rig.strikeStartedAt
	local fireElapsed = clock - rig.fireStartedAt
	local stunnedUntil = model:GetAttribute("StunnedUntil")
	local isStunned = phase == "stunned" or (type(stunnedUntil) == "number" and serverNow < stunnedUntil)
	local parryTelegraph = model:GetAttribute("ParryTelegraph") == true

	local targetPose = resolveTargetPose(
		rig,
		phase,
		attackPose,
		phaseProgress,
		duration,
		hitCount,
		strikeElapsed,
		fireElapsed,
		isStunned,
		clock
	)

	updateBeamTelegraph(rig, model, pos, phase, phaseProgress, clock)
	updateSlamTelegraph(rig, model, pos, phase, phaseProgress, clock)
	updateSpinTrails(rig, pos, phase, clock)
	updateBossTelegraphs(rig, model, pos, phase, phaseProgress, clock)
	updateVoltaicArcs(rig, model, pos, phase, phaseProgress, clock)
	updateStatusOverlays(rig, model, pos, isStunned, parryTelegraph, clock)

	if type(phase) == "string" and GothicRig.WINDUP_PHASES[phase] then
		rig.lastWindupPhase = phase
	end

	local gothic = rig.gothic
	if gothic and #rig.bones > 0 then
		local stunDur = if type(duration) == "number" and duration > 0 then duration else Config.ENEMY_HITSTUN_LIGHT
		local targetBonePose, snap = GothicRig.resolvePose(gothic, {
			phase = if type(phase) == "string" then phase else nil,
			phaseProgress = phaseProgress,
			isStunned = isStunned,
			hitstunU = math.clamp((clock - rig.hitstunStartedAt) / math.max(stunDur, 0.1), 0, 1),
			strikeU = if strikeElapsed >= 0 then strikeElapsed / Config.ENEMY_STRIKE_ANIM_SECONDS else nil,
			fireElapsed = fireElapsed,
			lastWindupPhase = rig.lastWindupPhase,
			clock = clock,
			idleTime = rig.boneIdleTime,
			walkCycles = rig.boneWalkCycles,
			speedFactor = rig.speedFactor,
		})
		if snap then
			rig.currentBonePose = targetBonePose
		else
			rig.currentBonePose = GothicRig.blend(gothic, rig.currentBonePose, targetBonePose, blendRate)
		end
		applyBonePose(rig.bones, rig.currentBonePose, rig.boneScale)
		local stow = gothic.stow
		if stow and model:GetAttribute(stow.attribute) == true then
			for _, entry in ipairs(rig.bones) do
				if entry.name == stow.bone and entry.bone.Parent then
					entry.bone.Transform = entry.restRotInv * GothicRig.STOW_OFFSET * entry.restRot
				end
			end
		end
	else
		-- Instant snap during high-speed spin, Paso Fantasma dash, or initial ranged recoil punch
		-- so fast kickback and dashes never blur out.
		if phase == "spin" or phase == "phantomStep" or (fireElapsed >= 0 and fireElapsed < 0.09) then
			rig.currentPose = targetPose
		else
			rig.currentPose = EnemyAnim.blend(rig.currentPose, targetPose, blendRate)
		end
		applyPose(rig.joints, rig.currentPose)
	end

	updatePhantomTrails(rig, model, phase, strikeElapsed, parryTelegraph, clock)
end

-- Animate active Artillero / Gon bubbling swirling toxic pools on the floor.
local function stepToxicPools(clock: number)
	for source, pool in pairs(toxicPools) do
		if not source.Parent then
			detachToxicPool(source)
			continue
		end
		local active = source:GetAttribute("HazardActive") == true
		local fadeAttr = source:GetAttribute("HazardFade")
		local fade = if type(fadeAttr) == "number" then math.clamp(fadeAttr, 0, 1) else 0
		pool.emitter.Enabled = active and fade < 0.75

		local center = source.Position
		local radius = pool.radius
		if not active then
			for _, p in ipairs(pool.swirls) do
				p.Transparency = 1
			end
			for _, p in ipairs(pool.rimSegs) do
				p.Transparency = 1
			end
			for _, b in ipairs(pool.bubbles) do
				b.part.Transparency = 1
			end
			continue
		end

		-- Counter-rotating organic toxic currents churning across the acid puddle.
		for i, p in ipairs(pool.swirls) do
			if p.Parent then
				local dirSign = if i % 2 == 0 then 1 else -1
				local a = clock * (1.3 + (i % 3) * 0.35) * dirSign + i * 1.05
				local ringR = radius * (0.28 + ((i - 1) % 3) * 0.24)
				local pt = Vector3.new(center.X + math.cos(a) * ringR, 0.24, center.Z + math.sin(a) * ringR)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				local waveLen = radius * (0.52 + 0.16 * math.sin(clock * 4.5 + i))
				p.Size = Vector3.new(0.85 + 0.25 * math.sin(clock * 6 + i), 0.14, waveLen)
				p.CFrame = CFrame.lookAt(pt, pt + tangent)
				p.Transparency = 0.42 + 0.58 * fade
			end
		end

		-- Undulating smooth toxic edge rim around the puddle perimeter.
		local rimLen = (2 * math.pi * radius) / #pool.rimSegs * 1.24
		for i, p in ipairs(pool.rimSegs) do
			if p.Parent then
				local a = clock * 0.55 + (i / #pool.rimSegs) * math.pi * 2
				local wobble = radius * (0.96 + 0.04 * math.sin(clock * 5.2 + i * 1.4))
				local pt = Vector3.new(center.X + math.cos(a) * wobble, 0.22, center.Z + math.sin(a) * wobble)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				p.Size = Vector3.new(0.62, 0.16, rimLen)
				p.CFrame = CFrame.lookAt(pt, pt + tangent)
				p.Transparency = 0.35 + 0.65 * fade
			end
		end

		-- Rising, swelling, and popping acid bubbles across the puddle.
		for _, b in ipairs(pool.bubbles) do
			if b.part.Parent then
				local u = (clock * b.speed + b.phase) % 1
				local popAlpha = if u > 0.82 then (u - 0.82) / 0.18 else 0
				local grow = math.sin(math.min(u / 0.82, 1) * math.pi * 0.5)
				local diam = math.max(b.maxSize * (0.25 + 0.75 * grow) * (1 + popAlpha * 0.45), 0.15)
				local r = radius * b.distFrac
				local drift = clock * 0.35 + b.angle
				local bx = center.X + math.cos(drift) * r + math.sin(clock * 5 + b.phase * 12) * 0.25
				local bz = center.Z + math.sin(drift) * r + math.cos(clock * 5 + b.phase * 12) * 0.25
				local by = 0.25 + u * b.maxRise
				b.part.Size = Vector3.one * diam
				b.part.Position = Vector3.new(bx, by, bz)
				b.part.Transparency = math.clamp(0.22 + popAlpha * 0.78 + fade * 0.78, 0, 1)
			end
		end
	end
end

-- Advance ballistic explosion shrapnel & toxic acid droplets with real gravity.
local function stepBallistics(dt: number, clock: number)
	for i = #ballistics, 1, -1 do
		local c = ballistics[i]
		local u = (clock - c.startedAt) / math.max(c.duration, 0.05)
		if u >= 1 or not c.part.Parent then
			if c.part.Parent then
				c.part:Destroy()
			end
			table.remove(ballistics, i)
		else
			local vel = c.velocity + Vector3.new(0, -c.gravity * dt, 0)
			local nextPos = c.part.Position + vel * dt
			if nextPos.Y < 0.22 then
				nextPos = Vector3.new(nextPos.X, 0.22, nextPos.Z)
				vel = Vector3.new(vel.X * 0.45, math.abs(vel.Y) * 0.28, vel.Z * 0.45)
			end
			c.velocity = vel
			if c.stretch and vel.Magnitude > 1 then
				c.part.CFrame = CFrame.lookAt(nextPos, nextPos + vel)
				c.part.Size = Vector3.new(
					c.baseSize.X * (1 - u * 0.4),
					c.baseSize.Y * (1 - u * 0.4),
					c.baseSize.Z * (1 - u * 0.35)
				)
			else
				c.part.Position = nextPos
				c.part.Size = c.baseSize * (1 - u * 0.5)
			end
			c.part.Transparency = 0.08 + 0.92 * (u * u)
		end
	end
end

-- Advance client-side death collapses and clean them up once faded out.
local function stepDeaths(clock: number)
	for i = #deaths, 1, -1 do
		local d = deaths[i]
		local u = (clock - d.startedAt) / math.max(d.duration, 0.05)
		if u >= 1 or not d.model.Parent then
			d.model:Destroy()
			table.remove(deaths, i)
		else
			local fadeAlpha: number
			if d.gothic and #d.bones > 0 then
				local bonePose, boneFade = GothicRig.deathPose(d.gothic, u)
				d.body.CFrame = d.baseCFrame
				applyBonePose(d.bones, bonePose, d.boneScale)
				fadeAlpha = boneFade
			else
				local rootDelta, limbs, motorFade = EnemyAnim.deathPose(u)
				d.body.CFrame = d.baseCFrame * rootDelta
				applyPose(d.joints, limbs)
				fadeAlpha = motorFade
			end
			if fadeAlpha > 0 then
				for _, entry in ipairs(d.parts) do
					entry.part.Transparency = entry.baseTransparency + (1 - entry.baseTransparency) * fadeAlpha
				end
			end
		end
	end
end

local function onRenderStepped(dt: number)
	local clock = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local blendRate = math.clamp(dt * 18, 0, 1)

	for model, rig in pairs(rigs) do
		stepRig(model, rig, dt, clock, serverNow, blendRate)
	end
	stepToxicPools(clock)
	stepBallistics(dt, clock)
	stepDeaths(clock)
end

local function watchEnemiesFolder(enemiesFolder: Instance)
	for _, child in ipairs(enemiesFolder:GetChildren()) do
		attachEnemy(child)
	end
	enemiesFolder.ChildAdded:Connect(attachEnemy)
	enemiesFolder.ChildRemoved:Connect(detachEnemy)
end

function EnemyAnimator.start()
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		local enemiesFolder = world:WaitForChild("Enemies")
		watchEnemiesFolder(enemiesFolder)
		-- Re-hook if World is ever rebuilt.
		workspace.ChildAdded:Connect(function(child)
			if child.Name == "World" then
				local nextEnemies = child:WaitForChild("Enemies", 5)
				if nextEnemies then
					watchEnemiesFolder(nextEnemies)
				end
			end
		end)
	end)

	Remotes.EnemyAnim.OnClientEvent:Connect(function(eventKind: string, arg1: any, arg2: any, arg3: any, arg4: any)
		if eventKind == "strike" then
			if typeof(arg1) == "Instance" and arg1:IsA("Model") then
				local rig = rigs[arg1]
				if rig then
					rig.strikeStartedAt = os.clock()
				end
			end
		elseif eventKind == "fire" then
			if typeof(arg1) == "Instance" and arg1:IsA("Model") then
				local rig = rigs[arg1]
				if rig then
					rig.fireStartedAt = os.clock()
				end
			end
		elseif eventKind == "beamFire" then
			if typeof(arg1) == "Instance" and arg1:IsA("Model") then
				local rig = rigs[arg1]
				if rig then
					rig.fireStartedAt = os.clock()
				end
			end
			if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
				spawnBeamBlast(arg2, arg3, arg4)
			end
		elseif eventKind == "bossConeSmash" then
			if typeof(arg1) == "Instance" and arg1:IsA("Model") then
				local rig = rigs[arg1]
				if rig then
					rig.strikeStartedAt = os.clock()
				end
			end
			if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
				local flat = Vector3.new(arg3.X, 0, arg3.Z)
				local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
				local impact = Vector3.new(arg2.X, 0.25, arg2.Z) + dir * (arg4 * 0.45)
				spawnSlamShockwave(impact, arg4 * 0.62)
			end
		elseif eventKind == "slamImpact" then
			if typeof(arg1) == "Instance" and arg1:IsA("Model") then
				local rig = rigs[arg1]
				if rig then
					rig.strikeStartedAt = os.clock()
				end
			end
			if typeof(arg2) == "Vector3" and type(arg3) == "number" then
				spawnSlamShockwave(arg2, arg3)
			end
		elseif eventKind == "explosion" then
			if typeof(arg1) == "Vector3" and type(arg2) == "number" then
				local color = if typeof(arg3) == "Color3" then arg3 else nil
				spawnExplosion(arg1, arg2, color)
			end
		elseif eventKind == "toxicSplash" then
			if typeof(arg1) == "Vector3" and type(arg2) == "number" then
				spawnToxicSplash(arg1, arg2)
			end
		elseif eventKind == "phantomSlash" then
			if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
				spawnPhantomSlash(arg1, arg2)
			end
		elseif eventKind == "bossShockRing" then
			if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
				local col = if typeof(arg4) == "Color3" then arg4 else Color3.fromRGB(85, 255, 145)
				spawnSmoothShockRing({
					origin = arg1,
					startRadius = 2.0,
					endRadius = arg2,
					duration = arg3,
					color = col,
					thickness = 0.75,
					segCount = 16,
				})
			end
		elseif eventKind == "death" then
			if type(arg1) == "string" and typeof(arg3) == "CFrame" then
				spawnDeathCollapse(arg1, arg3)
			end
		end
	end)

	RunService.RenderStepped:Connect(onRenderStepped)
end

return EnemyAnimator
