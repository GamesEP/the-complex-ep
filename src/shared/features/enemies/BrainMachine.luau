--!strict
--[[
	The core of `Brain`: one frame of an enemy's decision. Locks (hitstun, holding, spent,
	axeRetrieve, a boss phase shift, recovery) are resolved here; a running attack is handed to
	`BrainAttacks.advance`, and an idle enemy picks its next attack with `BrainAttacks.choose`.

	The selfTest walks every enemy archetype through its whole attack cycle against real
	`EnemySpecs`, so a timing change shows up as a failed sentence rather than a Play session.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)
local BrainState = require(script.Parent.BrainState)
local BrainAttacks = require(script.Parent.BrainAttacks)
local BrainBossPhases = require(script.Parent.BrainBossPhases)
local BrainHooks = require(script.Parent.BrainHooks)
local BrainFixtures = require(script.Parent.BrainFixtures)

type State = BrainState.State
type Intent = BrainState.Intent
type MoveMode = BrainState.MoveMode

local setState = BrainState.set

local BrainMachine = {}

-- Re-exported as `Brain.TOO_CLOSE`; see the note there.
BrainMachine.TOO_CLOSE = 0.7

local function idleMove(spec: EnemySpecs.ResolvedEnemySpec, distance: number, token: boolean): MoveMode
	local loco = spec.locomotion
	if loco.mode == "keepAway" then
		local keepAway = loco.keepAway or 0
		local tooClose = loco.tooClose or BrainMachine.TOO_CLOSE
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

