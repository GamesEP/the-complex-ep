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
	blocking: boolean,
	parryUntil: any,
	defenseBuffUntil: any,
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
}

-- Resolves incoming damage against Dash i-frames, Parry window, Block guard, and Defense buff.
function Defense.resolveHit(rawDamage: number, ctx: HitContext): (number, HitOutcome)
	if rawDamage <= 0 then
		return 0, "hit"
	end
	local canDodge = if ctx.canDodge ~= nil then ctx.canDodge else true
	if canDodge and type(ctx.invulnerableUntil) == "number" and ctx.now < ctx.invulnerableUntil then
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

	local canBlock = if ctx.canBlock ~= nil then ctx.canBlock else true
	if canBlock and ctx.blocking then
		local blockFactor = math.clamp(1 - ctx.blockReduction, 0, 1)
		return rawDamage * blockFactor * defenseFactor, "block"
	end

	return rawDamage * defenseFactor, "hit"
end

-- Computes WalkSpeed combining base speed, speed buff, blocking slowdown, heavy-attack charge
-- slowdown, grab lock, seismic stun lock, and active attack/ability lock.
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
	return speed
end

--=============================================================================
-- Self test
--=============================================================================

function Defense.selfTest()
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

	-- Normal unmitigated hit.
	local dmg, out = Defense.resolveHit(20, base)
	assert(dmg == 20 and out == "hit", "unmitigated hit takes full damage")

	-- Dash i-frames beat everything.
	local dashCtx = table.clone(base)
	dashCtx.invulnerableUntil = 10.2
	dashCtx.blocking = true
	dashCtx.parryUntil = 10.2
	dmg, out = Defense.resolveHit(20, dashCtx)
	assert(dmg == 0 and out == "invulnerable", "dash i-frames take priority and deal 0")

	-- Perfect Parry negates 100% damage.
	local parryCtx = table.clone(base)
	parryCtx.blocking = true
	parryCtx.parryUntil = 10.2
	dmg, out = Defense.resolveHit(20, parryCtx)
	assert(dmg == 0 and out == "parry", "parry inside PARRY_WINDOW deals 0")

	-- Normal Block (after Parry window) cuts damage by BLOCK_DAMAGE_REDUCTION (70%).
	local blockCtx = table.clone(base)
	blockCtx.blocking = true
	blockCtx.parryUntil = 9.5
	dmg, out = Defense.resolveHit(20, blockCtx)
	assert(
		math.abs(dmg - 20 * (1 - Config.BLOCK_DAMAGE_REDUCTION)) < 1e-6 and out == "block",
		"block reduces damage by 70%"
	)

	-- 50% Defense buff halves unblocked damage and stacks with Block.
	local defCtx = table.clone(base)
	defCtx.defenseBuffUntil = 20
	dmg, out = Defense.resolveHit(20, defCtx)
	assert(math.abs(dmg - 10) < 1e-6 and out == "hit", "50% defense buff halves damage")

	local bothCtx = table.clone(blockCtx)
	bothCtx.defenseBuffUntil = 20
	dmg, out = Defense.resolveHit(20, bothCtx)
	assert(
		math.abs(dmg - 20 * (1 - Config.BLOCK_DAMAGE_REDUCTION) * 0.5) < 1e-6 and out == "block",
		"defense buff stacks with block"
	)

	-- Unblockable grab drain still benefits from the 50% Defense buff.
	local grabCtx = table.clone(defCtx)
	grabCtx.blocking = true
	grabCtx.parryUntil = 11
	grabCtx.canBlock = false
	grabCtx.canParry = false
	dmg, out = Defense.resolveHit(8, grabCtx)
	assert(math.abs(dmg - 4) < 1e-6 and out == "hit", "unblockable drain ignores guard but keeps 50% defense buff")

	-- Parry-only Paso Fantasma strike: bypasses Dash i-frames and passive Block, countered only by Parry.
	local phantomDashCtx = table.clone(base)
	phantomDashCtx.invulnerableUntil = 10.5
	phantomDashCtx.canDodge = false
	phantomDashCtx.canBlock = false
	phantomDashCtx.canParry = true
	dmg, out = Defense.resolveHit(15, phantomDashCtx)
	assert(dmg == 15 and out == "hit", "parry-only strike bypasses dash i-frames")

	local phantomBlockCtx = table.clone(phantomDashCtx)
	phantomBlockCtx.blocking = true
	phantomBlockCtx.parryUntil = 9.5
	dmg, out = Defense.resolveHit(15, phantomBlockCtx)
	assert(dmg == 15 and out == "hit", "parry-only strike bypasses passive block outside parry window")

	local phantomParryCtx = table.clone(phantomDashCtx)
	phantomParryCtx.blocking = true
	phantomParryCtx.parryUntil = 10.2
	dmg, out = Defense.resolveHit(15, phantomParryCtx)
	assert(dmg == 0 and out == "parry", "parry negates parry-only strike completely")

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
end

return Defense
