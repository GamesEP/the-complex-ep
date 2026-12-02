--!strict
--[[
	Generates tracked layered VFX prefab `.rbxmx` models under `assets/models/` using Lune
	(`@lune/roblox`), mounted at `ReplicatedStorage.Models.*` via `default.project.json`.

	Run whenever VFX prefab structure changes:
		lune run scripts/generate-vfx-prefabs.luau

	Every prefab is a single self-contained `Model` with explicit `PrimaryPart` (`Root`) and
	`WorldPivot` at the origin, cloned into a client object pool so zero Parts or ParticleEmitters
	are instantiated per hit or attack at runtime.
]]

local roblox = require("@lune/roblox")

local ModelOutput = require("./lib/model-output")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local UDim = roblox.UDim
local UDim2 = roblox.UDim2
local Color3 = roblox.Color3
local ColorSequence = roblox.ColorSequence
local ColorSequenceKeypoint = roblox.ColorSequenceKeypoint
local NumberSequence = roblox.NumberSequence
local NumberSequenceKeypoint = roblox.NumberSequenceKeypoint
local NumberRange = roblox.NumberRange
local Enum = roblox.Enum

local OUT_DIR = ModelOutput.outDir()

local function makeLayerPart(name: string, size: Vector3, cframe: any, parent: any, shape: any?): any
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function makeTopSurfaceGui(name: string, brightness: number, parent: any): any
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(512, 512)
	gui.LightInfluence = 0
	gui.Brightness = brightness
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = false
	gui.Parent = parent
	return gui
end

local function makeCenteredImage(name: string, parent: any): any
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ImageTransparency = 1
	img.ImageColor3 = Color3.fromRGB(255, 255, 255)
	img.ScaleType = Enum.ScaleType.Stretch
	img.BorderSizePixel = 0
	img.Parent = parent
	return img
end

-- Adds a subtle fallback circle outline/fill hidden whenever a real greyscale PNG texture is loaded,
-- so a fresh clone before `make sync-assets` still displays a readable, styled circular AoE.
local function makeFallbackRing(name: string, parent: any, thickness: number): any
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.94, 0.94)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = thickness
	stroke.Transparency = 1
	stroke.Parent = frame

	return frame
end

--=============================================================================
-- VfxGroundAoE: Reusable 5-layer ground telegraph + impact shock + scrolling pool
--=============================================================================

