--!strict
--[[
	Drafted abilities on the shared `UseAbility` remote (docs/abilities.md):
	- Rugido (`taunt`): staggered outward sonic shockwaves + pressure domes + roar pillar.
	- Vórtice (`boomerang`): twin counter-spinning neon-magenta scythes + apex flash.
	- Santuario (`healZone`): pooled layered `GroundAoE` (`sanctuary`) + light pillar.
	- Repulsión (`shockwave`): sky thunderbolt + pillar + multi-hop chain lightning.
	Coraza (`BulwarkVfx`) and Barrera (`BarrierVfx`) live in sibling modules.

	Drawn from the server's CombatVfx broadcast, the caster included, so every player sees the same
	thing and the caster never sees it twice. The caster's own pose and audio are the local part.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Abilities = require(Shared.features.combat.Abilities)
local CombatAudio = require(Shared.features.combat.CombatAudio)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local Common = require(script.Parent.Common)

local rootOfPlayer = Common.rootOfPlayer

local AbilityVfx = {}

-- Rugido (`taunt`).
local TAUNT_FLOOR_Y = 0.32
local TAUNT_MOUTH_LIFT = Vector3.new(0, 1.85, 0)
local TAUNT_COLOR_PRIMARY = Color3.fromRGB(255, 88, 38)
local TAUNT_COLOR_GOLD = Color3.fromRGB(255, 194, 62)
local TAUNT_COLOR_CRIMSON = Color3.fromRGB(255, 62, 42)
local TAUNT_COLOR_DOME = Color3.fromRGB(255, 128, 48)
local TAUNT_COLOR_DOME_GOLD = Color3.fromRGB(255, 215, 92)
local TAUNT_COLOR_CORE = Color3.fromRGB(255, 232, 145)
local TAUNT_COLOR_SPARK = Color3.fromRGB(255, 232, 138)
local TAUNT_COLOR_SPARK_END = Color3.fromRGB(255, 58, 34)
local TAUNT_COLOR_FLASH = Color3.fromRGB(255, 118, 42)
local TAUNT_WAVE_STAGGER = 0.08

-- Vórtice (`boomerang`).
local BOOMERANG_MIN_LEG_SECONDS = 0.05
local BOOMERANG_CATCH_HEIGHT = 2.4
local BOOMERANG_SPIN_RATE = 30
local BOOMERANG_ARC_OFFSET = 2.5
local BOOMERANG_DEBRIS = 0.24
local BOOMERANG_TRAIL_SPAN = 2.1
local BOOMERANG_COLOR_CORE = Color3.fromRGB(255, 235, 245)
local BOOMERANG_COLOR_MAGENTA = Color3.fromRGB(255, 55, 125)
local BOOMERANG_COLOR_TAIL = Color3.fromRGB(165, 25, 165)
local BOOMERANG_COLOR_GLOW = Color3.fromRGB(255, 65, 140)
local BOOMERANG_COLOR_BLADE_B = Color3.fromRGB(255, 210, 235)
local BOOMERANG_COLOR_ARC_A = Color3.fromRGB(255, 70, 145)
local BOOMERANG_COLOR_ARC_B = Color3.fromRGB(255, 185, 230)
local BOOMERANG_COLOR_APEX_END = Color3.fromRGB(220, 45, 165)
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

-- Santuario (`healZone`).
local HEAL_PILLAR_Y = 0.24
local HEAL_COLOR = Color3.fromRGB(70, 245, 145)
local HEAL_CORE_COLOR = Color3.fromRGB(220, 255, 232)
local HEAL_FADE_SECONDS = 0.55
local HEAL_PULSE_INTERVAL = 1.0
local HEAL_PULSE_FADE_CUTOFF = 0.2

-- Repulsión (`shockwave`).
local SHOCK_FLOOR_Y = 0.28
local SHOCK_CHEST_LIFT = Vector3.new(0, 1.2, 0)
local SHOCK_SKY_LIFT = Vector3.new(0, 32, 0)
local SHOCK_HOP_LIFT = Vector3.new(0, 1.4, 0)
local SHOCK_HOP_STAGGER = 0.035
local SHOCK_VIOLET = Color3.fromRGB(165, 95, 255)
local SHOCK_VIOLET_BRIGHT = Color3.fromRGB(175, 110, 255)
local SHOCK_CYAN = Color3.fromRGB(95, 235, 255)
local SHOCK_HOP_CYAN = Color3.fromRGB(75, 235, 255)
local SHOCK_CORE = Color3.fromRGB(235, 248, 255)
local SHOCK_CORE_BRIGHT = Color3.fromRGB(245, 252, 255)

type ActiveHealZone = {
	handle: GroundAoE.Handle,
	conn: RBXScriptConnection,
}
local activeHealZones: { ActiveHealZone } = {}

function AbilityVfx.sharedAbilityLocal(abilityId: string)
	local cue = CombatAudio.abilityCastCue(abilityId)
	if cue then
		SoundPlayer.play(cue)
	end
	if abilityId == "execute" then
		PlayerAnimator.playLocal("attack", Config.COMBO_HITS)
	elseif
		abilityId == "taunt"
		or abilityId == "bulwark"
		or abilityId == "healPulse"
		or abilityId == "protectField"
		or abilityId == "shockwave"
	then
		PlayerAnimator.playLocal(abilityId)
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
	local ground = Vector3.new(origin.X, TAUNT_FLOOR_Y, origin.Z)
	local roarMouth = origin + TAUNT_MOUTH_LIFT

	Vfx.ring({
		position = ground + Vector3.new(0, 0.9, 0),
		from = 1.6,
		to = radius,
		color = TAUNT_COLOR_PRIMARY,
		duration = 0.34,
		width = 1.05,
		rise = 1.6,
	})
	task.delay(TAUNT_WAVE_STAGGER, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.55, 0),
			from = 1.8,
			to = radius * 0.92,
			color = TAUNT_COLOR_GOLD,
			duration = 0.36,
			width = 0.82,
			rise = 1.1,
		})
	end)
	task.delay(TAUNT_WAVE_STAGGER * 2, function()
		Vfx.ring({
			position = ground,
			from = 2.0,
			to = radius * 0.82,
			color = TAUNT_COLOR_CRIMSON,
			duration = 0.36,
			width = 0.65,
			rise = 0.5,
			halo = false,
		})
	end)

	Vfx.spawnTweenedPart({
		shape = Enum.PartType.Ball,
		size = Vector3.one * 2.4,
		cframe = CFrame.new(roarMouth),
		color = TAUNT_COLOR_DOME,
		material = Enum.Material.ForceField,
		transparency = 0.16,
		duration = 0.32,
		goal = { Size = Vector3.one * (radius * 1.15), Transparency = 1 },
	})
	task.delay(TAUNT_WAVE_STAGGER, function()
		Vfx.spawnTweenedPart({
			shape = Enum.PartType.Ball,
			size = Vector3.one * 2.0,
			cframe = CFrame.new(roarMouth),
			color = TAUNT_COLOR_DOME_GOLD,
			material = Enum.Material.ForceField,
			transparency = 0.28,
			duration = 0.40,
			goal = { Size = Vector3.one * (radius * 1.45), Transparency = 1 },
		})
	end)

	Vfx.pillar({
		position = ground,
		radius = 2.4,
		height = 14,
		color = TAUNT_COLOR_PRIMARY,
		coreColor = TAUNT_COLOR_CORE,
		duration = 0.38,
		rings = 2,
	})
	Vfx.burst({
		position = roarMouth,
		color = TAUNT_COLOR_SPARK,
		fadeTo = TAUNT_COLOR_SPARK_END,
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
		color = TAUNT_COLOR_FLASH,
		range = radius * 1.8,
		brightness = 5.0,
		duration = 0.38,
	})
