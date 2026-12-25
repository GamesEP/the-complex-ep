--!strict
--[[
	Voltaico's (`contact`) lightning cage: a pooled electric rune floor, seven jagged bolts, two
	tilted counter-rotating coil rings and the sparks at the bolts' ends.

	`update` runs every frame for every rig, like the rest of the telegraphs: it builds the cage the
	first frame the contact phase is live and clears it the first frame it is not. One cage is 47
	parts redrawn every frame, so they go through a `PartBatch`. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local Vfx = require(Client.core.Vfx)
local PartBatch = require(Client.core.Vfx.PartBatch)

local Types = require(script.Parent.Types)

type Rig = Types.Rig

local VoltaicCage = {}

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
local ARC_OFFSET = VOLTAIC_BOLTS * VOLTAIC_SEGS_PER_BOLT
local SPARK_OFFSET = ARC_OFFSET + VOLTAIC_COIL_SEGS

-- Scratch for one bolt's five vertices, reused every frame instead of allocated per bolt.
local boltPoints: { Vector3 } = table.create(5)

local makeVfxPart: Types.MakeVfxPart = nil :: any
local clearRigPart: (rig: Rig, field: string) -> () = nil :: any
local clearRigPartList: (rig: Rig, field: string) -> () = nil :: any

function VoltaicCage.init(context: Types.Context)
	makeVfxPart = context.makeVfxPart
	clearRigPart = context.clearRigPart
	clearRigPartList = context.clearRigPartList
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
	rig.contactBatch = nil
end

-- The batch holds the bolts, then the coil arcs, then the sparks (`ARC_OFFSET`, `SPARK_OFFSET`).
local function ensureVoltaicParts(rig: Rig, contactRadius: number): PartBatch.PartBatch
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
	local batch = rig.contactBatch
	if not batch then
		local parts: { Part } = table.clone(bolts :: { Part })
		table.move(arcs :: { Part }, 1, VOLTAIC_COIL_SEGS, ARC_OFFSET + 1, parts)
		table.move(sparks :: { Part }, 1, VOLTAIC_BOLTS, SPARK_OFFSET + 1, parts)
		batch = PartBatch.new(parts)
		rig.contactBatch = batch
	end
	return batch :: PartBatch.PartBatch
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
	batch: PartBatch.PartBatch,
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
			local a0 = (s - 1) / 6 * math.pi * 2
			local a1 = (s - 0.25) / 6 * math.pi * 2
			local p0 = basis * Vector3.new(math.cos(a0) * coilR, 0, math.sin(a0) * coilR)
			local p1 = basis * Vector3.new(math.cos(a1) * coilR, 0, math.sin(a1) * coilR)
			local color = if not isActive
				then VOLTAIC_IDLE_COLOR
				elseif ringIdx == 0 then VOLTAIC_COIL_PRIMARY
				else VOLTAIC_COIL_SECONDARY
			local transparency = if isActive
				then (0.16 + 0.16 * math.sin(clock * 24 + s + ringIdx * 3))
				else (0.48 - phaseProgress * 0.25)
			local index = ARC_OFFSET + ringIdx * 6 + s
			PartBatch.segment(batch, index, p0, p1, if isActive then 0.24 else 0.15, color, transparency)
		end
	end
end

local function drawVoltaicBolts(
	rig: Rig,
	batch: PartBatch.PartBatch,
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
			PartBatch.segment(
				batch,
				(b - 1) * VOLTAIC_SEGS_PER_BOLT + s,
				boltPoints[s],
				boltPoints[s + 1],
				baseThick * (1.12 - s * 0.14),
				boltColor,
				if isActive then 0.04 else 0.24
			)
		end

		local sz = if isActive then (0.5 + math.random() * 0.62) else (0.28 + phaseProgress * 0.28)
		PartBatch.set(
			batch,
			SPARK_OFFSET + b,
			CFrame.new(endPt),
			Vector3.one * sz,
			boltColor,
			if isActive then 0.1 else 0.42
		)
	end
end

-- Voltaico (`contact`) high-voltage Tesla cage: pooled electric rune floor (`voltaicStorm`) +
-- 7 jagged lightning bolts + 2 tilted counter-rotating 3D coil rings + live scorch/charge sparks.
function VoltaicCage.update(rig: Rig, pos: Vector3, phase: any, phaseProgress: number, dt: number, clock: number)
	if phase ~= "contactWindup" and phase ~= "contactActive" then
		clearVoltaicArcs(rig)
		return
	end

	local radiusAttr = rig.attrs[Attr.Enemy.ContactRadius]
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

	local batch = ensureVoltaicParts(rig, contactRadius)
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

	drawVoltaicCoils(batch, originBody, contactRadius, isActive, phaseProgress, clock)
	drawVoltaicBolts(rig, batch, pos, originBody, contactRadius, isActive, phaseProgress)
	PartBatch.flush(batch)
end

return VoltaicCage
