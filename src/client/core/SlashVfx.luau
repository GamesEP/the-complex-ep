--!strict
--[[
	Client-only pooled player for 3-layer textured melee slashes & 360° whirlwinds (`VfxSlashArc.rbxmx`).

	Replaces per-swing Neon sphere chains (`spawnLightSlashArc`, `spawnCrescentArc`, `PlayerSpinRibbons`)
	with pooled layered crescent/swirl planes (`OuterPlane` + white-hot `CorePlane` + lagging
	`EchoPlane`) + pooled `:Emit(n)` directional sparks + bloom punch on a single shared `RenderStepped`.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local SlashVfx = {}

local PARK_POS = Vector3.new(0, -500, 0)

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
local templateModel: Model? = nil
local freePool: { SlashRig } = {}
local liveSlashes: { LiveSlash } = {}
local stepConn: RBXScriptConnection? = nil

local function resolveTex(key: string): VfxTextures.ResolvedTexture
	local spec = VfxTextures.spec(key)
	local resolvedUri = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	if type(resolvedUri) == "string" and resolvedUri ~= "" then
		return { uri = resolvedUri, isUploaded = true, useFlipbook = false }
	end
	local id = if spec then Assets.id(spec.file) else 0
	return VfxTextures.resolveSpec(spec, id)
end

local function quadIn(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c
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
	f.Name = "VfxSlashPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function getTemplate(): Model?
	if templateModel and templateModel.Parent then
		return templateModel
	end
	local models = ReplicatedStorage:FindFirstChild("Models")
	local found = models and models:FindFirstChild("VfxSlashArc")
	if found and found:IsA("Model") then
		templateModel = found
		return found
	end
	return nil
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
		local show = tr < 0.99
		local clipSize = if isFullCircleFallback then UDim2.fromScale(1, 1) else UDim2.fromScale(1, 0.42)
		if plane.topClip then
			plane.topClip.Size = clipSize
		end
		if plane.botClip then
			plane.botClip.Size = clipSize
		end
		if plane.topFb and plane.topStroke then
			plane.topFb.Visible = show
			plane.topStroke.Color = color
			plane.topStroke.Transparency = tr
			if plane.topMask then
				plane.topMask.Enabled = not isFullCircleFallback
			end
		end
		if plane.botFb and plane.botStroke then
			plane.botFb.Visible = show
			plane.botStroke.Color = color
			plane.botStroke.Transparency = tr
			if plane.botMask then
				plane.botMask.Enabled = not isFullCircleFallback
			end
		end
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
	for _, pl in ipairs({ rig.outer, rig.core, rig.echo }) do
		pl.part.CFrame = CFrame.new(PARK_POS)
	end
	rig.root.CFrame = CFrame.new(PARK_POS)
end

local function createRig(): SlashRig?
	local tpl = getTemplate()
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
	local maxPool = Config.VFX_SLASH_POOL_SIZE or 12
	if #freePool < maxPool and rig.model.Parent then
		parkRig(rig)
		table.insert(freePool, rig)
	elseif rig.model.Parent then
		-- Hide visuals immediately but defer destruction so live `:Emit()` sparks finish flying.
		hideRigVisuals(rig)
		Debris:AddItem(rig.model, 0.5)
	end
end

local function stepOne(item: LiveSlash, clock: number): boolean
	local p = item.preset
	local u = (clock - item.startedAt) / math.max(p.duration, 0.04)
	if u >= 1 or not item.rig.model.Parent then
		releaseRig(item.rig)
		return false
	end

	local basePos = if item.followRoot and item.followRoot.Parent
		then item.followRoot.Position + Vector3.new(0, 0.2, 0)
		else item.origin
	local pos = basePos + item.dir * (p.forwardOffset or 0)
	local lift = (p.liftHeight or 0) * u
	local ease = quintOut(u)
	local scale = p.startScale + (p.endScale - p.startScale) * ease
	local diam = item.radius * 2 * scale
	local sweepDeg = p.sweepStartDeg + (p.sweepEndDeg - p.sweepStartDeg) * ease
	local echoDeg = p.sweepStartDeg + (p.sweepEndDeg - p.sweepStartDeg) * quintOut(math.max(u - 0.14, 0))

	local baseCF = CFrame.lookAt(pos + Vector3.new(0, lift, 0), pos + item.dir + Vector3.new(0, lift, 0))
		* CFrame.Angles(0, 0, item.rollRad)
	local mainCF = baseCF * CFrame.Angles(0, math.rad(-sweepDeg), 0)
	local echoCF = baseCF * CFrame.Angles(0, math.rad(-echoDeg), 0) * CFrame.new(0, -0.05, 0)

	item.rig.outer.part.Size = Vector3.new(diam, 0.04, diam)
	item.rig.outer.part.CFrame = mainCF
	item.rig.core.part.Size = Vector3.new(diam * 1.01, 0.04, diam * 1.01)
	item.rig.core.part.CFrame = mainCF * CFrame.new(0, 0.04, 0)
	item.rig.echo.part.Size = Vector3.new(diam * 0.94, 0.04, diam * 0.94)
	item.rig.echo.part.CFrame = echoCF

	-- 3-beat punch: instant white-hot bloom flash on frames 1-3, rapid core snap, smooth wake fade.
	local fadeOuter = if u > 0.35 then quadIn((u - 0.35) / 0.65) else 0
	local fadeCore = if u > 0.18 then quadIn((u - 0.18) / 0.82) else 0
	local fadeEcho = if u > 0.25 then quadIn((u - 0.25) / 0.75) else 0

	local isFullCircle = p.textureKey == "whirlwindSwirl"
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

local function spawnInternal(
	presetName: string,
	origin: Vector3,
	direction: Vector3,
	followRoot: BasePart?,
	radiusOverride: number?,
	rollOverrideRad: number?
)
	local presetMap = Config.VFX_SLASH
	local preset = (presetMap and presetMap[presetName]) or (presetMap and presetMap.light1)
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

	local flat = Vector3.new(direction.X, 0, direction.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local radius = radiusOverride or preset.radius
	local rollRad = rollOverrideRad or math.rad(preset.rollDeg)

	-- Emit directional (or 360° whirlwind) sparks once from the pooled emitter.
	local isWhirlwind = preset.textureKey == "whirlwindSwirl"
	rig.sparks.SpreadAngle = if isWhirlwind then Vector2.new(180, 48) else Vector2.new(52, 24)
	local sparkPos = if isWhirlwind then origin else (origin + dir * (radius * 0.55))
	rig.root.CFrame = CFrame.lookAt(sparkPos, sparkPos + dir)
	rig.sparks.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.coreColor),
		ColorSequenceKeypoint.new(1, preset.outerColor),
	})
	if preset.sparkCount > 0 then
		rig.sparks:Emit(preset.sparkCount)
	end
	rig.light.Color = preset.outerColor
	rig.light.Range = radius * 2.2
	rig.light.Brightness = preset.lightBrightness

	local item: LiveSlash = {
		rig = rig,
		preset = preset,
		followRoot = followRoot,
		origin = origin,
		dir = dir,
		radius = radius,
		rollRad = rollRad,
		startedAt = os.clock(),
		outerTex = resolveTex(preset.textureKey),
		coreTex = resolveTex(preset.coreTextureKey),
	}
	stepOne(item, item.startedAt)
	table.insert(liveSlashes, item)
	ensureLoop()
end

function SlashVfx.play(
	presetName: string,
	origin: Vector3,
	direction: Vector3,
	radiusOverride: number?,
	rollOverrideRad: number?
)
	spawnInternal(presetName, origin, direction, nil, radiusOverride, rollOverrideRad)
end

function SlashVfx.playFollow(root: BasePart, presetName: string, radiusOverride: number?, direction: Vector3?)
	if not root or not root.Parent then
		return
	end
	local dir = direction or root.CFrame.LookVector
	spawnInternal(presetName, root.Position + Vector3.new(0, 0.2, 0), dir, root, radiusOverride, nil)
end

return SlashVfx
