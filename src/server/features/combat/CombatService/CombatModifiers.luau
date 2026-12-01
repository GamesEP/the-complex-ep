--[[
	The run-upgrade readers: each reads one attribute off the player and hands the raw value to
	the pure rule in `shared/features/combat/CombatModifiers`, which is what `make test` asserts.
	Stateless, so it needs no `init`. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Abilities = require(Shared.features.combat.Abilities)
local Rules = require(Shared.features.combat.CombatModifiers)

local CombatModifiers = {}

function CombatModifiers.upgradeMaxHealthBonus(player: Player): number
	return Rules.additive(player:GetAttribute(Attr.Player.UpgradeMaxHealthBonus))
end

function CombatModifiers.upgradeDamageMult(player: Player): number
	return Rules.multiplier(player:GetAttribute(Attr.Player.UpgradeDamageMult))
end

function CombatModifiers.upgradeSpeedMult(player: Player): number
	return Rules.multiplier(player:GetAttribute(Attr.Player.UpgradeSpeedMult))
end

function CombatModifiers.upgradeCooldownMult(player: Player): number
	return Rules.flooredMultiplier(player:GetAttribute(Attr.Player.UpgradeCooldownMult), Config.MIN_COOLDOWN_MULTIPLIER)
end

function CombatModifiers.hasDoubleDash(player: Player): boolean
	return player:GetAttribute(Attr.Player.HasDoubleDash) == true
end

function CombatModifiers.upgradeCritChance(player: Player): number
	return Rules.positive(player:GetAttribute(Attr.Player.UpgradeCritChance))
end

function CombatModifiers.upgradeHeavyChargeMult(player: Player): number
	return Rules.flooredMultiplier(
		player:GetAttribute(Attr.Player.UpgradeHeavyChargeMult),
		Config.MIN_HEAVY_CHARGE_MULT or 0.45
	)
end

function CombatModifiers.upgradeParryBonus(player: Player): number
	return Rules.positive(player:GetAttribute(Attr.Player.UpgradeParryBonus))
end

function CombatModifiers.dashCooldownFor(player: Player): number
	local swift = if player:GetAttribute(Attr.Player.HasSwiftDash) == true
		then (Config.SWIFT_DASH_COOLDOWN_MULT or 0.75)
		else 1
	return Rules.dashCooldown(
		Config.DASH_COOLDOWN,
		CombatModifiers.upgradeCooldownMult(player),
		swift,
		Config.DASH_MIN_COOLDOWN
	)
end

-- Returns the player's current level (1..ABILITY_MAX_LEVEL) for `abilityId` from their drafted
-- run slots (`AbilitySlot1..3`), or `nil` if they do not own it.
function CombatModifiers.ownedAbilityLevel(player: Player, abilityId: string): number?
	for slot = 1, Config.ABILITY_SLOTS do
		if player:GetAttribute(Attr.abilitySlot(slot)) == abilityId then
			return Rules.abilityLevel(player:GetAttribute(Attr.abilityLevel(slot)))
		end
	end
	return nil
end

function CombatModifiers.abilityDamageScale(level: number): number
	local dmgMult = Abilities.levelMultipliers(level)
	return dmgMult
end

function CombatModifiers.abilityCooldown(player: Player, baseCooldown: number, level: number): number
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true then
		return 0
	end
	local _, cdMult = Abilities.levelMultipliers(level)
	return Rules.abilityCooldown(
		baseCooldown,
		cdMult,
		CombatModifiers.upgradeCooldownMult(player),
		Config.ABILITY_MIN_COOLDOWN
	)
end

function CombatModifiers.debugDamageMult(player: Player): number
	return Rules.multiplier(player:GetAttribute(Attr.Player.DebugDamageMult))
end

-- How much of a hit survives Coraza (-75%) and the squad-wide Barrera. They stack
-- multiplicatively.
function CombatModifiers.buffReduction(player: Player, t: number): number
	return Abilities.bulwarkMultiplier(player:GetAttribute(Attr.Player.BulwarkUntil), t)
		* Abilities.protectMultiplier(player:GetAttribute(Attr.Player.ProtectBuffUntil), t)
end

return CombatModifiers
