--!strict
--[[
	The 1-of-3 cards themselves (split out of UpgradePool, which builds offers from them): what each
	kind of card says and carries — abilities with their level gain, stats with the amount their
	rarity gives, passives, infusions and Dúos (CD-09) — and remaking a Común card at a rarity.
	Pure, like UpgradePool; its tests live in UpgradePool.selfTest, which exercises every maker.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Text = require(script.Parent.Parent.Parent.core.Text)
local Infusions = require(script.Parent.Infusions)
local Rarity = require(script.Parent.Rarity)

local Cards = {}

export type CardKind = "newAbility" | "upgradeAbility" | "replaceAbility" | "stat" | "passive" | "infusion" | "duo"

export type UpgradeCard = {
	id: string,
	kind: CardKind,
	title: Text.Message,
	effect: Text.Message,
	category: "ability" | "stat" | "passive" | "infusion",
	abilityId: string?,
	nextLevel: number?,
	statId: string?,
	passiveId: string?,
	-- CD-09: the infusion or Dúo this card grants.
	infusionId: string?,
	duoId: string?,
	color: Color3,
	-- `Config.UPGRADE_RARITIES` key. Stamped when the card is made; the pick applies the same
	-- numbers the card shows (CD-06).
	rarity: string,
	-- Levels an ability card adds (1, or 2 at Épica/Legendaria).
	levelGain: number,
}

local STAT_COLOR = Color3.fromRGB(245, 196, 0) -- ui.HAZARD
local PASSIVE_COLOR = Color3.fromRGB(56, 212, 255) -- ui.KINETIC

local function upgradeEffectCopy(abilityId: string, levelsGained: number): Text.Message
	local steps = math.max(levelsGained, 1)
	local cdPct = math.round(Config.ABILITY_LEVEL_COOLDOWN_STEP * 100 * steps)
	if abilityId == "overcharge" then
		return Text.msg("card.levelOvercharge", {
			v = math.round(Config.OVERCHARGE_LEVEL_METER_STEP * 100 * steps),
			seconds = Config.OVERCHARGE_LEVEL_SECONDS_STEP * steps,
		})
	elseif abilityId == "bulwark" or abilityId == "protectField" or abilityId == "frostSeal" then
		local durPct = 20 * steps
		return Text.msg("card.levelDuration", { v = durPct, cooldown = cdPct })
	elseif abilityId == "healPulse" then
		local healPct = math.round(Config.ABILITY_LEVEL_DAMAGE_STEP * 100 * steps)
		return Text.msg("card.levelHealing", { v = healPct, cooldown = cdPct })
	end
	local dmgPct = math.round(Config.ABILITY_LEVEL_DAMAGE_STEP * 100 * steps)
	return Text.msg("card.levelDamage", { v = dmgPct, cooldown = cdPct })
end

-- `level` is the level a Común card would give (1 for a new ability, current + 1 for a level-up);
-- a rarer card adds its extra `levelGain` on top, capped at the max level.
local function makeAbilityCard(
	abilityId: string,
	kind: "newAbility" | "upgradeAbility" | "replaceAbility",
	baseLevel: number,
	rarity: string?
): UpgradeCard
	local gain = Rarity.levelGain(rarity)
	local level = math.min(baseLevel + gain - 1, Config.ABILITY_MAX_LEVEL)
	local actualGain = math.max(level - math.max(baseLevel - 1, 0), 1)
	local def = Config.ABILITIES[abilityId]
	local name = Text.msg(`ability.{abilityId}.name`)
	local color = if def and def.color then def.color else STAT_COLOR
	local copy = Text.msg(`ability.{abilityId}.effect`)
	local title = if kind == "upgradeAbility"
		then Text.msg("card.abilityLevel", { name = name, level = level })
		elseif kind == "replaceAbility" then Text.msg("card.swap", { name = name })
		elseif level > 1 then Text.msg("card.abilityLevel", { name = name, level = level })
		else name
	local effect = if kind == "upgradeAbility"
		then upgradeEffectCopy(abilityId, actualGain)
		elseif kind == "replaceAbility" then Text.msg("card.replacesSlot", { effect = copy })
		else copy
	return {
		id = `{kind}_{abilityId}`,
		kind = kind,
		title = title,
		effect = effect,
		category = "ability",
		abilityId = abilityId,
		nextLevel = level,
		color = color,
		rarity = rarity or "common",
		levelGain = gain,
	}
end

local function makeStatCard(def: Config.StatUpgradeDef, rarity: string?): UpgradeCard
	local amount = Rarity.statAmount(def.amount, def.percent, rarity)
	return {
		id = def.id,
		kind = "stat",
		title = Text.msg(`upgrade.{def.id}.title`),
		effect = Text.msg(`upgrade.{def.id}.effect`, {
			v = Rarity.shownAmount(amount, def.percent),
			crit = Config.CRIT_DAMAGE_MULTIPLIER,
		}),
		category = "stat",
		statId = def.id,
		color = STAT_COLOR,
		rarity = rarity or "common",
		levelGain = 1,
	}
end

-- An infusion card. When the slot already holds one, the card says what it replaces: picking it
-- is the player's choice to swap.
local function makeInfusionCard(def: Config.InfusionDef, loadout: { [string]: string }): UpgradeCard
	local current = Infusions.byId(loadout[def.slot])
	local family = Config.INFUSION_FAMILIES[def.family]
	local copy = Text.msg(`infusion.{def.id}.effect`)
	local effect = if current
		then Text.msg("card.replacesInfusion", { title = Text.msg(`infusion.{current.id}.title`), effect = copy })
		else Text.msg("card.infusion", { slot = Text.msg(`infusion.slot.{def.slot}`), effect = copy })
	return {
		id = def.id,
		kind = "infusion",
		title = Text.msg(`infusion.{def.id}.title`),
		effect = effect,
		category = "infusion",
		infusionId = def.id,
		color = family.color,
		rarity = "common",
		levelGain = 1,
	}
end

local function makeDuoCard(def: Config.DuoDef): UpgradeCard
	return {
		id = def.id,
		kind = "duo",
		title = Text.msg(`infusion.{def.id}.title`),
		effect = Text.msg(`infusion.{def.id}.effect`),
		category = "infusion",
		duoId = def.id,
		color = Config.INFUSION_FAMILIES[def.families[1]].color,
		rarity = "common",
		levelGain = 1,
	}
end

local function makePassiveCard(def: Config.PassiveUpgradeDef): UpgradeCard
	return {
		id = def.id,
		kind = "passive",
		title = Text.msg(`upgrade.{def.id}.title`),
		effect = Text.msg(`upgrade.{def.id}.effect`),
		category = "passive",
		passiveId = def.id,
		color = PASSIVE_COLOR,
		rarity = "common",
		levelGain = 1,
	}
end

local function findStatDef(statId: string?): Config.StatUpgradeDef?
	if not statId then
		return nil
	end
	for _, def in ipairs(Config.STAT_UPGRADES) do
		if def.id == statId then
			return def
		end
	end
	return nil
end

local function findPassiveDef(passiveId: string?): Config.PassiveUpgradeDef?
	if not passiveId then
		return nil
	end
	for _, def in ipairs(Config.PASSIVE_UPGRADES) do
		if def.id == passiveId then
			return def
		end
	end
	return nil
end

-- Remakes a Común card at `rarity`. Passives stay Común: they are on or off.
local function withRarity(card: UpgradeCard, rarity: string): UpgradeCard
	if card.kind == "stat" then
		local def = findStatDef(card.statId)
		return if def then makeStatCard(def, rarity) else card
	elseif card.abilityId and card.kind == "newAbility" then
		return makeAbilityCard(card.abilityId, "newAbility", card.nextLevel or 1, rarity)
	elseif card.abilityId and card.kind == "upgradeAbility" then
		return makeAbilityCard(card.abilityId, "upgradeAbility", card.nextLevel or 1, rarity)
	elseif card.abilityId and card.kind == "replaceAbility" then
		return makeAbilityCard(card.abilityId, "replaceAbility", card.nextLevel or 1, rarity)
	end
	return card
end

Cards.makeAbilityCard = makeAbilityCard
Cards.makeStatCard = makeStatCard
Cards.makePassiveCard = makePassiveCard
Cards.makeInfusionCard = makeInfusionCard
Cards.makeDuoCard = makeDuoCard
Cards.findStatDef = findStatDef
Cards.findPassiveDef = findPassiveDef
Cards.withRarity = withRarity

return Cards
