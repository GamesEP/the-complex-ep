--!strict
--[[
	Pure enemy specification & multi-phase resolver.

	Compiles a declarative enemy definition (`Config.ENEMY_KINDS[kind]`, optional weapon variant,
	attack entries referencing `Config.ENEMY_ATTACKS`, and optional multi-phase boss definitions)
	into a pre-resolved `ResolvedEnemySpec` with O(1) `attacksById` lookups per phase.

	Resolution and difficulty scaling happen once at spawn time so `Brain.step` and `EnemyService`
	perform zero catalog lookups or table merges per frame.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local DifficultyScaling = require(script.Parent.DifficultyScaling)
local EnemyAnim = require(script.Parent.EnemyAnim)

local EnemySpecs = {}

export type LocomotionSpec = {
	mode: "chase" | "keepAway",
	keepAway: number?,
	tooClose: number?,
	chaseBeyond: number?,
	noTokenMove: ("flank" | "toward" | "hold")?,
}

export type AttackEntry = {
	ref: string?,
	id: string?,
	priority: number?,
	[string]: any,
}

export type BossPhaseDef = {
	hpThreshold: number,
	shiftDuration: number?,
	telegraphColor: Color3?,
	burstColor: Color3?,
	sfx: string?,
	cadenceScale: number?,
	speedScale: number?,
	modifyAttacks: { [string]: { [string]: any } }?,
	unlockAttacks: { AttackEntry }?,
	disableAttacks: { string }?,
	resetCooldowns: { [string]: number }?,
}

export type ResolvedAttack = {
	id: string,
	minRange: number,
	minRangeExclusive: boolean,
	maxRange: number,
	requiresToken: boolean,
	initialDelay: number,
	inline: boolean,
	windup: number,
	activeDuration: number,
	steps: number,
	tickEvery: number,
	finisherWindup: number,
	finisherPhase: string?,
	finisherAction: string?,
	finisherRecoverScale: number,
	recover: number?,
	recoverScale: number,
	endPhase: "recover" | "chase" | "spent",
	cooldown: number,
	minCooldown: number,
	cooldownOn: "start" | "fire" | "end",
	windupPhase: string?,
	activePhase: string?,
	activeMove: string?,
	onWindupStart: string?,
	onFire: string?,
	onTick: string?,
	onStep: string?,
	onEnd: string?,
	fallbackInstantAction: string?,
	hitstunPolicy: "interrupt" | "delayFuse",
	immuneInActive: boolean,
	immuneInFinisher: boolean,
	windupColor: Color3?,
	activeColor: Color3?,
	finisherColor: Color3?,
	windupSfx: string?,
	activeSfx: string?,
	finisherSfx: string?,
	alertInWindup: boolean,
	alertInActive: boolean,
	alertInFinisher: boolean,
	parryable: boolean,
	parryTelegraphInFinisher: boolean,
	warnHud: ("grab" | "parry")?,
	windupPose: string?,
	activePose: string?,
	finisherPose: string?,
	damage: number?,
	impactDamage: number?,
	tickDamage: number?,
	enemyDamage: number?,
	speed: number?,
	projectileSpeed: number?,
	radius: number?,
	height: number?,
	arc: number?,
	stunDuration: number?,
	params: { [string]: any },
	-- Unscaled baseline timings retained so multi-phase cadenceScale stays relative to base.
	_baseWindup: number,
	_baseCooldown: number,
	_baseRecover: number?,
}

export type ResolvedPhaseSpec = {
	phaseIndex: number,
	hpThreshold: number?,
	shiftDuration: number,
	telegraphColor: Color3,
	burstColor: Color3,
	sfx: string,
	speed: number,
	recover: number,
	attacks: { ResolvedAttack },
	attacksById: { [string]: ResolvedAttack },
	resetCooldowns: { [string]: number }?,
}

export type ResolvedEnemySpec = {
	kind: string,
	displayName: string,
	bossTitle: string?,
	isBoss: boolean,
	health: number,
	speed: number,
	size: Vector3,
	color: Color3,
	recover: number,
	hoverHeight: number?,
	grabDamagePerSecond: number?,
	passiveContactRadius: number?,
	passiveContactDamage: number?,
	passiveContactTickEvery: number?,
	locomotion: LocomotionSpec,
	phases: { ResolvedPhaseSpec },
}

local DEFAULT_SHIFT_COLOR = Color3.fromRGB(255, 42, 62)
local DEFAULT_BURST_COLOR = Color3.fromRGB(255, 48, 68)
local DEFAULT_SHIFT_SFX = "bossPhaseShift"

local function shallowMergeParams(base: { [string]: any }?, patch: { [string]: any }?): { [string]: any }
	local out: { [string]: any } = if base then table.clone(base) else {}
	if patch then
		for k, v in pairs(patch) do
			out[k] = v
		end
	end
	return out
end

local function cloneAttack(atk: ResolvedAttack): ResolvedAttack
	local copy = table.clone(atk) :: any
	copy.params = table.clone(atk.params)
	return copy :: ResolvedAttack
end

local function applyAttackPatch(atk: ResolvedAttack, patch: { [string]: any }, keepAway: number?)
	for k, v in pairs(patch) do
		if k == "params" and type(v) == "table" then
			atk.params = shallowMergeParams(atk.params, v)
		elseif k ~= "ref" and k ~= "priority" then
			(atk :: any)[k] = v
		end
	end
	if type(patch.maxRangeKeepAwayFactor) == "number" and keepAway then
		atk.maxRange = keepAway * patch.maxRangeKeepAwayFactor
	end
	if type(patch.windup) == "number" then
		atk._baseWindup = patch.windup
	end
	if type(patch.cooldown) == "number" then
		atk._baseCooldown = patch.cooldown
	end
	if type(patch.recover) == "number" then
		atk._baseRecover = patch.recover
	end
end

function EnemySpecs.resolveAttack(entry: AttackEntry, keepAway: number?, catalog: { [string]: any }?): ResolvedAttack
	local tableCatalog = catalog or Config.ENEMY_ATTACKS
	local template: { [string]: any }? = nil
	if entry.ref then
		template = tableCatalog[entry.ref]
		assert(template ~= nil, `EnemySpecs: unknown attack ref "{entry.ref}"`)
	end

	local merged: { [string]: any } = if template then table.clone(template) else {}
	merged.params = shallowMergeParams(template and template.params, entry.params)
	for k, v in pairs(entry) do
		if k ~= "ref" and k ~= "priority" and k ~= "params" then
			merged[k] = v
		end
	end

	local id = merged.id or entry.ref
	assert(type(id) == "string" and id ~= "", "EnemySpecs: attack entry must define `id` or `ref`")

	local maxRange = merged.maxRange
	if maxRange == nil and type(merged.maxRangeKeepAwayFactor) == "number" then
		maxRange = (keepAway or 28) * merged.maxRangeKeepAwayFactor
	end

	local windup = merged.windup or 0
	local cooldown = merged.cooldown or 0
	local recover = merged.recover

	return {
		id = id,
		minRange = merged.minRange or 0,
		minRangeExclusive = merged.minRangeExclusive == true,
		maxRange = maxRange or math.huge,
		requiresToken = merged.requiresToken == true,
		initialDelay = merged.initialDelay or 0,
		inline = merged.inline == true,
		windup = windup,
		activeDuration = merged.activeDuration or 0,
		steps = math.max(merged.steps or 1, 1),
		tickEvery = merged.tickEvery or 0,
		finisherWindup = merged.finisherWindup or 0,
		finisherPhase = merged.finisherPhase,
		finisherAction = merged.finisherAction,
		finisherRecoverScale = merged.finisherRecoverScale or 1,
		recover = recover,
		recoverScale = merged.recoverScale or 1,
		endPhase = merged.endPhase or "recover",
		cooldown = cooldown,
		minCooldown = merged.minCooldown or 0,
		cooldownOn = merged.cooldownOn or "fire",
		windupPhase = merged.windupPhase,
		activePhase = merged.activePhase,
		activeMove = merged.activeMove,
		onWindupStart = merged.onWindupStart,
		onFire = merged.onFire,
		onTick = merged.onTick,
		onStep = merged.onStep,
		onEnd = merged.onEnd,
		fallbackInstantAction = merged.fallbackInstantAction,
		hitstunPolicy = merged.hitstunPolicy or "interrupt",
		immuneInActive = merged.immuneInActive == true,
		immuneInFinisher = merged.immuneInFinisher == true,
		windupColor = merged.windupColor,
		activeColor = merged.activeColor,
		finisherColor = merged.finisherColor,
		windupSfx = merged.windupSfx,
		activeSfx = merged.activeSfx,
		finisherSfx = merged.finisherSfx,
		alertInWindup = merged.alertInWindup == true,
		alertInActive = merged.alertInActive == true,
		alertInFinisher = merged.alertInFinisher == true,
		parryable = merged.parryable == true,
		parryTelegraphInFinisher = merged.parryTelegraphInFinisher == true,
		warnHud = merged.warnHud,
		windupPose = merged.windupPose,
		activePose = merged.activePose,
		finisherPose = merged.finisherPose,
		damage = merged.damage,
		impactDamage = merged.impactDamage,
		tickDamage = merged.tickDamage,
		enemyDamage = merged.enemyDamage,
		speed = merged.speed,
		projectileSpeed = merged.projectileSpeed,
		radius = merged.radius,
		height = merged.height,
		arc = merged.arc,
		stunDuration = merged.stunDuration,
		params = merged.params,
		_baseWindup = windup,
		_baseCooldown = cooldown,
		_baseRecover = recover,
	}
end

local function indexAttacks(attacks: { ResolvedAttack }): { [string]: ResolvedAttack }
	local byId: { [string]: ResolvedAttack } = {}
	for _, atk in ipairs(attacks) do
		byId[atk.id] = atk
	end
	return byId
end

local function insertWithPriority(attacks: { ResolvedAttack }, atk: ResolvedAttack, priority: number?)
	if priority and priority >= 1 and priority <= #attacks then
		table.insert(attacks, priority, atk)
	else
		table.insert(attacks, atk)
	end
end

local function applyCadenceScale(atk: ResolvedAttack, cadenceScale: number)
	if cadenceScale == 1 then
		return
	end
	atk.windup = atk._baseWindup * cadenceScale
	if atk._baseCooldown > 0 then
		local scaled = atk._baseCooldown * cadenceScale
		atk.cooldown = if atk.minCooldown > 0 then math.max(scaled, atk.minCooldown) else scaled
	end
	if atk._baseRecover ~= nil then
		atk.recover = atk._baseRecover * cadenceScale
	end
end

local function applyVariantOverrides(
	kindName: string,
	baseAttacks: { ResolvedAttack },
	baseHealth: number,
	variantSpec: { [string]: any },
	keepAway: number?,
	catalog: { [string]: any }?
): number
	local health = if type(variantSpec.health) == "number" then variantSpec.health else baseHealth
	if variantSpec.modifyAttacks then
		local byId = indexAttacks(baseAttacks)
		for attackId, patch in pairs(variantSpec.modifyAttacks) do
			local target = byId[attackId]
			assert(target ~= nil, `EnemySpecs: variant for "{kindName}" modifies unknown attack "{attackId}"`)
			applyAttackPatch(target, patch, keepAway)
		end
	end
	if variantSpec.attacks then
		for _, entry in ipairs(variantSpec.attacks) do
			local resolved = EnemySpecs.resolveAttack(entry, keepAway, catalog)
			insertWithPriority(baseAttacks, resolved, entry.priority)
		end
	end
	return health
end

local function resolveBossPhase(
	kindName: string,
	phaseIndex: number,
	pDef: BossPhaseDef,
	prevPhase: ResolvedPhaseSpec,
	baseSpeed: number,
	baseRecover: number,
	prevCadence: number,
	prevSpeedScale: number,
	keepAway: number?,
	catalog: { [string]: any }?
): (ResolvedPhaseSpec, number, number)
	local cadenceScale = if type(pDef.cadenceScale) == "number" then pDef.cadenceScale else prevCadence
	local speedScale = if type(pDef.speedScale) == "number" then pDef.speedScale else prevSpeedScale

	-- Clone previous phase's attacks, filtering out any disabled moves.
	local disabled: { [string]: boolean } = {}
	if pDef.disableAttacks then
		for _, id in ipairs(pDef.disableAttacks) do
			disabled[id] = true
		end
	end

	local nextAttacks: { ResolvedAttack } = {}
	for _, atk in ipairs(prevPhase.attacks) do
		if not disabled[atk.id] then
			local copy = cloneAttack(atk)
			-- Reset scaled timings back to base before applying this phase's cadenceScale.
			copy.windup = copy._baseWindup
			copy.cooldown = copy._baseCooldown
			copy.recover = copy._baseRecover
			table.insert(nextAttacks, copy)
		end
	end

	if pDef.modifyAttacks then
		local byId = indexAttacks(nextAttacks)
		for attackId, patch in pairs(pDef.modifyAttacks) do
			local target = byId[attackId]
			assert(target ~= nil, `EnemySpecs: phase {phaseIndex} of "{kindName}" modifies unknown attack "{attackId}"`)
			applyAttackPatch(target, patch, keepAway)
		end
	end

	if pDef.unlockAttacks then
		for _, entry in ipairs(pDef.unlockAttacks) do
			local resolved = EnemySpecs.resolveAttack(entry, keepAway, catalog)
			insertWithPriority(nextAttacks, resolved, entry.priority)
		end
	end

	for _, atk in ipairs(nextAttacks) do
		applyCadenceScale(atk, cadenceScale)
	end

	local nextPhase: ResolvedPhaseSpec = {
		phaseIndex = phaseIndex,
		hpThreshold = pDef.hpThreshold,
		shiftDuration = pDef.shiftDuration or 1.5,
		telegraphColor = pDef.telegraphColor or DEFAULT_SHIFT_COLOR,
		burstColor = pDef.burstColor or DEFAULT_BURST_COLOR,
		sfx = pDef.sfx or DEFAULT_SHIFT_SFX,
		speed = baseSpeed * speedScale,
		recover = baseRecover * cadenceScale,
		attacks = nextAttacks,
		attacksById = indexAttacks(nextAttacks),
		resetCooldowns = if pDef.resetCooldowns then table.clone(pDef.resetCooldowns) else nil,
	}
	return nextPhase, cadenceScale, speedScale
end

-- Resolves an arbitrary raw enemy spec table (used by both production `resolve` and pure unit tests).
function EnemySpecs.resolveRaw(
	kindName: string,
	rawSpec: { [string]: any },
	variantSpec: { [string]: any }?,
	diffId: string?,
	partySize: number?,
	catalog: { [string]: any }?
): ResolvedEnemySpec
	local locomotion: LocomotionSpec = if rawSpec.locomotion
		then table.clone(rawSpec.locomotion)
		else { mode = "chase" }
	local keepAway = locomotion.keepAway

	local baseAttacks: { ResolvedAttack } = {}
	for _, entry in ipairs(rawSpec.attacks or {}) do
		table.insert(baseAttacks, EnemySpecs.resolveAttack(entry, keepAway, catalog))
	end

	local baseHealth = rawSpec.health or 1
	if variantSpec then
		baseHealth = applyVariantOverrides(kindName, baseAttacks, baseHealth, variantSpec, keepAway, catalog)
	end

	local baseSpeed = rawSpec.speed or 10
	local baseRecover = rawSpec.recover or 0

	local phase1: ResolvedPhaseSpec = {
		phaseIndex = 1,
		hpThreshold = nil,
		shiftDuration = 0,
		telegraphColor = DEFAULT_SHIFT_COLOR,
		burstColor = DEFAULT_BURST_COLOR,
		sfx = DEFAULT_SHIFT_SFX,
		speed = baseSpeed,
		recover = baseRecover,
		attacks = baseAttacks,
		attacksById = indexAttacks(baseAttacks),
		resetCooldowns = nil,
	}

	local resolvedPhases: { ResolvedPhaseSpec } = { phase1 }
	local rawPhases = rawSpec.phases
	if rawPhases then
		local prevPhase = phase1
		local prevCadence = 1
		local prevSpeedScale = 1
		local phaseIndex = 2
		while rawPhases[phaseIndex] do
			local nextPhase, cadenceScale, speedScale = resolveBossPhase(
				kindName,
				phaseIndex,
				rawPhases[phaseIndex],
				prevPhase,
				baseSpeed,
				baseRecover,
				prevCadence,
				prevSpeedScale,
				keepAway,
				catalog
			)
			table.insert(resolvedPhases, nextPhase)
			prevPhase = nextPhase
			prevCadence = cadenceScale
			prevSpeedScale = speedScale
			phaseIndex += 1
		end
	end

	local resolved: ResolvedEnemySpec = {
		kind = kindName,
		displayName = rawSpec.displayName or kindName,
		bossTitle = rawSpec.bossTitle,
		isBoss = rawSpec.isBoss == true,
		health = baseHealth,
		speed = baseSpeed,
		size = rawSpec.size or Vector3.new(4, 5, 4),
		color = rawSpec.color or Color3.fromRGB(200, 60, 60),
		recover = baseRecover,
		hoverHeight = rawSpec.hoverHeight,
		grabDamagePerSecond = rawSpec.grabDamagePerSecond,
		passiveContactRadius = rawSpec.passiveContactRadius,
		passiveContactDamage = rawSpec.passiveContactDamage,
		passiveContactTickEvery = rawSpec.passiveContactTickEvery,
		locomotion = locomotion,
		phases = resolvedPhases,
	}

	if diffId ~= nil or partySize ~= nil then
		return DifficultyScaling.scaleResolvedSpec(resolved, diffId, partySize) :: ResolvedEnemySpec
	end
	return resolved
end

function EnemySpecs.resolve(
	kindName: string,
	variantSpec: { [string]: any }?,
	diffId: string?,
	partySize: number?
): ResolvedEnemySpec
	local rawSpec = Config.ENEMY_KINDS[kindName]
	assert(rawSpec ~= nil, `EnemySpecs: unknown enemy kind "{kindName}"`)
	return EnemySpecs.resolveRaw(kindName, rawSpec, variantSpec, diffId, partySize)
end

-- Returns the resolved attack by id from a phase spec or a ResolvedEnemySpec (defaults to phase 1).
function EnemySpecs.findAttack(specOrPhase: any, attackId: string): ResolvedAttack?
	if not specOrPhase then
		return nil
	end
	if specOrPhase.attacksById then
		return specOrPhase.attacksById[attackId]
	end
	if specOrPhase.phases and specOrPhase.phases[1] then
		return specOrPhase.phases[1].attacksById[attackId]
	end
	return nil
end

-- Returns the limb pose key for an active attack at `stage` (`windup` / `active` / `finisherWindup`).
function EnemySpecs.attackPoseForStage(atk: ResolvedAttack?, stage: string): string?
	if not atk then
		return nil
	end
	if stage == "windup" then
		return atk.windupPose
	elseif stage == "active" then
		return atk.activePose
	elseif stage == "finisherWindup" then
		return atk.finisherPose
	end
	return nil
end

--=============================================================================
-- Self test
--=============================================================================

local function testAttackCatalog()
	-- 1. Every entry in Config.ENEMY_ATTACKS resolves cleanly and references valid SFX & pose keys.
	local attackCount = 0
	for id, def in pairs(Config.ENEMY_ATTACKS) do
		assert(def.id == id, `Config.ENEMY_ATTACKS["{id}"].id must match its key`)
		local resolved = EnemySpecs.resolveAttack({ ref = id }, 28)
		assert(resolved.id == id, `resolved attack id mismatch for "{id}"`)
		assert(resolved.maxRange > 0, `attack "{id}" must have positive maxRange`)
		for _, sfxField in ipairs({ "windupSfx", "activeSfx", "finisherSfx" }) do
			local cue = (resolved :: any)[sfxField]
			if cue ~= nil then
				assert(Config.SFX[cue] ~= nil, `attack "{id}".{sfxField} names unknown Config.SFX cue "{cue}"`)
			end
		end
		for _, poseField in ipairs({ "windupPose", "activePose", "finisherPose" }) do
			local poseKey = (resolved :: any)[poseField]
			if poseKey ~= nil then
				assert(
					EnemyAnim.isValidAttackPose(poseKey),
					`attack "{id}".{poseField} names unknown EnemyAnim pose "{poseKey}"`
				)
			end
		end
		attackCount += 1
	end
	assert(attackCount >= 21, `expected at least 21 attack templates, got {attackCount}`)
end

local function testSyntheticBossPhases()
	-- 2. Variant overrides, params shallow-merge, and 3-phase cumulative escalation + difficulty scaling.
	local attacks: { AttackEntry } = {
		{ ref = "bossNova", cooldown = 10.0 },
		{ ref = "myDash", steps = 3, windup = 0.6, cooldown = 8.0 },
		{ ref = "bossCone", maxRange = 18 },
	}
	local phases: { [number]: BossPhaseDef } = {
		[2] = {
			hpThreshold = 0.60,
			shiftDuration = 1.5,
			cadenceScale = 0.75,
			modifyAttacks = {
				myDash = { steps = 4 },
				bossNova = { params = { waves = 3 } },
			},
			resetCooldowns = { myDash = 0.5 },
		},
		[3] = {
			hpThreshold = 0.25,
			shiftDuration = 1.8,
			cadenceScale = 0.60,
			speedScale = 1.20,
			unlockAttacks = {
				{ ref = "gonRings", priority = 1, initialDelay = 1.0, damage = 25 },
			},
			disableAttacks = { "bossCone" },
		},
	}
	local syntheticBoss: { [string]: any } = {
		displayName = "TestBoss",
		isBoss = true,
		health = 1000,
		speed = 15,
		recover = 1.0,
		size = Vector3.new(6, 10, 6),
		color = Color3.fromRGB(200, 40, 40),
		locomotion = { mode = "chase" },
		attacks = attacks,
		phases = phases,
	}

	local normalSpec = EnemySpecs.resolveRaw("testBoss", syntheticBoss, nil, "normal", 1)
	assert(#normalSpec.phases == 3, "synthetic boss resolves 3 phases")

	local p1 = normalSpec.phases[1]
	local p2 = normalSpec.phases[2]
	local p3 = normalSpec.phases[3]

	assert(#p1.attacks == 3 and p1.attacksById.myDash.steps == 3, "phase 1 has base dash count")
	assert(
		p1.attacksById.bossNova.params.waves == 2 and p1.attacksById.bossNova.params.orbCount == 10,
		"phase 1 keeps base nova params"
	)

	assert(p2.attacksById.myDash.steps == 4, "phase 2 modifies myDash steps")
	assert(math.abs(p2.attacksById.myDash.windup - 0.45) < 1e-6, "phase 2 scales windup by 0.75")
	assert(math.abs(p2.recover - 0.75) < 1e-6, "phase 2 scales recover by 0.75")
	assert(
		p2.attacksById.bossNova.params.waves == 3 and p2.attacksById.bossNova.params.orbCount == 10,
		"phase 2 deep-merges params without wiping sibling keys"
	)

	assert(p3.attacks[1].id == "gonRings", "phase 3 inserts unlocked attack at priority 1")
	assert(p3.attacksById.bossCone == nil, "phase 3 disables bossCone")
	assert(p3.attacksById.myDash.steps == 4, "phase 3 inherits phase 2 attack modifications cumulatively")
	assert(
		math.abs(p3.attacksById.myDash.windup - 0.36) < 1e-6,
		"phase 3 cadenceScale applies to base (0.60), not compounded"
	)
	assert(math.abs(p3.speed - 18) < 1e-6, "phase 3 scales movement speed by 1.20")

	-- Difficulty scaling scales health, speeds, and every phase's unlocked/modified damage without mutating templates.
	local deadSpec = EnemySpecs.resolveRaw("testBoss", syntheticBoss, nil, "deadzone", 4)
	assert(deadSpec.health > normalSpec.health, "deadzone + 4p co-op scales boss HP")
	assert(
		(deadSpec.phases[3].attacksById.gonRings.damage or 0) > 25,
		"deadzone scales newly unlocked Phase 3 attack damage"
	)
	assert(
		(deadSpec.phases[2].attacksById.myDash.speed or 0) > (p2.attacksById.myDash.speed or 0),
		"deadzone scales dash speed uniformly"
	)
	assert(Config.ENEMY_ATTACKS.bossNova.params.waves == 2, "resolve never mutates Config.ENEMY_ATTACKS")
end

local function testEnemyKindsCatalog()
	-- 3. Validate every real enemy kind, weapon variant, phase threshold, and difficulty tier in Config.ENEMY_KINDS.
	local kindCount = 0
	for kindName, rawSpec in pairs(Config.ENEMY_KINDS) do
		kindCount += 1
		local variantsToCheck: { any } = if rawSpec.variants and #rawSpec.variants > 0
			then rawSpec.variants
			else { false }
		for _, variant in ipairs(variantsToCheck) do
			local variantArg = if variant then variant else nil
			for _, diffId in ipairs(Config.DIFFICULTY_ORDER) do
				local spec = EnemySpecs.resolve(kindName, variantArg, diffId, 4)
				assert(#spec.phases >= 1, `{kindName} must resolve at least 1 phase`)
				local prevThreshold = 1.0
				for idx, phase in ipairs(spec.phases) do
					assert(#phase.attacks >= 1, `{kindName} phase {idx} must have at least 1 attack`)
					if idx >= 2 then
						local thr = phase.hpThreshold
						assert(
							type(thr) == "number" and thr > 0 and thr < prevThreshold,
							`{kindName} phase {idx} hpThreshold must strictly descend inside (0, 1)`
						)
						prevThreshold = thr
					end
					-- Ensure no duplicate attack IDs within a phase and every resetCooldowns key exists.
					local seen: { [string]: boolean } = {}
					for _, atk in ipairs(phase.attacks) do
						assert(not seen[atk.id], `{kindName} phase {idx} has duplicate attack id "{atk.id}"`)
						seen[atk.id] = true
					end
					if phase.resetCooldowns then
						for resetId in pairs(phase.resetCooldowns) do
							assert(
								phase.attacksById[resetId] ~= nil,
								`{kindName} phase {idx} resetCooldowns references unknown attack "{resetId}"`
							)
						end
					end
				end
			end
		end
	end
	assert(kindCount >= 10, `expected at least 10 enemy kinds in Config.ENEMY_KINDS, got {kindCount}`)

	-- Spot-check Boss OhMyGon's resolved Phase 2 escalations from Config.ENEMY_KINDS.
	local omg = EnemySpecs.resolve("bossOhMyGon", nil, "normal", 1)
	assert(#omg.phases == 2, "bossOhMyGon resolves 2 phases")
	local omgP2 = omg.phases[2]
	assert(omgP2.attacksById.myDash.steps == 4, "OhMyGon Phase 2 escalates myDash to 4 steps")
	assert(omgP2.attacksById.bossNova.params.waves == 3, "OhMyGon Phase 2 escalates bossNova to 3 waves")
	assert(omgP2.attacksById.myBlades.params.count == 6, "OhMyGon Phase 2 escalates myBlades to 6 blades")
	assert(omgP2.attacksById.gonRain.params.count == 5, "OhMyGon Phase 2 escalates gonRain to 5 zones")
	assert(omgP2.attacksById.gonRings.params.count == 3, "OhMyGon Phase 2 escalates gonRings to 3 rings")
end

-- CD-03: gold is reserved. A parryable attack telegraphs its parry moment in the parry gold;
-- nothing else telegraphs anything gold-ish, or the colour stops meaning "parry this".
local function isGoldish(c: Color3?): boolean
	if c == nil then
		return false
	end
	local r, g, b = c.R * 255, c.G * 255, c.B * 255
	return r > 190 and g > 140 and b < 130
end

local function testTelegraphPalette()
	local parryGold = Config.TELEGRAPH_PARRY_COLOR
	assert(isGoldish(parryGold) and not isGoldish(Config.TELEGRAPH_DODGE_COLOR), "the reserved pair reads apart")
	local parryable = 0
	for id, atk in pairs(Config.ENEMY_ATTACKS) do
		if atk.parryable == true then
			parryable += 1
			local moment = if atk.finisherAction then atk.finisherColor else atk.windupColor
			assert(moment == parryGold, `{id} is parryable: its parry moment must telegraph in parry gold`)
		else
			for _, key in ipairs({ "windupColor", "activeColor", "finisherColor" }) do
				assert(not isGoldish(atk[key]), `{id}.{key} is gold-ish but {id} cannot be parried`)
			end
		end
	end
	assert(parryable >= 10, "the parryable set is marked")
end

function EnemySpecs.selfTest()
	testAttackCatalog()
	testTelegraphPalette()
	testSyntheticBossPhases()
	testEnemyKindsCatalog()
end

return EnemySpecs
