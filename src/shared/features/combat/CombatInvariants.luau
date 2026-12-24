--!strict
--[[
	Cross-config and client/server combat invariants verified both offline (`make test`) and at
	Studio startup (`SelfTests.run`). Catches silent timing drift across Config/Combat,
	Config/Animations, CombatAnim curves, Net/Contract rate limits, and shared action guards.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Contract = require(script.Parent.Parent.Parent.core.Net.Contract)
local CombatAnim = require(script.Parent.CombatAnim)
local CombatState = require(script.Parent.CombatState)
local PermanentStats = require(script.Parent.Parent.progression.PermanentStats)
local Progression = require(script.Parent.Parent.progression.Progression)

local CombatInvariants = {}

local MIN_RATE_HEADROOM = 1.25
local PEAK_CANCEL_TOLERANCE = 0.016 -- <= 1 frame at 60 Hz

type ActionTiming = {
	animKey: string,
	startup: number,
	active: number,
	motionDuration: number?,
}

local ACTION_TIMINGS: { [string]: ActionTiming } = {
	attackLight = {
		animKey = "attack",
		startup = Config.ATTACK_STARTUP_SECONDS,
		active = Config.ATTACK_ACTIVE_SECONDS,
	},
	attackFinisher = {
		animKey = "attackHeavy",
		startup = Config.ATTACK_FINISHER_STARTUP_SECONDS,
		active = Config.ATTACK_FINISHER_ACTIVE_SECONDS,
	},
	heavyAttack = {
		animKey = "heavyAttack",
		startup = Config.HEAVY_ATTACK_STARTUP_SECONDS,
		active = Config.HEAVY_ATTACK_ACTIVE_SECONDS,
	},
	spin = { animKey = "spin", startup = 0, active = Config.SPIN_ACTIVE_SECONDS },
	stinger = {
		animKey = "stinger",
		startup = 0,
		active = Config.STINGER_ACTIVE_SECONDS,
		motionDuration = Config.STINGER_DURATION,
	},
	dash = {
		animKey = "dash",
		startup = 0,
		active = Config.DASH_DURATION,
		motionDuration = Config.DASH_DURATION,
	},
}

local function checkPhaseOrderingAndPeaks()
	for label, timing in pairs(ACTION_TIMINGS) do
		local spec = Config.ANIMATIONS[timing.animKey]
		assert(spec ~= nil, `missing Config.ANIMATIONS.{timing.animKey} for {label}`)
		assert(timing.startup >= 0 and timing.active >= 0, `{label}: negative startup/active`)
		assert(
			timing.startup + timing.active <= spec.cancelAt + 1e-6,
			`{label}: startup ({timing.startup}) + active ({timing.active}) exceeds cancelAt ({spec.cancelAt})`
		)
		assert(
			spec.cancelAt < spec.duration,
			`{label}: cancelAt ({spec.cancelAt}) must be < duration ({spec.duration})`
		)
		if timing.motionDuration then
			assert(
				timing.motionDuration <= spec.cancelAt + 1e-6,
				`{label}: motionDuration ({timing.motionDuration}) outlasts cancelAt ({spec.cancelAt})`
			)
		end
	end

	assert(
		math.abs(Config.ATTACK_INTERVAL - Config.ANIMATIONS.attack.cancelAt) < 1e-6,
		"ATTACK_INTERVAL must match Config.ANIMATIONS.attack.cancelAt"
	)
	assert(
		math.abs(Config.ATTACK_FINISHER_INTERVAL - Config.ANIMATIONS.attackHeavy.cancelAt) < 1e-6,
		"ATTACK_FINISHER_INTERVAL must match Config.ANIMATIONS.attackHeavy.cancelAt"
	)
	assert(
		math.abs(Config.PARRY_COUNTER_CANCEL_AT - Config.ANIMATIONS.parry.cancelAt) < 1e-6,
		"PARRY_COUNTER_CANCEL_AT must match Config.ANIMATIONS.parry.cancelAt"
	)

	-- Visual impact peak must complete at or before cancelAt (+1 frame tolerance) so canceling on
	-- frame 1 of recovery never truncates the action's visual apex.
	for animKey, peakU in pairs(CombatAnim.IMPACT_PEAK_U) do
		local spec = Config.ANIMATIONS[animKey]
		assert(spec ~= nil, `IMPACT_PEAK_U names unknown animation "{animKey}"`)
		local peakSeconds = peakU * spec.duration
		assert(
			peakSeconds <= spec.cancelAt + PEAK_CANCEL_TOLERANCE,
			`{animKey}: visual impact peak ({string.format("%.3f", peakSeconds)}s) lags cancelAt ({spec.cancelAt}s)`
		)
	end
end

-- What owning every node of the tree adds to `stat`.
local function fullTree(stat: string): number
	local ids: { [string]: boolean } = {}
	for _, node in ipairs(Config.TREE_NODES) do
		ids[node.id] = true
	end
	return PermanentStats.from(Progression.encodeIds(ids), nil)[stat]
end

local function checkContractRateHeadroom()
	local function assertHeadroom(remoteName: string, fastestCallsPerSec: number)
		local entry = Contract.remotes[remoteName]
		assert(entry ~= nil, `missing Contract.remotes.{remoteName}`)
		if entry.rate == "custom" then
			return
		end
		local rate = entry.rate :: number
		local ratio = rate / fastestCallsPerSec
		assert(
			ratio >= MIN_RATE_HEADROOM,
			`Contract.remotes.{remoteName}.rate ({rate}/s) has < {MIN_RATE_HEADROOM}x headroom over legal cadence ({string.format(
				"%.2f",
				fastestCallsPerSec
			)}/s, ratio={string.format("%.2f", ratio)}x)`
		)
	end

	assertHeadroom("Attack", 1 / (Config.ATTACK_INTERVAL * Config.ATTACK_TOLERANCE))
	assertHeadroom("Dash", 1 / (Config.DASH_DURATION * 0.72))
	local fastestBlock = CombatState.blockCooldown(Config.BLOCK_COOLDOWN, fullTree("blockCooldown"))
	assert(fastestBlock < Config.BLOCK_COOLDOWN, "the full tree shortens the block cooldown")
	assertHeadroom("Block", 2 / math.max(fastestBlock - Config.COOLDOWN_SLACK, 0.20))
	assertHeadroom("HeavyCharge", 2 / Config.HEAVY_CHARGE_DELAY)
	local maxAbilityCadence = 1 / math.max(Config.ABILITY_MIN_COOLDOWN - Config.COOLDOWN_SLACK, 0.25)
	assertHeadroom("Spin", maxAbilityCadence)
	assertHeadroom("Stinger", maxAbilityCadence)
	assertHeadroom("UseAbility", maxAbilityCadence)
end

local function checkActionGuard(act: CombatState.ActionKind, snap: CombatState.GuardSnapshot, hardLocked: boolean)
	local allowed = CombatState.canPerformAction(act, snap)
	if hardLocked then
		assert(not allowed, `{act} must be refused under CC/pause/downed/OverDriveCharging`)
	elseif snap.blocking == true then
		if act == "dash" then
			assert(allowed, "Dash must cancel active Guard")
		else
			assert(not allowed, `{act} must be refused while Blocking`)
		end
	else
		assert(allowed, `{act} must be allowed when clear`)
	end
end

local function checkGuardSymmetryMatrix()
	-- Exhaustive 7-boolean hypercube (2^7 = 128 states): verifies every CC/channel/guard rule.
	for mask = 0, 127 do
		local snap: CombatState.GuardSnapshot = {
			paused = bit32.band(mask, 1) ~= 0,
			downed = bit32.band(mask, 2) ~= 0,
			grabbed = bit32.band(mask, 4) ~= 0,
			stunned = bit32.band(mask, 8) ~= 0,
			knockback = bit32.band(mask, 16) ~= 0,
			blocking = bit32.band(mask, 32) ~= 0,
			overDriveCharging = bit32.band(mask, 64) ~= 0,
		}
		local hardLocked = snap.paused == true
			or snap.downed == true
			or snap.grabbed == true
			or snap.stunned == true
			or snap.knockback == true
			or snap.overDriveCharging == true
		checkActionGuard("attack", snap, hardLocked)
		checkActionGuard("heavyCharge", snap, hardLocked)
		checkActionGuard("heavyAttack", snap, hardLocked)
		checkActionGuard("ability", snap, hardLocked)
		checkActionGuard("dash", snap, hardLocked)
		checkActionGuard("blockStart", snap, hardLocked)
	end

	assert(CombatState.blockCooldown(Config.BLOCK_COOLDOWN, 0) == Config.BLOCK_COOLDOWN, "normal block cooldown")
	assert(CombatState.blockCooldown(1, 0.1) == 0.9, "a reduction takes its fraction off the block cooldown")
	assert(CombatState.blockCooldown(Config.BLOCK_COOLDOWN, 0, true) == 0, "DebugNoCooldowns zeroes block cooldown")
end

function CombatInvariants.selfTest()
	checkPhaseOrderingAndPeaks()
	checkContractRateHeadroom()
	checkGuardSymmetryMatrix()
end

return CombatInvariants
