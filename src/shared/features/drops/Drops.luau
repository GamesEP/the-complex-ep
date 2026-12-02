--!strict
--[[
	Pure rules for enemy combat drops: rolling the 30% drop chance and picking a weighted kind
	(heal / damage / speed). What a drop does once picked up is combat's, in
	`shared/features/combat/DropBuffs`.

	Pure so `make test` verifies the exact probability threshold offline. See docs/combat.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Drops = {}

-- The kinds are named in Config, so combat can apply one without requiring this feature.
export type DropKind = Config.DropKind

-- Deterministic order for enemy-kill drops (defense spawns periodically on the map instead).
local KINDS: { DropKind } = { "heal", "damage", "speed" }
local ALL_KINDS: { DropKind } = { "heal", "damage", "speed", "defense" }

-- Rolls whether a defeated enemy drops an item and which kind. `chanceRoll` and `kindRoll` are
-- uniform values in [0, 1). Returns nil when `chanceRoll >= dropChance`.
function Drops.roll(chanceRoll: number, kindRoll: number, dropChance: number, weights: { [string]: number }): DropKind?
	if dropChance <= 0 or chanceRoll >= dropChance then
		return nil
	end

	local total = 0
	for _, kind in ipairs(KINDS) do
		local w = weights[kind] or 0
		if w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil
	end

	local target = math.clamp(kindRoll, 0, 0.999999) * total
	local cursor = 0
	for i = 1, #KINDS do
		local kind: DropKind = KINDS[i]
		local w = weights[kind] or 0
		if w > 0 then
			cursor += w
			if target < cursor then
				return kind
			end
		end
	end
	return KINDS[#KINDS]
end

--=============================================================================
-- Self test
--=============================================================================

function Drops.selfTest()
	-- Drop probability gate (30% default in Config.DROP_CHANCE).
	assert(Config.DROP_CHANCE > 0 and Config.DROP_CHANCE < 1, "DROP_CHANCE must be a fraction between 0 and 1")
	assert(math.abs(Config.DROP_CHANCE - 0.30) < 1e-6, "DROP_CHANCE defaults to 30%")

	local weights = { heal = 40, damage = 30, speed = 30 }
	assert(Drops.roll(0.30, 0.1, 0.30, weights) == nil, "roll at threshold does not drop")
	assert(Drops.roll(0.85, 0.1, 0.30, weights) == nil, "high roll does not drop")
	assert(Drops.roll(0.0, 0.0, 0.30, weights) == "heal", "low kindRoll picks heal")
	assert(Drops.roll(0.29, 0.39, 0.30, weights) == "heal", "just below heal boundary picks heal")
	assert(Drops.roll(0.29, 0.45, 0.30, weights) == "damage", "mid kindRoll picks damage")
	assert(Drops.roll(0.29, 0.75, 0.30, weights) == "speed", "high kindRoll picks speed")

	-- Every kind has a configured model name.
	for _, kind in ipairs(ALL_KINDS) do
		assert(
			type(Config.DROP_MODELS[kind]) == "string" and #Config.DROP_MODELS[kind] > 0,
			`missing DROP_MODELS.{kind}`
		)
	end
end

return Drops
