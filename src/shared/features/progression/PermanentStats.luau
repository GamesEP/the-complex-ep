--!strict
--[[
	What a player's skill tree, run perks and the run's combat blessing add to their stats, read from
	the `OwnedNodes`, `OwnedPerks` and `Blessing` attributes. Both sides read it here, so a client's prediction and the server's check
	use the same number (roadmap RP-06). See docs/progression.md.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)
local Config = require(script.Parent.Parent.Parent.core.Config)
local Progression = require(script.Parent.Progression)

local PermanentStats = {}

export type Stats = { [string]: number }

-- The part of a run's build (`UpgradePool.PlayerBuild`) that permanent stats add to.
type RunBonuses = {
	maxHealthBonus: number,
	damageBonus: number,
	speedBonus: number,
	critChance: number,
	lifeOnKill: number,
	heavyChargeMult: number,
}

type Cached = { nodes: any, perks: any, blessing: any, stats: Stats }

local OWNED_NODES = Attr.Player.OwnedNodes
local OWNED_PERKS = Attr.Player.OwnedPerks
local BLESSING = Attr.Player.Blessing

local cache: { [Instance]: Cached } = setmetatable({}, { __mode = "k" }) :: any

-- Takes the raw attribute values: nil, a profile that is not ready, is every bonus at 0.
function PermanentStats.from(nodes: any, perks: any, blessing: any): Stats
	local profile = Progression.emptyProfile()
	profile.nodes = Progression.decodeIds(nodes)
	profile.perks = Progression.decodeIds(perks)
	local stats = Progression.bonuses(profile)
	local blessed = Config.BLESSINGS[blessing or ""]
	if blessed and blessed.slot == "combat" then
		for stat, amount in pairs(blessed.stats) do
			stats[stat] += amount
		end
	end
	-- Frozen because `of` hands the same table to every caller.
	return table.freeze(stats)
end

-- Cheap enough for every frame: it only decodes again when an attribute changed.
function PermanentStats.of(player: Instance): Stats
	local nodes = player:GetAttribute(OWNED_NODES)
	local perks = player:GetAttribute(OWNED_PERKS)
	local blessing = player:GetAttribute(BLESSING)
	local cached = cache[player]
	if cached and cached.nodes == nodes and cached.perks == perks and cached.blessing == blessing then
		return cached.stats
	end
	local stats = PermanentStats.from(nodes, perks, blessing)
	cache[player] = { nodes = nodes, perks = perks, blessing = blessing, stats = stats }
	return stats
end

-- The six stats a run upgrade also raises, as the `Upgrade*` attributes carry them: the run's part
-- and the permanent part together, inside the run's own caps.
function PermanentStats.mergedAttributes(run: RunBonuses, stats: Stats): { [string]: number }
	return {
		[Attr.Player.UpgradeMaxHealthBonus] = run.maxHealthBonus + stats.maxHealth,
		[Attr.Player.UpgradeDamageMult] = 1 + run.damageBonus + stats.damage,
		[Attr.Player.UpgradeSpeedMult] = 1 + run.speedBonus + stats.speed,
		[Attr.Player.UpgradeCritChance] = math.min(run.critChance + stats.crit, Config.MAX_CRIT_CHANCE),
		[Attr.Player.UpgradeLifeOnKill] = run.lifeOnKill + stats.lifeOnKill,
		[Attr.Player.UpgradeHeavyChargeMult] = math.max(
			run.heavyChargeMult * (1 - stats.heavyCharge),
			Config.MIN_HEAVY_CHARGE_MULT
		),
	}
end

--=============================================================================
-- Self test
--=============================================================================

local function testFrom()
	assert(PermanentStats.from(nil, nil).damage == 0, "a profile that has not arrived adds nothing")
	local damage = PermanentStats.from("offense_1,offense_a1", nil).damage
	assert(math.abs(damage - 0.06) < 1e-9, `two damage nodes add up (got {damage})`)
	assert(PermanentStats.from(nil, "fast_revive").reviveSeconds == 1.5, "a perk counts too")

	local blessed = PermanentStats.from("vitality_1", nil, "bulwark")
	assert(blessed.maxHealth == 30 and blessed.damage == 0, "a blessing adds to its stat, on top of the tree")
	assert(PermanentStats.from(nil, nil, "").maxHealth == 0, "no blessing, nothing")
	assert(PermanentStats.from(nil, nil, "retired").maxHealth == 0, "nor from one this build does not have")
	assert(PermanentStats.from(nil, nil, "fortune").damage == 0, "Fortuna is no stat of a player")
end

local function testOf()
	local attributes: { [string]: any } = {}
	local stub = {
		GetAttribute = function(_: any, name: string): any
			return attributes[name]
		end,
	} :: any
	local none = PermanentStats.of(stub)
	assert(none.maxHealth == 0 and PermanentStats.of(stub) == none, "unchanged attributes are not decoded again")
	attributes[Attr.Player.OwnedNodes] = "vitality_1"
	local node = PermanentStats.of(stub)
	assert(node ~= none and node.maxHealth == 5, "a bought node is seen on the next read")
	attributes[Attr.Player.OwnedPerks] = "reroll_1"
	local perk = PermanentStats.of(stub)
	assert(perk ~= node and perk.rerolls == 1 and perk.maxHealth == 5, "and so is a perk")
	assert(PermanentStats.of(stub) == perk, "then it is cached again")
	attributes[Attr.Player.Blessing] = "bulwark"
	assert(PermanentStats.of(stub).maxHealth == 30, "a blessing is seen when it appears")
	attributes[Attr.Player.Blessing] = ""
	assert(PermanentStats.of(stub).maxHealth == 5, "and when it ends")
end

local function testMerged()
	local run = {
		maxHealthBonus = 25,
		damageBonus = 0.2,
		speedBonus = 0.12,
		critChance = 0.15,
		lifeOnKill = 8,
		heavyChargeMult = 0.8,
	}
	local plain = PermanentStats.mergedAttributes(run, PermanentStats.from(nil, nil))
	assert(plain[Attr.Player.UpgradeMaxHealthBonus] == 25, "owning nothing leaves the run's bonus alone")
	assert(plain[Attr.Player.UpgradeDamageMult] == 1.2, "a bonus becomes a multiplier")
	assert(plain[Attr.Player.UpgradeHeavyChargeMult] == 0.8, "and a multiplier stays as it is")

	local stats = PermanentStats.from("vitality_1,vitality_b1,offense_1,offense_2,mobility_1,mastery_2", nil)
	local merged = PermanentStats.mergedAttributes(run, stats)
	local expected = {
		[Attr.Player.UpgradeMaxHealthBonus] = 30,
		[Attr.Player.UpgradeDamageMult] = 1.23,
		[Attr.Player.UpgradeSpeedMult] = 1.15,
		[Attr.Player.UpgradeCritChance] = 0.18,
		[Attr.Player.UpgradeLifeOnKill] = 9,
		[Attr.Player.UpgradeHeavyChargeMult] = 0.8 * 0.95,
	}
	for name, value in pairs(expected) do
		assert(math.abs(merged[name] - value) < 1e-9, `{name} is {value} (got {merged[name]})`)
	end
	for name in pairs(merged) do
		assert(expected[name], `{name} is not one of the six stats that merge`)
	end

	run.critChance = Config.MAX_CRIT_CHANCE
	run.heavyChargeMult = Config.MIN_HEAVY_CHARGE_MULT
	local capped = PermanentStats.mergedAttributes(run, stats)
	assert(capped[Attr.Player.UpgradeCritChance] == Config.MAX_CRIT_CHANCE, "the tree cannot pass the crit cap")
	assert(capped[Attr.Player.UpgradeHeavyChargeMult] == Config.MIN_HEAVY_CHARGE_MULT, "nor the heavy charge floor")
end

function PermanentStats.selfTest()
	testFrom()
	testOf()
	testMerged()
end

return PermanentStats
