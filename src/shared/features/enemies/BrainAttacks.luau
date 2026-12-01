--!strict
--[[
	One attack's lifecycle inside `Brain`: which attack starts from chase, and how a running one
	walks windup -> active (steps and ticks) -> finisher windup -> recover. Every timing and action
	name comes from the attack's `EnemySpecs.ResolvedAttack`; nothing here names a specific enemy.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)
local BrainState = require(script.Parent.BrainState)

type State = BrainState.State
type Intent = BrainState.Intent
type Phase = BrainState.Phase
type MoveMode = BrainState.MoveMode
type ActionName = BrainState.ActionName

local setState = BrainState.set
local withStampedCooldown = BrainState.withStampedCooldown

local BrainAttacks = {}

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
		return setState(state, "spent", "spent", 0, nil, cooldowns),
			{
				move = "hold",
				action = action,
				attackId = atk.id,
			}
	end
	if atk.endPhase == "chase" then
		return setState(state, "chase", "chase", 0, nil, cooldowns),
			{
				move = "hold",
				action = action,
				attackId = atk.id,
			}
	end
	local rec = recoverDuration(atk, phaseSpec, isFinisher)
	return setState(state, "recover", "recover", now + rec, nil, cooldowns),
		{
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
	-- These locals carry their type as an annotation, not only a cast: an unannotated local widens a
	-- string-literal union back to `string`, and every Intent built from it then fails to check.
	local activePhase: Phase = (atk.activePhase or atk.id) :: Phase
	local move: MoveMode = (atk.activeMove or "hold") :: MoveMode
	local action: ActionName? = (atk.onStep or atk.onFire) :: ActionName?
	local nextTickAt = if atk.tickEvery > 0 then now + atk.tickEvery else 0
	return setState(state, activePhase, "active", now + atk.activeDuration, atk.id, cooldowns, atk.steps, nextTickAt),
		{
			move = move,
			action = action,
			attackId = atk.id,
		}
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

-- The `active` stage: repeats `steps` times, fires `onTick` on its interval (or every frame when
-- it has none), then goes to a finisher windup if the attack has one, else straight to its end.
local function stepActive(
	atk: EnemySpecs.ResolvedAttack,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	state: State,
	now: number
): (State, Intent)
	local move: MoveMode = (atk.activeMove or "hold") :: MoveMode
	if now >= state.endsAt then
		local left = state.stepsLeft - 1
		if left > 0 then
			local stepAction: ActionName? = atk.onStep :: ActionName?
			return setState(
				state,
				state.phase,
				"active",
				now + atk.activeDuration,
				atk.id,
				state.cooldowns,
				left,
				state.nextTickAt
			),
				{
					move = move,
					action = stepAction,
					attackId = atk.id,
				}
		end
		local cds = if atk.cooldownOn == "end" then withStampedCooldown(state.cooldowns, atk, now) else state.cooldowns
		if atk.finisherWindup > 0 then
			local finisherPhase: Phase = (atk.finisherPhase or "windup") :: Phase
			return setState(state, finisherPhase, "finisherWindup", now + atk.finisherWindup, atk.id, cds),
				{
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
			),
				{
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

-- Advances the attack `state` is running, from its `windup`, `active` or `finisherWindup` stage.
function BrainAttacks.advance(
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
			local action: ActionName? = (atk.fallbackInstantAction or atk.onFire) :: ActionName?
			return finishAttack(state, atk, phaseSpec, now, cds, action, false)
		end
		return state, { move = "hold", attackId = atk.id }
	end

	if state.stage == "active" then
		return stepActive(atk, phaseSpec, state, now)
	end

	-- state.stage == "finisherWindup"
	if now >= state.endsAt then
		local action: ActionName? = (atk.finisherAction or atk.onFire) :: ActionName?
		return finishAttack(state, atk, phaseSpec, now, state.cooldowns, action, true)
	end
	return state, { move = "hold", attackId = atk.id }
end

-- Idle / chase selection: evaluates the active phase's attacks in priority order and starts the
-- first one that is off cooldown, in range and (if it needs one) holds an attack token. With none
-- ready the enemy keeps moving by `move`.
function BrainAttacks.choose(
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	state: State,
	distance: number,
	now: number,
	token: boolean,
	move: MoveMode
): (State, Intent)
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
			return setState(state, "chase", "chase", 0, nil, cds),
				{
					move = move,
					action = atk.onFire :: ActionName?,
					attackId = atk.id,
				}
		end

		if atk.windup > 0 then
			local cds = if atk.cooldownOn == "start"
				then withStampedCooldown(state.cooldowns, atk, now)
				else state.cooldowns
			local windupPhase: Phase = (atk.windupPhase or "windup") :: Phase
			return setState(state, windupPhase, "windup", now + atk.windup, atk.id, cds),
				{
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

return BrainAttacks
