--!strict
--[[
	Barrera (`protectField`): cathedral stained-glass cut icosahedron (`VfxProtectBarrier.rbxmx`)
	with dark lead ribs, dual translucent panels, camera Fresnel shimmer sweep, sealed floor ring,
	progressive facet shattering as `ProtectShieldHP` drops, hit ripples, and full break burst.
	See docs/abilities.md and docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local Common = require(script.Parent.Common)

local rootOfPlayer = Common.rootOfPlayer

local BarrierVfx = {}

local PREFAB_NAME = "VfxProtectBarrier"
local CRYSTAL_WHITE = Color3.fromRGB(245, 250, 255)
local SHARD_WHITE = Color3.fromRGB(245, 248, 255)
local FLOOR_RING_Y = 0.22
local CAST_FLOOR_Y = 0.28
local BREAK_FLOOR_Y = 0.30
local MIN_FADE_SECONDS = 0.01
local DEPLETE_GRACE_SECONDS = 0.15
local HIT_FLASH_DURATION = 0.22
local HIT_FLASH_STRENGTH = 0.34
local STRAIN_INTEGRITY_CUTOFF = 0.65
local LEAD_FRACTURE_CUTOFF = 0.40
local MOTES_DISABLE_FADE = 0.35
local DEFAULT_CAM_OFFSET = Vector3.new(0, 40, 40)

-- Scattered fracture order across the 15 facets so hits shatter stained-glass panels organically
-- around the dome instead of peeling sequentially in a circle.
local FACET_FRACTURE_RANK: { [number]: number } = {
	[11] = 1,
	[6] = 2,
	[14] = 3,
	[2] = 4,
	[9] = 5,
	[13] = 6,
	[4] = 7,
	[7] = 8,
	[15] = 9,
	[1] = 10,
	[10] = 11,
	[12] = 12,
	[3] = 13,
	[8] = 14,
	[5] = 15,
}

type BarrierFacet = {
	index: number,
	fractureRank: number,
	color: Color3,
	shattered: boolean,
	glassA: BasePart?,
	glassB: BasePart?,
	fieldA: BasePart,
	fieldB: BasePart,
	localCenter: Vector3,
	localNormal: Vector3,
	azimuth: number,
	elevation: number,
}

type BarrierParts = {
	leadParts: { BasePart },
	facets: { BarrierFacet },
	baseSeal: BasePart?,
	light: PointLight?,
	motes: ParticleEmitter?,
}

type ActiveBarrier = {
	model: Model,
	conn: RBXScriptConnection,
	circle: Vfx.Circle,
	lastHitAt: number?,
}

local activeRigs: { [Instance]: ActiveBarrier } = {}

local function stopRig(key: Instance)
	local existing = activeRigs[key]
	if existing then
		existing.conn:Disconnect()
		existing.circle:destroy()
		if existing.model.Parent then
			existing.model:Destroy()
		end
		activeRigs[key] = nil
	end
end

Players.PlayerRemoving:Connect(function(leaving: Player)
	local char = leaving.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if root then
		stopRig(root)
	end
end)

local function stainedGlassColor(facetIndex: number): Color3
	local cfg = Config.VFX_PROTECT_BARRIER
	if facetIndex <= 5 then
		return if facetIndex % 2 == 0 then cfg.amberColor else cfg.cobaltColor
	elseif facetIndex <= 10 then
		return if (facetIndex - 5) % 2 == 0 then cfg.crimsonColor else cfg.cobaltColor
	elseif facetIndex == 12 then
		return cfg.amberColor
	elseif facetIndex == 14 then
		return cfg.crimsonColor
	end
	return cfg.cobaltColor
end

local function shatterFacetVisual(worldCenter: Vector3, color: Color3)
	Vfx.debris({
		origin = worldCenter,
		count = 4,
		radius = 0.8,
		color = color,
		accentColor = SHARD_WHITE,
		speed = 16,
		upSpeed = 9,
		duration = 0.42,
		size = 0.42,
		stretch = true,
	})
	Vfx.burst({
		position = worldCenter,
		color = CRYSTAL_WHITE,
		fadeTo = color,
		count = 6,
		speed = NumberRange.new(8, 16),
		lifetime = NumberRange.new(0.18, 0.34),
		size = 0.34,
		drag = 5,
	})
end

local function buildFacetList(
	rootCF: CFrame,
	fieldA: { [number]: BasePart },
	fieldB: { [number]: BasePart },
	glassA: { [number]: BasePart },
	glassB: { [number]: BasePart }
): { BarrierFacet }
	local facets: { BarrierFacet } = {}
	for idx, partA in pairs(fieldA) do
		local partB = fieldB[idx]
		if partB then
			local localCenter = rootCF:PointToObjectSpace((partA.Position + partB.Position) * 0.5)
			local localNormal = if localCenter.Magnitude > 1e-4 then localCenter.Unit else Vector3.yAxis
			table.insert(facets, {
				index = idx,
				fractureRank = FACET_FRACTURE_RANK[idx] or idx,
				color = stainedGlassColor(idx),
				shattered = false,
				glassA = glassA[idx],
				glassB = glassB[idx],
				fieldA = partA,
				fieldB = partB,
				localCenter = localCenter,
				localNormal = localNormal,
				azimuth = math.atan2(localNormal.Z, localNormal.X),
				elevation = localNormal.Y,
			})
		end
	end
	return facets
end

local function collectBarrierParts(barrierModel: Model): BarrierParts
	local cfg = Config.VFX_PROTECT_BARRIER
	-- Rojo 7 live-sync can drop `Model.PrimaryPart` on `.rbxmx` imports; restore it by name so
	-- `PivotTo` always rotates cleanly around `Root`.
	local rootCandidate = barrierModel.PrimaryPart or barrierModel:FindFirstChild("Root")
	local rootPart: BasePart? = if rootCandidate and rootCandidate:IsA("BasePart") then rootCandidate else nil
	if rootPart then
		barrierModel.PrimaryPart = rootPart
		barrierModel.WorldPivot = rootPart.CFrame
	end
	local rootCF = if rootPart then rootPart.CFrame else CFrame.identity
	local leadParts: { BasePart } = {}
	local fieldA: { [number]: BasePart } = {}
	local fieldB: { [number]: BasePart } = {}
	local glassA: { [number]: BasePart } = {}
	local glassB: { [number]: BasePart } = {}
	local baseSeal: BasePart? = nil
	local light: PointLight? = nil
	local motes: ParticleEmitter? = nil

	if rootPart then
		local foundLight = rootPart:FindFirstChild("BarrierLight")
		if foundLight and foundLight:IsA("PointLight") then
			foundLight.Color = cfg.lightColor
			foundLight.Range = cfg.lightRange
			foundLight.Brightness = 0
			light = foundLight
		end
		local foundMotes = rootPart:FindFirstChild("CrystalMotes")
		if foundMotes and foundMotes:IsA("ParticleEmitter") then
			foundMotes.Enabled = true
			motes = foundMotes
		end
	end

	for _, child in ipairs(barrierModel:GetChildren()) do
		if child:IsA("BasePart") and child ~= rootPart then
			if child.Name == "BaseSeal" then
				child.Color = cfg.cobaltColor
				child.Transparency = 1
				baseSeal = child
			else
				local layer, idxStr, half = string.match(child.Name, "^(Facet|Glass)_(%d+)_([AB])$")
				local idx = if idxStr then tonumber(idxStr) else nil
				if layer and idx and half then
					child.Color = stainedGlassColor(idx)
					child.Transparency = 1
					if layer == "Facet" then
						if half == "A" then
							fieldA[idx] = child
						else
							fieldB[idx] = child
						end
					elseif half == "A" then
						glassA[idx] = child
					else
						glassB[idx] = child
					end
				else
					child.Color = cfg.leadColor
					child.Transparency = 1
					table.insert(leadParts, child)
				end
			end
		end
	end

	return {
		leadParts = leadParts,
		facets = buildFacetList(rootCF, fieldA, fieldB, glassA, glassB),
		baseSeal = baseSeal,
		light = light,
		motes = motes,
	}
end

local function updateFacets(
	facets: { BarrierFacet },
	barrierCF: CFrame,
	rotCF: CFrame,
	camPos: Vector3,
	shatteredCutoff: number,
	elapsed: number,
	fade: number,
	pulse: number,
	hitFlash: number,
	strainFlicker: number
)
	local cfg = Config.VFX_PROTECT_BARRIER
	for _, facet in ipairs(facets) do
		local worldCenter = barrierCF:PointToWorldSpace(facet.localCenter)
		if facet.fractureRank <= shatteredCutoff then
			if not facet.shattered then
				facet.shattered = true
				facet.fieldA.Transparency = 1
				facet.fieldB.Transparency = 1
				if facet.glassA and facet.glassB then
					facet.glassA.Transparency = 1
					facet.glassB.Transparency = 1
				end
				shatterFacetVisual(worldCenter, facet.color)
			end
			continue
		end

		local worldNormal = rotCF:VectorToWorldSpace(facet.localNormal)
		local toCam = camPos - worldCenter
		local ndotv = if toCam.Magnitude > 1e-4 then math.abs(worldNormal:Dot(toCam.Unit)) else 1
		local fresnel = math.pow(math.clamp(1 - ndotv, 0, 1), cfg.fresnelPower)
		local sweepWave = math.sin(elapsed * cfg.shimmerSpeed + facet.azimuth * 2 + facet.elevation * 1.5)
		local sweep = math.pow(math.max(0, sweepWave), 4)

		local fieldBase = cfg.fieldCenterTransparency
			+ (cfg.fieldEdgeTransparency - cfg.fieldCenterTransparency) * fresnel
			- sweep * cfg.shimmerStrength
			- hitFlash
			+ pulse
			+ strainFlicker
		local fieldT = math.clamp(fieldBase + (1 - fieldBase) * fade, 0.04, 1)
		facet.fieldA.Transparency = fieldT
		facet.fieldB.Transparency = fieldT

		if facet.glassA and facet.glassB then
			local glassBase = cfg.glassCenterTransparency
				+ (cfg.glassEdgeTransparency - cfg.glassCenterTransparency) * fresnel
				- sweep * (cfg.shimmerStrength * 0.65)
				- hitFlash * 0.5
				+ pulse * 0.5
			local glassT = math.clamp(glassBase + (1 - glassBase) * fade, 0.18, 1)
			facet.glassA.Transparency = glassT
			facet.glassB.Transparency = glassT
		end
	end
end

local function spawnCastVisuals(root: BasePart, casterRoot: BasePart?)
	local cfg = Config.VFX_PROTECT_BARRIER
	if casterRoot and casterRoot ~= root then
		Vfx.tether({
			from = casterRoot,
			to = root,
			color = cfg.cobaltColor,
			coreColor = cfg.amberColor,
			duration = 0.50,
			width = 0.78,
			curve = 3.2,
		})
	end
	Vfx.ring({
		position = Vector3.new(root.Position.X, CAST_FLOOR_Y, root.Position.Z),
		from = 1.4,
		to = cfg.radius + 1.8,
		color = cfg.cobaltColor,
		duration = 0.36,
		width = 0.55,
	})
	Vfx.burst({
		position = root.Position,
		color = cfg.amberColor,
		fadeTo = cfg.cobaltColor,
		count = 16,
		speed = NumberRange.new(6, 13),
		lifetime = NumberRange.new(0.32, 0.55),
		size = 0.38,
		gravity = -4,
	})
	Vfx.flash({
		position = root.Position,
		color = cfg.lightColor,
		range = 15,
		brightness = 2.8,
		duration = 0.28,
	})
end

local function attachBarrierToPlayer(targetPlayer: Player, root: BasePart, template: Model, seconds: number)
	local cfg = Config.VFX_PROTECT_BARRIER
	local fadeInSec = math.max(cfg.fadeInSeconds, MIN_FADE_SECONDS)
	local fadeOutSec = math.max(cfg.fadeOutSeconds, MIN_FADE_SECONDS)

	local barrierModel = template:Clone()
	barrierModel.Name = "ProtectStainedGlassBarrier"
	local parts = collectBarrierParts(barrierModel)
	barrierModel:PivotTo(CFrame.new(root.Position + Vector3.new(0, cfg.offsetY, 0)))
	barrierModel.Parent = workspace

	local floorRing = Vfx.circle(cfg.cobaltColor, true)
	local startedAt = os.clock()
	local facetCount = math.max(#parts.facets, 1)
	local leadCount = math.max(#parts.leadParts, 1)
	local entry: ActiveBarrier
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		local elapsed = clock - startedAt
		local rawHp = targetPlayer:GetAttribute(Attr.Player.ProtectShieldHP)
		local rawMax = targetPlayer:GetAttribute(Attr.Player.ProtectShieldMaxHP)
		local shieldDepleted = elapsed > DEPLETE_GRACE_SECONDS and type(rawHp) == "number" and rawHp <= 0
		if elapsed >= seconds or shieldDepleted or not root:IsDescendantOf(workspace) or not barrierModel.Parent then
			conn:Disconnect()
			floorRing:destroy()
			if activeRigs[root] == entry then
				activeRigs[root] = nil
			end
			if barrierModel.Parent then
				barrierModel:Destroy()
			end
			return
		end

		local integrity = if type(rawHp) == "number"
				and type(rawMax) == "number"
				and rawMax > 0
			then math.clamp(rawHp / rawMax, 0, 1)
			else 1
		local shatteredCutoff = facetCount - math.clamp(math.ceil(integrity * facetCount), 0, facetCount)
		local hitAge = if entry.lastHitAt then clock - entry.lastHitAt else 99
		local hitFlash = if hitAge < HIT_FLASH_DURATION
			then (1 - hitAge / HIT_FLASH_DURATION) * HIT_FLASH_STRENGTH
			else 0
		local strainFlicker = if integrity < STRAIN_INTEGRITY_CUTOFF
			then (STRAIN_INTEGRITY_CUTOFF - integrity) * 0.18 * math.abs(math.sin(elapsed * 22))
			else 0

		local visIn = math.clamp(elapsed / fadeInSec, 0, 1)
		local visOut = if elapsed > seconds - fadeOutSec then math.clamp((seconds - elapsed) / fadeOutSec, 0, 1) else 1
		local vis = math.min(visIn, visOut)
		local fade = 1 - vis
		local pulse = math.sin(elapsed * cfg.pulseSpeed) * cfg.pulseAmplitude

		local centerPos = root.Position + Vector3.new(0, cfg.offsetY, 0)
		local rotCF = CFrame.Angles(0, elapsed * cfg.spinSpeed, 0)
		local barrierCF = CFrame.new(centerPos) * rotCF
		barrierModel:PivotTo(barrierCF)

		floorRing:set(
			Vector3.new(root.Position.X, FLOOR_RING_Y, root.Position.Z),
			cfg.floorRingRadius,
			cfg.floorRingWidth,
			math.clamp(cfg.floorRingTransparency + (1 - cfg.floorRingTransparency) * fade, 0, 1)
		)
		if parts.baseSeal then
			local sealBase = math.clamp(cfg.baseSealTransparency + pulse * 0.8 - hitFlash * 0.4, 0.25, 0.92)
			parts.baseSeal.Transparency = math.clamp(sealBase + (1 - sealBase) * fade, 0, 1)
		end

		local intactLeads = if integrity < LEAD_FRACTURE_CUTOFF
			then math.clamp(math.ceil((integrity / LEAD_FRACTURE_CUTOFF) * leadCount), 4, leadCount)
			else leadCount
		local leadT = math.clamp(cfg.leadTransparency + (1 - cfg.leadTransparency) * fade, 0, 1)
		for idx, lead in ipairs(parts.leadParts) do
			lead.Transparency = if idx <= intactLeads then leadT else 1
		end
		if parts.light then
			parts.light.Brightness = (cfg.lightBrightness * (0.45 + 0.55 * integrity) + hitFlash * 2.5) * vis
		end
		if parts.motes then
			parts.motes.Enabled = fade < MOTES_DISABLE_FADE
		end

		local cam = workspace.CurrentCamera
		local camPos = if cam then cam.CFrame.Position else centerPos + DEFAULT_CAM_OFFSET
		updateFacets(
			parts.facets,
			barrierCF,
			rotCF,
			camPos,
			shatteredCutoff,
			elapsed,
			fade,
			pulse,
			hitFlash,
			strainFlicker
		)
	end)
	entry = { model = barrierModel, conn = conn, circle = floorRing }
	activeRigs[root] = entry
end

function BarrierVfx.play(seconds: number, caster: any?)
	local casterRoot = if caster then rootOfPlayer(caster) else nil
	local template = Vfx.getModelTemplate(PREFAB_NAME)
	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		local root = if targetPlayer:GetAttribute(Attr.Player.Downed) ~= true then rootOfPlayer(targetPlayer) else nil
		if root and root:IsDescendantOf(workspace) then
			stopRig(root)
			spawnCastVisuals(root, casterRoot)
			if template then
				attachBarrierToPlayer(targetPlayer, root, template, seconds)
			end
		end
	end
end

-- Barrera hit ripple & impact sparks right on the outer stained-glass dome surface.
function BarrierVfx.hit(target: any, _remainingHp: number, _maxHp: number, origin: Vector3?)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local rig = activeRigs[root]
	if rig then
		rig.lastHitAt = os.clock()
	end
	local cfg = Config.VFX_PROTECT_BARRIER
	local hitPoint = root.Position + Vector3.new(0, 0.6, 0)
	if origin then
		local flat = Vector3.new(origin.X - root.Position.X, 0, origin.Z - root.Position.Z)
		if flat.Magnitude > 1e-3 then
			hitPoint = root.Position + flat.Unit * cfg.radius + Vector3.new(0, 0.4, 0)
		end
	end
	Vfx.burst({
		position = hitPoint,
		color = CRYSTAL_WHITE,
		fadeTo = cfg.cobaltColor,
		count = 12,
		speed = NumberRange.new(10, 22),
		lifetime = NumberRange.new(0.16, 0.34),
		size = 0.40,
		drag = 5,
	})
	Vfx.flash({
		position = hitPoint,
		color = cfg.lightColor,
		range = 12,
		brightness = 3.4,
		duration = 0.16,
	})
end

-- Barrera total shatter: destroys the active dome and bursts stained-glass shards outward.
function BarrierVfx.shatter(target: any, pos: Vector3?)
	local root = rootOfPlayer(target)
	if root then
		stopRig(root)
	end
	local center = pos or (if root then root.Position else nil)
	if not center then
		return
	end
	local cfg = Config.VFX_PROTECT_BARRIER
	Vfx.ring({
		position = Vector3.new(center.X, BREAK_FLOOR_Y, center.Z),
		from = cfg.radius * 0.7,
		to = cfg.radius + 4.5,
		color = cfg.cobaltColor,
		duration = 0.36,
		width = 0.85,
	})
	Vfx.flash({
		position = center + Vector3.new(0, 0.8, 0),
		color = cfg.amberColor,
		range = 20,
		brightness = 4.6,
		duration = 0.28,
	})
	Vfx.debris({
		origin = center + Vector3.new(0, 1.0, 0),
		count = 12,
		radius = cfg.radius * 0.65,
		color = cfg.cobaltColor,
		accentColor = cfg.amberColor,
		speed = 24,
		upSpeed = 12,
		duration = 0.55,
		size = 0.55,
		stretch = true,
	})
	Vfx.debris({
		origin = center + Vector3.new(0, 1.0, 0),
		count = 6,
		radius = cfg.radius * 0.65,
		color = cfg.crimsonColor,
		accentColor = cfg.leadColor,
		speed = 20,
		upSpeed = 10,
		duration = 0.50,
		size = 0.48,
		stretch = true,
	})
	Vfx.burst({
		position = center + Vector3.new(0, 0.8, 0),
		color = CRYSTAL_WHITE,
		fadeTo = cfg.cobaltColor,
		count = 26,
		speed = NumberRange.new(12, 26),
		lifetime = NumberRange.new(0.24, 0.48),
		size = 0.48,
		drag = 4,
	})
end

return BarrierVfx
