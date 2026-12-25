--!strict
--[[
	Client-only pooled player for layered, textured Ground AoE effects (`VfxGroundAoE.rbxmx`).

	Implements the 5-layer, 3-beat VFX pattern (anticipation -> impact -> dissipate):
	  1. `GlowDisc`       — soft radial under-glow (`vfx-soft-glow.png`)
	  2. `SplatPool`      — organic painted puddle silhouette (`vfx-splat-mask.png`)
	  3. `ScrollCaustics` — twin counter-scrolling `Texture` layers clipped to a flat cylinder cap
	  4. `RuneRing`       — optional per-preset rotating seal (`preset.runeTextureKey`, e.g. `runeCircle`, `sanctuaryRose`, `electricRing`, `shadowVortex`, `necroSigil`)
	  5. `TelegraphFill`  — crisp outer rim + eased expanding fill disc (`vfx-shock-ring.png`)
	  6. `EdgeShock`      — high-bloom impact shockwave ring + pooled `:Emit(n)` bursts

	All colours, timings, scroll rates, burst counts, and bloom brightness live in
	`shared/core/Config/Vfx.luau`. Zero Parts or ParticleEmitters are created per hit.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local GroundSigilFallback = require(script.Parent.GroundSigilFallback)
local Vfx = require(script.Parent.Vfx)
local VfxBudget = require(script.Parent.VfxBudget)

local GroundAoE = {}

local PREFAB_NAME = "VfxGroundAoE"
local CYL_FLAT_ROT = CFrame.Angles(0, 0, math.rad(90))
local PARK_POS = Vector3.new(0, -500, 0)
local DEFAULT_POOL_SIZE = 16
local OVERFLOW_DEBRIS_SECONDS = 1.6
local FALLBACK_SPLATTER_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local LAYER_THICKNESS = 0.04
local SCROLL_THICKNESS = 0.05
local ROOT_HEIGHT = 0.25
local MIN_FADE_SECONDS = 0.05
local SHOCK_MIN_DURATION = 0.05
local PEAK_DECAY_SECONDS = 0.38
local URGENCY_START = 0.65
local DISSIPATE_EMITTER_CUTOFF = 0.08

local quadOut = Vfx.ease.quadOut
local quadIn = Vfx.ease.quadIn
local cubicInOut = Vfx.ease.cubicInOut
local quintOut = Vfx.ease.quintOut

export type Preset = {
	poolTextureKey: string?,
	runeTextureKey: string?,
	useCaustics: boolean?,
	useAmbientVapor: boolean?,
	useAmbientSparks: boolean?,
	useTelegraphRune: boolean?,
	useActiveRune: boolean?,

	telegraphRimColor: Color3,
	telegraphFillColor: Color3,
	telegraphRuneColor: Color3,
	telegraphGlowColor: Color3,
	telegraphRuneSpinDeg: number,
	telegraphBaseBrightness: number,
	telegraphUrgentBrightness: number,

	impactShockColor: Color3,
	impactBurstColorStart: Color3,
	impactBurstColorEnd: Color3,
	impactShockDuration: number,
	impactShockEndScale: number,
	impactShockBrightness: number,
	impactBurstCount: number,
	impactGroundRingCount: number,
	impactLightPeak: number,
	impactLightSettle: number,

	poolBaseColor: Color3,
	poolCausticAColor: Color3,
	poolCausticBColor: Color3,
	poolRuneColor: Color3,
	poolGlowColor: Color3,
	poolVaporColorStart: Color3,
	poolVaporColorEnd: Color3,
	poolSparkColorStart: Color3,
	poolSparkColorEnd: Color3,
	scrollSpeedA: Vector2,
	scrollSpeedB: Vector2,
	causticTileRatioA: number,
	causticTileRatioB: number,
	activeRuneSpinDeg: number,
	activeBrightness: number,
}

export type OneShotSpec = {
	preset: string,
	center: Vector3,
	radius: number,
	activeSeconds: number,
	fadeSeconds: number,
}

export type Handle = {
	step: (self: Handle, dt: number, clock: number, telegraphProgress: number, active: boolean, fade: number) -> (),
	reposition: (self: Handle, center: Vector3, radius: number?) -> (),
	detonate: (self: Handle, clock: number) -> (),
	pulseShock: (self: Handle, clock: number) -> (),
	release: (self: Handle) -> (),
}

type SurfaceLayer = {
	part: BasePart,
	gui: SurfaceGui,
	image: ImageLabel,
	fallback: Frame?,
	fallbackStroke: UIStroke?,
	sigilCache: GroundSigilFallback.SigilCache?,
}

type RigTextures = {
	softGlow: VfxTextures.ResolvedTexture,
	shockRing: VfxTextures.ResolvedTexture,
	runeCircle: VfxTextures.ResolvedTexture,
	poolTex: VfxTextures.ResolvedTexture,
	causticTex: VfxTextures.ResolvedTexture,
	runeKey: string,
	poolKey: string,
	isCracks: boolean,
	isSoftGlowPool: boolean,
	useCaustics: boolean,
	useVapor: boolean,
	useSparks: boolean,
	useTelegraphRune: boolean,
	useActiveRune: boolean,
}

type RigInternal = {
	model: Model,
	root: BasePart,
	light: PointLight,
	impactBurst: ParticleEmitter,
	groundSplatter: ParticleEmitter,
	ambientVapor: ParticleEmitter,
	ambientSparks: ParticleEmitter,

	glow: SurfaceLayer,
	splat: SurfaceLayer,
	rune: SurfaceLayer,
	shock: SurfaceLayer,

	scrollPart: BasePart,
	causticA: Texture,
	causticB: Texture,

	telePart: BasePart,
	teleGui: SurfaceGui,
	teleOuter: ImageLabel,
	teleFill: ImageLabel,
	teleSweep: ImageLabel,
	teleFallbackOuter: Frame?,
	teleFallbackOuterStroke: UIStroke?,
	teleFallbackFill: Frame?,
	teleFallbackFillStroke: UIStroke?,

	preset: Preset,
	textures: RigTextures,
	center: Vector3,
	radius: number,
	active: boolean,
	detonatedAt: number?,
	shockStartedAt: number?,
	runeAngle: number,
	splatAngle: number,
	scrollU_A: number,
	scrollV_A: number,
	scrollU_B: number,
	scrollV_B: number,
	inUse: boolean,
}

type OneShotEntry = {
	handle: Handle,
	startedAt: number,
	activeSeconds: number,
	fadeSeconds: number,
}

local poolFolder: Folder? = nil
local freePool: { RigInternal } = {}
local activeOneShots: { OneShotEntry } = {}
local oneShotConn: RBXScriptConnection? = nil

local function ensurePoolFolder(): Folder
	if poolFolder and poolFolder.Parent then
		return poolFolder
	end
	local f = Instance.new("Folder")
	f.Name = "VfxGroundAoEPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function bindSurfaceLayer(model: Model, partName: string): SurfaceLayer
	local p = model:WaitForChild(partName) :: BasePart
	local gui = p:WaitForChild("Surface") :: SurfaceGui
	local img = gui:WaitForChild("Image") :: ImageLabel
	local fb = gui:FindFirstChild("Fallback")
	local fbFrame = if fb and fb:IsA("Frame") then fb else nil
	local fbStroke = if fbFrame then fbFrame:FindFirstChildOfClass("UIStroke") else nil
	return {
		part = p,
		gui = gui,
		image = img,
		fallback = fbFrame,
		fallbackStroke = fbStroke,
		sigilCache = nil,
	}
end

local function applyLayerVisual(
	layer: SurfaceLayer,
	tex: VfxTextures.ResolvedTexture,
	color: Color3,
	transparency: number,
	brightness: number,
	rotation: number?,
	fillFallback: boolean?,
	sigilKey: string?
)
	local clamped = math.clamp(transparency, 0, 1)
	layer.gui.Brightness = brightness
	if tex.uri ~= "" then
		layer.image.Image = tex.uri
		layer.image.ImageColor3 = color
		layer.image.ImageTransparency = clamped
		if rotation ~= nil then
			layer.image.Rotation = rotation
		end
		if layer.fallback then
			layer.fallback.Visible = false
		end
		GroundSigilFallback.hide(layer.sigilCache)
	elseif sigilKey and GroundSigilFallback.hasKey(sigilKey) then
		layer.image.ImageTransparency = 1
		if layer.fallback then
			layer.fallback.Visible = false
		end
		if not layer.sigilCache or layer.sigilCache.currentKey ~= sigilKey then
			layer.sigilCache = GroundSigilFallback.ensure(layer.gui, sigilKey)
		end
		if layer.sigilCache then
			GroundSigilFallback.apply(layer.sigilCache, color, clamped, rotation)
		end
	else
		layer.image.ImageTransparency = 1
		GroundSigilFallback.hide(layer.sigilCache)
		if layer.fallback then
			layer.fallback.Visible = clamped < 0.99
			layer.fallback.BackgroundColor3 = color
			layer.fallback.BackgroundTransparency = if fillFallback then math.clamp(0.45 + 0.55 * clamped, 0, 1) else 1
			if layer.fallbackStroke then
				layer.fallbackStroke.Color = color
				layer.fallbackStroke.Transparency = clamped
			end
		end
	end
end

local function hideLayer(layer: SurfaceLayer)
	layer.image.ImageTransparency = 1
	if layer.fallback then
		layer.fallback.Visible = false
	end
	GroundSigilFallback.hide(layer.sigilCache)
end

-- What a zone that has hit gives off around its pool. The player can turn it down in mid-zone.
local function setGroundExtras(rig: RigInternal, emitting: boolean)
	local extras = VfxBudget.drawsGroundExtras()
	rig.ambientVapor.Enabled = extras and emitting and rig.textures.useVapor
	rig.ambientSparks.Enabled = extras and emitting and rig.textures.useSparks
	rig.light.Enabled = extras and VfxBudget.allowsLights()
end

local function resolveRigTextures(preset: Preset): RigTextures
	local runeKey = preset.runeTextureKey or "runeCircle"
	local poolKey = preset.poolTextureKey or "splatMask"
	return {
		softGlow = Vfx.resolveTexture("softGlow"),
		shockRing = Vfx.resolveTexture("shockRing"),
		runeCircle = Vfx.resolveTexture(runeKey),
		poolTex = Vfx.resolveTexture(poolKey),
		causticTex = Vfx.resolveTexture("causticNoise"),
		runeKey = runeKey,
		poolKey = poolKey,
		isCracks = poolKey == "groundCracks",
		isSoftGlowPool = poolKey == "softGlow",
		useCaustics = preset.useCaustics ~= false,
		useVapor = preset.useAmbientVapor ~= false,
		useSparks = preset.useAmbientSparks ~= false,
		useTelegraphRune = preset.useTelegraphRune ~= false,
		useActiveRune = preset.useActiveRune ~= false,
	}
end

local function applyTexturesToRig(rig: RigInternal)
	local t = resolveRigTextures(rig.preset)
	rig.textures = t
	local smoke = Vfx.resolveTexture("smokeFlipbook")

	rig.glow.image.Image = t.softGlow.uri
	rig.splat.image.Image = t.poolTex.uri
	rig.rune.image.Image = t.runeCircle.uri
	rig.shock.image.Image = t.shockRing.uri
	rig.teleOuter.Image = t.shockRing.uri
	rig.teleFill.Image = t.softGlow.uri
	rig.teleSweep.Image = t.shockRing.uri

	rig.causticA.Texture = t.causticTex.uri
	rig.causticB.Texture = t.causticTex.uri

	local flipbookLayout = if smoke.useFlipbook
		then Enum.ParticleFlipbookLayout.Grid4x4
		else Enum.ParticleFlipbookLayout.None
	rig.impactBurst.Texture = smoke.uri
	rig.impactBurst.FlipbookLayout = flipbookLayout
	rig.ambientVapor.Texture = smoke.uri
	rig.ambientVapor.FlipbookLayout = flipbookLayout
	rig.groundSplatter.Texture = if t.shockRing.uri ~= "" then t.shockRing.uri else FALLBACK_SPLATTER_TEXTURE
end

local function hideRigVisuals(rig: RigInternal)
	rig.inUse = false
	rig.active = false
	rig.detonatedAt = nil
	rig.shockStartedAt = nil
	rig.light.Brightness = 0
	rig.impactBurst.Enabled = false
	rig.groundSplatter.Enabled = false
	rig.ambientVapor.Enabled = false
	rig.ambientSparks.Enabled = false
	rig.causticA.Transparency = 1
	rig.causticB.Transparency = 1
	rig.glow.image.ImageTransparency = 1
	rig.splat.image.ImageTransparency = 1
	rig.splat.image.Rotation = 0
	rig.rune.image.ImageTransparency = 1
	rig.shock.image.ImageTransparency = 1
	rig.teleOuter.ImageTransparency = 1
	rig.teleFill.ImageTransparency = 1
	rig.teleSweep.ImageTransparency = 1
	for _, layer in ipairs({ rig.glow, rig.splat, rig.rune, rig.shock }) do
		if layer.fallback then
			layer.fallback.Visible = false
		end
		GroundSigilFallback.hide(layer.sigilCache)
	end
	if rig.teleFallbackOuter then
		rig.teleFallbackOuter.Visible = false
	end
	if rig.teleFallbackFill then
		rig.teleFallbackFill.Visible = false
	end
end

local function parkRig(rig: RigInternal)
	hideRigVisuals(rig)
	local parkCF = CFrame.new(PARK_POS)
	rig.root.CFrame = parkCF
	rig.glow.part.CFrame = parkCF
	rig.splat.part.CFrame = parkCF
	rig.scrollPart.CFrame = parkCF * CYL_FLAT_ROT
	rig.rune.part.CFrame = parkCF
	rig.telePart.CFrame = parkCF
	rig.shock.part.CFrame = parkCF
end

local function createRig(): RigInternal?
	local tpl = Vfx.getModelTemplate(PREFAB_NAME)
	if not tpl then
		return nil
	end
	local clone = tpl:Clone()
	clone.Name = "VfxGroundAoE_Pooled"
	clone.Parent = ensurePoolFolder()

	local root = clone:WaitForChild("Root") :: BasePart
	local scrollPart = clone:WaitForChild("ScrollCaustics") :: BasePart
	local telePart = clone:WaitForChild("TelegraphFill") :: BasePart
	local teleGui = telePart:WaitForChild("Surface") :: SurfaceGui
	local fbOuter = teleGui:FindFirstChild("FallbackOuter")
	local fbFill = teleGui:FindFirstChild("FallbackFill")
	local fbOuterFrame = if fbOuter and fbOuter:IsA("Frame") then fbOuter else nil
	local fbFillFrame = if fbFill and fbFill:IsA("Frame") then fbFill else nil
	local defaultPreset = Config.VFX_GROUND_AOE.artilleroAcid

	local rig: RigInternal = {
		model = clone,
		root = root,
		light = root:WaitForChild("PoolLight") :: PointLight,
		impactBurst = root:WaitForChild("ImpactBurst") :: ParticleEmitter,
		groundSplatter = root:WaitForChild("GroundSplatter") :: ParticleEmitter,
		ambientVapor = root:WaitForChild("AmbientVapor") :: ParticleEmitter,
		ambientSparks = root:WaitForChild("AmbientSparks") :: ParticleEmitter,

		glow = bindSurfaceLayer(clone, "GlowDisc"),
		splat = bindSurfaceLayer(clone, "SplatPool"),
		rune = bindSurfaceLayer(clone, "RuneRing"),
		shock = bindSurfaceLayer(clone, "EdgeShock"),

		scrollPart = scrollPart,
		causticA = scrollPart:WaitForChild("CausticA") :: Texture,
		causticB = scrollPart:WaitForChild("CausticB") :: Texture,

		telePart = telePart,
		teleGui = teleGui,
		teleOuter = teleGui:WaitForChild("OuterRim") :: ImageLabel,
		teleFill = teleGui:WaitForChild("FillDisc") :: ImageLabel,
		teleSweep = teleGui:WaitForChild("SweepRing") :: ImageLabel,
		teleFallbackOuter = fbOuterFrame,
		teleFallbackOuterStroke = if fbOuterFrame then fbOuterFrame:FindFirstChildOfClass("UIStroke") else nil,
		teleFallbackFill = fbFillFrame,
		teleFallbackFillStroke = if fbFillFrame then fbFillFrame:FindFirstChildOfClass("UIStroke") else nil,

		preset = defaultPreset,
		textures = resolveRigTextures(defaultPreset),
		center = Vector3.zero,
		radius = 10,
		active = false,
		detonatedAt = nil,
		shockStartedAt = nil,
		runeAngle = 0,
		splatAngle = 0,
		scrollU_A = 0,
		scrollV_A = 0,
		scrollU_B = 0,
		scrollV_B = 0,
		inUse = false,
	}

	applyTexturesToRig(rig)
	parkRig(rig)
	return rig
end

-- Moves every layer to `center`. A zone that follows an enemy does this every frame, so all seven
-- parts go in one call.
local moveParts: { BasePart } = table.create(7)
local moveCFrames: { CFrame } = table.create(7)
local function moveRig(rig: RigInternal, center: Vector3)
	rig.center = center
	local x, floorY, z = center.X, center.Y, center.Z
	-- Stack thin ground layers cleanly above floor rugs/slabs (`Y <= 0.08`) without z-fighting.
	moveParts[1], moveCFrames[1] = rig.root, CFrame.new(x, floorY + ROOT_HEIGHT, z)
	moveParts[2], moveCFrames[2] = rig.glow.part, CFrame.new(x, floorY + 0.09, z)
	moveParts[3], moveCFrames[3] = rig.splat.part, CFrame.new(x, floorY + 0.135, z)
	moveParts[4], moveCFrames[4] = rig.scrollPart, CFrame.new(x, floorY + 0.17, z) * CYL_FLAT_ROT
	moveParts[5], moveCFrames[5] = rig.rune.part, CFrame.new(x, floorY + 0.215, z)
	moveParts[6], moveCFrames[6] = rig.telePart, CFrame.new(x, floorY + 0.255, z)
	moveParts[7], moveCFrames[7] = rig.shock.part, CFrame.new(x, floorY + 0.295, z)
	workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function layoutRigGeometry(rig: RigInternal, center: Vector3, radius: number)
	rig.radius = math.max(radius, 1)
	local diam = rig.radius * 2
	rig.root.Size = Vector3.new(diam * 0.72, ROOT_HEIGHT, diam * 0.72)
	rig.glow.part.Size = Vector3.new(diam * 1.18, LAYER_THICKNESS, diam * 1.18)
	rig.splat.part.Size = Vector3.new(diam * 1.06, LAYER_THICKNESS, diam * 1.06)
	-- Cylinder flat on Y (`Size.X` = thickness, `Size.Y/Z` = diameter) clips `Texture` to a circle.
	rig.scrollPart.Size = Vector3.new(SCROLL_THICKNESS, diam * 0.88, diam * 0.88)
	rig.rune.part.Size = Vector3.new(diam * 1.04, LAYER_THICKNESS, diam * 1.04)
	rig.telePart.Size = Vector3.new(diam, LAYER_THICKNESS, diam)
	rig.shock.part.Size = Vector3.new(diam, LAYER_THICKNESS, diam)
	moveRig(rig, center)
end

local function configureRig(rig: RigInternal, preset: Preset, center: Vector3, radius: number)
	rig.preset = preset
	applyTexturesToRig(rig)
	rig.active = false
	rig.detonatedAt = nil
	rig.shockStartedAt = nil
	rig.runeAngle = math.random() * 360
	rig.splatAngle = math.random() * 360
	rig.scrollU_A = 0
	rig.scrollV_A = 0
	rig.scrollU_B = 0
	rig.scrollV_B = 0
	rig.inUse = true

	layoutRigGeometry(rig, center, radius)

	local diam = rig.radius * 2
	rig.causticA.StudsPerTileU = diam * preset.causticTileRatioA
	rig.causticA.StudsPerTileV = diam * preset.causticTileRatioA
	rig.causticA.Color3 = preset.poolCausticAColor
	rig.causticA.Transparency = 1
	rig.causticB.StudsPerTileU = diam * preset.causticTileRatioB
	rig.causticB.StudsPerTileV = diam * preset.causticTileRatioB
	rig.causticB.Color3 = preset.poolCausticBColor
	rig.causticB.Transparency = 1

	rig.light.Color = preset.poolGlowColor
	rig.light.Range = rig.radius * 2.35
	rig.light.Enabled = true
	rig.light.Brightness = 0

	rig.impactBurst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.impactBurstColorStart),
		ColorSequenceKeypoint.new(0.55, preset.poolCausticAColor),
		ColorSequenceKeypoint.new(1, preset.impactBurstColorEnd),
	})
	rig.groundSplatter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.impactShockColor),
		ColorSequenceKeypoint.new(1, preset.poolGlowColor),
	})
	rig.groundSplatter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, rig.radius * 0.28),
		NumberSequenceKeypoint.new(0.45, rig.radius * 0.92),
		NumberSequenceKeypoint.new(1, rig.radius * 1.15),
	})
	rig.ambientVapor.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.poolVaporColorStart),
		ColorSequenceKeypoint.new(0.55, preset.poolBaseColor),
		ColorSequenceKeypoint.new(1, preset.poolVaporColorEnd),
	})
	rig.ambientSparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.poolSparkColorStart),
		ColorSequenceKeypoint.new(1, preset.poolSparkColorEnd),
	})

	rig.ambientVapor.Enabled = false
	rig.ambientSparks.Enabled = false
	rig.shock.image.ImageTransparency = 1
	if rig.shock.fallback then
		rig.shock.fallback.Visible = false
	end
