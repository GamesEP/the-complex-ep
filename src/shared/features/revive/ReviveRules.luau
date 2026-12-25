--!strict
--[[
	Pure Co-op Downed, Ally Revive & Wipe Countdown rules (`plans/gdd/systems.md`,
	`plans/roadmap.md HS-04 / HS-28`).

	No Roblox services:
	  - Lethal damage during a run puts the player into `Downed` at 1 HP (solo or co-op).
	  - While >= 1 teammate stands (`canAllyRevive`), teammates within `Config.ALLY_REVIVE_RADIUS`
	    (8 studs) channel for `Config.ALLY_REVIVE_SECONDS` (5 s) to revive at
	    `Config.ALLY_REVIVE_HEALTH_FRACTION` (50%) HP.
	  - Normal damage on the rescuer does NOT reset the channel (`HS-04`); only leaving the radius,
	    getting hard-stunned, grabbed, or downed interrupts and resets progress to 0.
	  - Once 0 teammates stand (`shouldStartWipeCountdown` / `isSquadWiped`), the squad enters the
	    `Config.WIPE_REVIVE_SECONDS` (20 s) wipe-revive countdown. The run is lost when it expires or
	    everyone surrenders (`allSurrendered`). It stops while someone is paying (`pausedCountdown`).
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local ReviveRules = {}

export type MemberStatus = {
	standing: boolean,
}

-- True when at least one other squad member is still standing and able to channel an ally revive.
function ReviveRules.canAllyRevive(standingOtherCount: number): boolean
	return standingOtherCount >= 1
end

-- True when going downed leaves zero standing teammates (solo or last standing in co-op),
-- opening the wipe-revive countdown before defeat.
function ReviveRules.shouldStartWipeCountdown(standingOtherCount: number): boolean
	return standingOtherCount <= 0
end

function ReviveRules.inReviveRadius(rescuerPos: Vector3, downedPos: Vector3, radius: number?): boolean
	local r = radius or Config.ALLY_REVIVE_RADIUS
	local dx = rescuerPos.X - downedPos.X
	local dz = rescuerPos.Z - downedPos.Z
	return dx * dx + dz * dz <= r * r
end

-- Returns true if a teammate qualifies to channel a revive this tick.
-- Taking normal damage does NOT disqualify the rescuer (`HS-04`); only leaving the radius,
-- going down, being hard-stunned, or being grabbed interrupts the channel.
function ReviveRules.isValidRescuer(
	rescuerPos: Vector3,
	downedPos: Vector3,
	rescuerDowned: boolean,
	rescuerStunned: boolean,
	rescuerGrabbed: boolean,
	radius: number?
): boolean
	if rescuerDowned or rescuerStunned or rescuerGrabbed then
		return false
	end
	return ReviveRules.inReviveRadius(rescuerPos, downedPos, radius)
end

export type RescuerPerks = { reviveSeconds: number, reviveImmunitySeconds: number }

-- The best each perk gives among the rescuers: seconds off the channel, seconds of immunity added.
-- They do not add up: more hands are already worth `ALLY_REVIVE_EXTRA_HELPER_BONUS`.
function ReviveRules.bestPerks(rescuers: { RescuerPerks }): (number, number)
	local secondsOff, immunityBonus = 0, 0
	for _, perks in ipairs(rescuers) do
		secondsOff = math.max(secondsOff, perks.reviveSeconds)
		immunityBonus = math.max(immunityBonus, perks.reviveImmunitySeconds)
	end
	return secondsOff, immunityBonus
end

-- How long a whole channel takes with `validHelperCount` rescuers (at least one), the extra-helper
-- bonus included. The downed player's ring counts down from it.
function ReviveRules.channelSeconds(validHelperCount: number, reviveSeconds: number?, extraHelperBonus: number?): number
	local duration = math.max(reviveSeconds or Config.ALLY_REVIVE_SECONDS, 0.1)
	local bonus = extraHelperBonus or Config.ALLY_REVIVE_EXTRA_HELPER_BONUS
	return duration / (1 + math.max(validHelperCount - 1, 0) * bonus)
end

-- Advances a downed player's revive progress (`0..1`). Resets to `0` immediately when no valid
-- rescuer remains inside the ring (`HS-04`). Returns `(nextProgress, completed)`.
function ReviveRules.stepChannel(
	currentProgress: number,
	dt: number,
	validHelperCount: number,
	reviveSeconds: number?,
	extraHelperBonus: number?
): (number, boolean)
	if validHelperCount <= 0 then
		return 0, false
	end
	local seconds = ReviveRules.channelSeconds(validHelperCount, reviveSeconds, extraHelperBonus)
	local nextProgress = math.clamp(currentProgress + dt / seconds, 0, 1)
	return nextProgress, nextProgress >= 1
end

-- The health someone gets up with. `bonus` is their own "reviveHealth" (`PermanentStats`).
function ReviveRules.reviveHealth(maxHealth: number, bonus: number?): number
	local fraction = math.min(Config.ALLY_REVIVE_HEALTH_FRACTION + (bonus or 0), 1)
	return math.max(1, math.round(maxHealth * fraction))
end

function ReviveRules.isSquadWiped(members: { MemberStatus }): boolean
	if #members == 0 then
		return false
	end
	for _, m in ipairs(members) do
		if m.standing then
			return false
		end
	end
	return true
end

-- Computes remaining seconds, normalized remaining fraction (`0..1`), and expiration flag for an
-- active wipe-revive countdown (`endsAt` and `now` in matching clock units).
function ReviveRules.wipeCountdownRemaining(endsAt: number, now: number, duration: number?): (number, number, boolean)
	local total = math.max(duration or Config.WIPE_REVIVE_SECONDS, 0.1)
	local remaining = math.max(endsAt - now, 0)
	local fraction = math.clamp(remaining / total, 0, 1)
	return remaining, fraction, remaining <= 0
end

-- True when every active squad member has chosen to surrender during the wipe countdown.
function ReviveRules.allSurrendered(surrenderedCount: number, squadCount: number): boolean
	return squadCount > 0 and surrenderedCount >= squadCount
end

-- The end of a countdown that stops while someone has a purchase window open, and how long it has
-- been stopped. `endsAt` is its end without any pause; `pausedFor` is what the windows already closed
-- add up to; `openSince` is when the open one opened, or the first of several.
function ReviveRules.pausedCountdown(
	endsAt: number,
	pausedFor: number,
	openSince: number?,
	now: number
): (number, number)
	local open = if openSince then math.max(now - openSince, 0) else 0
	local paused = math.min(pausedFor + open, Config.WIPE_REVIVE_PAUSE_MAX_SECONDS)
	return endsAt + paused, paused
end

--=============================================================================
-- Self test
--=============================================================================

local function testPausedCountdown()
	-- Opened at 0, so without pauses it ends at 20.
	local function check(name: string, pausedFor: number, openSince: number?, now: number, expected: number)
		local endsAt, paused = ReviveRules.pausedCountdown(20, pausedFor, openSince, now)
		assert(paused == expected and endsAt == 20 + expected, `{name}: stopped for {paused}, expected {expected}`)
	end
	local limit = Config.WIPE_REVIVE_PAUSE_MAX_SECONDS
	assert(limit == 30, "the numbers below are for a limit of 30 s")
	check("no window", 0, nil, 5, 0)
	check("a window of 10 s, still open", 0, 5, 15, 10)
	check("the same window, closed", 10, nil, 18, 10)
	check("a second one of 20 s, after one of 20 s", 20, 30, 50, limit)
	check("a window left open", 0, 5, 500, limit)
	check("another one with nothing left", limit, 40, 45, limit)
end

function ReviveRules.selfTest()
	-- 1. Solo / last standing opens wipe countdown vs co-op ally revive while teammates stand.
	assert(not ReviveRules.canAllyRevive(0), "solo player (0 standing teammates) has no ally reviver")
	assert(ReviveRules.shouldStartWipeCountdown(0), "solo / last standing opens wipe countdown")
	assert(ReviveRules.canAllyRevive(1), "2-player squad allows ally revive when 1 teammate stands")
	assert(not ReviveRules.shouldStartWipeCountdown(1), "2-player squad does not open wipe countdown while 1 stands")
	assert(ReviveRules.canAllyRevive(3), "4-player squad allows ally revive when teammates stand")

	-- 2. Rescuer proximity & interruption rules (stun/grab/downed/distance interrupt; normal damage does not).
	local downedPos = Vector3.new(10, 0, 10)
	local nearPos = Vector3.new(10 + Config.ALLY_REVIVE_RADIUS - 0.5, 0, 10)
	local farPos = Vector3.new(10 + Config.ALLY_REVIVE_RADIUS + 1.0, 0, 10)
	assert(ReviveRules.isValidRescuer(nearPos, downedPos, false, false, false), "standing ally inside 8 studs channels")
	assert(
		not ReviveRules.isValidRescuer(farPos, downedPos, false, false, false),
		"ally outside 8 studs cannot channel"
	)
	assert(not ReviveRules.isValidRescuer(nearPos, downedPos, true, false, false), "downed ally cannot channel")
	assert(
		not ReviveRules.isValidRescuer(nearPos, downedPos, false, true, false),
		"hard-stunned ally interrupts channel"
	)
	assert(not ReviveRules.isValidRescuer(nearPos, downedPos, false, false, true), "grabbed ally interrupts channel")

	-- 3. Exact 5 s channel completion with 1 helper, reset on 0 helpers, faster with 2 helpers.
	local prog, done = ReviveRules.stepChannel(0, 2.5, 1, 5, 0.35)
	assert(math.abs(prog - 0.5) < 1e-5 and not done, "halfway at 2.5s / 5s")
	local resetProg, resetDone = ReviveRules.stepChannel(prog, 0.1, 0, 5, 0.35)
	assert(resetProg == 0 and not resetDone, "leaving radius resets channel progress to 0")
	local finishProg, finishDone = ReviveRules.stepChannel(0.5, 2.5, 1, 5, 0.35)
	assert(finishProg == 1 and finishDone, "completes cleanly at 5s")

	local duoProg = ReviveRules.stepChannel(0, 2.5, 2, 5, 0.35)
	assert(duoProg > 0.5, "second helper speeds up revive")

	local perkProg, perkDone = ReviveRules.stepChannel(0, 3.5, 1, 3.5)
	assert(perkProg == 1 and perkDone, "a 3.5 s channel completes in 3.5 s")
	local secondsOff, immunityBonus = ReviveRules.bestPerks({
		{ reviveSeconds = 1.5, reviveImmunitySeconds = 0 },
		{ reviveSeconds = 1.5, reviveImmunitySeconds = 0.5 },
	})
	assert(secondsOff == 1.5 and immunityBonus == 0.5, "the best perk counts among rescuers, not the sum")
	assert(ReviveRules.channelSeconds(1, 3.5) == 3.5, "one helper takes the channel's own time")
	local duoSeconds = ReviveRules.channelSeconds(2, 3.5)
	assert(math.abs(duoSeconds - 3.5 / (1 + Config.ALLY_REVIVE_EXTRA_HELPER_BONUS)) < 1e-9, "a second shortens it")
	local _, duoDone = ReviveRules.stepChannel(0, duoSeconds + 1e-6, 2, 3.5)
	assert(duoDone, "and the countdown shown is the time it takes")

	-- 4. Revive health restoration (50%).
	assert(ReviveRules.reviveHealth(100) == 50, "restores 50% of 100 HP")
	assert(ReviveRules.reviveHealth(140) == 70, "restores 50% of 140 HP")
	assert(ReviveRules.reviveHealth(100, 0.1) == 60, "the skill tree adds to the fraction")
	assert(ReviveRules.reviveHealth(100, 0.9) == 100, "never past full health")

	-- 5. Wipe countdown remaining, unanimous surrender, and squad wipe detection.
	local remMid, fracMid, expMid = ReviveRules.wipeCountdownRemaining(120, 110, 20)
	assert(
		math.abs(remMid - 10) < 1e-5 and math.abs(fracMid - 0.5) < 1e-5 and not expMid,
		"halfway through 20s wipe countdown"
	)
	local remEnd, fracEnd, expEnd = ReviveRules.wipeCountdownRemaining(120, 121, 20)
	assert(remEnd == 0 and fracEnd == 0 and expEnd, "expired wipe countdown clamps cleanly to 0")
	assert(not ReviveRules.allSurrendered(0, 1), "solo has not surrendered at 0/1")
	assert(ReviveRules.allSurrendered(1, 1), "solo surrenders immediately at 1/1")
	assert(not ReviveRules.allSurrendered(1, 2), "co-op requires unanimous surrender")
	assert(ReviveRules.allSurrendered(2, 2), "co-op surrenders when all members agree")

	assert(not ReviveRules.isSquadWiped({ { standing = true }, { standing = false } }), "not wiped while 1 stands")
	assert(
		ReviveRules.isSquadWiped({ { standing = false }, { standing = false } }),
		"wiped when all members are downed"
	)

	testPausedCountdown()
end

return ReviveRules
