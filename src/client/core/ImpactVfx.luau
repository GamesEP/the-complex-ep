--!strict
--[[
	Client-only pooled player for camera-facing Gothic cross-flare hitsparks & parry flashes
	(`VfxImpactFlash.rbxmx`).

	Replaces per-hit Neon/ForceField spheres and freshly instantiated ParticleEmitters with a
	pre-warmed pool of billboard cross-flares (`vfx-impact-star.png`) + expanding shock rings
	(`vfx-shock-ring.png`) + pooled sparks, 4x4 flipbook smoke, and `VelocityPerpendicular` rings.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local Vfx = require(script.Parent.Vfx)
local VfxBudget = require(script.Parent.VfxBudget)

local ImpactVfx = {}

local PREFAB_NAME = "VfxImpactFlash"
local PARK_POS = Vector3.new(0, -500, 0)
local DEFAULT_POOL_SIZE = 14
local OVERFLOW_DEBRIS_SECONDS = 0.7
local MIN_DURATION = 0.04
local STAR_FADE_START = 0.22
local STAR_SPIN_DEG = 22
local INITIAL_ROT_SPREAD_DEG = 28
local FALLBACK_SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local quadIn = Vfx.ease.quadIn
local quintOut = Vfx.ease.quintOut

export type Preset = {
	coreColor: Color3,
	ringColor: Color3,
	smokeColor: Color3,
	starSize: number,
	ringSize: number,
	duration: number,
	brightness: number,
	sparkCount: number,
	smokeCount: number,
	flatRingCount: number,
	lightBrightness: number,
	lightRange: number,
}

type ImpactRig = {
	model: Model,
	root: BasePart,
	light: PointLight,
	bb: BillboardGui,
	halo: ImageLabel,
	ring: ImageLabel,
	star: ImageLabel,
	fallback: Frame?,
	fallbackStroke: UIStroke?,
	sparks: ParticleEmitter,
	smoke: ParticleEmitter,
	flatRing: ParticleEmitter,
}

type LiveImpact = {
	rig: ImpactRig,
	preset: Preset,
	startedAt: number,
	startRot: number,
	starTex: VfxTextures.ResolvedTexture,
	glowTex: VfxTextures.ResolvedTexture,
	ringTex: VfxTextures.ResolvedTexture,
}

local poolFolder: Folder? = nil
local freePool: { ImpactRig } = {}
local liveImpacts: { LiveImpact } = {}
local stepConn: RBXScriptConnection? = nil

local function ensurePoolFolder(): Folder
	if poolFolder and poolFolder.Parent then
		return poolFolder
	end
	local f = Instance.new("Folder")
	f.Name = "VfxImpactPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function hideRigVisuals(rig: ImpactRig)
	rig.light.Brightness = 0
	rig.sparks.Enabled = false
	rig.smoke.Enabled = false
	rig.flatRing.Enabled = false
	rig.halo.ImageTransparency = 1
	rig.ring.ImageTransparency = 1
	rig.star.ImageTransparency = 1
	if rig.fallback then
		rig.fallback.Visible = false
	end
end

local function parkRig(rig: ImpactRig)
	hideRigVisuals(rig)
	rig.root.CFrame = CFrame.new(PARK_POS)
end

local function createRig(): ImpactRig?
	local tpl = Vfx.getModelTemplate(PREFAB_NAME)
	if not tpl then
		return nil
	end
	local clone = tpl:Clone()
	clone.Name = "VfxImpactFlash_Pooled"
	clone.Parent = ensurePoolFolder()

	local root = clone:WaitForChild("Root") :: BasePart
	if not clone.PrimaryPart then
		clone.PrimaryPart = root
	end
	local bb = root:WaitForChild("StarBillboard") :: BillboardGui
	if not bb.Adornee then
		bb.Adornee = root
	end
	local fbInst = bb:FindFirstChild("FallbackRing")
	local fb = if fbInst and fbInst:IsA("Frame") then fbInst else nil
	local rig: ImpactRig = {
		model = clone,
		root = root,
		light = root:WaitForChild("FlashLight") :: PointLight,
		bb = bb,
		halo = bb:WaitForChild("HaloGlow") :: ImageLabel,
		ring = bb:WaitForChild("ImpactRing") :: ImageLabel,
		star = bb:WaitForChild("CoreStar") :: ImageLabel,
		fallback = fb,
		fallbackStroke = if fb then fb:FindFirstChildOfClass("UIStroke") else nil,
		sparks = root:WaitForChild("ImpactSparks") :: ParticleEmitter,
		smoke = root:WaitForChild("ImpactSmoke") :: ParticleEmitter,
		flatRing = root:WaitForChild("FlatRing") :: ParticleEmitter,
	}
	parkRig(rig)
	return rig
end

local function releaseRig(rig: ImpactRig)
	local maxPool = Config.VFX_IMPACT_POOL_SIZE or DEFAULT_POOL_SIZE
	if #freePool < maxPool and rig.model.Parent then
		parkRig(rig)
		table.insert(freePool, rig)
	elseif rig.model.Parent then
		hideRigVisuals(rig)
		Debris:AddItem(rig.model, OVERFLOW_DEBRIS_SECONDS)
	end
end

local function stepOne(item: LiveImpact, clock: number): boolean
	local p = item.preset
	local u = (clock - item.startedAt) / math.max(p.duration, MIN_DURATION)
	if u >= 1 or not item.rig.model.Parent then
		releaseRig(item.rig)
		return false
	end

	local ease = quintOut(u)
	local fade = quadIn(u)
	local starFade = if u > STAR_FADE_START then quadIn((u - STAR_FADE_START) / (1 - STAR_FADE_START)) else 0
	local maxStuds = math.max(p.starSize, p.ringSize)
	item.rig.bb.Size = UDim2.fromScale(maxStuds, maxStuds)
	item.rig.bb.Brightness = p.brightness * (1 - 0.45 * fade)

	-- Sharp Gothic cross-flare punches immediately then snaps down cleanly.
	local starFrac = (p.starSize / maxStuds) * (0.45 + 0.65 * ease) * (1 - 0.25 * starFade)
	item.rig.star.Image = item.starTex.uri
	item.rig.star.Size = UDim2.fromScale(starFrac, starFrac)
	item.rig.star.Rotation = item.startRot + u * STAR_SPIN_DEG
	item.rig.star.ImageColor3 = p.coreColor
	item.rig.star.ImageTransparency = 0.02 + 0.98 * starFade

	-- Soft bloom halo behind the star.
	local haloFrac = (p.starSize / maxStuds) * (0.4 + 0.6 * ease)
	item.rig.halo.Image = item.glowTex.uri
	item.rig.halo.Size = UDim2.fromScale(haloFrac, haloFrac)
	item.rig.halo.ImageColor3 = p.ringColor
	item.rig.halo.ImageTransparency = 0.24 + 0.76 * fade

	-- Crisp expanding shock ring.
	local ringFrac = (p.ringSize / maxStuds) * (0.25 + 0.85 * ease)
	if item.ringTex.uri ~= "" then
		item.rig.ring.Image = item.ringTex.uri
		item.rig.ring.Size = UDim2.fromScale(ringFrac, ringFrac)
		item.rig.ring.ImageColor3 = p.ringColor
		item.rig.ring.ImageTransparency = 0.08 + 0.92 * fade
		if item.rig.fallback then
			item.rig.fallback.Visible = false
		end
	else
		item.rig.ring.ImageTransparency = 1
		if item.rig.fallback and item.rig.fallbackStroke then
			item.rig.fallback.Visible = fade < 0.98
			item.rig.fallback.Size = UDim2.fromScale(ringFrac * 0.9, ringFrac * 0.9)
			item.rig.fallbackStroke.Color = p.ringColor
			item.rig.fallbackStroke.Transparency = 0.1 + 0.9 * fade
		end
	end

	item.rig.light.Brightness = p.lightBrightness * (1 - fade)
	return true
end

local function ensureLoop()
	if stepConn then
		return
	end
	stepConn = RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		for i = #liveImpacts, 1, -1 do
			if not stepOne(liveImpacts[i], clock) then
				table.remove(liveImpacts, i)
			end
		end
		if #liveImpacts == 0 and stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end)
end

function ImpactVfx.play(presetName: string, position: Vector3)
	local presetMap = Config.VFX_IMPACT
	local preset = (presetMap and presetMap[presetName]) or (presetMap and presetMap.hitLight)
	if not preset then
		return
	end

	local rig: ImpactRig? = table.remove(freePool)
	if not rig or not rig.model.Parent then
		rig = createRig()
	end
	if not rig then
		return
	end

	local smokeTex = Vfx.resolveTexture("smokeFlipbook")
	local ringTex = Vfx.resolveTexture("shockRing")

	rig.root.CFrame = CFrame.new(position)
	rig.light.Color = preset.ringColor
	rig.light.Range = preset.lightRange
	rig.light.Enabled = VfxBudget.allowsLights()
	rig.light.Brightness = preset.lightBrightness

	rig.sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.coreColor),
		ColorSequenceKeypoint.new(1, preset.ringColor),
	})
	if preset.sparkCount > 0 then
		rig.sparks:Emit(VfxBudget.count(preset.sparkCount))
	end

	rig.smoke.Texture = smokeTex.uri
	rig.smoke.FlipbookLayout = if smokeTex.useFlipbook
		then Enum.ParticleFlipbookLayout.Grid4x4
		else Enum.ParticleFlipbookLayout.None
	rig.smoke.Color = ColorSequence.new(preset.smokeColor)
	if preset.smokeCount > 0 then
		rig.smoke:Emit(VfxBudget.count(preset.smokeCount))
	end

	rig.flatRing.Texture = if ringTex.uri ~= "" then ringTex.uri else FALLBACK_SPARK_TEXTURE
	rig.flatRing.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.coreColor),
		ColorSequenceKeypoint.new(1, preset.ringColor),
	})
	if preset.flatRingCount > 0 then
		rig.flatRing:Emit(VfxBudget.count(preset.flatRingCount))
	end

	local item: LiveImpact = {
		rig = rig,
		preset = preset,
		startedAt = os.clock(),
		startRot = (math.random() - 0.5) * INITIAL_ROT_SPREAD_DEG,
		starTex = Vfx.resolveTexture("impactStar"),
		glowTex = Vfx.resolveTexture("softGlow"),
		ringTex = ringTex,
	}
	stepOne(item, item.startedAt)
	table.insert(liveImpacts, item)
	ensureLoop()
end

return ImpactVfx