local function buildGroundAoE(): any
	local model = Instance.new("Model")
	model.Name = "VfxGroundAoE"

	-- Root emitter & light host (explicit PrimaryPart at world origin).
	local root = makeLayerPart("Root", Vector3.new(2, 0.2, 2), CFrame.new(0, 0.1, 0), model)
	model.PrimaryPart = root
	model.WorldPivot = CFrame.new(0, 0, 0)

	local poolLight = Instance.new("PointLight")
	poolLight.Name = "PoolLight"
	poolLight.Color = Color3.fromRGB(145, 255, 70)
	poolLight.Range = 22
	poolLight.Brightness = 0
	poolLight.Shadows = false
	poolLight.Parent = root

	-- Pooled impact burst (4x4 flipbook vapor/splash burst fired via `:Emit(n)` on detonation).
	local impactBurst = Instance.new("ParticleEmitter")
	impactBurst.Name = "ImpactBurst"
	impactBurst.Enabled = false
	impactBurst.Texture = "rbxasset://textures/particles/smoke_main.dds"
	impactBurst.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	impactBurst.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	impactBurst.FlipbookStartRandom = false
	impactBurst.LightInfluence = 0
	impactBurst.LightEmission = 0.85
	impactBurst.Brightness = 2.0
	impactBurst.EmissionDirection = Enum.NormalId.Top
	impactBurst.SpreadAngle = Vector2.new(68, 68)
	impactBurst.Speed = NumberRange.new(8, 22)
	impactBurst.Drag = 3.5
	impactBurst.Acceleration = Vector3.new(0, -14, 0)
	impactBurst.Lifetime = NumberRange.new(0.45, 0.85)
	impactBurst.RotSpeed = NumberRange.new(-65, 65)
	impactBurst.Rotation = NumberRange.new(0, 360)
	impactBurst.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(0.35, 3.2),
		NumberSequenceKeypoint.new(1, 4.6),
	})
	impactBurst.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.65, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	impactBurst.Parent = root

	-- Pooled flat ground splatter ring (`Orientation = VelocityPerpendicular` lays sprites flat).
	local groundRing = Instance.new("ParticleEmitter")
	groundRing.Name = "GroundSplatter"
	groundRing.Enabled = false
	groundRing.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	groundRing.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	groundRing.EmissionDirection = Enum.NormalId.Top
	groundRing.LightInfluence = 0
	groundRing.LightEmission = 0.92
	groundRing.Brightness = 2.6
	groundRing.Speed = NumberRange.new(0.25, 0.45)
	groundRing.SpreadAngle = Vector2.new(0, 0)
	groundRing.Lifetime = NumberRange.new(0.32, 0.52)
	groundRing.Rotation = NumberRange.new(0, 360)
	groundRing.RotSpeed = NumberRange.new(-35, 35)
	groundRing.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.2),
		NumberSequenceKeypoint.new(0.45, 8.5),
		NumberSequenceKeypoint.new(1, 11.5),
	})
	groundRing.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.55, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	groundRing.Parent = root

	-- Pooled ambient rising vapor (4x4 flipbook drifting smoothly off active ground hazard).
	local ambientVapor = Instance.new("ParticleEmitter")
	ambientVapor.Name = "AmbientVapor"
	ambientVapor.Enabled = false
	ambientVapor.Texture = "rbxasset://textures/particles/smoke_main.dds"
	ambientVapor.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	ambientVapor.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	ambientVapor.LightInfluence = 0
	ambientVapor.LightEmission = 0.55
	ambientVapor.Brightness = 1.4
	ambientVapor.EmissionDirection = Enum.NormalId.Top
	ambientVapor.Rate = 18
	ambientVapor.Speed = NumberRange.new(2.2, 5.2)
	ambientVapor.SpreadAngle = Vector2.new(20, 20)
	ambientVapor.Drag = 1.2
	ambientVapor.Lifetime = NumberRange.new(0.9, 1.55)
	ambientVapor.RotSpeed = NumberRange.new(-42, 42)
	ambientVapor.Rotation = NumberRange.new(0, 360)
	ambientVapor.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.5, 2.6),
		NumberSequenceKeypoint.new(1, 3.8),
	})
	ambientVapor.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(0.35, 0.42),
		NumberSequenceKeypoint.new(1, 1),
	})
	ambientVapor.Parent = root

	-- Pooled sizzling caustic sparks rising off the pool surface.
	local ambientSparks = Instance.new("ParticleEmitter")
	ambientSparks.Name = "AmbientSparks"
	ambientSparks.Enabled = false
	ambientSparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ambientSparks.LightInfluence = 0
	ambientSparks.LightEmission = 1
	ambientSparks.Brightness = 2.4
	ambientSparks.EmissionDirection = Enum.NormalId.Top
	ambientSparks.Rate = 18
	ambientSparks.Speed = NumberRange.new(4.5, 9.5)
	ambientSparks.SpreadAngle = Vector2.new(32, 32)
	ambientSparks.Lifetime = NumberRange.new(0.45, 0.95)
	ambientSparks.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, -0.35),
	})
	ambientSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.32),
		NumberSequenceKeypoint.new(0.5, 0.48),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	ambientSparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	ambientSparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 255, 145)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(115, 245, 55)),
	})
	ambientSparks.Parent = root

	-- Layer 1: Soft radial under-glow disc (`vfx-soft-glow.png`).
	local glowDisc = makeLayerPart("GlowDisc", Vector3.new(2, 0.04, 2), CFrame.new(0, 0.04, 0), model)
	local glowGui = makeTopSurfaceGui("Surface", 2.0, glowDisc)
	makeCenteredImage("Image", glowGui)
	makeFallbackRing("Fallback", glowGui, 10)

	-- Layer 2: Organic painted puddle silhouette (`vfx-splat-mask.png`).
	local splatPool = makeLayerPart("SplatPool", Vector3.new(2, 0.04, 2), CFrame.new(0, 0.075, 0), model)
	local splatGui = makeTopSurfaceGui("Surface", 1.7, splatPool)
	makeCenteredImage("Image", splatGui)
	makeFallbackRing("Fallback", splatGui, 14)

	-- Layer 3: Circular cylinder cap with twin counter-scrolling caustic `Texture` layers
	-- (`vfx-caustic-noise.png`). Cylinder rotated 90° on Z puts `+X` (Right face) flat facing UP,
	-- clipping the scrolling pattern cleanly into a true circle!
	local scrollCyl = makeLayerPart(
		"ScrollCaustics",
		Vector3.new(0.05, 2, 2),
		CFrame.new(0, 0.105, 0) * CFrame.Angles(0, 0, math.rad(90)),
		model,
		Enum.PartType.Cylinder
	)
	local texA = Instance.new("Texture")
	texA.Name = "CausticA"
	texA.Face = Enum.NormalId.Right
	texA.StudsPerTileU = 11
	texA.StudsPerTileV = 11
	texA.Transparency = 1
	texA.Color3 = Color3.fromRGB(155, 255, 70)
	texA.Parent = scrollCyl

	local texB = Instance.new("Texture")
	texB.Name = "CausticB"
	texB.Face = Enum.NormalId.Right
	texB.StudsPerTileU = 15
	texB.StudsPerTileV = 15
	texB.Transparency = 1
	texB.Color3 = Color3.fromRGB(220, 255, 130)
	texB.Parent = scrollCyl

	-- Layer 4: Rotating Medieval Gothic rune circle (`vfx-rune-circle.png`).
	local runeRing = makeLayerPart("RuneRing", Vector3.new(2, 0.04, 2), CFrame.new(0, 0.135, 0), model)
	local runeGui = makeTopSurfaceGui("Surface", 2.6, runeRing)
	makeCenteredImage("Image", runeGui)
	makeFallbackRing("Fallback", runeGui, 12)

	-- Layer 5: Telegraph fill + crisp boundary ring (`vfx-shock-ring.png` + `vfx-soft-glow.png`
	-- with `UIGradient` radial brightness ramp).
	local telegraph = makeLayerPart("TelegraphFill", Vector3.new(2, 0.04, 2), CFrame.new(0, 0.165, 0), model)
	local teleGui = makeTopSurfaceGui("Surface", 2.8, telegraph)
	makeCenteredImage("OuterRim", teleGui)
	local fillImg = makeCenteredImage("FillDisc", teleGui)
	fillImg.Size = UDim2.fromScale(0.1, 0.1)
	local sweepImg = makeCenteredImage("SweepRing", teleGui)
	sweepImg.Size = UDim2.fromScale(0.1, 0.1)
	makeFallbackRing("FallbackOuter", teleGui, 12)
	makeFallbackRing("FallbackFill", teleGui, 8)

	-- Layer 6: High-bloom impact shockwave ring (`vfx-shock-ring.png`), punched on detonation.
	local edgeShock = makeLayerPart("EdgeShock", Vector3.new(2, 0.04, 2), CFrame.new(0, 0.20, 0), model)
	local shockGui = makeTopSurfaceGui("Surface", 4.2, edgeShock)
	makeCenteredImage("Image", shockGui)
	makeFallbackRing("Fallback", shockGui, 16)

	return model
