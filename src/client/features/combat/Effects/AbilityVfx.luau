--!strict
--[[
	Drafted abilities on the shared `UseAbility` remote (docs/abilities.md):
	- Rugido (`taunt`): inward-contracting magnetic vortex rings + roar pillar + pull tethers.
	- Coraza (`bulwark`): full-body translucent tempered-bronze second skin (`VfxBulwarkArmor.rbxmx`)
	  with occluded Highlight rim, rising bronze embers & reactive counter-blast.
	- Vórtice (`boomerang`): twin counter-spinning neon-magenta scythes + apex flash.
	- Santuario (`healZone`): pooled layered `GroundAoE` (`supportSanctuary`) + light pillar.
	- Barrera (`protectBuff`): cathedral stained-glass cut icosahedron (`VfxProtectBarrier.rbxmx`)
	  with dark wrought-iron lead lines, dual Glass + ForceField crystalline panels, shimmer sweep,
	  sealed floor glow & interior crystal motes.
	- Descarga (`shockwave`): sky thunderbolt + pillar + multi-hop chain lightning.

	Drawn from the server's CombatVfx broadcast, the caster included, so every player sees the same
	thing and the caster never sees it twice. The caster's own pose and audio are the local part.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Abilities = require(Shared.features.combat.Abilities)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.Parent.SoundPlayer)
local Common = require(script.Parent.Common)

local rootOfPlayer = Common.rootOfPlayer

local AbilityVfx = {}

local BOOMERANG_MIN_LEG_SECONDS = 0.05
local BOOMERANG_CATCH_HEIGHT = 2.4
local BOOMERANG_SPIN_RATE = 30
local BOOMERANG_ARC_OFFSET = 2.5
local BOOMERANG_DEBRIS = 0.24

type OrbitRig = {
	model: Model,
	conn: RBXScriptConnection,
	circle: Vfx.Circle?,
	lastHitAt: number?,
}
local activeBulwarkRigs: { [Instance]: OrbitRig } = {}
local activeProtectRigs: { [Instance]: OrbitRig } = {}

type ActiveHealZone = {
	handle: GroundAoE.Handle,
	conn: RBXScriptConnection,
}
local activeHealZones: { ActiveHealZone } = {}

local function stopOrbitRig(map: { [Instance]: OrbitRig }, key: Instance)
	local existing = map[key]
	if existing then
		existing.conn:Disconnect()
		if existing.circle then
			existing.circle:destroy()
		end
		if existing.model.Parent then
			existing.model:Destroy()
		end
		map[key] = nil
	end
end

function AbilityVfx.clearAllOrbits()
	for key in pairs(activeBulwarkRigs) do
		stopOrbitRig(activeBulwarkRigs, key)
	end
	for key in pairs(activeProtectRigs) do
		stopOrbitRig(activeProtectRigs, key)
	end
end

Players.PlayerRemoving:Connect(function(leaving: Player)
	local char = leaving.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if root then
		stopOrbitRig(activeBulwarkRigs, root)
		stopOrbitRig(activeProtectRigs, root)
	end
end)

function AbilityVfx.sharedAbilityLocal(abilityId: string)
	if abilityId == "execute" then
		SoundPlayer.play("playerAttackHeavy")
		PlayerAnimator.playLocal("attack", Config.COMBO_HITS)
	elseif abilityId == "taunt" then
		SoundPlayer.play("enemyGrabberWindup")
		PlayerAnimator.playLocal("taunt")
	elseif abilityId == "bulwark" then
		SoundPlayer.play("playerBlock")
		PlayerAnimator.playLocal("bulwark")
	elseif abilityId == "healPulse" then
		SoundPlayer.play("dropHeal")
		PlayerAnimator.playLocal("healPulse")
	elseif abilityId == "protectField" then
		SoundPlayer.play("dropBuff")
		PlayerAnimator.playLocal("protectField")
	elseif abilityId == "shockwave" then
		SoundPlayer.play("playerHeavyAttack")
		PlayerAnimator.playLocal("shockwave")
	end
end

-- Rugido (`taunt`): primal acoustic war-cry — staggered outward sonic shockwave rings,
-- expanding 3D ForceField soundwave domes from the chest/head, and a fiery damage-buff surge.
function AbilityVfx.taunt(target: any, radius: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local origin = root.Position
	local ground = Vector3.new(origin.X, 0.32, origin.Z)
	local roarMouth = origin + Vector3.new(0, 1.85, 0)

	-- Three staggered outward acoustic soundwave rings booming across the arena.
	Vfx.ring({
		position = ground + Vector3.new(0, 0.9, 0),
		from = 1.6,
		to = radius,
		color = Color3.fromRGB(255, 88, 38),
		duration = 0.34,
		width = 1.05,
		rise = 1.6,
	})
	task.delay(0.08, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.55, 0),
			from = 1.8,
			to = radius * 0.92,
			color = Color3.fromRGB(255, 194, 62),
			duration = 0.36,
			width = 0.82,
			rise = 1.1,
		})
	end)
	task.delay(0.16, function()
		Vfx.ring({
			position = ground,
			from = 2.0,
			to = radius * 0.82,
			color = Color3.fromRGB(255, 62, 42),
			duration = 0.36,
			width = 0.65,
			rise = 0.5,
			halo = false,
		})
	end)

	-- Twin expanding 3D acoustic pressure waves radiating from the caster's head/chest.
	Vfx.spawnTweenedPart({
		shape = Enum.PartType.Ball,
		size = Vector3.one * 2.4,
		cframe = CFrame.new(roarMouth),
		color = Color3.fromRGB(255, 128, 48),
		material = Enum.Material.ForceField,
		transparency = 0.16,
		duration = 0.32,
		goal = { Size = Vector3.one * (radius * 1.15), Transparency = 1 },
	})
	task.delay(0.08, function()
		Vfx.spawnTweenedPart({
			shape = Enum.PartType.Ball,
			size = Vector3.one * 2.0,
			cframe = CFrame.new(roarMouth),
			color = Color3.fromRGB(255, 215, 92),
			material = Enum.Material.ForceField,
			transparency = 0.28,
			duration = 0.40,
			goal = { Size = Vector3.one * (radius * 1.45), Transparency = 1 },
		})
	end)

	-- Fiery upward battle-cry surge confirming the +50% damage buff on the caster.
	Vfx.pillar({
		position = ground,
		radius = 2.4,
		height = 14,
		color = Color3.fromRGB(255, 86, 40),
		coreColor = Color3.fromRGB(255, 232, 145),
		duration = 0.38,
		rings = 2,
	})
	Vfx.burst({
		position = roarMouth,
		color = Color3.fromRGB(255, 232, 138),
		fadeTo = Color3.fromRGB(255, 58, 34),
		count = 30,
		speed = NumberRange.new(14, 30),
		lifetime = NumberRange.new(0.28, 0.56),
		size = 0.58,
		spread = 85,
		gravity = -6,
		drag = 3,
	})
	Vfx.flash({
		position = roarMouth,
		color = Color3.fromRGB(255, 118, 42),
		range = radius * 1.8,
		brightness = 5.0,
		duration = 0.38,
	})
