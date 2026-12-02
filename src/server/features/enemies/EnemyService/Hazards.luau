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
-- The warning circle's flicker, and the active pool's breathing.
local TELEGRAPH_FLICKER_RATE = 20
local POOL_PULSE_RATE = 7.5
-- An active pool fades out over its last half second.
local POOL_FADE_SECONDS = 0.5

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
	if zone.partInner.Parent then
		zone.partInner:Destroy()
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
	})
	Remotes.EnemyAnim:FireAllClients("bossShockRing", spec.origin, spec.maxRadius, dur, spec.color)
	Remotes.CombatSfx:FireAllClients("enemyAreaDetonate", spec.origin)
end

function Hazards.stepShockRings(list: { TargetEntry }, t: number)
	local hurt = ctx.hurt
	for i = #shockRings, 1, -1 do
		local ring = shockRings[i]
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

local function floorDisc(name: string, color: Color3, transparency: number, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	Common.attachSphereMesh(part)
	return part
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
	shell.Color = Color3.fromRGB(165, 255, 65)
	shell.Size = Vector3.one * 1.5
	shell.Position = shellOrigin
	local shellTrail = Instance.new("ParticleEmitter")
	shellTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 255, 85)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(50, 150, 32)),
	})
	shellTrail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	shellTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	shellTrail.Lifetime = NumberRange.new(0.25, 0.45)
	shellTrail.Rate = 40
	shellTrail.Speed = NumberRange.new(1, 3)
	shellTrail.SpreadAngle = Vector2.new(35, 35)
	shellTrail.LightEmission = 0.7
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

	local rawLand = Vector3.new(targetPos.X, 0, targetPos.Z)
	local clamped = Arena.clamp(rawLand, Config.ROOM_SIZE, math.max(Common.WALL_MARGIN, radius * HAZARD_WALL_FACTOR))
	local landPos = Vector3.new(clamped.X, 0, clamped.Z)
	if not Tactics.isGrabSafeZone(landPos, radius, grabbedPositions, GRAB_SAFE_MARGIN) then
		return
	end

	local folder = ctx.folder
	local diam = radius * 2
	local outer = floorDisc(
		"AreaHazardOuter",
		Color3.fromRGB(255, 165, 45),
		0.56,
		Vector3.new(diam, 0.22, diam),
		CFrame.new(landPos.X, 0.14, landPos.Z)
	)
	outer:SetAttribute(Attr.Hazard.HazardZone, true)
	outer:SetAttribute(Attr.Hazard.HazardRadius, radius)
	outer:SetAttribute(Attr.Hazard.HazardActive, false)
	outer:SetAttribute(Attr.Hazard.HazardFade, 0)
	outer.Parent = folder

	local inner = floorDisc(
		"AreaHazardInner",
		Color3.fromRGB(165, 255, 70),
		0.48,
		Vector3.new(2.0, 0.26, 2.0),
		CFrame.new(landPos.X, 0.2, landPos.Z)
	)
	inner.Parent = folder

	local shellOrigin = enemy.body.Position + Vector3.new(0, 2.2, 0)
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
		shellOrigin = shellOrigin,
		partOuter = outer,
		partInner = inner,
		partShell = shell,
	})
	Remotes.CombatSfx:FireAllClients("enemyAreaLaunch", enemy.body.Position)
end

local function detonateZone(zone: HazardZone, list: { TargetEntry }, diam: number)
	zone.detonated = true
	if zone.partShell and zone.partShell.Parent then
		zone.partShell:Destroy()
		zone.partShell = nil
	end
	-- Soft organic toxic sludge ellipsoid + translucent ForceField inner slick; client
	-- EnemyAnimator layers smooth swirling currents, undulating rim, bubbles, and mist.
	zone.partOuter.Material = Enum.Material.SmoothPlastic
	zone.partOuter.Color = Color3.fromRGB(34, 96, 26)
	zone.partOuter.Transparency = 0.28
	zone.partOuter:SetAttribute(Attr.Hazard.HazardActive, true)
	zone.partInner.Material = Enum.Material.ForceField
	zone.partInner.Color = Color3.fromRGB(120, 240, 52)
	zone.partInner.Size = Vector3.new(diam * 0.88, 0.26, diam * 0.88)
	zone.partInner.Transparency = 0.56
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
		if t >= zone.expiresAt then
			destroyHazardZone(zone)
			table.remove(hazardZones, i)
		elseif not zone.detonated then
			local u = math.clamp((t - zone.launchedAt) / math.max(zone.telegraphDuration, 0.05), 0, 1)
			local diam = zone.radius * 2
			local fillDiam = math.max(diam * u, 1.8)
			zone.partInner.Size = Vector3.new(fillDiam, 0.26, fillDiam)
			zone.partInner.Transparency = 0.56 - 0.34 * u
			zone.partOuter.Transparency = 0.58 - 0.16 * math.abs(math.sin(t * TELEGRAPH_FLICKER_RATE))
			if zone.partShell and zone.partShell.Parent then
				local sx = zone.shellOrigin.X + (zone.position.X - zone.shellOrigin.X) * u
				local sz = zone.shellOrigin.Z + (zone.position.Z - zone.shellOrigin.Z) * u
				local sy = zone.shellOrigin.Y * (1 - u) + SHELL_LAND_HEIGHT * u + 4 * SHELL_ARC_HEIGHT * u * (1 - u)
				zone.partShell.Position = Vector3.new(sx, sy, sz)
			end
			if t >= zone.telegraphEndsAt then
				detonateZone(zone, list, diam)
			end
		else
			-- Active bubbling toxic pool: subtle organic breathing on the sludge base + DoT ticks.
			local remain = math.max(zone.expiresAt - t, 0)
			local fade = if remain < POOL_FADE_SECONDS then 1 - remain / POOL_FADE_SECONDS else 0
			local pulse = 0.84 + 0.08 * math.sin(t * POOL_PULSE_RATE)
			local diam = zone.radius * 2
			zone.partInner.Size = Vector3.new(diam * pulse, 0.26, diam * pulse)
			zone.partOuter.Transparency = 0.28 + 0.72 * fade
			zone.partInner.Transparency = 0.56 + 0.44 * fade
			zone.partOuter:SetAttribute(Attr.Hazard.HazardFade, fade)
			if t >= zone.nextTickAt then
				zone.nextTickAt = t + zone.tickEvery
				for _, target in ipairs(list) do
					if Hitbox.inGroundZone(zone.position, target.root.Position, zone.radius, zone.height) then
						ctx.hurt(
							target.player,
							zone.tickDamage,
							{ canBlock = true, canParry = false, origin = zone.position }
						)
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
				Remotes.CombatSfx:FireAllClients("enemyContactZap", candidate.root.Position)
			end
		end
	end
end

return Hazards
