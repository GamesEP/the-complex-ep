--!strict
--[[
	What an enemy decides each frame, as a pure data-driven state machine: given its pre-resolved
	`EnemySpecs.ResolvedEnemySpec`, its current `State`, and how far the nearest player is, where
	it moves and whether it acts.

	Pure so the timings can be asserted rather than watched. "The melee enemy always telegraphs
	before it hits" is the rule that makes a dash a skill instead of luck, and it is three lines
	here against a Play session and a stopwatch.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)

local Brain = {}

-- Visual / replicated phase strings emitted on `State.phase` (consumed by EnemyService,
-- EnemyAnimator, HitboxVisualizer, and EnemyInspector).
export type Phase =
	"chase"
	| "windup"
	| "spin"
	| "phantomStep"
	| "slamWindup"
	| "axeThrowWindup"
	| "axeRetrieve"
	| "beamCharge"
	| "evade"
	| "lunge"
	| "recover"
	| "hitstun"
	| "fuse"
	| "spent"
	| "holding"
	| "rushWindup"
	| "rush"
	| "bossConeWindup"
	| "bossLeapWindup"
	| "bossLeap"
	| "bossNovaWindup"
	| "areaWindup"
	| "contactWindup"
	| "contactActive"
	| "myDashWindup"
	| "myDash"
	| "mySweepWindup"
	| "mySweep"
	| "myBladesWindup"
	| "gonRainWindup"
	| "gonGravityWindup"
	| "gonGravity"
	| "gonRingsWindup"
	| "bossPhaseShift"

-- Generic internal state-machine stages. Non-attack lifecycle hooks (`holding`, `axeRetrieve`,
-- `spent`, `bossPhaseShift`) stay explicit primitives alongside the attack lifecycle stages.
export type Stage =
	"chase"
	| "windup"
	| "active"
	| "finisherWindup"
	| "recover"
	| "hitstun"
	| "holding"
	| "axeRetrieve"
	| "spent"
	| "bossPhaseShift"

export type State = {
	phase: Phase,
	stage: Stage,
	activeAttackId: string?,
	endsAt: number,
	cooldowns: { [string]: number },
	stepsLeft: number,
	nextTickAt: number,
	bossPhase: number,
	pendingBossPhase: number?,
}

export type MoveMode =
	"toward"
	| "away"
	| "hold"
	| "flank"
	| "lunge"
	| "spin"
	| "phantomStep"
	| "axeRetrieve"
	| "evade"
	| "rush"
	| "bossLeap"
	| "contactSurge"
	| "myDash"
	| "mySweep"

export type ActionName =
	"strike"
	| "spinTick"
	| "phantomStepHop"
	| "slam"
	| "axeThrow"
	| "fire"
	| "beamStart"
	| "beamFire"
	| "evade"
	| "explode"
	| "grab"
	| "grabLunge"
	| "grabCheck"
	| "rushLaunch"
	| "rushCheck"
	| "bossConeSmash"
	| "bossLeapLaunch"
	| "bossLeapLand"
	| "bossNovaFire"
	| "areaLaunch"
	| "contactSurgeStart"
	| "myDashLaunch"
	| "myDashCheck"
	| "mySweepStart"
	| "mySweepTick"
	| "myBladesFire"
	| "gonRainFire"
	| "gonGravityStart"
	| "gonGravityEnd"
	| "gonRingsFire"
	| "bossPhaseShiftDone"

export type Intent = {
	move: MoveMode,
	action: ActionName?,
	attackId: string?,
}

-- A ranged enemy backs off inside this fraction of its distance, and only fires inside this
-- multiple of it, so it never shoots across the whole room at somebody it cannot see coming.
Brain.TOO_CLOSE = 0.7
Brain.FIRE_REACH = 1.6

-- A ranged enemy waits this long after spawning before its first shot, so a wave arriving does
-- not open with a volley the player had no time to see.
Brain.FIRST_SHOT_DELAY = 1

local function seedCooldowns(now: number, phaseSpec: EnemySpecs.ResolvedPhaseSpec?): { [string]: number }
	local cds: { [string]: number } = {}
	if phaseSpec then
		for _, atk in ipairs(phaseSpec.attacks) do
			if atk.initialDelay > 0 then
				cds[atk.id] = now + atk.initialDelay
			else
				cds[atk.id] = 0
			end
		end
	end
	return cds
end

function Brain.initial(now: number, phaseSpec: EnemySpecs.ResolvedPhaseSpec?, bossPhase: number?): State
	return {
		phase = "chase",
		stage = "chase",
		activeAttackId = nil,
		endsAt = 0,
		cooldowns = seedCooldowns(now, phaseSpec),
		stepsLeft = 0,
		nextTickAt = 0,
		bossPhase = bossPhase or 1,
		pendingBossPhase = nil,
	}
end

local function cooldownLength(atk: EnemySpecs.ResolvedAttack): number
	if atk.minCooldown > 0 then
		return math.max(atk.cooldown, atk.minCooldown)
	end
	return atk.cooldown
end

local function withStampedCooldown(
	cooldowns: { [string]: number },
	atk: EnemySpecs.ResolvedAttack,
	now: number
): { [string]: number }
	local len = cooldownLength(atk)
	if len <= 0 then
		return cooldowns
	end
	local copy = table.clone(cooldowns)
	copy[atk.id] = now + len
	return copy
end

local function recoverDuration(
	atk: EnemySpecs.ResolvedAttack,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	isFinisher: boolean
): number
	if isFinisher then
		return phaseSpec.recover * atk.finisherRecoverScale
	end
	if atk.recover ~= nil then
		return atk.recover
	end
	return phaseSpec.recover * atk.recoverScale
end

local function setState(
	state: State,
	phase: Phase,
	stage: Stage,
	endsAt: number,
	activeAttackId: string?,
	cooldowns: { [string]: number }?,
	stepsLeft: number?,
	nextTickAt: number?,
	bossPhase: number?,
	pendingBossPhase: number?
): State
	return {
		phase = phase,
		stage = stage,
		activeAttackId = activeAttackId,
		endsAt = endsAt,
		cooldowns = cooldowns or state.cooldowns,
		stepsLeft = if stepsLeft ~= nil then stepsLeft else 0,
		nextTickAt = if nextTickAt ~= nil then nextTickAt else 0,
		bossPhase = bossPhase or state.bossPhase,
		pendingBossPhase = pendingBossPhase,
	}
end

local function finishAttack(
	state: State,
	atk: EnemySpecs.ResolvedAttack,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	now: number,
	cooldowns: { [string]: number },
	action: ActionName?,
	isFinisher: boolean
): (State, Intent)
	if atk.endPhase == "spent" then
		return setState(state, "spent", "spent", 0, nil, cooldowns), {
			move = "hold",
			action = action,
			attackId = atk.id,
		}
	end
	if atk.endPhase == "chase" then
		return setState(state, "chase", "chase", 0, nil, cooldowns), {
			move = "hold",
			action = action,
			attackId = atk.id,
		}
	end
	local rec = recoverDuration(atk, phaseSpec, isFinisher)
	return setState(state, "recover", "recover", now + rec, nil, cooldowns), {
		move = "hold",
		action = action,
		attackId = atk.id,
	}
end

local function enterActive(
	state: State,
	atk: EnemySpecs.ResolvedAttack,
	now: number,
	cooldowns: { [string]: number }
): (State, Intent)
	local activePhase = (atk.activePhase or atk.id) :: Phase
	local move = (atk.activeMove or "hold") :: MoveMode
	local action = (atk.onStep or atk.onFire) :: ActionName?
	local nextTickAt = if atk.tickEvery > 0 then now + atk.tickEvery else 0
	return setState(state, activePhase, "active", now + atk.activeDuration, atk.id, cooldowns, atk.steps, nextTickAt), {
		move = move,
		action = action,
		attackId = atk.id,
	}
end

local function idleMove(spec: EnemySpecs.ResolvedEnemySpec, distance: number, token: boolean): MoveMode
	local loco = spec.locomotion
	if loco.mode == "keepAway" then
		local keepAway = loco.keepAway or 0
		local tooClose = loco.tooClose or Brain.TOO_CLOSE
		local chaseBeyond = loco.chaseBeyond or 1.0
		if distance < keepAway * tooClose then
			return "away"
		elseif distance > keepAway * chaseBeyond then
			return "toward"
		end
		return "hold"
	end
	if not token and loco.noTokenMove then
		return loco.noTokenMove :: MoveMode
	end
	return "toward"
end

local function inAttackRange(atk: EnemySpecs.ResolvedAttack, distance: number): boolean
	if distance > atk.maxRange then
		return false
	end
	if atk.minRangeExclusive then
		return distance > atk.minRange
	end
	return distance >= atk.minRange
end

local function stepActiveAttack(
	atk: EnemySpecs.ResolvedAttack,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	state: State,
	now: number
): (State, Intent)
	if state.stage == "windup" then
		if now >= state.endsAt then
			local cds = if atk.cooldownOn == "fire"
				then withStampedCooldown(state.cooldowns, atk, now)
				else state.cooldowns
			if atk.activeDuration > 0 then
				return enterActive(state, atk, now, cds)
			end
			local action = (atk.fallbackInstantAction or atk.onFire) :: ActionName?
			return finishAttack(state, atk, phaseSpec, now, cds, action, false)
		end
		return state, { move = "hold", attackId = atk.id }
	end

	if state.stage == "active" then
		local move = (atk.activeMove or "hold") :: MoveMode
		if now >= state.endsAt then
			local left = state.stepsLeft - 1
			if left > 0 then
				local stepAction = atk.onStep :: ActionName?
				return setState(
					state,
					state.phase,
					"active",
					now + atk.activeDuration,
					atk.id,
					state.cooldowns,
					left,
					state.nextTickAt
				), {
					move = move,
					action = stepAction,
					attackId = atk.id,
				}
			end
			local cds = if atk.cooldownOn == "end"
				then withStampedCooldown(state.cooldowns, atk, now)
				else state.cooldowns
			if atk.finisherWindup > 0 then
				local finisherPhase = (atk.finisherPhase or "windup") :: Phase
				return setState(state, finisherPhase, "finisherWindup", now + atk.finisherWindup, atk.id, cds), {
					move = "hold",
					attackId = atk.id,
				}
			end
			return finishAttack(state, atk, phaseSpec, now, cds, atk.onEnd :: ActionName?, false)
		end

		if atk.tickEvery > 0 then
			if now >= state.nextTickAt then
				return setState(
					state,
					state.phase,
					"active",
					state.endsAt,
					atk.id,
					state.cooldowns,
					state.stepsLeft,
					now + atk.tickEvery
				), {
					move = move,
					action = atk.onTick :: ActionName?,
					attackId = atk.id,
				}
			end
			return state, { move = move, attackId = atk.id }
		end

		return state, {
			move = move,
			action = atk.onTick :: ActionName?,
			attackId = atk.id,
		}
	end

	-- state.stage == "finisherWindup"
	if now >= state.endsAt then
		local action = (atk.finisherAction or atk.onFire) :: ActionName?
		return finishAttack(state, atk, phaseSpec, now, state.cooldowns, action, true)
	end
	return state, { move = "hold", attackId = atk.id }
end

--=============================================================================
-- External lifecycle hooks (world events Brain alone cannot observe)
--=============================================================================

-- Begins a single-fire transition to `targetPhase` (2..N) when boss HP crosses that phase's
-- threshold. Rejects duplicate or backward shifts and shifts already in progress.
function Brain.triggerPhaseShift(state: State, targetPhase: number, duration: number, now: number): (State, boolean)
	if state.stage == "bossPhaseShift" or targetPhase <= state.bossPhase then
		return state, false
	end
	return setState(
		state,
		"bossPhaseShift",
		"bossPhaseShift",
		now + math.max(duration, 0.2),
		nil,
		state.cooldowns,
		0,
		0,
		state.bossPhase,
		targetPhase
	), true
end

-- Transitions a grabber into `holding` once EnemyService confirms the target was caught.
function Brain.enterHolding(state: State): State
	return setState(state, "holding", "holding", 0, nil)
end

-- Transitions a grabber out of `holding` into `recover` so it cannot re-grab on the next frame.
function Brain.releaseGrab(state: State, recover: number, now: number): State
	return setState(state, "recover", "recover", now + recover, nil)
end

-- Ends a rush early (it hit a wall), straight into the grabber's post-rush recovery.
function Brain.endRush(state: State, recover: number, now: number): State
	return setState(state, "recover", "recover", now + recover, nil)
end

-- Transitions an axe enemy into `axeRetrieve` when its thrown axe misses and lands on the floor.
function Brain.enterAxeRetrieve(state: State): State
	return setState(state, "axeRetrieve", "axeRetrieve", 0, nil)
end

-- Finishes retrieving a dropped axe from the floor, entering a brief recovery before resuming melee.
function Brain.finishAxeRetrieve(state: State, recover: number, cooldown: number, now: number): State
	local cds = table.clone(state.cooldowns)
	cds.axeThrow = now + cooldown
	return setState(state, "recover", "recover", now + recover, nil, cds)
end

-- Pushes every attack cooldown in `state` forward to at least `minAt`.
function Brain.delayCooldowns(state: State, minAt: number): State
	local cds = table.clone(state.cooldowns)
	for id, readyAt in pairs(cds) do
		cds[id] = math.max(readyAt, minAt)
	end
	return setState(
		state,
		state.phase,
		state.stage,
		state.endsAt,
		state.activeAttackId,
		cds,
		state.stepsLeft,
		state.nextTickAt,
		state.bossPhase,
		state.pendingBossPhase
	)
end

-- Applies DMC-style hitstun when an enemy takes a player hit: interrupts active windups/abilities,
-- locks the enemy in `hitstun` (unable to attack or chase), and pushes back every attack cooldown
-- so comboed targets cannot instantly retaliate or leap away between hits.
-- Non-attack locks (`holding`, `spent`, `axeRetrieve`, `bossPhaseShift`) and attacks marked
-- `immuneInActive` / `immuneInFinisher` are never flinched out of mid-flight.
function Brain.applyHitstun(
	spec: EnemySpecs.ResolvedEnemySpec,
	state: State,
	duration: number,
	now: number,
	actionDelay: number?
): (State, boolean)
	if duration <= 0 then
		return state, false
	end
	if
		state.stage == "holding"
		or state.stage == "spent"
		or state.stage == "axeRetrieve"
		or state.stage == "bossPhaseShift"
	then
		return state, false
	end

	local phaseSpec = spec.phases[state.bossPhase] or spec.phases[1]
	local activeAtk = if state.activeAttackId and phaseSpec then phaseSpec.attacksById[state.activeAttackId] else nil
	if activeAtk then
		if state.stage == "active" and activeAtk.immuneInActive then
			return state, false
		end
		if state.stage == "finisherWindup" and activeAtk.immuneInFinisher then
			return state, false
		end
		-- A fusing exploder jolts slightly without resetting its detonation forever.
		if state.stage == "windup" and activeAtk.hitstunPolicy == "delayFuse" then
			local delay = math.min(duration * 0.25, 0.2)
			return setState(state, state.phase, "windup", state.endsAt + delay, state.activeAttackId), true
		end
	end

	local nextEndsAt = if state.stage == "hitstun" then math.max(state.endsAt, now + duration) else now + duration
	local readyAfter = nextEndsAt + math.max(actionDelay or 0, 0)
	local cds = table.clone(state.cooldowns)
	if phaseSpec then
		for _, atk in ipairs(phaseSpec.attacks) do
			cds[atk.id] = math.max(cds[atk.id] or 0, readyAfter)
		end
	end
	for id, readyAt in pairs(cds) do
		cds[id] = math.max(readyAt, readyAfter)
	end
	return setState(state, "hitstun", "hitstun", nextEndsAt, nil, cds), true
end

-- Movement speed multiplier while dazed after taking consecutive combo hits.
function Brain.dazeSpeedFactor(staggerStacks: number, factors: { number }): number
	if staggerStacks <= 0 or #factors == 0 then
		return 1
	end
	return factors[math.clamp(staggerStacks, 1, #factors)]
end

-- Advances grab-escape progress (from the trapped player's presses or teammates' hits) and
-- reports whether the player has broken free.
function Brain.escapeProgress(current: number, delta: number, goal: number): (number, boolean)
	if goal <= 0 then
		return 0, true
	end
	local nextVal = math.clamp(current + math.max(delta, 0), 0, goal)
	return nextVal, nextVal >= goal
end

-- An unknown or malformed spec stands still rather than erroring: one bad Config row should cost
-- one enemy its brain, not the whole server its Heartbeat. `canAttack` defaults to true when
-- omitted so single-enemy callers work unchanged while squad tactics can gate melee/ranged pressure.
function Brain.step(
	spec: EnemySpecs.ResolvedEnemySpec?,
	state: State,
	distance: number,
	now: number,
	canAttack: boolean?
): (State, Intent)
	if not spec or not spec.phases or not spec.phases[1] then
		return state, { move = "hold" }
	end

	local phaseSpec = spec.phases[state.bossPhase] or spec.phases[1]

	if state.stage == "hitstun" then
		if now >= state.endsAt then
			return setState(state, "chase", "chase", 0, nil), { move = "hold" }
		end
		return state, { move = "hold" }
	end
	if state.stage == "spent" or state.stage == "holding" then
		return state, { move = "hold" }
	end
	if state.stage == "axeRetrieve" then
		return state, { move = "axeRetrieve" }
	end
	if state.stage == "bossPhaseShift" then
		if now >= state.endsAt then
			local nextPhaseIndex = state.pendingBossPhase or math.min(state.bossPhase + 1, #spec.phases)
			local nextPhaseSpec = spec.phases[nextPhaseIndex] or phaseSpec
			local cds = table.clone(state.cooldowns)
			-- Seed initialDelay for any attacks newly unlocked in the entered phase.
			for _, atk in ipairs(nextPhaseSpec.attacks) do
				if phaseSpec.attacksById[atk.id] == nil then
					cds[atk.id] = if atk.initialDelay > 0 then now + atk.initialDelay else 0
				end
			end
			if nextPhaseSpec.resetCooldowns then
				for id, delay in pairs(nextPhaseSpec.resetCooldowns) do
					cds[id] = now + delay
				end
			end
			return setState(state, "chase", "chase", 0, nil, cds, 0, 0, nextPhaseIndex, nil), {
				move = "hold",
				action = "bossPhaseShiftDone",
			}
		end
		return state, { move = "hold" }
	end
	if state.stage == "recover" then
		if now >= state.endsAt then
			return setState(state, "chase", "chase", 0, nil), { move = "hold" }
		end
		return state, { move = "hold" }
	end

	-- Advance any attack currently in windup, active, or finisherWindup.
	if state.stage == "windup" or state.stage == "active" or state.stage == "finisherWindup" then
		local atk = if state.activeAttackId then phaseSpec.attacksById[state.activeAttackId] else nil
		if not atk then
			return setState(state, "chase", "chase", 0, nil), { move = "hold" }
		end
		return stepActiveAttack(atk, phaseSpec, state, now)
	end

	-- Idle / chase selection: evaluate the active phase's attacks in priority order.
	local token = if canAttack ~= nil then canAttack else true
	local move = idleMove(spec, distance, token)

	for _, atk in ipairs(phaseSpec.attacks) do
		if atk.requiresToken and not token then
			continue
		end
		if now < (state.cooldowns[atk.id] or 0) then
			continue
		end
		if not inAttackRange(atk, distance) then
			continue
		end

		if atk.inline then
			local cds = withStampedCooldown(state.cooldowns, atk, now)
			return setState(state, "chase", "chase", 0, nil, cds), {
				move = move,
				action = atk.onFire :: ActionName?,
				attackId = atk.id,
			}
		end

		if atk.windup > 0 then
			local cds = if atk.cooldownOn == "start"
				then withStampedCooldown(state.cooldowns, atk, now)
				else state.cooldowns
			local windupPhase = (atk.windupPhase or "windup") :: Phase
			return setState(state, windupPhase, "windup", now + atk.windup, atk.id, cds), {
				move = "hold",
				action = atk.onWindupStart :: ActionName?,
				attackId = atk.id,
			}
		end

		-- Zero-windup attack (e.g. ranged backstep evade): jump straight into active or fire.
		local cds = if atk.cooldownOn == "start" or atk.cooldownOn == "fire"
			then withStampedCooldown(state.cooldowns, atk, now)
			else state.cooldowns
		if atk.activeDuration > 0 then
			return enterActive(state, atk, now, cds)
		end
		return finishAttack(state, atk, phaseSpec, now, cds, atk.onFire :: ActionName?, false)
	end

	return state, { move = move }
end

-- Flat (X/Z) blast reach check shared between player hits and enemy friendly-fire hits.
function Brain.inBlast(origin: Vector3, target: Vector3, blastRadius: number, targetRadius: number): boolean
	local dx = target.X - origin.X
	local dz = target.Z - origin.Z
	local reach = blastRadius + math.max(targetRadius, 0)
	return dx * dx + dz * dz <= reach * reach
end

-- Computes a flat unit roaming direction when no ungrabbed player is targetable, steering away
-- from any grabbed players inside `avoidRadius` so the crowd stays in motion while ignoring them.
function Brain.wanderDirection(position: Vector3, heading: Vector3, avoid: { Vector3 }, avoidRadius: number): Vector3
	local dir = Vector3.new(heading.X, 0, heading.Z)
	if dir.Magnitude > 1e-3 then
		dir = dir.Unit
	else
		dir = Vector3.new(1, 0, 0)
	end
	if avoidRadius > 0 then
		for _, spot in ipairs(avoid) do
			local away = Vector3.new(position.X - spot.X, 0, position.Z - spot.Z)
			local dist = away.Magnitude
			if dist < avoidRadius then
				local awayUnit = if dist > 1e-3 then away.Unit else dir
				local weight = 2 * (1 - dist / avoidRadius) + 0.5
				dir += awayUnit * weight
			end
		end
	end
	return if dir.Magnitude > 1e-3 then dir.Unit else Vector3.new(1, 0, 0)
end

--=============================================================================
-- Self test
--=============================================================================

function Brain.selfTest()
	local function is(value: any, expected: any): boolean
		return value == expected
	end

	local function makeSpec(kind: string, raw: { [string]: any }, variant: { [string]: any }?): EnemySpecs.ResolvedEnemySpec
		return EnemySpecs.resolveRaw(kind, raw, variant)
	end

	local meleeBase = {
		recover = 0.8,
		locomotion = { mode = "chase", noTokenMove = "flank" },
		attacks = { { ref = "meleeStrike" } },
	}
	local meleeSpec = makeSpec("melee", meleeBase)
	local s: any = Brain.initial(0, meleeSpec.phases[1])
	local intent: any

	s, intent = Brain.step(meleeSpec, s, 20, 0)
	assert(is(intent.move, "toward") and is(intent.action, nil), "melee chases from afar")

	s, intent = Brain.step(meleeSpec, s, 5, 1)
	assert(is(s.phase, "windup") and is(intent.action, nil), "melee in reach winds up, it does not hit yet")

	s, intent = Brain.step(meleeSpec, s, 5, 1.2)
	assert(is(intent.action, nil) and is(intent.move, "hold"), "the windup holds still and does not hit early")

	s, intent = Brain.step(meleeSpec, s, 30, 1.45)
	assert(is(intent.action, "strike"), "the strike lands when the windup ends, wherever the player went")
	assert(is(s.phase, "recover"), "after a strike comes the recovery")

	s, intent = Brain.step(meleeSpec, s, 5, 2)
	assert(is(intent.action, nil) and is(s.phase, "recover"), "no second strike during recovery")

	s, intent = Brain.step(meleeSpec, s, 5, 2.3)
	assert(is(s.phase, "chase"), "recovery ends")

	-- Without an attack token, a melee unit flanks instead of starting a dogpile windup.
	local sf, intentF = Brain.step(meleeSpec, Brain.initial(0, meleeSpec.phases[1]), 4, 1, false)
	assert(is(sf.phase, "chase") and is(intentF.move, "flank") and is(intentF.action, nil), "melee without token flanks")

	-- Axe Throw ability: mid-range windup -> throws axe -> on miss enters axeRetrieve until picked up.
	local axeSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "axeThrow", priority = 1 } },
	})
	local sa: any = Brain.initial(0, axeSpec.phases[1])
	sa, intent = Brain.step(axeSpec, sa, 24, 3.0)
	assert(is(sa.phase, "axeThrowWindup") and is(intent.move, "hold"), "axe enemy winds up throw at mid-range")
	sa, intent = Brain.step(axeSpec, sa, 24, 3.7)
	assert(is(intent.action, "axeThrow") and is(sa.phase, "recover"), "axe enemy hurls axe when windup completes")
	sa = Brain.enterAxeRetrieve(sa)
	sa, intent = Brain.step(axeSpec, sa, 24, 4.0)
	assert(is(sa.phase, "axeRetrieve") and is(intent.move, "axeRetrieve"), "unarmed axe enemy sprints to retrieve dropped axe")
	sa = Brain.finishAxeRetrieve(sa, 0.45, 6.5, 5.0)
	assert(is(sa.phase, "recover"), "picking up axe enters brief recovery")

	-- Dual-blade spin DPS ability: telegraphs windup -> enters spin -> emits periodic spinTicks -> recovers.
	local dualSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "spin", priority = 1 } },
	})
	local sd: any = Brain.initial(0, dualSpec.phases[1])
	sd, intent = Brain.step(dualSpec, sd, 5, 2.5)
	assert(is(sd.phase, "windup") and is(sd.activeAttackId, "spin"), "dual melee winds up into spin when off cooldown")
	sd, intent = Brain.step(dualSpec, sd, 5, 3.1)
	assert(is(sd.phase, "spin") and is(intent.action, "spinTick") and is(intent.move, "spin"), "windup enters DPS spin")
	sd, intent = Brain.step(dualSpec, sd, 5, 3.2)
	assert(is(sd.phase, "spin") and is(intent.action, nil), "spin waits tick interval between DPS ticks")
	sd, intent = Brain.step(dualSpec, sd, 5, 3.4)
	assert(is(sd.phase, "spin") and is(intent.action, "spinTick"), "spin fires next DPS tick")
	sd, intent = Brain.step(dualSpec, sd, 5, 4.8)
	assert(is(sd.phase, "recover") and is(intent.move, "hold"), "spin ends into recover")

	-- Single-sword Paso Fantasma: prep windup -> 3 rapid multi-direction hops -> finisher windup -> strike.
	local phantomSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "phantomStep", priority = 1 } },
	})
	local ss: any = Brain.initial(0, phantomSpec.phases[1])
	ss, intent = Brain.step(phantomSpec, ss, 18, 2.0)
	assert(is(ss.phase, "windup") and is(ss.activeAttackId, "phantomStep"), "sword melee winds up into Paso Fantasma")
	ss, intent = Brain.step(phantomSpec, ss, 18, 2.45)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 3, "hop 1 fires")
	ss, intent = Brain.step(phantomSpec, ss, 12, 2.61)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 2, "hop 2 fires")
	ss, intent = Brain.step(phantomSpec, ss, 10, 2.77)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 1, "hop 3 fires")
	ss, intent = Brain.step(phantomSpec, ss, 5, 2.93)
	assert(is(ss.phase, "windup") and is(ss.stage, "finisherWindup"), "after 3 hops enters ambush strike windup")
	ss, intent = Brain.step(phantomSpec, ss, 5, 3.35)
	assert(is(ss.phase, "recover") and is(intent.action, "strike") and is(intent.attackId, "phantomStep"), "ambush windup unleashes surprise strike")

	-- Ranged enemy respects volley stagger gate (`canAttack = false`) without firing.
	local rangedPlain = makeSpec("ranged", {
		locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = { { ref = "rangedFire" } },
	})
	local rHold, rHoldIntent = Brain.step(rangedPlain, Brain.initial(0, rangedPlain.phases[1]), 25, 2, false)
	-- The first shot waits its `initialDelay` (read from the spec: it is a tuning number, not a rule).
	local firstShotAt = rangedPlain.phases[1].attacksById.rangedFire.initialDelay
	assert(
		is(rHoldIntent.action, nil) and rHold.cooldowns.rangedFire == firstShotAt,
		"ranged waits for stagger turn before firing"
	)

	-- Ranged evade backstep leap with >= 5 s cooldown.
	local evadeSpec = makeSpec("ranged", {
		locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = { { ref = "evade" }, { ref = "rangedFire" } },
	})
	local re: any = Brain.initial(0, evadeSpec.phases[1])
	re, intent = Brain.step(evadeSpec, re, 9, 1)
	assert(is(re.phase, "evade") and is(intent.action, "evade") and is(intent.move, "evade"), "ranged leaps back when player gets too close")
	re, intent = Brain.step(evadeSpec, re, 15, 1.2)
	assert(is(re.phase, "evade") and is(intent.move, "evade"), "ranged stays in evade across jump duration")
	re, intent = Brain.step(evadeSpec, re, 15, 1.4)
	assert(is(re.phase, "chase"), "ranged finishes evade leap cleanly")
	-- Timed from the spec's cooldown (counted from the leap's start at t = 1), not a written number.
	local evadeCooldown = evadeSpec.phases[1].attacksById.evade.cooldown
	assert(evadeCooldown >= 5, "evade cooldown keeps the Cazador catchable")
	re, intent = Brain.step(evadeSpec, re, 8, 1 + evadeCooldown * 0.5)
	assert(not is(re.phase, "evade") and is(intent.move, "away"), "ranged respects its evade cooldown")
	re, intent = Brain.step(evadeSpec, re, 8, 1 + evadeCooldown + 0.1)
	assert(is(re.phase, "evade") and is(intent.action, "evade"), "ranged can evade again after cooldown")

	-- Rifle charged rail-beam: charges -> fires beam -> enters recover -> waits cooldown.
	local beamSpec = makeSpec("ranged", {
		locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = { { ref = "evade" }, { ref = "beam", cooldown = 7.5, maxRange = 55, recover = 1.05 }, { ref = "rangedFire" } },
	})
	local rb: any = Brain.initial(0, beamSpec.phases[1])
	rb, intent = Brain.step(beamSpec, rb, 30, 3.2)
	assert(is(rb.phase, "beamCharge") and is(intent.action, "beamStart") and is(intent.move, "hold"), "rifle starts charging beam")
	rb, intent = Brain.step(beamSpec, rb, 30, 4.0)
	assert(is(rb.phase, "beamCharge") and is(intent.action, nil), "rifle holds during charge")
	rb, intent = Brain.step(beamSpec, rb, 30, 4.7)
	assert(is(rb.phase, "recover") and is(intent.action, "beamFire"), "rifle unleashes devastating beam after charge")

	local fireCooldown = rangedPlain.phases[1].attacksById.rangedFire.cooldown
	local r: any = Brain.initial(0, rangedPlain.phases[1])
	r, intent = Brain.step(rangedPlain, r, 25, firstShotAt * 0.5)
	assert(is(intent.action, nil), "no shot before the first delay")
	r, intent = Brain.step(rangedPlain, r, 25, firstShotAt)
	assert(is(intent.action, "fire") and is(intent.move, "hold"), "fires from its preferred distance")
	r, intent = Brain.step(rangedPlain, r, 25, firstShotAt + fireCooldown * 0.5)
	assert(is(intent.action, nil), "does not fire again before its cooldown")
	r, intent = Brain.step(rangedPlain, r, 10, 1.5)
	assert(is(intent.move, "away"), "backs off a player who closes in")
	r, intent = Brain.step(rangedPlain, r, 100, 3)
	assert(is(intent.move, "toward") and is(intent.action, nil), "walks in, and does not fire from across the room")

	-- Exploder: chases -> fuse -> explode -> spent.
	local exploderSpec = makeSpec("exploder", {
		locomotion = { mode = "chase" },
		attacks = { { ref = "explode" } },
	})
	local e: any = Brain.initial(0, exploderSpec.phases[1])
	e, intent = Brain.step(exploderSpec, e, 20, 0)
	assert(is(intent.move, "toward"), "the exploder chases")
	e, intent = Brain.step(exploderSpec, e, 5, 1)
	assert(is(e.phase, "fuse") and is(intent.action, nil), "the fuse lights, it does not go off at once")
	e, intent = Brain.step(exploderSpec, e, 50, 1.5)
	assert(is(intent.action, nil), "a player running away does not put the fuse out, nor set it off early")
	e, intent = Brain.step(exploderSpec, e, 50, 1.8)
	assert(is(intent.action, "explode"), "the fuse runs out")
	e, intent = Brain.step(exploderSpec, e, 1, 5)
	assert(is(intent.action, nil), "it only explodes once")

	-- Grabber (instant grab fallback when activeDuration == 0).
	local instantGrabSpec = makeSpec("grabber", {
		recover = 1.6,
		locomotion = { mode = "chase" },
		attacks = { { ref = "grab", maxRange = 7, activeDuration = 0 } },
	})
	local g: any = Brain.initial(0, instantGrabSpec.phases[1])
	g, intent = Brain.step(instantGrabSpec, g, 20, 0)
	assert(is(intent.move, "toward") and is(intent.action, nil), "grabber chases from afar")
	g, intent = Brain.step(instantGrabSpec, g, 6, 1)
	assert(is(g.phase, "windup") and is(intent.action, nil), "grabber telegraphs before grabbing")
	g, intent = Brain.step(instantGrabSpec, g, 6, 1.55)
	assert(is(intent.action, "grab") and is(g.phase, "recover"), "grab fires after windup ends")
	g = Brain.enterHolding(g)
	g, intent = Brain.step(instantGrabSpec, g, 1, 2)
	assert(is(g.phase, "holding") and is(intent.move, "hold") and is(intent.action, nil), "holding stays put")
	g = Brain.releaseGrab(g, 1.6, 3)
	assert(is(g.phase, "recover"), "release enters recover")
	g, intent = Brain.step(instantGrabSpec, g, 1, 4.7)
	assert(is(g.phase, "chase"), "grabber resumes chasing after recover")

	-- Grabber lunge & rush: grab beats rush inside grab reach; rush runs on cooldown at mid-range.
	local rusherSpec = makeSpec("grabber", {
		recover = 1.6,
		locomotion = { mode = "chase" },
		attacks = { { ref = "grab" }, { ref = "rush" } },
	})
	local gl: any = Brain.initial(0, rusherSpec.phases[1])
	gl, intent = Brain.step(rusherSpec, gl, 10, 1)
	assert(is(gl.phase, "windup"), "lunge grabber telegraphs first")
	gl, intent = Brain.step(rusherSpec, gl, 10, 1.55)
	assert(is(gl.phase, "lunge") and is(intent.action, "grabLunge") and is(intent.move, "lunge"), "windup launches lunge")
	gl, intent = Brain.step(rusherSpec, gl, 6, 1.7)
	assert(is(gl.phase, "lunge") and is(intent.action, "grabCheck"), "lunge checks grab contact each frame")
	gl, intent = Brain.step(rusherSpec, gl, 12, 1.85)
	assert(is(gl.phase, "recover") and is(intent.move, "hold"), "missed lunge transitions to recover")

	local ru = Brain.initial(0, rusherSpec.phases[1])
	ru, intent = Brain.step(rusherSpec, ru, 25, 1)
	assert(is(ru.phase, "chase") and is(intent.move, "toward"), "no rush before its first cooldown")
	ru, intent = Brain.step(rusherSpec, ru, 25, 3)
	assert(is(ru.phase, "rushWindup") and is(intent.move, "hold") and is(intent.action, nil), "rush telegraphs, it does not charge at once")
	ru, intent = Brain.step(rusherSpec, ru, 25, 3.5)
	assert(is(ru.phase, "rushWindup") and is(intent.action, nil), "the rush windup holds still")
	ru, intent = Brain.step(rusherSpec, ru, 25, 3.7)
	assert(is(ru.phase, "rush") and is(intent.move, "rush") and is(intent.action, "rushLaunch"), "the windup launches the rush")
	ru, intent = Brain.step(rusherSpec, ru, 25, 3.9)
	assert(is(intent.action, "rushCheck"), "the rush checks for contact every frame")
	ru, intent = Brain.step(rusherSpec, ru, 25, 4.3)
	assert(is(ru.phase, "recover") and is(intent.move, "hold"), "the rush ends in recovery")
	ru, intent = Brain.step(rusherSpec, ru, 25, 5.5)
	assert(is(ru.phase, "chase"), "recovery ends")
	ru, intent = Brain.step(rusherSpec, ru, 25, 6)
	assert(is(ru.phase, "chase") and is(intent.move, "toward"), "no second rush inside the cooldown")
	ru, intent = Brain.step(rusherSpec, ru, 25, 9.6)
	assert(is(ru.phase, "rushWindup"), "rushes again once the cooldown has passed")
	local near = Brain.initial(0, rusherSpec.phases[1])
	near, intent = Brain.step(rusherSpec, near, 10, 5)
	assert(is(near.phase, "windup"), "inside grab reach the grabber grabs rather than rushes")
	local far = Brain.initial(0, rusherSpec.phases[1])
	far, intent = Brain.step(rusherSpec, far, 50, 5)
	assert(is(far.phase, "chase") and is(intent.move, "toward"), "beyond rush range it walks in")
	local walled = Brain.endRush(Brain.initial(0, rusherSpec.phases[1]), 1.1, 4)
	assert(is(walled.phase, "recover") and walled.endsAt == 5.1, "a rush stopped by a wall recovers")

	-- Escape progress, unknown spec, blast radius, wander direction.
	local p1, freed1 = Brain.escapeProgress(0, 1, 10)
	assert(p1 == 1 and not freed1, "first press advances escape progress")
	local p2, freed2 = Brain.escapeProgress(8, 2, 10)
	assert(p2 == 10 and freed2, "reaching goal frees the player")

	local _, unknown = Brain.step(nil, Brain.initial(0), 1, 1)
	assert(is(unknown.move, "hold") and is(unknown.action, nil), "an unknown spec stands still")

	local blastOrigin = Vector3.new(0, 2, 0)
	assert(Brain.inBlast(blastOrigin, Vector3.new(9, 2, 0), 10, 0), "target inside blast radius is hit")
	assert(Brain.inBlast(blastOrigin, Vector3.new(11.5, 8, 0), 10, 2), "body radius extends edge hit and ignores Y")
	assert(not Brain.inBlast(blastOrigin, Vector3.new(13, 2, 0), 10, 2), "target outside blast + radius is safe")

	local freeRoam = Brain.wanderDirection(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), {}, 12)
	assert(freeRoam.X > 0.99, "roaming keeps heading when nobody to avoid")
	local steerAway = Brain.wanderDirection(Vector3.new(5, 0, 0), Vector3.new(-1, 0, 0), { Vector3.new(0, 0, 0) }, 12)
	assert(steerAway.X > 0, "roaming steers away from a grabbed player inside avoidRadius")
	local farIgnore = Brain.wanderDirection(Vector3.new(30, 0, 0), Vector3.new(-1, 0, 0), { Vector3.new(0, 0, 0) }, 12)
	assert(farIgnore.X < -0.99, "roaming ignores grabbed players outside avoidRadius")

	-- Mace ground slam.
	local maceSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "slam", priority = 1 } },
	})
	local mc: any = Brain.initial(0, maceSpec.phases[1])
	mc, intent = Brain.step(maceSpec, mc, 11, 2.0, true)
	assert(is(mc.phase, "slamWindup") and is(intent.move, "hold") and is(intent.action, nil), "mace enters slamWindup in slamRange")
	mc, intent = Brain.step(maceSpec, mc, 11, 2.4, true)
	assert(is(mc.phase, "slamWindup") and is(intent.action, nil), "mace holds during slamWindup")
	mc, intent = Brain.step(maceSpec, mc, 11, 2.8, true)
	assert(is(mc.phase, "recover") and is(intent.action, "slam"), "mace emits slam action at end of slamWindup")
	mc, intent = Brain.step(maceSpec, mc, 11, 5.0, true)
	assert(is(mc.phase, "chase"), "mace resumes chasing after slam recover")
	mc, intent = Brain.step(maceSpec, mc, 11, 5.1, true)
	assert(is(mc.phase, "chase"), "mace does not re-slam before slamCooldown elapses")
	mc, intent = Brain.step(maceSpec, mc, 11, 9.5, true)
	assert(is(mc.phase, "slamWindup"), "mace slams again once slamCooldown expires")

	-- Boss Oh cycles through cone smash, seismic leap, and 360-deg nova cleanly.
	local bossOhSpec = makeSpec("bossOh", {
		isBoss = true,
		recover = 1.2,
		locomotion = { mode = "chase" },
		attacks = { { ref = "bossNova" }, { ref = "bossLeap" }, { ref = "bossCone" } },
	})
	local bo: any = Brain.initial(0, bossOhSpec.phases[1])
	bo, intent = Brain.step(bossOhSpec, bo, 12, 1.0, true)
	assert(is(bo.phase, "bossConeWindup"), "boss Oh winds up frontal cone smash up close")
	bo, intent = Brain.step(bossOhSpec, bo, 12, 1.9, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossConeSmash"), "boss Oh unleashes cone smash")
	bo, intent = Brain.step(bossOhSpec, bo, 28, 3.2, true)
	assert(is(bo.phase, "chase"), "boss Oh exits recover")
	bo, intent = Brain.step(bossOhSpec, bo, 28, 3.3, true)
	assert(is(bo.phase, "bossLeapWindup"), "boss Oh winds up seismic leap at mid range")
	bo, intent = Brain.step(bossOhSpec, bo, 28, 4.0, true)
	assert(is(bo.phase, "bossLeap") and is(intent.action, "bossLeapLaunch"), "boss Oh launches leap")
	bo, intent = Brain.step(bossOhSpec, bo, 5, 4.8, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossLeapLand"), "boss Oh lands seismic slam")
	bo, intent = Brain.step(bossOhSpec, bo, 20, 6.2, true)
	assert(is(bo.phase, "chase"), "boss Oh exits leap recover")
	bo, intent = Brain.step(bossOhSpec, bo, 20, 6.3, true)
	assert(is(bo.phase, "bossNovaWindup"), "boss Oh winds up 360 nova once cooldown is ready")
	bo, intent = Brain.step(bossOhSpec, bo, 20, 7.4, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossNovaFire"), "boss Oh fires 360 nova")

	-- Hitstun interrupts windups/actions, pushes back cooldowns, and skips immune mid-flight phases.
	local hs: any = Brain.initial(0, meleeSpec.phases[1])
	hs, intent = Brain.step(meleeSpec, hs, 5, 1)
	assert(is(hs.phase, "windup"), "melee starts windup before hitstun test")
	local stunned: boolean
	hs, stunned = Brain.applyHitstun(meleeSpec, hs, 0.65, 1.2, 0.35)
	assert(stunned and is(hs.phase, "hitstun"), "hitstun interrupts melee windup")
	hs, intent = Brain.step(meleeSpec, hs, 4, 1.5)
	assert(is(hs.phase, "hitstun") and is(intent.move, "hold") and is(intent.action, nil), "hitstun holds enemy still without attacking")
	hs, intent = Brain.step(meleeSpec, hs, 4, 1.9)
	assert(is(hs.phase, "chase"), "hitstun ends back into chase")

	local rhs: any = Brain.initial(0, evadeSpec.phases[1])
	rhs, stunned = Brain.applyHitstun(evadeSpec, rhs, 0.6, 2.0, 0.4)
	assert(stunned and rhs.cooldowns.rangedFire >= 3.0 and rhs.cooldowns.evade >= 3.0, "hitstun delays ranged fire & evade")

	local gHoldState = Brain.enterHolding(Brain.initial(0, rusherSpec.phases[1]))
	local gAfter, gStunned = Brain.applyHitstun(rusherSpec, gHoldState, 0.8, 2.0, 0.3)
	assert(not gStunned and is(gAfter.phase, "holding"), "hitstun does not break holding phase directly")

	-- Mid-flight phases are never flinched out of: rush, bossLeap, axeRetrieve, phantomStep finisher.
	local rushActive = Brain.initial(0, rusherSpec.phases[1])
	rushActive, _ = Brain.step(rusherSpec, rushActive, 25, 3.0)
	rushActive, _ = Brain.step(rusherSpec, rushActive, 25, 3.7)
	assert(is(rushActive.phase, "rush"), "setup rush active")
	local afterRushHit, rushFlinched = Brain.applyHitstun(rusherSpec, rushActive, 0.8, 3.8, 0.3)
	assert(not rushFlinched and is(afterRushHit.phase, "rush"), "hitstun does not interrupt rush")

	local axeRet = Brain.enterAxeRetrieve(Brain.initial(0, axeSpec.phases[1]))
	local afterAxeRet, axeRetFlinched = Brain.applyHitstun(axeSpec, axeRet, 0.8, 2.0, 0.3)
	assert(not axeRetFlinched and is(afterAxeRet.phase, "axeRetrieve"), "hitstun does not interrupt axeRetrieve")

	local fuseState = Brain.initial(0, exploderSpec.phases[1])
	fuseState, _ = Brain.step(exploderSpec, fuseState, 5, 1.0)
	local fuseBefore = fuseState.endsAt
	local afterFuseHit, fuseJolted = Brain.applyHitstun(exploderSpec, fuseState, 0.8, 1.2, 0.3)
	assert(fuseJolted and is(afterFuseHit.phase, "fuse") and afterFuseHit.endsAt > fuseBefore, "hitstun jolts exploder fuse slightly without canceling it")

	-- Area (Artillero) and Contact (Voltaico).
	local areaSpec = makeSpec("area", {
		recover = 0.75,
		locomotion = { mode = "keepAway", keepAway = 30, tooClose = 0.65, chaseBeyond = 1.15 },
		attacks = { { ref = "areaMortar" } },
	})
	local ar: any = Brain.initial(0, areaSpec.phases[1])
	ar, intent = Brain.step(areaSpec, ar, 12, 0.5, true)
	assert(is(intent.move, "away") and is(intent.action, nil), "area unit backs off when player closes in")
	ar, intent = Brain.step(areaSpec, ar, 30, 1.5, false)
	assert(is(ar.phase, "chase") and is(intent.action, nil), "area unit respects stagger gate")
	ar, intent = Brain.step(areaSpec, ar, 30, 1.5, true)
	assert(is(ar.phase, "areaWindup") and is(intent.move, "hold"), "area unit winds up mortar launch in range")
	ar, intent = Brain.step(areaSpec, ar, 30, 2.2, true)
	assert(is(ar.phase, "recover") and is(intent.action, "areaLaunch"), "area unit emits areaLaunch when windup finishes")
	ar, intent = Brain.step(areaSpec, ar, 30, 3.0, true)
	assert(is(ar.phase, "chase"), "area unit exits recover")
	ar, intent = Brain.step(areaSpec, ar, 30, 4.0, true)
	assert(is(ar.phase, "chase"), "area unit waits out areaCooldown before launching again")

	local contactSpec = makeSpec("contact", {
		recover = 0.65,
		locomotion = { mode = "chase" },
		attacks = { { ref = "contactSurge" } },
	})
	local ct: any = Brain.initial(0, contactSpec.phases[1])
	ct, intent = Brain.step(contactSpec, ct, 30, 2.0, true)
	assert(is(ct.phase, "chase") and is(intent.move, "toward"), "contact unit chases when outside trigger range")
	ct, intent = Brain.step(contactSpec, ct, 14, 2.0, true)
	assert(is(ct.phase, "contactWindup") and is(intent.move, "hold"), "contact unit telegraphs surge windup")
	ct, intent = Brain.step(contactSpec, ct, 14, 2.6, true)
	assert(is(ct.phase, "contactActive") and is(intent.move, "contactSurge") and is(intent.action, "contactSurgeStart"), "contact unit enters active electric surge")
	ct, intent = Brain.step(contactSpec, ct, 8, 4.0, true)
	assert(is(ct.phase, "contactActive") and is(intent.move, "contactSurge") and is(intent.action, nil), "contact unit keeps surging during duration")
	ct, intent = Brain.step(contactSpec, ct, 8, 5.5, true)
	assert(is(ct.phase, "recover") and is(intent.move, "hold"), "contact surge ends in recover")
	ct, intent = Brain.step(contactSpec, ct, 8, 6.2, true)
	assert(is(ct.phase, "chase"), "contact unit resumes chasing after recover")
	ct, intent = Brain.step(contactSpec, ct, 8, 7.0, true)
	assert(is(ct.phase, "chase"), "contact unit waits out contactCooldown before surging again")

	-- Boss My: chained lightning dashes, sweeping laser, blades.
	local mySpec = makeSpec("bossMy", {
		isBoss = true,
		recover = 0.9,
		locomotion = { mode = "chase" },
		attacks = { { ref = "mySweep" }, { ref = "myDash" }, { ref = "myBlades" } },
	})
	local bm: any = Brain.initial(0, mySpec.phases[1])
	bm, intent = Brain.step(mySpec, bm, 24, 2.0, true)
	assert(is(bm.phase, "myDashWindup"), "boss My winds up lightning dashes")
	bm, intent = Brain.step(mySpec, bm, 24, 2.7, true)
	assert(is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 3, "boss My launches dash 1 of 3")
	bm, intent = Brain.step(mySpec, bm, 18, 3.0, true)
	assert(is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 2, "boss My chains dash 2")
	bm, intent = Brain.step(mySpec, bm, 18, 3.3, true)
	assert(is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 1, "boss My chains dash 3")
	bm, intent = Brain.step(mySpec, bm, 18, 3.6, true)
	assert(is(bm.phase, "recover"), "boss My recovers after final dash")
	bm, intent = Brain.step(mySpec, bm, 28, 4.7, true)
	assert(is(bm.phase, "chase"), "boss My exits recover")
	bm, intent = Brain.step(mySpec, bm, 28, 4.8, true)
	assert(is(bm.phase, "mySweepWindup"), "boss My winds up sweeping photonic laser")
	bm, intent = Brain.step(mySpec, bm, 28, 5.7, true)
	assert(is(bm.phase, "mySweep") and is(intent.action, "mySweepStart"), "boss My starts laser sweep")

	-- Boss Gon: containment rain, gravity well, dual seismic rings.
	local gonSpec = makeSpec("bossGon", {
		isBoss = true,
		recover = 1.1,
		locomotion = { mode = "chase" },
		attacks = { { ref = "gonGravity" }, { ref = "gonRain" }, { ref = "gonRings" } },
	})
	local bg: any = Brain.initial(0, gonSpec.phases[1])
	bg, intent = Brain.step(gonSpec, bg, 25, 2.0, true)
	assert(is(bg.phase, "gonRainWindup"), "boss Gon winds up containment rain")
	bg, intent = Brain.step(gonSpec, bg, 25, 2.8, true)
	assert(is(bg.phase, "recover") and is(intent.action, "gonRainFire"), "boss Gon fires containment rain")
	bg, intent = Brain.step(gonSpec, bg, 25, 4.9, true)
	assert(is(bg.phase, "chase"), "boss Gon exits rain recover")
	bg, intent = Brain.step(gonSpec, bg, 25, 5.0, true)
	assert(is(bg.phase, "gonGravityWindup"), "boss Gon winds up gravity well")
	bg, intent = Brain.step(gonSpec, bg, 25, 6.0, true)
	assert(is(bg.phase, "gonGravity") and is(intent.action, "gonGravityStart"), "boss Gon activates gravity well")
	bg, intent = Brain.step(gonSpec, bg, 25, 8.1, true)
	assert(is(bg.phase, "recover") and is(intent.action, "gonGravityEnd"), "boss Gon detonates gravity well")

	-- Multi-phase (3-phase) boss: Phase 1 -> Phase 2 (modify + resetCooldowns) -> Phase 3 (unlock + disable).
	local triBossSpec = makeSpec("triBoss", {
		isBoss = true,
		recover = 1.0,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "myDash", steps = 2, cooldown = 8.0, initialDelay = 2.0 },
			{ ref = "bossCone", maxRange = 18 },
		},
		phases = {
			[2] = {
				hpThreshold = 0.60,
				shiftDuration = 1.5,
				cadenceScale = 0.75,
				modifyAttacks = { myDash = { steps = 4 } },
				resetCooldowns = { myDash = 0.5 },
			},
			[3] = {
				hpThreshold = 0.25,
				shiftDuration = 1.2,
				cadenceScale = 0.60,
				unlockAttacks = {
					{ ref = "gonRings", priority = 1, initialDelay = 1.0 },
				},
				disableAttacks = { "bossCone" },
			},
		},
	})
	local tb: any = Brain.initial(0, triBossSpec.phases[1])
	local shifted: boolean
	tb, shifted = Brain.triggerPhaseShift(tb, 2, 1.5, 10.0)
	assert(shifted and is(tb.phase, "bossPhaseShift") and tb.bossPhase == 1 and tb.pendingBossPhase == 2, "triggerPhaseShift enters bossPhaseShift for Phase 2")
	local _, dupShift = Brain.triggerPhaseShift(tb, 2, 1.5, 10.5)
	assert(not dupShift, "triggerPhaseShift rejects overlapping shift")
	tb, intent = Brain.step(triBossSpec, tb, 20, 11.6, true)
	assert(is(tb.phase, "chase") and tb.bossPhase == 2 and is(intent.action, "bossPhaseShiftDone"), "bossPhaseShift completes into Phase 2")
	assert(tb.cooldowns.myDash == 12.1, "Phase 2 resetCooldowns applied on shift completion")
	-- Trigger myDash in Phase 2 and verify modified steps == 4.
	tb, intent = Brain.step(triBossSpec, tb, 20, 12.2, true)
	assert(is(tb.phase, "myDashWindup"), "Phase 2 starts myDash after resetCooldowns")
	tb, intent = Brain.step(triBossSpec, tb, 20, 12.8, true)
	assert(is(tb.phase, "myDash") and tb.stepsLeft == 4, "Phase 2 myDash runs 4 modified steps")

	-- Shift to Phase 3: unlocks gonRings (with initialDelay=1.0) and disables bossCone.
	tb, shifted = Brain.triggerPhaseShift(tb, 3, 1.2, 20.0)
	assert(shifted and tb.pendingBossPhase == 3, "triggerPhaseShift enters bossPhaseShift for Phase 3")
	tb, intent = Brain.step(triBossSpec, tb, 10, 21.3, true)
	assert(tb.bossPhase == 3 and is(intent.action, "bossPhaseShiftDone"), "bossPhaseShift completes into Phase 3")
	assert(tb.cooldowns.gonRings == 22.3, "newly unlocked Phase 3 attack seeded with its initialDelay")
	-- Put myDash on cooldown and stand in melee range (10): disabled bossCone must NOT trigger.
	tb = Brain.delayCooldowns(tb, 30.0)
	tb, intent = Brain.step(triBossSpec, tb, 10, 21.5, true)
	assert(is(tb.phase, "chase") and is(intent.move, "toward"), "disabled bossCone never fires in Phase 3")
	-- Once gonRings cooldown expires, unlocked gonRings fires at priority 1.
	tb, intent = Brain.step(triBossSpec, tb, 30, 30.5, true)
	assert(is(tb.phase, "gonRingsWindup"), "unlocked Phase 3 gonRings fires once ready")

	-- Progressive daze speed factors drop with each stack and clamp cleanly.
	local factors = { 0.6, 0.4, 0.25, 0.15 }
	assert(Brain.dazeSpeedFactor(0, factors) == 1, "zero stacks keeps full speed")
	assert(Brain.dazeSpeedFactor(1, factors) == 0.6, "1 stack slows to 60%")
	assert(Brain.dazeSpeedFactor(3, factors) == 0.25, "3 stacks slows to 25%")
	assert(Brain.dazeSpeedFactor(9, factors) == 0.15, "excess stacks clamp to minimum speed factor")
end

return Brain