end

local function getVfxModelTemplate(name: string): Model?
	local models = ReplicatedStorage:FindFirstChild("Models")
	if not models then
		return nil
	end
	local template = models:FindFirstChild(name)
	if template and template:IsA("Model") then
		return template
	end
	return nil
end

local function buildLimbBronzeShell(
	limb: BasePart,
	fallbackTemplate: BasePart?,
	pad: number,
	color: Color3,
	parent: Model
): BasePart?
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
					child.Scale = child.Scale * 1.12
				else
					child:Destroy()
				end
			end
			cloned.Size = limb.Size + Vector3.new(pad * 0.5, pad * 0.5, pad * 0.5)
			shell = cloned
		elseif fallbackTemplate then
			local cloned = fallbackTemplate:Clone()
			cloned.Size = limb.Size + Vector3.new(pad, pad, pad)
			shell = cloned
		else
			return nil
		end
	end

	shell.Name = `BronzeShell_{limb.Name}`
	shell.Material = Enum.Material.ForceField
	shell.Color = color
	shell.Transparency = 1
	shell.Anchored = false
	shell.Massless = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.CFrame = limb.CFrame
	shell.Parent = parent

	local weld = Instance.new("Weld")
	weld.Name = "BulwarkShellWeld"
	weld.Part0 = limb
	weld.Part1 = shell
	weld.C0 = CFrame.identity
	weld.C1 = CFrame.identity
	weld.Parent = shell

	return shell
