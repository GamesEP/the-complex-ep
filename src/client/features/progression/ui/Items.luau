--!strict
--[[
	Everything the skill tree screen can show, read from `Config` for one player's profile. The panes
	draw the same `Item`, and there is no list of ids here: an ability added to
	`Config.ABILITY_UNLOCKS` appears by itself.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local Feats = require(Shared.features.progression.Feats)
local Progression = require(Shared.features.progression.Progression)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local CardEmblems = require(Client.ui.theme.CardEmblems)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

local Items = {}

-- "unknown" is a profile that has not loaded: nothing can be said about owning or affording.
export type State = "free" | "owned" | "affordable" | "poor" | "locked" | "unknown"

export type Item = {
	id: string,
	kind: Progression.PurchaseKind,
	title: string,
	effect: string,
	-- What it is, in a word: its branch, or that it is an ability or a perk.
	category: string,
	cost: number,
	state: State,
	emblem: CardEmblems.EmblemKind,
	-- Of its card and its emblem: an ability keeps its own, and a perk has the card's.
	tone: Color3?,
	-- Titles that would open it; only when locked.
	requires: { string },
}

-- A Hazaña: "owned" once done, "locked" until then.
export type FeatItem = {
	def: Config.FeatDef,
	state: State,
	emblem: CardEmblems.EmblemKind,
	-- How far a counted one is; nil for the others.
	count: number?,
}

Items.WORDS = {
	free = Text.t("tree.state.free"),
	owned = Text.t("tree.state.owned"),
	affordable = Text.t("tree.state.affordable"),
	poor = Text.t("tree.state.poor"),
	locked = Text.t("tree.state.locked"),
	unknown = "—",
} :: { [string]: string }

Items.TONES = {
	free = Theme.TEXT,
	owned = Theme.TEXT,
	affordable = Theme.FOCUS,
	poor = Theme.DANGER,
	locked = Theme.MUTED,
	unknown = Theme.MUTED,
} :: { [string]: Color3 }

-- The stats a run card also raises keep that card's emblem; the others borrow the closest one.
local STAT_EMBLEMS = {
	maxHealth = "cuirass",
	healingTaken = "bloodChalice",
	lifeOnKill = "bloodChalice",
	damage = "runicBlade",
	crit = "critCrosshair",
	eliteArmorDamage = "warhammer",
	heavyFinisherDamage = "warhammer",
	speed = "wingedBoot",
	dashDistance = "shadowStride",
	perfectDodgeWindow = "swiftFlux",
	perfectDodgeSlowSeconds = "frostCrystal",
	abilityCooldown = "hourglass",
	heavyCharge = "warhammer",
	abilityDuration = "hourglass",
	styleGain = "overchargeBolt",
	blockReduction = "cuirass",
	parryWindow = "parryCrest",
	parryProjectileDamage = "runicBlade",
	blockCooldown = "hourglass",
	parryStunSeconds = "overchargeBolt",
	healingGiven = "bloodChalice",
	reviveHealth = "relicSun",
	reviveImmunitySeconds = "cuirass",
	dropChance = "duoConvergence",
	buffDuration = "hourglass",
	coupHeal = "bloodChalice",
	reviveSeconds = "relicSun",
	rerolls = "duoConvergence",
	upgradeChoices = "critCrosshair",
} :: { [Config.MetaStat]: CardEmblems.EmblemKind }

local FEAT_EMBLEMS = {
	first_descent = "wingedBoot",
	fall_oh = "warhammer",
	fall_my = "twinDaggers",
	fall_gon = "plagueFlask",
	fortress_purged = "tripleSlash",
	dead_zone = "roar",
	helping_hand = "sanctuary",
	nobody_left_behind = "relicSun",
	together_again = "duoConvergence",
	united_edge = "runicBlade",
	full_company = "stainedDome",
	unbroken_oath = "parryCrest",
} :: { [string]: CardEmblems.EmblemKind }

local function stateOf(profile: Progression.Profile?, kind: Progression.PurchaseKind, id: string): State
	if not profile then
		return "unknown"
	end
	local why = Progression.refusal(profile, kind, id)
	if why == "owned" or why == "poor" or why == "locked" then
		return why
	end
	return "affordable"
end

local function bonusItem(
	kind: Progression.PurchaseKind,
	def: Config.TreeNodeDef | Config.RunPerkDef,
	profile: Progression.Profile?
): Item
	local requires: { string } = {}
	local state: State = stateOf(profile, kind, def.id)
	for _, needed in ipairs(if profile then Progression.missing(kind, def.id, profile) else {}) do
		table.insert(requires, Text.t(`{kind}.{needed}.title`))
	end
	return {
		id = def.id,
		kind = kind,
		title = Text.t(`{kind}.{def.id}.title`),
		effect = Text.t(`{kind}.{def.id}.effect`, { v = (def :: any).shown }),
		category = if kind == "node" then Text.t(`branch.{(def :: any).branch}.name`) else Text.t("tree.kind.perk"),
		cost = def.cost,
		state = state,
		emblem = STAT_EMBLEMS[def.stat],
		tone = if kind == "node" then Theme.TEXT elseif state == "locked" then Theme.MUTED else nil,
		requires = requires,
	}
end

local function abilityItem(id: string, cost: number, state: State): Item
	local def = Config.ABILITIES[id]
	return {
		id = id,
		kind = "ability",
		title = Text.t(`ability.{id}.name`),
		effect = Text.t(`ability.{id}.effect`),
		category = Text.t("tree.kind.ability"),
		cost = cost,
		state = state,
		emblem = CardEmblems.resolveKind("newAbility", id, nil),
		tone = if def then def.color else nil,
		requires = {},
	}
end

function Items.ofBranch(branchId: string, profile: Progression.Profile?): { Item }
	local items: { Item } = {}
	for _, def in ipairs(Config.TREE_NODES) do
		if def.branch == branchId then
			table.insert(items, bonusItem("node", def, profile))
		end
	end
	return items
end

-- The free ones first: they are what the bought ones join.
function Items.ofAbilities(profile: Progression.Profile?): { Item }
	local items: { Item } = {}
	for _, id in ipairs(Config.FREE_ABILITIES) do
		table.insert(items, abilityItem(id, 0, "free"))
	end
	for _, def in ipairs(Config.ABILITY_UNLOCKS) do
		table.insert(items, abilityItem(def.id, def.cost, stateOf(profile, "ability", def.id)))
	end
	return items
end

function Items.ofPerks(profile: Progression.Profile?): { Item }
	local items: { Item } = {}
	for _, def in ipairs(Config.RUN_PERKS) do
		table.insert(items, bonusItem("perk", def, profile))
	end
	return items
end

-- `saved` is nil until the profile is ready.
function Items.ofFeats(saved: Feats.Saved?): { FeatItem }
	local items: { FeatItem } = {}
	for _, def in ipairs(Config.FEATS) do
		local state: State = "unknown"
		if saved then
			state = if saved.feats[def.id] then "owned" else "locked"
		end
		table.insert(items, {
			def = def,
			state = state,
			emblem = FEAT_EMBLEMS[def.id] or "relicSun",
			count = if saved then Feats.progress(def, saved) else nil,
		})
	end
	return items
end

function Items.isOwned(item: Item): boolean
	return item.state == "owned" or item.state == "free"
end

-- How many nodes of a branch are owned, out of how many: `4/7`.
function Items.branchCount(branchId: string, profile: Progression.Profile?): string
	local total, owned = 0, 0
	for _, def in ipairs(Config.TREE_NODES) do
		if def.branch == branchId then
			total += 1
			if profile and profile.nodes[def.id] then
				owned += 1
			end
		end
	end
	return `{if profile then tostring(owned) else Items.WORDS.unknown}/{total}`
end

-- The price, where it says something: not on what is owned, and not on what cannot be bought next.
function Items.price(item: Item, name: string?): any
	if item.state ~= "affordable" and item.state ~= "poor" and item.state ~= "unknown" then
		return nil
	end
	return React.createElement(Kit.Currency, {
		name = name,
		amount = Text.number(item.cost),
		isShort = item.state == "poor",
		isOff = item.state == "unknown",
	})
end

return Items
