--!strict
-- Permanent progression: what a run pays in Cenizas and what they buy (plans/gdd/progression.md,
-- plans/gdd/unlocks.md, roadmap RP-03). The pure rules are
-- shared/features/progression/Progression.luau.
local Config = {}

-- Every permanent bonus is one of these, and bonuses to the same stat add up.
-- Fractions are of the base value ("damage" 0.03 = +3%); "blockReduction", "dropChance", "crit"
-- and "reviveHealth" are points added to a fraction; the "...Seconds", "...Window", "maxHealth",
-- "lifeOnKill", "coupHeal", "rerolls" and "upgradeChoices" are flat. "abilityCooldown",
-- "heavyCharge", "blockCooldown" and "reviveSeconds" are how much is taken off.
export type MetaStat =
	"maxHealth"
	| "healingTaken"
	| "lifeOnKill"
	| "damage"
	| "crit"
	| "eliteArmorDamage"
	| "heavyFinisherDamage"
	| "speed"
	| "dashDistance"
	| "perfectDodgeWindow"
	| "perfectDodgeSlowSeconds"
	| "abilityCooldown"
	| "heavyCharge"
	| "abilityDuration"
	| "styleGain"
	| "blockReduction"
	| "parryWindow"
	| "parryProjectileDamage"
	| "blockCooldown"
	| "parryStunSeconds"
	| "healingGiven"
	| "reviveHealth"
	| "reviveImmunitySeconds"
	| "dropChance"
	| "buffDuration"
	| "coupHeal"
	| "reviveSeconds"
	| "rerolls"
	| "upgradeChoices"

export type TreeSlot = "1" | "2" | "a1" | "a2" | "b1" | "b2" | "top"

export type TreeNodeDef = {
	id: string,
	branch: string,
	slot: TreeSlot,
	stat: MetaStat,
	amount: number,
	-- The `{v}` of its text (`node.<id>.effect`).
	shown: number,
	cost: number,
	-- Owning any one of these opens the node; empty means it is open from the start.
	requiresAny: { string },
}

export type TreeBranchDef = { id: string }

export type AbilityUnlockDef = { id: string, cost: number }

export type RunPerkDef = {
	id: string,
	stat: MetaStat,
	amount: number,
	cost: number,
	requiresAny: { string },
}

-- What a run pays. Enemy < room < floor < boss, so pushing on beats farming a room.
Config.CURRENCY_PER_ENEMY = 1
Config.CURRENCY_PER_ROOM = 15
Config.CURRENCY_PER_FLOOR = 50
Config.CURRENCY_PER_BOSS = 100
-- Rooms, floors and bosses only: a harder tier already sends more enemies.
Config.CURRENCY_DIFFICULTY_MULT = {
	easy = 0.75,
	normal = 1,
	hard = 1.35,
	deadzone = 1.75,
} :: { [string]: number }

-- The most each extra adds, as a fraction of the base payout. They add up and never multiply.
Config.CURRENCY_EXTRA_MAX = {
	protocols = 0.5,
	blessing = 0.5,
	boost = 1,
}

-- Every branch has this shape: a trunk of two, a fork into two paths of two, and a top that either
-- path opens.
local SHAPE: { { slot: TreeSlot, cost: number, requiresAny: { TreeSlot } } } = {
	{ slot = "1", cost = 60, requiresAny = {} },
	{ slot = "2", cost = 120, requiresAny = { "1" } },
	{ slot = "a1", cost = 220, requiresAny = { "2" } },
	{ slot = "a2", cost = 380, requiresAny = { "a1" } },
	{ slot = "b1", cost = 220, requiresAny = { "2" } },
	{ slot = "b2", cost = 380, requiresAny = { "b1" } },
	{ slot = "top", cost = 750, requiresAny = { "a2", "b2" } },
}

-- An amount is shown as a whole percent, or as the number itself when `flat`.
type NodeBonus = { stat: MetaStat, amount: number, flat: boolean? }

