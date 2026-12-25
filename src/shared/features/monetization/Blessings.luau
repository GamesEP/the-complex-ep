--!strict
--[[
	Group blessings: which charge a player prepares, whose fills each of the group's two slots, when it
	is spent, and whether a personal boost counts in a run. Pure: reading the profiles and publishing
	the result are BlessingService's. See docs/monetization.md.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)
local Config = require(script.Parent.Parent.Parent.core.Config)
local Text = require(script.Parent.Parent.Parent.core.Text)
local ProfileSchema = require(script.Parent.Parent.progression.ProfileSchema)

local Blessings = {}

type ProfileData = ProfileSchema.ProfileData

export type Member = {
	userId: number,
	isLeader: boolean,
	-- Lower is older in the group.
	order: number,
	armed: { [string]: string },
	charges: { [string]: number },
}

export type Winner = { id: string, userId: number }

-- A blessing a player has charges of, and whether it is the one prepared in its slot.
export type Option = { id: string, slot: string, charges: number, isArmed: boolean }

-- A blessing in the run being played, by slot. `by` is its owner's name, for after they leave.
export type Active = { id: string, userId: number, by: string, charged: boolean }
export type Actives = { [string]: Active }

-- The slots a late member may still fill in the run being played.
export type OpenSlots = { [string]: boolean }

local function fits(slot: string, id: string): boolean
	local def = Config.BLESSINGS[id]
	return def ~= nil and def.slot == slot
end

-- Prepares `id` for the next run, or empties the slot when it is "". Answers why it cannot be, and
-- then changes nothing.
function Blessings.arm(data: ProfileData, slot: string, id: string): string?
	local blessings = data.blessings
	if not table.find(Config.BLESSING_SLOTS, slot) then
		return "unknown"
	end
	if id == "" then
		blessings.armed[slot] = nil
		return nil
	end
	if not fits(slot, id) then
		return "unknown"
	end
	if (blessings.charges[id] or 0) < 1 then
		return "none"
	end
	blessings.armed[slot] = id
	return nil
end

-- What a player can prepare, in the order it is sold.
function Blessings.options(charges: { [string]: number }, armed: { [string]: string }): { Option }
	local options: { Option } = {}
	for _, id in ipairs(Config.PRODUCT_ORDER) do
		local def = Config.BLESSINGS[id]
		local count = charges[id] or 0
		if def and count >= 1 then
			table.insert(options, { id = id, slot = def.slot, charges = count, isArmed = armed[def.slot] == id })
		end
	end
	return options
end

-- Takes one charge of `id` and leaves its slot empty: each run is prepared on purpose. False when
-- there is none.
function Blessings.spend(data: ProfileData, id: string): boolean
	local blessings = data.blessings
	local charges = blessings.charges[id] or 0
	if charges < 1 then
		return false
	end
	blessings.charges[id] = charges - 1
	for slot, armed in pairs(blessings.armed) do
		if armed == id then
			blessings.armed[slot] = nil
		end
	end
	return true
end

local function goesBefore(a: Member, b: Member): boolean
	if a.isLeader ~= b.isLeader then
		return a.isLeader
	end
	return a.order < b.order
end

-- One winner per slot: the leader's, else the oldest member's. An armed blessing without a charge
-- does not count.
function Blessings.resolve(members: { Member }): { [string]: Winner }
	local winners: { [string]: Winner } = {}
	for _, slot in ipairs(Config.BLESSING_SLOTS) do
		local best: Member? = nil
		for _, member in ipairs(members) do
			local id = member.armed[slot]
			if id and fits(slot, id) and (member.charges[id] or 0) >= 1 and (not best or goesBefore(member, best)) then
				best = member
				winners[slot] = { id = id, userId = member.userId }
			end
		end
	end
	return winners
end

-- A run starts with `actives`: the slots nobody filled. They stay open until the first room is cleared.
function Blessings.openSlots(actives: Actives): OpenSlots
	local open: OpenSlots = {}
	for _, slot in ipairs(Config.BLESSING_SLOTS) do
		if not actives[slot] then
			open[slot] = true
		end
	end
	return open
end

-- `member`, called `name`, turned up after the start: they fill what is open with what they had
-- prepared. A slot is filled once: if its owner leaves, it does not open again.
function Blessings.fillLate(actives: Actives, open: OpenSlots, member: Member, name: string): (Actives, OpenSlots)
	local after, left = table.clone(actives), table.clone(open)
	for slot, winner in pairs(Blessings.resolve({ member })) do
		if left[slot] then
			left[slot] = nil
			after[slot] = { id = winner.id, userId = winner.userId, by = name, charged = false }
		end
	end
	return after, left
end

-- The line for `userId` when somebody else fills a slot they prepared too, or nil. `members` is who
-- would start the next run, them included.
function Blessings.coveredText(members: { Member }, userId: number): string?
	local own: { [string]: Winner } = {}
	for _, member in ipairs(members) do
		if member.userId == userId then
			own = Blessings.resolve({ member })
		end
	end
	local winners = Blessings.resolve(members)
	local covered: { Text.Message } = {}
	for _, slot in ipairs(Config.BLESSING_SLOTS) do
		if own[slot] and winners[slot].userId ~= userId then
			table.insert(covered, Text.msg(`blessings.slot.{slot}`))
		end
	end
	if #covered == 0 then
		return nil
	end
	local slots = if #covered > 1
		then Text.msg("blessings.slot.both", { a = covered[1], b = covered[2] })
		else covered[1]
	return Text.t("blessings.covered", { slots = slots })
end

-- A room was cleared: every blessing not charged yet is, through `take`, or ends if it cannot be.
function Blessings.charge(actives: Actives, take: (userId: number, id: string) -> boolean): Actives
	local after: Actives = {}
	for slot, active in pairs(actives) do
		if active.charged then
			after[slot] = active
		elseif take(active.userId, active.id) then
			local paid = table.clone(active)
			paid.charged = true
			after[slot] = paid
		end
	end
	return after
end

-- The run goes on without `userId`: what they were not charged for ends.
function Blessings.withoutOwner(actives: Actives, userId: number): Actives
	local after: Actives = {}
	for slot, active in pairs(actives) do
		if active.charged or active.userId ~= userId then
			after[slot] = active
		end
	end
	return after
end

-- What the group's blessing adds to the payout. Nothing until it is charged: a run lost in its first
-- room costs no charge, so it cannot pay one either.
function Blessings.payoutExtra(actives: Actives): number
	local fortune = actives.fortune
	return if fortune and fortune.charged then Config.BLESSINGS[fortune.id].stats.payout else 0
end

-- Whether a boost counts for the whole run: it was active when the run started, or when the player
-- arrived if that was later. All in os.time().
function Blessings.boostCounts(boostEndsAt: number, runStartedAt: number, arrivedAt: number?): boolean
	return boostEndsAt > math.max(runStartedAt, arrivedAt or 0)
end

-- `edge:2,wind:1` or `combat:edge`: charges and armed slots as attributes. Sorted, so an unchanged
-- set writes the same value.
function Blessings.encode(entries: { [string]: string | number }): string
	local list: { string } = {}
	for key, value in pairs(entries) do
		if value ~= 0 then
			table.insert(list, `{key}:{value}`)
		end
	end
	table.sort(list)
	return table.concat(list, ",")
end

function Blessings.decodeArmed(text: any): { [string]: string }
	local armed: { [string]: string } = {}
	if type(text) == "string" then
		for slot, id in string.gmatch(text, "([^,:]+):([^,:]+)") :: any do
			armed[slot] = id
		end
	end
	return armed
end

function Blessings.decodeCharges(text: any): { [string]: number }
	local charges: { [string]: number } = {}
	for id, count in pairs(Blessings.decodeArmed(text)) do
		charges[id] = tonumber(count) or 0
	end
	return charges
end

-- Who brought each blessing of the run, one line per slot in use. `world` holds the attributes of
-- `workspace.World` by name.
function Blessings.credits(world: { [string]: any }): { string }
	local lines: { string } = {}
	for _, slot in ipairs({
		{ id = world[Attr.World.BlessingCombat], by = world[Attr.World.BlessingCombatBy] },
		{ id = world[Attr.World.BlessingFortune], by = world[Attr.World.BlessingFortuneBy] },
	}) do
		if type(slot.id) == "string" and Config.BLESSINGS[slot.id] then
			local title = Text.t(`product.{slot.id}.title`)
			local isNamed = type(slot.by) == "string" and slot.by ~= ""
			table.insert(
				lines,
				if isNamed then Text.t("blessings.credit", { title = title, name = slot.by }) else title
			)
		end
	end
	return lines
end

--=============================================================================
-- Self test
--=============================================================================

local function testCatalogue()
	local cards: { [string]: number } = {}
	for _, card in ipairs(Config.STAT_UPGRADES) do
		cards[card.stat] = card.amount
	end
	for id, def in pairs(Config.BLESSINGS) do
		assert(Config.PRODUCTS[id], `blessing "{id}" is for sale`)
		local name = Text.t(`blessing.{id}.name`)
		assert(string.find(Text.t(`product.{id}.title`), name, 1, true), `and its title says "{name}"`)
		assert(table.find(Config.BLESSING_SLOTS, def.slot), `blessing "{id}" has a slot`)
		if def.slot == "combat" then
			for stat, amount in pairs(def.stats) do
				assert(cards[stat] == amount, `"{id}" gives {amount} {stat}, the same as a Común card`)
			end
		end
	end
	local max = Config.CURRENCY_EXTRA_MAX
	assert(Config.BLESSINGS.fortune.stats.payout == max.blessing, "Fortuna pays all the payout has room for")
	assert(Config.ASH_BOOST_PAYOUT == max.boost, "and so does the boost")
end

local function testArm()
	local data = ProfileSchema.empty()
	local function armed(): string?
		return data.blessings.armed.combat
	end
	assert(Blessings.arm(data, "combat", "edge") == "none" and armed() == nil, "arming needs a charge")
	data.blessings.charges = { edge = 1, wind = 1, fortune = 1 }
	assert(Blessings.arm(data, "combat", "edge") == nil and armed() == "edge", "a charge can be armed")
	assert(Blessings.arm(data, "combat", "fortune") == "unknown", "only in its own slot")
	assert(Blessings.arm(data, "combat", "sword") == "unknown", "only a real blessing")
	assert(Blessings.arm(data, "head", "") == "unknown", "only in a real slot")
	assert(armed() == "edge", "a refusal changes nothing")
	assert(Blessings.arm(data, "combat", "wind") == nil and armed() == "wind", "another takes its place")
	assert(Blessings.arm(data, "fortune", "fortune") == nil and armed() == "wind", "the slots are apart")
	assert(Blessings.arm(data, "combat", "") == nil and armed() == nil, "an empty id disarms")
	assert(data.blessings.charges.edge == 1, "arming spends nothing")
	assert(ProfileSchema.isValid(data), "what it writes can be saved")
end

local function testSpend()
	local data = ProfileSchema.empty()
	data.blessings.charges = { edge = 2 }
	data.blessings.armed = { combat = "edge", fortune = "fortune" }
	assert(Blessings.spend(data, "edge") and data.blessings.charges.edge == 1, "one charge a run")
	assert(data.blessings.armed.combat == nil, "the next run has to be prepared again")
	assert(data.blessings.armed.fortune == "fortune", "the other slot is left alone")
	assert(Blessings.spend(data, "edge") and not Blessings.spend(data, "edge"), "never below zero")
	assert(ProfileSchema.isValid(data), "what it writes can be saved")
end

local function member(userId: number, order: number, armed: { [string]: string }, isLeader: boolean?): Member
	return {
		userId = userId,
		isLeader = isLeader == true,
		order = order,
		armed = armed,
		charges = { edge = 1, wind = 1, fortune = 1 },
	}
end

local function testResolve()
	local old, new = member(1, 1, { combat = "edge" }), member(2, 2, { combat = "wind" })
	local leader = member(3, 3, { combat = "bulwark" }, true)
	leader.charges.bulwark = 1
	local function combat(members: { Member }): string?
		local winner = Blessings.resolve(members).combat
		return if winner then `{winner.id} {winner.userId}` else nil
	end
	assert(combat({ new, old, leader }) == "bulwark 3", "the leader's comes first")
	assert(combat({ new, old }) == "edge 1", "then the oldest member's, whoever arrived first")
	old.charges.edge = 0
	assert(combat({ old, new }) == "wind 2", "one without a charge does not fill the slot")
	assert(combat({ old }) == nil, "nor does it when it is alone")
	assert(combat({ member(4, 1, { combat = "fortune" }) }) == nil, "nor one in the wrong slot")
	assert(combat({ member(4, 1, { combat = "retired" }) }) == nil, "nor one this build does not have")
	assert(next(Blessings.resolve({})) == nil, "nobody, nothing")

	local both = Blessings.resolve({ new, member(5, 3, { fortune = "fortune" }) })
	assert(both.combat.userId == 2 and both.fortune.userId == 5, "two members can fill the two slots")
end

local function testLate()
	local function describe(actives: Actives): string
		local parts: { string } = {}
		for _, slot in ipairs(Config.BLESSING_SLOTS) do
			local active = actives[slot]
			table.insert(parts, if active then `{active.id} {active.by}` else "-")
		end
		return table.concat(parts, ", ")
	end
	local ana: Active = { id = "edge", userId = 1, by = "Ana", charged = false }
	local both = { combat = "wind", fortune = "fortune" }

	local start: Actives = { combat = ana }
	local open = Blessings.openSlots(start)
	local actives, left = Blessings.fillLate(start, open, member(2, 1, both, true), "Beto")
	assert(describe(actives) == "edge Ana, fortune Beto", "only the empty slot, even for the leader")
	assert(not actives.fortune.charged, "charged at the first clear like the others")
	assert(describe(start) == "edge Ana, -" and open.fortune, "without changing what it was given")
	assert(next(left) == nil, "nothing is left to fill")

	actives, left = Blessings.fillLate({}, Blessings.openSlots({}), member(2, 2, { combat = "wind" }), "Beto")
	assert(describe(actives) == "wind Beto, -" and left.fortune, "one slot leaves the other open")
	actives, left = Blessings.fillLate(actives, left, member(3, 1, { combat = "edge" }, true), "Caro")
	assert(describe(actives) == "wind Beto, -", "of two late ones, the first to be ready has it")

	actives = Blessings.withoutOwner(actives, 2)
	actives, left = Blessings.fillLate(actives, left, member(3, 1, { combat = "edge" }), "Caro")
	assert(describe(actives) == "-, -", "a late owner who leaves does not open it again")
	actives = Blessings.withoutOwner(start, 1)
	actives = Blessings.fillLate(actives, open, member(3, 1, { combat = "edge" }), "Caro")
	assert(describe(actives) == "-, -", "nor does one who was there at the start")

	local spent = member(2, 1, { combat = "edge" })
	spent.charges = {}
	assert(describe((Blessings.fillLate({}, Blessings.openSlots({}), spent, "Beto"))) == "-, -", "it needs a charge")
	assert(describe((Blessings.fillLate({}, {}, member(2, 1, both), "Beto"))) == "-, -", "closed after the first clear")
end

local function testCovered()
	local ana = member(1, 1, { combat = "edge", fortune = "fortune" })
	local beto = member(2, 2, { combat = "wind", fortune = "fortune" })
	assert(Blessings.coveredText({ ana, beto }, 1) == nil, "whoever fills the slots has nothing to read")
	assert(
		Blessings.coveredText({ ana, beto }, 2) == "COMBATE Y CENIZAS: YA LO CUBRE OTRO, TU CARGA NO SE GASTA",
		"both slots in one line"
	)
	beto.armed = { combat = "wind" }
	assert(
		Blessings.coveredText({ ana, beto }, 2) == "COMBATE: YA LO CUBRE OTRO, TU CARGA NO SE GASTA",
		"only the slots they prepared"
	)
	beto.charges = {}
	assert(Blessings.coveredText({ ana, beto }, 2) == nil, "without a charge there is none to keep")
	assert(Blessings.coveredText({ ana }, 2) == nil, "nor for somebody who will not be there")
end

local function testRun()
	local actives: Actives = {
		combat = { id = "edge", userId = 1, by = "Ana", charged = false },
		fortune = { id = "fortune", userId = 2, by = "Luis", charged = false },
	}
	assert(Blessings.payoutExtra(actives) == 0, "Fortuna pays nothing before it is charged")
	local left = Blessings.withoutOwner(actives, 1)
	assert(left.combat == nil and left.fortune, "an owner who leaves before the first clear takes theirs along")

	local taken: { string } = {}
	local function take(userId: number, id: string): boolean
		table.insert(taken, `{id} {userId}`)
		return true
	end
	local charged = Blessings.charge(actives, take)
	table.sort(taken)
	assert(table.concat(taken, ",") == "edge 1,fortune 2", "the first clear charges each owner")
	assert(not actives.combat.charged and charged.combat.charged, "without changing what it was given")
	assert(Blessings.payoutExtra(charged) == 0.5, "and then Fortuna pays")
	Blessings.charge(charged, take)
	assert(#taken == 2, "later rooms charge nothing")
	assert(Blessings.withoutOwner(charged, 1).combat, "one already charged outlasts its owner")

	local refused = Blessings.charge(actives, function(_, id: string): boolean
		return id == "edge"
	end)
	assert(refused.combat and refused.fortune == nil, "one that could not be charged ends")
end

local function testBoost()
	assert(Blessings.boostCounts(101, 100, nil), "active at the start: it counts to the end")
	assert(not Blessings.boostCounts(100, 100, nil), "over at the start: it does not")
	assert(Blessings.boostCounts(101, 100, 50), "whoever was already here is judged at the start")
	assert(not Blessings.boostCounts(150, 100, 200), "a late arrival is judged when they arrive")
	assert(not Blessings.boostCounts(0, 100, nil), "no boost")
end

local function testText()
	assert(Blessings.encode({ wind = 1, edge = 2, bulwark = 0 }) == "edge:2,wind:1", "sorted, only what is left")
	assert(Blessings.encode({}) == "", "nothing is an empty text")
	local charges = Blessings.decodeCharges("edge:2,wind:1")
	assert(charges.edge == 2 and charges.wind == 1, "charges are read back as numbers")
	assert(Blessings.decodeArmed(Blessings.encode({ combat = "edge" })).combat == "edge", "and the slots as ids")
	assert(next(Blessings.decodeCharges(nil)) == nil, "an attribute that has not arrived is nothing")
end

local function testOptions()
	local function describe(charges: { [string]: number }, armed: { [string]: string }): string
		local parts: { string } = {}
		for _, option in ipairs(Blessings.options(charges, armed)) do
			table.insert(parts, `{option.id}:{option.charges}{if option.isArmed then "*" else ""}`)
		end
		return table.concat(parts, " ")
	end
	assert(describe({}, {}) == "", "nothing to prepare")
	assert(describe({ fortune = 1, wind = 2, edge = 0 }, {}) == "wind:2 fortune:1", "only what there are charges of")
	assert(describe({ wind = 1, edge = 1 }, { combat = "edge" }) == "edge:1* wind:1", "one prepared per slot")
	assert(describe({ wind = 1 }, { combat = "edge" }) == "wind:1", "one without charges is not prepared")
	assert(describe({ retired = 3 }, {}) == "", "nor one this build does not have")
end

local function testCredits()
	local function credits(combat: any, combatBy: any, fortune: any, fortuneBy: any): string
		return table.concat(
			Blessings.credits({
				BlessingCombat = combat,
				BlessingCombatBy = combatBy,
				BlessingFortune = fortune,
				BlessingFortuneBy = fortuneBy,
			}),
			"|"
		)
	end
	assert(credits("", "", "", "") == "" and credits(nil, nil, nil, nil) == "", "no blessings, no lines")
	assert(credits("edge", "Ana", "", "") == "Bendición del Filo, de Ana", "who brought it")
	assert(
		credits("wind", "Ana", "fortune", "Luis") == "Bendición del Viento, de Ana|Bendición de la Fortuna, de Luis",
		"one line per slot"
	)
	assert(credits("edge", "", "", "") == "Bendición del Filo", "without a name it is still said")
end

function Blessings.selfTest()
	testCatalogue()
	testArm()
	testSpend()
	testResolve()
	testLate()
	testCovered()
	testRun()
	testBoost()
	testText()
	testOptions()
	testCredits()
end

return Blessings