-- An unknown or malformed spec stands still rather than erroring: one bad Config row should cost
-- one enemy its brain, not the whole server its Heartbeat. `canAttack` defaults to true when
-- omitted so single-enemy callers work unchanged while squad tactics can gate melee/ranged pressure.
function BrainMachine.step(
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
		return BrainBossPhases.step(spec, phaseSpec, state, now)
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
		return BrainAttacks.advance(atk, phaseSpec, state, now)
	end

	local token = if canAttack ~= nil then canAttack else true
	local move: MoveMode = idleMove(spec, distance, token)
	return BrainAttacks.choose(phaseSpec, state, distance, now, token, move)
end

--=============================================================================
-- Self test, one archetype per function
--=============================================================================

local function is(value: any, expected: any): boolean
	return value == expected
end

local makeSpec = BrainFixtures.make

local function testMeleeAbilities(fx: BrainFixtures.Specs)
	local intent: any
	-- Axe Throw ability: mid-range windup -> throws axe -> on miss enters axeRetrieve until picked up.
	local meleeBase = fx.meleeBase
	local axeSpec = fx.axe
	local sa: any = BrainState.initial(0, axeSpec.phases[1])
	sa, intent = BrainMachine.step(axeSpec, sa, 24, 3.0)
	assert(is(sa.phase, "axeThrowWindup") and is(intent.move, "hold"), "axe enemy winds up throw at mid-range")
	sa, intent = BrainMachine.step(axeSpec, sa, 24, 3.7)
	assert(is(intent.action, "axeThrow") and is(sa.phase, "recover"), "axe enemy hurls axe when windup completes")
	sa = BrainHooks.enterAxeRetrieve(sa)
	sa, intent = BrainMachine.step(axeSpec, sa, 24, 4.0)
	assert(
		is(sa.phase, "axeRetrieve") and is(intent.move, "axeRetrieve"),
		"unarmed axe enemy sprints to retrieve dropped axe"
	)
	sa = BrainHooks.finishAxeRetrieve(sa, 0.45, 6.5, 5.0)
	assert(is(sa.phase, "recover"), "picking up axe enters brief recovery")

	-- Dual-blade spin DPS ability: telegraphs windup -> enters spin -> emits periodic spinTicks -> recovers.
	local dualSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "spin", priority = 1 } },
	})
	local sd: any = BrainState.initial(0, dualSpec.phases[1])
	sd, intent = BrainMachine.step(dualSpec, sd, 5, 2.5)
	assert(is(sd.phase, "windup") and is(sd.activeAttackId, "spin"), "dual melee winds up into spin when off cooldown")
	sd, intent = BrainMachine.step(dualSpec, sd, 5, 3.1)
	assert(is(sd.phase, "spin") and is(intent.action, "spinTick") and is(intent.move, "spin"), "windup enters DPS spin")
	sd, intent = BrainMachine.step(dualSpec, sd, 5, 3.2)
	assert(is(sd.phase, "spin") and is(intent.action, nil), "spin waits tick interval between DPS ticks")
	sd, intent = BrainMachine.step(dualSpec, sd, 5, 3.4)
	assert(is(sd.phase, "spin") and is(intent.action, "spinTick"), "spin fires next DPS tick")
	sd, intent = BrainMachine.step(dualSpec, sd, 5, 4.8)
	assert(is(sd.phase, "recover") and is(intent.move, "hold"), "spin ends into recover")

	-- Single-sword Paso Fantasma: prep windup -> 3 rapid multi-direction hops -> finisher windup -> strike.
	local phantomSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "phantomStep", priority = 1 } },
	})
	local ss: any = BrainState.initial(0, phantomSpec.phases[1])
	ss, intent = BrainMachine.step(phantomSpec, ss, 18, 2.0)
	assert(is(ss.phase, "windup") and is(ss.activeAttackId, "phantomStep"), "sword melee winds up into Paso Fantasma")
	ss, intent = BrainMachine.step(phantomSpec, ss, 18, 2.45)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 3, "hop 1 fires")
	ss, intent = BrainMachine.step(phantomSpec, ss, 12, 2.61)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 2, "hop 2 fires")
	ss, intent = BrainMachine.step(phantomSpec, ss, 10, 2.77)
	assert(is(ss.phase, "phantomStep") and is(intent.action, "phantomStepHop") and ss.stepsLeft == 1, "hop 3 fires")
	ss, intent = BrainMachine.step(phantomSpec, ss, 5, 2.93)
	assert(is(ss.phase, "windup") and is(ss.stage, "finisherWindup"), "after 3 hops enters ambush strike windup")
	ss, intent = BrainMachine.step(phantomSpec, ss, 5, 3.35)
	assert(
		is(ss.phase, "recover") and is(intent.action, "strike") and is(intent.attackId, "phantomStep"),
		"ambush windup unleashes surprise strike"
	)

	-- Mace ground slam.
	local maceSpec = makeSpec("melee", meleeBase, {
		attacks = { { ref = "slam", priority = 1 } },
	})
	local mc: any = BrainState.initial(0, maceSpec.phases[1])
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 2.0, true)
	assert(
		is(mc.phase, "slamWindup") and is(intent.move, "hold") and is(intent.action, nil),
		"mace enters slamWindup in slamRange"
	)
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 2.4, true)
	assert(is(mc.phase, "slamWindup") and is(intent.action, nil), "mace holds during slamWindup")
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 2.8, true)
	assert(is(mc.phase, "recover") and is(intent.action, "slam"), "mace emits slam action at end of slamWindup")
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 5.0, true)
	assert(is(mc.phase, "chase"), "mace resumes chasing after slam recover")
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 5.1, true)
	assert(is(mc.phase, "chase"), "mace does not re-slam before slamCooldown elapses")
	mc, intent = BrainMachine.step(maceSpec, mc, 11, 9.5, true)
	assert(is(mc.phase, "slamWindup"), "mace slams again once slamCooldown expires")
end