end

local function attachBoomerangTrailAndGlow(hub: Part): (Trail, PointLight, ParticleEmitter, ParticleEmitter)
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(-BOOMERANG_TRAIL_SPAN, 0, 0)
	att0.Parent = hub
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(BOOMERANG_TRAIL_SPAN, 0, 0)
	att1.Parent = hub
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, BOOMERANG_COLOR_CORE),
		ColorSequenceKeypoint.new(0.45, BOOMERANG_COLOR_MAGENTA),
		ColorSequenceKeypoint.new(1, BOOMERANG_COLOR_TAIL),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = BOOMERANG_DEBRIS
	trail.LightEmission = 1
	trail.Parent = hub

	local glow = Instance.new("PointLight")
	glow.Color = BOOMERANG_COLOR_GLOW
	glow.Range = 14
	glow.Brightness = 3.2
	glow.Shadows = false
	glow.Parent = hub

	local shed = Instance.new("ParticleEmitter")
	shed.Texture = SPARK_TEXTURE
	shed.Color = ColorSequence.new(BOOMERANG_COLOR_CORE, BOOMERANG_COLOR_MAGENTA)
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

local function spawnBoomerangApexFlash(apexPos: Vector3)
	Vfx.ring({
		position = Vector3.new(apexPos.X, TAUNT_FLOOR_Y, apexPos.Z),
		from = 1.2,
		to = 6.5,
		color = BOOMERANG_COLOR_GLOW,
		duration = 0.28,
		width = 0.65,
	})
	Vfx.flash({
		position = apexPos,
		color = BOOMERANG_COLOR_ARC_A,
		range = 16,
		brightness = 3.8,
		duration = 0.22,
	})
	Vfx.burst({
		position = apexPos,
		color = BOOMERANG_COLOR_CORE,
		fadeTo = BOOMERANG_COLOR_APEX_END,
		count = 20,
		speed = NumberRange.new(14, 28),
		lifetime = NumberRange.new(0.22, 0.4),
		size = 0.5,
		drag = 4,
	})
