--!strict
--[[
	Pure combat defense rules: Dash i-frames, Parry window, Guard block reduction, and the 50%
	Defense map buff — plus effective WalkSpeed when combining speed buff with blocking slowdown.

	Pure so `make test` asserts damage priority (`invulnerable > parry > block > hit`) and
	stacking math without needing Studio. See docs/combat.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Defense = {}

export type HitOutcome = "invulnerable" | "parry" | "block" | "hit"

export type HitContext = {
	now: number,
	invulnerableUntil: any,
	reviveImmuneUntil: any?,
	blocking: boolean,
	parryUntil: any,
	defenseBuffUntil: any,
	armorShredUntil: any?,
	armorShredFactor: number?,
	guardBreakMultiplier: number?,
	canDodge: boolean?,
	canBlock: boolean?,
	canParry: boolean?,
	blockReduction: number,
	defenseReduction: number,
}

export type WalkSpeedContext = {
	baseSpeed: number,
	now: number,
	speedBuffUntil: any,
	speedMultiplier: number,
	blocking: boolean,
	blockMultiplier: number,
	grabbed: boolean,
	charging: boolean?,
	chargeMultiplier: number?,
	stunned: boolean?,
	attackLocked: boolean?,
	frostStacks: any?,
	frostUntil: any?,
	slowUntil: any?,
	slowFactor: number?,
}

-- What stops every part of an attack from reaching a player: the Dash's i-frames, unless the attack
-- `canDodge = false`, or the moment after a revive, which has no exception. An attack swallowed by both
-- is a dodge, so a Dash keeps its reward.
function Defense.immunity(
	now: number,
	invulnerableUntil: any,
	reviveImmuneUntil: any,
	canDodge: boolean?
): "dodge" | "revive" | nil
	if canDodge ~= false and type(invulnerableUntil) == "number" and now < invulnerableUntil then
		return "dodge"
	end
	if type(reviveImmuneUntil) == "number" and now < reviveImmuneUntil then
		return "revive"
	end
	return nil
end

-- Resolves incoming damage against Dash i-frames, Parry window, Block guard (with optional
-- guard-break multiplier for Mace `Rompeguardias`), Defense buff, and Armor-Shred debuff.
function Defense.resolveHit(rawDamage: number, ctx: HitContext): (number, HitOutcome)
	if rawDamage <= 0 then
		return 0, "hit"
	end
	if Defense.immunity(ctx.now, ctx.invulnerableUntil, ctx.reviveImmuneUntil, ctx.canDodge) then
		return 0, "invulnerable"
	end

	local canParry = if ctx.canParry ~= nil then ctx.canParry else true
	if canParry and ctx.blocking and type(ctx.parryUntil) == "number" and ctx.now < ctx.parryUntil then
		return 0, "parry"
	end

	local defenseFactor = 1
	if type(ctx.defenseBuffUntil) == "number" and ctx.now < ctx.defenseBuffUntil then
		defenseFactor = math.clamp(1 - ctx.defenseReduction, 0, 1)
	end
	if type(ctx.armorShredUntil) == "number" and ctx.now < ctx.armorShredUntil then
		local shred = math.clamp(ctx.armorShredFactor or 0, 0, 0.75)
		defenseFactor *= (1 + shred)
	end

	local canBlock = if ctx.canBlock ~= nil then ctx.canBlock else true
	if canBlock and ctx.blocking then
		local blockFactor = math.clamp((1 - ctx.blockReduction) * (ctx.guardBreakMultiplier or 1), 0, 1)
		return rawDamage * blockFactor * defenseFactor, "block"
	end

	return rawDamage * defenseFactor, "hit"
end

-- A hit that the Dash's i-frames swallowed is a perfect dodge when it landed within
-- `PERFECT_DODGE_WINDOW` + `extraWindow` (the skill tree's part) of the Dash starting, and only the
-- first such hit of a Dash counts.
function Defense.isPerfectDodge(
	dashStartedAt: number?,
	hitAt: number,
	alreadyAwarded: boolean,
	extraWindow: number
): boolean
	if alreadyAwarded or type(dashStartedAt) ~= "number" then
		return false
	end
	local since = hitAt - dashStartedAt
	-- A hair of slack so a hit exactly on the edge is not lost to float rounding.
	return since >= 0 and since <= Config.PERFECT_DODGE_WINDOW + extraWindow + 1e-6
end

-- Attack-speed multiplier from active Escarcha (Frost) stacks. Shared by CombatService and client input.
function Defense.attackSpeedMultiplier(frostStacks: any, frostUntil: any, now: number): number
	if type(frostUntil) ~= "number" or now >= frostUntil then
		return 1
	end
	local stacks = if type(frostStacks) == "number"
		then math.clamp(math.floor(frostStacks), 0, Config.FROST_MAX_STACKS)
		else 0
	if stacks <= 0 then
		return 1
	end
	return math.clamp(1 - stacks * Config.FROST_ATTACK_SLOW_PER_STACK, 0.45, 1)
end

-- Computes WalkSpeed combining base speed, speed buff, blocking/charge slowdowns, Frost stacks,
-- Jailer Shackle slow, grab lock, seismic stun lock, and active attack/ability lock.
function Defense.walkSpeed(ctx: WalkSpeedContext): number
	if ctx.grabbed or ctx.stunned or ctx.attackLocked then
		return 0
	end
	local speed = ctx.baseSpeed
	if type(ctx.speedBuffUntil) == "number" and ctx.now < ctx.speedBuffUntil then
		speed *= ctx.speedMultiplier
	end
	if ctx.blocking then
		speed *= ctx.blockMultiplier
	elseif ctx.charging then
		speed *= (ctx.chargeMultiplier or 1)
	end
	local debuffSlow = 0
	if type(ctx.frostUntil) == "number" and ctx.now < ctx.frostUntil and type(ctx.frostStacks) == "number" then
		local stacks = math.clamp(math.floor(ctx.frostStacks), 0, Config.FROST_MAX_STACKS)
		debuffSlow += stacks * Config.FROST_MOVE_SLOW_PER_STACK
	end
	if type(ctx.slowUntil) == "number" and ctx.now < ctx.slowUntil then
		debuffSlow += math.clamp(ctx.slowFactor or 0, 0, 0.65)
	end
	if debuffSlow > 0 then
		speed *= math.clamp(1 - debuffSlow, 0.35, 1)
	end
	return speed
end

--=============================================================================
-- Self test
--=============================================================================

local function testGuardAndBuffHits(base: HitContext)
	-- Normal unmitigated hit.
	local hitDmg, hitOut = Defense.resolveHit(20, base)
	assert(hitDmg == 20 and hitOut == "hit", "unmitigated hit takes full damage")

	-- Dash i-frames beat everything.
	local dashCtx = table.clone(base)
	dashCtx.invulnerableUntil = 10.2
	dashCtx.blocking = true
	dashCtx.parryUntil = 10.2
	local dashDmg, dashOut = Defense.resolveHit(20, dashCtx)
	assert(dashDmg == 0 and dashOut == "invulnerable", "dash i-frames take priority and deal 0")

	-- Perfect Parry negates 100% damage.
	local parryCtx = table.clone(base)
	parryCtx.blocking = true
	parryCtx.parryUntil = 10.2
	local parryDmg, parryOut = Defense.resolveHit(20, parryCtx)
	assert(parryDmg == 0 and parryOut == "parry", "parry inside PARRY_WINDOW deals 0")

	-- Normal Block (after Parry window) cuts damage by BLOCK_DAMAGE_REDUCTION (70%).
	local blockCtx = table.clone(base)
	blockCtx.blocking = true
	blockCtx.parryUntil = 9.5
	local blockDmg, blockOut = Defense.resolveHit(20, blockCtx)
	assert(
		math.abs(blockDmg - 20 * (1 - Config.BLOCK_DAMAGE_REDUCTION)) < 1e-6 and blockOut == "block",
		"block reduces damage by 70%"
	)

	-- 50% Defense buff halves unblocked damage and stacks with Block.
	local defCtx = table.clone(base)
	defCtx.defenseBuffUntil = 20
	local defDmg, defOut = Defense.resolveHit(20, defCtx)
	assert(math.abs(defDmg - 10) < 1e-6 and defOut == "hit", "50% defense buff halves damage")

	local bothCtx = table.clone(blockCtx)
	bothCtx.defenseBuffUntil = 20
	local bothDmg, bothOut = Defense.resolveHit(20, bothCtx)
	assert(
		math.abs(bothDmg - 20 * (1 - Config.BLOCK_DAMAGE_REDUCTION) * 0.5) < 1e-6 and bothOut == "block",
		"defense buff stacks with block"
	)
end

local function testSpecialHits(base: HitContext)
	-- Unblockable grab drain still benefits from the 50% Defense buff.
	local grabCtx = table.clone(base)
	grabCtx.defenseBuffUntil = 20
	grabCtx.blocking = true
	grabCtx.parryUntil = 11
	grabCtx.canBlock = false
	grabCtx.canParry = false
	local grabDmg, grabOut = Defense.resolveHit(8, grabCtx)
	assert(
		math.abs(grabDmg - 4) < 1e-6 and grabOut == "hit",
		"unblockable drain ignores guard but keeps 50% defense buff"
	)

	-- Parry-only Paso Fantasma strike: bypasses Dash i-frames and passive Block, countered only by Parry.
	local phantomDashCtx = table.clone(base)
	phantomDashCtx.invulnerableUntil = 10.5
	phantomDashCtx.canDodge = false
	phantomDashCtx.canBlock = false
	phantomDashCtx.canParry = true
	local pDashDmg, pDashOut = Defense.resolveHit(15, phantomDashCtx)
	assert(pDashDmg == 15 and pDashOut == "hit", "parry-only strike bypasses dash i-frames")

	local phantomBlockCtx = table.clone(phantomDashCtx)
	phantomBlockCtx.blocking = true
	phantomBlockCtx.parryUntil = 9.5
	local pBlockDmg, pBlockOut = Defense.resolveHit(15, phantomBlockCtx)
	assert(pBlockDmg == 15 and pBlockOut == "hit", "parry-only strike bypasses passive block outside parry window")

	local phantomParryCtx = table.clone(phantomDashCtx)
	phantomParryCtx.blocking = true
	phantomParryCtx.parryUntil = 10.2
	local pParryDmg, pParryOut = Defense.resolveHit(15, phantomParryCtx)
	assert(pParryDmg == 0 and pParryOut == "parry", "parry negates parry-only strike completely")

	-- Getting up from a revive: nothing reaches the player, and the finisher is no exception.
	local revivedCtx = table.clone(phantomDashCtx)
	revivedCtx.reviveImmuneUntil = 10.5
	local revivedDmg, revivedOut = Defense.resolveHit(15, revivedCtx)
	assert(revivedDmg == 0 and revivedOut == "invulnerable", "the finisher does not hit a player just revived")
	revivedCtx.reviveImmuneUntil = 10
	assert(Defense.resolveHit(15, revivedCtx) == 15, "until the immunity ends")
end

local function testImmunity()
	assert(Defense.immunity(10, 10.2, nil, true) == "dodge", "i-frames")
	assert(Defense.immunity(10, 10.2, nil, false) == nil, "an attack that cannot be dodged ignores i-frames")
	assert(Defense.immunity(10, nil, 10.2, false) == "revive", "but not a revive's immunity")
	assert(Defense.immunity(10, 10.2, 10.2, true) == "dodge", "a Dash during it still counts as a dodge")
	assert(Defense.immunity(10, 10, 10, true) == nil, "both over")
	assert(Defense.immunity(10, nil, nil, true) == nil, "neither")
end

local function testWalkSpeed()
	-- WalkSpeed combinations.
	local baseWalk: WalkSpeedContext = {
		baseSpeed = 26,
		now = 10,
		speedBuffUntil = 0,
		speedMultiplier = 1.35,
		blocking = false,
		blockMultiplier = 0.55,
		grabbed = false,
	}

	local grabbedWalk = table.clone(baseWalk)
	grabbedWalk.grabbed = true
	assert(Defense.walkSpeed(grabbedWalk) == 0, "grabbed player has 0 WalkSpeed")

	local stunnedWalk = table.clone(baseWalk)
	stunnedWalk.speedBuffUntil = 20
	stunnedWalk.charging = false
	stunnedWalk.chargeMultiplier = 1
	stunnedWalk.stunned = true
	assert(Defense.walkSpeed(stunnedWalk) == 0, "stunned player has 0 WalkSpeed")

	local blockingWalk = table.clone(baseWalk)
	blockingWalk.blocking = true
	assert(math.abs(Defense.walkSpeed(blockingWalk) - 26 * 0.55) < 1e-6, "blocking slows WalkSpeed")

	local buffedBlockingWalk = table.clone(blockingWalk)
	buffedBlockingWalk.speedBuffUntil = 20
	assert(math.abs(Defense.walkSpeed(buffedBlockingWalk) - 26 * 1.35 * 0.55) < 1e-6, "speed buff stacks with blocking")

	local chargingWalk = table.clone(baseWalk)
	chargingWalk.charging = true
	chargingWalk.chargeMultiplier = 0.6
	assert(math.abs(Defense.walkSpeed(chargingWalk) - 26 * 0.6) < 1e-6, "charging heavy attack slows WalkSpeed")

	local attackLockedWalk = table.clone(baseWalk)
	attackLockedWalk.speedBuffUntil = 20
	attackLockedWalk.charging = false
	attackLockedWalk.chargeMultiplier = 1
	attackLockedWalk.stunned = false
	attackLockedWalk.attackLocked = true
	assert(Defense.walkSpeed(attackLockedWalk) == 0, "attack-locked player has 0 WalkSpeed regardless of speed buff")

	-- Frost stacks & Jailer shackle slow stack cleanly and clamp at 35% floor.
	local frostWalk = table.clone(baseWalk)
	frostWalk.frostStacks = 3
	frostWalk.frostUntil = 15
	assert(
		math.abs(Defense.walkSpeed(frostWalk) - 26 * (1 - 3 * Config.FROST_MOVE_SLOW_PER_STACK)) < 1e-6,
		"3 frost stacks slow WalkSpeed"
	)
	local shackleWalk = table.clone(baseWalk)
	shackleWalk.slowUntil = 15
	shackleWalk.slowFactor = 0.25
	assert(math.abs(Defense.walkSpeed(shackleWalk) - 26 * 0.75) < 1e-6, "Jailer shackle slows WalkSpeed by 25%")
	assert(
		math.abs(Defense.attackSpeedMultiplier(4, 15, 10) - (1 - 4 * Config.FROST_ATTACK_SLOW_PER_STACK)) < 1e-6,
		"frost stacks reduce attack speed"
	)
	assert(Defense.attackSpeedMultiplier(4, 9, 10) == 1, "expired frost returns 1.0 attack speed")
end

local function testDebuffAndGuardBreak(base: HitContext)
	local shredCtx = table.clone(base)
	shredCtx.armorShredUntil = 15
	shredCtx.armorShredFactor = 0.15
	local shredDmg, shredOut = Defense.resolveHit(20, shredCtx)
	assert(math.abs(shredDmg - 23) < 1e-6 and shredOut == "hit", "15% armor shred increases incoming damage")

	local gbCtx = table.clone(base)
	gbCtx.blocking = true
	gbCtx.parryUntil = 9
	gbCtx.guardBreakMultiplier = 2.0
	local gbDmg, gbOut = Defense.resolveHit(20, gbCtx)
	local expected = 20 * math.clamp((1 - Config.BLOCK_DAMAGE_REDUCTION) * 2.0, 0, 1)
	assert(math.abs(gbDmg - expected) < 1e-6 and gbOut == "block", "Mace Rompeguardias doubles blocked chip damage")
end

local function testPerfectDodge()
	local w = Config.PERFECT_DODGE_WINDOW
	assert(Defense.isPerfectDodge(10, 10 + w, false, 0), "a hit at the edge of the window is perfect")
	assert(not Defense.isPerfectDodge(10, 10 + w + 0.01, false, 0), "later in the i-frames is an ordinary dodge")
	assert(Defense.isPerfectDodge(10, 10 + w + 0.01, false, 0.02), "unless the tree widened the window")
	assert(not Defense.isPerfectDodge(10, 10 + w + 0.03, false, 0.02), "and only by what it adds")
	assert(not Defense.isPerfectDodge(10, 9.9, false, 0.02), "a hit before the Dash is not dodged by it")
	assert(not Defense.isPerfectDodge(10, 10.05, true, 0.02), "one perfect dodge per Dash")
	assert(not Defense.isPerfectDodge(nil, 10, false, 0.02), "no Dash, no perfect dodge")
	assert(w < Config.DASH_IFRAMES, "the window sits inside the i-frames")
end

function Defense.selfTest()
	testPerfectDodge()
	testImmunity()
	local base: HitContext = {
		now = 10,
		invulnerableUntil = 0,
		blocking = false,
		parryUntil = 0,
		defenseBuffUntil = 0,
		canBlock = true,
		canParry = true,
		blockReduction = Config.BLOCK_DAMAGE_REDUCTION,
		defenseReduction = Config.BUFF_DEFENSE_REDUCTION,
	}
	testGuardAndBuffHits(base)
	testSpecialHits(base)
	testDebuffAndGuardBreak(base)
	testWalkSpeed()
end

return Defense