local function testRanged(fx: BrainFixtures.Specs)
	local intent: any
	-- Ranged enemy respects volley stagger gate (`canAttack = false`) without firing.
	local rangedPlain = makeSpec("ranged", {
		locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = { { ref = "rangedFire" } },
	})
	local rHold, rHoldIntent =
		BrainMachine.step(rangedPlain, BrainState.initial(0, rangedPlain.phases[1]), 25, 2, false)
	-- The first shot waits its `initialDelay` (read from the spec: it is a tuning number, not a rule).
	local firstShotAt = rangedPlain.phases[1].attacksById.rangedFire.initialDelay
	assert(
		is(rHoldIntent.action, nil) and rHold.cooldowns.rangedFire == firstShotAt,
		"ranged waits for stagger turn before firing"
	)

	-- Ranged evade backstep leap with >= 5 s cooldown.
	local evadeSpec = fx.evade
	local re: any = BrainState.initial(0, evadeSpec.phases[1])
	re, intent = BrainMachine.step(evadeSpec, re, 9, 1)
	assert(
		is(re.phase, "evade") and is(intent.action, "evade") and is(intent.move, "evade"),
		"ranged leaps back when player gets too close"
	)
	re, intent = BrainMachine.step(evadeSpec, re, 15, 1.2)
	assert(is(re.phase, "evade") and is(intent.move, "evade"), "ranged stays in evade across jump duration")
	re, intent = BrainMachine.step(evadeSpec, re, 15, 1.4)
	assert(is(re.phase, "chase"), "ranged finishes evade leap cleanly")
	-- Timed from the spec's cooldown (counted from the leap's start at t = 1), not a written number.
	local evadeCooldown = evadeSpec.phases[1].attacksById.evade.cooldown
	assert(evadeCooldown >= 5, "evade cooldown keeps the Cazador catchable")
	re, intent = BrainMachine.step(evadeSpec, re, 8, 1 + evadeCooldown * 0.5)
	assert(not is(re.phase, "evade") and is(intent.move, "away"), "ranged respects its evade cooldown")
	re, intent = BrainMachine.step(evadeSpec, re, 8, 1 + evadeCooldown + 0.1)
	assert(is(re.phase, "evade") and is(intent.action, "evade"), "ranged can evade again after cooldown")

	-- Rifle charged rail-beam: charges -> fires beam -> enters recover -> waits cooldown.
	local beamSpec = makeSpec("ranged", {
		locomotion = { mode = "keepAway", keepAway = 28, tooClose = 0.7, chaseBeyond = 1.0 },
		attacks = {
			{ ref = "evade" },
			{ ref = "beam", cooldown = 7.5, maxRange = 55, recover = 1.05 },
			{ ref = "rangedFire" },
		},
	})
	local rb: any = BrainState.initial(0, beamSpec.phases[1])
	rb, intent = BrainMachine.step(beamSpec, rb, 30, 3.2)
	assert(
		is(rb.phase, "beamCharge") and is(intent.action, "beamStart") and is(intent.move, "hold"),
		"rifle starts charging beam"
	)
	rb, intent = BrainMachine.step(beamSpec, rb, 30, 4.0)
	assert(is(rb.phase, "beamCharge") and is(intent.action, nil), "rifle holds during charge")
	rb, intent = BrainMachine.step(beamSpec, rb, 30, 4.7)
	assert(is(rb.phase, "recover") and is(intent.action, "beamFire"), "rifle unleashes devastating beam after charge")

	local fireCooldown = rangedPlain.phases[1].attacksById.rangedFire.cooldown
	local r: any = BrainState.initial(0, rangedPlain.phases[1])
	r, intent = BrainMachine.step(rangedPlain, r, 25, firstShotAt * 0.5)
	assert(is(intent.action, nil), "no shot before the first delay")
	r, intent = BrainMachine.step(rangedPlain, r, 25, firstShotAt)
	assert(is(intent.action, "fire") and is(intent.move, "hold"), "fires from its preferred distance")
	r, intent = BrainMachine.step(rangedPlain, r, 25, firstShotAt + fireCooldown * 0.5)
	assert(is(intent.action, nil), "does not fire again before its cooldown")
	r, intent = BrainMachine.step(rangedPlain, r, 10, 1.5)
	assert(is(intent.move, "away"), "backs off a player who closes in")
	r, intent = BrainMachine.step(rangedPlain, r, 100, 3)
	assert(is(intent.move, "toward") and is(intent.action, nil), "walks in, and does not fire from across the room")
end

local function testExploder(fx: BrainFixtures.Specs)
	local intent: any
	-- Exploder: chases -> fuse -> explode -> spent.
	local exploderSpec = fx.exploder
	local e: any = BrainState.initial(0, exploderSpec.phases[1])
	e, intent = BrainMachine.step(exploderSpec, e, 20, 0)
	assert(is(intent.move, "toward"), "the exploder chases")
	e, intent = BrainMachine.step(exploderSpec, e, 5, 1)
	assert(is(e.phase, "fuse") and is(intent.action, nil), "the fuse lights, it does not go off at once")
	e, intent = BrainMachine.step(exploderSpec, e, 50, 1.5)
	assert(is(intent.action, nil), "a player running away does not put the fuse out, nor set it off early")
	e, intent = BrainMachine.step(exploderSpec, e, 50, 1.8)
	assert(is(intent.action, "explode"), "the fuse runs out")
	e, intent = BrainMachine.step(exploderSpec, e, 1, 5)
	assert(is(intent.action, nil), "it only explodes once")
