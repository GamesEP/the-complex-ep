--!strict
--[[
	Drafted abilities on the shared `UseAbility` remote (docs/abilities.md):
	- Rugido (`taunt`): inward-contracting magnetic vortex rings + roar pillar + pull tethers.
	- Coraza (`bulwark`): 4 orbiting golden-steel armor plates + reactive counter-blast.
	- Vórtice (`boomerang`): twin counter-spinning neon-magenta scythes + apex flash.
	- Santuario (`healZone`): pooled layered `GroundAoE` (`supportSanctuary`) + light pillar.
	- Barrera (`protectBuff`): silver-gold squad tethers + 3 orbiting runic blades + slice sparks.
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

type OrbitRig = { model: Model, conn: RBXScriptConnection, circle: Vfx.Circle? }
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

-- Rugido (`taunt`): inward-contracting magnetic vortex rings + roar pillar + pull tethers.
function AbilityVfx.taunt(target: any, radius: number, pulledPositions: { any }?)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local origin = root.Position
	local ground = Vector3.new(origin.X, 0.28, origin.Z)

	Vfx.ring({
		position = ground,
		from = radius,
		to = 1.8,
		color = Color3.fromRGB(255, 78, 38),
		duration = 0.36,
		width = 0.95,
	})
	task.delay(0.08, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.12, 0),
			from = radius * 0.78,
			to = 1.4,
			color = Color3.fromRGB(255, 190, 58),
			duration = 0.3,
			width = 0.65,
		})
	end)

	Vfx.pillar({
		position = ground,
		radius = 2.6,
		height = 16,
		color = Color3.fromRGB(255, 85, 42),
		coreColor = Color3.fromRGB(255, 232, 145),
		duration = 0.38,
		rings = 2,
	})

	if type(pulledPositions) == "table" then
		for _, enemyPos in ipairs(pulledPositions) do
			if typeof(enemyPos) == "Vector3" then
				Vfx.tether({
					from = enemyPos + Vector3.new(0, 1.2, 0),
					to = root,
					color = Color3.fromRGB(255, 72, 42),
					coreColor = Color3.fromRGB(255, 228, 125),
					duration = 0.34,
					width = 0.85,
					curve = 2.6,
				})
				Vfx.burst({
					position = enemyPos + Vector3.new(0, 1.2, 0),
					color = Color3.fromRGB(255, 215, 115),
					fadeTo = Color3.fromRGB(255, 55, 35),
					count = 8,
					speed = NumberRange.new(8, 18),
					lifetime = NumberRange.new(0.22, 0.4),
					size = 0.48,
					drag = 4,
				})
			end
		end
	end

	Vfx.burst({
		position = origin + Vector3.new(0, 1.4, 0),
		color = Color3.fromRGB(255, 225, 125),
		fadeTo = Color3.fromRGB(255, 52, 32),
		count = 28,
		speed = NumberRange.new(14, 30),
		lifetime = NumberRange.new(0.32, 0.58),
		size = 0.62,
		spread = 75,
		gravity = 16,
		drag = 3,
	})
	Vfx.flash({
		position = origin,
		color = Color3.fromRGB(255, 105, 42),
		range = radius * 1.9,
		brightness = 4.8,
		duration = 0.4,
	})
end

