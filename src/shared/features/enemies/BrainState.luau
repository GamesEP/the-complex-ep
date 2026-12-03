--!strict
--[[
	The vocabulary of `Brain`: the `State` record an enemy carries between frames, the `Intent` it
	hands EnemyService each frame, and the two constructors every transition is written in. The
	types are re-exported from `Brain`, which is the name the rest of the game uses.
]]

local EnemySpecs = require(script.Parent.EnemySpecs)

local BrainState = {}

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
	| "preacherChannel"
	| "preacherFlashWindup"
	| "gargoyleDiveWindup"
	| "gargoyleDive"
	| "jailerChainWindup"
	| "inquisitorVanish"
	| "inquisitorBlink"
	| "colossusStompWindup"
	| "dualCrossWindup"
	| "frostBreathWindup"
	| "frostBreathActive"
	| "iceWallWindup"
	| "frostNovaWindup"
	| "necroSummonWindup"
	| "boneLinkChannel"
	| "spectralStep"
	| "miasmaSprayWindup"
	| "miasmaSprayActive"
	| "sporeCloudWindup"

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
	| "gargoyleDive"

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
	| "preacherBuff"
	| "preacherFlash"
	| "gargoyleDiveLaunch"
	| "gargoyleDiveImpact"
	| "jailerChainThrow"
	| "inquisitorBlink"
	| "inquisitorFlurry"
	| "houndBite"
	| "colossusStomp"
	| "dualCrossSlash"
	| "shotgunButt"
	| "frostBreathStart"
	| "frostBreathTick"
	| "iceWallRaise"
	| "frostNovaBurst"
	| "necroSummon"
	| "necroBoltFire"
	| "boneLinkCast"
	| "spectralStepBlink"
	| "miasmaSprayStart"
	| "miasmaSprayTick"
	| "sporeCloudRelease"

export type Intent = {
	move: MoveMode,
	action: ActionName?,
	attackId: string?,
}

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

function BrainState.initial(now: number, phaseSpec: EnemySpecs.ResolvedPhaseSpec?, bossPhase: number?): State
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

function BrainState.withStampedCooldown(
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

-- Every transition builds a fresh State; nothing in Brain mutates one in place.
function BrainState.set(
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

return BrainState