end

local function testGrabber(fx: BrainFixtures.Specs)
	local intent: any
	-- Grabber (instant grab fallback when activeDuration == 0).
	local instantGrabSpec = makeSpec("grabber", {
		recover = 1.6,
		locomotion = { mode = "chase" },
		attacks = { { ref = "grab", maxRange = 7, activeDuration = 0 } },
	})
	local g: any = BrainState.initial(0, instantGrabSpec.phases[1])
	g, intent = BrainMachine.step(instantGrabSpec, g, 20, 0)
	assert(is(intent.move, "toward") and is(intent.action, nil), "grabber chases from afar")
	g, intent = BrainMachine.step(instantGrabSpec, g, 6, 1)
	assert(is(g.phase, "windup") and is(intent.action, nil), "grabber telegraphs before grabbing")
	g, intent = BrainMachine.step(instantGrabSpec, g, 6, 1.55)
	assert(is(intent.action, "grab") and is(g.phase, "recover"), "grab fires after windup ends")
	g = BrainHooks.enterHolding(g)
	g, intent = BrainMachine.step(instantGrabSpec, g, 1, 2)
	assert(is(g.phase, "holding") and is(intent.move, "hold") and is(intent.action, nil), "holding stays put")
	g = BrainHooks.releaseGrab(g, 1.6, 3)
	assert(is(g.phase, "recover"), "release enters recover")
	g, intent = BrainMachine.step(instantGrabSpec, g, 1, 4.7)
	assert(is(g.phase, "chase"), "grabber resumes chasing after recover")

	-- Grabber lunge & rush: grab beats rush inside grab reach; rush runs on cooldown at mid-range.
	local rusherSpec = fx.rusher
	local gl: any = BrainState.initial(0, rusherSpec.phases[1])
	gl, intent = BrainMachine.step(rusherSpec, gl, 10, 1)
	assert(is(gl.phase, "windup"), "lunge grabber telegraphs first")
	gl, intent = BrainMachine.step(rusherSpec, gl, 10, 1.55)
	assert(
		is(gl.phase, "lunge") and is(intent.action, "grabLunge") and is(intent.move, "lunge"),
		"windup launches lunge"
	)
	gl, intent = BrainMachine.step(rusherSpec, gl, 6, 1.7)
	assert(is(gl.phase, "lunge") and is(intent.action, "grabCheck"), "lunge checks grab contact each frame")
	gl, intent = BrainMachine.step(rusherSpec, gl, 12, 1.85)
	assert(is(gl.phase, "recover") and is(intent.move, "hold"), "missed lunge transitions to recover")

	local ru = BrainState.initial(0, rusherSpec.phases[1])
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 1)
	assert(is(ru.phase, "chase") and is(intent.move, "toward"), "no rush before its first cooldown")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 3)
	assert(
		is(ru.phase, "rushWindup") and is(intent.move, "hold") and is(intent.action, nil),
		"rush telegraphs, it does not charge at once"
	)
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 3.5)
	assert(is(ru.phase, "rushWindup") and is(intent.action, nil), "the rush windup holds still")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 3.7)
	assert(
		is(ru.phase, "rush") and is(intent.move, "rush") and is(intent.action, "rushLaunch"),
		"the windup launches the rush"
	)
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 3.9)
	assert(is(intent.action, "rushCheck"), "the rush checks for contact every frame")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 4.3)
	assert(is(ru.phase, "recover") and is(intent.move, "hold"), "the rush ends in recovery")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 5.5)
	assert(is(ru.phase, "chase"), "recovery ends")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 6)
	assert(is(ru.phase, "chase") and is(intent.move, "toward"), "no second rush inside the cooldown")
	ru, intent = BrainMachine.step(rusherSpec, ru, 25, 9.6)
	assert(is(ru.phase, "rushWindup"), "rushes again once the cooldown has passed")
	local near = BrainState.initial(0, rusherSpec.phases[1])
	near, intent = BrainMachine.step(rusherSpec, near, 10, 5)
	assert(is(near.phase, "windup"), "inside grab reach the grabber grabs rather than rushes")
	local far = BrainState.initial(0, rusherSpec.phases[1])
	far, intent = BrainMachine.step(rusherSpec, far, 50, 5)
	assert(is(far.phase, "chase") and is(intent.move, "toward"), "beyond rush range it walks in")
	local walled = BrainHooks.endRush(BrainState.initial(0, rusherSpec.phases[1]), 1.1, 4)
	assert(is(walled.phase, "recover") and walled.endsAt == 5.1, "a rush stopped by a wall recovers")
