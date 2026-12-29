--!strict
--[[
	Hitstun inside `Brain`: what a player hit does to an enemy's State. EnemyService calls
	`applyHitstun` on every landed hit; `BrainMachine.step` then holds the enemy in `hitstun` until
	it ends.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)
local BrainState = require(script.Parent.BrainState)
local BrainMachine = require(script.Parent.BrainMachine)
local BrainHooks = require(script.Parent.BrainHooks)
local BrainFixtures = require(script.Parent.BrainFixtures)

type State = BrainState.State

local setState = BrainState.set

local BrainHitstun = {}

-- Applies DMC-style hitstun when an enemy takes a player hit: interrupts active windups/abilities,
-- locks the enemy in `hitstun` (unable to attack or chase), and pushes back every attack cooldown
-- so comboed targets cannot instantly retaliate or leap away between hits.
-- Non-attack locks (`holding`, `spent`, `axeRetrieve`, `bossPhaseShift`) and attacks marked
-- `immuneInActive` / `immuneInFinisher` are never flinched out of mid-flight.
function BrainHitstun.applyHitstun(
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
		if state.stage == "windup" and activeAtk.hitstunPolicy == "hold" then
			return state, false
		end
		-- A fusing exploder jolts slightly without resetting its detonation forever.
		if state.stage == "windup" and activeAtk.hitstunPolicy == "delayFuse" then
			local delay = math.min(duration * 0.25, 0.2)
			return setState(state, state.phase, "windup", state.endsAt + delay, state.activeAttackId), true
		end
	end

	-- The opening after a missed rush outlasts a light hit's stun: punishing it must not cut it short.
	local nextEndsAt = now + duration
	if state.stage == "hitstun" or state.stage == "recover" then
		nextEndsAt = math.max(state.endsAt, nextEndsAt)
	end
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

function BrainHitstun.selfTest()
	local function is(value: any, expected: any): boolean
		return value == expected
	end
	local fx = BrainFixtures.specs()
	local meleeSpec, evadeSpec, rusherSpec, axeSpec, exploderSpec = fx.melee, fx.evade, fx.rusher, fx.axe, fx.exploder
	local intent: any

	-- Hitstun interrupts windups/actions, pushes back cooldowns, and skips immune mid-flight phases.
	local hs: any = BrainState.initial(0, meleeSpec.phases[1])
	hs, intent = BrainMachine.step(meleeSpec, hs, 5, 1)
	assert(is(hs.phase, "windup"), "melee starts windup before hitstun test")
	local stunned: boolean
	hs, stunned = BrainHitstun.applyHitstun(meleeSpec, hs, 0.65, 1.2, 0.35)
	assert(stunned and is(hs.phase, "hitstun"), "hitstun interrupts melee windup")
	hs, intent = BrainMachine.step(meleeSpec, hs, 4, 1.5)
	assert(
		is(hs.phase, "hitstun") and is(intent.move, "hold") and is(intent.action, nil),
		"hitstun holds enemy still without attacking"
	)
	hs, intent = BrainMachine.step(meleeSpec, hs, 4, 1.9)
	assert(is(hs.phase, "chase"), "hitstun ends back into chase")

	local rhs: any = BrainState.initial(0, evadeSpec.phases[1])
	rhs, stunned = BrainHitstun.applyHitstun(evadeSpec, rhs, 0.6, 2.0, 0.4)
	assert(
		stunned and rhs.cooldowns.rangedFire >= 3.0 and rhs.cooldowns.evade >= 3.0,
		"hitstun delays ranged fire & evade"
	)

	local recovering = BrainState.set(BrainState.initial(0, meleeSpec.phases[1]), "recover", "recover", 5.0)
	local hitWhileDown = BrainHitstun.applyHitstun(meleeSpec, recovering, 0.65, 2.0, 0.35)
	assert(is(hitWhileDown.phase, "hitstun") and hitWhileDown.endsAt == 5.0, "a hit never shortens a recovery")

	local gHoldState = BrainHooks.enterHolding(BrainState.initial(0, rusherSpec.phases[1]))
	local gAfter, gStunned = BrainHitstun.applyHitstun(rusherSpec, gHoldState, 0.8, 2.0, 0.3)
	assert(not gStunned and is(gAfter.phase, "holding"), "hitstun does not break holding phase directly")

	-- Mid-flight phases are never flinched out of: rush, bossLeap, axeRetrieve, phantomStep finisher.
	local rushActive = BrainState.initial(0, rusherSpec.phases[1])
	rushActive = BrainMachine.step(rusherSpec, rushActive, 25, 3.0)
	rushActive = BrainMachine.step(rusherSpec, rushActive, 25, 3.7)
	assert(is(rushActive.phase, "rush"), "setup rush active")
	local afterRushHit, rushFlinched = BrainHitstun.applyHitstun(rusherSpec, rushActive, 0.8, 3.8, 0.3)
	assert(not rushFlinched and is(afterRushHit.phase, "rush"), "hitstun does not interrupt rush")

	local axeRet = BrainHooks.enterAxeRetrieve(BrainState.initial(0, axeSpec.phases[1]))
	local afterAxeRet, axeRetFlinched = BrainHitstun.applyHitstun(axeSpec, axeRet, 0.8, 2.0, 0.3)
	assert(not axeRetFlinched and is(afterAxeRet.phase, "axeRetrieve"), "hitstun does not interrupt axeRetrieve")

	local fuseState = BrainState.initial(0, exploderSpec.phases[1])
	fuseState = BrainMachine.step(exploderSpec, fuseState, 5, 1.0)
	local fuseBefore = fuseState.endsAt
	local afterFuseHit, fuseJolted = BrainHitstun.applyHitstun(exploderSpec, fuseState, 0.8, 1.2, 0.3)
	assert(
		fuseJolted and is(afterFuseHit.phase, "fuse") and afterFuseHit.endsAt > fuseBefore,
		"hitstun jolts exploder fuse slightly without canceling it"
	)

	-- The Frost Knight's nova answers a combo: the hits that provoke it must not cancel it.
	local nova = fx.frostKnight.phases[1].attacksById.frostNova
	local novaState = BrainHooks.forceAttackWindup(BrainState.initial(0, fx.frostKnight.phases[1]), nova, {}, 1.0)
	local afterNovaHit, novaFlinched = BrainHitstun.applyHitstun(fx.frostKnight, novaState, 0.8, 1.2, 0.3)
	assert(
		not novaFlinched and is(afterNovaHit.phase, "frostNovaWindup") and afterNovaHit.endsAt == novaState.endsAt,
		"hitstun does not stop the nova"
	)
end

return BrainHitstun
