--!strict
--[[
	Pure rules for permanent progression (plans/gdd/progression.md, plans/gdd/unlocks.md, roadmap
	RP-03): what a run pays, whether a purchase is allowed, which abilities a player can be offered,
	and what everything they own adds up to. The catalogue is `Config/Progression`; saving and
	spending are the server's.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Progression = {}

-- What a player keeps between runs. The three sets hold ids; an id the catalogue no longer has is
-- kept and ignored.
export type Profile = {
	currency: number,
	nodes: { [string]: boolean },
	abilities: { [string]: boolean },
	perks: { [string]: boolean },
}

export type RunTotals = {
	-- Defeated enemies that a wave sent. Summoned ones are the caller's to leave out.
	kills: number,
	roomsCleared: number,
	floorsCleared: number,
	bossesDefeated: number,
	difficulty: string,
	-- What the run's protocols add, as a fraction of the base payout.
	protocols: number,
	won: boolean,
}

-- Fractions of the base payout, for what belongs to the player rather than to the run.
export type Extras = { blessing: number?, boost: number? }

export type Payout = {
	enemies: number,
	rooms: number,
	floors: number,
	bosses: number,
	-- What each extra adds.
	protocols: number,
	blessing: number,
	boost: number,
	total: number,
}

-- What one run has already paid a player.
export type Paid = {
	-- Without the weekly trial.
	run: number,
	trial: number,
	-- The win is already in their profile.
	won: boolean,
}

-- What one payment still owes, and what the run will have paid once it is saved.
export type Due = { payout: Payout, run: number, trial: number, isNewWin: boolean, after: Paid }

export type PurchaseKind = "node" | "ability" | "perk"
export type Refusal = "unknown" | "owned" | "locked" | "poor"

function Progression.emptyProfile(): Profile
	return { currency = 0, nodes = {}, abilities = {}, perks = {} }
end

-- The profile as the player's attributes show it. One that has not arrived counts as nothing owned.
function Progression.profileFrom(currency: any, nodes: any, abilities: any, perks: any): Profile
	return {
		currency = if type(currency) == "number" then currency else 0,
		nodes = Progression.decodeIds(nodes),
		abilities = Progression.decodeIds(abilities),
		perks = Progression.decodeIds(perks),
	}
end

-- What one player earns, in the lines the result screen shows. Every player in the party gets the
-- full amount. Lines are whole numbers and the total is their sum, so the screen always adds up.
function Progression.payout(totals: RunTotals, extras: Extras?): Payout
	local mult = Config.CURRENCY_DIFFICULTY_MULT[totals.difficulty] or 1
	local enemies = totals.kills * Config.CURRENCY_PER_ENEMY
	local rooms = math.round(totals.roomsCleared * Config.CURRENCY_PER_ROOM * mult)
	local floors = math.round(totals.floorsCleared * Config.CURRENCY_PER_FLOOR * mult)
	local bosses = math.round(totals.bossesDefeated * Config.CURRENCY_PER_BOSS * mult)
	local base = enemies + rooms + floors + bosses
	local given: Extras = extras or {}
	local max = Config.CURRENCY_EXTRA_MAX
	local protocols = math.clamp(totals.protocols, 0, max.protocols)
	local blessing = math.clamp(given.blessing or 0, 0, max.blessing)
	local boost = math.clamp(given.boost or 0, 0, max.boost)
	local function upTo(sum: number): number
		-- The epsilon keeps 100 * 1.15 from flooring to 114.
		return math.floor(base * (1 + sum) + 1e-6)
	end
	-- Each extra is what the total grows by when it joins, so rounding never leaves a gap.
	local withProtocols = upTo(protocols)
	local withBlessing = upTo(protocols + blessing)
	local total = upTo(protocols + blessing + boost)
	return {
		enemies = enemies,
		rooms = rooms,
		floors = floors,
		bosses = bosses,
		protocols = withProtocols - base,
		blessing = withBlessing - withProtocols,
		boost = total - withBlessing,
		total = total,
	}
end

-- A run is paid cumulatively: what is still due once `paid` has gone out.
function Progression.owed(total: number, paid: number): number
	return math.max(total - paid, 0)
end

-- What the weekly trial still owes a player who has cleared `floorsCleared` floors in it. `trialWeek`
-- is nil in a run that is not the trial. A payment that arrives after a newer week was paid owes
-- nothing: saving the older week would let the newer one be paid twice.
function Progression.weeklyOwed(floorsCleared: number, trialWeek: number?, lastPaidWeek: number): number
	if not trialWeek or trialWeek <= lastPaidWeek or floorsCleared < Config.WEEKLY_TRIAL_FLOOR then
		return 0
	end
	return Config.WEEKLY_TRIAL_PAYOUT
end

-- What a player is due for `totals`, the whole run so far, after what it already `paid`. Saving it
-- and keeping `after` go together: a payment that was not saved is still due.
function Progression.due(totals: RunTotals, extras: Extras?, trialWeek: number?, lastPaidWeek: number, paid: Paid?): Due
	local before: Paid = paid or { run = 0, trial = 0, won = false }
	local payout = Progression.payout(totals, extras)
	local run = Progression.owed(payout.total, before.run)
	local trial = Progression.weeklyOwed(totals.floorsCleared, trialWeek, lastPaidWeek)
	return {
		payout = payout,
		run = run,
		trial = trial,
		isNewWin = totals.won and not before.won,
		after = {
			run = before.run + run,
			trial = if trial > 0 then trial else before.trial,
			won = before.won or totals.won,
		},
	}
end

-- Cenizas as the player reads them: 1.561.
function Progression.formatAmount(amount: number): string
	local reversed = string.reverse(string.format("%d", amount))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1.")
	return (string.gsub(string.reverse(grouped), "^%.", ""))
end

-- A set of ids as a text attribute. Sorted, so an unchanged set writes the same value.
function Progression.encodeIds(ids: { [string]: boolean }): string
	local list: { string } = {}
	for id, owned in pairs(ids) do
		if owned then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return table.concat(list, ",")
end

function Progression.decodeIds(text: any): { [string]: boolean }
	local ids: { [string]: boolean } = {}
	if type(text) == "string" then
		for id in string.gmatch(text, "[^,]+") do
			ids[id] = true
		end
	end
	return ids
end

-- What is wrong with a tree, or nil: a repeated id, a requirement that does not exist, or a cycle.
function Progression.catalogueFault(nodes: { Config.TreeNodeDef }): string?
	local ids: { [string]: boolean } = {}
	for _, def in ipairs(nodes) do
		if ids[def.id] then
			return `{def.id} is defined twice`
		end
		ids[def.id] = true
	end
	for _, def in ipairs(nodes) do
		for _, required in ipairs(def.requiresAny) do
			if not ids[required] then
				return `{def.id} requires {required}, which does not exist`
			end
		end
	end

	-- Place every node whose requirements are all placed, until a pass places none. What is left
	-- waits on itself.
	local placed: { [string]: boolean } = {}
	local progressed = true
	while progressed do
		progressed = false
		for _, def in ipairs(nodes) do
			local ready = not placed[def.id]
			for _, required in ipairs(def.requiresAny) do
				ready = ready and placed[required] == true
			end
			if ready then
				placed[def.id] = true
				progressed = true
			end
		end
	end
	for _, def in ipairs(nodes) do
		if not placed[def.id] then
			return `{def.id} is in a cycle`
		end
	end
	return nil
end

type Listing = { title: string, cost: number, requiresAny: { string } }

local function listing(kind: PurchaseKind, id: string): Listing?
	if kind == "node" then
		for _, def in ipairs(Config.TREE_NODES) do
			if def.id == id then
				return { title = def.title, cost = def.cost, requiresAny = def.requiresAny }
			end
		end
	elseif kind == "ability" then
		for _, def in ipairs(Config.ABILITY_UNLOCKS) do
			if def.id == id then
				return { title = def.id, cost = def.cost, requiresAny = {} }
			end
		end
	elseif kind == "perk" then
		for _, def in ipairs(Config.RUN_PERKS) do
			if def.id == id then
				return { title = def.title, cost = def.cost, requiresAny = def.requiresAny }
			end
		end
	end
	return nil
end

local function ownedSet(profile: Profile, kind: PurchaseKind): { [string]: boolean }
	if kind == "node" then
		return profile.nodes
	elseif kind == "ability" then
		return profile.abilities
	end
	return profile.perks
end

-- Why `profile` cannot buy `id`, or nil when it can. "locked" comes before "poor": the screen shows
-- a price only on what can be bought next.
function Progression.refusal(profile: Profile, kind: PurchaseKind, id: string): Refusal?
	local item = listing(kind, id)
	if not item then
		return "unknown"
	end
	local owned = ownedSet(profile, kind)
	if owned[id] then
		return "owned"
	end
	local open = #item.requiresAny == 0
	for _, required in ipairs(item.requiresAny) do
		open = open or owned[required] == true
	end
	if not open then
		return "locked"
	end
	return if profile.currency < item.cost then "poor" else nil
end

-- The titles of what would open a locked `id`; owning any one of them is enough. Empty when it is
-- not locked.
function Progression.missing(kind: PurchaseKind, id: string, profile: Profile): { string }
	local titles: { string } = {}
	local item = listing(kind, id)
	if item and Progression.refusal(profile, kind, id) == "locked" then
		for _, required in ipairs(item.requiresAny) do
			local needed = listing(kind, required)
			table.insert(titles, if needed then needed.title else required)
		end
	end
	return titles
end

-- The profile after buying `id`, or nil and why not. `profile` itself is never changed, so a caller
-- can retry a save from the state it started with.
function Progression.buy(profile: Profile, kind: PurchaseKind, id: string): (Profile?, Refusal?)
	local why: Refusal? = Progression.refusal(profile, kind, id)
	local item = listing(kind, id)
	if why ~= nil or not item then
		return nil, why :: Refusal?
	end
	local after: Profile = {
		currency = profile.currency - item.cost,
		nodes = table.clone(profile.nodes),
		abilities = table.clone(profile.abilities),
		perks = table.clone(profile.perks),
	}
	ownedSet(after, kind)[id] = true
	return after, nil
end

-- The abilities this player's 1-of-3 offers can draw, in `UPGRADE_ABILITY_ORDER`.
function Progression.abilityPool(profile: Profile): { string }
	local pool: { string } = {}
	for _, id in ipairs(Config.UPGRADE_ABILITY_ORDER) do
		if profile.abilities[id] or table.find(Config.FREE_ABILITIES, id) then
			table.insert(pool, id)
		end
	end
	return pool
end

-- The same from an `OwnedAbilities` attribute. One that has not arrived gives the free ones.
function Progression.abilityPoolFrom(text: any): { string }
	local profile = Progression.emptyProfile()
	profile.abilities = Progression.decodeIds(text)
	return Progression.abilityPool(profile)
end

-- Reading a stat no node or perk has is a typo, and nil would only surface as a bad sum later.
local STRICT_STATS = {
	__index = function(_: any, stat: string)
		error(`{stat} is not a permanent stat (Config/Progression)`)
	end,
}

-- Everything the player's nodes and perks add, per stat. Every stat in the catalogue is present, at
-- 0 when nothing owned touches it.
function Progression.bonuses(profile: Profile): { [string]: number }
	local out: { [string]: number } = {}
	for _, def in ipairs(Config.TREE_NODES) do
		out[def.stat] = (out[def.stat] or 0) + (if profile.nodes[def.id] then def.amount else 0)
	end
	for _, def in ipairs(Config.RUN_PERKS) do
		out[def.stat] = (out[def.stat] or 0) + (if profile.perks[def.id] then def.amount else 0)
	end
	return setmetatable(out, STRICT_STATS) :: any
end

--=============================================================================
-- Self test
--=============================================================================

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local function totals(kills: number, rooms: number, floors: number, bosses: number, difficulty: string): RunTotals
	return {
		kills = kills,
		roomsCleared = rooms,
		floorsCleared = floors,
		bossesDefeated = bosses,
		difficulty = difficulty,
		protocols = 0,
		won = false,
	}
end

local function testPayout()
	local function pays(kills: number, rooms: number, floors: number, bosses: number): number
		return Progression.payout(totals(kills, rooms, floors, bosses, "normal")).total
	end
	assert(pays(0, 0, 0, 0) == 0, "a run that did nothing pays nothing")
	assert(pays(1, 0, 0, 0) > 0, "an enemy pays")
	assert(pays(1, 0, 0, 0) < pays(0, 1, 0, 0), "a room pays more than an enemy")
	assert(pays(0, 1, 0, 0) < pays(0, 0, 1, 0), "a floor pays more than a room")
	assert(pays(0, 0, 1, 0) < pays(0, 0, 0, 1), "a boss pays more than a floor")

	local full = Progression.payout(totals(536, 25, 5, 4, "normal"))
	assert(full.enemies == 536 and full.rooms == 375 and full.floors == 250, "each source pays its rate")
	assert(full.bosses == 400 and full.total == 1561, "the total is the sum of the lines")

	-- 15 * 0.75 is 11.25: the lines round, and the total is what the lines show.
	local easy = Progression.payout(totals(10, 1, 0, 0, "easy"))
	assert(easy.enemies == 10, "difficulty leaves enemies alone")
	assert(easy.rooms == 11 and easy.total == 21, "a fractional line rounds before it is added")
	assert(Progression.payout(totals(0, 0, 0, 1, "deadzone")).bosses == 175, "Zona Muerta pays bosses ×1.75")
	assert(Progression.payout(totals(0, 1, 0, 0, "bogus")).rooms == 15, "an unknown difficulty pays as Normal")
	for id in pairs(Config.DIFFICULTIES) do
		assert(Config.CURRENCY_DIFFICULTY_MULT[id] ~= nil, `difficulty {id} has a payout multiplier`)
	end
end

local function testCatalogue()
	local fault = Progression.catalogueFault(Config.TREE_NODES)
	assert(fault == nil, `the tree is sound: {fault}`)

	local function node(id: string, requiresAny: { string }): Config.TreeNodeDef
		local copy = table.clone(Config.TREE_NODES[1])
		copy.id = id
		copy.requiresAny = requiresAny
		return copy
	end
	assert(Progression.catalogueFault({ node("a", {}), node("b", { "a" }) }) == nil, "a chain is sound")
	assert(Progression.catalogueFault({ node("a", {}), node("a", {}) }) ~= nil, "a repeated id is a fault")
	assert(Progression.catalogueFault({ node("a", { "ghost" }) }) ~= nil, "an unknown requirement is a fault")
	assert(Progression.catalogueFault({ node("a", { "b" }), node("b", { "a" }) }) ~= nil, "a cycle is a fault")
	assert(
		Progression.catalogueFault({ node("r", {}), node("a", { "r", "b" }), node("b", { "a" }) }) ~= nil,
		"a cycle is a fault even when another requirement opens it"
	)

	-- Every ability in the run pool is either free or for sale, never both and never neither.
	local seen: { [string]: boolean } = {}
	for _, id in ipairs(Config.FREE_ABILITIES) do
		seen[id] = true
	end
	for _, def in ipairs(Config.ABILITY_UNLOCKS) do
		assert(not seen[def.id], `{def.id} is listed once`)
		assert(def.cost > 0, `{def.id} has a price`)
		seen[def.id] = true
	end
	for _, id in ipairs(Config.UPGRADE_ABILITY_ORDER) do
		assert(seen[id], `{id} can be obtained`)
		seen[id] = nil
	end
	assert(next(seen) == nil, `{next(seen)} is an ability that can be drafted`)
	assert(#Config.FREE_ABILITIES >= Config.START_ABILITY_CHOICES, "a new player's first offer is full")
end

local function testPurchases()
	local broke = Progression.emptyProfile()
	assert(Progression.refusal(broke, "node", "vitality_1") == "poor", "no Cenizas, no node")
	local rich = Progression.emptyProfile()
	rich.currency = 100000
	assert(Progression.refusal(rich, "node", "vitality_1") == nil, "a root is open to anyone who can pay")
	assert(Progression.refusal(rich, "node", "vitality_2") == "locked", "a node needs the one before it")
	assert(Progression.refusal(rich, "node", "nope") == "unknown", "an id outside the catalogue is refused")
	assert(Progression.refusal(rich, "ability", "vitality_1") == "unknown", "an id is only good for its own kind")
	assert(Progression.refusal(rich, "ability", "spin") == "unknown", "a free ability is not for sale")
	assert(Progression.refusal(rich, "perk", "reroll_2") == "locked", "the second reroll needs the first")
	assert(Progression.refusal(broke, "node", "vitality_2") == "locked", "locked is said before poor")

	broke.currency = 60
	local bought = Progression.buy(broke, "node", "vitality_1")
	assert(bought and bought.currency == 0 and bought.nodes.vitality_1, "an exact price is enough")
	assert(broke.currency == 60 and next(broke.nodes) == nil, "buying does not touch the profile it was given")
	assert(Progression.refusal(bought, "node", "vitality_1") == "owned", "nothing is bought twice")
	local again, why = Progression.buy(bought, "node", "vitality_1")
	assert(again == nil and why == "owned", "a refused purchase says why and returns no profile")

	-- Either path opens the top.
	for _, path in ipairs({ "a", "b" }) do
		local profile: Profile = rich
		for _, slot in ipairs({ "1", "2", `{path}1`, `{path}2`, "top" }) do
			local after = Progression.buy(profile, "node", `guard_{slot}`)
			assert(after, `path {path} opens guard_{slot}`)
			profile = after
		end
		assert(rich.currency - profile.currency == 60 + 120 + 220 + 380 + 750, "a path costs the sum of its nodes")
	end
	local withPerk = Progression.buy(rich, "perk", "reroll_1")
	assert(withPerk and withPerk.perks.reroll_1 and next(withPerk.nodes) == nil, "a perk is saved as a perk")
end

local function testProfileFrom()
	local none = Progression.profileFrom(nil, nil, nil, nil)
	assert(none.currency == 0, "a balance that has not arrived buys nothing")
	assert(next(none.nodes) == nil and next(none.abilities) == nil and next(none.perks) == nil, "and nothing is owned")

	local some = Progression.profileFrom(140, "vitality_1", "taunt", "")
	assert(Progression.refusal(some, "node", "vitality_1") == "owned", "the nodes attribute is the nodes")
	assert(Progression.refusal(some, "node", "vitality_2") == nil, "the balance is the balance")
	assert(Progression.refusal(some, "node", "vitality_a1") == "locked", "a path waits for the trunk")
	assert(Progression.refusal(some, "ability", "taunt") == "owned", "the abilities attribute is the abilities")
	assert(Progression.refusal(some, "perk", "fast_revive") == "poor", "and an empty perk list is no perks")
end

local function testMissing()
	local empty = Progression.emptyProfile()
	assert(
		table.concat(Progression.missing("node", "vitality_top", empty), "|") == "Corazón de Piedra|Cáliz Rebosante",
		"either path opens the top, so both are named"
	)
	assert(
		table.concat(Progression.missing("perk", "reroll_2", empty), "|") == "Mano del Destino I",
		"a perk names the perk before it"
	)
	assert(#Progression.missing("node", "vitality_1", empty) == 0, "a root needs nothing")
	assert(#Progression.missing("ability", "taunt", empty) == 0, "nor does an ability")
	assert(#Progression.missing("node", "nope", empty) == 0, "nor does an id that does not exist")
	local open = Progression.profileFrom(0, "vitality_a2", nil, nil)
	assert(#Progression.missing("node", "vitality_top", open) == 0, "one of them is enough: nothing is missing")
end

local function testAbilityPool()
	local profile = Progression.emptyProfile()
	assert(
		table.concat(Progression.abilityPool(profile), ",") == "spin,stinger,healPulse",
		"a new player has the free 3"
	)
	profile.abilities.taunt = true
	profile.abilities.retired = true
	assert(
		table.concat(Progression.abilityPool(profile), ",") == "spin,taunt,stinger,healPulse",
		"a bought ability joins in pool order, and one that no longer exists is left out"
	)
	assert(#Progression.abilityPoolFrom(nil) == 3, "without a ready profile the pool is the free 3")
	assert(
		table.concat(Progression.abilityPoolFrom("retired,taunt"), ",") == "spin,taunt,stinger,healPulse",
		"the attribute gives the same pool as the profile"
	)
end

local function testBonuses()
	local empty = Progression.bonuses(Progression.emptyProfile())
	assert(empty.maxHealth == 0 and empty.rerolls == 0, "owning nothing adds nothing")
	local read = pcall(function()
		return empty.maxHelth
	end)
	assert(not read, "a misspelt stat is an error, not a missing bonus")

	local some = Progression.emptyProfile()
	some.nodes = { vitality_1 = true, vitality_a1 = true, offense_2 = true, retired = true }
	some.perks = { reroll_1 = true, reroll_2 = true, fast_revive = true }
	local bonus = Progression.bonuses(some)
	assert(bonus.maxHealth == 10, "nodes of the same stat add up")
	assert(near(bonus.crit, 0.03) and bonus.damage == 0, "each node adds only to its stat")
	assert(bonus.rerolls == 2, "the second reroll adds to the first")
	assert(Config.ALLY_REVIVE_SECONDS - bonus.reviveSeconds == 3.5, "Aliento del Santuario revives in 3.5 s")

	-- Pillar 1: a maxed stat never beats one Común run card.
	local maxed = Progression.emptyProfile()
	for _, def in ipairs(Config.TREE_NODES) do
		maxed.nodes[def.id] = true
	end
	local all = Progression.bonuses(maxed)
	local fromTree: { [string]: number } = {
		maxHealth = all.maxHealth,
		-- Sentencia multiplies the hits it applies to on top of the branch's damage.
		damage = (1 + all.damage) * (1 + all.heavyFinisherDamage) - 1,
		speed = all.speed,
		cooldown = all.abilityCooldown,
		crit = all.crit,
		lifeOnKill = all.lifeOnKill,
		heavyHaste = all.heavyCharge,
		-- Any parry bonus switches on the Represalia Sagrada wave, so the tree has no such stat.
		parryBonus = 0,
	}
	for _, card in ipairs(Config.STAT_UPGRADES) do
		local amount = fromTree[card.stat]
		assert(amount, `{card.stat} is compared with the tree`)
		assert(amount <= card.amount + 1e-9, `the tree's {card.stat} ({amount}) beats a Común card ({card.amount})`)
	end
	assert(all.dashDistance <= Config.DASH_BOOST_DISTANCE_MULT - 1, "the tree's dash distance beats Zancada Sombría")
end

local function testExtras()
	local run = totals(100, 0, 0, 0, "normal")
	local plain = Progression.payout(run)
	assert(plain.protocols == 0 and plain.blessing == 0 and plain.boost == 0, "no extras, no extra lines")
	local function with(protocols: number, extras: Extras?, kills: number?): Payout
		local played = totals(kills or 100, 0, 0, 0, "normal")
		played.protocols = protocols
		return Progression.payout(played, extras)
	end
	assert(with(0.2).total == 120 and with(0.2).protocols == 20, "two protocols pay a fifth more")
	local all = with(0.5, { blessing = 0.5, boost = 1 })
	assert(all.total == 300, "extras add up: x3, not x4.5")
	assert(all.protocols == 50 and all.blessing == 50 and all.boost == 100, "each has its own line")
	-- 7 * 0.1, 7 * 0.5 and 7 * 1: 0.7, 3.5 and 7, which only add up to a whole 11 together.
	local odd = with(0.1, { blessing = 0.5, boost = 1 }, 7)
	assert(odd.total == 18 and 7 + odd.protocols + odd.blessing + odd.boost == 18, "the lines always add up")
	assert(with(9, { blessing = 9, boost = 9 }).total == 300, "each extra has its cap")
	assert(with(9).total == 150, "one extra cannot use another's room")
	assert(with(0, { blessing = 9 }).total == 150, "nor can the blessing")
	assert(with(-1).total == 100, "an extra never takes away")
	assert(with(-1, { boost = 1 }).total == 200, "nor eats into another")
	assert(with(0.15).total == 115, "float error does not cost one")
	assert(with(0.1, nil, 7).total == 7, "the total rounds down")

	assert(Progression.owed(570, 0) == 570, "nothing paid yet: all of it")
	assert(Progression.owed(570, 85) == 485, "a second payment covers only the difference")
	assert(Progression.owed(570, 570) == 0 and Progression.owed(60, 85) == 0, "never twice, never back")
end

local function testWeeklyOwed()
	assert(Progression.weeklyOwed(3, 20, 0) == 300, "the first trial cleared to floor 3 pays")
	assert(Progression.weeklyOwed(5, 20, 19) == 300, "so does a new week's, and going further pays no more")
	assert(Progression.weeklyOwed(2, 20, 0) == 0, "not before floor 3")
	assert(Progression.weeklyOwed(5, nil, 0) == 0, "not without the trial")
	assert(Progression.weeklyOwed(5, 20, 20) == 0, "not twice in a week")
	assert(Progression.weeklyOwed(5, 20, 21) == 0, "nor late, once a newer week has been paid")
end

-- One run paid to one player, the way ProgressionService does it.
local function testDue()
	local THIS_WEEK = 20
	local lastPaidWeek, balance, wins = 0, 0, 0
	local paid: Paid? = nil
	local function pay(run: RunTotals, trialWeek: number?, isRefused: boolean?, extras: Extras?): Due
		local due = Progression.due(run, extras, trialWeek, lastPaidWeek, paid)
		if not isRefused then
			paid = due.after
			balance += due.run + due.trial
			wins += if due.isNewWin then 1 else 0
			lastPaidWeek = if trialWeek and due.trial > 0 then trialWeek else lastPaidWeek
		end
		return due
	end
	local function newRun()
		paid, balance, wins = nil, 0, 0
	end

	-- 100 enemies pay 100.
	pay(totals(100, 0, 0, 0, "normal"))
	local again = pay(totals(100, 0, 0, 0, "normal"))
	assert(balance == 100 and again.run == 0 and again.after.run == 100, "the same progress is not paid twice")
	pay(totals(100, 0, 0, 0, "normal"), nil, nil, { blessing = 0.5 })
	assert(balance == 150, "an extra that starts later covers what was already paid")

	newRun()
	local won = totals(0, 15, 3, 0, "normal")
	won.won = true
	local refused = pay(won, THIS_WEEK, true)
	assert(refused.run == 375 and refused.trial == 300 and refused.isNewWin and balance == 0, "a refused write")
	pay(won, THIS_WEEK)
	assert(balance == 675 and wins == 1 and lastPaidWeek == THIS_WEEK, "is owed whole the next time")
	local repeated = pay(won, THIS_WEEK)
	assert(balance == 675 and wins == 1, "and only once")
	assert(repeated.after.trial == 300, "the screen still knows the trial was paid")

	newRun()
	lastPaidWeek = 0
	pay(totals(0, 15, 3, 0, "normal"), THIS_WEEK)
	pay(totals(9, 15, 3, 0, "normal"), THIS_WEEK)
	assert(balance == 375 + 300 + 9 and wins == 0, "a wipe after floor 3 keeps the trial and is no win")

	newRun()
	lastPaidWeek = 0
	pay(totals(4, 2, 0, 0, "normal"), THIS_WEEK)
	assert(balance == 34 and lastPaidWeek == 0, "leaving early pays what was reached and leaves the trial open")

	newRun()
	lastPaidWeek = THIS_WEEK + 1
	pay(totals(0, 15, 3, 0, "normal"), THIS_WEEK)
	assert(balance == 375 and lastPaidWeek == THIS_WEEK + 1, "a run from an older week does not pay its trial")
end

local function testIds()
	assert(Progression.encodeIds({ b = true, a = true }) == "a,b", "sorted, so an unchanged set does not replicate")
	assert(Progression.encodeIds({ a = true, b = false }) == "a", "only what is owned")
	local ids = Progression.decodeIds("a,b")
	assert(ids.a and ids.b and next(Progression.decodeIds("")) == nil, "and read back")
	assert(next(Progression.decodeIds(nil)) == nil, "an attribute that has not arrived is an empty set")
end

local function testAmounts()
	assert(Progression.formatAmount(1561) == "1.561" and Progression.formatAmount(1234567) == "1.234.567", "thousands")
	assert(Progression.formatAmount(0) == "0" and Progression.formatAmount(100) == "100", "no stray point")
end

function Progression.selfTest()
	testAmounts()
	testPayout()
	testCatalogue()
	testPurchases()
	testProfileFrom()
	testMissing()
	testAbilityPool()
	testBonuses()
	testExtras()
	testWeeklyOwed()
	testDue()
	testIds()
end

return Progression