end

local function detonateRig(rig: RigInternal, clock: number)
	if rig.active then
		return
	end
	rig.active = true
	rig.detonatedAt = clock
	rig.shockStartedAt = clock

	-- Beat 2: Immediate impact punch — emit pooled 4x4 flipbook splash + flat ground rings.
	if rig.preset.impactBurstCount > 0 then
		rig.impactBurst:Emit(VfxBudget.count(rig.preset.impactBurstCount))
	end
	if rig.preset.impactGroundRingCount > 0 then
		rig.groundSplatter:Emit(VfxBudget.count(rig.preset.impactGroundRingCount))
	end
	-- Only from here on: before the hit, the light is part of the warning.
	setGroundExtras(rig, true)
	rig.light.Brightness = rig.preset.impactLightPeak

	rig.teleOuter.ImageTransparency = 1
	rig.teleFill.ImageTransparency = 1
	rig.teleSweep.ImageTransparency = 1
	if rig.teleFallbackOuter then
		rig.teleFallbackOuter.Visible = false
	end
	if rig.teleFallbackFill then
		rig.teleFallbackFill.Visible = false
	end
end

local function stepTelegraph(rig: RigInternal, dt: number, clock: number, telegraphProgress: number)
	local p = rig.preset
	local t = rig.textures
	local u = math.clamp(telegraphProgress, 0, 1)
	local easedIn = quadOut(math.min(u / 0.25, 1))
	local fillScale = 0.08 + 0.92 * cubicInOut(u)
	local urgency = math.clamp((u - URGENCY_START) / (1 - URGENCY_START), 0, 1)
	local pulse = 0.5 + 0.5 * math.sin(clock * (9 + 14 * urgency))
	local brightness = p.telegraphBaseBrightness
		+ (p.telegraphUrgentBrightness - p.telegraphBaseBrightness) * (urgency * (0.65 + 0.35 * pulse))

	rig.runeAngle = (rig.runeAngle + dt * p.telegraphRuneSpinDeg * (1 + 1.15 * urgency)) % 360

	applyLayerVisual(
		rig.glow,
		t.softGlow,
		p.telegraphGlowColor,
		1 - (0.34 + 0.28 * u) * easedIn,
		1.6 + 0.9 * urgency,
		nil,
		true
	)

	if t.useTelegraphRune then
		local runeColor = p.telegraphRuneColor:Lerp(p.impactShockColor, urgency * 0.6)
		applyLayerVisual(
			rig.rune,
			t.runeCircle,
			runeColor,
			1 - (0.76 + 0.22 * u) * easedIn,
			math.min(brightness, 2.4),
			rig.runeAngle,
			false,
			t.runeKey
		)
	else
		hideLayer(rig.rune)
	end

	rig.teleGui.Brightness = brightness
	local rimColor = p.telegraphRimColor:Lerp(p.impactShockColor, urgency * 0.55)
	local fillColor = p.telegraphFillColor:Lerp(p.impactShockColor, urgency * 0.45)

	if t.shockRing.uri ~= "" then
		rig.teleOuter.ImageColor3 = rimColor
		rig.teleOuter.ImageTransparency = 1 - (0.62 + 0.32 * pulse) * easedIn
		rig.teleSweep.Size = UDim2.fromScale(fillScale, fillScale)
		rig.teleSweep.ImageColor3 = fillColor
		rig.teleSweep.ImageTransparency = 1 - (0.55 + 0.40 * u) * easedIn
		rig.teleSweep.Rotation = -rig.runeAngle * 1.4
		if rig.teleFallbackOuter then
			rig.teleFallbackOuter.Visible = false
		end
		if rig.teleFallbackFill then
			rig.teleFallbackFill.Visible = false
		end
	else
		rig.teleOuter.ImageTransparency = 1
		rig.teleSweep.ImageTransparency = 1
		if rig.teleFallbackOuter and rig.teleFallbackOuterStroke then
			rig.teleFallbackOuter.Visible = easedIn > 0.02
			rig.teleFallbackOuterStroke.Color = rimColor
			rig.teleFallbackOuterStroke.Transparency = 1 - (0.65 + 0.3 * pulse) * easedIn
		end
		if rig.teleFallbackFill and rig.teleFallbackFillStroke then
			rig.teleFallbackFill.Visible = easedIn > 0.02
			rig.teleFallbackFill.Size = UDim2.fromScale(fillScale * 0.94, fillScale * 0.94)
			rig.teleFallbackFill.BackgroundColor3 = fillColor
			rig.teleFallbackFill.BackgroundTransparency = 1 - (0.28 + 0.22 * u) * easedIn
			rig.teleFallbackFillStroke.Color = fillColor
			rig.teleFallbackFillStroke.Transparency = 1 - (0.55 + 0.35 * u) * easedIn
		end
	end

	if t.softGlow.uri ~= "" then
		rig.teleFill.Size = UDim2.fromScale(fillScale, fillScale)
		rig.teleFill.ImageColor3 = fillColor
		rig.teleFill.ImageTransparency = 1 - (0.24 + 0.36 * u) * easedIn
	else
		rig.teleFill.ImageTransparency = 1
	end

	rig.light.Color = rimColor
	rig.light.Brightness = (0.65 + 1.35 * u + 0.45 * pulse * urgency) * easedIn
