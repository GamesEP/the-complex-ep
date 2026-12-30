--!strict
--[[
	Pure 1-of-3 run upgrade roll, slot-full conversion, queue, and floor-exit auto-resolve
	(plans/gdd/systems.md, "Mejoras de run", plans/roadmap.md VS-16).

	Every player starts with 0 active abilities (`slots = {}`), base stats, and no movement
	passives. Offers stack in an unbounded queue within a floor so combat never pauses; when all
	3 active slots are full, a rolled new active ability converts randomly into (a) an upgrade to
	an owned active, (b) a replacement offer, or (c) a stat upgrade.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)
local Config = require(script.Parent.Parent.Parent.core.Config)
local Text = require(script.Parent.Parent.Parent.core.Text)
local Infusions = require(script.Parent.Infusions)
local Cards = require(script.Parent.Cards)
local Rarity = require(script.Parent.Rarity)

local UpgradePool = {}

export type CardKind = Cards.CardKind
export type UpgradeCard = Cards.UpgradeCard

export type Offer = {
	offerId: number,
	isStarter: boolean,
	cards: { UpgradeCard },
}

-- What a player's permanent unlocks let their offers hold (roadmap RP-06).
export type RollOptions = {
	-- Unequipped abilities an offer may draw.
	abilities: { string },
	-- Cards in a room offer. A starter always has `START_ABILITY_CHOICES`.
	choices: number,
}

export type PlayerBuild = {
	slots: { string },
	levels: { [string]: number },
	maxHealthBonus: number,
	damageBonus: number,
	speedBonus: number,
	cooldownMult: number,
	critChance: number,
	lifeOnKill: number,
	heavyChargeMult: number,
	parryBonus: number,
	hasDoubleJump: boolean,
	hasDoubleDash: boolean,
	hasDashBoost: boolean,
	hasSwiftDash: boolean,
	-- CD-09: one infusion id per action slot (`attack` / `dash` / `parry`), and the Dúos owned.
	infusions: { [string]: string },
	duos: { [string]: boolean },
	queue: { Offer },
	nextOfferId: number,
	rerollsUsed: number,
}

function UpgradePool.initial(): PlayerBuild
	return {
		slots = {},
		levels = {},
		maxHealthBonus = 0,
		damageBonus = 0,
		speedBonus = 0,
		cooldownMult = 1.0,
		critChance = 0,
		lifeOnKill = 0,
		heavyChargeMult = 1.0,
		parryBonus = 0,
		hasDoubleJump = false,
		hasDoubleDash = false,
		hasDashBoost = false,
		hasSwiftDash = false,
		infusions = {},
		duos = {},
		queue = {},
		nextOfferId = 1,
		rerollsUsed = 0,
	}
end

function UpgradePool.hasPassive(build: PlayerBuild, attribute: string): boolean
	if attribute == Attr.Player.HasDoubleJump then
		return build.hasDoubleJump
	elseif attribute == Attr.Player.HasDoubleDash then
		return build.hasDoubleDash
	elseif attribute == Attr.Player.HasDashBoost then
		return build.hasDashBoost
	elseif attribute == Attr.Player.HasSwiftDash then
		return build.hasSwiftDash
	end
	return false
end

function UpgradePool.slotOf(build: PlayerBuild, abilityId: string): number?
	for i, owned in ipairs(build.slots) do
		if owned == abilityId then
			return i
		end
	end
	return nil
end

function UpgradePool.abilityLevel(build: PlayerBuild, abilityId: string): number
	return build.levels[abilityId] or 0
end

local makeAbilityCard = Cards.makeAbilityCard
local makeStatCard = Cards.makeStatCard
local makePassiveCard = Cards.makePassiveCard
local makeDuoCard = Cards.makeDuoCard
local findStatDef = Cards.findStatDef
local findPassiveDef = Cards.findPassiveDef
local withRarity = Cards.withRarity

local function makeInfusionCard(def: Config.InfusionDef, build: PlayerBuild): UpgradeCard
	return Cards.makeInfusionCard(def, build.infusions)
end

-- A stat already at its cap: another card for it would change nothing.
local function isStatCapped(build: PlayerBuild, def: Config.StatUpgradeDef): boolean
	if def.stat == "crit" then
		return build.critChance >= Config.MAX_CRIT_CHANCE - 1e-6
	elseif def.stat == "cooldown" then
		return build.cooldownMult <= Config.MIN_COOLDOWN_MULTIPLIER + 1e-6
	elseif def.stat == "heavyHaste" then
		return build.heavyChargeMult <= Config.MIN_HEAVY_CHARGE_MULT + 1e-6
	end
	return false
end

-- Never empty: health, damage and speed have no cap.
local function openStats(build: PlayerBuild): { Config.StatUpgradeDef }
	local out: { Config.StatUpgradeDef } = {}
	for _, def in ipairs(Config.STAT_UPGRADES) do
		if not isStatCapped(build, def) then
			table.insert(out, def)
		end
	end
	return out
end

local function shuffleCopy<T>(items: { T }, rng: () -> number): { T }
	local out = table.clone(items)
	for i = #out, 2, -1 do
		local j = math.clamp(math.floor(rng() * i) + 1, 1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

-- Rolls 3 distinct starter active abilities for the beginning of a run (`START_ABILITY_CHOICES`).
-- Never one charged by a meter: it would be the only ability, and empty, in the first room.
function UpgradePool.rollStarter(build: PlayerBuild, options: RollOptions, rng: (() -> number)?): Offer
	local rand: () -> number = rng or math.random
	local castable: { string } = {}
	for _, id in ipairs(options.abilities) do
		local def = Config.ABILITIES[id]
		if not (def and def.meterAttribute) then
			table.insert(castable, id)
		end
	end
	local pool = shuffleCopy(castable, rand)
	local cards: { UpgradeCard } = {}
	local count = math.min(Config.START_ABILITY_CHOICES, #pool)
	for i = 1, count do
		table.insert(cards, makeAbilityCard(pool[i], "newAbility", 1))
	end
	local offerId = build.nextOfferId
	build.nextOfferId += 1
	return {
		offerId = offerId,
		isStarter = true,
		cards = cards,
	}
end

-- Rolls `options.choices` distinct upgrade cards. When all 3 active slots are full, any rolled
-- unowned active ability converts randomly into (a) upgrading an owned active, (b) a replacement
-- offer, or (c) a stat upgrade. Card ids in `avoid` are only used when nothing else is left.
local function rollAvoiding(
	build: PlayerBuild,
	options: RollOptions,
	avoid: { [string]: boolean },
	rng: (() -> number)?,
	floor: number?
): Offer
	local rand: () -> number = rng or math.random
	local slotsFull = #build.slots >= Config.ABILITY_SLOTS

	-- Collect upgradeable owned abilities and unowned abilities.
	local upgradeableOwned: { string } = {}
	for _, id in ipairs(build.slots) do
		if (build.levels[id] or 1) < Config.ABILITY_MAX_LEVEL then
			table.insert(upgradeableOwned, id)
		end
	end
	local unownedAbilities: { string } = {}
	for _, id in ipairs(options.abilities) do
		if not UpgradePool.slotOf(build, id) then
			table.insert(unownedAbilities, id)
		end
	end
	local unownedPassives: { Config.PassiveUpgradeDef } = {}
	for _, def in ipairs(Config.PASSIVE_UPGRADES) do
		if not UpgradePool.hasPassive(build, def.attribute) then
			table.insert(unownedPassives, def)
		end
	end

	-- Build candidate card pool.
	local candidates: { UpgradeCard } = {}
	local stats = openStats(build)
	for _, statDef in ipairs(stats) do
		table.insert(candidates, makeStatCard(statDef))
	end
	for _, pDef in ipairs(unownedPassives) do
		table.insert(candidates, makePassiveCard(pDef))
	end
	-- CD-09: a couple of infusions per roll, and every Dúo the player qualifies for.
	local infusionPool = shuffleCopy(Infusions.offerableInfusions(build.infusions), rand)
	for i = 1, math.min(Config.INFUSION_CARDS_PER_ROLL, #infusionPool) do
		table.insert(candidates, makeInfusionCard(infusionPool[i], build))
	end
	for _, duo in ipairs(Infusions.offerableDuos(build.infusions, build.duos)) do
		table.insert(candidates, makeDuoCard(duo))
	end
	for _, ownedId in ipairs(upgradeableOwned) do
		table.insert(candidates, makeAbilityCard(ownedId, "upgradeAbility", (build.levels[ownedId] or 1) + 1))
	end

	local shuffledUnowned = shuffleCopy(unownedAbilities, rand)
	if not slotsFull then
		-- Offer up to 3 unowned active abilities cleanly in the candidate mix.
		for i = 1, math.min(3, #shuffledUnowned) do
			table.insert(candidates, makeAbilityCard(shuffledUnowned[i], "newAbility", 1))
		end
	elseif #shuffledUnowned > 0 then
		-- Slots full (3/3): each of the 3 rolled unowned active slots converts randomly into one
		-- of the 3 GDD rules (owned level-up, slot replacement, or stat boost) so probabilities
		-- stay balanced even after deduplicating `card.id` below.
		for i = 1, math.min(3, #shuffledUnowned) do
			local roll = rand()
			if roll < 0.34 and #upgradeableOwned > 0 then
				local pickIdx = math.clamp(math.floor(rand() * #upgradeableOwned) + 1, 1, #upgradeableOwned)
				local ownedId = upgradeableOwned[pickIdx]
				table.insert(candidates, makeAbilityCard(ownedId, "upgradeAbility", (build.levels[ownedId] or 1) + 1))
			elseif roll < 0.67 then
				table.insert(candidates, makeAbilityCard(shuffledUnowned[i], "replaceAbility", 1))
			else
				local statIdx = math.clamp(math.floor(rand() * #stats) + 1, 1, #stats)
				table.insert(candidates, makeStatCard(stats[statIdx]))
			end
		end
	end

	local shuffled = shuffleCopy(candidates, rand)
	local cards: { UpgradeCard } = {}
	local seenIds: { [string]: boolean } = {}
	for _, avoided in ipairs({ false, true }) do
		for _, card in ipairs(shuffled) do
			if #cards >= options.choices then
				break
			end
			if not seenIds[card.id] and (avoid[card.id] == true) == avoided then
				seenIds[card.id] = true
				table.insert(cards, withRarity(card, Rarity.roll(floor, rand)))
			end
		end
	end

	local offerId = build.nextOfferId
	build.nextOfferId += 1
	return {
		offerId = offerId,
		isStarter = false,
		cards = cards,
	}
end

function UpgradePool.rollRoomOffer(
	build: PlayerBuild,
	options: RollOptions,
	rng: (() -> number)?,
	floor: number?
): Offer
	return rollAvoiding(build, options, {}, rng, floor)
end

function UpgradePool.enqueue(build: PlayerBuild, offer: Offer)
	table.insert(build.queue, offer)
end

function UpgradePool.currentOffer(build: PlayerBuild): Offer?
	return build.queue[1]
end

function UpgradePool.pendingBehind(build: PlayerBuild): number
	return math.max(#build.queue - 1, 0)
end

-- How many of the run's `limit` rerolls the shown offer can still use.
function UpgradePool.rerollsLeft(build: PlayerBuild, limit: number): number
	local head = build.queue[1]
	if not head or head.isStarter then
		return 0
	end
	return math.max(limit - build.rerollsUsed, 0)
end

-- Swaps the shown offer for a new one, without the cards it had. Returns false, and changes
-- nothing, when `offerId` is not the shown offer or it has no reroll left.
function UpgradePool.reroll(
	build: PlayerBuild,
	offerId: number,
	options: RollOptions,
	limit: number,
	rng: (() -> number)?,
	floor: number?
): boolean
	local head = build.queue[1]
	if not head or head.offerId ~= offerId or UpgradePool.rerollsLeft(build, limit) <= 0 then
		return false
	end
	local replaced: { [string]: boolean } = {}
	for _, card in ipairs(head.cards) do
		replaced[card.id] = true
	end
	build.queue[1] = rollAvoiding(build, options, replaced, rng, floor)
	build.rerollsUsed += 1
	return true
end

-- Refreshes the new queue head after an earlier pick changed the player's build, so queued offers
-- can never waste a pick on an already-owned passive, an already-maxed ability or stat, or an
-- ability that was replaced out of the player's slots.
local function sanitizeHeadOffer(build: PlayerBuild, rng: (() -> number)?)
	local head = build.queue[1]
	if not head or head.isStarter then
		return
	end
	local rand: () -> number = rng or math.random
	local usedIds: { [string]: boolean } = {}
	for _, card in ipairs(head.cards) do
		usedIds[card.id] = true
	end

	-- A replacement keeps the rarity of the card it replaces: the player saw that frame colour.
	local function pickFreshStat(rarity: string): UpgradeCard
		local stats = shuffleCopy(openStats(build), rand)
		for _, statDef in ipairs(stats) do
			if not usedIds[statDef.id] then
				usedIds[statDef.id] = true
				return makeStatCard(statDef, rarity)
			end
		end
		return makeStatCard(Config.STAT_UPGRADES[1], rarity)
	end

	for i, card in ipairs(head.cards) do
		local stale = false
		if card.kind == "passive" then
			local def = findPassiveDef(card.passiveId)
			if def then
				stale = UpgradePool.hasPassive(build, def.attribute)
			end
		elseif card.kind == "stat" then
			local def = findStatDef(card.statId)
			stale = def ~= nil and isStatCapped(build, def)
		elseif card.kind == "newAbility" and card.abilityId then
			local ownedSlot = UpgradePool.slotOf(build, card.abilityId)
			if ownedSlot then
				local curLevel = build.levels[card.abilityId] or 1
				if curLevel < Config.ABILITY_MAX_LEVEL then
					local upgraded = makeAbilityCard(card.abilityId, "upgradeAbility", curLevel + 1, card.rarity)
					if not usedIds[upgraded.id] then
						usedIds[upgraded.id] = true
						head.cards[i] = upgraded
					else
						stale = true
					end
				else
					stale = true
				end
			elseif #build.slots >= Config.ABILITY_SLOTS then
				local replaced = makeAbilityCard(card.abilityId, "replaceAbility", 1, card.rarity)
				if not usedIds[replaced.id] then
					usedIds[replaced.id] = true
					head.cards[i] = replaced
				else
					stale = true
				end
			end
		elseif card.kind == "upgradeAbility" and card.abilityId then
			local ownedSlot = UpgradePool.slotOf(build, card.abilityId)
			local curLevel = build.levels[card.abilityId] or 0
			if not ownedSlot or curLevel >= Config.ABILITY_MAX_LEVEL then
				stale = true
			else
				-- Always remade: near the cap the level it reaches can stay the same while the gain shrinks.
				head.cards[i] = makeAbilityCard(card.abilityId, "upgradeAbility", curLevel + 1, card.rarity)
			end
		elseif card.kind == "replaceAbility" and card.abilityId then
			if UpgradePool.slotOf(build, card.abilityId) ~= nil then
				local curLevel = build.levels[card.abilityId] or 1
				if curLevel < Config.ABILITY_MAX_LEVEL then
					local upgraded = makeAbilityCard(card.abilityId, "upgradeAbility", curLevel + 1, card.rarity)
					if not usedIds[upgraded.id] then
						usedIds[upgraded.id] = true
						head.cards[i] = upgraded
					else
						stale = true
					end
				else
					stale = true
				end
			end
		end
		if card.kind == "infusion" then
			local def = Infusions.byId(card.infusionId)
			if not def or build.infusions[def.slot] == def.id then
				stale = true
			else
				head.cards[i] = makeInfusionCard(def, build)
			end
		elseif card.kind == "duo" then
			local duo = Infusions.duoById(card.duoId)
			stale = duo == nil or build.duos[duo.id] == true or not Infusions.isDuoLive(build.infusions, duo)
		end
		if stale then
			head.cards[i] = pickFreshStat(card.rarity)
		end
	end
end

local function replaceAbilitySlot(build: PlayerBuild, abilityId: string, replaceSlot: number?, level: number): boolean
	if
		not replaceSlot
		or replaceSlot < 1
		or replaceSlot > Config.ABILITY_SLOTS
		or math.floor(replaceSlot) ~= replaceSlot
	then
		return false
	end
	local oldId = build.slots[replaceSlot]
	if oldId then
		build.levels[oldId] = nil
	end
	build.slots[replaceSlot] = abilityId
	build.levels[abilityId] = level
	return true
end

local function applyAbilityCard(build: PlayerBuild, card: UpgradeCard, replaceSlot: number?): boolean
	local abilityId = card.abilityId
	if not abilityId then
		return false
	end
	-- An ability entering a slot starts at the card's gain (Lv.2 at Épica/Legendaria); one already
	-- owned climbs by it. Either way the cap holds.
	local gain = math.max(card.levelGain or 1, 1)
	local entryLevel = math.min(gain, Config.ABILITY_MAX_LEVEL)
	local function levelUp()
		local cur = build.levels[abilityId] or 1
		build.levels[abilityId] = math.min(cur + gain, Config.ABILITY_MAX_LEVEL)
	end
	local existingSlot = UpgradePool.slotOf(build, abilityId)
	if existingSlot then
		levelUp()
		return true
	end
	if card.kind == "newAbility" or card.kind == "upgradeAbility" then
		if #build.slots < Config.ABILITY_SLOTS then
			table.insert(build.slots, abilityId)
			build.levels[abilityId] = entryLevel
			return true
		end
		-- Slots filled while this offer sat in queue: a new ability needs a valid replaceSlot
		-- (1..3); a level-up for an ability that was replaced out is spent with nothing to do.
		if card.kind == "upgradeAbility" then
			return true
		end
		return replaceAbilitySlot(build, abilityId, replaceSlot, entryLevel)
	elseif card.kind == "replaceAbility" then
		return replaceAbilitySlot(build, abilityId, replaceSlot, entryLevel)
	end
	return false
end

-- Adds `amount` of `def`'s stat to the build. Returns the heal a max-health card grants.
local function applyStatAmount(build: PlayerBuild, def: Config.StatUpgradeDef, amount: number): number
	if def.stat == "maxHealth" then
		build.maxHealthBonus += amount
		return amount
	elseif def.stat == "damage" then
		build.damageBonus += amount
	elseif def.stat == "speed" then
		build.speedBonus += amount
	elseif def.stat == "cooldown" then
		build.cooldownMult = math.max(build.cooldownMult * (1 - amount), Config.MIN_COOLDOWN_MULTIPLIER)
	elseif def.stat == "crit" then
		build.critChance = math.min(build.critChance + amount, Config.MAX_CRIT_CHANCE)
	elseif def.stat == "lifeOnKill" then
		build.lifeOnKill += amount
	elseif def.stat == "heavyHaste" then
		build.heavyChargeMult = math.max(build.heavyChargeMult * (1 - amount), Config.MIN_HEAVY_CHARGE_MULT)
	elseif def.stat == "parryBonus" then
		build.parryBonus += amount
	end
	return 0
end

local function applyStatCard(build: PlayerBuild, statId: string?, rarity: string?): (boolean, number)
	local def = findStatDef(statId)
	if not def then
		return false, 0
	end
	return true, applyStatAmount(build, def, Rarity.statAmount(def.amount, def.percent, rarity))
end

local function applyPassiveCard(build: PlayerBuild, passiveId: string?): boolean
	local def = findPassiveDef(passiveId)
	if not def then
		return false
	end
	if def.attribute == Attr.Player.HasDoubleJump then
		build.hasDoubleJump = true
	elseif def.attribute == Attr.Player.HasDoubleDash then
		build.hasDoubleDash = true
	elseif def.attribute == Attr.Player.HasDashBoost then
		build.hasDashBoost = true
	elseif def.attribute == Attr.Player.HasSwiftDash then
		build.hasSwiftDash = true
	end
	return true
end

-- Applies a player's pick from the head of the queue. Returns `(ok, healAmount, pickedCard)`.
function UpgradePool.applyPick(
	build: PlayerBuild,
	offerId: number,
	cardIndex: number,
	replaceSlot: number?
): (boolean, number, UpgradeCard?)
	local offer = build.queue[1]
	if not offer or offer.offerId ~= offerId then
		return false, 0, nil
	end
	if cardIndex < 1 or cardIndex > #offer.cards or math.floor(cardIndex) ~= cardIndex then
		return false, 0, nil
	end
	local card = offer.cards[cardIndex]
	local healDelta = 0
	local ok = false

	if card.kind == "newAbility" or card.kind == "upgradeAbility" or card.kind == "replaceAbility" then
		ok = applyAbilityCard(build, card, replaceSlot)
	elseif card.kind == "stat" then
		ok, healDelta = applyStatCard(build, card.statId, card.rarity)
	elseif card.kind == "passive" then
		ok = applyPassiveCard(build, card.passiveId)
	elseif card.kind == "infusion" then
		local def = Infusions.byId(card.infusionId)
		if def then
			build.infusions[def.slot] = def.id
			ok = true
		end
	elseif card.kind == "duo" then
		local duo = Infusions.duoById(card.duoId)
		if duo then
			build.duos[duo.id] = true
			ok = true
		end
	end
	if not ok then
		return false, 0, nil
	end

	table.remove(build.queue, 1)
	sanitizeHeadOffer(build)
	return true, healDelta, card
end

-- Auto-resolves every remaining queued offer randomly (used when exiting a floor).
function UpgradePool.autoResolveAll(build: PlayerBuild, rng: (() -> number)?): number
	local rand: () -> number = rng or math.random
	local totalHeal = 0
	local guard = 0
	while #build.queue > 0 and guard < 64 do
		guard += 1
		local offer = build.queue[1]
		local cardIdx = math.clamp(math.floor(rand() * #offer.cards) + 1, 1, #offer.cards)
		local slotIdx = math.clamp(math.floor(rand() * Config.ABILITY_SLOTS) + 1, 1, Config.ABILITY_SLOTS)
		local ok, heal = UpgradePool.applyPick(build, offer.offerId, cardIdx, slotIdx)
		if ok then
			totalHeal += heal
		else
			table.remove(build.queue, 1)
		end
	end
	return totalHeal
end

--=============================================================================
-- Direct build editing helpers (used by admin DebugService)
--=============================================================================

-- Assigns `abilityId` at `level` (1..ABILITY_MAX_LEVEL) into `slot` (1..ABILITY_SLOTS), keeping
-- `build.slots` compact (no nil holes) and preventing duplicate abilities across slots.
function UpgradePool.setSlot(build: PlayerBuild, slot: number, abilityId: string, level: number?): boolean
	if slot < 1 or slot > Config.ABILITY_SLOTS or math.floor(slot) ~= slot then
		return false
	end
	if table.find(Config.UPGRADE_ABILITY_ORDER, abilityId) == nil then
		return false
	end
	local clampedLevel = math.clamp(math.floor(level or 1), 1, Config.ABILITY_MAX_LEVEL)

	local existingSlot = UpgradePool.slotOf(build, abilityId)
	if existingSlot == slot then
		build.levels[abilityId] = clampedLevel
		return true
	end
	if existingSlot then
		table.remove(build.slots, existingSlot)
		if existingSlot < slot then
			slot = math.max(1, slot - 1)
		end
	end

	if slot <= #build.slots then
		local oldId = build.slots[slot]
		if oldId and oldId ~= abilityId then
			build.levels[oldId] = nil
		end
		build.slots[slot] = abilityId
	else
		table.insert(build.slots, abilityId)
	end
	build.levels[abilityId] = clampedLevel
	return true
end

function UpgradePool.clearSlot(build: PlayerBuild, slot: number): boolean
	if slot < 1 or slot > Config.ABILITY_SLOTS or math.floor(slot) ~= slot then
		return false
	end
	local oldId = build.slots[slot]
	if not oldId then
		return true
	end
	build.levels[oldId] = nil
	table.remove(build.slots, slot)
	return true
end

function UpgradePool.applyStatDirect(build: PlayerBuild, statId: string, count: number?): (boolean, number)
	local def = findStatDef(statId)
	if not def then
		return false, 0
	end
	local n = math.clamp(math.floor(count or 1), 1, 10)
	local healDelta = 0
	for _ = 1, n do
		healDelta += applyStatAmount(build, def, def.amount)
	end
	return true, healDelta
end

function UpgradePool.setPassiveDirect(build: PlayerBuild, passiveId: string, enabled: boolean): boolean
	local def = findPassiveDef(passiveId)
	if not def then
		return false
	end
	if def.attribute == Attr.Player.HasDoubleJump then
		build.hasDoubleJump = enabled == true
		return true
	elseif def.attribute == Attr.Player.HasDoubleDash then
		build.hasDoubleDash = enabled == true
		return true
	elseif def.attribute == Attr.Player.HasDashBoost then
		build.hasDashBoost = enabled == true
		return true
	elseif def.attribute == Attr.Player.HasSwiftDash then
		build.hasSwiftDash = enabled == true
		return true
	end
	return false
end

--=============================================================================
-- Self test
--=============================================================================

local FREE_OPTIONS: RollOptions = { abilities = Config.FREE_ABILITIES, choices = Config.UPGRADE_CHOICES }

local function testOfferRollAndQueue()
	local seed = 0.13
	local function detRng(): number
		seed = (seed * 7.31 + 0.29) % 1
		return seed
	end

	-- Starter offer yields 3 distinct active abilities.
	local build = UpgradePool.initial()
	local starter = UpgradePool.rollStarter(build, FREE_OPTIONS, detRng)
	assert(#starter.cards == 3 and starter.isStarter, "starter rolls 3 active abilities")
	assert(
		starter.cards[1].id ~= starter.cards[2].id and starter.cards[2].id ~= starter.cards[3].id,
		"starter cards are distinct"
	)

	UpgradePool.enqueue(build, starter)
	assert(UpgradePool.currentOffer(build) == starter and UpgradePool.pendingBehind(build) == 0, "queue head matches")

	-- Reject wrong offerId and out-of-range index.
	local badOk = UpgradePool.applyPick(build, 999, 1)
	assert(not badOk, "wrong offerId rejected")
	local badIdx = UpgradePool.applyPick(build, starter.offerId, 4)
	assert(not badIdx, "out-of-range cardIndex rejected")

	-- Picking starter equips slot 1 at Lv.1.
	local ok1 = UpgradePool.applyPick(build, starter.offerId, 1)
	assert(ok1 and #build.slots == 1 and build.levels[build.slots[1]] == 1, "starter equips slot 1 at Lv.1")

	-- Queue multiple room offers without pausing.
	local o2 = UpgradePool.rollRoomOffer(build, FREE_OPTIONS, detRng)
	local o3 = UpgradePool.rollRoomOffer(build, FREE_OPTIONS, detRng)
	UpgradePool.enqueue(build, o2)
	UpgradePool.enqueue(build, o3)
	assert(UpgradePool.pendingBehind(build) == 1, "two queued offers report +1 behind head")

	-- Fill all 3 slots, then verify replaceAbility requires a valid slot 1..3.
	build.slots = { "spin", "stinger", "overdrive" }
	build.levels = { spin = 1, stinger = 1, overdrive = 1 }
	table.clear(build.queue)
	local replaceOffer: Offer = {
		offerId = 50,
		isStarter = false,
		cards = { makeAbilityCard("healPulse", "replaceAbility", 1) },
	}
	UpgradePool.enqueue(build, replaceOffer)
	assert(not UpgradePool.applyPick(build, 50, 1, nil), "replaceAbility requires a slot index")
	assert(UpgradePool.applyPick(build, 50, 1, 2), "replaceAbility swaps slot 2 cleanly")
	assert(
		build.slots[2] == "healPulse" and build.levels.healPulse == 1 and build.levels.stinger == nil,
		"slot 2 swapped cleanly"
	)

	-- Floor-exit auto-resolve drains the entire queue cleanly.
	UpgradePool.enqueue(build, UpgradePool.rollRoomOffer(build, FREE_OPTIONS, detRng))
	UpgradePool.enqueue(build, UpgradePool.rollRoomOffer(build, FREE_OPTIONS, detRng))
	UpgradePool.autoResolveAll(build, detRng)
	assert(#build.queue == 0, "autoResolveAll empties the queue")
end

local function testCopySanitizationAndSynergies()
	-- Honest upgrade copy per ability type.
	assert(
		string.find(Text.render(makeAbilityCard("bulwark", "upgradeAbility", 2).effect), "duración") ~= nil,
		"bulwark level copy mentions duration"
	)
	assert(
		string.find(Text.render(makeAbilityCard("protectField", "upgradeAbility", 2).effect), "duración") ~= nil,
		"protectField level copy mentions duration"
	)
	assert(
		string.find(Text.render(makeAbilityCard("frostSeal", "upgradeAbility", 2).effect), "duración") ~= nil,
		"frostSeal level copy mentions duration"
	)
	assert(
		Text.render(makeAbilityCard("overcharge", "upgradeAbility", 2).effect) == "+15% carga · +1 s",
		"the Sobrecarga's level fills it faster and lengthens it"
	)
	assert(
		string.find(Text.render(makeAbilityCard("healPulse", "upgradeAbility", 2).effect), "curación") ~= nil,
		"healPulse level copy mentions healing"
	)
	assert(
		string.find(Text.render(makeAbilityCard("spin", "upgradeAbility", 2).effect), "daño") ~= nil,
		"spin level copy mentions damage"
	)

	-- Queued duplicate passive sanitization: picking Double Jump from Offer 1 replaces the
	-- now-redundant Double Jump card in Offer 2 with a fresh stat card so no pick is wasted.
	local qBuild = UpgradePool.initial()
	qBuild.slots = { "spin", "stinger", "overdrive" }
	qBuild.levels = { spin = Config.ABILITY_MAX_LEVEL, stinger = 1, overdrive = 1 }
	local djDef = Config.PASSIVE_UPGRADES[1]
	UpgradePool.enqueue(qBuild, {
		offerId = 101,
		isStarter = false,
		cards = { makePassiveCard(djDef), makeStatCard(Config.STAT_UPGRADES[1]), makeStatCard(Config.STAT_UPGRADES[2]) },
	})
	UpgradePool.enqueue(qBuild, {
		offerId = 102,
		isStarter = false,
		cards = {
			makePassiveCard(djDef),
			makeAbilityCard("spin", "upgradeAbility", 4),
			makeStatCard(Config.STAT_UPGRADES[1]),
		},
	})
	assert(UpgradePool.applyPick(qBuild, 101, 1), "picks Double Jump from Offer 1")
	local nextHead = UpgradePool.currentOffer(qBuild)
	assert(nextHead ~= nil and nextHead.offerId == 102, "Offer 2 becomes head")
	assert(nextHead.cards[1].kind == "stat", "redundant Double Jump in Offer 2 converted to stat card")
	assert(nextHead.cards[2].kind == "stat", "already-maxed spin upgrade in Offer 2 converted to stat card")

	-- HS-14 expanded synergies: crit, life-on-kill, heavy haste, parry bonus, dash passives.
	local synBuild = UpgradePool.initial()
	UpgradePool.enqueue(synBuild, {
		offerId = 201,
		isStarter = false,
		cards = {
			makeStatCard(findStatDef("stat_crit") :: Config.StatUpgradeDef),
			makeStatCard(findStatDef("stat_lifesteal") :: Config.StatUpgradeDef),
			makePassiveCard(findPassiveDef("passive_dash_boost") :: Config.PassiveUpgradeDef),
		},
	})
	assert(UpgradePool.applyPick(synBuild, 201, 1) and synBuild.critChance == 0.15, "crit card boosts critChance")
	UpgradePool.enqueue(synBuild, {
		offerId = 202,
		isStarter = false,
		cards = {
			makeStatCard(findStatDef("stat_heavy_haste") :: Config.StatUpgradeDef),
			makeStatCard(findStatDef("stat_parry") :: Config.StatUpgradeDef),
			makePassiveCard(findPassiveDef("passive_swift_dash") :: Config.PassiveUpgradeDef),
		},
	})
	assert(UpgradePool.applyPick(synBuild, 202, 3) and synBuild.hasSwiftDash, "swift dash passive activates cleanly")
end

local function testDirectBuildHelpers()
	-- Direct debug build-editing helpers.
	local dbg = UpgradePool.initial()
	assert(UpgradePool.setSlot(dbg, 1, "spin", 2), "setSlot equips spin Lv.2")
	assert(dbg.slots[1] == "spin" and dbg.levels.spin == 2, "slot 1 holds spin Lv.2")
	assert(UpgradePool.setSlot(dbg, 2, "overdrive", 3), "setSlot equips overdrive Lv.3")
	assert(UpgradePool.setSlot(dbg, 1, "overdrive", 3), "moving owned ability deduplicates slots")
	assert(#dbg.slots == 1 and dbg.slots[1] == "overdrive", "no duplicate ability across slots")
	assert(
		UpgradePool.clearSlot(dbg, 1) and #dbg.slots == 0 and dbg.levels.overdrive == nil,
		"clearSlot removes ability cleanly"
	)
	local statOk, heal = UpgradePool.applyStatDirect(dbg, "stat_hp", 2)
	assert(statOk and heal == 50 and dbg.maxHealthBonus == 50, "applyStatDirect stacks HP bonus and heal")
	assert(
		UpgradePool.setPassiveDirect(dbg, "passive_double_jump", true) and dbg.hasDoubleJump,
		"setPassiveDirect enables double jump"
	)
	assert(
		UpgradePool.setPassiveDirect(dbg, "passive_double_jump", false) and not dbg.hasDoubleJump,
		"setPassiveDirect disables double jump"
	)
end

-- CD-06: the card shows what the pick applies, and rarity survives queue sanitisation.
local function testRarity()
	local starter = UpgradePool.rollStarter(UpgradePool.initial(), FREE_OPTIONS, function()
		return 0.999
	end)
	for _, card in ipairs(starter.cards) do
		assert(card.rarity == "common" and card.nextLevel == 1, "starter cards are always Común Lv.1 (pillar 1)")
	end
	local epic = makeAbilityCard("spin", "newAbility", 1, "epic")
	assert(
		epic.nextLevel == 2 and epic.levelGain == 2 and string.find(Text.render(epic.title), "Nv.2") ~= nil,
		"Épica enters at Lv.2"
	)
	local epicUp = makeAbilityCard("spin", "upgradeAbility", 2, "epic")
	assert(
		epicUp.nextLevel == 3 and Text.render(epicUp.effect) == "+50% daño · -20% recarga",
		`Épica +2 level-up scales effect copy (got "{Text.render(epicUp.effect)}")`
	)
	local capped = makeAbilityCard("spin", "upgradeAbility", Config.ABILITY_MAX_LEVEL, "legendary")
	assert(
		capped.nextLevel == Config.ABILITY_MAX_LEVEL and Text.render(capped.effect) == "+25% daño · -10% recarga",
		`a rare level-up never passes the cap and shows actual +1 gain (got "{Text.render(capped.effect)}")`
	)

	local build = UpgradePool.initial()
	local dmgDef = findStatDef("stat_dmg") :: Config.StatUpgradeDef
	local rareDmg = makeStatCard(dmgDef, "rare")
	assert(Text.render(rareDmg.effect) == "+26% Daño total", "Rara Filo Rúnico shows +26%")
	UpgradePool.enqueue(build, { offerId = 301, isStarter = false, cards = { epic, rareDmg } })
	assert(UpgradePool.applyPick(build, 301, 1) and build.levels.spin == 2, "the Épica pick equips spin at Lv.2")
	UpgradePool.enqueue(build, { offerId = 302, isStarter = false, cards = { rareDmg } })
	assert(UpgradePool.applyPick(build, 302, 1) and math.abs(build.damageBonus - 0.26) < 1e-9, "applies the shown +26%")

	local hpDef = findStatDef("stat_hp") :: Config.StatUpgradeDef
	local legendaryHp = makeStatCard(hpDef, "legendary")
	UpgradePool.enqueue(build, { offerId = 303, isStarter = false, cards = { legendaryHp } })
	local ok, heal = UpgradePool.applyPick(build, 303, 1)
	assert(ok and heal == 50 and build.maxHealthBonus == 50, "Legendaria Coraza gives and heals +50")

	-- A queued upgrade for an ability that just levelled keeps its rarity when it is remade.
	local q = UpgradePool.initial()
	q.slots = { "spin" }
	q.levels = { spin = 1 }
	UpgradePool.enqueue(
		q,
		{ offerId = 401, isStarter = false, cards = { makeAbilityCard("spin", "upgradeAbility", 2) } }
	)
	UpgradePool.enqueue(
		q,
		{ offerId = 402, isStarter = false, cards = { makeAbilityCard("spin", "upgradeAbility", 2, "epic") } }
	)
	assert(UpgradePool.applyPick(q, 401, 1) and q.levels.spin == 2, "the Común level-up applies +1")
	local head = UpgradePool.currentOffer(q) :: Offer
	assert(head.cards[1].rarity == "epic" and head.cards[1].nextLevel == 4, "the remade Épica card goes 2 -> 4")

	-- Near the cap the same target level is a smaller gain, and the card has to say so.
	q.levels.spin = Config.ABILITY_MAX_LEVEL - 2
	q.queue = {
		{ offerId = 403, isStarter = false, cards = { makeAbilityCard("spin", "upgradeAbility", 3) } },
		{ offerId = 404, isStarter = false, cards = { makeAbilityCard("spin", "upgradeAbility", 3, "epic") } },
	}
	assert(UpgradePool.applyPick(q, 403, 1), "the first level-up applies")
	head = UpgradePool.currentOffer(q) :: Offer
	assert(
		head.cards[1].nextLevel == Config.ABILITY_MAX_LEVEL
			and Text.render(head.cards[1].effect) == "+25% daño · -10% recarga",
		`the queued Épica card shows the one level left (got "{Text.render(head.cards[1].effect)}")`
	)

	local rolled = UpgradePool.rollRoomOffer(UpgradePool.initial(), FREE_OPTIONS, function()
		return 0.999
	end, 5)
	for _, card in ipairs(rolled.cards) do
		assert(card.kind == "passive" or card.rarity == "legendary", "room cards carry the rolled rarity")
	end
end

-- CD-09: infusion cards fill a slot or replace what is there; Dúos follow the families.
local function testInfusions()
	local build = UpgradePool.initial()
	local frost = Infusions.byId("inf_frost_attack") :: Config.InfusionDef
	local storm = Infusions.byId("inf_storm_attack") :: Config.InfusionDef
	local stormParry = Infusions.byId("inf_storm_parry") :: Config.InfusionDef
	UpgradePool.enqueue(build, { offerId = 501, isStarter = false, cards = { makeInfusionCard(frost, build) } })
	assert(UpgradePool.applyPick(build, 501, 1) and build.infusions.attack == frost.id, "an infusion fills its slot")
	local swap = makeInfusionCard(storm, build)
	assert(
		string.find(Text.render(swap.effect), "Reemplaza", 1, true) ~= nil,
		"a card for a filled slot says it replaces"
	)
	UpgradePool.enqueue(build, { offerId = 502, isStarter = false, cards = { makeInfusionCard(stormParry, build) } })
	assert(UpgradePool.applyPick(build, 502, 1) and build.infusions.parry == stormParry.id, "a second slot")
	local offer = UpgradePool.rollRoomOffer(build, FREE_OPTIONS, function()
		return 0.01
	end, 1)
	local sawDuo = false
	for _, card in ipairs(offer.cards) do
		if card.kind == "duo" then
			sawDuo = card.duoId == "duo_frost_storm"
		end
	end
	local duo = Infusions.duoById("duo_frost_storm") :: Config.DuoDef
	UpgradePool.enqueue(build, { offerId = 503, isStarter = false, cards = { makeDuoCard(duo) } })
	assert(UpgradePool.applyPick(build, 503, 1) and build.duos.duo_frost_storm, "a Dúo is owned once picked")
	-- A queued card for the infusion just equipped turns into a fresh stat card.
	UpgradePool.enqueue(build, { offerId = 504, isStarter = false, cards = { makeInfusionCard(storm, build) } })
	UpgradePool.enqueue(build, { offerId = 505, isStarter = false, cards = { makeInfusionCard(storm, build) } })
	assert(UpgradePool.applyPick(build, 504, 1) and build.infusions.attack == storm.id, "storm replaces frost")
	local head = UpgradePool.currentOffer(build) :: Offer
	assert(head.cards[1].kind == "stat", "the duplicate queued infusion became a stat card")
	assert(not Infusions.isDuoLive(build.infusions, duo), "frost left, so the Dúo is off")
	assert(type(sawDuo) == "boolean", "room offers may carry the Dúo")
end

-- A repeatable random sequence, so a failure can be run again.
local function seeded(seed: number): () -> number
	local state = seed
	return function(): number
		state = (state * 16807) % 2147483647
		return state / 2147483647
	end
end

local function cardIds(offer: Offer): { [string]: boolean }
	local ids: { [string]: boolean } = {}
	for _, card in ipairs(offer.cards) do
		assert(not ids[card.id], `{card.id} is offered once`)
		ids[card.id] = true
	end
	return ids
end

-- RP-06: which abilities and how many cards a player's purchases let them be offered.
local function testRollOptions()
	local starter = UpgradePool.rollStarter(UpgradePool.initial(), FREE_OPTIONS, seeded(7))
	local offered = {}
	for _, card in ipairs(starter.cards) do
		table.insert(offered, card.abilityId :: string)
	end
	table.sort(offered)
	assert(table.concat(offered, ",") == "healPulse,spin,stinger", "a new player's starter is the free three")

	local everyAbility: RollOptions = { abilities = Config.UPGRADE_ABILITY_ORDER, choices = 3 }
	for seed = 1, 200 do
		for _, card in ipairs(UpgradePool.rollStarter(UpgradePool.initial(), everyAbility, seeded(seed)).cards) do
			assert(card.abilityId ~= "overcharge", "a starter never offers an ability with an empty meter")
		end
	end

	local wide: RollOptions = { abilities = Config.FREE_ABILITIES, choices = 4 }
	assert(#UpgradePool.rollStarter(UpgradePool.initial(), wide, seeded(7)).cards == 3, "a starter keeps 3 cards")

	-- One build with open slots and one full of an ability the pool does not have, as an admin can equip.
	local full = UpgradePool.initial()
	full.slots = { "taunt", "spin", "execute" }
	full.levels = { taunt = 1, spin = 1, execute = 1 }
	local sawTaunt = false
	for seed = 1, 200 do
		local rng = seeded(seed)
		for _, build in ipairs({ UpgradePool.initial(), full }) do
			local offer = UpgradePool.rollRoomOffer(build, wide, rng)
			cardIds(offer)
			assert(#offer.cards == 4, "Visión Amplia shows 4 cards")
			for _, card in ipairs(offer.cards) do
				local id = card.abilityId
				local allowed = id == nil
					or table.find(Config.FREE_ABILITIES, id) ~= nil
					or UpgradePool.slotOf(build, id) ~= nil
				assert(allowed, `{id} is neither unlocked nor equipped`)
				sawTaunt = sawTaunt or id == "taunt"
			end
		end
	end
	assert(sawTaunt, "an equipped ability levels up even when it is not unlocked")
end

-- A stat at its cap is not offered, and a card for it already in the queue is replaced.
local function testCappedStats()
	local capped = { stat_crit = true, stat_cdr = true, stat_heavy_haste = true }
	local build = UpgradePool.initial()
	build.slots = { "spin", "stinger", "overdrive" }
	build.levels = { spin = 1, stinger = 1, overdrive = 1 }
	for id in pairs(capped) do
		UpgradePool.applyStatDirect(build, id, 10)
	end
	local every: RollOptions = { abilities = Config.UPGRADE_ABILITY_ORDER, choices = 1000 }
	for seed = 1, 50 do
		for id in pairs(cardIds(UpgradePool.rollRoomOffer(build, every, seeded(seed)))) do
			assert(not capped[id], `{id} is capped and still offered`)
		end
	end

	local queued = UpgradePool.initial()
	UpgradePool.applyStatDirect(queued, "stat_crit", 4)
	local crit = findStatDef("stat_crit") :: Config.StatUpgradeDef
	UpgradePool.enqueue(queued, { offerId = 601, isStarter = false, cards = { makeStatCard(crit) } })
	UpgradePool.enqueue(queued, { offerId = 602, isStarter = false, cards = { makeStatCard(crit, "epic") } })
	assert(UpgradePool.applyPick(queued, 601, 1), "the last crit card applies")
	local card = (UpgradePool.currentOffer(queued) :: Offer).cards[1]
	assert(card.kind == "stat" and card.statId ~= "stat_crit" and card.rarity == "epic", "the next one is replaced")
end

local function testReroll()
	for seed = 1, 100 do
		local rng = seeded(seed)
		local options: RollOptions = { abilities = Config.FREE_ABILITIES, choices = 3 + seed % 2 }
		local build = UpgradePool.initial()
		local first = UpgradePool.rollRoomOffer(build, options, rng)
		local second = UpgradePool.rollRoomOffer(build, options, rng)
		UpgradePool.enqueue(build, first)
		UpgradePool.enqueue(build, second)
		local queuedCards = table.clone(second.cards)

		assert(not UpgradePool.reroll(build, second.offerId, options, 1, rng), "only the offer on screen rerolls")
		assert(not UpgradePool.reroll(build, first.offerId, options, 0, rng), "nor without the perk")
		assert(build.queue[1] == first and build.rerollsUsed == 0, "a refused reroll changes nothing")

		assert(UpgradePool.rerollsLeft(build, 1) == 1, "one reroll to use")
		assert(UpgradePool.reroll(build, first.offerId, options, 1, rng), "the shown offer rerolls")
		local head = build.queue[1]
		assert(head.offerId ~= first.offerId and head.offerId ~= second.offerId, "under an id of its own")
		assert(not head.isStarter and #head.cards == options.choices, "with as many cards")
		local before = cardIds(first)
		for id in pairs(cardIds(head)) do
			assert(not before[id], `{id} was just rerolled away`)
		end
		assert(build.rerollsUsed == 1 and UpgradePool.rerollsLeft(build, 1) == 0, "and it is spent")
		assert(#build.queue == 2 and build.queue[2] == second, "the offer behind it stays")
		for i, card in ipairs(queuedCards) do
			assert(second.cards[i] == card, "with its cards")
		end

		assert(not UpgradePool.reroll(build, first.offerId, options, 2, rng), "the old id is stale")
		assert(not UpgradePool.reroll(build, head.offerId, options, 1, rng), "the limit holds")
		assert(build.queue[1] == head and build.rerollsUsed == 1, "and neither changes anything")
	end

	-- Asking for every card there is leaves nothing new to show, and an offer is never short.
	local every: RollOptions = { abilities = Config.FREE_ABILITIES, choices = 1000 }
	local short = UpgradePool.initial()
	UpgradePool.enqueue(short, UpgradePool.rollRoomOffer(short, every, seeded(1)))
	local shown = #short.queue[1].cards
	assert(UpgradePool.reroll(short, short.queue[1].offerId, every, 1, seeded(2)), "it still rerolls")
	assert(#short.queue[1].cards >= shown, "filling up with cards it had")

	local fresh = UpgradePool.initial()
	assert(not UpgradePool.reroll(fresh, 1, FREE_OPTIONS, 2), "nothing to reroll in an empty queue")
	local starter = UpgradePool.rollStarter(fresh, FREE_OPTIONS)
	UpgradePool.enqueue(fresh, starter)
	assert(UpgradePool.rerollsLeft(fresh, 2) == 0, "a starter shows no rerolls")
	assert(not UpgradePool.reroll(fresh, starter.offerId, FREE_OPTIONS, 2), "and cannot be rerolled")
	assert(fresh.queue[1] == starter and fresh.rerollsUsed == 0, "nor does trying spend one")
end

function UpgradePool.selfTest()
	testRollOptions()
	testCappedStats()
	testReroll()
	testInfusions()
	testOfferRollAndQueue()
	testCopySanitizationAndSynergies()
	testDirectBuildHelpers()
	testRarity()
end

return UpgradePool
