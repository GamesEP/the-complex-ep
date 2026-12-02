--!strict
--[[
	Client-only pooled player for layered, textured Ground AoE effects (`VfxGroundAoE.rbxmx`).

	Implements the 5-layer, 3-beat VFX pattern (anticipation -> impact -> dissipate):
	  1. `GlowDisc`       — soft radial under-glow (`vfx-soft-glow.png`)
	  2. `SplatPool`      — organic painted puddle silhouette (`vfx-splat-mask.png`)
	  3. `ScrollCaustics` — twin counter-scrolling `Texture` layers clipped to a flat cylinder cap
	                        (`vfx-caustic-noise.png`, animated via `OffsetStudsU/V`)
	  4. `RuneRing`       — slowly rotating Gothic alchemy seal (`vfx-rune-circle.png`)
	  5. `TelegraphFill`  — crisp outer rim + eased expanding fill disc (`vfx-shock-ring.png`)
	  6. `EdgeShock`      — high-bloom impact shockwave ring + pooled `:Emit(n)` bursts
	                        (`vfx-smoke-flipbook.png` 4x4 flipbook & `VelocityPerpendicular` rings)

	All colours, timings, scroll rates, burst counts, and bloom brightness live in
	`shared/core/Config/Vfx.luau`. Zero Parts or ParticleEmitters are created per hit.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local function resolveTex(key: string): VfxTextures.ResolvedTexture
	local spec = VfxTextures.spec(key)
	local resolvedUri = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	if type(resolvedUri) == "string" and resolvedUri ~= "" then
		return {
			uri = resolvedUri,
			isUploaded = true,
			useFlipbook = (spec ~= nil and (spec.flipbookGrid or 0) > 1),
		}
	end
	local id = if spec then Assets.id(spec.file) else 0
	return VfxTextures.resolveSpec(spec, id)
end

local GroundAoE = {}

local CYL_FLAT_ROT = CFrame.Angles(0, 0, math.rad(90))
local PARK_POS = Vector3.new(0, -500, 0)

export type Preset = {
	poolTextureKey: string?,
	useCaustics: boolean?,
	useAmbientVapor: boolean?,
	useAmbientSparks: boolean?,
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

type SurfaceLayer = {
	part: BasePart,
	gui: SurfaceGui,
	image: ImageLabel,
	fallback: Frame?,
	fallbackStroke: UIStroke?,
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

export type Handle = {
	step: (self: Handle, dt: number, clock: number, telegraphProgress: number, active: boolean, fade: number) -> (),
	reposition: (self: Handle, center: Vector3, radius: number?) -> (),
	detonate: (self: Handle, clock: number) -> (),
	pulseShock: (self: Handle, clock: number) -> (),
	release: (self: Handle) -> (),
}

local poolFolder: Folder? = nil
local templateModel: Model? = nil
local freePool: { RigInternal } = {}

-- Non-linear ease helpers (rubén's 3-beat rule: never linear tweens).
local function quadOut(t: number): number
	local inv = 1 - math.clamp(t, 0, 1)
	return 1 - inv * inv
end

local function quadIn(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c
end

local function cubicInOut(t: number): number
	local c = math.clamp(t, 0, 1)
	if c < 0.5 then
		return 4 * c * c * c
	end
	return 1 - ((-2 * c + 2) ^ 3) / 2
end

local function quintOut(t: number): number
	local inv = 1 - math.clamp(t, 0, 1)
	return 1 - inv * inv * inv * inv * inv
end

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

local function getTemplate(): Model?
	if templateModel and templateModel.Parent then
		return templateModel
	end
	local models = ReplicatedStorage:FindFirstChild("Models")
	local found = models and models:FindFirstChild("VfxGroundAoE")
	if found and found:IsA("Model") then
		templateModel = found
		return found
	end
	return nil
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
	}
end

local function applyLayerVisual(
	layer: SurfaceLayer,
	tex: VfxTextures.ResolvedTexture,
	color: Color3,
	transparency: number,
	brightness: number,
	rotation: number?,
	fillFallback: boolean?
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
	else
		layer.image.ImageTransparency = 1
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

local function applyTexturesToRig(rig: RigInternal)
	local softGlow = resolveTex("softGlow")
	local shockRing = resolveTex("shockRing")
	local runeCircle = resolveTex("runeCircle")
	local caustic = resolveTex("causticNoise")
	local poolKey = rig.preset.poolTextureKey or "splatMask"
	local poolTex = resolveTex(poolKey)
	local smoke = resolveTex("smokeFlipbook")

	rig.glow.image.Image = softGlow.uri
	rig.splat.image.Image = poolTex.uri
	rig.rune.image.Image = runeCircle.uri
	rig.shock.image.Image = shockRing.uri
	rig.teleOuter.Image = shockRing.uri
	rig.teleFill.Image = softGlow.uri
	rig.teleSweep.Image = shockRing.uri

	rig.causticA.Texture = caustic.uri
	rig.causticB.Texture = caustic.uri

	rig.impactBurst.Texture = smoke.uri
	rig.impactBurst.FlipbookLayout = if smoke.useFlipbook
		then Enum.ParticleFlipbookLayout.Grid4x4
		else Enum.ParticleFlipbookLayout.None
	rig.ambientVapor.Texture = smoke.uri
	rig.ambientVapor.FlipbookLayout = if smoke.useFlipbook
		then Enum.ParticleFlipbookLayout.Grid4x4
		else Enum.ParticleFlipbookLayout.None
	rig.groundSplatter.Texture = if shockRing.uri ~= ""
		then shockRing.uri
		else "rbxasset://textures/particles/sparkles_main.dds"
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
	if rig.glow.fallback then
		rig.glow.fallback.Visible = false
	end
	if rig.splat.fallback then
		rig.splat.fallback.Visible = false
	end
	if rig.rune.fallback then
		rig.rune.fallback.Visible = false
	end
	if rig.shock.fallback then
		rig.shock.fallback.Visible = false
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
	local tpl = getTemplate()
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

		preset = Config.VFX_GROUND_AOE.artilleroAcid,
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

local function layoutRigGeometry(rig: RigInternal, center: Vector3, radius: number)
	rig.center = Vector3.new(center.X, center.Y, center.Z)
	rig.radius = math.max(radius, 1)
	local diam = rig.radius * 2
	local floorY = center.Y

	rig.root.Size = Vector3.new(diam * 0.72, 0.25, diam * 0.72)
	rig.root.CFrame = CFrame.new(center.X, floorY + 0.25, center.Z)

	-- Stack thin ground layers cleanly without z-fighting from the isometric camera.
	rig.glow.part.Size = Vector3.new(diam * 1.18, 0.04, diam * 1.18)
	rig.glow.part.CFrame = CFrame.new(center.X, floorY + 0.04, center.Z)

	rig.splat.part.Size = Vector3.new(diam * 1.06, 0.04, diam * 1.06)
	rig.splat.part.CFrame = CFrame.new(center.X, floorY + 0.08, center.Z)

	-- Cylinder flat on Y (`Size.X` = thickness, `Size.Y/Z` = diameter) clips `Texture` to a circle.
	rig.scrollPart.Size = Vector3.new(0.05, diam * 0.88, diam * 0.88)
	rig.scrollPart.CFrame = CFrame.new(center.X, floorY + 0.11, center.Z) * CYL_FLAT_ROT

	rig.rune.part.Size = Vector3.new(diam * 1.02, 0.04, diam * 1.02)
	rig.rune.part.CFrame = CFrame.new(center.X, floorY + 0.145, center.Z)

	rig.telePart.Size = Vector3.new(diam, 0.04, diam)
	rig.telePart.CFrame = CFrame.new(center.X, floorY + 0.18, center.Z)

	rig.shock.part.Size = Vector3.new(diam, 0.04, diam)
	rig.shock.part.CFrame = CFrame.new(center.X, floorY + 0.22, center.Z)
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

	-- Tint pooled emitters and light for this preset.
	rig.light.Color = preset.poolGlowColor
	rig.light.Range = rig.radius * 2.35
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

	local softGlow = resolveTex("softGlow")
	local shockRing = resolveTex("shockRing")
	local runeCircle = resolveTex("runeCircle")
	local poolTex = resolveTex(preset.poolTextureKey or "splatMask")
	local causticTex = resolveTex("causticNoise")
	local isCracks = preset.poolTextureKey == "groundCracks"
	local useCaustics = preset.useCaustics ~= false
	local useVapor = preset.useAmbientVapor ~= false
	local useSparks = preset.useAmbientSparks ~= false
	local useActiveRune = preset.useActiveRune ~= false

	local released = false
	local handle = {} :: Handle

	function handle:reposition(newCenter: Vector3, newRadius: number?)
		if released or not rig then
			return
		end
		layoutRigGeometry(rig, newCenter, newRadius or rig.radius)
	end

	function handle:pulseShock(clock: number)
		if released or not rig then
			return
		end
		rig.shockStartedAt = clock
	end

	function handle:detonate(clock: number)
		if released or not rig or rig.active then
			return
		end
		rig.active = true
		rig.detonatedAt = clock
		rig.shockStartedAt = clock

		-- Beat 2: Immediate impact punch — emit pooled 4x4 flipbook splash + flat ground rings.
		if rig.preset.impactBurstCount > 0 then
			rig.impactBurst:Emit(rig.preset.impactBurstCount)
		end
		if rig.preset.impactGroundRingCount > 0 then
			rig.groundSplatter:Emit(rig.preset.impactGroundRingCount)
		end
		rig.ambientVapor.Enabled = useVapor
		rig.ambientSparks.Enabled = useSparks
		rig.light.Brightness = rig.preset.impactLightPeak

		-- Snap telegraph layers off cleanly on impact.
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

	function handle:step(dt: number, clock: number, telegraphProgress: number, isActive: boolean, fade: number)
		if released or not rig then
			return
		end
		local p = rig.preset
		if isActive and not rig.active then
			self:detonate(clock)
		end

		local diam = rig.radius * 2
		if not rig.active then
			-- BEAT 1: ANTICIPATION (eased telegraph fill + rotating Gothic rune seal + urgent pulse)
			local u = math.clamp(telegraphProgress, 0, 1)
			local easedIn = quadOut(math.min(u / 0.25, 1))
			local fillScale = 0.08 + 0.92 * cubicInOut(u)
			local urgency = math.clamp((u - 0.65) / 0.35, 0, 1)
			local pulse = 0.5 + 0.5 * math.sin(clock * (9 + 14 * urgency))
			local brightness = p.telegraphBaseBrightness
				+ (p.telegraphUrgentBrightness - p.telegraphBaseBrightness) * (urgency * (0.65 + 0.35 * pulse))

			rig.runeAngle = (rig.runeAngle + dt * p.telegraphRuneSpinDeg * (1 + 1.15 * urgency)) % 360

			-- Soft under-glow fades in with anticipation.
			applyLayerVisual(
				rig.glow,
				softGlow,
				p.telegraphGlowColor,
				1 - (0.34 + 0.28 * u) * easedIn,
				1.6 + 0.9 * urgency,
				nil,
				true
			)

			-- Gothic rune circle rotates steadily and brightens as impact nears.
			local runeColor = p.telegraphRuneColor:Lerp(p.impactShockColor, urgency * 0.6)
			applyLayerVisual(
				rig.rune,
				runeCircle,
				runeColor,
				1 - (0.62 + 0.34 * u) * easedIn,
				brightness,
				rig.runeAngle,
				false
			)

			-- Outer rim + expanding inner fill disc + sweeping inner warning ring.
			rig.teleGui.Brightness = brightness
			local rimColor = p.telegraphRimColor:Lerp(p.impactShockColor, urgency * 0.55)
			local fillColor = p.telegraphFillColor:Lerp(p.impactShockColor, urgency * 0.45)

			if shockRing.uri ~= "" then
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

			if softGlow.uri ~= "" then
				rig.teleFill.Size = UDim2.fromScale(fillScale, fillScale)
				rig.teleFill.ImageColor3 = fillColor
				rig.teleFill.ImageTransparency = 1 - (0.24 + 0.36 * u) * easedIn
			else
				rig.teleFill.ImageTransparency = 1
			end

			rig.light.Color = rimColor
			rig.light.Brightness = (0.65 + 1.35 * u + 0.45 * pulse * urgency) * easedIn
		else
			-- BEAT 2 & 3: IMPACT SHOCK + ACTIVE LAYERED ZONE + SMOOTH DISSIPATE
			local fadeT = math.clamp(fade, 0, 1)
			local vis = 1 - quadIn(fadeT)
			local sinceImpact = math.max(clock - (rig.detonatedAt or clock), 0)
			local sinceShock = math.max(clock - (rig.shockStartedAt or rig.detonatedAt or clock), 0)

			-- Disable continuous emitters early during dissipate so particles finish naturally.
			if fadeT > 0.08 then
				rig.ambientVapor.Enabled = false
				rig.ambientSparks.Enabled = false
			end

			-- Beat 2 fast shockwave ring (`QuintOut` scale-up + bloom punch -> dissolve).
			local shockT = sinceShock / math.max(p.impactShockDuration, 0.05)
			if shockT < 1 then
				local sEase = quintOut(shockT)
				local shockScale = 0.34 + (p.impactShockEndScale - 0.34) * sEase
				rig.shock.part.Size = Vector3.new(diam * shockScale, 0.04, diam * shockScale)
				local shockAlpha = (1 - quadIn(shockT)) * (1 - 0.15 * shockT) * vis
				applyLayerVisual(
					rig.shock,
					shockRing,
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

			-- Primary ground silhouette (organic puddle, seismic stone cracks, or soft sanctum bed).
			local splashPop = quadOut(math.min(sinceImpact / (if isCracks then 0.09 else 0.14), 1))
			if isCracks then
				local crackScale = 0.85 + 0.25 * splashPop
				rig.splat.part.Size = Vector3.new(diam * crackScale, 0.04, diam * crackScale)
				applyLayerVisual(
					rig.splat,
					poolTex,
					p.poolBaseColor,
					1 - 0.92 * vis * splashPop,
					p.activeBrightness * (1.25 - 0.45 * fadeT),
					rig.splatAngle,
					false
				)
			else
				local breathe = 1 + 0.03 * math.sin(clock * 4.8)
				local splatScale = (0.72 + 0.34 * splashPop) * breathe
				rig.splat.part.Size = Vector3.new(diam * splatScale, 0.04, diam * splatScale)
				applyLayerVisual(
					rig.splat,
					poolTex,
					p.poolBaseColor,
					1 - 0.78 * vis * splashPop,
					p.activeBrightness * 0.78,
					math.sin(clock * 0.7) * 4,
					true
				)
			end

			-- Twin counter-scrolling Voronoi caustic `Texture` layers clipped inside the cylinder cap.
			if useCaustics then
				rig.scrollU_A += dt * p.scrollSpeedA.X
				rig.scrollV_A += dt * p.scrollSpeedA.Y
				rig.scrollU_B += dt * p.scrollSpeedB.X
				rig.scrollV_B += dt * p.scrollSpeedB.Y
				rig.causticA.OffsetStudsU = rig.scrollU_A
				rig.causticA.OffsetStudsV = rig.scrollV_A
				rig.causticB.OffsetStudsU = rig.scrollU_B
				rig.causticB.OffsetStudsV = rig.scrollV_B
				local causticAlpha = if causticTex.isUploaded then 0.68 else 0.42
				rig.causticA.Transparency = 1 - causticAlpha * vis * splashPop
				rig.causticB.Transparency = 1 - (causticAlpha * 0.65) * vis * splashPop
			else
				rig.causticA.Transparency = 1
				rig.causticB.Transparency = 1
			end

			-- Soft glowing bed under the effect.
			applyLayerVisual(
				rig.glow,
				softGlow,
				p.poolGlowColor,
				1 - (0.56 + 0.10 * math.sin(clock * 6.2)) * vis,
				p.activeBrightness,
				nil,
				true
			)

			-- Slowly rotating Gothic rune ring framing active persistent zones (hidden on raw cracks).
			if useActiveRune then
				rig.runeAngle = (rig.runeAngle + dt * p.activeRuneSpinDeg) % 360
				applyLayerVisual(
					rig.rune,
					runeCircle,
					p.poolRuneColor,
					1 - 0.68 * vis,
					p.activeBrightness * 1.15,
					rig.runeAngle,
					false
				)
			else
				rig.rune.image.ImageTransparency = 1
				if rig.rune.fallback then
					rig.rune.fallback.Visible = false
				end
			end

			-- Light eases down from detonation peak to steady glow, then fades out.
			local peakDecay = quadOut(math.min(sinceImpact / 0.38, 1))
			local targetBright = p.impactLightPeak + (p.impactLightSettle - p.impactLightPeak) * peakDecay
			rig.light.Color = p.poolGlowColor
			rig.light.Brightness = targetBright * vis
		end
	end

	function handle:release()
		if released then
			return
		end
		released = true
		if not rig then
			return
		end
		local maxPool = Config.VFX_GROUND_AOE_POOL_SIZE or 16
		if #freePool < maxPool and rig.model.Parent then
			parkRig(rig)
			table.insert(freePool, rig)
		else
			if rig.model.Parent then
				hideRigVisuals(rig)
				Debris:AddItem(rig.model, 1.6)
			end
		end
	end

	return handle
end

--=============================================================================
-- Self-driving pooled one-shot helper (impacts, seismic cracks, sanctum bursts)
--=============================================================================

type OneShotEntry = {
	handle: Handle,
	startedAt: number,
	activeSeconds: number,
	fadeSeconds: number,
}

local activeOneShots: { OneShotEntry } = {}
local oneShotConn: RBXScriptConnection? = nil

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

function GroundAoE.playOneShot(
	presetName: string,
	center: Vector3,
	radius: number,
	activeSeconds: number,
	fadeSeconds: number
)
	local handle = GroundAoE.acquire(presetName, center, radius)
	if not handle then
		return
	end
	local clock = os.clock()
	handle:detonate(clock)
	handle:step(0, clock, 1, true, 0)
	table.insert(activeOneShots, {
		handle = handle,
		startedAt = clock,
		activeSeconds = math.max(activeSeconds, 0),
		fadeSeconds = math.max(fadeSeconds, 0.05),
	})
	ensureOneShotLoop()
end

return GroundAoE