local BRANCHES: { { id: string, nodes: { [TreeSlot]: NodeBonus } } } = {
	{
		id = "vitality",
		nodes = {
			["1"] = { stat = "maxHealth", amount = 5, flat = true },
			["2"] = {
				stat = "healingTaken",
				amount = 0.10,
			},
			a1 = { stat = "maxHealth", amount = 5, flat = true },
			a2 = { stat = "maxHealth", amount = 5, flat = true },
			b1 = {
				stat = "lifeOnKill",
				amount = 1,
				flat = true,
			},
			b2 = {
				stat = "healingTaken",
				amount = 0.10,
			},
			top = { stat = "maxHealth", amount = 10, flat = true },
		},
	},
	{
		id = "offense",
		nodes = {
			["1"] = { stat = "damage", amount = 0.03 },
			["2"] = { stat = "crit", amount = 0.03 },
			a1 = { stat = "damage", amount = 0.03 },
			a2 = { stat = "damage", amount = 0.04 },
			b1 = { stat = "crit", amount = 0.03 },
			b2 = { stat = "eliteArmorDamage", amount = 0.15 },
			top = { stat = "heavyFinisherDamage", amount = 0.08 },
		},
	},
	{
		id = "mobility",
		nodes = {
			["1"] = { stat = "speed", amount = 0.03 },
			["2"] = {
				stat = "dashDistance",
				amount = 0.05,
			},
			a1 = { stat = "speed", amount = 0.03 },
			a2 = { stat = "speed", amount = 0.03 },
			b1 = { stat = "dashDistance", amount = 0.05 },
			b2 = {
				stat = "perfectDodgeWindow",
				amount = 0.02,
				flat = true,
			},
			top = {
				stat = "perfectDodgeSlowSeconds",
				amount = 0.5,
				flat = true,
			},
		},
	},
	{
		-- Its haste is for abilities only. The dash is already near its cooldown floor, and its
		-- i-frames nearly cover that floor (plans/gdd/unlocks.md).
		id = "mastery",
		nodes = {
			["1"] = {
				stat = "abilityCooldown",
				amount = 0.03,
			},
			["2"] = { stat = "heavyCharge", amount = 0.05 },
			a1 = {
				stat = "abilityCooldown",
				amount = 0.04,
			},
			a2 = {
				stat = "abilityDuration",
				amount = 0.10,
			},
			b1 = { stat = "heavyCharge", amount = 0.05 },
			b2 = { stat = "styleGain", amount = 0.08 },
			top = {
				stat = "abilityCooldown",
				amount = 0.05,
			},
		},
	},
	{
		-- No parry bonus here: any amount above 0 switches on the whole Represalia Sagrada wave.
		id = "guard",
		nodes = {
			["1"] = { stat = "blockReduction", amount = 0.02 },
			["2"] = {
				stat = "parryWindow",
				amount = 0.02,
				flat = true,
			},
			a1 = { stat = "blockReduction", amount = 0.03 },
			a2 = {
				stat = "parryProjectileDamage",
				amount = 0.20,
			},
			b1 = {
				stat = "blockCooldown",
				amount = 0.10,
			},
			b2 = {
				stat = "parryWindow",
				amount = 0.02,
				flat = true,
			},
			top = {
				stat = "parryStunSeconds",
				amount = 0.3,
				flat = true,
			},
		},
	},
	{
		id = "fellowship",
		nodes = {
			["1"] = {
				stat = "healingGiven",
				amount = 0.10,
			},
			["2"] = {
				stat = "reviveHealth",
				amount = 0.05,
			},
			a1 = { stat = "reviveHealth", amount = 0.05 },
			a2 = {
				stat = "reviveImmunitySeconds",
				amount = 0.5,
				flat = true,
			},
			b1 = { stat = "dropChance", amount = 0.02 },
			b2 = { stat = "buffDuration", amount = 0.10 },
			top = {
				stat = "coupHeal",
				amount = 3,
				flat = true,
			},
		},
	},
}

-- Saved in every profile. Renaming a branch or a slot takes the node away from whoever bought it.
local function nodeId(branch: string, slot: string): string
	return `{branch}_{slot}`
end

Config.TREE_BRANCHES = {} :: { TreeBranchDef }
Config.TREE_NODES = {} :: { TreeNodeDef }
for _, branch in ipairs(BRANCHES) do
	table.insert(Config.TREE_BRANCHES, { id = branch.id })
	for _, shape in ipairs(SHAPE) do
		local node = branch.nodes[shape.slot]
		local requiresAny: { string } = {}
		for _, slot in ipairs(shape.requiresAny) do
			table.insert(requiresAny, nodeId(branch.id, slot))
		end
		table.insert(Config.TREE_NODES, {
			id = nodeId(branch.id, shape.slot),
			branch = branch.id,
			slot = shape.slot,
			stat = node.stat,
			amount = node.amount,
			-- From the amount applied, so the text cannot promise a different one.
			shown = if node.flat then node.amount else math.round(node.amount * 100),
			cost = shape.cost,
			requiresAny = requiresAny,
		})
	end
end

-- Everyone drafts from these; the rest join a player's 1-of-3 pool once bought.
Config.FREE_ABILITIES = { "spin", "stinger", "healPulse", "overcharge" }
-- Only abilities that exist: the other 6 in plans/gdd/unlocks.md join as they are built.
Config.ABILITY_UNLOCKS = {
	{ id = "taunt", cost = 100 },
	{ id = "shockwave", cost = 200 },
	{ id = "bulwark", cost = 300 },
	{ id = "execute", cost = 400 },
	{ id = "lightLance", cost = 500 },
	{ id = "frostSeal", cost = 500 },
	{ id = "protectField", cost = 600 },
	{ id = "plagueScythe", cost = 600 },
	{ id = "overdrive", cost = 800 },
} :: { AbilityUnlockDef }

Config.RUN_PERKS = {
	{
		id = "reroll_1",
		stat = "rerolls",
		amount = 1,
		cost = 400,
		requiresAny = {},
	},
	{
		id = "reroll_2",
		stat = "rerolls",
		amount = 1,
		cost = 900,
		requiresAny = { "reroll_1" },
	},
	{
		id = "fast_revive",
		stat = "reviveSeconds",
		amount = 1.5,
		cost = 500,
		requiresAny = {},
	},
	{
		id = "fourth_card",
		stat = "upgradeChoices",
		amount = 1,
		cost = 1200,
		requiresAny = {},
	},
} :: { RunPerkDef }

return Config
