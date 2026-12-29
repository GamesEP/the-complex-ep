--!strict
--[[
	The bosses' moves (Oh, My, Gon and OhMyGon): what each one primes when its windup starts, and
	the action handlers `Actions` merges into its table. The per-frame part of a move that lasts
	(the dash, the sweep, the gravity well, the leap's arc) is stepped by `Motion`. See
	docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Boss = require(script.Parent.Boss)
local Common = require(script.Parent.Common)
local Hazards = require(script.Parent.Hazards)
local Types = require(script.Parent.Types)

type StepContext = Types.StepContext

local BossActions = {}

local NOVA_WAVE_DELAY = Config.BOSS_NOVA_WAVE_DELAY
local NOVA_ORB_LIFE = Config.BOSS_NOVA_ORB_LIFE
local BLADES_LIFE = Config.BOSS_BLADES_LIFE
local RINGS_WAVE_DELAY = Config.BOSS_RINGS_WAVE_DELAY
local RAIN_RING_MIN = Config.BOSS_RAIN_RING_MIN
local RAIN_RING_SPREAD = Config.BOSS_RAIN_RING_SPREAD
local GRAVITY_WALL_MARGIN = Config.BOSS_GRAVITY_WALL_MARGIN
local GRAVITY_BLAST_HEIGHT = Config.BOSS_GRAVITY_BLAST_HEIGHT
local GRAVITY_BLAST_STUN = Config.BOSS_GRAVITY_BLAST_STUN
local GRAVITY_BLAST_BLOCKED_STUN = Config.BOSS_GRAVITY_BLAST_BLOCKED_STUN

-- Nova orbs appear this far outside the boss's body.
local NOVA_SPAWN_OFFSET = 1.5
-- Random extra angle (radians) on each of the rain's ring zones, so the ring never repeats.
local RAIN_ANGLE_JITTER = 0.5
-- The gravity well's closing burst: vertical radius of the oval, lifted a stud off the floor.
local GRAVITY_BURST_HEIGHT = 6
local GRAVITY_BURST_COLOR = Color3.fromRGB(85, 255, 145)
local RINGS_COLOR_OHMYGON = Color3.fromRGB(255, 85, 72)
local RINGS_COLOR_GON = Color3.fromRGB(85, 255, 145)

local flatDirTo = Common.flatDirTo

-- The shared board, named so it does not shadow the `ctx: StepContext` every handler takes.
local board: Types.Context = nil :: any
local projectiles: { Types.Projectile } = nil :: any

function BossActions.init(context: Types.Context)
	board = context
	projectiles = context.projectiles
end

-- A boss's windups lock in their aim and publish the floor telegraph the client draws; leaving a
-- windup without its move clears that telegraph. Runs from `Actions.onPhaseChanged`.
function BossActions.primePhase(ctx: StepContext)
	local enemy = ctx.enemy
	local before = ctx.before
	local phase = ctx.state.phase
	local target = ctx.target
	local position = ctx.position
	local phaseSpec = ctx.phaseSpec

	if phase == "bossConeWindup" then
		local dir = flatDirTo(position, target.root.Position)
		local coneAtk = phaseSpec.attacksById.bossCone
		enemy.bossConeDir = dir
		enemy.model:SetAttribute(Attr.Enemy.BossConeDir, dir)
		enemy.model:SetAttribute(Attr.Enemy.BossConeRange, (coneAtk and coneAtk.radius) or 24)
		enemy.model:SetAttribute(Attr.Enemy.BossConeArc, (coneAtk and coneAtk.arc) or 115)
	elseif before == "bossConeWindup" then
		enemy.model:SetAttribute(Attr.Enemy.BossConeDir, nil)
	end

	if phase == "bossLeapWindup" then
		local rawLand = Vector3.new(target.root.Position.X, enemy.spec.size.Y / 2, target.root.Position.Z)
		local clampedLand = Arena.clamp(rawLand, Config.ROOM_SIZE, Common.WALL_MARGIN + enemy.radius)
		local safeLand = Arena.avoidObstacles(clampedLand, enemy.radius, Common.activeObstacles())
		local leapAtk = phaseSpec.attacksById.bossLeap
		enemy.bossLeapTarget = safeLand
		enemy.model:SetAttribute(Attr.Enemy.BossLeapTarget, Vector3.new(safeLand.X, 0.15, safeLand.Z))
		enemy.model:SetAttribute(Attr.Enemy.BossLeapRadius, (leapAtk and leapAtk.radius) or 18)
	elseif phase ~= "bossLeap" and (before == "bossLeapWindup" or before == "bossLeap") then
		enemy.model:SetAttribute(Attr.Enemy.BossLeapTarget, nil)
	end

	if phase == "myDashWindup" then
		local dir = flatDirTo(position, target.root.Position)
		enemy.myDashDir = dir
		enemy.model:SetAttribute(Attr.Enemy.MyDashDir, dir)
	elseif before == "myDashWindup" and phase ~= "myDash" then
		enemy.model:SetAttribute(Attr.Enemy.MyDashDir, nil)
	end

	if phase == "mySweepWindup" then
		local dir = flatDirTo(position, target.root.Position)
		local sweepAtk = phaseSpec.attacksById.mySweep
		enemy.mySweepBaseDir = dir
		enemy.mySweepSign = if math.random() < 0.5 then 1 else -1
		enemy.model:SetAttribute(Attr.Enemy.SweepDir, dir)
		enemy.model:SetAttribute(Attr.Enemy.SweepRange, (sweepAtk and sweepAtk.radius) or 42)
		enemy.model:SetAttribute(Attr.Enemy.SweepActive, false)
	elseif before == "mySweep" or (before == "mySweepWindup" and phase ~= "mySweep") then
		enemy.model:SetAttribute(Attr.Enemy.SweepDir, nil)
		enemy.model:SetAttribute(Attr.Enemy.SweepActive, false)
	end

	if phase == "gonGravityWindup" then
		local rawG = Vector3.new(target.root.Position.X, 0, target.root.Position.Z)
		local clampedG = Arena.clamp(rawG, Config.ROOM_SIZE, GRAVITY_WALL_MARGIN)
		enemy.gonGravityPos = Vector3.new(clampedG.X, 0, clampedG.Z)
	end
end

local function boardPaused(): boolean
	local isPaused = board.isPaused
	return isPaused ~= nil and isPaused()
end

-- One 360-degree ring of Nova orbs from wherever the boss now stands.
local function emitNovaRing(
	enemy: Types.Enemy,
	angleOffset: number,
	orbCount: number,
	orbSpeed: number,
	orbDamage: number
)
	if enemy.dead then
		return
	end
	local ringOrigin = enemy.body.Position
	Remotes.EnemyAnim:FireAllClients("bossNova", ringOrigin)
	Remotes.CombatSfx:FireAllClients("bossOhNovaFire", ringOrigin)
	for k = 0, orbCount - 1 do
		local angle = angleOffset + (k / orbCount) * math.pi * 2
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local part = Instance.new("Part")
		part.Name = "BossNovaOrb"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * 2.15
		part.Color = Color3.fromRGB(255, 115, 45)
		part.Material = Enum.Material.Neon
		local orbPos = Vector3.new(
			ringOrigin.X + dir.X * (enemy.radius + NOVA_SPAWN_OFFSET),
			Config.PROJECTILE_HEIGHT,
			ringOrigin.Z + dir.Z * (enemy.radius + NOVA_SPAWN_OFFSET)
		)
		part.Position = orbPos
		part.Parent = board.folder
		local shot: Types.Projectile = {
			part = part,
			position = orbPos,
			velocity = dir * orbSpeed,
			expiresAt = Common.now() + NOVA_ORB_LIFE,
			damage = orbDamage,
			reflected = false,
			isTracer = false,
			canParry = true,
			shooter = enemy,
		}
		table.insert(projectiles, shot)
	end
end

local function gravityWellParts(gPos: Vector3, pullR: number, coreR: number): (Part, Part)
	local ring = Instance.new("Part")
	ring.Name = "GonGravityWell"
	ring.Shape = Enum.PartType.Block
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.ForceField
	ring.Color = Color3.fromRGB(68, 255, 145)
	ring.Transparency = 0.55
	ring.Size = Vector3.new(pullR * 2, 0.32, pullR * 2)
	ring.CFrame = CFrame.new(gPos.X, 0.18, gPos.Z)
	Common.attachSphereMesh(ring)

	local core = Instance.new("Part")
	core.Name = "GonGravityCore"
	core.Shape = Enum.PartType.Block
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CastShadow = false
	core.Material = Enum.Material.ForceField
	core.Color = Color3.fromRGB(230, 255, 95)
	core.Transparency = 0.34
	core.Size = Vector3.new(coreR * 2, 0.38, coreR * 2)
	core.CFrame = CFrame.new(gPos.X, 0.24, gPos.Z)
	Common.attachSphereMesh(core)
	local vortex = Instance.new("ParticleEmitter")
	vortex.Color = ColorSequence.new(Color3.fromRGB(220, 255, 115), Color3.fromRGB(68, 255, 145))
	vortex.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0.1) })
	vortex.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	vortex.Lifetime = NumberRange.new(0.45, 0.85)
	vortex.Speed = NumberRange.new(3, 7)
	vortex.Rate = 28
	vortex.SpreadAngle = Vector2.new(35, 35)
	vortex.LightEmission = 0.85
	vortex.Parent = core
	return ring, core