end

local function makeDualSurfaceGui(brightness: number, strokeThickness: number, parent: any): ()
	-- Named `GuiTop` / `GuiBottom` (never `TopSurface` / `BottomSurface`, which collide with
	-- `BasePart`'s built-in Enum.SurfaceType properties!). Bottom face rotates 180° so asymmetric
	-- slash crescents point forward (-Z) on both sides.
	for _, entry in ipairs({
		{ name = "GuiTop", face = Enum.NormalId.Top, rot = 0, gradRot = 90, isBottom = false },
		{ name = "GuiBottom", face = Enum.NormalId.Bottom, rot = 180, gradRot = -90, isBottom = true },
	}) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = entry.name
		gui.Face = entry.face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(512, 512)
		gui.LightInfluence = 0
		gui.Brightness = brightness
		gui.AlwaysOnTop = false
		gui.ResetOnSpawn = false
		gui.ClipsDescendants = false
		gui.Parent = parent

		local img = makeCenteredImage("Image", gui)
		img.Rotation = entry.rot

		-- Clipping container restricts directional slash fallbacks strictly to the forward crescent
		-- in front of the player (`Y = 0..0.42` on Top = `-Z` forward; bottom strip on Bottom),
		-- while expanding to `1.0` for 360° whirlwind spins (`SlashVfx`).
		local clip = Instance.new("Frame")
		clip.Name = "FallbackClip"
		clip.AnchorPoint = if entry.isBottom then Vector2.new(0, 1) else Vector2.new(0, 0)
		clip.Position = if entry.isBottom then UDim2.fromScale(0, 1) else UDim2.fromScale(0, 0)
		clip.Size = UDim2.fromScale(1, 0.42)
		clip.BackgroundTransparency = 1
		clip.BorderSizePixel = 0
		clip.ClipsDescendants = true
		clip.Parent = gui

		local fb = Instance.new("Frame")
		fb.Name = "Fallback"
		fb.AnchorPoint = Vector2.new(0.5, 0.5)
		fb.Position = if entry.isBottom then UDim2.new(0, 256, 1, -256) else UDim2.fromOffset(256, 256)
		fb.Size = UDim2.fromOffset(468, 468)
		fb.BackgroundTransparency = 1
		fb.BorderSizePixel = 0
		fb.Visible = false
		fb.Parent = clip

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = fb

		local stroke = Instance.new("UIStroke")
		stroke.Name = "Stroke"
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Thickness = strokeThickness
		stroke.Transparency = 1
		stroke.Parent = fb

		-- Parented directly inside `UIStroke` (not the Frame!) so Roblox actually applies the
		-- directional transparency gradient to the stroke, tapering the forward crescent tips cleanly.
		local grad = Instance.new("UIGradient")
		grad.Name = "CrescentMask"
		grad.Rotation = entry.gradRot
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.0),
			NumberSequenceKeypoint.new(0.16, 0.06),
			NumberSequenceKeypoint.new(0.30, 0.62),
			NumberSequenceKeypoint.new(0.39, 1.0),
			NumberSequenceKeypoint.new(1.0, 1.0),
		})
		grad.Parent = stroke
	end
