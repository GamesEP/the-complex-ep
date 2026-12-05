--!strict
--[[
	Coraza (`bulwark`): full-body translucent tempered-bronze second skin (`VfxBulwarkArmor.rbxmx`)
	tightly hugging every limb of the character with an occluded bronze Highlight and rising embers.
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

local BulwarkVfx = {}

local PREFAB_NAME = "VfxBulwarkArmor"
local CAST_FLOOR_Y = 0.28
local CAST_RING_FROM = 1.4
local CAST_RING_TO = 7.4
local CAST_RING_DURATION = 0.30
local CAST_RING_WIDTH = 0.65
local CAST_BURST_LIFT = Vector3.new(0, 0.4, 0)
local CAST_BURST_COUNT = 20
local CAST_BURST_SPEED = NumberRange.new(7, 15)
local CAST_BURST_LIFETIME = NumberRange.new(0.28, 0.52)
local CAST_BURST_SIZE = 0.42
local CAST_BURST_SPREAD = 65
local CAST_BURST_GRAVITY = 10
local CAST_BURST_DRAG = 3
local CAST_FLASH_RANGE = 14
local CAST_FLASH_BRIGHTNESS = 3.2
local CAST_FLASH_DURATION = 0.28
local SPECIAL_MESH_PAD_SCALE = 1.12
local MIN_FADE_SECONDS = 0.01
local DEPLETE_GRACE_SECONDS = 0.15
local EMBER_DISABLE_FADE = 0.35

type ActiveRig = {
	model: Model,
	conn: RBXScriptConnection,
}

type LimbShellSpec = {
	limb: BasePart,
	fallbackTemplate: BasePart?,
	pad: number,
	color: Color3,
	parent: Model,
}

local activeRigs: { [Instance]: ActiveRig } = {}

local function stopRig(key: Instance)
	local existing = activeRigs[key]
	if existing then
		existing.conn:Disconnect()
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

local function buildLimbBronzeShell(spec: LimbShellSpec): BasePart?
	local limb = spec.limb
	local pad = spec.pad
	local shell: BasePart
	if limb:IsA("MeshPart") then
		local cloned = limb:Clone()
		cloned:ClearAllChildren()
		pcall(function()
			(cloned :: any).TextureID = ""
		end)
		cloned.Size = limb.Size + Vector3.new(pad, pad, pad)
		shell = cloned
	else
		local specialMesh = limb:FindFirstChildOfClass("SpecialMesh")
		if specialMesh then
			local cloned = limb:Clone()
			for _, child in ipairs(cloned:GetChildren()) do
				if child:IsA("SpecialMesh") then
					child.TextureId = ""
					child.Scale = child.Scale * SPECIAL_MESH_PAD_SCALE
				else
					child:Destroy()
				end
			end
			cloned.Size = limb.Size + Vector3.new(pad * 0.5, pad * 0.5, pad * 0.5)
			shell = cloned
		elseif spec.fallbackTemplate then
			local cloned = spec.fallbackTemplate:Clone()
			cloned.Size = limb.Size + Vector3.new(pad, pad, pad)
			shell = cloned
		else
			return nil
		end
	end

	shell.Name = `BronzeShell_{limb.Name}`
	shell.Material = Enum.Material.ForceField
	shell.Color = spec.color
	shell.Transparency = 1
	shell.Anchored = false
	shell.Massless = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.CFrame = limb.CFrame
	shell.Parent = spec.parent

	local weld = Instance.new("Weld")
	weld.Name = "BulwarkShellWeld"
	weld.Part0 = limb
	weld.Part1 = shell
	weld.C0 = CFrame.identity
	weld.C1 = CFrame.identity
	weld.Parent = shell

	return shell
end

local function attachEmitterRoot(
	armorModel: Model,
	character: Model,
	root: BasePart,
	lightColor: Color3
): (PointLight?, ParticleEmitter?)
	local rootCandidate = armorModel.PrimaryPart or armorModel:FindFirstChild("Root")
	local emitterRoot: BasePart? = if rootCandidate and rootCandidate:IsA("BasePart") then rootCandidate else nil
	if not emitterRoot then
		return nil, nil
	end
	local torsoCandidate = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or root
	local torso: BasePart = if torsoCandidate and torsoCandidate:IsA("BasePart") then torsoCandidate else root
	emitterRoot.Anchored = false
	emitterRoot.Massless = true
	emitterRoot.CanCollide = false
	emitterRoot.CanQuery = false
	emitterRoot.CanTouch = false
	emitterRoot.CastShadow = false
	emitterRoot.CFrame = torso.CFrame

	local rootWeld = Instance.new("Weld")
	rootWeld.Name = "BulwarkRootWeld"
	rootWeld.Part0 = torso
	rootWeld.Part1 = emitterRoot
	rootWeld.C0 = CFrame.identity
	rootWeld.C1 = CFrame.identity
	rootWeld.Parent = emitterRoot

	local armorLight: PointLight? = nil
	local lightInst = emitterRoot:FindFirstChild("ArmorLight")
	if lightInst and lightInst:IsA("PointLight") then
		lightInst.Color = lightColor
		lightInst.Brightness = 0
		armorLight = lightInst
	end
	local armorEmbers: ParticleEmitter? = nil
	local emberInst = emitterRoot:FindFirstChild("ArmorEmbers")
	if emberInst and emberInst:IsA("ParticleEmitter") then
		emberInst.Enabled = true
		armorEmbers = emberInst
	end
	return armorLight, armorEmbers
end

local function spawnCastBurst(root: BasePart)
	local cfg = Config.VFX_BULWARK_ARMOR
	Vfx.ring({
		position = Vector3.new(root.Position.X, CAST_FLOOR_Y, root.Position.Z),
		from = CAST_RING_FROM,
		to = CAST_RING_TO,
		color = cfg.ringColor,
		duration = CAST_RING_DURATION,
		width = CAST_RING_WIDTH,
	})
	Vfx.burst({
		position = root.Position + CAST_BURST_LIFT,
		color = cfg.sparkColor,
		fadeTo = cfg.sparkFadeTo,
		count = CAST_BURST_COUNT,
		speed = CAST_BURST_SPEED,
		lifetime = CAST_BURST_LIFETIME,
		size = CAST_BURST_SIZE,
		spread = CAST_BURST_SPREAD,
		gravity = CAST_BURST_GRAVITY,
		drag = CAST_BURST_DRAG,
	})
	Vfx.flash({
		position = root.Position + CAST_BURST_LIFT,
		color = cfg.flashColor,
		range = CAST_FLASH_RANGE,
		brightness = CAST_FLASH_BRIGHTNESS,
		duration = CAST_FLASH_DURATION,
	})
end

local function startBulwarkLoop(
	targetPlayer: Player?,
	root: BasePart,
	armorModel: Model,
	shells: { BasePart },
	highlight: Highlight?,
	armorLight: PointLight?,
	armorEmbers: ParticleEmitter?,
	seconds: number
)
	local cfg = Config.VFX_BULWARK_ARMOR
	local startedAt = os.clock()
	local fadeInSec = math.max(cfg.fadeInSeconds, MIN_FADE_SECONDS)
	local fadeOutSec = math.max(cfg.fadeOutSeconds, MIN_FADE_SECONDS)
	local entry: ActiveRig
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local buffCleared = false
		if targetPlayer and elapsed > DEPLETE_GRACE_SECONDS then
			local untilAttr = targetPlayer:GetAttribute(Attr.Player.BulwarkUntil)
			if type(untilAttr) == "number" and untilAttr <= 0 then
				buffCleared = true
			end
		end
		if elapsed >= seconds or buffCleared or not root:IsDescendantOf(workspace) or not armorModel.Parent then
			conn:Disconnect()
			if activeRigs[root] == entry then
				activeRigs[root] = nil
			end
			if armorModel.Parent then
				armorModel:Destroy()
			end
			return
		end

		local visIn = math.clamp(elapsed / fadeInSec, 0, 1)
		local visOut = if elapsed > seconds - fadeOutSec then math.clamp((seconds - elapsed) / fadeOutSec, 0, 1) else 1
		local vis = math.min(visIn, visOut)
		local fade = 1 - vis

		local pulse = math.sin(elapsed * cfg.pulseSpeed) * cfg.pulseAmplitude
		local baseShellT = math.clamp(cfg.shellTransparency + pulse, 0.12, 0.65)
		local finalShellT = math.clamp(baseShellT + (1 - baseShellT) * fade, 0, 1)
		for _, shell in ipairs(shells) do
			shell.Transparency = finalShellT
		end
		if highlight then
			highlight.FillTransparency = math.clamp(cfg.fillTransparency + (1 - cfg.fillTransparency) * fade, 0, 1)
			highlight.OutlineTransparency =
				math.clamp(cfg.outlineTransparency + (1 - cfg.outlineTransparency) * fade, 0, 1)
		end
		if armorLight then
			armorLight.Brightness = cfg.lightBrightness * vis
		end
		if armorEmbers then
			armorEmbers.Enabled = fade < EMBER_DISABLE_FADE
		end
	end)
	entry = { model = armorModel, conn = conn }
	activeRigs[root] = entry
end

function BulwarkVfx.play(target: any, seconds: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	stopRig(root)
	spawnCastBurst(root)

	local character = root.Parent
	local template = Vfx.getModelTemplate(PREFAB_NAME)
	if not character or not character:IsA("Model") or not template then
		return
	end

	local cfg = Config.VFX_BULWARK_ARMOR
	local armorModel = template:Clone()
	armorModel.Name = "BulwarkBronzeSkin"

	local fallbackChild = armorModel:FindFirstChild("ShellTemplate")
	local fallbackTemplate: BasePart? = if fallbackChild and fallbackChild:IsA("BasePart") then fallbackChild else nil
	local armorLight, armorEmbers = attachEmitterRoot(armorModel, character, root, cfg.lightColor)

	local shells: { BasePart } = {}
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
			local shell = buildLimbBronzeShell({
				limb = child,
				fallbackTemplate = fallbackTemplate,
				pad = cfg.shellPad,
				color = cfg.bronzeColor,
				parent = armorModel,
			})
			if shell then
				table.insert(shells, shell)
			end
		end
	end
	if fallbackTemplate then
		fallbackTemplate:Destroy()
	end
	if #shells == 0 then
		armorModel:Destroy()
		return
	end

	local highlightInst = armorModel:FindFirstChild("ArmorHighlight")
	local highlight: Highlight? = if highlightInst and highlightInst:IsA("Highlight") then highlightInst else nil
	if highlight then
		highlight.Adornee = armorModel
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.FillColor = cfg.fillColor
		highlight.OutlineColor = cfg.outlineColor
		highlight.FillTransparency = 1
		highlight.OutlineTransparency = 1
	end
	armorModel.Parent = character

	local targetPlayer: Player? = if typeof(target) == "Instance" and target:IsA("Player") then target else nil
	startBulwarkLoop(targetPlayer, root, armorModel, shells, highlight, armorLight, armorEmbers, seconds)
end

return BulwarkVfx