end

local function stepActiveShock(rig: RigInternal, diam: number, sinceShock: number, vis: number)
	local p = rig.preset
	local shockT = sinceShock / math.max(p.impactShockDuration, SHOCK_MIN_DURATION)
	if shockT < 1 then
		local shockScale = 0.34 + (p.impactShockEndScale - 0.34) * quintOut(shockT)
		rig.shock.part.Size = Vector3.new(diam * shockScale, LAYER_THICKNESS, diam * shockScale)
		local shockAlpha = (1 - quadIn(shockT)) * (1 - 0.15 * shockT) * vis
		applyLayerVisual(
			rig.shock,
			rig.textures.shockRing,
			p.impactShockColor,
			1 - shockAlpha,
			p.impactShockBrightness * (1 - 0.45 * shockT),
			sinceShock * 90,
			false
		)
	else
		rig.shock.image.ImageTransparency = 1
		if rig.shock.fallback then
			rig.shock.fallback.Visible = false
		end
	end
end

local function stepActiveZone(rig: RigInternal, dt: number, clock: number, fade: number)
	local p = rig.preset
	local t = rig.textures
	local diam = rig.radius * 2
	local fadeT = math.clamp(fade, 0, 1)
	local vis = 1 - quadIn(fadeT)
	local sinceImpact = math.max(clock - (rig.detonatedAt or clock), 0)
	local sinceShock = math.max(clock - (rig.shockStartedAt or rig.detonatedAt or clock), 0)

	local extras = VfxBudget.drawsGroundExtras()
	setGroundExtras(rig, fadeT <= DISSIPATE_EMITTER_CUTOFF)

	stepActiveShock(rig, diam, sinceShock, vis)

	local splashPop = quadOut(math.min(sinceImpact / (if t.isCracks then 0.09 else 0.14), 1))
	local hasSigilBackdrop = t.useActiveRune and t.isSoftGlowPool
	if t.isCracks then
		local crackScale = 0.85 + 0.25 * splashPop
		rig.splat.part.Size = Vector3.new(diam * crackScale, LAYER_THICKNESS, diam * crackScale)
		applyLayerVisual(
			rig.splat,
			t.poolTex,
			p.poolBaseColor,
			1 - 0.95 * vis * splashPop,
			math.min(p.activeBrightness, 2.2) * (1.15 - 0.35 * fadeT),
			rig.splatAngle,
			false,
			t.poolKey
		)
	elseif hasSigilBackdrop then
		-- Keep the under-glow restrained behind crisp arcane seals so HDR bloom never washes
		-- the rotating symbol out into a solid white disc.
		local splatScale = (0.86 + 0.16 * splashPop) * (1 + 0.02 * math.sin(clock * 4.2))
		rig.splat.part.Size = Vector3.new(diam * splatScale, LAYER_THICKNESS, diam * splatScale)
		applyLayerVisual(
			rig.splat,
			t.poolTex,
			p.poolBaseColor,
			1 - 0.30 * vis * splashPop,
			1.05,
			math.sin(clock * 0.7) * 4,
			true
		)
	else
		-- Organic liquid puddle (`vfx-splat-mask.png`): crisp multi-lobed silhouette with subtle
		-- breathing wobble and static random orientation so it reads like spilled liquid, never a rigid circle.
		local splatScale = (0.78 + 0.30 * splashPop) * (1 + 0.025 * math.sin(clock * 3.8))
		rig.splat.part.Size = Vector3.new(diam * splatScale, LAYER_THICKNESS, diam * splatScale)
		applyLayerVisual(
			rig.splat,
			t.poolTex,
			p.poolBaseColor,
			1 - 0.90 * vis * splashPop,
			p.activeBrightness,
			rig.splatAngle + math.sin(clock * 0.65) * 3,
			true
		)
	end

	if t.useCaustics and extras then
		rig.scrollU_A += dt * p.scrollSpeedA.X
		rig.scrollV_A += dt * p.scrollSpeedA.Y
		rig.scrollU_B += dt * p.scrollSpeedB.X
		rig.scrollV_B += dt * p.scrollSpeedB.Y
		rig.causticA.OffsetStudsU = rig.scrollU_A
		rig.causticA.OffsetStudsV = rig.scrollV_A
		rig.causticB.OffsetStudsU = rig.scrollU_B
		rig.causticB.OffsetStudsV = rig.scrollV_B
		local causticAlpha = if hasSigilBackdrop then 0.22 elseif t.causticTex.isUploaded then 0.68 else 0.42
		rig.causticA.Transparency = 1 - causticAlpha * vis * splashPop
		rig.causticB.Transparency = 1 - (causticAlpha * 0.65) * vis * splashPop
	else
		rig.causticA.Transparency = 1
		rig.causticB.Transparency = 1
	end

	if extras then
		local isLiquidSplat = t.poolKey == "splatMask"
		local glowAlpha = if hasSigilBackdrop
			then (0.24 + 0.06 * math.sin(clock * 5.2)) * vis
			elseif isLiquidSplat then (0.28 + 0.06 * math.sin(clock * 4.5)) * vis
			elseif t.isCracks then (0.34 + 0.06 * math.sin(clock * 5.2)) * vis
			else (0.56 + 0.10 * math.sin(clock * 6.2)) * vis
		local glowBright = if hasSigilBackdrop or isLiquidSplat or t.isCracks then 1.25 else p.activeBrightness
		applyLayerVisual(rig.glow, t.softGlow, p.poolGlowColor, 1 - glowAlpha, glowBright, nil, true)
	else
		hideLayer(rig.glow)
	end

	if t.useActiveRune then
		rig.runeAngle = (rig.runeAngle + dt * p.activeRuneSpinDeg) % 360
		applyLayerVisual(
			rig.rune,
			t.runeCircle,
			p.poolRuneColor,
			1 - 0.96 * vis,
			math.min(p.activeBrightness, 2.3),
			rig.runeAngle,
			false,
			t.runeKey
		)
	else
		hideLayer(rig.rune)
	end

	local peakDecay = quadOut(math.min(sinceImpact / PEAK_DECAY_SECONDS, 1))
	local targetBright = p.impactLightPeak + (p.impactLightSettle - p.impactLightPeak) * peakDecay
	rig.light.Color = p.poolGlowColor
	rig.light.Brightness = targetBright * vis
