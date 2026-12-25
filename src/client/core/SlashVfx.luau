--!strict
--[[
	Client-only pooled player for 3-layer textured melee slashes & 360° whirlwinds (`VfxSlashArc.rbxmx`).

	Replaces per-swing Neon sphere chains with pooled layered crescent/swirl planes (`OuterPlane` +
	white-hot `CorePlane` + lagging `EchoPlane`) + pooled `:Emit(n)` directional sparks + bloom
	punch on a single shared `RenderStepped`.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local Vfx = require(script.Parent.Vfx)
local VfxBudget = require(script.Parent.VfxBudget)

local SlashVfx = {}

local PREFAB_NAME = "VfxSlashArc"
local PARK_POS = Vector3.new(0, -500, 0)
local DEFAULT_POOL_SIZE = 12
local OVERFLOW_DEBRIS_SECONDS = 0.5
local MIN_DURATION = 0.04
local PLANE_THICKNESS = 0.04
local FOLLOW_LIFT = Vector3.new(0, 0.2, 0)
local ECHO_LAG = 0.14
-- The crescent textures are drawn at the plane's left: this much turns them to the swing's facing.
local CRESCENT_TURN = 90
local OUTER_FADE_START = 0.35
local CORE_FADE_START = 0.18
local ECHO_FADE_START = 0.25
local WHIRLWIND_SPREAD = Vector2.new(180, 48)
local DIRECTIONAL_SPREAD = Vector2.new(52, 24)
local FULL_CLIP_SIZE = UDim2.fromScale(1, 1)
local ARC_CLIP_SIZE = UDim2.fromScale(1, 0.42)

local quadIn = Vfx.ease.quadIn
local quintOut = Vfx.ease.quintOut

export type Preset = {
	textureKey: string,
	coreTextureKey: string,
	outerColor: Color3,
	coreColor: Color3,
	echoColor: Color3,
	radius: number,
	forwardOffset: number?,
	startScale: number,
	endScale: number,
	rollDeg: number,
	sweepStartDeg: number,
	sweepEndDeg: number,
	duration: number,
	outerBrightness: number,
	coreBrightness: number,
	sparkCount: number,
	lightBrightness: number,
	liftHeight: number?,
}

export type PlaySpec = {
	preset: string,
	origin: Vector3,
	direction: Vector3,
	followRoot: BasePart?,
	radius: number?,
	rollRad: number?,
}

type DualPlane = {
	part: BasePart,
	topGui: SurfaceGui,
	topImg: ImageLabel,
	topClip: Frame?,
	topFb: Frame?,
	topStroke: UIStroke?,
	topMask: UIGradient?,
	botGui: SurfaceGui,
	botImg: ImageLabel,
	botClip: Frame?,
	botFb: Frame?,
	botStroke: UIStroke?,
	botMask: UIGradient?,
}

type SlashRig = {
	model: Model,
	root: BasePart,
	light: PointLight,
	sparks: ParticleEmitter,
	outer: DualPlane,
	core: DualPlane,
	echo: DualPlane,
}

type LiveSlash = {
	rig: SlashRig,
	preset: Preset,
	followRoot: BasePart?,
	origin: Vector3,
	dir: Vector3,
	radius: number,
	rollRad: number,
	startedAt: number,
	outerTex: VfxTextures.ResolvedTexture,
	coreTex: VfxTextures.ResolvedTexture,
}

local poolFolder: Folder? = nil
local freePool: { SlashRig } = {}
local liveSlashes: { LiveSlash } = {}
local stepConn: RBXScriptConnection? = nil

local function ensurePoolFolder(): Folder
	if poolFolder and poolFolder.Parent then
		return poolFolder
	end
	local f = Instance.new("Folder")
	f.Name = "VfxSlashPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function bindDualPlane(model: Model, name: string): DualPlane
	local p = model:WaitForChild(name) :: BasePart
	local topGui = p:WaitForChild("GuiTop") :: SurfaceGui
	local botGui = p:WaitForChild("GuiBottom") :: SurfaceGui
	local topClipInst = topGui:FindFirstChild("FallbackClip")
	local botClipInst = botGui:FindFirstChild("FallbackClip")
	local topClip = if topClipInst and topClipInst:IsA("Frame") then topClipInst else nil
	local botClip = if botClipInst and botClipInst:IsA("Frame") then botClipInst else nil
	local topFbInst = if topClip then topClip:FindFirstChild("Fallback") else topGui:FindFirstChild("Fallback")
	local botFbInst = if botClip then botClip:FindFirstChild("Fallback") else botGui:FindFirstChild("Fallback")
	local topFb = if topFbInst and topFbInst:IsA("Frame") then topFbInst else nil
	local botFb = if botFbInst and botFbInst:IsA("Frame") then botFbInst else nil
	local topStroke = if topFb then topFb:FindFirstChildOfClass("UIStroke") else nil
	local botStroke = if botFb then botFb:FindFirstChildOfClass("UIStroke") else nil
	local topMask = (if topStroke then topStroke:FindFirstChildOfClass("UIGradient") else nil)
		or (if topFb then topFb:FindFirstChildOfClass("UIGradient") else nil)
	local botMask = (if botStroke then botStroke:FindFirstChildOfClass("UIGradient") else nil)
		or (if botFb then botFb:FindFirstChildOfClass("UIGradient") else nil)
	return {
		part = p,
		topGui = topGui,
		topImg = topGui:WaitForChild("Image") :: ImageLabel,
		topClip = topClip,
		topFb = topFb,
		topStroke = topStroke,
		topMask = topMask,
		botGui = botGui,
		botImg = botGui:WaitForChild("Image") :: ImageLabel,
		botClip = botClip,
		botFb = botFb,
		botStroke = botStroke,
		botMask = botMask,
	}
end

local function applySideFallback(
	clip: Frame?,
	fb: Frame?,
	stroke: UIStroke?,
	mask: UIGradient?,
	color: Color3,
	tr: number,
	isFullCircle: boolean
)
	if clip then
		clip.Size = if isFullCircle then FULL_CLIP_SIZE else ARC_CLIP_SIZE
	end
	if fb and stroke then
		fb.Visible = tr < 0.99
		stroke.Color = color
		stroke.Transparency = tr
		if mask then
			mask.Enabled = not isFullCircle
		end
	end
end

local function setDualPlaneVisual(
	plane: DualPlane,
	tex: VfxTextures.ResolvedTexture,
	color: Color3,
	transparency: number,
	brightness: number,
	isFullCircleFallback: boolean
)
	local tr = math.clamp(transparency, 0, 1)
	plane.topGui.Brightness = brightness
	plane.botGui.Brightness = brightness
	if tex.uri ~= "" then
		plane.topImg.Image = tex.uri
		plane.topImg.ImageColor3 = color
		plane.topImg.ImageTransparency = tr
		plane.botImg.Image = tex.uri
		plane.botImg.ImageColor3 = color
		plane.botImg.ImageTransparency = tr
		if plane.topFb then
			plane.topFb.Visible = false
		end
		if plane.botFb then
			plane.botFb.Visible = false
		end
	else
		plane.topImg.ImageTransparency = 1
		plane.botImg.ImageTransparency = 1
		applySideFallback(plane.topClip, plane.topFb, plane.topStroke, plane.topMask, color, tr, isFullCircleFallback)
		applySideFallback(plane.botClip, plane.botFb, plane.botStroke, plane.botMask, color, tr, isFullCircleFallback)
	end
end

local function hideRigVisuals(rig: SlashRig)
	rig.light.Brightness = 0
	rig.sparks.Enabled = false
	for _, pl in ipairs({ rig.outer, rig.core, rig.echo }) do
		pl.topImg.ImageTransparency = 1
		pl.botImg.ImageTransparency = 1
		if pl.topFb then
			pl.topFb.Visible = false
		end
		if pl.botFb then
			pl.botFb.Visible = false
		end
	end
end

local function parkRig(rig: SlashRig)
	hideRigVisuals(rig)
	local parkCf = CFrame.new(PARK_POS)
	for _, pl in ipairs({ rig.outer, rig.core, rig.echo }) do
		pl.part.CFrame = parkCf
	end
	rig.root.CFrame = parkCf
end

local function createRig(): SlashRig?
	local tpl = Vfx.getModelTemplate(PREFAB_NAME)
	if not tpl then
		return nil
	end
	local clone = tpl:Clone()
	clone.Name = "VfxSlashArc_Pooled"
	clone.Parent = ensurePoolFolder()
	local root = clone:WaitForChild("Root") :: BasePart
	local rig: SlashRig = {
		model = clone,
		root = root,
		light = root:WaitForChild("SlashLight") :: PointLight,
		sparks = root:WaitForChild("SlashSparks") :: ParticleEmitter,
		outer = bindDualPlane(clone, "OuterPlane"),
		core = bindDualPlane(clone, "CorePlane"),
		echo = bindDualPlane(clone, "EchoPlane"),
	}
	parkRig(rig)
	return rig
end

local function releaseRig(rig: SlashRig)
	local maxPool = Config.VFX_SLASH_POOL_SIZE or DEFAULT_POOL_SIZE
	if #freePool < maxPool and rig.model.Parent then
		parkRig(rig)
		table.insert(freePool, rig)
	elseif rig.model.Parent then
		-- Hide visuals immediately but defer destruction so live `:Emit()` sparks finish flying.
		hideRigVisuals(rig)
		Debris:AddItem(rig.model, OVERFLOW_DEBRIS_SECONDS)
	end
end

local function stepOne(item: LiveSlash, clock: number): boolean
	local p = item.preset
	local u = (clock - item.startedAt) / math.max(p.duration, MIN_DURATION)
	if u >= 1 or not item.rig.model.Parent then
		releaseRig(item.rig)
		return false
	end

	local basePos = if item.followRoot and item.followRoot.Parent
		then item.followRoot.Position + FOLLOW_LIFT
		else item.origin
	local pos = basePos + item.dir * (p.forwardOffset or 0)
	local lift = (p.liftHeight or 0) * u
	local ease = quintOut(u)
	local scale = p.startScale + (p.endScale - p.startScale) * ease
	local diam = item.radius * 2 * scale
	local isFullCircle = p.textureKey == "whirlwindSwirl"
	local startDeg = p.sweepStartDeg + (if isFullCircle then 0 else CRESCENT_TURN)
	local sweepDeg = startDeg + (p.sweepEndDeg - p.sweepStartDeg) * ease
	local echoDeg = startDeg + (p.sweepEndDeg - p.sweepStartDeg) * quintOut(math.max(u - ECHO_LAG, 0))

	local lifted = pos + Vector3.new(0, lift, 0)
	local baseCF = CFrame.lookAt(lifted, lifted + item.dir) * CFrame.Angles(0, 0, item.rollRad)
	local mainCF = baseCF * CFrame.Angles(0, math.rad(-sweepDeg), 0)
	local echoCF = baseCF * CFrame.Angles(0, math.rad(-echoDeg), 0) * CFrame.new(0, -0.05, 0)

	item.rig.outer.part.Size = Vector3.new(diam, PLANE_THICKNESS, diam)
	item.rig.outer.part.CFrame = mainCF
	item.rig.core.part.Size = Vector3.new(diam * 1.01, PLANE_THICKNESS, diam * 1.01)
	item.rig.core.part.CFrame = mainCF * CFrame.new(0, PLANE_THICKNESS, 0)
	item.rig.echo.part.Size = Vector3.new(diam * 0.94, PLANE_THICKNESS, diam * 0.94)
	item.rig.echo.part.CFrame = echoCF

	-- 3-beat punch: instant white-hot bloom flash on frames 1-3, rapid core snap, smooth wake fade.
	local fadeOuter = if u > OUTER_FADE_START then quadIn((u - OUTER_FADE_START) / (1 - OUTER_FADE_START)) else 0
	local fadeCore = if u > CORE_FADE_START then quadIn((u - CORE_FADE_START) / (1 - CORE_FADE_START)) else 0
	local fadeEcho = if u > ECHO_FADE_START then quadIn((u - ECHO_FADE_START) / (1 - ECHO_FADE_START)) else 0

	setDualPlaneVisual(
		item.rig.outer,
		item.outerTex,
		p.outerColor,
		0.08 + 0.92 * fadeOuter,
		p.outerBrightness * (1 - 0.35 * fadeOuter),
		isFullCircle
	)
	setDualPlaneVisual(
		item.rig.core,
		item.coreTex,
		p.coreColor,
		0.02 + 0.98 * fadeCore,
		p.coreBrightness * (1 - 0.45 * fadeCore),
		isFullCircle
	)
	setDualPlaneVisual(
		item.rig.echo,
		item.outerTex,
		p.echoColor,
		0.36 + 0.64 * fadeEcho,
		p.outerBrightness * 0.65,
		isFullCircle
	)

	if p.lightBrightness > 0 then
		item.rig.root.CFrame = CFrame.new(pos + item.dir * (item.radius * 0.45))
		item.rig.light.Brightness = p.lightBrightness * (1 - quadIn(u))
	end
	return true
end

local function ensureLoop()
	if stepConn then
		return
	end
	stepConn = RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		for i = #liveSlashes, 1, -1 do
			if not stepOne(liveSlashes[i], clock) then
				table.remove(liveSlashes, i)
			end
		end
		if #liveSlashes == 0 and stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end)
end

function SlashVfx.play(spec: PlaySpec)
	local presetMap = Config.VFX_SLASH
	local preset = (presetMap and presetMap[spec.preset]) or (presetMap and presetMap.light1)
	if not preset then
		return
	end

	local rig: SlashRig? = table.remove(freePool)
	if not rig or not rig.model.Parent then
		rig = createRig()
	end
	if not rig then
		return
	end

	local dir = Vfx.flatUnit(spec.direction)
	local radius = spec.radius or preset.radius
	local rollRad = spec.rollRad or math.rad(preset.rollDeg)

	-- Emit directional (or 360° whirlwind) sparks once from the pooled emitter.
	local isWhirlwind = preset.textureKey == "whirlwindSwirl"
	rig.sparks.SpreadAngle = if isWhirlwind then WHIRLWIND_SPREAD else DIRECTIONAL_SPREAD
	local sparkPos = if isWhirlwind then spec.origin else (spec.origin + dir * (radius * 0.55))
	rig.root.CFrame = CFrame.lookAt(sparkPos, sparkPos + dir)
	rig.sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.coreColor),
		ColorSequenceKeypoint.new(1, preset.outerColor),
	})
	if preset.sparkCount > 0 then
		rig.sparks:Emit(VfxBudget.count(preset.sparkCount))
	end
	rig.light.Color = preset.outerColor
	rig.light.Range = radius * 2.2
	rig.light.Enabled = VfxBudget.allowsLights()
	rig.light.Brightness = preset.lightBrightness

	local item: LiveSlash = {
		rig = rig,
		preset = preset,
		followRoot = spec.followRoot,
		origin = spec.origin,
		dir = dir,
		radius = radius,
		rollRad = rollRad,
		startedAt = os.clock(),
		outerTex = Vfx.resolveTexture(preset.textureKey),
		coreTex = Vfx.resolveTexture(preset.coreTextureKey),
	}
	stepOne(item, item.startedAt)
	table.insert(liveSlashes, item)
	ensureLoop()
end

function SlashVfx.playFollow(root: BasePart, presetName: string, radiusOverride: number?, direction: Vector3?)
	if not root or not root.Parent then
		return
	end
	SlashVfx.play({
		preset = presetName,
		origin = root.Position + FOLLOW_LIFT,
		direction = direction or root.CFrame.LookVector,
		followRoot = root,
		radius = radiusOverride,
	})
end

return SlashVfx