end

-- Coraza (`bulwark`): full-body translucent tempered-bronze second skin (`VfxBulwarkArmor.rbxmx`)
-- tightly hugging every limb of the character with an occluded bronze Highlight and rising embers.
function AbilityVfx.bulwark(target: any, seconds: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	stopOrbitRig(activeBulwarkRigs, root)

	local cfg = Config.VFX_BULWARK_ARMOR
	local ground = Vector3.new(root.Position.X, 0.28, root.Position.Z)
	Vfx.ring({
		position = ground,
		from = 1.4,
		to = 7.4,
		color = cfg.ringColor,
		duration = 0.30,
		width = 0.65,
	})
	Vfx.burst({
		position = root.Position + Vector3.new(0, 0.4, 0),
		color = cfg.sparkColor,
		fadeTo = cfg.sparkFadeTo,
		count = 20,
		speed = NumberRange.new(7, 15),
		lifetime = NumberRange.new(0.28, 0.52),
		size = 0.42,
		spread = 65,
		gravity = 10,
		drag = 3,
	})
	Vfx.flash({
		position = root.Position + Vector3.new(0, 0.4, 0),
		color = cfg.flashColor,
		range = 14,
		brightness = 3.2,
		duration = 0.28,
	})

	local character = root.Parent
	local template = getVfxModelTemplate("VfxBulwarkArmor")
	if not character or not character:IsA("Model") or not template then
		return
	end

	local armorModel = template:Clone()
	armorModel.Name = "BulwarkBronzeSkin"

	local fallbackChild = armorModel:FindFirstChild("ShellTemplate")
	local fallbackTemplate: BasePart? = if fallbackChild and fallbackChild:IsA("BasePart") then fallbackChild else nil

	local rootCandidate = armorModel.PrimaryPart or armorModel:FindFirstChild("Root")
	local emitterRoot: BasePart? = if rootCandidate and rootCandidate:IsA("BasePart") then rootCandidate else nil
	local armorLight: PointLight? = nil
	local armorEmbers: ParticleEmitter? = nil
	if emitterRoot then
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

		local lightInst = emitterRoot:FindFirstChild("ArmorLight")
		if lightInst and lightInst:IsA("PointLight") then
			lightInst.Color = cfg.lightColor
			lightInst.Brightness = 0
			armorLight = lightInst
		end
		local emberInst = emitterRoot:FindFirstChild("ArmorEmbers")
		if emberInst and emberInst:IsA("ParticleEmitter") then
			emberInst.Enabled = true
			armorEmbers = emberInst
		end
	end

	local shells: { BasePart } = {}
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("BasePart") and child.Name ~= "HumanoidRootPart" then
			local shell = buildLimbBronzeShell(child, fallbackTemplate, cfg.shellPad, cfg.bronzeColor, armorModel)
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

	local startedAt = os.clock()
	local fadeInSec = math.max(cfg.fadeInSeconds, 0.01)
	local fadeOutSec = math.max(cfg.fadeOutSeconds, 0.01)

	local entry: OrbitRig
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= seconds or not root:IsDescendantOf(workspace) or not armorModel.Parent then
			conn:Disconnect()
			if activeBulwarkRigs[root] == entry then
				activeBulwarkRigs[root] = nil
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
			armorEmbers.Enabled = fade < 0.35
		end
	end)
	entry = { model = armorModel, conn = conn }
	activeBulwarkRigs[root] = entry
end

