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
local Text = require(Shared.core.Text)
local Prompts = require(Shared.features.controls.Prompts)
local Infusions = require(Shared.features.upgrades.Infusions)

local UpgradeStore = {}

export type CardKind = "newAbility" | "upgradeAbility" | "replaceAbility" | "stat" | "passive" | "infusion" | "duo"

export type CardData = {
	id: string,
	kind: CardKind,
	title: string,
	effect: string,
	-- What a narrow card says instead, when its words do not fit one (`UpgradeStore.read`).
	briefTitle: string?,
	briefEffect: string?,
	-- An infusion whose slot already holds another.
	replacesInfusion: boolean?,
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

-- The colour a card is framed in: its rarity's above Común, or its family's for an infusion and a Dúo. Nil
-- for the rest, which stay plain so the colour means something when it does appear.
function UpgradeStore.tone(card: CardData): Color3?
	local def = card.rarity and Config.UPGRADE_RARITIES[card.rarity]
	if def and card.rarity ~= "common" then
		return def.color
	end
	local hasFamily = card.kind == "infusion" or card.kind == "duo"
	return if hasFamily and typeof(card.color) == "Color3" then card.color else nil
end

-- The line inside an infusion's frame, which no rarity has: one of the families has a rarity's colour. A Dúo's
-- is its second family's. Nil for every other card.
function UpgradeStore.trim(card: CardData): Color3?
	if card.kind == "infusion" then
		return UpgradeStore.tone(card)
	elseif card.kind ~= "duo" then
		return nil
	end
	local duo = Infusions.duoById(card.id)
	return if duo then Config.INFUSION_FAMILIES[duo.families[2]].color else UpgradeStore.tone(card)
end

function UpgradeStore.isGlowing(card: CardData): boolean
	return card.rarity == "epic" or card.rarity == "legendary"
end

-- The small label on a card: its kind, prefixed by its rarity above Común ("Épica · Habilidad"). The card puts
-- it in capitals. A narrow one (`isBrief`) has room for one of them, and so has any card beside "Legendaria":
-- that it replaces something, or else its rarity, or else its kind.
function UpgradeStore.categoryLabel(card: CardData, willReplace: boolean?, isBrief: boolean?): string
	local replaces = willReplace == true or card.kind == "replaceAbility"
	local kind = Text.t(`upgrades.kind.{if replaces then "replaceAbility" else card.kind}`)
	local isRare = card.rarity and Config.UPGRADE_RARITIES[card.rarity] and card.rarity ~= "common"
	local rarity = if isRare then Text.t(`rarity.{card.rarity}`) else nil
	if rarity and not isBrief and card.rarity ~= "legendary" then
		return `{rarity} · {kind}`
	elseif replaces or not (rarity or isBrief) then
		return kind
	elseif rarity then
		return rarity
	elseif card.replacesInfusion then
		return Text.t("upgrades.kind.replaceAbility")
	elseif card.kind == "upgradeAbility" and card.nextLevel then
		return Text.t("upgrades.levelUp", { level = card.nextLevel })
	end
	return kind
end

local function briefOf(message: any): string?
	local key = `{message.key}.brief`
	return if Text.has(key) then Text.t(key, message.args) else nil
end

-- The server says what a card does as messages: puts them in this player's words, whole and for a narrow card.
function UpgradeStore.read(card: any)
	local title, effect = card.title, card.effect
	card.replacesInfusion = effect.key == "card.replacesInfusion"
	-- A narrow card says the level, and that it replaces something, in its label.
	card.briefTitle = if title.key == "card.abilityLevel"
		then briefOf(title.args.name) or Text.render(title.args.name)
		else briefOf(title)
	card.briefEffect = if card.replacesInfusion then Text.render(effect.args.effect) else briefOf(effect)
	card.title = Text.render(title)
	card.effect = Text.render(effect)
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
		title = "Santuario",
		effect = "Zona curativa",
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

	assert(UpgradeStore.categoryLabel(cardNew, false) == "Habilidad", "newAbility label")
	assert(
		UpgradeStore.categoryLabel(cardNew, true) == "Reemplazar",
		"queued newAbility into full slots says that it replaces"
	)
	assert(UpgradeStore.categoryLabel(cardReplace) == "Reemplazar", "replaceAbility label")
	assert(UpgradeStore.categoryLabel(cardUpgrade) == "Subir nivel", "upgradeAbility label")
	assert(UpgradeStore.categoryLabel(cardStat) == "Estadística", "stat label")
	assert(UpgradeStore.categoryLabel(cardPassive) == "Pasiva", "passive label")

	local epicStat = table.clone(cardStat)
	epicStat.rarity = "epic"
	assert(UpgradeStore.categoryLabel(epicStat) == "Épica · Estadística", "rarity prefixes the label")
	assert(UpgradeStore.tone(epicStat) == Config.UPGRADE_RARITIES.epic.color, "Épica frames in violet")
	assert(UpgradeStore.isGlowing(epicStat) and not UpgradeStore.isGlowing(cardStat), "and glows")
	local commonStat = table.clone(cardStat)
	commonStat.rarity = "common"
	assert(UpgradeStore.categoryLabel(commonStat) == "Estadística", "Común adds no prefix")
	assert(UpgradeStore.tone(commonStat) == nil and UpgradeStore.tone(cardStat) == nil, "Común stays plain")
	local infusion = table.clone(commonStat)
	infusion.kind = "infusion"
	infusion.color = Config.INFUSION_FAMILIES.frost.color
	assert(UpgradeStore.tone(infusion) == infusion.color, "an infusion has its family's colour")
	assert(
		UpgradeStore.trim(infusion) == infusion.color and UpgradeStore.trim(epicStat) == nil,
		"and a line no rarity has"
	)

	assert(UpgradeStore.categoryLabel(epicStat, false, true) == "Épica", "a narrow card keeps the rarity")
	assert(UpgradeStore.categoryLabel(cardUpgrade, false, true) == "Subir a Nv.2", "or the level")
	local epicReplace = table.clone(cardReplace)
	epicReplace.rarity = "epic"
	assert(UpgradeStore.categoryLabel(epicReplace, true, true) == "Reemplazar", "but first that it replaces")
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

local function testReading()
	local swap: any = {
		title = Text.msg("infusion.inf_plague_dash.title"),
		effect = Text.msg("card.replacesInfusion", {
			title = Text.msg("infusion.inf_storm_dash.title"),
			effect = Text.msg("infusion.inf_plague_dash.effect"),
		}),
	}
	UpgradeStore.read(swap)
	assert(string.find(swap.effect, "Paso Relámpago", 1, true) ~= nil, "a wide card names what is lost")
	assert(swap.replacesInfusion and swap.briefEffect == "El Dash envenena alrededor", "a narrow one, what it does")
	local level: any = {
		title = Text.msg("card.abilityLevel", { name = Text.msg("ability.taunt.name"), level = 3 }),
		effect = Text.msg("ability.taunt.effect"),
	}
	UpgradeStore.read(level)
	assert(level.title == "Rugido Nv.3" and level.briefTitle == "Rugido", "the level leaves a narrow title")
	assert(level.briefEffect == nil, "an effect that fits has no other")
end

function UpgradeStore.selfTest()
	testReading()
	local cardNew, cardUpgrade, cardReplace, cardStat, cardPassive = makeSampleCards()
	testSlotRulesAndLabels(cardNew, cardUpgrade, cardReplace, cardStat, cardPassive)
	testOfferStateTransitions(cardNew, cardUpgrade, cardReplace)
	testRerollAndFourthCard(cardNew, cardUpgrade, cardReplace, cardStat)
end

return UpgradeStore