end

local function releaseRig(rig: RigInternal)
	local maxPool = Config.VFX_GROUND_AOE_POOL_SIZE or DEFAULT_POOL_SIZE
	if #freePool < maxPool and rig.model.Parent then
		parkRig(rig)
		table.insert(freePool, rig)
	elseif rig.model.Parent then
		hideRigVisuals(rig)
		Debris:AddItem(rig.model, OVERFLOW_DEBRIS_SECONDS)
	end
end

function GroundAoE.acquire(presetName: string, center: Vector3, radius: number): Handle?
	local presetMap = Config.VFX_GROUND_AOE
	local preset = (presetMap and presetMap[presetName]) or (presetMap and presetMap.artilleroAcid)
	if not preset then
		return nil
	end

	local rig: RigInternal? = table.remove(freePool)
	if not rig or not rig.model.Parent then
		rig = createRig()
	end
	if not rig then
		return nil
	end

	configureRig(rig, preset, center, radius)

	local released = false
	local liveRig = rig
	local handle = {} :: Handle

	function handle:reposition(newCenter: Vector3, newRadius: number?)
		if released then
			return
		end
		-- The pool and the shock ring size themselves each step while they show, so a zone that
		-- only moved needs no resize.
		if newRadius and math.max(newRadius, 1) ~= liveRig.radius then
			layoutRigGeometry(liveRig, newCenter, newRadius)
		elseif newCenter ~= liveRig.center then
			moveRig(liveRig, newCenter)
		end
	end

	function handle:pulseShock(clock: number)
		if not released then
			liveRig.shockStartedAt = clock
		end
	end

	function handle:detonate(clock: number)
		if not released then
			detonateRig(liveRig, clock)
		end
	end

	function handle:step(dt: number, clock: number, telegraphProgress: number, isActive: boolean, fade: number)
		if released then
			return
		end
		if isActive and not liveRig.active then
			detonateRig(liveRig, clock)
		end
		if not liveRig.active then
			stepTelegraph(liveRig, dt, clock, telegraphProgress)
		else
			stepActiveZone(liveRig, dt, clock, fade)
		end
	end

	function handle:release()
		if released then
			return
		end
		released = true
		releaseRig(liveRig)
	end

	return handle
