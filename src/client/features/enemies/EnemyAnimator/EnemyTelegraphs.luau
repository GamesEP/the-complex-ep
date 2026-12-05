--!strict
--[[
	Per-frame attack telegraphs: what a player reads before an enemy's hit lands. Arcane lance aim
	line and charge orb, pooled layered mace slam zone (`GroundAoE`), dual-blade spin trails, the
	bosses' cone, leap, nova, sweep and dash guides, and Voltaico's pooled lightning storm cage.

	Each `update*` runs every frame for every rig, from `stepRig`. It builds its parts (or acquires
	its pooled `GroundAoE` handle) on the rig the first frame its phase is live, moves them while
	the phase lasts, and clears/releases them the first frame it is not — so a rig that leaves a
	phase for any reason, including death, never keeps a stale guide. Parts live in the corpse
	folder, never under the enemy model. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local GothicRig = require(Shared.features.enemies.GothicRig)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local Vfx = require(Client.core.Vfx)

local Types = require(script.Parent.Types)

type Rig = Types.Rig

local EnemyTelegraphs = {}

-- Roblox Cylinders extend along local +X; rotating +90 deg around Y aligns +X with forward (-Z).
local BEAM_CYL_ROT = CFrame.Angles(0, math.rad(90), 0)

-- Concentric ground discs (boss leap landing).
local DISC_OUTER_Y = 0.16
local DISC_INNER_Y = 0.22

type ConcentricDiscSpec = {
	outerSpec: Types.RigPartSpec,
	outerThickness: number,
	outerBaseAlpha: number,
	outerPulseAmp: number,
	outerPulseFreq: number,
	innerSpec: Types.RigPartSpec,
	innerThickness: number,
	innerMinDiam: number,
	innerBaseAlpha: number,
	innerFillSlope: number,
}

local BOSS_LEAP_DISC_SPEC: ConcentricDiscSpec = {
	outerSpec = {
		field = "bossLeapOuter",
		name = "BossLeapOuter",
		color = Color3.fromRGB(255, 55, 65),
		material = Enum.Material.ForceField,
		transparency = 0.56,
	},
	outerThickness = 0.26,
	outerBaseAlpha = 0.56,
	outerPulseAmp = 0.18,
	outerPulseFreq = 20,
	innerSpec = {
		field = "bossLeapInner",
		name = "BossLeapInner",
		color = Color3.fromRGB(255, 165, 65),
		material = Enum.Material.ForceField,
		transparency = 0.52,
	},
	innerThickness = 0.32,
	innerMinDiam = 2.5,
	innerBaseAlpha = 0.52,
	innerFillSlope = 0.34,
}

-- Arcane lance aim line and charge orb (stained-glass amber-gold -> crimson lock-on).
local BEAM_GUIDE_COLOR = Color3.fromRGB(238, 178, 72)
local BEAM_LOCKED_COLOR = Color3.fromRGB(255, 52, 58)
local BEAM_ORB_COLOR = Color3.fromRGB(255, 224, 138)
local BEAM_ORB_LOCKED_COLOR = Color3.fromRGB(255, 92, 72)
local BEAM_ORB_ALPHA = 0.2
local BEAM_DEFAULT_RANGE = 65
local BEAM_ORIGIN_Y = 2.4
local BEAM_ORB_OFFSET = 3.8
local BEAM_ORB_SIZE = 0.68
local BEAM_ORB_GROWTH = 1.45
local BEAM_ORB_PULSE = 0.2
local BEAM_ORB_PULSE_FREQ = 28

-- Mace slam zone.
local SLAM_DEFAULT_RADIUS = 15.5

-- Dual-blade spin: two blades of SPIN_BLADE_SEGS ribbons each, sparks, and a floor rim.
local SPIN_BLADE_SEGS = 6
local SPIN_TRAIL_COUNT = 12 -- 2 blades * SPIN_BLADE_SEGS
local SPIN_TRAIL_TIP_COLOR = Color3.fromRGB(255, 235, 245)
local SPIN_TRAIL_COLOR = Color3.fromRGB(255, 58, 118)
local SPIN_TRAIL_TAIL_COLOR = Color3.fromRGB(185, 22, 72)
local SPIN_SPARK_COUNT = 4
local SPIN_SPARK_COLOR_HOT = Color3.fromRGB(255, 230, 145)
local SPIN_SPARK_COLOR = Color3.fromRGB(255, 110, 155)
local SPIN_RIM_SEGS = 10
local SPIN_RIM_COLOR = Color3.fromRGB(255, 65, 110)
local SPIN_RADIUS = 7.4
local SPIN_SPEED = 19.5 -- radians per second
local SPIN_SEG_STEP = math.rad(22)
local SPIN_BLADE_Y = 0.25
local SPIN_BLADE_WAVE = 0.45
local SPIN_RIBBON_WIDTH = 1.65
local SPIN_RIBBON_HEIGHT = 0.26
local SPIN_RIBBON_OVERLAP = 1.38
local SPIN_RIBBON_MIN_LENGTH = 0.55
local SPIN_TILT_UP = CFrame.Angles(0, 0, math.rad(14))
local SPIN_TILT_DOWN = CFrame.Angles(0, 0, math.rad(-14))
local SPIN_SPARK_RATE = 3.8
local SPIN_SPARK_THICKNESS = 0.16
local SPIN_SPARK_LENGTH = 1.45
local SPIN_RIM_RADIUS = 7.75
local SPIN_RIM_SPEED = 4.5
local SPIN_RIM_Y = 0.18
local SPIN_RIM_SIZE = Vector3.new(0.28, 0.1, 2.3)

-- Boss frontal cone.
local BOSS_CONE_RAYS = 5
local BOSS_CONE_EDGE_COLOR = Color3.fromRGB(255, 70, 50)
local BOSS_CONE_COLOR = Color3.fromRGB(255, 155, 50)
local BOSS_CONE_DEFAULT_RANGE = 24
local BOSS_CONE_DEFAULT_ARC = 115
local BOSS_CONE_Y = 0.2
local BOSS_CONE_EDGE_WIDTH = 0.62
local BOSS_CONE_WIDTH = 1.5
local BOSS_CONE_HEIGHT = 0.18

-- Boss leap landing zone.
local BOSS_LEAP_DEFAULT_RADIUS = 18
local BOSS_LEAP_WINDUP_FILL = 0.45 -- share of the disc filled by the end of the windup

-- Boss nova charge field.
local BOSS_NOVA_COLOR = Color3.fromRGB(220, 85, 255)
local BOSS_NOVA_MIN_DIAMETER = 14
local BOSS_NOVA_SHRINK = 14
local BOSS_NOVA_HEIGHT = 0.34
local BOSS_NOVA_Y = 0.24

-- My's sweep beam and dash guide.
local BOSS_MY_COLOR = Color3.fromRGB(184, 78, 255)
local BOSS_SWEEP_ACTIVE_COLOR = Color3.fromRGB(238, 232, 255)
local BOSS_SWEEP_DEFAULT_RANGE = 42
local BOSS_SWEEP_ORIGIN_Y = 2.4
local BOSS_DASH_LENGTH = 26
local BOSS_DASH_Y = 0.22
local BOSS_DASH_WIDTH = 1.85
local BOSS_DASH_HEIGHT = 0.18

-- Voltaico high-voltage Tesla cage (pooled `voltaicStorm` floor + 7 bolts + 2 tilted 3D coil rings).
local VOLTAIC_DEFAULT_RADIUS = 5.5
local VOLTAIC_BOLTS = 7
local VOLTAIC_SEGS_PER_BOLT = 4
local VOLTAIC_COIL_SEGS = 12
local VOLTAIC_BOLT_COLOR = Color3.fromRGB(90, 245, 255)
local VOLTAIC_SPARK_COLOR = Color3.fromRGB(235, 252, 255)
local VOLTAIC_IDLE_COLOR = Color3.fromRGB(255, 232, 95) -- the windup's yellow
local VOLTAIC_ACTIVE_COLORS = {
	Color3.fromRGB(230, 252, 255),
	Color3.fromRGB(68, 242, 255),
	Color3.fromRGB(255, 242, 118),
}
local VOLTAIC_LIGHT_COLOR = Color3.fromRGB(85, 240, 255)
local VOLTAIC_LIGHT_RANGE_SCALE = 2.8
local VOLTAIC_LIGHT_BRIGHTNESS = 1.8
local VOLTAIC_RESEED_ACTIVE = 0.048
local VOLTAIC_RESEED_IDLE = 0.078
local VOLTAIC_BODY_LIFT = 0.65
local VOLTAIC_CHAIN_RADIUS = 0.94 -- of the contact radius
local VOLTAIC_ACTIVE_THICKNESS = 0.28
local VOLTAIC_IDLE_THICKNESS = 0.16
local VOLTAIC_COIL_PRIMARY = Color3.fromRGB(72, 242, 255)
local VOLTAIC_COIL_SECONDARY = Color3.fromRGB(225, 252, 255)
local VOLTAIC_LIGHT_ACTIVE = Color3.fromRGB(88, 245, 255)
local VOLTAIC_SCORCH_END = Color3.fromRGB(68, 230, 255)
local VOLTAIC_PULL_CORE = Color3.fromRGB(245, 252, 255)

-- Pre-allocated RigPartSpecs so per-frame `ensureRigPart` calls allocate zero tables.
local BEAM_GUIDE_SPEC: Types.RigPartSpec = {
	field = "beamGuide",
	name = "EnemyBeamGuide",
	color = BEAM_GUIDE_COLOR,
	material = Enum.Material.Neon,
	shape = Enum.PartType.Cylinder,
}
local BEAM_ORB_SPEC: Types.RigPartSpec = {
	field = "beamOrb",
	name = "EnemyBeamChargeOrb",
	color = BEAM_ORB_COLOR,
	material = Enum.Material.Neon,
	shape = Enum.PartType.Ball,
	transparency = BEAM_ORB_ALPHA,
}
local BOSS_NOVA_SPEC: Types.RigPartSpec = {
	field = "bossNovaRing",
	name = "BossNovaCharge",
	color = BOSS_NOVA_COLOR,
	material = Enum.Material.ForceField,
	transparency = 0.45,
}
local BOSS_SWEEP_BEAM_SPEC: Types.RigPartSpec = {
	field = "bossSweepBeam",
	name = "BossMySweepBeam",
	color = BOSS_MY_COLOR,
	material = Enum.Material.Neon,
	shape = Enum.PartType.Cylinder,
}
local BOSS_SWEEP_SHEATH_SPEC: Types.RigPartSpec = {
	field = "bossSweepOuter",
	name = "BossMySweepSheath",
	color = BOSS_MY_COLOR,
	material = Enum.Material.ForceField,
	shape = Enum.PartType.Cylinder,
	transparency = 0.2,
}
local BOSS_DASH_SPEC: Types.RigPartSpec = {
	field = "bossDashLine",
	name = "BossMyDashGuide",
	color = BOSS_MY_COLOR,
	material = Enum.Material.Neon,
	transparency = 0.55,
}

-- Scratch for one bolt's five vertices, reused every frame instead of allocated per bolt.
local boltPoints: { Vector3 } = table.create(5)

local makeVfxPart: Types.MakeVfxPart = nil :: any
local ensureRigPart: Types.EnsureRigPart = nil :: any
local clearRigPart: (rig: Rig, field: string) -> () = nil :: any
local clearRigPartList: (rig: Rig, field: string) -> () = nil :: any

function EnemyTelegraphs.init(context: Types.Context)
	makeVfxPart = context.makeVfxPart
	ensureRigPart = context.ensureRigPart
	clearRigPart = context.clearRigPart
	clearRigPartList = context.clearRigPartList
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
	local outer = ensureRigPart(rig, spec.outerSpec)
	outer.Size = Vector3.new(diameter, spec.outerThickness, diameter)
	outer.CFrame = CFrame.new(centerX, DISC_OUTER_Y, centerZ)
	outer.Transparency = spec.outerBaseAlpha - spec.outerPulseAmp * math.abs(math.sin(clock * spec.outerPulseFreq))

	local inner = ensureRigPart(rig, spec.innerSpec)
	local fillDiam = math.max(diameter * fillFrac, spec.innerMinDiam)
	inner.Size = Vector3.new(fillDiam, spec.innerThickness, fillDiam)
	inner.CFrame = CFrame.new(centerX, DISC_INNER_Y, centerZ)
	inner.Transparency = spec.innerBaseAlpha - spec.innerFillSlope * fillFrac
end

-- Client-only targeting laser line + growing muzzle charge orb while overcharging arcane lance.
function EnemyTelegraphs.updateBeamTelegraph(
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

	local dirAttr = model:GetAttribute(Attr.Enemy.BeamDir)
	if typeof(dirAttr) ~= "Vector3" then
		return
	end
	local flatDir = Vector3.new(dirAttr.X, 0, dirAttr.Z)
	if flatDir.Magnitude <= 1e-3 then
		return
	end

	local guide = ensureRigPart(rig, BEAM_GUIDE_SPEC)
	local orb = ensureRigPart(rig, BEAM_ORB_SPEC)

	local unit = flatDir.Unit
	local rangeAttr = model:GetAttribute(Attr.Enemy.BeamRange)
	local range = if type(rangeAttr) == "number" and rangeAttr > 0 then rangeAttr else BEAM_DEFAULT_RANGE
	local baseOrigin = Vector3.new(pos.X, BEAM_ORIGIN_Y, pos.Z)
	local muzzle = GothicRig.muzzleWorld(rig.gothic, rig.body.CFrame, true)
	local origin = muzzle or baseOrigin
	range = math.max(range - (origin - baseOrigin):Dot(unit), 0)
	local locked = model:GetAttribute(Attr.Enemy.BeamLocked) == true

	local mid = origin + unit * (range * 0.5)
	local thickness = if locked then 0.42 + 0.16 * math.abs(math.sin(clock * 36)) else 0.22 + phaseProgress * 0.2
	guide.Size = Vector3.new(range, thickness, thickness)
	guide.CFrame = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT
	guide.Color = if locked then BEAM_LOCKED_COLOR else BEAM_GUIDE_COLOR
	guide.Transparency = if locked then 0.08 else 0.34 - phaseProgress * 0.2

	local sz = BEAM_ORB_SIZE + phaseProgress * BEAM_ORB_GROWTH + BEAM_ORB_PULSE * math.sin(clock * BEAM_ORB_PULSE_FREQ)
	orb.Size = Vector3.one * sz
	orb.Position = if muzzle then muzzle + unit * (sz * 0.35) else origin + unit * BEAM_ORB_OFFSET
	orb.Color = if locked then BEAM_ORB_LOCKED_COLOR else BEAM_ORB_COLOR
	orb.Transparency = BEAM_ORB_ALPHA
end

-- Client-only pooled layered seismic danger zone while a heavy Mace enemy winds up its slam.
function EnemyTelegraphs.updateSlamTelegraph(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	dt: number,
	clock: number
)
	if phase ~= "slamWindup" then
		if rig.slamAoE then
			rig.slamAoE:release()
			rig.slamAoE = nil
		end
		return
	end

	local radiusAttr = model:GetAttribute(Attr.Enemy.SlamRadius)
	local slamRadius = if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else SLAM_DEFAULT_RADIUS
	local groundPos = Vector3.new(pos.X, 0, pos.Z)
	if not rig.slamAoE then
		rig.slamAoE = GroundAoE.acquire("maceSeismic", groundPos, slamRadius)
	end
	if rig.slamAoE then
		rig.slamAoE:reposition(groundPos, slamRadius)
		rig.slamAoE:step(dt, clock, phaseProgress, false, 0)
	end
end

local function ensureSpinParts(rig: Rig): ({ Part }, { Part }, { Part })
	local trails = rig.spinTrails
	if not trails then
		local created: { Part } = {}
		for i = 1, SPIN_TRAIL_COUNT do
			local segIdx = ((i - 1) % SPIN_BLADE_SEGS) + 1
			local color = if segIdx == 1
				then SPIN_TRAIL_TIP_COLOR
				elseif segIdx <= 3 then SPIN_TRAIL_COLOR
				else SPIN_TRAIL_TAIL_COLOR
			table.insert(
				created,
				makeVfxPart({
					name = `DualSpinTrail_{i}`,
					color = color,
					material = Enum.Material.Neon,
					transparency = 0.1,
				})
			)
		end
		rig.spinTrails = created
		trails = created
	end
	local sparks = rig.spinSparks
	if not sparks then
		local created: { Part } = {}
		for i = 1, SPIN_SPARK_COUNT do
			local col = if i % 2 == 0 then SPIN_SPARK_COLOR_HOT else SPIN_SPARK_COLOR
			table.insert(
				created,
				makeVfxPart({
					name = `DualSpinSpark_{i}`,
					color = col,
					material = Enum.Material.Neon,
					transparency = 0.15,
				})
			)
		end
		rig.spinSparks = created
		sparks = created
	end
	local rimSegs = rig.spinRimSegs
	if not rimSegs then
		local created: { Part } = {}
		for i = 1, SPIN_RIM_SEGS do
			table.insert(
				created,
				makeVfxPart({
					name = `DualSpinRim_{i}`,
					color = SPIN_RIM_COLOR,
					material = Enum.Material.Neon,
					transparency = 0.68,
				})
			)
		end
		rig.spinRimSegs = created
		rimSegs = created
	end
	return trails :: { Part }, sparks :: { Part }, rimSegs :: { Part }
end

local function drawSpinBlades(trails: { Part }, pos: Vector3, baseAngle: number)
	for bladeIdx = 0, 1 do
		local bladeBase = baseAngle + bladeIdx * math.pi
		local bladeY = pos.Y + (if bladeIdx == 0 then SPIN_BLADE_Y else -SPIN_BLADE_Y)
		local tiltDir = if bladeIdx == 0 then 1 else -1
		local tilt = if bladeIdx == 0 then SPIN_TILT_UP else SPIN_TILT_DOWN
		for seg = 1, SPIN_BLADE_SEGS do
			local p = trails[bladeIdx * SPIN_BLADE_SEGS + seg]
			if p and p.Parent then
				local a0 = bladeBase - (seg - 1) * SPIN_SEG_STEP
				local a1 = bladeBase - seg * SPIN_SEG_STEP
				local frac = (seg - 1) / 5
				local rOuter = SPIN_RADIUS * (1.0 - frac * 0.16)
				local y0 = bladeY + math.sin(a0) * SPIN_BLADE_WAVE * tiltDir
				local y1 = bladeY + math.sin(a1) * SPIN_BLADE_WAVE * tiltDir
				local pt0 = Vector3.new(pos.X + math.cos(a0) * rOuter, y0, pos.Z + math.sin(a0) * rOuter)
				local pt1 = Vector3.new(pos.X + math.cos(a1) * rOuter, y1, pos.Z + math.sin(a1) * rOuter)
				local mid = (pt0 + pt1) * 0.5
				local chord = (pt1 - pt0).Magnitude
				local ribbonWidth = SPIN_RIBBON_WIDTH * (1 - frac * 0.72)
				local ribbonHeight = SPIN_RIBBON_HEIGHT * (1 - frac * 0.55)
				p.Size = Vector3.new(
					ribbonWidth,
					ribbonHeight,
					math.max(chord * SPIN_RIBBON_OVERLAP, SPIN_RIBBON_MIN_LENGTH)
				)
				p.CFrame = CFrame.lookAt(mid, pt0) * tilt
				p.Transparency = 0.08 + frac * 0.76
			end
		end
	end
end

local function drawSpinSparks(sparks: { Part }, pos: Vector3, baseAngle: number, clock: number)
	for k, sp in ipairs(sparks) do
		if sp.Parent then
			local cycle = (clock * SPIN_SPARK_RATE + k * 0.25) % 1
			local a = baseAngle * 0.55 + k * (math.pi * 0.5) + cycle * 0.8
			local r = SPIN_RADIUS * (0.88 + cycle * 0.32)
			local pt = Vector3.new(pos.X + math.cos(a) * r, pos.Y + (cycle - 0.5) * 1.2, pos.Z + math.sin(a) * r)
			local tangent = Vector3.new(-math.sin(a), 0.12, math.cos(a)).Unit
			sp.Size = Vector3.new(SPIN_SPARK_THICKNESS, SPIN_SPARK_THICKNESS, SPIN_SPARK_LENGTH * (1 - cycle * 0.5))
			sp.CFrame = CFrame.lookAt(pt, pt + tangent)
			sp.Transparency = 0.15 + cycle * 0.82
		end
	end
end

local function drawSpinRim(rimSegs: { Part }, pos: Vector3, clock: number)
	for k, seg in ipairs(rimSegs) do
		if seg.Parent then
			local a = -clock * SPIN_RIM_SPEED + (k / SPIN_RIM_SEGS) * math.pi * 2
			local pt =
				Vector3.new(pos.X + math.cos(a) * SPIN_RIM_RADIUS, SPIN_RIM_Y, pos.Z + math.sin(a) * SPIN_RIM_RADIUS)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			seg.Size = SPIN_RIM_SIZE
			seg.CFrame = CFrame.lookAt(pt, pt + tangent)
			seg.Transparency = 0.58 + 0.14 * math.sin(clock * 18 + k)
		end
	end
end

function EnemyTelegraphs.updateSpinTrails(rig: Rig, pos: Vector3, phase: any, clock: number)
	if phase ~= "spin" then
		clearRigPart(rig, "spinRing")
		clearRigPartList(rig, "spinTrails")
		clearRigPartList(rig, "spinSparks")
		clearRigPartList(rig, "spinRimSegs")
		return
	end

	local trails, sparks, rimSegs = ensureSpinParts(rig)
	local baseAngle = clock * SPIN_SPEED
	drawSpinBlades(trails, pos, baseAngle)
	drawSpinSparks(sparks, pos, baseAngle, clock)
	drawSpinRim(rimSegs, pos, clock)
end

local function updateBossCone(rig: Rig, model: Model, pos: Vector3, phase: any, phaseProgress: number)
	if phase ~= "bossConeWindup" then
		clearRigPartList(rig, "bossConeArc")
		return
	end
	local dirAttr = model:GetAttribute(Attr.Enemy.BossConeDir)
	local coneRange = model:GetAttribute(Attr.Enemy.BossConeRange)
	local coneArc = model:GetAttribute(Attr.Enemy.BossConeArc)
	if typeof(dirAttr) ~= "Vector3" then
		return
	end
	local flatDir = Vector3.new(dirAttr.X, 0, dirAttr.Z)
	if flatDir.Magnitude <= 1e-3 then
		return
	end
	local dir = flatDir.Unit
	local range = if type(coneRange) == "number" then coneRange else BOSS_CONE_DEFAULT_RANGE
	local halfArc = math.rad((if type(coneArc) == "number" then coneArc else BOSS_CONE_DEFAULT_ARC) * 0.5)
	local fan = rig.bossConeArc
	if not fan then
		local created: { Part } = {}
		for i = 1, BOSS_CONE_RAYS do
			local isEdge = i == 1 or i == BOSS_CONE_RAYS
			local color = if isEdge then BOSS_CONE_EDGE_COLOR else BOSS_CONE_COLOR
			table.insert(
				created,
				makeVfxPart({
					name = `BossConeGuide_{i}`,
					color = color,
					material = Enum.Material.Neon,
					transparency = 0.55,
				})
			)
		end
		rig.bossConeArc = created
		fan = created
	end
	for i, ray in ipairs(fan :: { Part }) do
		if ray.Parent then
			local frac = (i - 1) / (BOSS_CONE_RAYS - 1)
			local theta = -halfArc + frac * (halfArc * 2)
			local c, s = math.cos(theta), math.sin(theta)
			local rayDir = Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
			local len = range * (0.45 + 0.55 * phaseProgress)
			local mid = Vector3.new(pos.X, BOSS_CONE_Y, pos.Z) + rayDir * (len * 0.5)
			local isEdge = i == 1 or i == BOSS_CONE_RAYS
			ray.Size = Vector3.new(if isEdge then BOSS_CONE_EDGE_WIDTH else BOSS_CONE_WIDTH, BOSS_CONE_HEIGHT, len)
			ray.CFrame = CFrame.lookAt(mid, mid + rayDir)
			ray.Transparency = 0.65 - 0.36 * phaseProgress
		end
	end
end

local function updateBossLeap(rig: Rig, model: Model, phase: any, phaseProgress: number, clock: number)
	local leapTarget = model:GetAttribute(Attr.Enemy.BossLeapTarget)
	if (phase == "bossLeapWindup" or phase == "bossLeap") and typeof(leapTarget) == "Vector3" then
		local radiusAttr = model:GetAttribute(Attr.Enemy.BossLeapRadius)
		local leapDiam = (
			if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else BOSS_LEAP_DEFAULT_RADIUS
		) * 2
		local fillFrac = if phase == "bossLeapWindup"
			then phaseProgress * BOSS_LEAP_WINDUP_FILL
			else BOSS_LEAP_WINDUP_FILL + phaseProgress * 0.55
		updateConcentricDiscs(rig, BOSS_LEAP_DISC_SPEC, leapTarget.X, leapTarget.Z, leapDiam, fillFrac, clock)
	else
		clearRigPart(rig, "bossLeapOuter")
		clearRigPart(rig, "bossLeapInner")
	end
end

local function updateBossNova(rig: Rig, pos: Vector3, phase: any, phaseProgress: number, clock: number)
	if phase == "bossNovaWindup" then
		local ring = ensureRigPart(rig, BOSS_NOVA_SPEC)
		local diam = BOSS_NOVA_MIN_DIAMETER + BOSS_NOVA_SHRINK * (1 - phaseProgress) + math.sin(clock * 28) * 0.8
		ring.Size = Vector3.new(diam, BOSS_NOVA_HEIGHT, diam)
		ring.CFrame = CFrame.new(pos.X, BOSS_NOVA_Y, pos.Z)
		ring.Transparency = 0.55 - 0.35 * phaseProgress
	else
		clearRigPart(rig, "bossNovaRing")
	end
end

-- Sweeping photonic laser beam: thin guide while charging, thick beam + ForceField sheath + ground scorch while live.
local function updateBossSweep(rig: Rig, model: Model, pos: Vector3, phase: any, phaseProgress: number, clock: number)
	local sweepDir = model:GetAttribute(Attr.Enemy.SweepDir)
	local flatSweep = if typeof(sweepDir) == "Vector3" then Vector3.new(sweepDir.X, 0, sweepDir.Z) else nil
	if (phase == "mySweepWindup" or phase == "mySweep") and flatSweep and flatSweep.Magnitude > 1e-3 then
		local beam = ensureRigPart(rig, BOSS_SWEEP_BEAM_SPEC)
		local unit = flatSweep.Unit
		local rangeAttr = model:GetAttribute(Attr.Enemy.SweepRange)
		local range = if type(rangeAttr) == "number" and rangeAttr > 0 then rangeAttr else BOSS_SWEEP_DEFAULT_RANGE
		local active = phase == "mySweep" or model:GetAttribute(Attr.Enemy.SweepActive) == true
		local thickness = if active then 1.65 + 0.3 * math.sin(clock * 36) else 0.32 + phaseProgress * 0.3
		local origin = Vector3.new(pos.X, BOSS_SWEEP_ORIGIN_Y, pos.Z)
		local mid = origin + unit * (range * 0.5)
		local cylCf = CFrame.lookAt(mid, mid + unit) * BEAM_CYL_ROT
		beam.Size = Vector3.new(range, thickness, thickness)
		beam.CFrame = cylCf
		beam.Color = if active then BOSS_SWEEP_ACTIVE_COLOR else BOSS_MY_COLOR
		beam.Transparency = if active then 0.04 else 0.45 - 0.25 * phaseProgress

		if active then
			local sheath = ensureRigPart(rig, BOSS_SWEEP_SHEATH_SPEC)
			local outerThick = thickness * 2.15
			sheath.Size = Vector3.new(range, outerThick, outerThick)
			sheath.CFrame = cylCf
			if clock - rig.lastStepVfxAt >= 0.075 then
				rig.lastStepVfxAt = clock
				local scorchPt = Vector3.new(origin.X, 0.35, origin.Z) + unit * (range * (0.28 + math.random() * 0.65))
				Vfx.burst({
					position = scorchPt,
					color = BOSS_SWEEP_ACTIVE_COLOR,
					fadeTo = BOSS_MY_COLOR,
					count = 5,
					speed = NumberRange.new(10, 22),
					lifetime = NumberRange.new(0.16, 0.3),
					size = 0.45,
					spread = 55,
					gravity = 24,
					drag = 3,
				})
			end
		else
			clearRigPart(rig, "bossSweepOuter")
		end
	else
		clearRigPart(rig, "bossSweepBeam")
		clearRigPart(rig, "bossSweepOuter")
	end
end

local function updateBossDash(rig: Rig, model: Model, pos: Vector3, phase: any, phaseProgress: number)
	local dashDir = model:GetAttribute(Attr.Enemy.MyDashDir)
	local flatDash = if typeof(dashDir) == "Vector3" then Vector3.new(dashDir.X, 0, dashDir.Z) else nil
	if phase == "myDashWindup" and flatDash and flatDash.Magnitude > 1e-3 then
		local line = ensureRigPart(rig, BOSS_DASH_SPEC)
		local unit = flatDash.Unit
		local len = BOSS_DASH_LENGTH * (0.4 + 0.6 * phaseProgress)
		local mid = Vector3.new(pos.X, BOSS_DASH_Y, pos.Z) + unit * (len * 0.5)
		line.Size = Vector3.new(BOSS_DASH_WIDTH, BOSS_DASH_HEIGHT, len)
		line.CFrame = CFrame.lookAt(mid, mid + unit)
		line.Transparency = 0.64 - 0.38 * phaseProgress
	else
		clearRigPart(rig, "bossDashLine")
	end
end

function EnemyTelegraphs.updateBossTelegraphs(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	clock: number
)
	updateBossCone(rig, model, pos, phase, phaseProgress)
	updateBossLeap(rig, model, phase, phaseProgress, clock)
	updateBossNova(rig, pos, phase, phaseProgress, clock)
	updateBossSweep(rig, model, pos, phase, phaseProgress, clock)
	updateBossDash(rig, model, pos, phase, phaseProgress)
end

local function clearVoltaicArcs(rig: Rig)
	if rig.contactAoE then
		rig.contactAoE:release()
		rig.contactAoE = nil
	end
	clearRigPartList(rig, "contactArcs")
	clearRigPartList(rig, "contactBolts")
	clearRigPartList(rig, "contactSparks")
	clearRigPart(rig, "contactLight")
end

local function ensureVoltaicParts(rig: Rig, contactRadius: number): ({ Part }, { Part }, { Part })
	local bolts = rig.contactBolts
	if not bolts then
		local created: { Part } = {}
		for i = 1, VOLTAIC_BOLTS * VOLTAIC_SEGS_PER_BOLT do
			table.insert(
				created,
				makeVfxPart({
					name = `VoltaicBolt_{i}`,
					color = VOLTAIC_BOLT_COLOR,
					material = Enum.Material.Neon,
					transparency = 0.08,
				})
			)
		end
		rig.contactBolts = created
		bolts = created
	end
	local arcs = rig.contactArcs
	if not arcs then
		local created: { Part } = {}
		for i = 1, VOLTAIC_COIL_SEGS do
			local c = if i <= 6 then VOLTAIC_COIL_PRIMARY else VOLTAIC_COIL_SECONDARY
			table.insert(
				created,
				makeVfxPart({
					name = `VoltaicCoilArc_{i}`,
					color = c,
					material = Enum.Material.Neon,
					transparency = 0.24,
				})
			)
		end
		rig.contactArcs = created
		arcs = created
	end
	local sparks = rig.contactSparks
	if not sparks then
		local created: { Part } = {}
		for i = 1, VOLTAIC_BOLTS do
			table.insert(
				created,
				makeVfxPart({
					name = `VoltaicSpark_{i}`,
					color = VOLTAIC_SPARK_COLOR,
					material = Enum.Material.Neon,
					shape = Enum.PartType.Ball,
					transparency = 0.16,
				})
			)
		end
		rig.contactSparks = created
		sparks = created
	end
	if not rig.contactLight or not rig.contactLight.Parent then
		local pl = Instance.new("PointLight")
		pl.Name = "VoltaicArcLight"
		pl.Color = VOLTAIC_LIGHT_COLOR
		pl.Range = contactRadius * VOLTAIC_LIGHT_RANGE_SCALE
		pl.Brightness = VOLTAIC_LIGHT_BRIGHTNESS
		pl.Shadows = false
		pl.Parent = rig.body
		rig.contactLight = pl
	end
	return bolts :: { Part }, arcs :: { Part }, sparks :: { Part }
end

local function reseedVoltaicBolts(rig: Rig, clock: number, isActive: boolean)
	if clock < rig.nextBoltReseedAt and #rig.boltSeeds == VOLTAIC_BOLTS then
		return
	end
	rig.nextBoltReseedAt = clock + (if isActive then VOLTAIC_RESEED_ACTIVE else VOLTAIC_RESEED_IDLE)
	table.clear(rig.boltSeeds)
	for b = 1, VOLTAIC_BOLTS do
		table.insert(rig.boltSeeds, {
			angle = (b / VOLTAIC_BOLTS) * math.pi * 2 + (math.random() - 0.5) * 0.9,
			distFrac = if isActive then (0.76 + math.random() * 0.3) else (0.38 + math.random() * 0.36),
			jitter1 = Vector3.new(
				(math.random() - 0.5) * 2.8,
				(math.random() - 0.35) * 2.4,
				(math.random() - 0.5) * 2.8
			),
			jitter2 = Vector3.new(
				(math.random() - 0.5) * 3.0,
				(math.random() - 0.45) * 2.1,
				(math.random() - 0.5) * 3.0
			),
			colorIdx = math.random(1, 3),
		})
	end
end

local function drawVoltaicCoils(
	arcs: { Part },
	originBody: Vector3,
	contactRadius: number,
	isActive: boolean,
	phaseProgress: number,
	clock: number
)
	local coilR = if isActive then (contactRadius * 0.58) else (contactRadius * (0.68 - phaseProgress * 0.28))
	for ringIdx = 0, 1 do
		local tilt = CFrame.Angles(
			math.rad(if ringIdx == 0 then 34 else -38),
			clock * (if ringIdx == 0 then 4.2 else -5.1) + ringIdx * 1.4,
			math.rad(if ringIdx == 0 then 22 else -26)
		)
		local basis = CFrame.new(originBody) * tilt
		for s = 1, 6 do
			local segPart = arcs[ringIdx * 6 + s]
			if segPart and segPart.Parent then
				local a0 = (s - 1) / 6 * math.pi * 2
				local a1 = (s - 0.25) / 6 * math.pi * 2
				local p0 = basis * Vector3.new(math.cos(a0) * coilR, 0, math.sin(a0) * coilR)
				local p1 = basis * Vector3.new(math.cos(a1) * coilR, 0, math.sin(a1) * coilR)
				Vfx.positionSegment(segPart, p0, p1, if isActive then 0.24 else 0.15)
				segPart.Color = if not isActive
					then VOLTAIC_IDLE_COLOR
					elseif ringIdx == 0 then VOLTAIC_COIL_PRIMARY
					else VOLTAIC_COIL_SECONDARY
				segPart.Transparency = if isActive
					then (0.16 + 0.16 * math.sin(clock * 24 + s + ringIdx * 3))
					else (0.48 - phaseProgress * 0.25)
			end
		end
	end
end

local function drawVoltaicBolts(
	rig: Rig,
	bolts: { Part },
	sparks: { Part },
	pos: Vector3,
	originBody: Vector3,
	contactRadius: number,
	isActive: boolean,
	phaseProgress: number
)
	for b = 1, VOLTAIC_BOLTS do
		local seed = rig.boltSeeds[b]
		local rEnd = contactRadius * seed.distFrac * (if isActive then 1 else (0.48 + 0.52 * phaseProgress))
		local endPt: Vector3
		local startPt: Vector3
		if isActive and b >= VOLTAIC_BOLTS - 1 then
			-- Two perimeter-to-perimeter chain arcs whipping horizontally around the outside.
			local i1 = if b == VOLTAIC_BOLTS then 1 else 2
			local i2 = if b == VOLTAIC_BOLTS then 3 else 5
			local s1 = rig.boltSeeds[i1]
			local s2 = rig.boltSeeds[i2]
			local arcY = if b == VOLTAIC_BOLTS then 1.35 else 2.25
			startPt = Vector3.new(
				pos.X + math.cos(s1.angle) * contactRadius * VOLTAIC_CHAIN_RADIUS,
				arcY,
				pos.Z + math.sin(s1.angle) * contactRadius * VOLTAIC_CHAIN_RADIUS
			)
			endPt = Vector3.new(
				pos.X + math.cos(s2.angle) * contactRadius * VOLTAIC_CHAIN_RADIUS,
				arcY,
				pos.Z + math.sin(s2.angle) * contactRadius * VOLTAIC_CHAIN_RADIUS
			)
		else
			startPt = originBody
				+ Vector3.new(math.cos(seed.angle) * 0.95, (b % 2 - 0.5) * 1.0, math.sin(seed.angle) * 0.95)
			endPt = Vector3.new(
				pos.X + math.cos(seed.angle) * rEnd,
				if isActive then 0.32 else (1.1 + (b % 2) * 1.1),
				pos.Z + math.sin(seed.angle) * rEnd
			)
		end

		boltPoints[1] = startPt
		boltPoints[2] = startPt:Lerp(endPt, 0.28) + seed.jitter1 * (if isActive then 0.9 else 0.48)
		boltPoints[3] = startPt:Lerp(endPt, 0.56) + seed.jitter2 * (if isActive then 1.0 else 0.52)
		boltPoints[4] = startPt:Lerp(endPt, 0.82) - seed.jitter1 * (if isActive then 0.6 else 0.32)
		boltPoints[5] = endPt

		local boltColor = if not isActive then VOLTAIC_IDLE_COLOR else VOLTAIC_ACTIVE_COLORS[seed.colorIdx]
		local baseThick = if isActive then VOLTAIC_ACTIVE_THICKNESS else VOLTAIC_IDLE_THICKNESS

		for s = 1, VOLTAIC_SEGS_PER_BOLT do
			local segPart = bolts[(b - 1) * VOLTAIC_SEGS_PER_BOLT + s]
			if segPart and segPart.Parent then
				Vfx.positionSegment(segPart, boltPoints[s], boltPoints[s + 1], baseThick * (1.12 - s * 0.14))
				segPart.Color = boltColor
				segPart.Transparency = if isActive then 0.04 else 0.24
			end
		end

		local sp = sparks[b]
		if sp and sp.Parent then
			local sz = if isActive then (0.5 + math.random() * 0.62) else (0.28 + phaseProgress * 0.28)
			sp.Size = Vector3.one * sz
			sp.Position = endPt
			sp.Color = boltColor
			sp.Transparency = if isActive then 0.1 else 0.42
		end
	end
end

-- Voltaico (`contact`) high-voltage Tesla cage: pooled electric rune floor (`voltaicStorm`) +
-- 7 jagged lightning bolts + 2 tilted counter-rotating 3D coil rings + live scorch/charge sparks.
function EnemyTelegraphs.updateVoltaicArcs(
	rig: Rig,
	model: Model,
	pos: Vector3,
	phase: any,
	phaseProgress: number,
	dt: number,
	clock: number
)
	if phase ~= "contactWindup" and phase ~= "contactActive" then
		clearVoltaicArcs(rig)
		return
	end

	local radiusAttr = model:GetAttribute(Attr.Enemy.ContactRadius)
	local contactRadius = if type(radiusAttr) == "number" and radiusAttr > 0 then radiusAttr else VOLTAIC_DEFAULT_RADIUS
	local isActive = phase == "contactActive"

	local floorPos = Vector3.new(pos.X, 0, pos.Z)
	if not rig.contactAoE then
		rig.contactAoE = GroundAoE.acquire("voltaicStorm", floorPos, contactRadius)
	end
	if rig.contactAoE then
		rig.contactAoE:reposition(floorPos, contactRadius)
		rig.contactAoE:step(dt, clock, phaseProgress, isActive, 0)
	end

	local bolts, arcs, sparks = ensureVoltaicParts(rig, contactRadius)
	reseedVoltaicBolts(rig, clock, isActive)

	local light = rig.contactLight
	if light then
		light.Color = if isActive then VOLTAIC_LIGHT_ACTIVE else VOLTAIC_IDLE_COLOR
		light.Brightness = if isActive then (2.6 + math.random() * 1.8) else (1.0 + phaseProgress * 1.6)
	end

	local originBody = Vector3.new(pos.X, pos.Y + VOLTAIC_BODY_LIFT, pos.Z)
	if clock - rig.lastStepVfxAt >= (if isActive then 0.14 else 0.17) then
		rig.lastStepVfxAt = clock
		local a = math.random() * math.pi * 2
		if isActive then
			local scorchPt = Vector3.new(
				pos.X + math.cos(a) * contactRadius * (0.72 + math.random() * 0.25),
				0.32,
				pos.Z + math.sin(a) * contactRadius * (0.72 + math.random() * 0.25)
			)
			Vfx.burst({
				position = scorchPt,
				color = VOLTAIC_SPARK_COLOR,
				fadeTo = VOLTAIC_SCORCH_END,
				count = 5,
				speed = NumberRange.new(8, 18),
				lifetime = NumberRange.new(0.14, 0.26),
				size = 0.36,
				spread = 65,
				drag = 5,
			})
		else
			local pullR = contactRadius * (1.15 - phaseProgress * 0.45)
			Vfx.lightning({
				from = Vector3.new(pos.X + math.cos(a) * pullR, 0.4 + math.random() * 1.4, pos.Z + math.sin(a) * pullR),
				to = originBody,
				color = VOLTAIC_IDLE_COLOR,
				coreColor = VOLTAIC_PULL_CORE,
				duration = 0.16,
				segments = 4,
				jitter = 0.9,
				thickness = 0.2,
				branches = 1,
			})
		end
	end

	drawVoltaicCoils(arcs, originBody, contactRadius, isActive, phaseProgress, clock)
	drawVoltaicBolts(rig, bolts, sparks, pos, originBody, contactRadius, isActive, phaseProgress)
end

return EnemyTelegraphs