-- Coraza (`bulwark`): 4 heavy rotating golden-steel armor plates + floor circle + forge burst.
function AbilityVfx.bulwark(target: any, seconds: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	stopOrbitRig(activeBulwarkRigs, root)

	local ground = Vector3.new(root.Position.X, 0.28, root.Position.Z)
	Vfx.ring({
		position = ground,
		from = 1.2,
		to = 8.5,
		color = Color3.fromRGB(255, 195, 65),
		duration = 0.36,
		width = 0.72,
	})
	Vfx.pillar({
		position = ground,
		radius = 2.2,
		height = 12,
		color = Color3.fromRGB(255, 180, 55),
		coreColor = Color3.fromRGB(255, 248, 210),
		duration = 0.3,
		rings = 1,
	})
	Vfx.burst({
		position = root.Position - Vector3.new(0, 1.2, 0),
		color = Color3.fromRGB(255, 245, 185),
		fadeTo = Color3.fromRGB(255, 145, 35),
		count = 22,
		speed = NumberRange.new(8, 16),
		lifetime = NumberRange.new(0.38, 0.68),
		size = 0.55,
		spread = 45,
		gravity = -8,
		drag = 2,
	})
	Vfx.flash({
		position = root.Position,
		color = Color3.fromRGB(255, 195, 65),
		range = 16,
		brightness = 4.0,
		duration = 0.35,
	})

	local model = Instance.new("Model")
	model.Name = "BulwarkReactivePlates"
	model.Parent = workspace

	type PlatePair = { armor: Part, rim: Part }
	local plates: { PlatePair } = {}
	for i = 1, 4 do
		local armor = Vfx.makeVfxPart(
			model,
			`BulwarkPlate_{i}`,
			Color3.fromRGB(255, 188, 52),
			Enum.Material.ForceField,
			nil,
			0.14,
			false
		)
		armor.Size = Vector3.new(2.15, 2.75, 0.24)
		armor.CFrame = CFrame.new(root.Position)

		local rim = Vfx.smoothPart(
			Vector3.new(2.35, 0.22, 0.34),
			CFrame.new(root.Position),
			Color3.fromRGB(255, 245, 185),
			0.08
		)
		rim.Parent = model
		table.insert(plates, { armor = armor, rim = rim })
	end

	local floorRingLoop = Vfx.circle(Color3.fromRGB(255, 185, 55), true)
	local startedAt = os.clock()
	local entry: OrbitRig
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= seconds or not root:IsDescendantOf(workspace) or not model.Parent then
			conn:Disconnect()
			floorRingLoop:destroy()
			if activeBulwarkRigs[root] == entry then
				activeBulwarkRigs[root] = nil
			end
			if model.Parent then
				model:Destroy()
			end
			return
		end
		local pos = root.Position
		local fade = if elapsed > seconds - 0.35 then (elapsed - (seconds - 0.35)) / 0.35 else 0
		local orbitR = 3.6 + 0.14 * math.sin(elapsed * 6)
		floorRingLoop:set(Vector3.new(pos.X, 0.22, pos.Z), orbitR, 0.42, 0.32 + 0.68 * fade)
		for i, pair in ipairs(plates) do
			local angle = elapsed * 2.1 + (i - 1) * (math.pi * 0.5)
			local bob = math.sin(elapsed * 4.5 + i * 1.5) * 0.22
			local pPos = Vector3.new(pos.X + math.cos(angle) * orbitR, pos.Y + bob, pos.Z + math.sin(angle) * orbitR)
			local faceOut = CFrame.lookAt(pPos, Vector3.new(pos.X, pPos.Y, pos.Z)) * CFrame.Angles(0, math.pi, 0)
			pair.armor.CFrame = faceOut
			pair.armor.Transparency = math.clamp(0.16 + 0.84 * fade, 0, 1)
			pair.rim.CFrame = faceOut * CFrame.new(0, 1.15, 0.06)
			pair.rim.Transparency = math.clamp(0.08 + 0.92 * fade, 0, 1)
		end
	end)
	entry = { model = model, conn = conn, circle = floorRingLoop }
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

