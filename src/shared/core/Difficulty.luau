--!strict
--[[
	Which difficulty tiers exist (Fácil, Normal, Difícil, Zona Muerta) and the tier an id names,
	read from `Config.DIFFICULTIES`.

	Core rather than `enemies`, because the tier is vocabulary: party, run, the start screen and
	the combat HUD all validate or display it. How a tier scales an enemy is the enemies feature's
	own business, in `shared/features/enemies/DifficultyScaling`.
]]

local Config = require(script.Parent.Config)
local Text = require(script.Parent.Text)

local Difficulty = {}

function Difficulty.isValid(id: any): boolean
	return type(id) == "string" and Config.DIFFICULTIES[id] ~= nil
end

-- An unknown or missing id answers the default tier rather than nil, so a stale attribute or a
-- malformed payload can never leave a caller without multipliers.
function Difficulty.get(id: any): Config.DifficultyDef
	if type(id) == "string" and Config.DIFFICULTIES[id] then
		return Config.DIFFICULTIES[id]
	end
	return Config.DIFFICULTIES[Config.DEFAULT_DIFFICULTY]
end

-- What a tier multiplies, as a client shows it: to two significant figures, so 1.35 is 1.4.
function Difficulty.figures(id: any): { count: number, damage: number, speed: number, health: number }
	local def = Difficulty.get(id)
	local function short(multiplier: number): number
		return tonumber(string.format("%.2g", multiplier)) or multiplier
	end
	return {
		count = short(def.countMultiplier),
		damage = short(def.damageMultiplier),
		speed = short(def.speedMultiplier),
		health = short(def.healthMultiplier),
	}
end

-- The line under a difficulty selector: what the tier is like and what it multiplies, for a client.
function Difficulty.summary(id: any): string
	local def = Difficulty.get(id)
	local figures = Difficulty.figures(id)
	return Text.t("difficulty.summary", {
		description = Text.msg(`difficulty.{def.id}.description`),
		count = figures.count,
		damage = figures.damage,
		speed = figures.speed,
		health = figures.health,
	})
end

--=============================================================================
-- Self test
--=============================================================================

function Difficulty.selfTest()
	for _, id in ipairs(Config.DIFFICULTY_ORDER) do
		assert(Difficulty.isValid(id), `DIFFICULTY_ORDER names unknown difficulty "{id}"`)
		local d = Difficulty.get(id)
		assert(
			d.countMultiplier > 0 and d.damageMultiplier > 0 and d.speedMultiplier > 0 and d.healthMultiplier > 0,
			`{id} multipliers must be positive`
		)
	end
	assert(not Difficulty.isValid("impossible") and not Difficulty.isValid(nil), "invalid difficulty rejected")
	assert(
		Difficulty.get("unknown") == Config.DIFFICULTIES[Config.DEFAULT_DIFFICULTY],
		"unknown id falls back to normal"
	)

	-- Strictly increasing challenge from Easy -> Normal -> Hard -> Zona Muerta.
	local e = Difficulty.get("easy")
	local n = Difficulty.get("normal")
	local h = Difficulty.get("hard")
	local z = Difficulty.get("deadzone")
	assert(
		e.countMultiplier < n.countMultiplier
			and n.countMultiplier < h.countMultiplier
			and h.countMultiplier < z.countMultiplier,
		"counts scale up"
	)
	assert(
		e.damageMultiplier < n.damageMultiplier
			and n.damageMultiplier < h.damageMultiplier
			and h.damageMultiplier < z.damageMultiplier,
		"damage scales up"
	)
	assert(
		e.speedMultiplier < n.speedMultiplier
			and n.speedMultiplier < h.speedMultiplier
			and h.speedMultiplier < z.speedMultiplier,
		"speed scales up"
	)
end

return Difficulty
