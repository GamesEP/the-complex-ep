--!strict
--[[
	Client-only pooled player for 3-layer scrolling Beam discharges (`VfxBeamLance.rbxmx`).

	Replaces per-shot cylinder parts & 20-segment `RailBeamRing` loops in Mago de Vitral's charged
	arcane ray with 3 stacked camera-facing scrolling `Beam`s (`CoreBeam`, `EnergyBeam`, `AuraBeam`)
	using `vfx-beam-energy.png` (`TextureMode = Wrap`, `TextureSpeed`) + pooled muzzle/impact sparks.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local VfxTextures = require(Shared.core.VfxTextures)

local BeamVfx = {}

local PARK_POS = Vector3.new(0, -500, 0)

export type Preset = {
	textureKey: string,
	coreColor: Color3,
	energyColor: Color3,
	auraColor: Color3,
	coreWidth: number,
	energyWidth: number,
	auraWidth: number,
	coreSpeed: number,
	energySpeed: number,
	auraSpeed: number,
	duration: number,
	muzzleSparks: number,
	impactSparks: number,
	lightBrightness: number,
}

type BeamRig = {
	model: Model,
	startNode: BasePart,
	endNode: BasePart,
	light: PointLight,
	muzzleSparks: ParticleEmitter,
	impactSparks: ParticleEmitter,
	core: Beam,
	energy: Beam,
	aura: Beam,
}

type LiveBeam = {
	rig: BeamRig,
	preset: Preset,
	startedAt: number,
}

local poolFolder: Folder? = nil
local templateModel: Model? = nil
local freePool: { BeamRig } = {}
local liveBeams: { LiveBeam } = {}
local stepConn: RBXScriptConnection? = nil

local function resolveTex(key: string): string
	local resolvedUri = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	if type(resolvedUri) == "string" and resolvedUri ~= "" then
		return resolvedUri
	end
	local spec = VfxTextures.spec(key)
	local id = if spec then Assets.id(spec.file) else 0
	return VfxTextures.resolveSpec(spec, id).uri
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
	f.Name = "VfxBeamPool"
	f.Parent = workspace
	poolFolder = f
	return f
end

local function getTemplate(): Model?
	if templateModel and templateModel.Parent then
		return templateModel
	end
	local models = ReplicatedStorage:FindFirstChild("Models")
	local found = models and models:FindFirstChild("VfxBeamLance")
	if found and found:IsA("Model") then
		templateModel = found
		return found
	end
	return nil
end

local function hideRigVisuals(rig: BeamRig)
	rig.core.Enabled = false
	rig.energy.Enabled = false
	rig.aura.Enabled = false
	rig.light.Brightness = 0
	rig.muzzleSparks.Enabled = false
	rig.impactSparks.Enabled = false
end

local function parkRig(rig: BeamRig)
	hideRigVisuals(rig)
	rig.startNode.CFrame = CFrame.new(PARK_POS)
	rig.endNode.CFrame = CFrame.new(PARK_POS + Vector3.new(0, 0, -2))
end

local function createRig(): BeamRig?
	local tpl = getTemplate()
	if not tpl then
		return nil
	end
	local clone = tpl:Clone()
	clone.Name = "VfxBeamLance_Pooled"
	clone.Parent = ensurePoolFolder()

	local startNode = clone:WaitForChild("StartNode") :: BasePart
	local endNode = clone:WaitForChild("EndNode") :: BasePart
	-- Self-heal `<Ref>` properties in case Rojo live-sync dropped them on hot-add.
	if not clone.PrimaryPart then
		clone.PrimaryPart = startNode
	end
	local a0 = startNode:WaitForChild("A0") :: Attachment
	local a1 = endNode:WaitForChild("A1") :: Attachment
	local core = startNode:WaitForChild("CoreBeam") :: Beam
	local energy = startNode:WaitForChild("EnergyBeam") :: Beam
	local aura = startNode:WaitForChild("AuraBeam") :: Beam
	for _, b in ipairs({ core, energy, aura }) do
		if not b.Attachment0 then
			b.Attachment0 = a0
		end
		if not b.Attachment1 then
			b.Attachment1 = a1
		end
	end

	local rig: BeamRig = {
		model = clone,
		startNode = startNode,
		endNode = endNode,
		light = startNode:WaitForChild("MuzzleLight") :: PointLight,
		muzzleSparks = startNode:WaitForChild("MuzzleSparks") :: ParticleEmitter,
		impactSparks = endNode:WaitForChild("ImpactSparks") :: ParticleEmitter,
		core = core,
		energy = energy,
		aura = aura,
	}
	parkRig(rig)
	return rig
end

local function releaseRig(rig: BeamRig)
	local maxPool = Config.VFX_BEAM_POOL_SIZE or 8
	if #freePool < maxPool and rig.model.Parent then
		parkRig(rig)
		table.insert(freePool, rig)
	elseif rig.model.Parent then
		hideRigVisuals(rig)
		Debris:AddItem(rig.model, 0.7)
	end
end

local function stepOne(item: LiveBeam, clock: number): boolean
	local p = item.preset
	local u = (clock - item.startedAt) / math.max(p.duration, 0.05)
	if u >= 1 or not item.rig.model.Parent then
		releaseRig(item.rig)
		return false
	end

	-- 3-beat beam curve: explosive 1-frame snap -> rapid core collapse -> wider aura fade-out.
	local punch = 1 + 0.25 * (1 - quintOut(math.min(u / 0.16, 1)))
	local coreCollapse = 1 - quadIn(math.clamp((u - 0.12) / 0.72, 0, 1))
	local energyCollapse = 1 - quadIn(math.clamp((u - 0.20) / 0.80, 0, 1))
	local auraFade = quadIn(u)

	local cw = p.coreWidth * punch * math.max(coreCollapse, 0.04)
	local ew = p.energyWidth * punch * math.max(energyCollapse, 0.08)
	local aw = p.auraWidth * (0.9 + 0.35 * quintOut(u))

	item.rig.core.Width0 = cw
	item.rig.core.Width1 = cw * 0.88
	item.rig.core.Transparency = NumberSequence.new(math.clamp(0.02 + 0.98 * (1 - coreCollapse), 0, 1))

	item.rig.energy.Width0 = ew
	item.rig.energy.Width1 = ew * 0.92
	item.rig.energy.Transparency = NumberSequence.new(math.clamp(0.08 + 0.92 * (1 - energyCollapse), 0, 1))

	item.rig.aura.Width0 = aw
	item.rig.aura.Width1 = aw * 1.1
	item.rig.aura.Transparency = NumberSequence.new(math.clamp(0.32 + 0.68 * auraFade, 0, 1))

	item.rig.light.Brightness = p.lightBrightness * (1 - auraFade)
	return true
end

local function ensureLoop()
	if stepConn then
		return
	end
	stepConn = RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		for i = #liveBeams, 1, -1 do
			if not stepOne(liveBeams[i], clock) then
				table.remove(liveBeams, i)
			end
		end
		if #liveBeams == 0 and stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end)
end

function BeamVfx.play(presetName: string, origin: Vector3, endPos: Vector3)
	local presetMap = Config.VFX_BEAM
	local preset = (presetMap and presetMap[presetName]) or (presetMap and presetMap.arcaneLance)
	if not preset then
		return
	end
	local delta = endPos - origin
	if delta.Magnitude < 0.5 then
		return
	end

	local rig: BeamRig? = table.remove(freePool)
	if not rig or not rig.model.Parent then
		rig = createRig()
	end
	if not rig then
		return
	end

	local texUri = resolveTex(preset.textureKey)
	local dir = delta.Unit
	rig.startNode.CFrame = CFrame.lookAt(origin, origin + dir)
	rig.endNode.CFrame = CFrame.lookAt(endPos, endPos + dir)

	rig.core.Texture = texUri
	rig.core.Color = ColorSequence.new(preset.coreColor)
	rig.core.TextureSpeed = preset.coreSpeed
	rig.core.Enabled = true

	rig.energy.Texture = texUri
	rig.energy.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, preset.coreColor),
		ColorSequenceKeypoint.new(0.45, preset.energyColor),
		ColorSequenceKeypoint.new(1, preset.auraColor),
	})
	rig.energy.TextureSpeed = preset.energySpeed
	rig.energy.Enabled = true

	rig.aura.Texture = texUri
	rig.aura.Color = ColorSequence.new(preset.auraColor)
	rig.aura.TextureSpeed = preset.auraSpeed
	rig.aura.Enabled = true

	rig.light.Color = preset.energyColor
	rig.light.Brightness = preset.lightBrightness

	rig.muzzleSparks.Color = ColorSequence.new(preset.coreColor, preset.auraColor)
	if preset.muzzleSparks > 0 then
		rig.muzzleSparks:Emit(preset.muzzleSparks)
	end
	rig.impactSparks.Color = ColorSequence.new(preset.coreColor, preset.auraColor)
	if preset.impactSparks > 0 then
		rig.impactSparks:Emit(preset.impactSparks)
	end

	local item: LiveBeam = {
		rig = rig,
		preset = preset,
		startedAt = os.clock(),
	}
	stepOne(item, item.startedAt)
	table.insert(liveBeams, item)
	ensureLoop()
end

return BeamVfx