-- Coraza Reactive Counter-Blast: erupts when the armored player absorbs an enemy hit.
function AbilityVfx.bulwarkCounter(position: Vector3, radius: number)
	local ground = Vector3.new(position.X, 0.3, position.Z)
	Vfx.ring({
		position = ground,
		from = 1.6,
		to = radius,
		color = Color3.fromRGB(255, 190, 52),
		duration = 0.32,
		width = 0.88,
	})
	Vfx.ring({
		position = ground + Vector3.new(0, 0.15, 0),
		from = 1.2,
		to = radius * 0.7,
		color = Color3.fromRGB(255, 105, 38),
		duration = 0.24,
		width = 0.52,
		halo = false,
	})
	Vfx.flash({
		position = position,
		color = Color3.fromRGB(255, 195, 65),
		range = radius * 2.0,
		brightness = 5.0,
		duration = 0.28,
	})
	Vfx.burst({
		position = position + Vector3.new(0, 0.6, 0),
		color = Color3.fromRGB(255, 250, 200),
		fadeTo = Color3.fromRGB(255, 120, 32),
		count = 28,
		speed = NumberRange.new(20, 42),
		lifetime = NumberRange.new(0.22, 0.45),
		size = 0.55,
		spread = 85,
		gravity = 24,
		drag = 4,
	})
	Vfx.debris({
		origin = position + Vector3.new(0, 0.8, 0),
		count = 12,
		radius = 1.5,
		color = Color3.fromRGB(255, 205, 70),
		accentColor = Color3.fromRGB(255, 250, 215),
		speed = 32,
		upSpeed = 14,
		duration = 0.38,
		size = 0.42,
		stretch = true,
	})
end

local function attachBoomerangTrailAndGlow(hub: Part): (Trail, PointLight, ParticleEmitter, ParticleEmitter)
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(-2.1, 0, 0)
	att0.Parent = hub
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(2.1, 0, 0)
	att1.Parent = hub
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 245)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 55, 125)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 25, 165)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 0.24
	trail.LightEmission = 1
	trail.Parent = hub

	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 65, 140)
	glow.Range = 14
	glow.Brightness = 3.2
	glow.Shadows = false
	glow.Parent = hub

	local shed = Instance.new("ParticleEmitter")
	shed.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	shed.Color = ColorSequence.new(Color3.fromRGB(255, 225, 245), Color3.fromRGB(255, 45, 130))
	shed.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) })
	shed.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 1) })
	shed.Lifetime = NumberRange.new(0.2, 0.36)
	shed.Rate = 85
	shed.Speed = NumberRange.new(2, 6)
	shed.SpreadAngle = Vector2.new(180, 180)
	shed.LightEmission = 1
	shed.LightInfluence = 0
	shed.Parent = att0
	local shed2 = shed:Clone()
	shed2.Parent = att1
	return trail, glow, shed, shed2
end