-- Barrera (`protectField`): silver-gold squad tether beams + 3 spinning runic blades per player.
function AbilityVfx.protectBuff(seconds: number, caster: any?)
	local casterRoot = if caster then rootOfPlayer(caster) else nil
	local orbitRadius = 5.8
	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		local root = if targetPlayer:GetAttribute(Attr.Player.Downed) ~= true then rootOfPlayer(targetPlayer) else nil
		if root and root:IsDescendantOf(workspace) then
			stopOrbitRig(activeProtectRigs, root)

			if casterRoot and casterRoot ~= root then
				Vfx.tether({
					from = casterRoot,
					to = root,
					color = Color3.fromRGB(142, 212, 252),
					coreColor = Color3.fromRGB(255, 244, 214),
					duration = 0.55,
					width = 0.9,
					curve = 3.5,
				})
			end
			Vfx.ring({
				position = Vector3.new(root.Position.X, 0.28, root.Position.Z),
				from = 1.4,
				to = orbitRadius + 2.5,
				color = Color3.fromRGB(218, 178, 88),
				duration = 0.38,
				width = 0.62,
			})
			Vfx.burst({
				position = root.Position,
				color = Color3.fromRGB(255, 244, 214),
				fadeTo = Color3.fromRGB(142, 212, 252),
				count = 16,
				speed = NumberRange.new(8, 16),
				lifetime = NumberRange.new(0.35, 0.6),
				size = 0.45,
				gravity = -4,
			})
			Vfx.flash({
				position = root.Position,
				color = Color3.fromRGB(142, 212, 252),
				range = 16,
				brightness = 3.4,
				duration = 0.32,
			})

			local model = Instance.new("Model")
			model.Name = "SquadOrbitalBlades"
			model.Parent = workspace

			type BladeOrbiter = { blade: Part, core: Part, trail: Trail }
			local orbiters: { BladeOrbiter } = {}
			for _ = 1, 3 do
				local blade = Vfx.smoothPart(
					Vector3.new(0.45, 0.24, 3.2),
					CFrame.new(root.Position),
					Color3.fromRGB(142, 212, 252),
					0.12
				)
				blade.Parent = model
				local core = Vfx.smoothPart(
					Vector3.new(0.22, 0.14, 2.4),
					CFrame.new(root.Position),
					Color3.fromRGB(255, 244, 214),
					0.04
				)
				core.Parent = model

				local a0 = Instance.new("Attachment")
				a0.Position = Vector3.new(0, 0, -1.2)
				a0.Parent = blade
				local a1 = Instance.new("Attachment")
				a1.Position = Vector3.new(0, 0, 1.2)
				a1.Parent = blade
				local trail = Instance.new("Trail")
				trail.Attachment0 = a0
				trail.Attachment1 = a1
				trail.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 214)),
					ColorSequenceKeypoint.new(0.45, Color3.fromRGB(142, 212, 252)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(218, 178, 88)),
				})
				trail.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.22),
					NumberSequenceKeypoint.new(1, 1),
				})
				trail.Lifetime = 0.24
				trail.LightEmission = 1
				trail.Parent = blade

				table.insert(orbiters, { blade = blade, core = core, trail = trail })
			end

			local startedAt = os.clock()
			local entry: OrbitRig
			local conn: RBXScriptConnection
			conn = RunService.RenderStepped:Connect(function()
				local elapsed = os.clock() - startedAt
				if elapsed >= seconds or not root:IsDescendantOf(workspace) or not model.Parent then
					conn:Disconnect()
					if activeProtectRigs[root] == entry then
						activeProtectRigs[root] = nil
					end
					if model.Parent then
						model:Destroy()
					end
					return
				end
				local pos = root.Position
				local fade = if elapsed > seconds - 0.35 then (elapsed - (seconds - 0.35)) / 0.35 else 0
				for i, orb in ipairs(orbiters) do
					local angle = elapsed * 5.2 + (i - 1) * (math.pi * 2 / 3)
					local yBob = math.sin(elapsed * 6.5 + i * 2) * 0.42
					local pt = Vector3.new(
						pos.X + math.cos(angle) * orbitRadius,
						pos.Y + yBob,
						pos.Z + math.sin(angle) * orbitRadius
					)
					local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
					local cf = CFrame.lookAt(pt, pt + tangent) * CFrame.Angles(0, 0, math.rad(18))
					orb.blade.CFrame = cf
					orb.core.CFrame = cf
					orb.blade.Transparency = math.clamp(0.12 + 0.88 * fade, 0, 1)
					orb.core.Transparency = math.clamp(0.04 + 0.96 * fade, 0, 1)
					if fade > 0.5 then
						orb.trail.Enabled = false
					end
				end
			end)
			entry = { model = model, conn = conn }
			activeProtectRigs[root] = entry
		end
	end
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
