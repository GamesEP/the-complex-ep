--!strict
--[[
	Area damage that outlives the attack that made it, or covers more than one player: boss shock
	rings, the Artillero's (and Gon's) mortar zones, the Voltaico's contact aura, and the heavy
	stun hits slams and smashes share. Every hit goes through CombatService's `hurt`, so Dash
	i-frames and Block apply. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Tactics = require(Shared.features.enemies.Tactics)
local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type HazardZone = Types.HazardZone
type ShockRing = Types.ShockRing
type TargetEntry = Types.TargetEntry

local Hazards = {}

local BLOCKED_STUN_FACTOR = Config.ENEMY_BLOCKED_STUN_FACTOR
local SHOCK_RING_START_RADIUS = Config.BOSS_SHOCK_RING_START_RADIUS
local SHOCK_RING_BAND = Config.BOSS_SHOCK_RING_BAND
local GRAB_SAFE_MARGIN = Config.AREA_HAZARD_GRAB_SAFE_MARGIN
local HAZARD_WALL_FACTOR = Config.AREA_HAZARD_WALL_FACTOR

-- A shock ring never expands faster than this, however short its attack's duration.
local MIN_SHOCK_RING_DURATION = 0.2
-- The shock ring's floor disc: how thick it is, and how it fades from start to end of its growth.
local SHOCK_RING_THICKNESS = 0.28
local SHOCK_RING_TRANSPARENCY = 0.62
local SHOCK_RING_FADE = 0.36
-- The mortar shell's lob: peak height of the arc, and the height it lands at.
local SHELL_ARC_HEIGHT = 22
local SHELL_LAND_HEIGHT = 0.5
-- An active pool fades out over its last 0.6 s.
local POOL_FADE_SECONDS = 0.6

local ctx: Types.Context = nil :: any
local hazardZones: { HazardZone } = nil :: any
local shockRings: { ShockRing } = nil :: any

function Hazards.init(context: Types.Context)
	ctx = context
	hazardZones = context.hazardZones
	shockRings = context.shockRings
end

local function destroyHazardZone(zone: HazardZone)
	if zone.partOuter.Parent then
		zone.partOuter:Destroy()
	end
	if zone.partShell and zone.partShell.Parent then
		zone.partShell:Destroy()
	end
end

-- Every hazard zone, then every shock ring, off the board: a boss's death or the room resetting.
function Hazards.clear()
	for _, zone in ipairs(hazardZones) do
		destroyHazardZone(zone)
	end
	table.clear(hazardZones)
	for _, ring in ipairs(shockRings) do
		if ring.part.Parent then
			ring.part:Destroy()
		end
	end
	table.clear(shockRings)
end

local function applyHeavyStunHit(
	player: Player,
	damage: number,
	stunDuration: number,
	blockedStunDuration: number,
	origin: Vector3?
)
	local landed, outcome = ctx.hurt(player, damage, {
		canBlock = true,
		canParry = false,
		heavy = true,
		origin = origin,
	})
	local stunPlayer = ctx.stunPlayer
	if landed and stunPlayer then
		stunPlayer(player, if outcome == "block" then blockedStunDuration else stunDuration)
	end
end

function Hazards.applyHeavyEllipsoidHit(
	list: { TargetEntry },
	center: Vector3,
	radius: number,
	height: number,
	damage: number,
	stunDuration: number,
	origin: Vector3?,
	blockedStunDuration: number?
)
	local blockedStun = blockedStunDuration or stunDuration * BLOCKED_STUN_FACTOR
	for _, candidate in ipairs(list) do
		if Hitbox.inEllipsoid(center, candidate.root.Position, radius, height) then
			applyHeavyStunHit(candidate.player, damage, stunDuration, blockedStun, origin)
		end
	end
end

function Hazards.applyHeavyArcHit(
	list: { TargetEntry },
	center: Vector3,
	dir: Vector3,
	range: number,
	arc: number,
	damage: number,
	stunDuration: number,
	origin: Vector3?
)
	local blockedStun = stunDuration * BLOCKED_STUN_FACTOR
	local inArc = ctx.inArc
	for _, candidate in ipairs(list) do
		if inArc(center, dir, candidate.root.Position, range, arc) then
			applyHeavyStunHit(candidate.player, damage, stunDuration, blockedStun, origin)
		end
	end
end

function Hazards.spawnShockRing(spec: Types.ShockRingSpec)
	local dur = math.max(spec.duration, MIN_SHOCK_RING_DURATION)
	local part = Instance.new("Part")
	part.Name = "BossShockRing"
	part.Shape = Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = spec.color
	part.Transparency = SHOCK_RING_TRANSPARENCY
	part.Size = Vector3.new(4, 0.32, 4)
	part.CFrame = CFrame.new(spec.origin.X, 0.28, spec.origin.Z)
	Common.attachSphereMesh(part)
	part.Parent = ctx.folder
	table.insert(shockRings, {
		origin = Vector3.new(spec.origin.X, 0, spec.origin.Z),
		startedAt = spec.t,
		duration = dur,
		maxRadius = spec.maxRadius,
		height = spec.height,
		damage = spec.damage,
		hit = {},
		part = part,
		attackerKind = spec.attackerKind,
	})
	Remotes.EnemyAnim:FireAllClients("bossShockRing", spec.origin, spec.maxRadius, dur, spec.color)
	Remotes.CombatSfx:FireAllClients("bossGonShockRing", spec.origin)
end

function Hazards.stepShockRings(list: { TargetEntry }, t: number)
	local hurt = ctx.hurt
	for i = #shockRings, 1, -1 do
		local ring = shockRings[i]
		ctx.attackerKind = ring.attackerKind
		local u = (t - ring.startedAt) / ring.duration
		if u >= 1 or not ring.part.Parent then
			if ring.part.Parent then
				ring.part:Destroy()
			end
			table.remove(shockRings, i)
		else
			local curRadius = SHOCK_RING_START_RADIUS + (ring.maxRadius - SHOCK_RING_START_RADIUS) * u
			local diam = curRadius * 2
			ring.part.Size = Vector3.new(diam, SHOCK_RING_THICKNESS, diam)
			ring.part.Transparency = SHOCK_RING_TRANSPARENCY + SHOCK_RING_FADE * (u * u)
			local innerR = math.max(curRadius - SHOCK_RING_BAND, 0)
			local outerR = curRadius + SHOCK_RING_BAND
			for _, candidate in ipairs(list) do
				if not ring.hit[candidate.player] then
					local pos = candidate.root.Position
					local dy = pos.Y - ring.origin.Y
					if dy <= ring.height then
						local dx = pos.X - ring.origin.X
						local dz = pos.Z - ring.origin.Z
						local dist = math.sqrt(dx * dx + dz * dz)
						if dist >= innerR and dist <= outerR then
							ring.hit[candidate.player] = true
							hurt(
								candidate.player,
								ring.damage,
								{ canBlock = true, canParry = false, heavy = true, origin = ring.origin }
							)
						end
					end
				end
			end
		end
	end
end

local function mortarShell(shellOrigin: Vector3): Part
	local shell = Instance.new("Part")
	shell.Name = "AreaMortarShell"
	shell.Shape = Enum.PartType.Ball
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.Neon
	shell.Color = Color3.fromRGB(175, 255, 70)
	shell.Size = Vector3.new(1.55, 1.55, 2.15)
	shell.Position = shellOrigin
	local shellLight = Instance.new("PointLight")
	shellLight.Color = Color3.fromRGB(145, 255, 65)
	shellLight.Range = 16
	shellLight.Brightness = 2.2
	shellLight.Shadows = false
	shellLight.Parent = shell
	local shellTrail = Instance.new("ParticleEmitter")
	shellTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 255, 110)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(130, 245, 55)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(35, 110, 24)),
	})
	shellTrail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.35),
		NumberSequenceKeypoint.new(0.5, 0.85),
		NumberSequenceKeypoint.new(1, 0.12),
	})
	shellTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.18),
		NumberSequenceKeypoint.new(1, 1),
	})
	shellTrail.Lifetime = NumberRange.new(0.28, 0.52)
	shellTrail.Rate = 55
	shellTrail.Speed = NumberRange.new(2, 5)
	shellTrail.SpreadAngle = Vector2.new(32, 32)
	shellTrail.LightEmission = 0.8
	shellTrail.Parent = shell
	return shell