end

-- Vórtice (`execute`): twin counter-spinning neon-magenta scythe boomerangs with apex turn flash.
function AbilityVfx.boomerang(caster: any, startPos: Vector3, apexPos: Vector3)
	local model = Instance.new("Model")
	model.Name = "BoomerangDaggers"
	model.Parent = workspace

	local startCf = CFrame.new(startPos)
	local hub = Vfx.part({
		parent = model,
		name = "BoomerangHub",
		color = BOOMERANG_COLOR_MAGENTA,
		transparency = 1,
		smooth = false,
		size = Vector3.one * 0.2,
		cframe = startCf,
	})
	local bladeA = Vfx.part({
		parent = model,
		color = BOOMERANG_COLOR_MAGENTA,
		transparency = 0.06,
		size = Vector3.new(0.42, 0.2, 4.9),
		cframe = startCf,
	})
	local bladeB = Vfx.part({
		parent = model,
		color = BOOMERANG_COLOR_BLADE_B,
		transparency = 0.06,
		size = Vector3.new(4.9, 0.2, 0.42),
		cframe = startCf,
	})
	local arcA = Vfx.part({
		parent = model,
		color = BOOMERANG_COLOR_ARC_A,
		transparency = 0.22,
		size = Vector3.new(0.42, 0.16, 3.6),
		cframe = startCf,
	})
	local arcB = Vfx.part({
		parent = model,
		color = BOOMERANG_COLOR_ARC_B,
		transparency = 0.22,
		size = Vector3.new(0.42, 0.16, 3.6),
		cframe = startCf,
	})

	local trail, glow, shed, shed2 = attachBoomerangTrailAndGlow(hub)
	Vfx.burst({
		position = startPos,
		color = BOOMERANG_COLOR_CORE,
		fadeTo = BOOMERANG_COLOR_MAGENTA,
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
			spawnBoomerangApexFlash(apexPos)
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
		local spinCf = CFrame.new(pos) * CFrame.Angles(0, elapsed * BOOMERANG_SPIN_RATE, 0)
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
-- (`sanctuary`: soft emerald under-glow, scrolling caustics, rotating Gothic seal, pulses).
function AbilityVfx.healZone(position: Vector3, radius: number, seconds: number)
	local ground = Vector3.new(position.X, 0, position.Z)
	Vfx.pillar({
		position = Vector3.new(position.X, HEAL_PILLAR_Y, position.Z),
		radius = 2.8,
		height = 20,
		color = HEAL_COLOR,
		coreColor = HEAL_CORE_COLOR,
		duration = 0.5,
		rings = 2,
	})

	local handle = GroundAoE.acquire("sanctuary", ground, radius)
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
		local fade = if elapsed > seconds - HEAL_FADE_SECONDS
			then (elapsed - (seconds - HEAL_FADE_SECONDS)) / HEAL_FADE_SECONDS
			else 0
		if elapsed - lastPulseAt >= HEAL_PULSE_INTERVAL and fade < HEAL_PULSE_FADE_CUTOFF then
			lastPulseAt = elapsed
			handle:pulseShock(clock)
		end
		handle:step(dt, clock, 1, true, fade)
	end)
	entry = { handle = handle, conn = conn }
	table.insert(activeHealZones, entry)
end

local function spawnShockwaveChainHops(startPos: Vector3, chainPositions: { any })
	local prevPos = startPos
	for hopIdx, targetPos in ipairs(chainPositions) do
		if typeof(targetPos) == "Vector3" then
			local fromP = prevPos
			local toP = targetPos + SHOCK_HOP_LIFT
			task.delay((hopIdx - 1) * SHOCK_HOP_STAGGER, function()
				Vfx.lightning({
					from = fromP,
					to = toP,
					color = if hopIdx % 2 == 1 then SHOCK_VIOLET_BRIGHT else SHOCK_HOP_CYAN,
					coreColor = SHOCK_CORE_BRIGHT,
					duration = 0.34,
					segments = 6,
					jitter = 1.65,
					thickness = 0.38,
					branches = 2,
				})
				Vfx.burst({
					position = toP,
					color = SHOCK_CORE_BRIGHT,
					fadeTo = SHOCK_VIOLET,
					count = 12,
					speed = NumberRange.new(10, 22),
					lifetime = NumberRange.new(0.18, 0.34),
					size = 0.48,
					drag = 4,
				})
				Vfx.ring({
					position = Vector3.new(targetPos.X, SHOCK_FLOOR_Y, targetPos.Z),
					from = 0.8,
					to = 4.6,
					color = SHOCK_CYAN,
					duration = 0.22,
					width = 0.42,
					halo = false,
				})
			end)
			prevPos = toP
		end
	end
end

-- Repulsión (`shockwave`): sky thunderbolt + pillar + double shockwave + multi-hop chain lightning.
function AbilityVfx.shockwave(position: Vector3, radius: number, chainPositions: { any }?)
	local ground = Vector3.new(position.X, SHOCK_FLOOR_Y, position.Z)
	local casterChest = position + SHOCK_CHEST_LIFT

	Vfx.lightning({
		from = position + SHOCK_SKY_LIFT,
		to = casterChest,
		color = SHOCK_VIOLET,
		coreColor = SHOCK_CORE,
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
		color = SHOCK_VIOLET,
		coreColor = SHOCK_CORE,
		duration = 0.32,
		rings = 2,
	})
	Vfx.ring({
		position = ground,
		from = 1.6,
		to = radius,
		color = SHOCK_VIOLET_BRIGHT,
		duration = 0.34,
		width = 0.85,
	})
	task.delay(0.07, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.12, 0),
			from = 1.2,
			to = radius * 0.8,
			color = SHOCK_CYAN,
			duration = 0.26,
			width = 0.5,
			halo = false,
		})
	end)
	Vfx.burst({
		position = casterChest,
		color = SHOCK_CORE,
		fadeTo = SHOCK_VIOLET,
		count = 32,
		speed = NumberRange.new(radius * 2.0, radius * 3.2),
		lifetime = NumberRange.new(0.24, 0.42),
		size = 0.55,
		spread = 90,
		drag = 5,
	})
	Vfx.flash({
		position = casterChest,
		color = SHOCK_VIOLET_BRIGHT,
		range = radius * 2.2,
		brightness = 5.2,
		duration = 0.36,
	})

	if type(chainPositions) == "table" and #chainPositions > 0 then
		spawnShockwaveChainHops(casterChest, chainPositions)
	end
end

return AbilityVfx
