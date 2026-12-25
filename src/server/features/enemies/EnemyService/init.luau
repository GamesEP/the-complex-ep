--!strict
--[[
	The enemies: spawning them, moving them, letting them act, and taking damage.

	Enemies are anchored parts the server moves every Heartbeat, not Humanoid rigs. A rig per enemy
	brings physics, pathfinding and a network owner the game does not need in a flat room, and
	its cost is paid per enemy — exactly the number a horde game wants to be large. What an enemy
	*decides* is `shared/features/enemies/Brain`, pure and tested; this module only carries it out.

	Who gets hurt is never decided here: `hurt` is CombatService's, passed in, so the dash's
	invulnerability applies to every source of damage without this module knowing it exists.

	This file is the public API, the Heartbeat step and the board state every submodule shares
	(`ctx`, see `Types.Context`); the rest lives beside it — `Spawn`, `Motion`, `Actions` and
	`BossActions`, `Projectiles`, `Hazards`, `Grab`, `Axe`, `Boss`, `Debug`, with `Common` the
	helpers they all use. See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Abilities = require(Shared.features.combat.Abilities)
local Brain = require(Shared.features.enemies.Brain)
local SpatialGrid = require(Shared.features.enemies.SpatialGrid)
local Tactics = require(Shared.features.enemies.Tactics)

local Types = require(script.Types)
local Common = require(script.Common)
local Boss = require(script.Boss)
local Grab = require(script.Grab)
local Axe = require(script.Axe)
local Projectiles = require(script.Projectiles)
local Hazards = require(script.Hazards)
local BossActions = require(script.BossActions)
local SynergyDirector = require(script.SynergyDirector)
local ExpandedActions = require(script.ExpandedActions)
local Actions = require(script.Actions)
local Motion = require(script.Motion)
local Spawn = require(script.Spawn)
local Elite = require(script.Elite)
local Finisher = require(script.Finisher)
local Conditions = require(script.Conditions)
local Debug = require(script.Debug)

local EnemyService = {}

export type Enemy = Types.Enemy
export type HitInfo = Types.HitInfo
export type SpawnOptions = Spawn.SpawnOptions

type TargetEntry = Types.TargetEntry
type StepContext = Types.StepContext

local FLASH_SECONDS = 0.08
local HIT_COLOR = Color3.new(1, 1, 1)
local STUN_TELEGRAPH_COLOR = Color3.fromRGB(255, 225, 75)

local BOSS_STUN_FACTOR = Config.ENEMY_BOSS_STUN_FACTOR
local AREA_STAGGER_SECONDS = Config.AI_AREA_STAGGER_SECONDS
local SHIFT_FLIP_CHANCE = Config.AI_SHIFT_FLIP_CHANCE
local SECTOR_JITTER_SPAN = Config.AI_SECTOR_JITTER_SPAN
local RADIUS_BIAS_SPAN = Config.AI_RADIUS_BIAS_SPAN
local SECTOR_DRIFT_RATE = Config.AI_SECTOR_DRIFT_RATE
local SECTOR_DRIFT_AMPLITUDE = Config.AI_SECTOR_DRIFT_AMPLITUDE
local RANGED_DRIFT_SCALE = Config.AI_RANGED_DRIFT_SCALE

-- Debug "noAttack": cooldowns keep sliding this far ahead, and enemies whose only threat is to
-- close in (exploder, grabber, artillery, contact, bosses) are told the player is this far away.
local NO_ATTACK_COOLDOWN_DELAY = 1
local NO_ATTACK_DISTANCE = 999
-- A debug dummy refills to full once a hit leaves it at or under this much health.
local DUMMY_REFILL_BELOW = 100

local CLEAR_STUN_OPTS: Types.ClearActionOpts =
	{ clearRush = true, clearPhantom = true, clearBoss = true, clearTelegraph = false }
local CLEAR_HITSTUN_OPTS: Types.ClearActionOpts = { clearTelegraph = true }

-- The board state more than one submodule touches. The tables are created here once and only
-- ever cleared, so a submodule may hold them as locals; everything else is read through `ctx`.
local ctx: Types.Context = {
	api = EnemyService :: any,
	hurt = nil :: any,
	onKill = nil,
	onDamaged = nil,
	canGrab = nil,
	setGrabbed = nil,
	warnGrab = nil,
	warnParry = nil,
	stunPlayer = nil,
	applyFrost = nil,
	applySlow = nil,
	applyArmorShred = nil,
	applyIceSlip = nil,
	applySmokeBlind = nil,
	inArc = nil :: any,
	isPaused = nil,
	getModifiers = nil,
	folder = nil :: any,
	worldRef = nil,
	enemies = {},
	projectiles = {},
	hazardZones = {},
	shockRings = {},
	lastRangedShotAt = {},
	lastAreaLaunchAt = {},
	grid = SpatialGrid.new(Config.ENEMY_GRID_CELL_SIZE),
	maxEnemyRadius = 0,
	debugAiMode = "normal",
}
Common.init(ctx)
Boss.init(ctx)
Grab.init(ctx)
Axe.init(ctx)
Projectiles.init(ctx)
Hazards.init(ctx)
BossActions.init(ctx)
SynergyDirector.init(ctx)
ExpandedActions.init(ctx)
Actions.init(ctx)
Motion.init(ctx)
Spawn.init(ctx)
Debug.init(ctx)
Conditions.init(ctx)

local enemies = ctx.enemies
local grid = ctx.grid
local lastRangedShotAt = ctx.lastRangedShotAt
local lastAreaLaunchAt = ctx.lastAreaLaunchAt
local shockRings = ctx.shockRings
local ACTION_HANDLERS = Actions.HANDLERS
-- Reused per-step scratch context so `stepEnemy` allocates zero tables per enemy per Heartbeat.
-- Safe because `stepEnemy` is synchronous and non-reentrant; `task.delay` callbacks must never capture it.
local stepCtx: StepContext = {} :: any

local now = Common.now
local syncPhase = Common.syncPhase
local activePhaseSpec = Common.activePhaseSpec
local moveEnemy = Common.moveEnemy
local clampEnemyPos = Common.clampEnemyPos

-- Returns `(freeTargets, grabbedPositions)`: non-grabbed living players for enemies to chase,
-- and grabbed player positions so roaming enemies steer clear when no free target exists.
local function targets(): ({ TargetEntry }, { Vector3 })
	local list = {}
	local grabbed = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			humanoid
			and humanoid.Health > 0
			and root
			and root:IsA("BasePart")
			and player:GetAttribute(Attr.Player.Downed) ~= true
		then
			if player:GetAttribute(Attr.Player.Grabbed) == true then
				table.insert(grabbed, root.Position)
			else
				table.insert(list, { player = player, root = root })
			end
		end
	end
	return list, grabbed
end

local function kill(enemy: Enemy, by: Player?)
	if enemy.dead then
		return
	end
	enemy.dead = true
	if enemy.spec.isBoss == true then
		Boss.syncBossHud(nil)
		-- Clean up lingering boss-owned hazard zones & shock rings immediately on boss defeat (`HS-18`/`HS-20`).
		Hazards.clear()
	end
	Common.clearBossEffects(enemy)
	grid:remove(enemy)
	Axe.clearDroppedAxe(enemy)
	Grab.releaseGrab(enemy, now(), true)
	local position = enemy.body.Position
	local tNow = now()
	local liveTargets = targets()
	if enemy.hasJoints and enemy.modelName then
		Remotes.EnemyAnim:FireAllClients("death", enemy.modelName, enemy.weapon, enemy.body.CFrame)
		Common.burst(position, enemy.radius * 0.6, enemy.spec.color)
	else
		Common.burst(position, enemy.radius, enemy.spec.color)
	end
	enemy.model:Destroy()
	ExpandedActions.onKill(enemy, position, liveTargets, tNow)
	local onKill = ctx.onKill
	if onKill then
		onKill(position, {
			kind = enemy.kind,
			summoned = enemy.summoner ~= nil,
			isBoss = enemy.spec.isBoss == true,
			by = by,
		})
	end
end

--=============================================================================
-- The Heartbeat step
--=============================================================================

local function stepEnemy(
	enemy: Enemy,
	list: { TargetEntry },
	grabbedPositions: { Vector3 },
	target: TargetEntry?,
	distance: number,
	canAttack: boolean,
	sectorAngle: number,
	dt: number,
	t: number
)
	if enemy.grabTarget then
		Grab.stepHeldGrab(enemy, t)
		return
	end

	if not target then
		Motion.stepNoTarget(enemy, grabbedPositions, dt, t)
		return
	end

	-- Periodically shift flank direction, sector jitter, and standoff radius unpredictably so
	-- enemies resist being herded into predictable circles.
	if t >= enemy.orbitFlipAt then
		if math.random() < SHIFT_FLIP_CHANCE then
			enemy.orbitSign = -enemy.orbitSign
		end
		enemy.sectorJitter = math.random() * SECTOR_JITTER_SPAN - SECTOR_JITTER_SPAN / 2
		enemy.radiusBias = math.random() * RADIUS_BIAS_SPAN - RADIUS_BIAS_SPAN / 2
		enemy.orbitFlipAt = t
			+ Config.AI_SHIFT_MIN_SECONDS
			+ math.random() * (Config.AI_SHIFT_MAX_SECONDS - Config.AI_SHIFT_MIN_SECONDS)
	end

	local before: Brain.Phase = enemy.state.phase
	ExpandedActions.gateAttackAvailability(enemy, target, t)
	local state, intent = Brain.step(enemy.spec, enemy.state, distance, t, canAttack)
	enemy.state = state
	local phaseSpec = activePhaseSpec(enemy)
	local atkId = intent.attackId or state.activeAttackId

	stepCtx.enemy = enemy
	stepCtx.list = list
	stepCtx.grabbedPositions = grabbedPositions
	stepCtx.target = target
	stepCtx.distance = distance
	stepCtx.canAttack = canAttack
	stepCtx.sectorAngle = sectorAngle
	stepCtx.dt = dt
	stepCtx.t = t
	stepCtx.before = before
	stepCtx.position = enemy.body.Position
	stepCtx.state = state
	stepCtx.intent = intent
	stepCtx.phaseSpec = phaseSpec
	stepCtx.attack = if atkId then phaseSpec.attacksById[atkId] else nil

	if state.phase ~= before then
		Actions.onPhaseChanged(stepCtx)
	end

	if intent.action then
		local handler = ACTION_HANDLERS[intent.action]
		if handler and handler(stepCtx) then
			return
		end
	end

	-- Continue any in-progress multi-shot burst (double-shot shotgun/plasma, 6-round minigun, or gargoyle aerial burst).
	if enemy.burstLeft > 0 and t >= enemy.nextBurstAt then
		enemy.burstLeft -= 1
		local fireAtk = phaseSpec.attacksById.rangedFire or phaseSpec.attacksById.gargoyleBurst
		enemy.nextBurstAt = t + ((fireAtk and fireAtk.params.burstInterval) or 0.18)
		Projectiles.fire(enemy, target.root, fireAtk)
		if enemy.burstLeft == 0 and enemy.weapon == "minigun" then
			ExpandedActions.triggerMinigunOverheat(enemy, t)
		end
	end

	Motion.stepMovement(stepCtx)
end

-- Pass 1: squad-level target assignment (with co-op crowd spreading) and melee attack-token
-- budgeting so at most `Config.AI_MAX_MELEE_ATTACKERS` melee enemies commit per player while
-- extras flank and rotate in cleanly.
local function assignTargets(
	list: { TargetEntry },
	t: number
): ({ [Enemy]: TargetEntry }, { [Enemy]: number }, { [any]: boolean }, { [any]: number }, {
	[any]: number,
})
	local targetInfos: { Tactics.TargetInfo } = {}
	local targetByPlayer: { [Player]: TargetEntry } = {}
	for _, entry in ipairs(list) do
		table.insert(targetInfos, { key = entry.player, position = entry.root.Position })
		targetByPlayer[entry.player] = entry
	end

	local assignedCounts: { [Player]: number } = {}
	local assignedTarget: { [Enemy]: TargetEntry } = {}
	local assignedDistance: { [Enemy]: number } = {}
	local meleeCandidates: { Tactics.MeleeCandidate } = {}
	local closeSectorEntries: { Tactics.SectorEntry } = {}
	local rangedSectorEntries: { Tactics.SectorEntry } = {}

	if #targetInfos > 0 then
		for _, enemy in ipairs(enemies) do
			if not enemy.dead and not enemy.grabTarget then
				local chosen, dist =
					Tactics.chooseTarget(enemy.body.Position, targetInfos, assignedCounts, Config.AI_COOP_CROWD_PENALTY)
				-- A taunting player overrides the choice while the taunt lasts and is still a target.
				local taunter = enemy.tauntedBy
				if taunter and t < enemy.tauntUntil and targetByPlayer[taunter] then
					local taunterRoot = targetByPlayer[taunter].root
					chosen = { key = taunter, position = taunterRoot.Position }
					dist = Vector3.new(
						taunterRoot.Position.X - enemy.body.Position.X,
						0,
						taunterRoot.Position.Z - enemy.body.Position.Z
					).Magnitude
				end
				if chosen then
					local playerKey = chosen.key :: Player
					assignedCounts[playerKey] = (assignedCounts[playerKey] or 0) + 1
					assignedTarget[enemy] = targetByPlayer[playerKey]
					assignedDistance[enemy] = dist
					local sectorEntry: Tactics.SectorEntry = {
						id = enemy,
						targetKey = playerKey,
						position = enemy.body.Position,
						targetPosition = chosen.position,
						jitter = enemy.sectorJitter,
					}
					if
						enemy.kind == "ranged"
						or enemy.kind == "area"
						or enemy.kind == "preacher"
						or enemy.kind == "gargoyle"
					then
						table.insert(rangedSectorEntries, sectorEntry)
					else
						table.insert(closeSectorEntries, sectorEntry)
					end
					if
						enemy.kind == "melee"
						and enemy.state.phase ~= "axeRetrieve"
						and enemy.state.phase ~= "hitstun"
						and not enemy.axeInFlight
						and t >= enemy.stunUntil
					then
						table.insert(meleeCandidates, {
							id = enemy,
							targetKey = playerKey,
							distance = dist,
							phase = enemy.state.phase :: string,
						})
					end
				end
			end
		end
	end

	local meleeTokens = Tactics.assignMeleeTokens(meleeCandidates, Config.AI_MAX_MELEE_ATTACKERS)
	local drift = math.sin(t * SECTOR_DRIFT_RATE) * SECTOR_DRIFT_AMPLITUDE
	local closeSectors = Tactics.assignSectors(closeSectorEntries, drift)
	local rangedSectors = Tactics.assignSectors(rangedSectorEntries, -drift * RANGED_DRIFT_SCALE)
	return assignedTarget, assignedDistance, meleeTokens, closeSectors, rangedSectors
end

-- Whether this enemy may start an attack this step, and the sector angle it steers around.
local function attackGate(
	enemy: Enemy,
	target: TargetEntry?,
	t: number,
	meleeTokens: { [any]: boolean },
	closeSectors: { [any]: number },
	rangedSectors: { [any]: number }
): (boolean, number)
	local canAttack = true
	local sectorAngle = 0
	if target then
		if enemy.kind == "melee" then
			canAttack = meleeTokens[enemy] == true and not enemy.axeInFlight
			sectorAngle = closeSectors[enemy] or 0
		elseif enemy.kind == "ranged" then
			canAttack = Tactics.canFireStaggered(lastRangedShotAt[target.player], t, Config.AI_RANGED_STAGGER_SECONDS)
			sectorAngle = rangedSectors[enemy] or 0
		elseif enemy.kind == "area" then
			canAttack = Tactics.canFireStaggered(lastAreaLaunchAt[target.player], t, AREA_STAGGER_SECONDS)
			sectorAngle = rangedSectors[enemy] or 0
		elseif enemy.kind == "preacher" or enemy.kind == "gargoyle" then
			sectorAngle = rangedSectors[enemy] or 0
		else
			sectorAngle = closeSectors[enemy] or 0
		end
	end
	return canAttack, sectorAngle
end

-- Passive training dummies stay anchored in place, recovering cleanly from hitstun.
local function stepPassive(enemy: Enemy, t: number)
	if enemy.state.phase == "hitstun" and t >= enemy.state.endsAt then
		Common.resetBrainPreservingPhase(enemy, t)
		enemy.staggerStacks = 0
		enemy.model:SetAttribute(Attr.Enemy.DazeStacks, 0)
		syncPhase(enemy, t)
	end
end

type ActiveBarrier = {
	player: Player,
	root: BasePart,
	radius: number,
}

local function collectActiveBarriers(list: { TargetEntry }, t: number): ({ ActiveBarrier }, { [Player]: number })
	local barriers: { ActiveBarrier } = {}
	local byPlayer: { [Player]: number } = {}
	local radius = Config.PROTECT_BARRIER_RADIUS
	for _, entry in ipairs(list) do
		if
			Abilities.isBarrierActive(
				entry.player:GetAttribute(Attr.Player.ProtectBuffUntil),
				entry.player:GetAttribute(Attr.Player.ProtectShieldHP),
				t
			)
		then
			table.insert(barriers, { player = entry.player, root = entry.root, radius = radius })
			byPlayer[entry.player] = radius
		end
	end
	return barriers, byPlayer
end

-- Keeps every living enemy strictly outside any intact Barrera dome. A Coloso charging (`rush`)
-- into the stained-glass perimeter bounces off cleanly and damages the barrier instead of entering.
local function enforceBarrierExclusion(enemy: Enemy, barriers: { ActiveBarrier }, t: number)
	if enemy.dead or enemy.grabTarget or #barriers == 0 then
		return
	end
	for _, barrier in ipairs(barriers) do
		if
			not Abilities.isBarrierActive(
				barrier.player:GetAttribute(Attr.Player.ProtectBuffUntil),
				barrier.player:GetAttribute(Attr.Player.ProtectShieldHP),
				t
			)
		then
			continue
		end
		local pushed, wasInside =
			Abilities.barrierPushOut(enemy.body.Position, barrier.root.Position, barrier.radius, enemy.radius)
		if wasInside then
			local safePos = clampEnemyPos(pushed, enemy.radius)
			moveEnemy(enemy, CFrame.new(safePos) * enemy.body.CFrame.Rotation)
			grid:move(enemy, safePos.X, safePos.Z)
			if enemy.state.phase == "rush" then
				local phaseSpec = activePhaseSpec(enemy)
				local rushAtk = phaseSpec.attacksById.rush
				local recover = (rushAtk and rushAtk.recover) or phaseSpec.recover or 1.1
				enemy.state = Brain.endRush(enemy.state, recover, t)
				Common.clearActionState(enemy, { clearRush = true, clearTelegraph = true })
				syncPhase(enemy, t)
				local rushDamage = (rushAtk and rushAtk.damage) or 18
				ctx.hurt(barrier.player, rushDamage, { heavy = true, origin = safePos })
			end
		end
	end
end

local function step(dt: number)
	-- Frozen while the run is paused: no movement, no attacks, no projectiles, no grab
	-- drain. Everything is on timers in server time, so nothing fires late when it resumes beyond
	-- what was already due.
	local isPaused = ctx.isPaused
	if isPaused and isPaused() then
		return
	end
	local t = now()
	local list, grabbedPositions = targets()
	local activeBarriers, barrierRadiusByPlayer = collectActiveBarriers(list, t)
	local assignedTarget, assignedDistance, meleeTokens, closeSectors, rangedSectors = assignTargets(list, t)
	-- Read once per step: only a debug remote changes it, never anything inside the loop.
	local aiMode = ctx.debugAiMode

	-- Pass 2: execute each enemy's Brain + tactical movement.
	for _, enemy in ipairs(enemies) do
		ctx.attackerKind = enemy.kind
		if not enemy.dead then
			if aiMode == "frozen" then
				continue
			end
			Elite.step(enemy, t)
			Finisher.step(enemy, t)
			Conditions.stepPoison(enemy, t)
			if enemy.dead then
				continue
			end
			if enemy.passive == true then
				stepPassive(enemy, t)
				enforceBarrierExclusion(enemy, activeBarriers, t)
				continue
			end
			local target = assignedTarget[enemy]
			-- Published only when it changes: the targeted player's client marks this enemy (CD-03).
			local targetUserId = if target then target.player.UserId else 0
			if targetUserId ~= enemy.targetUserId then
				enemy.targetUserId = targetUserId
				enemy.model:SetAttribute(Attr.Enemy.TargetUserId, targetUserId)
			end
			local rawDist = assignedDistance[enemy] or math.huge
			local targetBarrierRadius = if target then barrierRadiusByPlayer[target.player] else nil
			-- Measure reach to the outer stained-glass wall when the target has an intact Barrera
			-- so enemies stopped outside the dome still swing at and fracture the barrier.
			local dist = if targetBarrierRadius then math.max(0, rawDist - targetBarrierRadius) else rawDist
			local canAttack, sectorAngle = attackGate(enemy, target, t, meleeTokens, closeSectors, rangedSectors)
			if aiMode == "noAttack" then
				canAttack = false
				if enemy.state.phase == "chase" then
					enemy.state = Brain.delayCooldowns(enemy.state, t + NO_ATTACK_COOLDOWN_DELAY)
					if
						enemy.kind == "exploder"
						or enemy.kind == "grabber"
						or enemy.kind == "area"
						or enemy.kind == "contact"
						or enemy.kind == "preacher"
						or enemy.kind == "gargoyle"
						or enemy.kind == "jailer"
						or enemy.kind == "inquisitor"
						or enemy.kind == "hound"
						or enemy.kind == "frostKnight"
						or enemy.kind == "necromancer"
						or enemy.kind == "skeleton"
						or enemy.spec.isBoss == true
					then
						dist = math.max(dist, NO_ATTACK_DISTANCE)
					end
				end
			end
			if enemy.buffedUntil > 0 and t >= enemy.buffedUntil then
				enemy.buffedUntil = 0
				enemy.hasteFactor = 1
				enemy.shieldHp = 0
				enemy.model:SetAttribute(Attr.Enemy.RelicShield, 0)
				enemy.model:SetAttribute(Attr.Enemy.RelicHasteUntil, 0)
			end
			if enemy.shoveVelocity and t < enemy.shoveUntil then
				local here = enemy.body.Position
				local pushed = clampEnemyPos(here + enemy.shoveVelocity * dt, enemy.radius)
				moveEnemy(enemy, CFrame.new(pushed) * enemy.body.CFrame.Rotation)
				grid:move(enemy, pushed.X, pushed.Z)
			end
			if t < enemy.stunUntil then
				enforceBarrierExclusion(enemy, activeBarriers, t)
				continue
			elseif enemy.model:GetAttribute(Attr.Enemy.Phase) == "stunned" then
				Common.setTelegraph(enemy, false)
				if enemy.droppedAxePos then
					enemy.state = Brain.enterAxeRetrieve(enemy.state)
				end
				syncPhase(enemy, t)
			elseif enemy.droppedAxePos and enemy.state.stage ~= "axeRetrieve" and enemy.state.stage ~= "hitstun" then
				enemy.state = Brain.enterAxeRetrieve(enemy.state)
				Common.setTelegraph(enemy, false)
				syncPhase(enemy, t)
			end
			local skipPassive, packMult = ExpandedActions.stepEnemyPassives(enemy, list, target, t)
			if skipPassive then
				enforceBarrierExclusion(enemy, activeBarriers, t)
				continue
			end
			local haste = (if enemy.buffedUntil > t then enemy.hasteFactor else 1) * packMult
			local enemyDt = dt * Conditions.moveFactor(enemy, t) * haste
			stepEnemy(enemy, list, grabbedPositions, target, dist, canAttack, sectorAngle, enemyDt, t)
			enforceBarrierExclusion(enemy, activeBarriers, t)
		end
	end
	for i = #enemies, 1, -1 do
		if enemies[i].dead then
			table.remove(enemies, i)
		end
	end
	ExpandedActions.step(list, t)
	SynergyDirector.step(list, t)
	Projectiles.step(list, dt, t, ExpandedActions.hitsIceWall)
	Hazards.stepHazardZones(list, t)
	Hazards.stepShockRings(list, t)
	ctx.attackerKind = nil
	table.clear(stepCtx)
end

--=============================================================================
-- Public API
--=============================================================================

function EnemyService.start(dependencies: {
	hurt: Types.HurtFn,
	world: Instance,
	onKill: ((position: Vector3, kill: { kind: string, summoned: boolean, isBoss: boolean, by: Player? }) -> ())?,
	onDamaged: ((lost: number, isBoss: boolean, by: Player?) -> ())?,
	canGrab: ((Player) -> boolean)?,
	setGrabbed: ((Player, boolean, number?, number?) -> ())?,
	warnGrab: ((Player, number) -> ())?,
	warnParry: ((Player, number) -> ())?,
	stun: ((Player, number) -> ())?,
	applyFrost: ((Player, number, number) -> ())?,
	applySlow: ((Player, number, number) -> ())?,
	applyArmorShred: ((Player, number, number) -> ())?,
	applyIceSlip: ((Player, number) -> ())?,
	applySmokeBlind: ((Player, number) -> ())?,
	isPaused: (() -> boolean)?,
	getModifiers: (() -> { moveMult: number })?,
	inArc: (Vector3, Vector3, Vector3, number, number) -> boolean,
	rangedFireCue: ((string?, string?) -> string)?,
})
	ctx.hurt = dependencies.hurt
	ctx.inArc = dependencies.inArc
	ctx.rangedFireCue = dependencies.rangedFireCue
	ctx.onKill = dependencies.onKill
	ctx.onDamaged = dependencies.onDamaged
	ctx.canGrab = dependencies.canGrab
	ctx.setGrabbed = dependencies.setGrabbed
	ctx.warnGrab = dependencies.warnGrab
	ctx.warnParry = dependencies.warnParry
	ctx.stunPlayer = dependencies.stun
	ctx.applyFrost = dependencies.applyFrost
	ctx.applySlow = dependencies.applySlow
	ctx.applyArmorShred = dependencies.applyArmorShred
	ctx.applyIceSlip = dependencies.applyIceSlip
	ctx.applySmokeBlind = dependencies.applySmokeBlind
	ctx.isPaused = dependencies.isPaused
	ctx.getModifiers = dependencies.getModifiers
	ctx.worldRef = dependencies.world
	local folder = Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = dependencies.world
	ctx.folder = folder
	dependencies.world:SetAttribute(Attr.World.DebugAiMode, ctx.debugAiMode)
	Boss.syncBossHud(nil)
	RunService.Heartbeat:Connect(step)
end

-- Remote "GrabEscape": each Attack press by a trapped player advances their escape counter.
function EnemyService.onGrabEscape(player: Player)
	Grab.onEscape(player)
end

function EnemyService.forget(player: Player)
	lastRangedShotAt[player] = nil
	lastAreaLaunchAt[player] = nil
	for _, enemy in ipairs(enemies) do
		enemy.contactHitAt[player] = nil
		enemy.mySweepHitAt[player] = nil
		if enemy.myDashHit then
			enemy.myDashHit[player] = nil
		end
	end
	Grab.releaseVictim(player)
	for _, ring in ipairs(shockRings) do
		ring.hit[player] = nil
	end
end

EnemyService.spawn = Spawn.spawn
EnemyService.attackerKind = Common.attackerKind
EnemyService.releaseVictim = Grab.releaseVictim

-- Rugido (taunt): this enemy targets `player` until `untilAt` (server time).
function EnemyService.taunt(enemy: Enemy, player: Player, untilAt: number)
	if not enemy.dead then
		enemy.tauntedBy = player
		enemy.tauntUntil = untilAt
	end
end

export type ShoveSpec = {
	direction: Vector3,
	distance: number,
	seconds: number,
	slowFactor: number?,
	slowUntil: number?,
}

-- Repulsión (shockwave): push `distance` studs along `direction` over `seconds`, then run at
-- `slowFactor` of real time until `slowUntil`.
function EnemyService.shove(enemy: Enemy, spec: ShoveSpec)
	if enemy.dead or spec.seconds <= 0 then
		return
	end
	local t = now()
	enemy.shoveVelocity = spec.direction * (spec.distance / spec.seconds)
	enemy.shoveUntil = t + spec.seconds
	if spec.slowFactor and spec.slowUntil and spec.slowUntil > t then
		Conditions.slow(enemy, spec.slowFactor, spec.slowUntil)
	end
end

-- Timed slows and poison live in `Conditions` (CD-05, CD-09).
EnemyService.slow = Conditions.slow
EnemyService.holdSlow = Conditions.holdSlow
EnemyService.poison = Conditions.poison
EnemyService.isSlowed = Conditions.isSlowed
EnemyService.hasPendingBlasts = ExpandedActions.hasPendingBlasts

-- Hard-stuns an enemy for `duration` seconds: interrupts windups, abilities, beams, fuses, and
-- even active grabs (freeing a held teammate), and flags `StunnedUntil` for visuals and DPS passive.
local function hardStun(enemy: Enemy, duration: number)
	if enemy.dead or duration <= 0 or enemy.passive == true or enemy.state.phase == "bossPhaseShift" then
		return
	end
	if enemy.spec.isBoss == true then
		duration *= BOSS_STUN_FACTOR
	end
	local t = now()
	if enemy.grabTarget then
		Grab.releaseGrab(enemy, t, true)
	end
	Common.clearActionState(enemy, CLEAR_STUN_OPTS)
	enemy.diveOrigin = nil
	enemy.diveTarget = nil
	if enemy.petrifiedUntil > 0 then
		enemy.petrifiedUntil = 0
		enemy.model:SetAttribute(Attr.Enemy.Petrified, false)
	end
	Common.resetBrainPreservingPhase(enemy, t)
	local baseY = Common.enemyBaseY(enemy)
	local pos = enemy.body.Position
	if math.abs(pos.Y - baseY) > 0.05 then
		local snapped = Vector3.new(pos.X, baseY, pos.Z)
		moveEnemy(enemy, CFrame.new(snapped) * enemy.body.CFrame.Rotation)
		grid:move(enemy, snapped.X, snapped.Z)
	end
	local untilAt = math.max(enemy.stunUntil, t + duration)
	enemy.stunUntil = untilAt
	enemy.model:SetAttribute(Attr.Enemy.StunnedUntil, untilAt)
	enemy.model:SetAttribute(Attr.Enemy.Phase, "stunned")
	enemy.model:SetAttribute(Attr.Enemy.PhaseStartedAt, t)
	enemy.model:SetAttribute(Attr.Enemy.PhaseDuration, untilAt - t)
	enemy.model:SetAttribute(Attr.Enemy.AttackPose, nil)
	Common.setTelegraph(enemy, true, STUN_TELEGRAPH_COLOR)
end

-- Every outside stun goes through here. An elite's armour swallows it (chipping instead) unless
-- the chip breaks the armour, which stuns for the longer break duration. See Elite.luau.
function EnemyService.stun(enemy: Enemy, duration: number)
	if enemy.dead or duration <= 0 then
		return
	end
	if Elite.absorbStun(enemy, now(), hardStun) then
		return
	end
	hardStun(enemy, duration)
end

function EnemyService.isArmored(enemy: Enemy): boolean
	return Elite.isArmored(enemy)
end

function EnemyService.isFinishable(enemy: Enemy): boolean
	return Finisher.isFinishable(enemy, now())
end

function EnemyService.list(): { Enemy }
	return enemies
end

function EnemyService.count(): number
	local living = 0
	for _, enemy in ipairs(enemies) do
		if not enemy.dead then
			living += 1
		end
	end
	return living
end

-- Skipped while hard-stunned: the stun already holds the enemy, and writing `hitstun` over
-- its "stunned" Phase would keep the stun's exit (telegraph off, axe retrieve) from running.
-- Apply DMC-style hitstun & progressive suppression so every hit disrupts enemy actions
-- and slows movement while nudging them slightly back inside melee sweet-spot range.
local function applyHitstun(enemy: Enemy, hitInfo: HitInfo?, t: number)
	local tier = if hitInfo and hitInfo.tier then hitInfo.tier else "light"
	local baseStun = if tier == "heavy"
		then Config.ENEMY_HITSTUN_HEAVY
		elseif tier == "medium" then Config.ENEMY_HITSTUN_MEDIUM
		else Config.ENEMY_HITSTUN_LIGHT
	local knockbackDist = if tier == "heavy"
		then Config.ENEMY_KNOCKBACK_HEAVY
		elseif tier == "medium" then Config.ENEMY_KNOCKBACK_MEDIUM
		else Config.ENEMY_KNOCKBACK_LIGHT

	local currentStacks = if t < enemy.dazeUntil or enemy.state.phase == "hitstun" then enemy.staggerStacks else 0
	local nextStacks = math.min(currentStacks + 1, Config.ENEMY_HITSTUN_MAX_STACKS)
	local stunDuration = baseStun + (nextStacks - 1) * Config.ENEMY_HITSTUN_STACK_BONUS
	local nextState, stunned =
		Brain.applyHitstun(enemy.spec, enemy.state, stunDuration, t, Config.ENEMY_HIT_ACTION_DELAY)
	if not stunned then
		return
	end
	enemy.staggerStacks = nextStacks
	enemy.hitCount += 1
	enemy.state = nextState
	enemy.dazeUntil = math.max(enemy.dazeUntil, nextState.endsAt + Config.ENEMY_DAZE_SECONDS)
	if nextState.phase == "hitstun" then
		Common.clearActionState(enemy, CLEAR_HITSTUN_OPTS)
	end
	enemy.model:SetAttribute(Attr.Enemy.HitCount, enemy.hitCount)
	enemy.model:SetAttribute(Attr.Enemy.DazeStacks, enemy.staggerStacks)
	syncPhase(enemy, t)

	if hitInfo and hitInfo.sourcePos and knockbackDist > 0 then
		local away =
			Vector3.new(enemy.body.Position.X - hitInfo.sourcePos.X, 0, enemy.body.Position.Z - hitInfo.sourcePos.Z)
		if away.Magnitude > 1e-3 then
			enemy.knockbackDir = away.Unit
			enemy.knockbackSpeed = knockbackDist / math.max(Config.ENEMY_KNOCKBACK_DURATION, 0.04)
			enemy.knockbackEndsAt = t + Config.ENEMY_KNOCKBACK_DURATION
		end
	end
end

-- A flash on every hit: the feedback that a swing connected, which a hack&slash lives on.
-- Token-gated so rapid combo hits always restore every part's authored color cleanly.
local function flashHit(enemy: Enemy)
	enemy.flashToken += 1
	local token = enemy.flashToken
	for _, entry in ipairs(enemy.visuals) do
		entry.part.Color = HIT_COLOR
	end
	task.delay(FLASH_SECONDS, function()
		if not enemy.dead and enemy.flashToken == token then
			for _, entry in ipairs(enemy.visuals) do
				entry.part.Color = entry.color
			end
		end
	end)
end

function EnemyService.damage(enemy: Enemy, amount: number, hitInfo: HitInfo?)
	if enemy.dead or enemy.state.phase == "bossPhaseShift" then
		return
	end
	local tNow = now()
	local isTrueDamage = hitInfo ~= nil and hitInfo.trueDamage == true
	if not isTrueDamage then
		local handledEarly: boolean
		amount, handledEarly = ExpandedActions.onDamagePre(enemy, amount, hitInfo, tNow)
		if handledEarly then
			return
		end
		-- Predicador de Reliquias shield absorbs incoming damage before HP drains.
		if enemy.shieldHp > 0 and amount > 0 then
			local absorbed = math.min(enemy.shieldHp, amount)
			enemy.shieldHp -= absorbed
			amount -= absorbed
			enemy.model:SetAttribute(Attr.Enemy.RelicShield, enemy.shieldHp)
			if enemy.shieldHp <= 0 then
				Remotes.CombatSfx:FireAllClients("enemyRelicShieldBreak", enemy.body.Position)
				Common.burst(enemy.body.Position, enemy.radius + 1.6, Color3.fromRGB(255, 225, 115))
			end
		end
	end
	local by = if hitInfo then hitInfo.by else nil
	local before = enemy.health
	enemy.health -= amount
	if enemy.model:GetAttribute(Attr.Enemy.DebugDummy) == true and enemy.health <= DUMMY_REFILL_BELOW then
		enemy.health = enemy.spec.health
	end
	enemy.model:SetAttribute(Attr.Enemy.Health, math.max(enemy.health, 0))
	enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
	if enemy.spec.isBoss == true then
		-- Evaluate multi-phase transitions before lethal check so burst damage can never kill a
		-- boss through an untriggered phase shift.
		if Boss.tryTriggerPhaseShift(enemy, tNow) then
			Common.reportDamage(enemy, before, by)
			Boss.syncBossHud(enemy)
			flashHit(enemy)
			return
		end
		Boss.syncBossHud(enemy)
	end
	Common.reportDamage(enemy, before, by)
	if enemy.health <= 0 then
		kill(enemy, by)
		return
	end
	local t = tNow
	ExpandedActions.onDamagePost(enemy, amount, hitInfo, t)
	-- Elite armour takes the hit alongside health; while it holds, the hit does not flinch. Damage
	-- over time skips both: it neither staggers nor wears armour down.
	local overTime = hitInfo ~= nil and hitInfo.noStagger == true
	local armorHeld = overTime or Elite.absorbHit(enemy, amount, hitInfo, t, hardStun)
	-- Inquisidor Sombrío reactive escape: vanishes into dark smoke to a safe flank when punished
	-- below 55% HP (with a 10 s cooldown so players can finish it after forcing the escape).
	if
		enemy.kind == "inquisitor"
		and enemy.passive ~= true
		and enemy.health / enemy.spec.health <= 0.55
		and t >= enemy.vanishReadyAt
		and t >= enemy.stunUntil
	then
		enemy.vanishReadyAt = t + 10.0
		local originPos = enemy.body.Position
		local away = if hitInfo and hitInfo.sourcePos
			then Common.flatDirTo(hitInfo.sourcePos, originPos, Common.randomHeading())
			else Common.randomHeading()
		local side = Vector3.new(-away.Z * enemy.orbitSign, 0, away.X * enemy.orbitSign)
		local escapeDir = (away * 0.75 + side * 0.65).Unit
		local baseY = Common.enemyBaseY(enemy)
		local escapeXZ = clampEnemyPos(originPos + escapeDir * 20, enemy.radius)
		local escapePos = Vector3.new(escapeXZ.X, baseY, escapeXZ.Z)

		Remotes.EnemyAnim:FireAllClients("shadowVanish", originPos)
		ExpandedActions.spawnSmokeDecoy(originPos, escapePos, t)
		Common.placeAndTrack(enemy, escapePos, Vector3.new(originPos.X, baseY, originPos.Z))
		Common.clearActionState(enemy, CLEAR_HITSTUN_OPTS)
		Common.resetBrainPreservingPhase(enemy, t)
		syncPhase(enemy, t)
		Remotes.EnemyAnim:FireAllClients("shadowVanish", escapePos)
		Remotes.CombatSfx:FireAllClients("enemyInquisitorVanish", escapePos)
		return
	end
	-- Teammates attacking a grabber contribute toward breaking the trapped player free even if
	-- the trapped player is not pressing the escape button (plans/gdd/content.md).
	if enemy.grabTarget then
		local nextVal, freed =
			Brain.escapeProgress(enemy.grabProgress, Config.GRAB_ALLY_HIT_PROGRESS, Config.GRAB_ESCAPE_PRESSES)
		enemy.grabProgress = nextVal
		enemy.grabTarget:SetAttribute(Attr.Player.GrabProgress, nextVal)
		if freed then
			Grab.releaseGrab(enemy, t, true)
		end
	elseif t >= enemy.stunUntil and t >= enemy.petrifiedUntil and enemy.spec.isBoss ~= true and not armorHeld then
		-- Bosses have super armour against flinches, or any combo would chain-lock the only boss.
		applyHitstun(enemy, hitInfo, t)
	end
	flashHit(enemy)
end

-- Everything off the board at once: the room resetting after everybody died.
function EnemyService.clear()
	local t = now()
	for _, enemy in ipairs(enemies) do
		enemy.dead = true
		Axe.clearDroppedAxe(enemy)
		Common.clearBossEffects(enemy)
		Grab.releaseGrab(enemy, t, false)
		enemy.model:Destroy()
	end
	table.clear(enemies)
	table.clear(lastRangedShotAt)
	table.clear(lastAreaLaunchAt)
	table.clear(stepCtx)
	grid:clear()
	ctx.maxEnemyRadius = 0
	Hazards.clear()
	Projectiles.clear()
	ExpandedActions.clear()
	SynergyDirector.clear()
	Boss.syncBossHud(nil)
end

--=============================================================================
-- Admin debug hooks (called only through DebugService)
--=============================================================================

function EnemyService.debugSetAiMode(mode: "normal" | "noAttack" | "frozen"): (boolean, string?)
	return Debug.setAiMode(mode)
end

function EnemyService.debugKillAll(): (boolean, string?)
	return Debug.killAll()
end

function EnemyService.debugSetBossHpPercent(percent: number): (boolean, string?)
	return Debug.setBossHpPercent(percent)
end

function EnemyService.debugSpawnDummy(position: Vector3): (boolean, string?)
	return Debug.spawnDummy(position)
end

function EnemyService.debugForceSpecial(nearPos: Vector3, moveName: string?): (boolean, string?)
	return Debug.forceSpecial(nearPos, moveName)
end

return EnemyService
