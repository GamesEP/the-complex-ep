--!strict
--[[
	What the blessings panel says (plans/gdd/ui.md, Bendiciones): the group's two slots, what the player
	owns and what is for sale. Pure and with no state: what is owned and prepared is the server's, read
	from the attributes. See docs/monetization.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blessings = require(Shared.features.monetization.Blessings)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local BlessingChoice = {}

-- The part of `Products.Offer` and `ProductPurchase.Purchase` this reads.
export type Offer = { price: number?, status: string }
export type Purchase = { phase: string }

export type Member = {
	userId: number,
	name: string,
	isLocal: boolean,
	isLeader: boolean,
	order: number,
	armed: { [string]: string },
	charges: { [string]: number },
}

-- What the panel is drawn from.
export type Situation = {
	-- `Attr.Player.ProfileStatus` of the local player.
	profileStatus: string?,
	-- The local player's group, or only them.
	members: { Member },
	-- The local player's saved group revives and `Attr.Player.BoostEndsAt`.
	revives: number,
	boostEndsAt: number,
	-- Unix time.
	now: number,
	offers: { [string]: Offer },
	purchases: { [string]: Purchase },
}

export type Slot = { title: string, text: string, isFilled: boolean }

-- `slot` and `id` are what a press sends: the empty id disarms.
export type Arm = { slot: string, id: string, isArmed: boolean }

-- `isOffer` when a press opens Roblox's window; otherwise the label says why not.
export type Buy = { label: string, isOffer: boolean }

export type Row = {
	id: string,
	title: string,
	detail: { string },
	-- How much of it the player has: "×2", "42 MIN".
	owned: string?,
	-- The same as the server says it, for `ProductPurchase`.
	held: number,
	arm: Arm?,
	buy: Buy?,
	-- In Robux; nil while there is none to show.
	price: number?,
	-- Where its purchase is, or why it has no price.
	note: string?,
}

export type View = {
	-- There is something to buy, or something bought to see.
	isVisible: boolean,
	slots: { Slot },
	status: string,
	rows: { Row },
	-- The blessings the next run would have: "Filo + Fortuna".
	summary: string,
}

-- The offers that put a product on the list. One that is not for sale is there only if it is owned.
local LISTED: { [string]: boolean } = { waiting = true, loading = true, failed = true, offered = true }

local function localMember(situation: Situation): Member?
	for _, member in ipairs(situation.members) do
		if member.isLocal then
			return member
		end
	end
	return nil
end

-- Minutes of boost left, a started one counting whole; 0 once it is over.
function BlessingChoice.boostMinutes(endsAt: number, now: number): number
	return math.max(math.ceil((endsAt - now) / 60), 0)
end

-- How much the server says the player has of each product. Nothing until their profile is ready: the
-- attributes outlive one that stopped being it.
function BlessingChoice.held(situation: Situation): { [string]: number }
	local held: { [string]: number } = {}
	local me = localMember(situation)
	local isReady = situation.profileStatus == "ready"
	for _, id in ipairs(Config.PRODUCT_ORDER) do
		local amount = 0
		if not isReady then
			amount = 0
		elseif id == "groupRevive" then
			amount = situation.revives
		elseif id == "ashBoost" then
			amount = situation.boostEndsAt
		elseif me then
			amount = me.charges[id] or 0
		end
		held[id] = amount
	end
	return held
end

local function detailOf(id: string, offer: Offer?, purchase: Purchase?): { string }
	if purchase and purchase.phase == "paid" then
		return { Text.t("blessings.detail.paid") }
	elseif purchase and purchase.phase == "late" then
		return { Text.t("blessings.detail.late") }
	elseif not purchase and offer and offer.status == "failed" then
		return { Text.t("blessings.detail.failed") }
	end
	local effect = Text.t(`product.{id}.effect`, Config.PRODUCTS[id].shown)
	return if id == "ashBoost" then { effect, Text.t("blessings.detail.boost") } else { effect }
end

local function buyOf(offer: Offer?, purchase: Purchase?, isWindowOpen: boolean): Buy?
	if purchase then
		return { label = Text.t(`blessings.phase.{purchase.phase}`), isOffer = false }
	elseif not offer then
		return nil
	elseif offer.status == "offered" and offer.price then
		return { label = Text.t("blessings.buy", { price = offer.price }), isOffer = not isWindowOpen }
	elseif offer.status == "loading" then
		return { label = Text.t("blessings.buy.loading"), isOffer = false }
	elseif offer.status == "failed" then
		return { label = Text.t("blessings.buy.failed"), isOffer = false }
	end
	return nil
end

local function rowsOf(situation: Situation, options: { [string]: Blessings.Option }): { Row }
	local rows: { Row } = {}
	local held = BlessingChoice.held(situation)
	-- Roblox shows one window at a time.
	local isWindowOpen = false
	for _, purchase in pairs(situation.purchases) do
		isWindowOpen = isWindowOpen or purchase.phase == "window"
	end
	for _, id in ipairs(Config.PRODUCT_ORDER) do
		local offer = situation.offers[id]
		local purchase = situation.purchases[id]
		local owned: string? = nil
		if id == "ashBoost" then
			local minutes = BlessingChoice.boostMinutes(held[id], situation.now)
			owned = if minutes > 0 then Text.t("blessings.minutes", { n = minutes }) else nil
		elseif held[id] > 0 then
			owned = `×{held[id]}`
		end
		if owned or purchase or (offer and LISTED[offer.status]) then
			local option = options[id]
			local buy = buyOf(offer, purchase, isWindowOpen)
			local price = if not purchase and offer and offer.status == "offered" then offer.price else nil
			table.insert(rows, {
				id = id,
				title = Text.t(`product.{id}.title`),
				detail = detailOf(id, offer, purchase),
				owned = owned,
				held = held[id],
				arm = if option
					then { slot = option.slot, id = if option.isArmed then "" else id, isArmed = option.isArmed }
					else nil,
				buy = buy,
				price = price,
				note = if buy and not price then buy.label else nil,
			})
		end
	end
	return rows
end

local function statusOf(situation: Situation, options: { [string]: Blessings.Option }, me: Member?): string
	if situation.profileStatus == "unsaved" then
		return Text.t("blessings.status.unsaved")
	elseif situation.profileStatus ~= "ready" then
		return Text.t("blessings.status.loading")
	end
	local covered = if me then Blessings.coveredText(situation.members :: any, me.userId) else nil
	if covered then
		return covered
	elseif next(options) then
		return Text.t("blessings.status.choose")
	end
	return Text.t("blessings.status.charges")
end

function BlessingChoice.view(situation: Situation): View
	local me = localMember(situation)
	local options: { [string]: Blessings.Option } = {}
	if me and situation.profileStatus == "ready" then
		for _, option in ipairs(Blessings.options(me.charges, me.armed)) do
			options[option.id] = option
		end
	end

	local winners = Blessings.resolve(situation.members :: any)
	local names: { [number]: string } = {}
	for _, member in ipairs(situation.members) do
		names[member.userId] = member.name
	end
	local slots: { Slot } = {}
	local filled: { string } = {}
	for _, slot in ipairs(Config.BLESSING_SLOTS) do
		local winner = winners[slot]
		local name = if winner then Text.t(`blessing.{winner.id}.name`) else ""
		if winner then
			table.insert(filled, name)
		end
		table.insert(slots, {
			title = Text.t(`blessings.slot.{slot}`),
			text = if winner then `{name} · {names[winner.userId]}` else Text.t("blessings.slot.empty"),
			isFilled = winner ~= nil,
		})
	end

	local rows = rowsOf(situation, options)
	return {
		isVisible = #rows > 0,
		slots = slots,
		status = statusOf(situation, options, me),
		rows = rows,
		summary = table.concat(filled, " + "),
	}
end

--=============================================================================
-- Self test
--=============================================================================

local NOW = 1000000

local function testMember(name: string, changes: { [string]: any }?): Member
	local member: { [string]: any } = {
		userId = 1,
		name = name,
		isLocal = false,
		isLeader = false,
		order = 1,
		armed = {},
		charges = {},
	}
	for key, value in pairs(changes or {}) do
		member[key] = value
	end
	return member :: any
end

local function allOffers(status: string, price: number?): { [string]: Offer }
	local offers: { [string]: Offer } = {}
	for _, id in ipairs(Config.PRODUCT_ORDER) do
		offers[id] = { price = price, status = status }
	end
	return offers
end

local function testView(changes: { [string]: any }, mine: { [string]: any }?): View
	local me = testMember("Ana", mine)
	me.isLocal = true
	local situation: { [string]: any } = {
		profileStatus = "ready",
		members = { me },
		revives = 0,
		boostEndsAt = 0,
		now = NOW,
		offers = allOffers("off"),
		purchases = {},
	}
	for key, value in pairs(changes) do
		situation[key] = value
	end
	for _, other in ipairs(changes.others or {}) do
		table.insert(situation.members, other)
	end
	return BlessingChoice.view(situation :: any)
end

local function rowOf(view: View, id: string): Row
	for _, row in ipairs(view.rows) do
		if row.id == id then
			return row
		end
	end
	error(`no row for "{id}"`)
end

local function buyLabel(view: View, id: string): string
	local buy = rowOf(view, id).buy
	return if buy then `{if buy.isOffer then "" else "-"}{buy.label}` else ""
end

local function testNoShop()
	assert(not testView({}).isVisible, "nothing for sale and nothing owned: no tab")
	assert(not testView({ offers = allOffers("unavailable", 15) }).isVisible, "nor when nothing is on sale")

	local owner = testView({}, { charges = { edge = 2 } })
	assert(owner.isVisible and #owner.rows == 1, "what was paid for is shown with no shop")
	local edge = rowOf(owner, "edge")
	assert(edge.owned == "×2" and edge.buy == nil, "without a price")
	assert(edge.arm and edge.arm.slot == "combat" and edge.arm.id == "edge", "and can be prepared")
	assert(testView({ revives = 1 }).isVisible, "a saved revive too")
	assert(testView({ boostEndsAt = NOW + 60 }).isVisible, "and a boost still running")
	assert(not testView({ boostEndsAt = NOW }).isVisible, "but not one that is over")
	assert(
		not testView({ profileStatus = "unsaved" }, { charges = { edge = 1 } }).isVisible,
		"what a lost profile had is not shown"
	)
end

local function testShop()
	local view = testView({ offers = allOffers("offered", 15) })
	assert(#view.rows == #Config.PRODUCT_ORDER, "every product")
	assert(buyLabel(view, "edge") == "Comprar · 15 R$", "at Roblox's price")
	assert(rowOf(view, "edge").arm == nil and rowOf(view, "edge").owned == nil, "no charges, nothing to prepare")
	assert(view.status == "Cada carga dura una run y no caduca", "what a charge is")
	assert(
		rowOf(view, "ashBoost").detail[2] == "El tiempo corre aunque no estés conectado.",
		"the boost says so before it is bought"
	)

	assert(buyLabel(testView({ offers = allOffers("loading") }), "edge") == "-Cargando…", "no price yet")
	local failed = testView({ offers = allOffers("failed") })
	assert(buyLabel(failed, "edge") == "-Sin precio", "no price at all")
	assert(rowOf(failed, "edge").note == "Sin precio" and rowOf(failed, "edge").price == nil, "told on its row")
	assert(rowOf(view, "edge").price == 15 and rowOf(view, "edge").note == nil, "which has the price when there is one")
	assert(rowOf(failed, "edge").detail[1] == Text.t("blessings.detail.failed"), "and the row says why")

	local waiting = testView({ offers = allOffers("waiting"), profileStatus = "loading" })
	assert(waiting.isVisible and buyLabel(waiting, "edge") == "", "nothing is sold before the profile is there")
	assert(waiting.status == "Cargando tu progreso…", "which it says")
	local lost = testView({ offers = allOffers("waiting"), profileStatus = "unsaved" })
	assert(string.find(lost.status, "no puedes comprar", 1, true), "nor when it could not be loaded")
end

local function testPurchases()
	local function during(phase: string): View
		return testView({
			offers = allOffers("offered", 15),
			purchases = { edge = { phase = phase } },
		})
	end
	assert(buyLabel(during("window"), "edge") == "-Comprando…", "the window is open")
	assert(buyLabel(during("window"), "wind") == "-Comprar · 15 R$", "and no other can be opened")
	assert(buyLabel(during("paid"), "edge") == "-Confirmando…", "accepted: not promised yet")
	assert(rowOf(during("paid"), "edge").owned == nil, "nor counted")
	assert(buyLabel(during("paid"), "wind") == "Comprar · 15 R$", "the others are for sale meanwhile")
	assert(buyLabel(during("late"), "edge") == "-Sin confirmar", "it is taking too long")
	local hidden = testView({ purchases = { edge = { phase = "paid" } } })
	assert(hidden.isVisible and #hidden.rows == 1, "one on its way is shown even if the shop closes")
end

local function testSlots()
	local empty = testView({}, { charges = { edge = 1 } })
	assert(empty.slots[1].text == "Vacío" and empty.slots[2].text == "Vacío", "two slots, both free")
	assert(empty.summary == "" and empty.status == "Elige cuáles usar en la próxima run", "charges to choose from")

	local mine = { charges = { edge = 1, fortune = 1 }, armed = { combat = "edge" } }
	local armed = testView({}, mine)
	assert(armed.slots[1].text == "Filo · Ana" and not armed.slots[2].isFilled, "one prepared")
	local edge = rowOf(armed, "edge").arm
	assert(edge and edge.isArmed and edge.id == "", "a press on it takes it back")
	assert(armed.summary == "Filo", "the squad's button says so")

	local others = {
		testMember(
			"Luis",
			{ userId = 2, order = 2, isLeader = true, charges = { wind = 1 }, armed = { combat = "wind" } }
		),
		testMember("Eva", { userId = 3, order = 3, charges = { fortune = 1 }, armed = { fortune = "fortune" } }),
	}
	local covered = testView({ others = others }, mine)
	assert(covered.slots[1].text == "Viento · Luis", "the leader's goes first")
	assert(covered.slots[2].text == "Fortuna · Eva" and covered.summary == "Viento + Fortuna", "both by others")
	assert(covered.status == "COMBATE: YA LO CUBRE OTRO, TU CARGA NO SE GASTA", "whose charge is kept is told")
	local still = rowOf(covered, "edge").arm
	assert(still and still.isArmed, "and theirs is still prepared")

	local spent = testView({}, { charges = { edge = 0, wind = 1 }, armed = { combat = "edge" } })
	assert(not spent.slots[1].isFilled, "one without a charge fills nothing")
end

local function testBoost()
	local minutes = BlessingChoice.boostMinutes
	assert(minutes(NOW + 3600, NOW) == 60 and minutes(NOW + 61, NOW) == 2, "a started minute counts whole")
	assert(minutes(NOW, NOW) == 0 and minutes(0, NOW) == 0, "over, or never bought")
	local offers = allOffers("offered", 49)
	assert(rowOf(testView({ offers = offers, boostEndsAt = NOW + 90 }), "ashBoost").owned == "2 MIN", "time left")
	local over = rowOf(testView({ offers = offers, boostEndsAt = NOW - 90 }), "ashBoost")
	assert(over.owned == nil and over.buy and over.buy.isOffer, "one that is over can be bought again")
end

function BlessingChoice.selfTest()
	testNoShop()
	testShop()
	testPurchases()
	testSlots()
	testBoost()
end

return BlessingChoice