-- Vórtice (`execute`): twin counter-spinning neon-magenta scythe boomerangs with apex turn flash.
function AbilityVfx.boomerang(caster: any, startPos: Vector3, apexPos: Vector3)
	local model = Instance.new("Model")
	model.Name = "BoomerangDaggers"
	model.Parent = workspace

	local hub = Instance.new("Part")
	hub.Anchored = true
	hub.CanCollide = false
	hub.CanQuery = false
	hub.CanTouch = false
	hub.CastShadow = false
	hub.Transparency = 1
	hub.Size = Vector3.one * 0.2
	hub.CFrame = CFrame.new(startPos)
	hub.Parent = model

	local startCf = CFrame.new(startPos)
	local bladeA = Vfx.smoothPart(Vector3.new(0.42, 0.2, 4.9), startCf, Color3.fromRGB(255, 55, 125), 0.06)
	bladeA.Parent = model
	local bladeB = Vfx.smoothPart(Vector3.new(4.9, 0.2, 0.42), startCf, Color3.fromRGB(255, 210, 235), 0.06)
	bladeB.Parent = model
	local arcA = Vfx.smoothPart(Vector3.new(0.42, 0.16, 3.6), startCf, Color3.fromRGB(255, 70, 145), 0.22)
	arcA.Parent = model
	local arcB = Vfx.smoothPart(Vector3.new(0.42, 0.16, 3.6), startCf, Color3.fromRGB(255, 185, 230), 0.22)
	arcB.Parent = model

	local trail, glow, shed, shed2 = attachBoomerangTrailAndGlow(hub)
	Vfx.burst({
		position = startPos,
		color = Color3.fromRGB(255, 225, 245),
		fadeTo = Color3.fromRGB(255, 55, 135),
		count = 16,
		speed = NumberRange.new(12, 24),
		size = 0.48,
	})

	local startedAt = os.clock()
	local outSec = Config.BOOMERANG_OUT_SECONDS
	local retSec = Config.BOOMERANG_RETURN_SECONDS
	local apexFlashed = false
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local progress = if elapsed <= outSec
			then elapsed / math.max(outSec, BOOMERANG_MIN_LEG_SECONDS)
			else 1 + (elapsed - outSec) / math.max(retSec, BOOMERANG_MIN_LEG_SECONDS)
		if progress >= 1 and not apexFlashed then
			apexFlashed = true
			Vfx.ring({
				position = Vector3.new(apexPos.X, 0.32, apexPos.Z),
				from = 1.2,
				to = 6.5,
				color = Color3.fromRGB(255, 65, 140),
				duration = 0.28,
				width = 0.65,
			})
			Vfx.flash({
				position = apexPos,
				color = Color3.fromRGB(255, 70, 145),
				range = 16,
				brightness = 3.8,
				duration = 0.22,
			})
			Vfx.burst({
				position = apexPos,
				color = Color3.fromRGB(255, 235, 245),
				fadeTo = Color3.fromRGB(220, 45, 165),
				count = 20,
				speed = NumberRange.new(14, 28),
				lifetime = NumberRange.new(0.22, 0.4),
				size = 0.5,
				drag = 4,
			})
		end
		if progress >= 2 or not model.Parent then
			conn:Disconnect()
			trail.Enabled = false
			shed.Enabled = false
			shed2.Enabled = false
			glow.Enabled = false
			bladeA.Transparency = 1
			bladeB.Transparency = 1
			arcA.Transparency = 1
			arcB.Transparency = 1
			Debris:AddItem(model, BOOMERANG_DEBRIS)
			return
		end
		local casterRoot = rootOfPlayer(caster)
		local livePos = if casterRoot
			then Vector3.new(casterRoot.Position.X, BOOMERANG_CATCH_HEIGHT, casterRoot.Position.Z)
			else startPos
		local pos = Abilities.boomerangPosition(startPos, apexPos, livePos, progress)
		local spinAngle = elapsed * BOOMERANG_SPIN_RATE
		local spinCf = CFrame.new(pos) * CFrame.Angles(0, spinAngle, 0)
		hub.CFrame = spinCf
		bladeA.CFrame = spinCf
		bladeB.CFrame = spinCf
		arcA.CFrame = spinCf * CFrame.new(BOOMERANG_ARC_OFFSET, 0, 0)
		arcB.CFrame = spinCf * CFrame.new(-BOOMERANG_ARC_OFFSET, 0, 0)
	end)
end

function AbilityVfx.clearHealZones()
	for _, zone in ipairs(activeHealZones) do
		zone.conn:Disconnect()
		zone.handle:release()
	end
	table.clear(activeHealZones)
end

-- Santuario (`healPulse`): descending light pillar paired with a pooled layered `VfxGroundAoE`
-- (`supportSanctuary`: soft emerald under-glow, scrolling caustics, rotating Gothic seal, pulses).
function AbilityVfx.healZone(position: Vector3, radius: number, seconds: number)
	local ground = Vector3.new(position.X, 0, position.Z)
	Vfx.pillar({
		position = Vector3.new(position.X, 0.24, position.Z),
		radius = 2.8,
		height = 20,
		color = Color3.fromRGB(70, 245, 145),
		coreColor = Color3.fromRGB(220, 255, 232),
		duration = 0.5,
		rings = 2,
	})

	local handle = GroundAoE.acquire("supportSanctuary", ground, radius)
	if not handle then
		return
	end
	local startedAt = os.clock()
	handle:detonate(startedAt)
	handle:step(0, startedAt, 1, true, 0)

	local lastPulseAt = 0
	local entry: ActiveHealZone
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function(dt: number)
		local clock = os.clock()
		local elapsed = clock - startedAt
		if elapsed >= seconds then
			conn:Disconnect()
			handle:release()
			local idx = table.find(activeHealZones, entry)
			if idx then
				table.remove(activeHealZones, idx)
			end
			return
		end
		local fade = if elapsed > seconds - 0.55 then (elapsed - (seconds - 0.55)) / 0.55 else 0
		if elapsed - lastPulseAt >= 1.0 and fade < 0.2 then
			lastPulseAt = elapsed
			handle:pulseShock(clock)
		end
		handle:step(dt, clock, 1, true, fade)
	end)
	entry = { handle = handle, conn = conn }
	table.insert(activeHealZones, entry)
