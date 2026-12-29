--!strict
--[[
	What an enemy does when `Brain` says so: the phase-change side effects (telegraph, alert icon,
	windup SFX, HUD warnings) and the `ACTION_HANDLERS` table, keyed by `Brain.Intent.action`. The
	regular roster's actions are here; the bosses' are in `BossActions`, merged into the same table.
	A handler returning `true` ends the enemy's step (it grabbed, or blew itself up). See
	docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Abilities = require(Shared.features.combat.Abilities)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local GothicRig = require(Shared.features.enemies.GothicRig)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Synergies = require(Shared.features.enemies.Synergies)
local Tactics = require(Shared.features.enemies.Tactics)
local Axe = require(script.Parent.Axe)
local BossActions = require(script.Parent.BossActions)
local Common = require(script.Parent.Common)
local ExpandedActions = require(script.Parent.ExpandedActions)
local Grab = require(script.Parent.Grab)
local Hazards = require(script.Parent.Hazards)
local Projectiles = require(script.Parent.Projectiles)
local SynergyDirector = require(script.Parent.SynergyDirector)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type StepContext = Types.StepContext
type TargetEntry = Types.TargetEntry

local Actions = {}

local REACH_SCALE = Config.ENEMY_REACH_SCALE
local BEAM_ORIGIN_HEIGHT = Config.ENEMY_BEAM_ORIGIN_HEIGHT
-- The evade's escape headings when backed into a wall: straight away bent this far to either
-- side, or mostly sideways bent this far back. Side headings are tried only when the first one
-- would land within this share of the full leap.
local EVADE_SIDE_BEND = 0.28
local EVADE_LATERAL_BACK_BEND = 0.2
local EVADE_MIN_CLEARANCE = 0.55

local flatDirTo = Common.flatDirTo

-- The shared board, named so it does not shadow the `ctx: StepContext` every handler takes.
local board: Types.Context = nil :: any
local lastRangedShotAt: { [Player]: number } = nil :: any
local lastAreaLaunchAt: { [Player]: number } = nil :: any
local grid: typeof(board.grid) = nil :: any

function Actions.init(context: Types.Context)
	board = context
	lastRangedShotAt = context.lastRangedShotAt
	lastAreaLaunchAt = context.lastAreaLaunchAt
	grid = context.grid
end

local function explode(enemy: Enemy, list: { TargetEntry }, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local atk = attack or Common.activePhaseSpec(enemy).attacksById.explode
	local blastRadius = (atk and atk.radius) or 10
	local blastHeight = (atk and atk.height) or blastRadius
	local blastDamage = (atk and atk.damage) or 30

	-- Mark and remove before applying splash damage so the exploder never hits itself.
	enemy.dead = true
	grid:remove(enemy)
	enemy.model:Destroy()

	for _, target in ipairs(list) do
		if Hitbox.inEllipsoid(origin, target.root.Position, blastRadius, blastHeight) then
			board.hurt(target.player, blastDamage, { canBlock = true, canParry = false, heavy = true, origin = origin })
		end
	end

	local enemyDamage = (atk and atk.enemyDamage) or blastDamage
	if enemyDamage and enemyDamage > 0 then
		-- Query only the spatial grid cells overlapping the blast instead of scanning all enemies.
		local candidates = grid:queryRadius(origin.X, origin.Z, blastRadius + board.maxEnemyRadius)
		for _, other in ipairs(candidates) do
			if not other.dead then
				local halfHeight = other.spec.size.Y / 2
				if
					Hitbox.inEllipsoid(
						origin,
						other.body.Position,
						blastRadius + other.radius,
						blastHeight + halfHeight
					)
				then
					board.api.damage(other, enemyDamage, { tier = "heavy", sourcePos = origin })
				end
			end
		end
	end

	Remotes.EnemyAnim:FireAllClients("explosion", origin, blastRadius, enemy.spec.color)
	Remotes.CombatSfx:FireAllClients("enemyExploderBlast", origin)
end

--=============================================================================
-- Phase changes
--=============================================================================

-- Telegraph color, overhead alert icon, parry highlight, and windup/active SFX all come
-- straight from the active attack's resolved metadata (`Config/EnemyAttacks.luau`).
local function telegraphColorFor(enemy: Enemy, ctx: StepContext, activeAtk: EnemySpecs.ResolvedAttack?): Color3?
	local state = ctx.state
	local stage = state.stage
	if stage == "bossPhaseShift" then
		local shiftPhase = enemy.spec.phases[state.pendingBossPhase or (state.bossPhase + 1)]
		return if shiftPhase then shiftPhase.telegraphColor else Color3.fromRGB(255, 42, 62)
	elseif activeAtk then
		if stage == "windup" then
			return activeAtk.windupColor
		elseif stage == "active" then
			return activeAtk.activeColor
		elseif stage == "finisherWindup" then
			return activeAtk.finisherColor
		end
	end
	return nil
end

local function syncAlerts(enemy: Enemy, ctx: StepContext, activeAtk: EnemySpecs.ResolvedAttack?)
	local stage = ctx.state.stage
	local parryTelegraph = stage == "finisherWindup" and activeAtk ~= nil and activeAtk.parryTelegraphInFinisher == true
	local showAlert = activeAtk ~= nil
		and (
			(stage == "windup" and activeAtk.alertInWindup)
			or (stage == "active" and activeAtk.alertInActive)
			or (stage == "finisherWindup" and activeAtk.alertInFinisher)
		)
	enemy.model:SetAttribute(Attr.Enemy.ParryTelegraph, parryTelegraph)
	enemy.model:SetAttribute(Attr.Enemy.AlertIcon, showAlert)
	local slamAtk = ctx.phaseSpec.attacksById.slam
	enemy.model:SetAttribute(
		Attr.Enemy.SlamRadius,
		if ctx.state.phase == "slamWindup" then ((slamAtk and slamAtk.radius) or 15.5) else nil
	)
end

function Actions.onPhaseChanged(ctx: StepContext)
	local enemy = ctx.enemy
	local state = ctx.state
	local before = ctx.before
	local phase = state.phase
	local stage = state.stage
	local target = ctx.target
	local position = ctx.position
	local activeAtk = if state.activeAttackId then ctx.phaseSpec.attacksById[state.activeAttackId] else nil

	local telegraphColor = telegraphColorFor(enemy, ctx, activeAtk)
	Common.setTelegraph(enemy, telegraphColor ~= nil, telegraphColor)
	Common.syncPhase(enemy, ctx.t)

	if before == "phantomStep" and phase ~= "phantomStep" then
		enemy.phantomStepIndex = 0
		enemy.phantomOrigin = nil
		enemy.phantomTarget = nil
	elseif phase == "phantomStep" and before ~= "phantomStep" then
		SynergyDirector.onBackstabStart(enemy, "phantomStep", target, ctx.t)
	end

	syncAlerts(enemy, ctx, activeAtk)
	BossActions.primePhase(ctx)

	if before == "evade" or before == "gargoyleDive" then
		-- Ensure elevation snaps cleanly back to standard floor/hover height after aerial moves.
		local baseY = Common.enemyBaseY(enemy)
		if math.abs(position.Y - baseY) > 0.01 then
			position = Vector3.new(position.X, baseY, position.Z)
			ctx.position = position
		end
	end

	if activeAtk then
		local sfx: string? = if stage == "windup"
			then activeAtk.windupSfx
			elseif stage == "active" then activeAtk.activeSfx
			elseif stage == "finisherWindup" then activeAtk.finisherSfx
			else nil
		if sfx then
			Remotes.CombatSfx:FireAllClients(sfx, position)
		end
		-- CD-03: every parryable attack rings the same glint at its parry moment, so the ear learns
		-- "parry now" once for the whole bestiary.
		local parryMoment = if activeAtk.finisherAction then "finisherWindup" else "windup"
		if activeAtk.parryable and stage == parryMoment then
			Remotes.CombatSfx:FireAllClients("enemyParryCue", position)
		end
		if activeAtk.warnHud == "grab" and stage == "windup" and board.warnGrab then
			board.warnGrab(target.player, state.endsAt + activeAtk.activeDuration)
		elseif activeAtk.warnHud == "parry" and stage == "finisherWindup" and board.warnParry then
			board.warnParry(target.player, state.endsAt)
		end
	end
end

--=============================================================================
-- Action handlers
--=============================================================================

-- Paso Fantasma ambush finisher is unavoidable at hyper-speed: even if the player runs,
-- jumps, or Dashes, the swordsman stays locked on them and only a timed Parry stops it.
local function phantomFinisher(ctx: StepContext)
	local enemy = ctx.enemy
	local target = ctx.target
	local baseY = enemy.spec.size.Y / 2
	local snapXZ = Common.phantomFinisherPos(enemy, ctx.position, target.root)
	local snapPos = Vector3.new(snapXZ.X, baseY, snapXZ.Z)
	Common.placeAndTrack(enemy, snapPos, Vector3.new(target.root.Position.X, baseY, target.root.Position.Z))
	ctx.position = snapPos

	local strikeDamage = (ctx.attack and ctx.attack.damage) or 15
	Remotes.EnemyAnim:FireAllClients("phantomSlash", snapPos, flatDirTo(snapPos, target.root.Position))
	local _, outcome = board.hurt(target.player, strikeDamage, {
		canDodge = false,
		canBlock = false,
		canParry = true,
		heavy = true,
		origin = snapPos,
	})
	if outcome == "parry" then
		Common.stunParried(enemy, target.player)
	end
end

local ACTION_HANDLERS: { [string]: (StepContext) -> boolean? } = {
	strike = function(ctx)
		local enemy = ctx.enemy
		local target = ctx.target
		local position = ctx.position
		local atk = ctx.attack
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", position)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model, enemy.weapon)
		end
		if ctx.intent.attackId == "phantomStep" then
			phantomFinisher(ctx)
		else
			-- Checked in 3D at the moment of the strike: dashing out or jumping over during the windup
			-- both earn the miss.
			local strikeAtk = atk or ctx.phaseSpec.attacksById.meleeStrike
			local reach = (strikeAtk and (strikeAtk.radius or strikeAtk.maxRange)) or 6
			local barrierBonus = if Abilities.isBarrierActive(
					target.player:GetAttribute(Attr.Player.ProtectBuffUntil),
					target.player:GetAttribute(Attr.Player.ProtectShieldHP),
					ctx.t
				)
				then Config.PROTECT_BARRIER_RADIUS
				else 0
			local strikeRadius = (reach + enemy.radius) * REACH_SCALE + barrierBonus
			local strikeHeight = (strikeAtk and strikeAtk.height) or enemy.spec.size.Y
			local strikeDamage = (strikeAtk and strikeAtk.damage) or 10
			local guardBreak = if strikeAtk then strikeAtk.params.guardBreak else nil
			if Hitbox.inEllipsoid(position, target.root.Position, strikeRadius, strikeHeight) then
				local landed, outcome = board.hurt(target.player, strikeDamage, {
					canBlock = true,
					canParry = true,
					origin = position,
					guardBreakMultiplier = guardBreak,
				})
				if outcome == "parry" then
					-- Parrying a melee strike hard-stuns the attacker in place with dazed visuals.
					Common.stunParried(enemy, target.player)
				elseif landed and enemy.kind == "jailer" and board.applySlow then
					-- Carcelero de Cadenas: Grillete de Lastre applies 2.5 s -25% slow on melee hit.
					board.applySlow(target.player, Config.JAILER_SHACKLE_SLOW, Config.JAILER_SHACKLE_DURATION)
				end
			end
		end
		return nil
	end,

	slam = function(ctx)
		-- Heavy mace ground slam: seismic shockwave that staggers & stuns grounded players inside
		-- `slamRadius` (jumping over `slamHeight` or Dashing with i-frames cleanly avoids it).
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.slam
		local slamRadius = (atk and atk.radius) or 15.5
		local slamHeight = (atk and atk.height) or 4.2
		local slamDamage = (atk and atk.damage) or 14
		local slamStun = (atk and atk.stunDuration) or 1.6
		Remotes.CombatSfx:FireAllClients("enemySlamImpact", position)
		Remotes.EnemyAnim:FireAllClients("slamImpact", enemy.model, position, slamRadius)
		Hazards.applyHeavyEllipsoidHit(ctx.list, position, slamRadius, slamHeight, slamDamage, slamStun, nil)
		return nil
	end,

	spinTick = function(ctx)
		-- Dual-blade tornado spin DPS tick: hits every living free player inside `spinRadius`.
		-- Parrying a tick interrupts the spin and staggers the attacker into `recover`.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.spin
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", position)
		local spinRadius = (atk and atk.radius) or 8.0
		local strikeHeight = (atk and atk.height) or enemy.spec.size.Y
		local tickDamage = (atk and atk.tickDamage) or 6
		for _, candidate in ipairs(ctx.list) do
			local barrierBonus = if Abilities.isBarrierActive(
					candidate.player:GetAttribute(Attr.Player.ProtectBuffUntil),
					candidate.player:GetAttribute(Attr.Player.ProtectShieldHP),
					ctx.t
				)
				then Config.PROTECT_BARRIER_RADIUS
				else 0
			if Hitbox.inEllipsoid(position, candidate.root.Position, spinRadius + barrierBonus, strikeHeight) then
				local _, outcome =
					board.hurt(candidate.player, tickDamage, { canBlock = true, canParry = true, origin = position })
				if outcome == "parry" then
					Common.stunParried(enemy, candidate.player)
					break
				end
			end
		end
		return nil
	end,

	grab = function(ctx)
		local enemy = ctx.enemy
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.grab
		local reach = (atk and atk.maxRange) or 13
		local canGrab = board.canGrab
		if ctx.distance <= (reach + enemy.radius) * REACH_SCALE and (not canGrab or canGrab(target.player)) then
			Grab.latchGrab(enemy, target.player, ctx.t)
			return true
		end
		return nil
	end,

	grabLunge = function(ctx)
		-- Lock charge heading when the lunge launches so a well-timed lateral Dash dodges it.
		local enemy = ctx.enemy
		enemy.lungeDirection = Common.flatDirOrFacing(ctx.position, ctx.target.root.Position, enemy.body)
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", ctx.position)
		return Grab.tryGrabCatch(enemy, ctx.position, ctx.list, ctx.t)
	end,

	grabCheck = function(ctx)
		return Grab.tryGrabCatch(ctx.enemy, ctx.position, ctx.list, ctx.t)
	end,

	rushLaunch = function(ctx)
		-- Heading locked here, at the end of the windup, like the grab lunge: the windup is the
		-- warning, and stepping sideways out of the line is the counter.
		local enemy = ctx.enemy
		enemy.rushDirection = Common.flatDirOrFacing(ctx.position, ctx.target.root.Position, enemy.body)
		enemy.rushHit = {}
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", ctx.position)
		return nil
	end,

	beamStart = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
		local dir = flatDirTo(ctx.position, ctx.target.root.Position)
		enemy.burstLeft = 0
		enemy.beamDirection = dir
		enemy.beamLocked = false
		enemy.model:SetAttribute(Attr.Enemy.BeamDir, dir)
		enemy.model:SetAttribute(Attr.Enemy.BeamLocked, false)
		enemy.model:SetAttribute(Attr.Enemy.BeamRange, (atk and (atk.params.range or atk.maxRange)) or 55)
		return nil
	end,

	beamFire = function(ctx)
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
		local dir = enemy.beamDirection or flatDirTo(position, ctx.target.root.Position)
		local beamOrigin = Vector3.new(position.X, BEAM_ORIGIN_HEIGHT, position.Z)
		local beamRange = (atk and (atk.params.range or atk.maxRange)) or 65
		local beamRadius = (atk and atk.radius) or 2.6
		local beamHeight = (atk and atk.height) or 3.4
		local beamDamage = (atk and atk.damage) or 32

		enemy.beamDirection = nil
		enemy.beamLocked = false
		enemy.model:SetAttribute(Attr.Enemy.BeamDir, nil)
		enemy.model:SetAttribute(Attr.Enemy.BeamLocked, false)
		lastRangedShotAt[ctx.target.player] = ctx.t

		-- The blast is drawn from the barrel (the body faces `dir` through the charge), but hits along
		-- the same band as ever: moving the hit origin out to the muzzle would spare anyone hugging
		-- the Cazador. The client plays the aim key on `beamFire`, hence the aim-pose muzzle.
		local muzzle =
			GothicRig.muzzleWorld(GothicRig.profile(enemy.model:GetAttribute(Attr.Enemy.SkinnedRig)), enemy.body.CFrame)
		local visualOrigin = muzzle or beamOrigin
		local visualRange = math.max(beamRange - (visualOrigin - beamOrigin):Dot(dir), 0)
		Remotes.EnemyAnim:FireAllClients("beamFire", enemy.model, visualOrigin, dir, visualRange)
		Remotes.CombatSfx:FireAllClients("enemyBeamFire", position)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inBeam(beamOrigin, dir, beamRange, candidate.root.Position, beamRadius, beamHeight) then
				board.hurt(
					candidate.player,
					beamDamage,
					{ canBlock = true, canParry = false, heavy = true, origin = beamOrigin }
				)
			end
		end
		return nil
	end,

	evade = function(ctx)
		-- Fast backstep leap away from a close player. If backed into a wall/corner, pick the
		-- clearest lateral escape path along the room edge so the unit never leaps into a wall.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.evade
		enemy.burstLeft = 0
		local awayUnit = flatDirTo(ctx.target.root.Position, position, Vector3.new(0, 0, 1))
		local side = Vector3.new(-awayUnit.Z * enemy.orbitSign, 0, awayUnit.X * enemy.orbitSign)
		local leapDist = (atk and atk.params.distance) or 20
		local baseY = enemy.spec.size.Y / 2

		local candidates = {
			(awayUnit + side * EVADE_SIDE_BEND).Unit,
			(awayUnit - side * EVADE_SIDE_BEND).Unit,
			(side + awayUnit * EVADE_LATERAL_BACK_BEND).Unit,
			(-side + awayUnit * EVADE_LATERAL_BACK_BEND).Unit,
		}
		local bestLanding = Common.clampEnemyPos(position + candidates[1] * leapDist, enemy.radius)
		local bestClearance = Vector3.new(bestLanding.X - position.X, 0, bestLanding.Z - position.Z).Magnitude
		if bestClearance < leapDist * EVADE_MIN_CLEARANCE then
			for i = 2, #candidates do
				local landing = Common.clampEnemyPos(position + candidates[i] * leapDist, enemy.radius)
				local clearance = Vector3.new(landing.X - position.X, 0, landing.Z - position.Z).Magnitude
				if clearance > bestClearance then
					bestClearance = clearance
					bestLanding = landing
				end
			end
		end

		enemy.evadeOrigin = Vector3.new(position.X, baseY, position.Z)
		enemy.evadeTarget = Vector3.new(bestLanding.X, baseY, bestLanding.Z)
		enemy.evadeStartedAt = ctx.t
		enemy.evadeDuration = (atk and atk.activeDuration) or 0.34
		Remotes.CombatSfx:FireAllClients("enemyEvade", position)
		return nil
	end,

	phantomStepHop = function(ctx)
		-- Single-sword Paso Fantasma: chain 3+ rapid dashes across sharp angles before
		-- snapping close behind the player for a surprise parry-only slash.
		local enemy = ctx.enemy
		local position = ctx.position
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.phantomStep
		if ctx.before ~= "phantomStep" then
			enemy.phantomStepIndex = 1
		else
			enemy.phantomStepIndex += 1
		end
		local totalSteps = math.max((atk and atk.steps) or 3, 3)
		local rawWaypoint = Tactics.phantomStepWaypoint(
			position,
			target.root.Position,
			target.root.CFrame.LookVector,
			enemy.phantomStepIndex,
			totalSteps,
			enemy.orbitSign
		)
		local clamped = Common.clampEnemyPos(rawWaypoint, enemy.radius)
		local baseY = enemy.spec.size.Y / 2
		enemy.phantomOrigin = Vector3.new(position.X, baseY, position.Z)
		enemy.phantomTarget = Vector3.new(clamped.X, baseY, clamped.Z)
		enemy.phantomStartedAt = ctx.t
		enemy.phantomDuration = (atk and atk.activeDuration) or 0.15
		Remotes.EnemyAnim:FireAllClients("phantomHop", enemy.phantomOrigin, enemy.phantomTarget)
		Remotes.CombatSfx:FireAllClients("enemyPhantomHop", position)
		return nil
	end,

	axeThrow = function(ctx)
		Axe.throwAxe(ctx.enemy, ctx.target.root, ctx.attack)
		return nil
	end,

	fire = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.rangedFire or ctx.phaseSpec.attacksById.gargoyleBurst
		local params: { [string]: any } = if atk then atk.params else {}
		lastRangedShotAt[ctx.target.player] = ctx.t
		local burstCount = params.burstCount or 1
		if burstCount > 1 then
			enemy.burstLeft = burstCount - 1
			enemy.nextBurstAt = ctx.t + (params.burstInterval or 0.18)
		end
		if enemy.weapon == "minigun" then
			SynergyDirector.onMinigunBurstStart(enemy, ctx.target, ctx.t)
		end
		Projectiles.fire(enemy, ctx.target.root, atk)
		return nil
	end,

	preacherBuff = function(ctx)
		-- Predicador de Reliquias: projects golden light beams onto up to 3 nearby allies,
		-- granting temporary relic shields and movement/attack haste.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.preacherBuff
		local params: { [string]: any } = if atk then atk.params else {}
		local radius = (atk and atk.radius) or 34
		local maxTargets = params.maxTargets or 3
		local shieldHp = params.shieldHp or 22
		local duration = params.duration or 6.0
		local hasteFactor = params.hasteFactor or 1.35

		local candidates: { { ally: Enemy, score: number } } = {}
		local nearby = grid:queryRadius(position.X, position.Z, radius + board.maxEnemyRadius)
		for _, other in ipairs(nearby) do
			if other ~= enemy and not other.dead and other.kind ~= "preacher" and other.body and other.body.Parent then
				local d =
					Vector3.new(other.body.Position.X - position.X, 0, other.body.Position.Z - position.Z).Magnitude
				if d <= radius then
					local score = d
						+ (if other.shieldHp > 0 then 100 else 0)
						- Synergies.preacherPriorityBonus(other.kind, other.weapon)
					table.insert(candidates, { ally = other, score = score })
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.score < b.score
		end)

		local allyPositions: { Vector3 } = {}
		local buffedAllies: { Enemy } = {}
		local count = math.min(#candidates, maxTargets)
		for i = 1, count do
			local ally = candidates[i].ally
			ally.shieldHp = math.max(ally.shieldHp, shieldHp)
			ally.buffedUntil = math.max(ally.buffedUntil, ctx.t + duration)
			ally.hasteFactor = math.max(ally.hasteFactor, hasteFactor)
			ally.model:SetAttribute(Attr.Enemy.RelicShield, ally.shieldHp)
			ally.model:SetAttribute(Attr.Enemy.RelicHasteUntil, ally.buffedUntil)
			table.insert(allyPositions, ally.body.Position)
			table.insert(buffedAllies, ally)
		end
		SynergyDirector.onPreacherBuffApplied(enemy, buffedAllies, ctx.target, ctx.t)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("preacherBuff", enemy.model, allyPositions)
		Remotes.CombatSfx:FireAllClients("enemyPreacherBuff", position)
		return nil
	end,

	gargoyleDiveLaunch = function(ctx)
		-- Centinela Gárgola: locks landing point at ground level and begins swooping dive.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gargoyleDive
		local groundY = enemy.spec.size.Y / 2
		local rawTarget = Vector3.new(ctx.target.root.Position.X, groundY, ctx.target.root.Position.Z)
		local safeTarget = Common.clampEnemyPos(rawTarget, enemy.radius)
		enemy.diveOrigin = Vector3.new(position.X, Common.enemyBaseY(enemy), position.Z)
		enemy.diveTarget = Vector3.new(safeTarget.X, groundY, safeTarget.Z)
		enemy.diveStartedAt = ctx.t
		enemy.diveDuration = (atk and atk.activeDuration) or 0.54
		return nil
	end,

	gargoyleDiveImpact = function(ctx)
		-- Centinela Gárgola: ground talon slash at the bottom of the dive before rising back aloft.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gargoyleDive
		local radius = (atk and atk.radius) or 7.5
		local height = (atk and atk.height) or 4.6
		local damage = (atk and atk.damage) or 13
		enemy.diveOrigin = nil
		enemy.diveTarget = nil
		Remotes.EnemyAnim:FireAllClients("gargoyleDive", Vector3.new(position.X, 0.3, position.Z), radius)
		Remotes.CombatSfx:FireAllClients("enemyGargoyleImpact", position)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(position, candidate.root.Position, radius, height) then
				local _, outcome = board.hurt(
					candidate.player,
					damage,
					{ canBlock = true, canParry = true, heavy = true, origin = position }
				)
				if outcome == "parry" then
					Common.stunParried(enemy, candidate.player)
					break
				end
			end
		end
		return nil
	end,

	jailerChainThrow = function(ctx)
		-- Carcelero de Cadenas: hurls a blazing anchor chain hook that roots and drags the target.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.jailerChain
		local params: { [string]: any } = if atk then atk.params else {}
		local dir = flatDirTo(position, ctx.target.root.Position)
		local speed = (atk and atk.projectileSpeed) or 62
		local damage = (atk and atk.damage) or 9
		local maxDist = params.maxDistance or 36
		local stunDur = (atk and atk.stunDuration) or 0.65
		local pullFraction = params.pullFraction or 0.72
		local canParry = params.canParry ~= false
		local spawnPos = Vector3.new(position.X + dir.X * 2.4, Config.PROJECTILE_HEIGHT + 0.4, position.Z + dir.Z * 2.4)
		local velocity = dir * speed
		local folder = board.folder

		local projModel, pivot = Projectiles.cloneProjectileModel("ProjectileOrganSlug")
		local part: BasePart
		if projModel and pivot then
			projModel.Name = "JailerChainHook"
			projModel:PivotTo(CFrame.lookAt(spawnPos, spawnPos + velocity))
			projModel.Parent = folder
			part = pivot
		else
			local fallback = Instance.new("Part")
			fallback.Name = "JailerChainHook"
			fallback.Shape = Enum.PartType.Ball
			fallback.Anchored = true
			fallback.CanCollide = false
			fallback.CanQuery = false
			fallback.CanTouch = false
			fallback.Material = Enum.Material.Neon
			fallback.Color = Color3.fromRGB(255, 118, 34)
			fallback.Size = Vector3.one * 1.9
			fallback.Position = spawnPos
			fallback.Parent = folder
			part = fallback
		end
		table.insert(board.projectiles, {
			part = part,
			model = projModel,
			position = spawnPos,
			velocity = velocity,
			expiresAt = ctx.t + math.max(maxDist / speed + 0.15, 0.4),
			damage = damage,
			reflected = false,
			isTracer = true,
			isChainHook = true,
			chainStun = stunDur,
			chainPullFraction = pullFraction,
			originPos = spawnPos,
			maxDistance = maxDist,
			canParry = canParry,
			shooter = enemy,
		})
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients(
			"jailerChain",
			enemy.model,
			spawnPos,
			spawnPos + dir * math.min(maxDist, ctx.distance + 4)
		)
		Remotes.CombatSfx:FireAllClients("enemyJailerThrow", position)
		return nil
	end,

	inquisitorBlink = function(ctx)
		-- Inquisidor Sombrío: dissolves into dark-violet smoke and teleports behind the target's back.
		local enemy = ctx.enemy
		local position = ctx.position
		local targetRoot = ctx.target.root
		local atk = ctx.attack or ctx.phaseSpec.attacksById.inquisitorVanish
		local behindDist = (atk and atk.params.behindDistance) or 5.0
		local look = targetRoot.CFrame.LookVector
		local backFlat = Vector3.new(-look.X, 0, -look.Z)
		local backDir = if backFlat.Magnitude > 1e-3 then backFlat.Unit else flatDirTo(targetRoot.Position, position)
		local baseY = Common.enemyBaseY(enemy)
		local rawAmbush = Vector3.new(
			targetRoot.Position.X + backDir.X * behindDist,
			baseY,
			targetRoot.Position.Z + backDir.Z * behindDist
		)
		local ambushXZ = Common.clampEnemyPos(rawAmbush, enemy.radius)
		local ambushPos = Vector3.new(ambushXZ.X, baseY, ambushXZ.Z)

		Remotes.EnemyAnim:FireAllClients("shadowVanish", position)
		ExpandedActions.spawnSmokeDecoy(position, targetRoot.Position, ctx.t)
		Common.placeAndTrack(enemy, ambushPos, Vector3.new(targetRoot.Position.X, baseY, targetRoot.Position.Z))
		ctx.position = ambushPos
		Remotes.EnemyAnim:FireAllClients("shadowVanish", ambushPos)
		Remotes.CombatSfx:FireAllClients("enemyInquisitorVanish", ambushPos)
		SynergyDirector.onBackstabStart(enemy, "inquisitorVanish", ctx.target, ctx.t)
		return nil
	end,

	inquisitorFlurry = function(ctx)
		-- Inquisidor Sombrío: rapid 2-hit twin-blade ambush combo after appearing behind the target.
		local enemy = ctx.enemy
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.inquisitorVanish
		local params: { [string]: any } = if atk then atk.params else {}
		local radius = (atk and atk.radius) or 6.5
		local height = (atk and atk.height) or 4.5
		local damage = (atk and atk.damage) or 7
		local flurryDelay = params.flurryDelay or 0.16

		local function landSlash()
			if enemy.dead or not enemy.body.Parent then
				return
			end
			local pos = enemy.body.Position
			Remotes.CombatSfx:FireAllClients("enemyInquisitorSlash", pos)
			if enemy.hasJoints then
				Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
			end
			if target.root.Parent and Hitbox.inEllipsoid(pos, target.root.Position, radius, height) then
				local _, outcome = board.hurt(target.player, damage, { canBlock = true, canParry = true, origin = pos })
				if outcome == "parry" then
					Common.stunParried(enemy, target.player)
				end
			end
		end

		landSlash()
		task.delay(flurryDelay, function()
			local isPaused = board.isPaused
			if enemy.dead or (isPaused and isPaused()) then
				return
			end
			local tNow = Common.now()
			if tNow < enemy.stunUntil or enemy.state.phase == "hitstun" then
				return
			end
			-- Outside the step, nobody else says whose hit this is.
			board.attackerKind = enemy.kind
			landSlash()
			board.attackerKind = nil
		end)
		return nil
	end,

	houndBite = function(ctx)
		-- Sabueso Autómata: fast forward pounce-bite that lunges toward the target to snap.
		local enemy = ctx.enemy
		local target = ctx.target
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.houndBite
		local lungeDist = (atk and atk.params.lungeDistance) or 5.5
		local dir = flatDirTo(position, target.root.Position)
		local stepDist = math.min(lungeDist, math.max(ctx.distance - 2.2, 0))
		local baseY = Common.enemyBaseY(enemy)
		local pounceXZ = Common.clampEnemyPos(position + dir * stepDist, enemy.radius)
		local nextPos = Vector3.new(pounceXZ.X, baseY, pounceXZ.Z)
		Common.placeAndTrack(enemy, nextPos, Vector3.new(target.root.Position.X, baseY, target.root.Position.Z))
		ctx.position = nextPos

		Remotes.CombatSfx:FireAllClients("enemyHoundBite", nextPos)
		SynergyDirector.onHoundBite(enemy, target, ctx.t)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		local reach = (atk and atk.radius) or 6.5
		local height = (atk and atk.height) or 3.8
		local damage = (atk and atk.damage) or 6
		if Hitbox.inEllipsoid(nextPos, target.root.Position, reach, height) then
			local _, outcome = board.hurt(target.player, damage, { canBlock = true, canParry = true, origin = nextPos })
			if outcome == "parry" then
				Common.stunParried(enemy, target.player)
			end
		end
		return nil
	end,

	explode = function(ctx)
		explode(ctx.enemy, ctx.list, ctx.attack)
		return true
	end,

	areaLaunch = function(ctx)
		lastAreaLaunchAt[ctx.target.player] = ctx.t
		if Hazards.launchAreaHazard(ctx.enemy, ctx.target.root.Position, ctx.grabbedPositions, ctx.t, ctx.attack) then
			SynergyDirector.onAreaMortarLaunch(ctx.enemy, ctx.target, ctx.t)
		end
		return nil
	end,

	contactSurgeStart = function(ctx)
		local atk = ctx.attack or ctx.phaseSpec.attacksById.contactSurge
		local rad = (atk and atk.radius) or 5.5
		Remotes.EnemyAnim:FireAllClients("contactSurge", ctx.position, rad)
		Remotes.CombatSfx:FireAllClients("enemyContactZap", ctx.position)
		return nil
	end,
}

for action, handler in BossActions.HANDLERS do
	assert(ACTION_HANDLERS[action] == nil, `action "{action}" is handled twice`)
	ACTION_HANDLERS[action] = handler
end
for action, handler in ExpandedActions.HANDLERS do
	assert(ACTION_HANDLERS[action] == nil, `action "{action}" is handled twice`)
	ACTION_HANDLERS[action] = handler
end

Actions.HANDLERS = ACTION_HANDLERS

return Actions