end

-- Launches an Artillero (`area`) or Boss Gon/OhMyGon arcing mortar round toward `targetPos`, creating a floor warning
-- circle that fills over `areaTelegraph` seconds before detonating into an active hazard pool.
-- Enforces `Tactics.isGrabSafeZone` so a player trapped by a Coloso is never melted unfairly.
function Hazards.launchAreaHazard(
	enemy: Enemy,
	targetPos: Vector3,
	grabbedPositions: { Vector3 },
	t: number,
	attack: EnemySpecs.ResolvedAttack?
)
	local atk = attack or Common.activePhaseSpec(enemy).attacksById.areaMortar
	local params: { [string]: any } = if atk then atk.params else {}
	local radius = (atk and atk.radius) or 11
	local height = (atk and atk.height) or 3.6
	local telegraphDur = params.telegraph or 1.05
	local activeDur = params.duration or 3.5
	local tickEvery = params.tickEvery or 0.5
	local impactDmg = (atk and atk.impactDamage) or 14
	local tickDmg = (atk and atk.tickDamage) or 10
	local armorShred = params.armorShred
	local armorShredDur = params.armorShredDuration or Config.ALCHEMIST_ARMOR_SHRED_DURATION
	local vialCount = math.max(params.vialCount or 1, 1)
	local vialSpread = params.vialSpread or 0

	local folder = ctx.folder
	local shellOrigin = enemy.body.Position + Vector3.new(0, 2.4, 0)
	local baseDir = Common.flatDirTo(enemy.body.Position, targetPos)
	local right = Vector3.new(-baseDir.Z, 0, baseDir.X)

	local launched = 0
	for v = 1, vialCount do
		local offset = Vector3.zero
		if vialCount > 1 and vialSpread > 0 then
			local frac = (v - 1) / (vialCount - 1) - 0.5
			offset = right * (frac * vialSpread * 1.6) + baseDir * (if v == 2 then 3.2 else -1.8)
		end
		local rawLand = Vector3.new(targetPos.X + offset.X, 0, targetPos.Z + offset.Z)
		local clamped =
			Arena.clamp(rawLand, Config.ROOM_SIZE, math.max(Common.WALL_MARGIN, radius * HAZARD_WALL_FACTOR))
		local landPos = Vector3.new(clamped.X, 0, clamped.Z)
		if not Tactics.isGrabSafeZone(landPos, radius, grabbedPositions, GRAB_SAFE_MARGIN) then
			continue
		end

		local outer = Instance.new("Part")
		outer.Name = "AreaHazardOuter"
		outer.Shape = Enum.PartType.Block
		outer.Anchored = true
		outer.CanCollide = false
		outer.CanQuery = false
		outer.CanTouch = false
		outer.CastShadow = false
		outer.Transparency = 1
		outer.Size = Vector3.new(2, 0.2, 2)
		outer.CFrame = CFrame.new(landPos.X, 0.1, landPos.Z)
		outer:SetAttribute(Attr.Hazard.HazardZone, true)
		outer:SetAttribute(Attr.Hazard.HazardPreset, "artilleroAcid")
		outer:SetAttribute(Attr.Hazard.HazardRadius, radius)
		outer:SetAttribute(Attr.Hazard.HazardActive, false)
		outer:SetAttribute(Attr.Hazard.HazardFade, 0)
		outer:SetAttribute(Attr.Hazard.HazardLaunchedAt, t)
		outer:SetAttribute(Attr.Hazard.HazardTelegraph, telegraphDur)
		outer.Parent = folder

		local shell = mortarShell(shellOrigin)
		shell.Parent = folder

		table.insert(hazardZones, {
			position = landPos,
			radius = radius,
			height = height,
			launchedAt = t,
			telegraphDuration = telegraphDur,
			telegraphEndsAt = t + telegraphDur,
			expiresAt = t + telegraphDur + activeDur,
			detonated = false,
			impactDamage = impactDmg,
			tickDamage = tickDmg,
			tickEvery = tickEvery,
			nextTickAt = t + telegraphDur + tickEvery,
			armorShred = armorShred,
			armorShredDuration = armorShredDur,
			attackerKind = enemy.kind,
			shellOrigin = shellOrigin,
			partOuter = outer,
			partShell = shell,
		})
		Remotes.EnemyAnim:FireAllClients("areaLaunch", shellOrigin, landPos, radius)
		launched += 1
	end
	if launched > 0 then
		Remotes.CombatSfx:FireAllClients("enemyAreaLaunch", enemy.body.Position)
		return true
	end
	return false
