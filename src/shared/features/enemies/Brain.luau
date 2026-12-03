--!strict
--[[
	What an enemy decides each frame, as a pure data-driven state machine: given its pre-resolved
	`EnemySpecs.ResolvedEnemySpec`, its current `State`, and how far the nearest player is, where
	it moves and whether it acts.

	Pure so the timings can be asserted rather than watched. "The melee enemy always telegraphs
	before it hits" is the rule that makes a dash a skill instead of luck, and it is three lines
	here against a Play session and a stopwatch.

	This module is the name the rest of the game requires; the machine itself is split by concern
	into the `Brain*` siblings, none of which requires this one:
	  BrainState       the State / Intent types and the constructors every transition uses
	  BrainMachine     `step`: the per-frame dispatch, and the archetype scenario tests
	  BrainAttacks     one attack's lifecycle, and choosing the next attack from chase
	  BrainBossPhases  multi-phase boss shifts
	  BrainHooks       transitions driven by world events (grab, rush wall, axe retrieve)
	  BrainHitstun     what a player hit does to the State
	  BrainMechanics   blast reach, wander steering, daze, grab escape
	  BrainFixtures    the specs the selfTests share
]]

local BrainState = require(script.Parent.BrainState)
local BrainMachine = require(script.Parent.BrainMachine)
local BrainBossPhases = require(script.Parent.BrainBossPhases)
local BrainHooks = require(script.Parent.BrainHooks)
local BrainHitstun = require(script.Parent.BrainHitstun)
local BrainMechanics = require(script.Parent.BrainMechanics)
local BrainFixtures = require(script.Parent.BrainFixtures)

export type Phase = BrainState.Phase
export type Stage = BrainState.Stage
export type State = BrainState.State
export type MoveMode = BrainState.MoveMode
export type ActionName = BrainState.ActionName
export type Intent = BrainState.Intent

local Brain = {}

-- A ranged enemy backs off inside this fraction of its distance, and only fires inside this
-- multiple of it, so it never shoots across the whole room at somebody it cannot see coming.
-- TOO_CLOSE is the fallback `BrainMachine` reads when a spec's locomotion names none; it is
-- defined there so the machine needs no require back to this module.
Brain.TOO_CLOSE = BrainMachine.TOO_CLOSE
Brain.FIRE_REACH = 1.6

-- A ranged enemy waits this long after spawning before its first shot, so a wave arriving does
-- not open with a volley the player had no time to see.
Brain.FIRST_SHOT_DELAY = 1

-- The state machine.
Brain.initial = BrainState.initial
Brain.step = BrainMachine.step

-- External lifecycle hooks (world events Brain alone cannot observe).
Brain.triggerPhaseShift = BrainBossPhases.triggerPhaseShift
Brain.enterHolding = BrainHooks.enterHolding
Brain.releaseGrab = BrainHooks.releaseGrab
Brain.endRush = BrainHooks.endRush
Brain.enterAxeRetrieve = BrainHooks.enterAxeRetrieve
Brain.finishAxeRetrieve = BrainHooks.finishAxeRetrieve
Brain.delayCooldowns = BrainHooks.delayCooldowns
Brain.forceAttackWindup = BrainHooks.forceAttackWindup
Brain.applyHitstun = BrainHitstun.applyHitstun

-- Numeric rules EnemyService applies around the machine.
Brain.dazeSpeedFactor = BrainMechanics.dazeSpeedFactor
Brain.escapeProgress = BrainMechanics.escapeProgress
Brain.inBlast = BrainMechanics.inBlast
Brain.wanderDirection = BrainMechanics.wanderDirection

--=============================================================================
-- Self test: the melee rule the header names, through the public entry points. Each sibling
-- asserts its own concern in its own selfTest.
--=============================================================================

function Brain.selfTest()
	local function is(value: any, expected: any): boolean
		return value == expected
	end

	local meleeSpec = BrainFixtures.specs().melee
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
	assert(
		is(sf.phase, "chase") and is(intentF.move, "flank") and is(intentF.action, nil),
		"melee without token flanks"
	)

	local _, unknown = Brain.step(nil, Brain.initial(0), 1, 1)
	assert(is(unknown.move, "hold") and is(unknown.action, nil), "an unknown spec stands still")
end

return Brain