end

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
		accentColor = Color3.fromRGB(245, 248, 255),
		speed = 16,
		upSpeed = 9,
		duration = 0.42,
		size = 0.42,
		stretch = true,
	})
	Vfx.burst({
		position = worldCenter,
		color = Color3.fromRGB(245, 250, 255),
		fadeTo = color,
		count = 6,
		speed = NumberRange.new(8, 16),
		lifetime = NumberRange.new(0.18, 0.34),
		size = 0.34,
		drag = 5,
	})
end

local function collectBarrierParts(
	barrierModel: Model
): ({ BasePart }, { BarrierFacet }, BasePart?, PointLight?, ParticleEmitter?)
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
				if layer and idxStr and half then
					local idx = tonumber(idxStr)
					if idx then
						child.Color = stainedGlassColor(idx)
						child.Transparency = 1
						if layer == "Facet" then
							if half == "A" then
								fieldA[idx] = child
							else
								fieldB[idx] = child
							end
						else
							if half == "A" then
								glassA[idx] = child
							else
								glassB[idx] = child
							end
						end
					end
				else
					child.Color = cfg.leadColor
					child.Transparency = 1
					table.insert(leadParts, child)
				end
			end
		end
	end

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

	return leadParts, facets, baseSeal, light, motes
end

-- Barrera (`protectField`): cathedral stained-glass cut icosahedron (`VfxProtectBarrier.rbxmx`)
-- with dark lead ribs, dual translucent panels, shimmer sweep, floor seal & progressive fracture.
function AbilityVfx.protectBuff(seconds: number, caster: any?)
	local casterRoot = if caster then rootOfPlayer(caster) else nil
	local template = getVfxModelTemplate("VfxProtectBarrier")
	local cfg = Config.VFX_PROTECT_BARRIER
	local fadeInSec = math.max(cfg.fadeInSeconds, 0.01)
	local fadeOutSec = math.max(cfg.fadeOutSeconds, 0.01)

	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		local root = if targetPlayer:GetAttribute(Attr.Player.Downed) ~= true then rootOfPlayer(targetPlayer) else nil
		if root and root:IsDescendantOf(workspace) then
			stopOrbitRig(activeProtectRigs, root)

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
				position = Vector3.new(root.Position.X, 0.28, root.Position.Z),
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

			if not template then
				continue
			end

			local barrierModel = template:Clone()
			barrierModel.Name = "ProtectStainedGlassBarrier"
			local leadParts, facets, baseSeal, light, motes = collectBarrierParts(barrierModel)
			barrierModel:PivotTo(CFrame.new(root.Position + Vector3.new(0, cfg.offsetY, 0)))
			barrierModel.Parent = workspace

			local floorRing = Vfx.circle(cfg.cobaltColor, true)
			local startedAt = os.clock()
			local facetCount = math.max(#facets, 1)
			local leadCount = math.max(#leadParts, 1)
			local entry: OrbitRig
			local conn: RBXScriptConnection
			conn = RunService.RenderStepped:Connect(function()
				local clock = os.clock()
				local elapsed = clock - startedAt
				local rawHp = targetPlayer:GetAttribute(Attr.Player.ProtectShieldHP)
				local rawMax = targetPlayer:GetAttribute(Attr.Player.ProtectShieldMaxHP)
				local shieldDepleted = elapsed > 0.15 and type(rawHp) == "number" and rawHp <= 0
				if
					elapsed >= seconds
					or shieldDepleted
					or not root:IsDescendantOf(workspace)
					or not barrierModel.Parent
				then
					conn:Disconnect()
					floorRing:destroy()
					if activeProtectRigs[root] == entry then
						activeProtectRigs[root] = nil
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
				local intactFacets = math.clamp(math.ceil(integrity * facetCount), 0, facetCount)
				local shatteredCutoff = facetCount - intactFacets

				local hitAge = if entry.lastHitAt then clock - entry.lastHitAt else 99
				local hitFlash = if hitAge < 0.22 then (1 - hitAge / 0.22) * 0.34 else 0
				local strainFlicker = if integrity < 0.65
					then (0.65 - integrity) * 0.18 * math.abs(math.sin(elapsed * 22))
					else 0

				local visIn = math.clamp(elapsed / fadeInSec, 0, 1)
				local visOut = if elapsed > seconds - fadeOutSec
					then math.clamp((seconds - elapsed) / fadeOutSec, 0, 1)
					else 1
				local vis = math.min(visIn, visOut)
				local fade = 1 - vis
				local pulse = math.sin(elapsed * cfg.pulseSpeed) * cfg.pulseAmplitude

				local centerPos = root.Position + Vector3.new(0, cfg.offsetY, 0)
				local rotCF = CFrame.Angles(0, elapsed * cfg.spinSpeed, 0)
				local barrierCF = CFrame.new(centerPos) * rotCF
				barrierModel:PivotTo(barrierCF)

				floorRing:set(
					Vector3.new(root.Position.X, 0.22, root.Position.Z),
					cfg.floorRingRadius,
					cfg.floorRingWidth,
					math.clamp(cfg.floorRingTransparency + (1 - cfg.floorRingTransparency) * fade, 0, 1)
				)

				if baseSeal then
					local sealBase = math.clamp(cfg.baseSealTransparency + pulse * 0.8 - hitFlash * 0.4, 0.25, 0.92)
					baseSeal.Transparency = math.clamp(sealBase + (1 - sealBase) * fade, 0, 1)
				end

				-- Progressive lead-rib fracturing once the barrier drops below 40% HP.
				local intactLeads = if integrity < 0.40
					then math.clamp(math.ceil((integrity / 0.40) * leadCount), 4, leadCount)
					else leadCount
				local leadT = math.clamp(cfg.leadTransparency + (1 - cfg.leadTransparency) * fade, 0, 1)
				for idx, lead in ipairs(leadParts) do
					lead.Transparency = if idx <= intactLeads then leadT else 1
				end
				if light then
					light.Brightness = (cfg.lightBrightness * (0.45 + 0.55 * integrity) + hitFlash * 2.5) * vis
				end
				if motes then
					motes.Enabled = fade < 0.35
				end

				local cam = workspace.CurrentCamera
				local camPos = if cam then cam.CFrame.Position else centerPos + Vector3.new(0, 40, 40)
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
			end)
			entry = { model = barrierModel, conn = conn, circle = floorRing }
			activeProtectRigs[root] = entry
		end
	end
end

-- Barrera hit ripple & impact sparks right on the outer stained-glass dome surface.
function AbilityVfx.protectHit(target: any, _remainingHp: number, _maxHp: number, origin: Vector3?)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local rig = activeProtectRigs[root]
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
		color = Color3.fromRGB(245, 250, 255),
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
function AbilityVfx.protectBreak(target: any, pos: Vector3?)
	local root = rootOfPlayer(target)
	if root then
		stopOrbitRig(activeProtectRigs, root)
	end
	local center = pos or (if root then root.Position else nil)
	if not center then
		return
	end
	local cfg = Config.VFX_PROTECT_BARRIER
	Vfx.ring({
		position = Vector3.new(center.X, 0.3, center.Z),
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
		color = Color3.fromRGB(245, 250, 255),
		fadeTo = cfg.cobaltColor,
		count = 26,
		speed = NumberRange.new(12, 26),
		lifetime = NumberRange.new(0.24, 0.48),
		size = 0.48,
		drag = 4,
	})
end

function AbilityVfx.orbitSlice(position: Vector3)
	Vfx.burst({
		position = position + Vector3.new(0, 0.8, 0),
		color = Color3.fromRGB(255, 244, 214),
		fadeTo = Color3.fromRGB(142, 212, 252),
		count = 10,
		speed = NumberRange.new(12, 24),
		lifetime = NumberRange.new(0.16, 0.3),
		size = 0.42,
		drag = 5,
	})
	Vfx.flash({
		position = position,
		color = Color3.fromRGB(218, 178, 88),
		range = 10,
		brightness = 2.6,
		duration = 0.14,
	})
end

-- Descarga (`shockwave`): sky thunderbolt + pillar + double shockwave + multi-hop chain lightning.
function AbilityVfx.shockwave(position: Vector3, radius: number, chainPositions: { any }?)
	local ground = Vector3.new(position.X, 0.28, position.Z)
	local casterChest = position + Vector3.new(0, 1.2, 0)

	Vfx.lightning({
		from = position + Vector3.new(0, 32, 0),
		to = casterChest,
		color = Color3.fromRGB(165, 95, 255),
		coreColor = Color3.fromRGB(235, 248, 255),
		duration = 0.34,
		segments = 9,
		jitter = 2.2,
		thickness = 0.55,
		branches = 4,
	})
	Vfx.pillar({
		position = ground,
		radius = 2.4,
		height = 24,
		color = Color3.fromRGB(155, 90, 255),
		coreColor = Color3.fromRGB(235, 248, 255),
		duration = 0.32,
		rings = 2,
	})

	Vfx.ring({
		position = ground,
		from = 1.6,
		to = radius,
		color = Color3.fromRGB(175, 110, 255),
		duration = 0.34,
		width = 0.85,
	})
	task.delay(0.07, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.12, 0),
			from = 1.2,
			to = radius * 0.8,
			color = Color3.fromRGB(95, 235, 255),
			duration = 0.26,
			width = 0.5,
			halo = false,
		})
	end)
	Vfx.burst({
		position = casterChest,
		color = Color3.fromRGB(240, 248, 255),
		fadeTo = Color3.fromRGB(145, 75, 255),
		count = 32,
		speed = NumberRange.new(radius * 2.0, radius * 3.2),
		lifetime = NumberRange.new(0.24, 0.42),
		size = 0.55,
		spread = 90,
		drag = 5,
	})
	Vfx.flash({
		position = casterChest,
		color = Color3.fromRGB(165, 115, 255),
		range = radius * 2.2,
		brightness = 5.2,
		duration = 0.36,
	})

	if type(chainPositions) == "table" and #chainPositions > 0 then
		local prevPos = casterChest
		for hopIdx, targetPos in ipairs(chainPositions) do
			if typeof(targetPos) == "Vector3" then
				local fromP = prevPos
				local toP = targetPos + Vector3.new(0, 1.4, 0)
				task.delay((hopIdx - 1) * 0.035, function()
					Vfx.lightning({
						from = fromP,
						to = toP,
						color = if hopIdx % 2 == 1 then Color3.fromRGB(175, 95, 255) else Color3.fromRGB(75, 235, 255),
						coreColor = Color3.fromRGB(245, 252, 255),
						duration = 0.34,
						segments = 6,
						jitter = 1.65,
						thickness = 0.38,
						branches = 2,
					})
					Vfx.burst({
						position = toP,
						color = Color3.fromRGB(240, 252, 255),
						fadeTo = Color3.fromRGB(155, 85, 255),
						count = 12,
						speed = NumberRange.new(10, 22),
						lifetime = NumberRange.new(0.18, 0.34),
						size = 0.48,
						drag = 4,
					})
					Vfx.ring({
						position = Vector3.new(targetPos.X, 0.28, targetPos.Z),
						from = 0.8,
						to = 4.6,
						color = Color3.fromRGB(110, 235, 255),
						duration = 0.22,
						width = 0.42,
						halo = false,
					})
				end)
				prevPos = toP
			end
		end
	end
end

return AbilityVfx