end

BossActions.HANDLERS = {
	bossConeSmash = function(ctx: StepContext): boolean?
		-- Boss Oh: massive frontal cone smash with Titanic Maul.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossCone
		local dir = enemy.bossConeDir or flatDirTo(position, ctx.target.root.Position)
		local coneRange = (atk and atk.radius) or 24
		local coneArc = (atk and atk.arc) or 115
		local coneDamage = (atk and atk.damage) or 26
		local coneStun = (atk and atk.stunDuration) or 0.9
		enemy.bossConeDir = nil
		Remotes.CombatSfx:FireAllClients("bossOhConeSmash", position)
		Remotes.EnemyAnim:FireAllClients("bossConeSmash", enemy.model, position, dir, coneRange)
		Hazards.applyHeavyArcHit(ctx.list, position, dir, coneRange, coneArc, coneDamage, coneStun, position)
		return nil
	end,

	bossLeapLaunch = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		enemy.bossLeapOrigin = ctx.position
		enemy.bossLeapStartedAt = ctx.t
		enemy.bossLeapDuration = (atk and atk.activeDuration) or 0.72
		if not enemy.bossLeapTarget then
			local rawLand = Vector3.new(ctx.target.root.Position.X, enemy.spec.size.Y / 2, ctx.target.root.Position.Z)
			enemy.bossLeapTarget = Arena.avoidObstacles(
				Arena.clamp(rawLand, Config.ROOM_SIZE, Common.WALL_MARGIN + enemy.radius),
				enemy.radius,
				Common.activeObstacles()
			)
		end
		Remotes.CombatSfx:FireAllClients("bossOhLeapLaunch", ctx.position)
		return nil
	end,

	bossLeapLand = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		local baseY = enemy.spec.size.Y / 2
		local land = enemy.bossLeapTarget or Vector3.new(ctx.position.X, baseY, ctx.position.Z)
		local landPos = Vector3.new(land.X, baseY, land.Z)
		Common.placeAndTrack(enemy, landPos, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
		ctx.position = landPos
		enemy.bossLeapOrigin = nil
		enemy.bossLeapTarget = nil
		enemy.model:SetAttribute(Attr.Enemy.BossLeapTarget, nil)

		local leapRadius = (atk and atk.radius) or 18
		local leapHeight = (atk and atk.height) or 5.0
		local leapDamage = (atk and atk.damage) or 32
		local leapStun = (atk and atk.stunDuration) or 1.2
		Remotes.CombatSfx:FireAllClients("bossOhLeapLand", landPos)
		Remotes.EnemyAnim:FireAllClients("slamImpact", enemy.model, landPos, leapRadius)
		Hazards.applyHeavyEllipsoidHit(ctx.list, landPos, leapRadius, leapHeight, leapDamage, leapStun, landPos)
		return nil
	end,

	bossNovaFire = function(ctx: StepContext): boolean?
		-- Boss Oh / OhMyGon: fires staggered 360-deg rings of plasma orbs (jumpable, cover-blockable, and parriable!).
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossNova
		local params: { [string]: any } = if atk then atk.params else {}
		local wavesCount = params.waves or 2
		local orbCount = params.orbCount or 10
		local orbSpeed = (atk and atk.projectileSpeed) or 34
		local orbDamage = (atk and atk.damage) or 18
		emitNovaRing(enemy, 0, orbCount, orbSpeed, orbDamage)
		for w = 2, wavesCount do
			local offset = (math.pi / orbCount) * (w - 1)
			task.delay(NOVA_WAVE_DELAY * (w - 1), function()
				local tNow = Common.now()
				if
					not enemy.dead
					and enemy.body.Parent
					and not boardPaused()
					and enemy.state.phase ~= "bossPhaseShift"
					and tNow >= enemy.stunUntil
				then
					emitNovaRing(enemy, offset, orbCount, orbSpeed, orbDamage)
				end
			end)
		end
		return nil
	end,

	myDashLaunch = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local dir = flatDirTo(ctx.position, ctx.target.root.Position, enemy.myDashDir)
		enemy.myDashDir = dir
		enemy.myDashHit = {}
		enemy.model:SetAttribute(Attr.Enemy.MyDashDir, dir)
		Remotes.CombatSfx:FireAllClients("bossMyDash", ctx.position)
		return nil
	end,

	mySweepStart = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.mySweep
		enemy.mySweepStartedAt = ctx.t
		enemy.mySweepDuration = (atk and atk.activeDuration) or 1.15
		table.clear(enemy.mySweepHitAt)
		enemy.model:SetAttribute(Attr.Enemy.SweepActive, true)
		Remotes.CombatSfx:FireAllClients("bossMySweep", ctx.position)
		return nil
	end,

	myBladesFire = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.myBlades
		local params: { [string]: any } = if atk then atk.params else {}
		local baseDir = flatDirTo(position, ctx.target.root.Position)
		local count = params.count or 4
		local spread = params.spreadDeg or 54
		local speed = (atk and atk.projectileSpeed) or 56
		local dmg = (atk and atk.damage) or 16
		local spawnPos = Vector3.new(position.X, Config.PROJECTILE_HEIGHT + 0.3, position.Z)
		local folder = board.folder
		for b = 1, count do
			local frac = if count > 1 then ((b - 1) / (count - 1) - 0.5) else 0
			local rad = math.rad(frac * spread)
			local c, s = math.cos(rad), math.sin(rad)
			local dir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c).Unit
			local blade = Instance.new("Part")
			blade.Name = "BossMyBlade"
			blade.Anchored = true
			blade.CanCollide = false
			blade.CanQuery = false
			blade.CanTouch = false
			blade.Material = Enum.Material.Neon
			blade.Color = if b % 2 == 0 then Color3.fromRGB(70, 242, 255) else Color3.fromRGB(224, 78, 255)
			blade.Size = Vector3.new(2.4, 0.36, 3.8)
			blade.CFrame = CFrame.lookAt(spawnPos, spawnPos + dir)
			Common.attachSphereMesh(blade)
			blade.Parent = folder
			local shot: Types.Projectile = {
				part = blade,
				position = spawnPos,
				velocity = dir * speed,
				expiresAt = ctx.t + BLADES_LIFE,
				damage = dmg,
				reflected = false,
				isTracer = true,
				canParry = true,
				shooter = enemy,
			}
			table.insert(projectiles, shot)
		end
		Remotes.EnemyAnim:FireAllClients("myBlades", position, baseDir)
		Remotes.CombatSfx:FireAllClients("bossMyBlades", position)
		return nil
	end,

	gonRainFire = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonRain
		local targetPos = ctx.target.root.Position
		local count = (atk and atk.params.count) or 4
		-- First zone targets player; remaining zones form a tactical ring cutting off escape lanes.
		Hazards.launchAreaHazard(enemy, targetPos, ctx.grabbedPositions, ctx.t, atk)
		for k = 2, count do
			local angle = ((k - 2) / math.max(count - 1, 1)) * math.pi * 2 + math.random() * RAIN_ANGLE_JITTER
			local dist = RAIN_RING_MIN + math.random() * RAIN_RING_SPREAD
			local spot = targetPos + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
			Hazards.launchAreaHazard(enemy, spot, ctx.grabbedPositions, ctx.t, atk)
		end
		return nil
	end,

	gonGravityStart = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
		local gPos = enemy.gonGravityPos or Vector3.new(ctx.target.root.Position.X, 0, ctx.target.root.Position.Z)
		enemy.gonGravityPos = gPos
		enemy.gonGravityNextPullAt = ctx.t
		local pullR = (atk and atk.params.pullRadius) or 24
		local coreR = (atk and (atk.params.coreRadius or atk.radius)) or 12
		local ring, core = gravityWellParts(gPos, pullR, coreR)
		ring.Parent = board.folder
		enemy.gonGravityRing = ring
		core.Parent = board.folder
		enemy.gonGravityCore = core
		Remotes.CombatSfx:FireAllClients("bossGonGravityStart", gPos)
		return nil
	end,

	gonGravityEnd = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
		local gPos = enemy.gonGravityPos
		Common.clearBossEffects(enemy)
		if gPos then
			local coreR = (atk and (atk.params.coreRadius or atk.radius)) or 12
			local dmg = (atk and atk.damage) or 28
			Common.burst(gPos + Vector3.new(0, 1, 0), coreR, GRAVITY_BURST_COLOR, GRAVITY_BURST_HEIGHT)
			Remotes.EnemyAnim:FireAllClients("gonGravityBurst", gPos, coreR)
			Remotes.CombatSfx:FireAllClients("bossGonGravityBlast", gPos)
			Hazards.applyHeavyEllipsoidHit(
				ctx.list,
				gPos,
				coreR,
				GRAVITY_BLAST_HEIGHT,
				dmg,
				GRAVITY_BLAST_STUN,
				gPos,
				GRAVITY_BLAST_BLOCKED_STUN
			)
		end
		return nil
	end,

	gonRingsFire = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonRings
		local params: { [string]: any } = if atk then atk.params else {}
		local count = params.count or 2
		local maxR = (atk and atk.radius) or 46
		local dur = params.duration or 1.25
		local h = (atk and atk.height) or 3.2
		local dmg = (atk and atk.damage) or 20
		local color = if enemy.kind == "bossOhMyGon" then RINGS_COLOR_OHMYGON else RINGS_COLOR_GON
		Hazards.spawnShockRing({
			origin = ctx.position,
			maxRadius = maxR,
			duration = dur,
			height = h,
			damage = dmg,
			color = color,
			t = ctx.t,
			attackerKind = enemy.kind,
		})
		for k = 2, count do
			task.delay(RINGS_WAVE_DELAY * (k - 1), function()
				local tNow = Common.now()
				if
					not enemy.dead
					and enemy.body.Parent
					and not boardPaused()
					and enemy.state.phase ~= "bossPhaseShift"
					and tNow >= enemy.stunUntil
				then
					Hazards.spawnShockRing({
						origin = enemy.body.Position,
						maxRadius = maxR,
						duration = dur,
						height = h,
						damage = dmg,
						color = color,
						t = tNow,
						attackerKind = enemy.kind,
					})
				end
			end)
		end
		return nil
	end,

	bossPhaseShiftDone = function(ctx: StepContext): boolean?
		Boss.syncBossHud(ctx.enemy)
		return nil
	end,
} :: { [string]: (StepContext) -> boolean? }

return BossActions