end

-- Spawns an immediately active corrosive acid pool (used by Plague Alchemist back-flask chain blast).
function Hazards.spawnCorrosivePool(
	position: Vector3,
	radius: number,
	duration: number,
	tickDamage: number,
	damagesEnemies: boolean,
	t: number
)
	local clamped = Arena.clamp(Vector3.new(position.X, 0, position.Z), Config.ROOM_SIZE, Common.WALL_MARGIN)
	local landPos = Vector3.new(clamped.X, 0, clamped.Z)
	local outer = Instance.new("Part")
	outer.Name = "AreaHazardOuter"
	outer.Shape = Enum.PartType.Block
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false
	outer.CastShadow = false
	outer.Transparency = 1
	outer.Size = Vector3.new(2, 0.2, 2)
	outer.CFrame = CFrame.new(landPos.X, 0.1, landPos.Z)
	outer:SetAttribute(Attr.Hazard.HazardZone, true)
	outer:SetAttribute(Attr.Hazard.HazardPreset, "artilleroAcid")
	outer:SetAttribute(Attr.Hazard.HazardRadius, radius)
	outer:SetAttribute(Attr.Hazard.HazardActive, true)
	outer:SetAttribute(Attr.Hazard.HazardFade, 0)
	outer:SetAttribute(Attr.Hazard.HazardLaunchedAt, t)
	outer:SetAttribute(Attr.Hazard.HazardTelegraph, 0.05)
	outer.Parent = ctx.folder

	table.insert(hazardZones, {
		position = landPos,
		radius = radius,
		height = 3.8,
		launchedAt = t,
		telegraphDuration = 0.05,
		telegraphEndsAt = t,
		expiresAt = t + duration,
		detonated = true,
		impactDamage = 0,
		tickDamage = tickDamage,
		tickEvery = 0.55,
		nextTickAt = t + 0.55,
		armorShred = Config.ALCHEMIST_CORROSIVE_ARMOR_SHRED,
		armorShredDuration = Config.ALCHEMIST_ARMOR_SHRED_DURATION,
		damagesEnemies = damagesEnemies,
		attackerKind = "area",
		shellOrigin = landPos,
		partOuter = outer,
		partShell = nil,
	})