end

--=============================================================================
-- VfxSlashArc: Pooled 3-layer melee crescent / whirlwind cyclone prefab
--=============================================================================

local function buildSlashArc(): any
	local model = Instance.new("Model")
	model.Name = "VfxSlashArc"

	local root = makeLayerPart("Root", Vector3.new(1, 0.2, 1), CFrame.new(0, 0, 0), model)
	model.PrimaryPart = root
	model.WorldPivot = CFrame.new(0, 0, 0)

	local light = Instance.new("PointLight")
	light.Name = "SlashLight"
	light.Color = Color3.fromRGB(255, 210, 120)
	light.Range = 16
	light.Brightness = 0
	light.Shadows = false
	light.Parent = root

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "SlashSparks"
	sparks.Enabled = false
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.LightInfluence = 0
	sparks.LightEmission = 1
	sparks.Brightness = 2.8
	sparks.EmissionDirection = Enum.NormalId.Front
	sparks.SpreadAngle = Vector2.new(52, 24)
	sparks.Speed = NumberRange.new(14, 28)
	sparks.Drag = 4.5
	sparks.Acceleration = Vector3.new(0, -18, 0)
	sparks.Lifetime = NumberRange.new(0.14, 0.30)
	sparks.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, -0.35),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.48),
		NumberSequenceKeypoint.new(0.4, 0.34),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Parent = root

	-- Layer 1: Wide coloured outer blade wake (`vfx-slash-arc.png` or `vfx-whirlwind-swirl.png`).
	local outerPlane = makeLayerPart("OuterPlane", Vector3.new(10, 0.04, 10), CFrame.new(0, 0, 0), model)
	makeDualSurfaceGui(3.4, 34, outerPlane)

	-- Layer 2: Razor white-hot leading edge (`vfx-slash-core.png` or inner cyclone core).
	local corePlane = makeLayerPart("CorePlane", Vector3.new(10, 0.04, 10), CFrame.new(0, 0.04, 0), model)
	makeDualSurfaceGui(5.0, 14, corePlane)

	-- Layer 3: Trailing energy echo (`vfx-slash-arc.png` lagging slightly behind the blade).
	local echoPlane = makeLayerPart("EchoPlane", Vector3.new(10, 0.04, 10), CFrame.new(0, -0.04, 0), model)
	makeDualSurfaceGui(2.4, 24, echoPlane)

	return model
