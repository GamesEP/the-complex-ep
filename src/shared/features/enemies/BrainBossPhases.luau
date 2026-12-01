--!strict
--[[
	Multi-phase bosses inside `Brain`: entering the `bossPhaseShift` lock when EnemyService sees HP
	cross a threshold, and leaving it into the next `EnemySpecs` phase with that phase's attacks
	seeded. What a phase unlocks, modifies or disables is resolved by EnemySpecs at spawn time;
	this module only moves `State.bossPhase` and the cooldowns that go with it.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)
local BrainState = require(script.Parent.BrainState)

type State = BrainState.State
type Intent = BrainState.Intent

local setState = BrainState.set

local BrainBossPhases = {}

-- Begins a single-fire transition to `targetPhase` (2..N) when boss HP crosses that phase's
-- threshold. Rejects duplicate or backward shifts and shifts already in progress.
function BrainBossPhases.triggerPhaseShift(
	state: State,
	targetPhase: number,
	duration: number,
	now: number
): (State, boolean)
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
	),
		true
end

-- The `bossPhaseShift` stage: holds until the shift ends, then enters the pending phase back in
-- chase and emits `bossPhaseShiftDone`.
function BrainBossPhases.step(
	spec: EnemySpecs.ResolvedEnemySpec,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	state: State,
	now: number
): (State, Intent)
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
		return setState(state, "chase", "chase", 0, nil, cds, 0, 0, nextPhaseIndex, nil),
			{
				move = "hold",
				action = "bossPhaseShiftDone",
			}
	end
	return state, { move = "hold" }
end

return BrainBossPhases