end

local function detonateZone(zone: HazardZone, list: { TargetEntry })
	zone.detonated = true
	if zone.partShell and zone.partShell.Parent then
		zone.partShell:Destroy()
		zone.partShell = nil
	end
	zone.partOuter:SetAttribute(Attr.Hazard.HazardActive, true)
	Remotes.EnemyAnim:FireAllClients("toxicSplash", zone.position, zone.radius)
	Remotes.CombatSfx:FireAllClients("enemyAreaDetonate", zone.position)
	for _, target in ipairs(list) do
		if Hitbox.inGroundZone(zone.position, target.root.Position, zone.radius, zone.height) then
			ctx.hurt(
				target.player,
				zone.impactDamage,
				{ canBlock = true, canParry = false, heavy = true, origin = zone.position }
			)
		end
	end
end

function Hazards.stepHazardZones(list: { TargetEntry }, t: number)
	for i = #hazardZones, 1, -1 do
		local zone = hazardZones[i]
		if not zone then
			-- A pool that kills a boss clears them all.
			break
		end
		ctx.attackerKind = zone.attackerKind
		if t >= zone.expiresAt then
			destroyHazardZone(zone)
			table.remove(hazardZones, i)
		elseif not zone.detonated then
			local u = math.clamp((t - zone.launchedAt) / math.max(zone.telegraphDuration, 0.05), 0, 1)
			if zone.partShell and zone.partShell.Parent then
				local sx = zone.shellOrigin.X + (zone.position.X - zone.shellOrigin.X) * u
				local sz = zone.shellOrigin.Z + (zone.position.Z - zone.shellOrigin.Z) * u
				local sy = zone.shellOrigin.Y * (1 - u) + SHELL_LAND_HEIGHT * u + 4 * SHELL_ARC_HEIGHT * u * (1 - u)
				local nextU = math.min(u + 0.04, 1)
				local nx = zone.shellOrigin.X + (zone.position.X - zone.shellOrigin.X) * nextU
				local nz = zone.shellOrigin.Z + (zone.position.Z - zone.shellOrigin.Z) * nextU
				local ny = zone.shellOrigin.Y * (1 - nextU)
					+ SHELL_LAND_HEIGHT * nextU
					+ 4 * SHELL_ARC_HEIGHT * nextU * (1 - nextU)
				local curPos = Vector3.new(sx, sy, sz)
				local nextPos = Vector3.new(nx, ny, nz)
				if (nextPos - curPos).Magnitude > 1e-3 then
					zone.partShell.CFrame = CFrame.lookAt(curPos, nextPos) * CFrame.Angles(0, 0, t * 14)
				else
					zone.partShell.Position = curPos
				end
			end
			if t >= zone.telegraphEndsAt then
				detonateZone(zone, list)
			end
		else
			-- Active bubbling toxic pool: publish smooth dissipate fade + DoT ticks.
			local remain = math.max(zone.expiresAt - t, 0)
			local fade = if remain < POOL_FADE_SECONDS then 1 - remain / POOL_FADE_SECONDS else 0
			zone.partOuter:SetAttribute(Attr.Hazard.HazardFade, fade)
			if t >= zone.nextTickAt then
				zone.nextTickAt = t + zone.tickEvery
				for _, target in ipairs(list) do
					if Hitbox.inGroundZone(zone.position, target.root.Position, zone.radius, zone.height) then
						local landed = ctx.hurt(
							target.player,
							zone.tickDamage,
							{ canBlock = true, canParry = false, origin = zone.position }
						)
						if landed and zone.armorShred and zone.armorShred > 0 and ctx.applyArmorShred then
							ctx.applyArmorShred(
								target.player,
								zone.armorShred,
								zone.armorShredDuration or Config.ALCHEMIST_ARMOR_SHRED_DURATION
							)
						end
					end
				end
				if zone.damagesEnemies then
					local candidates =
						ctx.grid:queryRadius(zone.position.X, zone.position.Z, zone.radius + ctx.maxEnemyRadius)
					for _, other in ipairs(candidates) do
						if
							not other.dead
							and Hitbox.inGroundZone(
								zone.position,
								other.body.Position,
								zone.radius + other.radius,
								zone.height + 2
							)
						then
							ctx.api.damage(other, zone.tickDamage, { tier = "light", sourcePos = zone.position })
						end
					end
				end
			end
		end
	end