end

--=============================================================================
-- VfxImpactFlash: Pooled billboard star-flare + ring + sparks + flipbook smoke
--=============================================================================

local function buildImpactFlash(): any
	local model = Instance.new("Model")
	model.Name = "VfxImpactFlash"

	local root = makeLayerPart("Root", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0, 0), model)
	model.PrimaryPart = root
	model.WorldPivot = CFrame.new(0, 0, 0)

	local light = Instance.new("PointLight")
	light.Name = "FlashLight"
	light.Color = Color3.fromRGB(255, 225, 130)
	light.Range = 16
	light.Brightness = 0
	light.Shadows = false
	light.Parent = root

	-- Camera-facing crisp star-glint + soft glow halo + expanding shock ring.
	local bb = Instance.new("BillboardGui")
	bb.Name = "StarBillboard"
	bb.Size = UDim2.fromScale(6, 6)
	bb.LightInfluence = 0
	bb.Brightness = 4.6
	bb.AlwaysOnTop = false
	bb.ResetOnSpawn = false
	bb.Adornee = root
	bb.Parent = root

	makeCenteredImage("HaloGlow", bb)
	makeCenteredImage("ImpactRing", bb)
	makeCenteredImage("CoreStar", bb)
	makeFallbackRing("FallbackRing", bb, 8)

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "ImpactSparks"
	sparks.Enabled = false
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.LightInfluence = 0
	sparks.LightEmission = 1
	sparks.Brightness = 3.0
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Speed = NumberRange.new(14, 34)
	sparks.Drag = 4.8
	sparks.Acceleration = Vector3.new(0, -38, 0)
	sparks.Lifetime = NumberRange.new(0.18, 0.38)
	sparks.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, -0.35),
	})
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.52),
		NumberSequenceKeypoint.new(0.5, 0.32),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	sparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparks.Parent = root

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "ImpactSmoke"
	smoke.Enabled = false
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	smoke.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	smoke.LightInfluence = 0
	smoke.LightEmission = 0.45
	smoke.Brightness = 1.6
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Speed = NumberRange.new(4, 12)
	smoke.Drag = 5
	smoke.Lifetime = NumberRange.new(0.26, 0.48)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.RotSpeed = NumberRange.new(-90, 90)
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.5, 2.0),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Parent = root

	local flatRing = Instance.new("ParticleEmitter")
	flatRing.Name = "FlatRing"
	flatRing.Enabled = false
	flatRing.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	flatRing.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	flatRing.EmissionDirection = Enum.NormalId.Top
	flatRing.LightInfluence = 0
	flatRing.LightEmission = 1
	flatRing.Brightness = 3.2
	flatRing.Speed = NumberRange.new(0.2, 0.35)
	flatRing.SpreadAngle = Vector2.new(0, 0)
	flatRing.Lifetime = NumberRange.new(0.20, 0.32)
	flatRing.Rotation = NumberRange.new(0, 360)
	flatRing.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(0.5, 5.2),
		NumberSequenceKeypoint.new(1, 7.0),
	})
	flatRing.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(1, 1),
	})
	flatRing.Parent = root

	return model
