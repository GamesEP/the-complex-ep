--!strict
--[[
	Client-owned reactive store for the zero-pause UpgradeChoice banner (plans/roadmap.md VS-20).

	Pure Luau Charm atoms — no Roblox services or remotes — so `make test ONLY=ui` exercises offer
	updates, queue depth tracking, 3-slot replace mode transitions, and resets offline.
	`UpgradeChoice.luau` connects `Remotes.UpgradeOffer` and calls `setServerState`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Prompts = require(Shared.features.controls.Prompts)

local UpgradeStore = {}

export type CardKind = "newAbility" | "upgradeAbility" | "replaceAbility" | "stat" | "passive" | "infusion" | "duo"

export type CardData = {
	id: string,
	kind: CardKind,
	title: string,
	effect: string,
	category: string,
	abilityId: string?,
	nextLevel: number?,
	color: any,
	-- `Config.UPGRADE_RARITIES` key (CD-06); absent reads as Común.
	rarity: string?,
}

export type OfferData = {
	offerId: number,
	isStarter: boolean,
	cards: { CardData },
}

UpgradeStore.offer = Charm.atom(nil :: OfferData?)
UpgradeStore.pending = Charm.atom(0)
UpgradeStore.rerolls = Charm.atom(0)
-- When non-nil (an index into the offer's cards), the banner switches to the 3-slot replacement picker for that card.
UpgradeStore.replacingCardIndex = Charm.atom(nil :: number?)

-- Whether a pick hotkey has something to pick: a slot in the replace view, a card otherwise.
function UpgradeStore.isCardShown(index: number): boolean
	local cur = UpgradeStore.offer()
	if not cur then
		return false
	end
	local shown = if UpgradeStore.replacingCardIndex() then Config.ABILITY_SLOTS else #cur.cards
	return index >= 1 and index <= shown
end

function UpgradeStore.canReroll(): boolean
	local cur = UpgradeStore.offer()
	return cur ~= nil and not cur.isStarter and UpgradeStore.rerolls() > 0 and UpgradeStore.replacingCardIndex() == nil
end

local CARD_ACTIONS: { Prompts.Action } = { "card1", "card2", "card3", "card4" }

-- What `UpgradeChoice.bindHotkeys` keeps from the fight now, for whoever shows the fight's prompts.
UpgradeStore.takenActions = Charm.computed(function(): { Prompts.Action }
	local taken: { Prompts.Action } = {}
	for index, action in CARD_ACTIONS do
		if UpgradeStore.isCardShown(index) then
			table.insert(taken, action)
		end
	end
	if UpgradeStore.replacingCardIndex() then
		table.insert(taken, "back")
	end
	return taken
end)

function UpgradeStore.setServerState(offer: OfferData?, pending: number, rerolls: number)
	local prev = UpgradeStore.offer()
	local prevId = if prev then prev.offerId else nil
	local nextId = if offer then offer.offerId else nil

	UpgradeStore.offer(offer)
	UpgradeStore.pending(math.max(math.floor(pending or 0), 0))
	UpgradeStore.rerolls(math.max(math.floor(rerolls or 0), 0))
	if prevId ~= nextId or offer == nil then
		UpgradeStore.replacingCardIndex(nil)
	end
end

function UpgradeStore.beginReplace(cardIndex: number): boolean
	local cur = UpgradeStore.offer()
	if not cur then
		return false
	end
	local idx = math.floor(cardIndex)
	if idx < 1 or idx > #cur.cards then
		return false
	end
	UpgradeStore.replacingCardIndex(idx)
	return true
end

function UpgradeStore.cancelReplace()
	UpgradeStore.replacingCardIndex(nil)
end

function UpgradeStore.reset()
	UpgradeStore.offer(nil)
	UpgradeStore.pending(0)
	UpgradeStore.rerolls(0)
	UpgradeStore.replacingCardIndex(nil)
end

-- Matches `UpgradePool.applyPick`: returns true when picking `card` requires choosing one of the
-- `Config.ABILITY_SLOTS` active slots to replace (`replaceAbility`, or a queued `newAbility`
-- whose slots filled up before the player picked it).
function UpgradeStore.needsSlotReplacement(card: CardData, ownedSlots: { string }): boolean
	if card.kind == "replaceAbility" then
		return card.abilityId ~= nil
	end
	if card.kind ~= "newAbility" or not card.abilityId then
		return false
	end
	for i = 1, Config.ABILITY_SLOTS do
		local id = ownedSlots[i]
		if not id or id == "" or id == card.abilityId then
			return false
		end
	end
	return true
end

-- The frame colour for a card above Común, or nil to keep the card's own accent. Común stays plain
-- so the colour means something when it does appear.
function UpgradeStore.rarityColor(card: CardData): Color3?
	local def = card.rarity and Config.UPGRADE_RARITIES[card.rarity]
	if not def or card.rarity == "common" then
		return nil
	end
	return def.color
end

local function kindLabel(card: CardData, willReplace: boolean?): string
	if card.kind == "replaceAbility" or willReplace == true then
		return "REEMPLAZAR"
	elseif card.kind == "upgradeAbility" then
		return "SUBIR NIVEL"
	elseif card.kind == "newAbility" then
		return "HABILIDAD"
	elseif card.kind == "stat" then
		return "ESTADÍSTICA"
	elseif card.kind == "passive" then
		return "PASIVA"
	elseif card.kind == "infusion" then
		return "INFUSIÓN"
	elseif card.kind == "duo" then
		return "DÚO"
	end
	return string.upper(card.category)
end

-- The small label on a card: its kind, prefixed by its rarity above Común ("ÉPICA · HABILIDAD").
function UpgradeStore.categoryLabel(card: CardData, willReplace: boolean?): string
	local label = kindLabel(card, willReplace)
	local def = card.rarity and Config.UPGRADE_RARITIES[card.rarity]
	if def and card.rarity ~= "common" then
		return `{def.displayName} · {label}`
	end
	return label
end

local function makeSampleCards(): (CardData, CardData, CardData, CardData, CardData)
	local cardNew: CardData = {
		id = "newAbility_spin",
		kind = "newAbility",
		title = "Torbellino",
		effect = "Giro 360°",
		category = "ability",
		abilityId = "spin",
		nextLevel = 1,
		color = nil,
	}
	local cardUpgrade: CardData = {
		id = "upgradeAbility_taunt",
		kind = "upgradeAbility",
		title = "Rugido Nv.2",
		effect = "+25% daño · -10% recarga",
		category = "ability",
		abilityId = "taunt",
		nextLevel = 2,
		color = nil,
	}
	local cardReplace: CardData = {
		id = "replaceAbility_healPulse",
		kind = "replaceAbility",
		title = "Cambiar: Santuario",
		effect = "Reemplaza hueco · Zona curativa",
		category = "ability",
		abilityId = "healPulse",
		nextLevel = 1,
		color = nil,
	}
	local cardStat: CardData = {
		id = "stat_dmg",
		kind = "stat",
		title = "Filo Sobrecargado",
		effect = "+20% Daño total",
		category = "stat",
		color = nil,
	}
	local cardPassive: CardData = {
		id = "passive_double_jump",
		kind = "passive",
		title = "Doble Salto",
		effect = "Salto extra en el aire",
		category = "passive",
		color = nil,
	}
	return cardNew, cardUpgrade, cardReplace, cardStat, cardPassive
end

local function testSlotRulesAndLabels(
	cardNew: CardData,
	cardUpgrade: CardData,
	cardReplace: CardData,
	cardStat: CardData,
	cardPassive: CardData
)
	-- Slot replacement rules match server UpgradePool.applyPick.
	local emptySlots = { "", "", "" }
	local partialSlots = { "taunt", "stinger", "" }
	local fullSlots = { "taunt", "stinger", "overdrive" }
	local fullWithSpin = { "spin", "stinger", "overdrive" }

	assert(not UpgradeStore.needsSlotReplacement(cardNew, emptySlots), "newAbility into empty slots does not replace")
	assert(
		not UpgradeStore.needsSlotReplacement(cardNew, partialSlots),
		"newAbility into partial slots does not replace"
	)
	assert(
		UpgradeStore.needsSlotReplacement(cardNew, fullSlots),
		"queued newAbility into 3/3 full slots requires replacement"
	)
	assert(
		not UpgradeStore.needsSlotReplacement(cardNew, fullWithSpin),
		"queued newAbility already owned upgrades instead of replacing"
	)
	assert(UpgradeStore.needsSlotReplacement(cardReplace, fullSlots), "replaceAbility requires choosing a slot")
	assert(not UpgradeStore.needsSlotReplacement(cardUpgrade, fullSlots), "upgradeAbility never opens replace picker")
	assert(not UpgradeStore.needsSlotReplacement(cardStat, fullSlots), "stat card never opens replace picker")
	assert(not UpgradeStore.needsSlotReplacement(cardPassive, fullSlots), "passive card never opens replace picker")

	assert(UpgradeStore.categoryLabel(cardNew, false) == "HABILIDAD", "newAbility label")
	assert(
		UpgradeStore.categoryLabel(cardNew, true) == "REEMPLAZAR",
		"queued newAbility into full slots shows REEMPLAZAR"
	)
	assert(UpgradeStore.categoryLabel(cardReplace) == "REEMPLAZAR", "replaceAbility label")
	assert(UpgradeStore.categoryLabel(cardUpgrade) == "SUBIR NIVEL", "upgradeAbility label")
	assert(UpgradeStore.categoryLabel(cardStat) == "ESTADÍSTICA", "stat label")
	assert(UpgradeStore.categoryLabel(cardPassive) == "PASIVA", "passive label")

	local epicStat = table.clone(cardStat)
	epicStat.rarity = "epic"
	assert(UpgradeStore.categoryLabel(epicStat) == "ÉPICA · ESTADÍSTICA", "rarity prefixes the label")
	assert(UpgradeStore.rarityColor(epicStat) == Config.UPGRADE_RARITIES.epic.color, "Épica frames in violet")
	local commonStat = table.clone(cardStat)
	commonStat.rarity = "common"
	assert(UpgradeStore.categoryLabel(commonStat) == "ESTADÍSTICA", "Común adds no prefix")
	assert(
		UpgradeStore.rarityColor(commonStat) == nil and UpgradeStore.rarityColor(cardStat) == nil,
		"Común keeps the accent"
	)
end

local function testOfferStateTransitions(cardNew: CardData, cardUpgrade: CardData, cardReplace: CardData)
	UpgradeStore.reset()
	assert(not UpgradeStore.isCardShown(1), "starts with no active offer")
	assert(UpgradeStore.pending() == 0, "starts with 0 pending offers")
	assert(UpgradeStore.replacingCardIndex() == nil, "starts outside replace mode")

	local sampleOffer: OfferData = {
		offerId = 1,
		isStarter = true,
		cards = { cardNew, cardUpgrade, cardReplace },
	}

	UpgradeStore.setServerState(sampleOffer, 2, 0)
	assert(UpgradeStore.isCardShown(1), "an offer with cards shows the first")
	assert(UpgradeStore.pending() == 2, "tracks queued offers behind active offer")

	assert(UpgradeStore.beginReplace(3), "enters replace mode for valid card index")
	assert(UpgradeStore.replacingCardIndex() == 3, "stores selected card index for replacement")
	assert(not UpgradeStore.beginReplace(99), "rejects out-of-range card index")

	-- Same offerId update preserves replace mode; new offerId clears replace mode.
	UpgradeStore.setServerState(sampleOffer, 1, 0)
	assert(UpgradeStore.replacingCardIndex() == 3, "same offerId preserves replace mode")

	local nextOffer: OfferData = {
		offerId = 2,
		isStarter = false,
		cards = sampleOffer.cards,
	}
	UpgradeStore.setServerState(nextOffer, 0, 0)
	assert(UpgradeStore.replacingCardIndex() == nil, "advancing to a new offer clears replace mode")
	assert(UpgradeStore.pending() == 0, "pending updates to 0")

	assert(Config.UPGRADE_CHOICES == 3, "config keeps 3 upgrade choices")
	UpgradeStore.reset()
	assert(not UpgradeStore.isCardShown(1), "reset clears offer")
	assert(#UpgradeStore.takenActions() == 0, "and gives the fight its inputs back")
end

local function testRerollAndFourthCard(
	cardNew: CardData,
	cardUpgrade: CardData,
	cardReplace: CardData,
	cardStat: CardData
)
	local three = { cardNew, cardUpgrade, cardReplace }
	local four = { cardNew, cardUpgrade, cardReplace, cardStat }

	UpgradeStore.reset()
	assert(not UpgradeStore.canReroll() and not UpgradeStore.isCardShown(1), "no offer: every hotkey passes")

	UpgradeStore.setServerState({ offerId = 1, isStarter = true, cards = three }, 0, 2)
	assert(not UpgradeStore.canReroll(), "a starter offer cannot be rerolled")
	UpgradeStore.setServerState({ offerId = 2, isStarter = false, cards = three }, 0, 0)
	assert(not UpgradeStore.canReroll(), "no rerolls left")
	assert(UpgradeStore.isCardShown(3) and not UpgradeStore.isCardShown(4), "three cards show no fourth")

	UpgradeStore.setServerState({ offerId = 3, isStarter = false, cards = four }, 1, 2)
	assert(UpgradeStore.canReroll() and UpgradeStore.rerolls() == 2, "a room offer with rerolls left")
	assert(UpgradeStore.isCardShown(4) and not UpgradeStore.isCardShown(5), "the fourth card is shown")

	UpgradeStore.beginReplace(4)
	assert(not UpgradeStore.canReroll(), "no reroll while choosing a slot")
	assert(UpgradeStore.isCardShown(3) and not UpgradeStore.isCardShown(4), "the replace view shows the slots only")
	assert(table.concat(UpgradeStore.takenActions(), " ") == "card1 card2 card3 back", "and takes the way back too")

	UpgradeStore.setServerState({ offerId = 4, isStarter = false, cards = four }, 1, 1)
	assert(UpgradeStore.replacingCardIndex() == nil, "a rerolled offer closes the replace view")
	assert(UpgradeStore.canReroll(), "and can be rerolled again")

	UpgradeStore.reset()
	assert(UpgradeStore.rerolls() == 0, "reset clears the rerolls")
end

function UpgradeStore.selfTest()
	local cardNew, cardUpgrade, cardReplace, cardStat, cardPassive = makeSampleCards()
	testSlotRulesAndLabels(cardNew, cardUpgrade, cardReplace, cardStat, cardPassive)
	testOfferStateTransitions(cardNew, cardUpgrade, cardReplace)
	testRerollAndFourthCard(cardNew, cardUpgrade, cardReplace, cardStat)
end

return UpgradeStore