end

local function testAreaAndContact()
	local intent: any
	-- Area (Artillero) and Contact (Voltaico).
	local areaSpec = makeSpec("area", {
		recover = 0.75,
		locomotion = { mode = "keepAway", keepAway = 30, tooClose = 0.65, chaseBeyond = 1.15 },
		attacks = { { ref = "areaMortar" } },
	})
	local ar: any = BrainState.initial(0, areaSpec.phases[1])
	ar, intent = BrainMachine.step(areaSpec, ar, 12, 0.5, true)
	assert(is(intent.move, "away") and is(intent.action, nil), "area unit backs off when player closes in")
	ar, intent = BrainMachine.step(areaSpec, ar, 30, 1.5, false)
	assert(is(ar.phase, "chase") and is(intent.action, nil), "area unit respects stagger gate")
	ar, intent = BrainMachine.step(areaSpec, ar, 30, 1.5, true)
	assert(is(ar.phase, "areaWindup") and is(intent.move, "hold"), "area unit winds up mortar launch in range")
	ar, intent = BrainMachine.step(areaSpec, ar, 30, 2.2, true)
	assert(
		is(ar.phase, "recover") and is(intent.action, "areaLaunch"),
		"area unit emits areaLaunch when windup finishes"
	)
	ar, intent = BrainMachine.step(areaSpec, ar, 30, 3.0, true)
	assert(is(ar.phase, "chase"), "area unit exits recover")
	ar, intent = BrainMachine.step(areaSpec, ar, 30, 4.0, true)
	assert(is(ar.phase, "chase"), "area unit waits out areaCooldown before launching again")

	local contactSpec = makeSpec("contact", {
		recover = 0.65,
		locomotion = { mode = "chase" },
		attacks = { { ref = "contactSurge" } },
	})
	local ct: any = BrainState.initial(0, contactSpec.phases[1])
	ct, intent = BrainMachine.step(contactSpec, ct, 30, 2.0, true)
	assert(is(ct.phase, "chase") and is(intent.move, "toward"), "contact unit chases when outside trigger range")
	ct, intent = BrainMachine.step(contactSpec, ct, 14, 2.0, true)
	assert(is(ct.phase, "contactWindup") and is(intent.move, "hold"), "contact unit telegraphs surge windup")
	ct, intent = BrainMachine.step(contactSpec, ct, 14, 2.6, true)
	assert(
		is(ct.phase, "contactActive") and is(intent.move, "contactSurge") and is(intent.action, "contactSurgeStart"),
		"contact unit enters active electric surge"
	)
	ct, intent = BrainMachine.step(contactSpec, ct, 8, 4.0, true)
	assert(
		is(ct.phase, "contactActive") and is(intent.move, "contactSurge") and is(intent.action, nil),
		"contact unit keeps surging during duration"
	)
	ct, intent = BrainMachine.step(contactSpec, ct, 8, 5.5, true)
	assert(is(ct.phase, "recover") and is(intent.move, "hold"), "contact surge ends in recover")
	ct, intent = BrainMachine.step(contactSpec, ct, 8, 6.2, true)
	assert(is(ct.phase, "chase"), "contact unit resumes chasing after recover")
	ct, intent = BrainMachine.step(contactSpec, ct, 8, 7.0, true)
	assert(is(ct.phase, "chase"), "contact unit waits out contactCooldown before surging again")
end