end

-- Checks Voltaico (`contact`) body/surge shock damage against every free player with per-player
-- debounce. Routed through `CombatService.hurt` so Dash i-frames & Block apply cleanly.
function Hazards.applyContactDamage(enemy: Enemy, pos: Vector3, list: { TargetEntry }, t: number)
	local isActive = enemy.state.phase == "contactActive"
	if not isActive and enemy.state.phase ~= "chase" then
		return
	end
	local surgeAtk = Common.activePhaseSpec(enemy).attacksById.contactSurge
	local radius = if isActive
		then ((surgeAtk and surgeAtk.radius) or 5.5)
		else (enemy.spec.passiveContactRadius or 2.9)
	local height = (surgeAtk and surgeAtk.height) or 4.6
	local dmg = if isActive then ((surgeAtk and surgeAtk.tickDamage) or 10) else (enemy.spec.passiveContactDamage or 5)
	local tickEvery = if isActive
		then ((surgeAtk and surgeAtk.params.tickEvery) or 0.6)
		else (enemy.spec.passiveContactTickEvery or 0.75)

	for _, candidate in ipairs(list) do
		local nextAt = enemy.contactHitAt[candidate.player] or 0
		if t >= nextAt and Hitbox.inEllipsoid(pos, candidate.root.Position, radius, height) then
			local landed = ctx.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
			if landed then
				enemy.contactHitAt[candidate.player] = t + tickEvery
				Remotes.EnemyAnim:FireAllClients("contactZap", pos, candidate.root.Position)
				Remotes.CombatSfx:FireAllClients("enemyContactZap", candidate.root.Position)
			end
		end
	end
end

return Hazards