end

local function ensureOneShotLoop()
	if oneShotConn then
		return
	end
	oneShotConn = RunService.RenderStepped:Connect(function(dt: number)
		local clock = os.clock()
		for i = #activeOneShots, 1, -1 do
			local item = activeOneShots[i]
			local elapsed = clock - item.startedAt
			local total = item.activeSeconds + item.fadeSeconds
			if elapsed >= total then
				item.handle:release()
				table.remove(activeOneShots, i)
			else
				local fade = if elapsed > item.activeSeconds and item.fadeSeconds > 0
					then (elapsed - item.activeSeconds) / item.fadeSeconds
					else 0
				item.handle:step(dt, clock, 1, true, fade)
			end
		end
		if #activeOneShots == 0 and oneShotConn then
			oneShotConn:Disconnect()
			oneShotConn = nil
		end
	end)
end

function GroundAoE.clearOneShots()
	for i = #activeOneShots, 1, -1 do
		activeOneShots[i].handle:release()
		table.remove(activeOneShots, i)
	end
	if oneShotConn then
		oneShotConn:Disconnect()
		oneShotConn = nil
	end
end

function GroundAoE.playOneShot(spec: OneShotSpec)
	local handle = GroundAoE.acquire(spec.preset, spec.center, spec.radius)
	if not handle then
		return
	end
	local clock = os.clock()
	handle:detonate(clock)
	handle:step(0, clock, 1, true, 0)
	table.insert(activeOneShots, {
		handle = handle,
		startedAt = clock,
		activeSeconds = math.max(spec.activeSeconds, 0),
		fadeSeconds = math.max(spec.fadeSeconds, MIN_FADE_SECONDS),
	})
	ensureOneShotLoop()
end

return GroundAoE
