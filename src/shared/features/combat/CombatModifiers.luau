--!strict
--[[
	Pure rules for turning a player's run-upgrade attributes into the numbers a fight uses: what a
	missing or nonsense attribute means, how far a cooldown multiplier may shrink, and how the
	dash and ability cooldowns combine their factors.

	Inputs are raw attribute values (`any`), because that is what `GetAttribute` hands back and
	what a corrupt or never-written attribute looks like. The reads themselves are the server's,
	in `server/features/combat/CombatService/CombatModifiers`. See docs/combat.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Overcharge = require(script.Parent.Parent.style.Overcharge)

local CombatModifiers = {}

-- Any number counts, negative included: a flat bonus (`UpgradeMaxHealthBonus`) that a reset
-- could leave below zero is still the bonus. Anything else is no bonus.
function CombatModifiers.additive(value: any): number
	return if type(value) == "number" then value else 0
end

-- A chance or bonus fraction (`UpgradeCritChance`, `UpgradeParryBonus`): only a positive number
-- grants anything.
function CombatModifiers.positive(value: any): number
	return if type(value) == "number" and value > 0 then value else 0
end

-- A multiplier (`UpgradeDamageMult`, `UpgradeSpeedMult`, `DebugDamageMult`): an unset or
-- non-positive value is 1, never 0 — a missing attribute must not zero a player's damage.
function CombatModifiers.multiplier(value: any): number
	return if type(value) == "number" and value > 0 then value else 1
end

-- A shrinking multiplier with a floor (`UpgradeCooldownMult`, `UpgradeHeavyChargeMult`): 1 when
-- unset or non-positive, and never below `floor`, so stacked upgrades cannot reach zero.
function CombatModifiers.flooredMultiplier(value: any, floor: number): number
	if type(value) ~= "number" or value <= 0 then
		return 1
	end
	return math.max(value, floor)
end

-- The level stored in an `AbilityLevelN` slot: whole, at least 1. A slot that names an ability
-- with no readable level is that ability at level 1.
function CombatModifiers.abilityLevel(value: any): number
	return if type(value) == "number" and value >= 1 then math.floor(value) else 1
end

-- Dash cooldown: base × upgrade multiplier × Swift Dash multiplier, never below `minCooldown`.
-- The multiplication order is the server's historical one; keep it so floats round the same.
function CombatModifiers.dashCooldown(
	baseCooldown: number,
	cooldownMult: number,
	swiftMult: number,
	minCooldown: number
): number
	return math.max(baseCooldown * cooldownMult * swiftMult, minCooldown)
end

-- Ability cooldown: base × level multiplier × upgrade multiplier, never below `minCooldown`.
-- `treeReduction` is the fraction the skill tree takes off (`PermanentStats` "abilityCooldown"). It
-- shares the upgrades' floor, and the Dash never gets it (plans/gdd/unlocks.md).
function CombatModifiers.abilityCooldown(
	baseCooldown: number,
	levelMult: number,
	cooldownMult: number,
	treeReduction: number,
	minCooldown: number
): number
	local mult = math.max(cooldownMult * (1 - treeReduction), Config.MIN_COOLDOWN_MULTIPLIER)
	return math.max(baseCooldown * levelMult * mult, minCooldown)
end

-- What a heal of `amount` is worth: `taken` is the healed player's "healingTaken" and `given` the
-- healer's "healingGiven" (`PermanentStats`), which only counts when healing someone else.
function CombatModifiers.healAmount(amount: number, taken: number, given: number, healsOther: boolean): number
	return amount * (1 + taken) * (if healsOther then 1 + given else 1)
end

-- The walk speed before buffs, blocking and charges: the base speed, the speed upgrade and a live
-- Sobrecarga. One rule for both realms — the client writes its own WalkSpeed every frame, so a
-- factor only the server applied would never be felt (it was, briefly, for CD-08).
function CombatModifiers.baseMoveSpeed(upgradeSpeedMult: any, overchargeUntil: any, now: number): number
	return Config.MOVE_SPEED * CombatModifiers.multiplier(upgradeSpeedMult) * Overcharge.speedMult(overchargeUntil, now)
end

function CombatModifiers.selfTest()
	assert(CombatModifiers.baseMoveSpeed(nil, nil, 0) == Config.MOVE_SPEED, "no upgrades, base speed")
	assert(
		math.abs(CombatModifiers.baseMoveSpeed(1.12, 10, 5) - Config.MOVE_SPEED * 1.12 * Config.OVERCHARGE_SPEED_MULT)
			< 1e-9,
		"upgrade and a live Sobrecarga multiply"
	)
	assert(CombatModifiers.baseMoveSpeed(nil, 10, 11) == Config.MOVE_SPEED, "an ended Sobrecarga adds nothing")
	-- Flat bonuses keep any number, negatives included, and ignore everything else.
	assert(CombatModifiers.additive(20) == 20, "additive keeps a positive bonus")
	assert(CombatModifiers.additive(-5) == -5, "additive keeps a negative bonus")
	assert(CombatModifiers.additive(nil) == 0 and CombatModifiers.additive("20") == 0, "additive ignores non-numbers")

	-- Chances only grant when positive.
	assert(CombatModifiers.positive(0.25) == 0.25, "positive keeps a chance")
	assert(CombatModifiers.positive(0) == 0 and CombatModifiers.positive(-1) == 0, "positive refuses <= 0")
	assert(CombatModifiers.positive(nil) == 0 and CombatModifiers.positive(true) == 0, "positive ignores non-numbers")

	-- A missing or broken multiplier is neutral, never zero.
	assert(CombatModifiers.multiplier(1.5) == 1.5, "multiplier keeps a positive value")
	assert(CombatModifiers.multiplier(nil) == 1, "unset multiplier is 1")
	assert(CombatModifiers.multiplier(0) == 1 and CombatModifiers.multiplier(-2) == 1, "non-positive multiplier is 1")
	assert(CombatModifiers.multiplier("2") == 1, "non-number multiplier is 1")

	-- Floored multipliers clamp at the floor and are neutral when unset.
	assert(CombatModifiers.flooredMultiplier(0.8, 0.45) == 0.8, "floored multiplier above floor is kept")
	assert(CombatModifiers.flooredMultiplier(0.2, 0.45) == 0.45, "floored multiplier clamps to floor")
	assert(CombatModifiers.flooredMultiplier(nil, 0.45) == 1, "unset floored multiplier is 1")
	assert(CombatModifiers.flooredMultiplier(0, 0.45) == 1, "zero floored multiplier is 1, not the floor")

	-- Ability levels are whole and at least 1.
	assert(CombatModifiers.abilityLevel(2) == 2, "level 2 reads as 2")
	assert(CombatModifiers.abilityLevel(2.9) == 2, "fractional level floors")
	assert(CombatModifiers.abilityLevel(0) == 1 and CombatModifiers.abilityLevel(nil) == 1, "missing level is 1")

	-- Dash cooldown: factors multiply, the floor holds.
	assert(CombatModifiers.dashCooldown(0.7, 1, 1, 0.28) == 0.7, "base dash cooldown is untouched")
	assert(CombatModifiers.dashCooldown(0.7, 0.5, 0.75, 0.28) == 0.28, "stacked dash reductions hit the floor")
	assert(
		math.abs(CombatModifiers.dashCooldown(0.7, 0.8, 0.75, 0.28) - 0.42) < 1e-9,
		"dash cooldown multiplies upgrade and Swift Dash"
	)

	-- Ability cooldown: level, upgrade and tree multiply, and both floors hold.
	local minMult = Config.MIN_COOLDOWN_MULTIPLIER
	assert(CombatModifiers.abilityCooldown(4, 1, 1, 0, 0.35) == 4, "base ability cooldown is untouched")
	assert(
		math.abs(CombatModifiers.abilityCooldown(4, 0.8, 0.5, 0, 0.35) - 1.6) < 1e-9,
		"ability cooldown multiplies level and upgrade"
	)
	assert(math.abs(CombatModifiers.abilityCooldown(1, 1, 1, 0.12, 0.35) - 0.88) < 1e-9, "the tree takes 12% off")
	assert(
		math.abs(CombatModifiers.abilityCooldown(10, 1, minMult, 0.12, 0.35) - 10 * minMult) < 1e-9,
		"the tree cannot pass the multiplier's floor"
	)
	assert(CombatModifiers.abilityCooldown(0.5, 0.5, minMult, 0.12, 0.35) == 0.35, "nor the ability's own floor")

	-- Healing: what the healer gives counts only for someone else.
	assert(math.abs(CombatModifiers.healAmount(10, 0.2, 0.1, true) - 13.2) < 1e-9, "both bonuses heal someone else")
	assert(
		math.abs(CombatModifiers.healAmount(10, 0.2, 0.1, false) - 12) < 1e-9,
		"one's own heal ignores what one gives"
	)
	assert(CombatModifiers.healAmount(10, 0, 0, true) == 10, "no bonuses, the base heal")
end

return CombatModifiers
