--!strict
--[[
	Pure rules for upgrade card rarities (plans/gdd/systems.md "Mejoras de run", roadmap CD-06):
	rolling one per card from the floor's weights, the amount a stat card gives at a rarity, the
	text that amount is shown with, and the levels an ability card adds. `UpgradePool` stamps the
	result on each card; the server applies the same numbers it showed.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Rarity = {}

local COMMON = "common"

function Rarity.def(rarity: string?): Config.RarityDef
	return Config.UPGRADE_RARITIES[rarity or COMMON] or Config.UPGRADE_RARITIES[COMMON]
end

-- One rarity for `floor` (clamped to the table). `rng()` returns [0, 1) like `math.random()`.
function Rarity.roll(floor: number?, rng: () -> number): string
	local weights = Config.UPGRADE_RARITY_WEIGHTS
	local maxFloor = #weights
	local row = weights[math.clamp(math.floor(floor or 1), 1, maxFloor)]
	local total = 0
	for _, w in ipairs(row) do
		total += w
	end
	local pick = rng() * total
	for i, w in ipairs(row) do
		pick -= w
		if pick < 0 then
			return Config.UPGRADE_RARITY_ORDER[i]
		end
	end
	return Config.UPGRADE_RARITY_ORDER[#row]
end

-- The amount a stat card gives at `rarity`, rounded to what the card shows: whole points for flat
-- stats, whole percents for fractional ones. Showing one number and applying another is the bug
-- this avoids.
function Rarity.statAmount(amount: number, percent: boolean, rarity: string?): number
	local scaled = amount * Rarity.def(rarity).mult
	if percent then
		return math.round(scaled * 100) / 100
	end
	return math.round(scaled)
end

-- The card text for a stat amount: `{v}` in the template becomes the shown number.
function Rarity.statEffect(template: string, amount: number, percent: boolean): string
	local shown = if percent then math.round(amount * 100) else amount
	return (string.gsub(template, "{v}", tostring(shown)))
end

-- Levels an ability card adds at `rarity`.
function Rarity.levelGain(rarity: string?): number
	return Rarity.def(rarity).levelGain
end

--=============================================================================
-- Self test
--=============================================================================

local function fixed(value: number): () -> number
	return function()
		return value
	end
end

function Rarity.selfTest()
	assert(Rarity.roll(1, fixed(0)) == "common", "the bottom of the roll is Común")
	assert(Rarity.roll(1, fixed(0.999)) == "legendary", "the top of the roll is Legendaria")
	assert(Rarity.roll(1, fixed(0.75)) == "rare", "floor 1: 0.75 lands in Rara (70..92)")
	assert(Rarity.roll(5, fixed(0.75)) == "epic", "floor 5: 0.75 lands in Épica (72..92)")
	assert(Rarity.roll(99, fixed(0.95)) == Rarity.roll(5, fixed(0.95)), "floors past the table use the last row")
	assert(Rarity.roll(nil, fixed(0)) == "common", "no floor reads as floor 1")

	for floor, row in pairs(Config.UPGRADE_RARITY_WEIGHTS) do
		local total = 0
		for _, w in ipairs(row) do
			total += w
		end
		assert(#row == #Config.UPGRADE_RARITY_ORDER, `floor {floor} has a weight per rarity`)
		assert(total == 100, `floor {floor} weights add up to 100`)
	end

	assert(Rarity.statAmount(25, false, "common") == 25, "Común is the base amount")
	assert(Rarity.statAmount(25, false, "rare") == 33, "flat amounts round to whole points (32.5 -> 33)")
	assert(Rarity.statAmount(0.2, true, "epic") == 0.32, "percent amounts round to whole percents")
	assert(Rarity.statAmount(0.15, true, "legendary") == 0.3, "Legendaria doubles")
	assert(Rarity.statEffect("+{v}% Daño total", 0.32, true) == "+32% Daño total", "percent text")
	assert(Rarity.statEffect("+{v} Vida Máx. y cura", 33, false) == "+33 Vida Máx. y cura", "flat text")
	assert(Rarity.levelGain("rare") == 1 and Rarity.levelGain("epic") == 2, "Épica adds two levels")
	assert(Rarity.levelGain(nil) == 1 and Rarity.levelGain("bogus") == 1, "unknown reads as Común")

	for _, def in ipairs(Config.STAT_UPGRADES) do
		assert(string.find(def.effect, "{v}", 1, true) ~= nil, `{def.id} effect needs a {"{v}"} placeholder`)
	end
end

return Rarity