local function testBosses()
	local intent: any
	-- Boss Oh cycles through cone smash, seismic leap, and 360-deg nova cleanly.
	local bossOhSpec = makeSpec("bossOh", {
		isBoss = true,
		recover = 1.2,
		locomotion = { mode = "chase" },
		attacks = { { ref = "bossNova" }, { ref = "bossLeap" }, { ref = "bossCone" } },
	})
	local bo: any = BrainState.initial(0, bossOhSpec.phases[1])
	bo, intent = BrainMachine.step(bossOhSpec, bo, 12, 1.0, true)
	assert(is(bo.phase, "bossConeWindup"), "boss Oh winds up frontal cone smash up close")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 12, 1.9, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossConeSmash"), "boss Oh unleashes cone smash")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 28, 3.2, true)
	assert(is(bo.phase, "chase"), "boss Oh exits recover")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 28, 3.3, true)
	assert(is(bo.phase, "bossLeapWindup"), "boss Oh winds up seismic leap at mid range")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 28, 4.0, true)
	assert(is(bo.phase, "bossLeap") and is(intent.action, "bossLeapLaunch"), "boss Oh launches leap")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 5, 4.8, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossLeapLand"), "boss Oh lands seismic slam")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 20, 6.2, true)
	assert(is(bo.phase, "chase"), "boss Oh exits leap recover")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 20, 6.3, true)
	assert(is(bo.phase, "bossNovaWindup"), "boss Oh winds up 360 nova once cooldown is ready")
	bo, intent = BrainMachine.step(bossOhSpec, bo, 20, 7.4, true)
	assert(is(bo.phase, "recover") and is(intent.action, "bossNovaFire"), "boss Oh fires 360 nova")

	-- Boss My: chained lightning dashes, sweeping laser, blades.
	local mySpec = makeSpec("bossMy", {
		isBoss = true,
		recover = 0.9,
		locomotion = { mode = "chase" },
		attacks = { { ref = "mySweep" }, { ref = "myDash" }, { ref = "myBlades" } },
	})
	local bm: any = BrainState.initial(0, mySpec.phases[1])
	bm, intent = BrainMachine.step(mySpec, bm, 24, 2.0, true)
	assert(is(bm.phase, "myDashWindup"), "boss My winds up lightning dashes")
	bm, intent = BrainMachine.step(mySpec, bm, 24, 2.7, true)
	assert(
		is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 3,
		"boss My launches dash 1 of 3"
	)
	bm, intent = BrainMachine.step(mySpec, bm, 18, 3.0, true)
	assert(is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 2, "boss My chains dash 2")
	bm, intent = BrainMachine.step(mySpec, bm, 18, 3.3, true)
	assert(is(bm.phase, "myDash") and is(intent.action, "myDashLaunch") and bm.stepsLeft == 1, "boss My chains dash 3")
	bm, intent = BrainMachine.step(mySpec, bm, 18, 3.6, true)
	assert(is(bm.phase, "recover"), "boss My recovers after final dash")
	bm, intent = BrainMachine.step(mySpec, bm, 28, 4.7, true)
	assert(is(bm.phase, "chase"), "boss My exits recover")
	bm, intent = BrainMachine.step(mySpec, bm, 28, 4.8, true)
	assert(is(bm.phase, "mySweepWindup"), "boss My winds up sweeping photonic laser")
	bm, intent = BrainMachine.step(mySpec, bm, 28, 5.7, true)
	assert(is(bm.phase, "mySweep") and is(intent.action, "mySweepStart"), "boss My starts laser sweep")

	-- Boss Gon: containment rain, gravity well, dual seismic rings.
	local gonSpec = makeSpec("bossGon", {
		isBoss = true,
		recover = 1.1,
		locomotion = { mode = "chase" },
		attacks = { { ref = "gonGravity" }, { ref = "gonRain" }, { ref = "gonRings" } },
	})
	local bg: any = BrainState.initial(0, gonSpec.phases[1])
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 2.0, true)
	assert(is(bg.phase, "gonRainWindup"), "boss Gon winds up containment rain")
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 2.8, true)
	assert(is(bg.phase, "recover") and is(intent.action, "gonRainFire"), "boss Gon fires containment rain")
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 4.9, true)
	assert(is(bg.phase, "chase"), "boss Gon exits rain recover")
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 5.0, true)
	assert(is(bg.phase, "gonGravityWindup"), "boss Gon winds up gravity well")
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 6.0, true)
	assert(is(bg.phase, "gonGravity") and is(intent.action, "gonGravityStart"), "boss Gon activates gravity well")
	bg, intent = BrainMachine.step(gonSpec, bg, 25, 8.1, true)
	assert(is(bg.phase, "recover") and is(intent.action, "gonGravityEnd"), "boss Gon detonates gravity well")
