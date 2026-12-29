--!strict
--[[
	The state CombatInput's parts share, as one table `init.luau` creates and hands to each part's
	`init`. Every field here is read or written by more than one part; state only one part uses
	stays a local in that part.

	A plain table rather than locals per file because the generation tokens below only work when
	every part bumps and compares the *same* counter: a copy in one file would let a dash cancel a
	lunge the other file still thinks is live. See docs/combat.md.
]]

local Context = {}

export type ActiveMove = {
	velocity: LinearVelocity,
	attachment: Attachment,
	root: BasePart,
	direction: Vector3,
	speed: number,
	-- A tracked lunge's per-frame steering, and how it finishes when the wall guard stops it, so
	-- a lunge into a pillar still lands its swing instead of silently eating the input.
	conn: RBXScriptConnection?,
	onWall: (() -> ())?,
}

-- Active offensive animation recovery & input buffer (DMC-style cancel window): once `clock >=
-- activeAction.cancelAt`, any other attack or ability cancels recovery cleanly into the next move.
export type ActiveAction = {
	key: string,
	startedAt: number,
	activeAt: number,
	baseCancelAt: number,
	cancelAt: number,
	moveCancelAt: number,
	endsAt: number,
	hitConfirmed: boolean,
	hitstopEndsAt: number,
	isMeleeSwing: boolean,
	aimDir: Vector3,
}

export type BufferedKind = string

export type BufferedAction = { kind: BufferedKind, abilityId: string?, expiresAt: number }

export type Context = {
	shakeCamera: ((number, number) -> ())?,

	-- Predicted, in server time so they compare directly with the attributes the server writes.
	-- The local value stops a double press from firing twice before the attribute replicates.
	comboStep: number,
	lastSwingAt: number,
	dashCharges: number,
	dashRechargeAt: number,
	lastDashAt: number,
	spinReadyAt: number,
	stingerReadyAt: number,
	overDriveReadyAt: number,
	-- Predicted ready times for the drafted abilities that share the `UseAbility` remote, by id.
	sharedAbilityReadyAt: { [string]: number },
	blockReadyAt: number,
	heavyReadyAt: number,

	blocking: boolean,
	attackHeld: boolean,
	chargingHeavy: boolean,
	-- The charge has fired and `HeavyAttack` is not sent yet (its lunge or windup is running). The
	-- server still needs the charge then, so letting go of the button must not cancel it.
	heavyInFlight: boolean,
	chargeToken: number,

	-- Active attack/skill lunge & forward cleave-step state; gated on generation tokens so a dash,
	-- block, knockback, stun, grab, or respawn cancels any in-flight motion cleanly with a single
	-- velocity owner on HumanoidRootPart at all times (shared/features/combat/CombatState.luau).
	activeDash: ActiveMove?,
	dashToken: number,
	lungeToken: number,
	activeLunge: ActiveMove?,
	stepToken: number,
	activeStep: ActiveMove?,
	startupToken: number,
	dashEndsAt: number,
	knockbackEndsAt: number,
	parryCounterEndsAt: number,
	parryCounterCancelAt: number,

	activeAction: ActiveAction?,
	bufferedAction: BufferedAction?,

	-- DMC soft target lock: keeps the enemy locked while neutral or steering in its general
	-- direction (`TARGET_LOCK_CONE`), tracks small recoil movement to stay in the sweet spot, and
	-- breaks immediately when steering in any other direction.
	lockedTarget: BasePart?,
	lastEngageAt: number,
}

-- The values the module held at require time, before any input or respawn.
function Context.new(): Context
	return {
		shakeCamera = nil,

		comboStep = 0,
		lastSwingAt = -math.huge,
		dashCharges = 1,
		dashRechargeAt = 0,
		lastDashAt = -math.huge,
		spinReadyAt = 0,
		stingerReadyAt = 0,
		overDriveReadyAt = 0,
		sharedAbilityReadyAt = {},
		blockReadyAt = 0,
		heavyReadyAt = 0,

		blocking = false,
		attackHeld = false,
		chargingHeavy = false,
		heavyInFlight = false,
		chargeToken = 0,

		activeDash = nil,
		dashToken = 0,
		lungeToken = 0,
		activeLunge = nil,
		stepToken = 0,
		activeStep = nil,
		startupToken = 0,
		dashEndsAt = 0,
		knockbackEndsAt = 0,
		parryCounterEndsAt = 0,
		parryCounterCancelAt = 0,

		activeAction = nil,
		bufferedAction = nil,

		lockedTarget = nil,
		lastEngageAt = -math.huge,
	}
end

return Context
