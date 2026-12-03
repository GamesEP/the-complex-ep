--!strict
--[[
	Transitions `Brain` cannot make by itself because they depend on what happened in the world:
	a grab connected, a rush hit a wall, a thrown axe missed and was picked back up. EnemyService
	observes the event and calls one of these to move the State. Hitstun lives in `BrainHitstun`
	and boss phase shifts in `BrainBossPhases`.
]]

local BrainState = require(script.Parent.BrainState)
local EnemySpecs = require(script.Parent.EnemySpecs)

type State = BrainState.State
type Phase = BrainState.Phase

local setState = BrainState.set

local BrainHooks = {}

-- Transitions a grabber into `holding` once EnemyService confirms the target was caught.
function BrainHooks.enterHolding(state: State): State
	return setState(state, "holding", "holding", 0, nil)
end

-- Transitions a grabber out of `holding` into `recover` so it cannot re-grab on the next frame.
function BrainHooks.releaseGrab(state: State, recover: number, now: number): State
	return setState(state, "recover", "recover", now + recover, nil)
end

-- Ends a rush early (it hit a wall), straight into the grabber's post-rush recovery.
function BrainHooks.endRush(state: State, recover: number, now: number): State
	return setState(state, "recover", "recover", now + recover, nil)
end

-- Transitions an axe enemy into `axeRetrieve` when its thrown axe misses and lands on the floor.
function BrainHooks.enterAxeRetrieve(state: State): State
	return setState(state, "axeRetrieve", "axeRetrieve", 0, nil)
end

-- Finishes retrieving a dropped axe from the floor, entering a brief recovery before resuming melee.
function BrainHooks.finishAxeRetrieve(state: State, recover: number, cooldown: number, now: number): State
	local cds = table.clone(state.cooldowns)
	cds.axeThrow = now + cooldown
	return setState(state, "recover", "recover", now + recover, nil, cds)
end

-- Pushes every attack cooldown in `state` forward to at least `minAt`.
function BrainHooks.delayCooldowns(state: State, minAt: number): State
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

-- Immediately forces an enemy into an attack's windup (e.g. reactive Frost Nova on heavy damage).
function BrainHooks.forceAttackWindup(
	state: State,
	atk: EnemySpecs.ResolvedAttack,
	cooldowns: { [string]: number },
	now: number
): State
	local windupPhase: Phase = (atk.windupPhase or "windup") :: Phase
	return setState(state, windupPhase, "windup", now + atk.windup, atk.id, cooldowns)
end

return BrainHooks