end

--=============================================================================
-- VfxBeamLance: Pooled 3-layer scrolling Beam prefab (Mago de Vitral arcane ray)
--=============================================================================

local function buildBeamLance(): any
	local model = Instance.new("Model")
	model.Name = "VfxBeamLance"

	local startNode = makeLayerPart("StartNode", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0, 0), model)
	local endNode = makeLayerPart("EndNode", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0, -10), model)
	model.PrimaryPart = startNode
	model.WorldPivot = CFrame.new(0, 0, 0)

	local a0 = Instance.new("Attachment")
	a0.Name = "A0"
	a0.Parent = startNode

	local a1 = Instance.new("Attachment")
	a1.Name = "A1"
	a1.Parent = endNode

	local muzzleLight = Instance.new("PointLight")
	muzzleLight.Name = "MuzzleLight"
	muzzleLight.Color = Color3.fromRGB(255, 168, 62)
	muzzleLight.Range = 24
	muzzleLight.Brightness = 0
	muzzleLight.Shadows = false
	muzzleLight.Parent = startNode

	local muzzleSparks = Instance.new("ParticleEmitter")
	muzzleSparks.Name = "MuzzleSparks"
	muzzleSparks.Enabled = false
	muzzleSparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	muzzleSparks.LightInfluence = 0
	muzzleSparks.LightEmission = 1
	muzzleSparks.Brightness = 3.0
	muzzleSparks.EmissionDirection = Enum.NormalId.Front
	muzzleSparks.SpreadAngle = Vector2.new(32, 32)
	muzzleSparks.Speed = NumberRange.new(16, 32)
	muzzleSparks.Drag = 4
	muzzleSparks.Lifetime = NumberRange.new(0.20, 0.40)
	muzzleSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	muzzleSparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	muzzleSparks.Parent = startNode

	local impactSparks = Instance.new("ParticleEmitter")
	impactSparks.Name = "ImpactSparks"
	impactSparks.Enabled = false
	impactSparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	impactSparks.LightInfluence = 0
	impactSparks.LightEmission = 1
	impactSparks.Brightness = 3.0
	impactSparks.EmissionDirection = Enum.NormalId.Back
	impactSparks.SpreadAngle = Vector2.new(68, 68)
	impactSparks.Speed = NumberRange.new(12, 26)
	impactSparks.Drag = 4
	impactSparks.Lifetime = NumberRange.new(0.20, 0.42)
	impactSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.60),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	impactSparks.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	impactSparks.Parent = endNode

	local function makeBeamLayer(
		name: string,
		width: number,
		speed: number,
		length: number,
		emission: number,
		brightness: number
	): any
		local b = Instance.new("Beam")
		b.Name = name
		b.Attachment0 = a0
		b.Attachment1 = a1
		b.FaceCamera = true
		b.Segments = 16
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = length
		b.TextureSpeed = speed
		b.Width0 = width
		b.Width1 = width
		b.LightInfluence = 0
		b.LightEmission = emission
		b.Brightness = brightness
		b.Enabled = false
		b.Parent = startNode
		return b
	end

	makeBeamLayer("CoreBeam", 1.5, 7.5, 10, 1.0, 3.6)
	makeBeamLayer("EnergyBeam", 3.6, 5.4, 8, 0.95, 2.6)
	makeBeamLayer("AuraBeam", 6.0, -3.2, 12, 0.75, 1.8)

	return model
end

local function writeModel(name: string, model: any)
	ModelOutput.write(OUT_DIR, `{name}.rbxmx`, model)
end

writeModel("VfxGroundAoE", buildGroundAoE())
writeModel("VfxSlashArc", buildSlashArc())
writeModel("VfxImpactFlash", buildImpactFlash())
writeModel("VfxBeamLance", buildBeamLance())