end

local function testMultiPhaseBoss()
	local intent: any
	-- Multi-phase (3-phase) boss: Phase 1 -> Phase 2 (modify + resetCooldowns) -> Phase 3 (unlock + disable).
	local triBossSpec = makeSpec("triBoss", {
		isBoss = true,
		recover = 1.0,
		locomotion = { mode = "chase" },
		attacks = {
			{ ref = "myDash", steps = 2, cooldown = 8.0, initialDelay = 2.0 },
			{ ref = "bossCone", maxRange = 18 },
			-- Typed so the entries may differ in shape; inferred, the first one fixes the element type.
		} :: { EnemySpecs.AttackEntry },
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
		} :: { [number]: EnemySpecs.BossPhaseDef },
	})
	local tb: any = BrainState.initial(0, triBossSpec.phases[1])
	local shifted: boolean
	tb, shifted = BrainBossPhases.triggerPhaseShift(tb, 2, 1.5, 10.0)
	assert(
		shifted and is(tb.phase, "bossPhaseShift") and tb.bossPhase == 1 and tb.pendingBossPhase == 2,
		"triggerPhaseShift enters bossPhaseShift for Phase 2"
	)
	local _, dupShift = BrainBossPhases.triggerPhaseShift(tb, 2, 1.5, 10.5)
	assert(not dupShift, "triggerPhaseShift rejects overlapping shift")
	tb, intent = BrainMachine.step(triBossSpec, tb, 20, 11.6, true)
	assert(
		is(tb.phase, "chase") and tb.bossPhase == 2 and is(intent.action, "bossPhaseShiftDone"),
		"bossPhaseShift completes into Phase 2"
	)
	assert(tb.cooldowns.myDash == 12.1, "Phase 2 resetCooldowns applied on shift completion")
	-- Trigger myDash in Phase 2 and verify modified steps == 4.
	tb, intent = BrainMachine.step(triBossSpec, tb, 20, 12.2, true)
	assert(is(tb.phase, "myDashWindup"), "Phase 2 starts myDash after resetCooldowns")
	tb, intent = BrainMachine.step(triBossSpec, tb, 20, 12.8, true)
	assert(is(tb.phase, "myDash") and tb.stepsLeft == 4, "Phase 2 myDash runs 4 modified steps")

	-- Shift to Phase 3: unlocks gonRings (with initialDelay=1.0) and disables bossCone.
	tb, shifted = BrainBossPhases.triggerPhaseShift(tb, 3, 1.2, 20.0)
	assert(shifted and tb.pendingBossPhase == 3, "triggerPhaseShift enters bossPhaseShift for Phase 3")
	tb, intent = BrainMachine.step(triBossSpec, tb, 10, 21.3, true)
	assert(tb.bossPhase == 3 and is(intent.action, "bossPhaseShiftDone"), "bossPhaseShift completes into Phase 3")
	assert(tb.cooldowns.gonRings == 22.3, "newly unlocked Phase 3 attack seeded with its initialDelay")
	-- Put myDash on cooldown and stand in melee range (10): disabled bossCone must NOT trigger.
	tb = BrainHooks.delayCooldowns(tb, 30.0)
	tb, intent = BrainMachine.step(triBossSpec, tb, 10, 21.5, true)
	assert(is(tb.phase, "chase") and is(intent.move, "toward"), "disabled bossCone never fires in Phase 3")
	-- Once gonRings cooldown expires, unlocked gonRings fires at priority 1.
	tb, intent = BrainMachine.step(triBossSpec, tb, 30, 30.5, true)
	assert(is(tb.phase, "gonRingsWindup"), "unlocked Phase 3 gonRings fires once ready")
end

function BrainMachine.selfTest()
	local fx = BrainFixtures.specs()
	testMeleeAbilities(fx)
	testRanged(fx)
	testExploder(fx)
	testGrabber(fx)
	testAreaAndContact()
	testBosses()
	testMultiPhaseBoss()
end

return BrainMachine
