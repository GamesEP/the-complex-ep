--!strict
--[[
	Pure rules for elite enemies (plans/gdd/systems.md "Élites"): how many a wave gets, which of
	its enemies become elite and with which affix, how an affix reshapes the resolved spec, and how
	armour takes damage, breaks and refills.

	Pure so `make test` asserts them offline. Randomness is injected (`rng`) for the same reason.
	The server half that owns the per-enemy armour state is server/features/enemies/EnemyService/
	Elite.luau.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local Elites = {}

export type ArmorState = {
	armor: number,
	armorMax: number,
	lastHitAt: number,
}

export type ArmorHit = {
	-- Armour left after the hit.
	armor: number,
	-- The armour was still up when the hit landed, so the hit must not cause hitstun.
	held: boolean,
	-- This hit took the armour from above zero to zero.
	broke: boolean,
}

-- Elites in wave `waveIndex` of `waveCount` on `floor`, at difficulty `diffId`. `extra` is added to
-- every wave, whatever its floor gives.
function Elites.countForWave(
	floor: number,
	waveIndex: number,
	waveCount: number,
	diffId: string?,
	extra: number?
): number
	local added = extra or 0
	local row = Config.ELITES_PER_FLOOR[floor]
	if not row or row.perWave <= 0 then
		return added
	end
	if row.lastWaveOnly and waveIndex < waveCount then
		return added
	end
	local bonus = if diffId then Config.ELITE_HARD_BONUS[diffId] or 0 else 0
	return row.perWave + bonus + added
end

function Elites.isEligible(kind: string): boolean
	local spec = Config.ENEMY_KINDS[kind]
	return spec ~= nil and spec.isBoss ~= true and Config.ELITE_EXCLUDED_KINDS[kind] ~= true
end

-- Picks up to `count` eligible entries of `kinds` to make elite. Returns index -> affix id.
-- `rng()` returns a number in [0, 1), like `math.random()`.
function Elites.pick(kinds: { string }, count: number, rng: () -> number): { [number]: string }
	local candidates: { number } = {}
	for i, kind in ipairs(kinds) do
		if Elites.isEligible(kind) then
			table.insert(candidates, i)
		end
	end
	local picks: { [number]: string } = {}
	local order = Config.ELITE_AFFIX_ORDER
	for _ = 1, math.min(count, #candidates) do
		local slot = math.clamp(math.floor(rng() * #candidates) + 1, 1, #candidates)
		local index = table.remove(candidates, slot) :: number
		picks[index] = order[math.clamp(math.floor(rng() * #order) + 1, 1, #order)]
	end
	return picks
end

-- A copy of a resolved enemy spec with the elite health multiplier and `affix` applied. Speed
-- scales movement; cadence shrinks recovery and cooldowns but never windups, which are the
-- telegraph the player reads.
function Elites.applyAffix(spec: { [string]: any }, affix: string): { [string]: any }
	local def = Config.ELITE_AFFIXES[affix]
	assert(def ~= nil, `Elites: unknown affix "{affix}"`)
	local out = table.clone(spec)
	out.health = math.max(1, math.round((spec.health or 1) * Config.ELITE_HEALTH_MULT))
	if type(out.speed) == "number" then
		out.speed *= def.speedMult
	end
	if type(out.recover) == "number" then
		out.recover /= def.cadenceMult
	end
	local phases = {}
	for i, phase in ipairs(spec.phases or {}) do
		local p = table.clone(phase)
		if type(p.speed) == "number" then
			p.speed *= def.speedMult
		end
		if type(p.recover) == "number" then
			p.recover /= def.cadenceMult
		end
		local attacks = {}
		local byId: { [string]: any } = {}
		for _, atk in ipairs(phase.attacks or {}) do
			local a: { [string]: any } = table.clone(atk)
			if type(a.cooldown) == "number" then
				a.cooldown /= def.cadenceMult
			end
			if type(a.recover) == "number" then
				a.recover /= def.cadenceMult
			end
			table.insert(attacks, a)
			byId[a.id] = a
		end
		p.attacks = attacks
		p.attacksById = byId
		phases[i] = p
	end
	out.phases = phases
	return out
end

function Elites.armorMax(health: number, affix: string): number
	local def = Config.ELITE_AFFIXES[affix]
	local mult = if def then def.armorMult else 1
	return math.max(1, math.round(health * Config.ELITE_ARMOR_FRACTION * mult))
end

-- A damaging hit of `tier` landing on `state`. `armorMult` is the attacker's own bonus against
-- armour (Quiebre in the skill tree); the health the hit takes never sees it.
function Elites.hit(state: ArmorState, damage: number, tier: string, armorMult: number?): ArmorHit
	if state.armor <= 0 then
		return { armor = 0, held = false, broke = false }
	end
	local mult = (Config.ELITE_ARMOR_DAMAGE_MULT[tier] or 1) * (armorMult or 1)
	local left = math.max(state.armor - damage * mult, 0)
	return { armor = left, held = true, broke = left <= 0 }
end

-- A hard stun landing on `state`: it chips armour instead of stunning, unless that breaks it.
function Elites.stunHit(state: ArmorState): ArmorHit
	if state.armor <= 0 then
		return { armor = 0, held = false, broke = false }
	end
	local left = math.max(state.armor - state.armorMax * Config.ELITE_ARMOR_STUN_FRACTION, 0)
	return { armor = left, held = left > 0, broke = left <= 0 }
end

-- True when the armour is below full and nobody has hit it for the regen delay.
function Elites.shouldRegen(state: ArmorState, now: number): boolean
	return state.armor < state.armorMax and now - state.lastHitAt >= Config.ELITE_ARMOR_REGEN_DELAY
end

--=============================================================================
-- Self test
--=============================================================================

local function sequence(values: { number }): () -> number
	local i = 0
	return function()
		i = i % #values + 1
		return values[i]
	end
end

local function testCounts()
	assert(Elites.countForWave(1, 3, 3, "deadzone") == 0, "floor 1 never has elites, even on Zona Muerta")
	assert(Elites.countForWave(2, 1, 3, "normal") == 0, "floor 2 skips the early waves")
	assert(Elites.countForWave(2, 3, 3, "normal") == 1, "floor 2's last wave has one")
	assert(Elites.countForWave(3, 1, 3, "normal") == 1, "floors 3-4 have one per wave")
	assert(Elites.countForWave(5, 1, 2, "normal") == 2, "floor 5 has two per wave")
	assert(Elites.countForWave(4, 1, 3, "hard") == 2, "hard adds one")
	assert(Elites.countForWave(4, 1, 3, "easy") == 1, "easy adds none")
	assert(Elites.countForWave(9, 1, 1, "normal") == 0, "an unknown floor has none")
	-- The Acero protocol adds one to every wave, also where the floor has none.
	assert(Elites.countForWave(1, 1, 3, "normal", 1) == 1, "an extra elite works from floor 1")
	assert(Elites.countForWave(1, 1, 3, "deadzone", 1) == 1, "where the difficulty's own bonus still does not")
	assert(Elites.countForWave(2, 1, 3, "normal", 1) == 1, "and in floor 2's early waves")
	assert(Elites.countForWave(5, 1, 2, "hard", 1) == 4, "on top of the floor's and the difficulty's")
end

local function testPick()
	assert(not Elites.isEligible("hound") and not Elites.isEligible("exploder"), "swarm kinds are excluded")
	assert(not Elites.isEligible("skeleton") and not Elites.isEligible("bossOh"), "summons and bosses excluded")
	assert(Elites.isEligible("melee") and Elites.isEligible("frostKnight"), "regular kinds are eligible")
	local kinds = { "hound", "melee", "exploder", "ranged", "bossOh" }
	local picks = Elites.pick(kinds, 5, sequence({ 0.0, 0.9 }))
	local n = 0
	for index, affix in pairs(picks) do
		n += 1
		assert(Elites.isEligible(kinds[index]), "only eligible kinds are picked")
		assert(Config.ELITE_AFFIXES[affix] ~= nil, "a real affix is chosen")
	end
	assert(n == 2, "never more elites than eligible enemies")
	local none = Elites.pick({ "hound", "skeleton" }, 3, math.random)
	assert(next(none) == nil, "a wave of swarm kinds gets no elite")
	assert(next(Elites.pick({ "bossOh", "bossMy" }, 1, math.random)) == nil, "nor does a wave of only bosses")
end

local function testAffix()
	local spec = {
		health = 30,
		speed = 10,
		recover = 0.8,
		phases = {
			{ speed = 10, recover = 0.8, attacks = { { id = "a", windup = 0.5, cooldown = 2.6, recover = 0.65 } } },
		},
	}
	local swift = Elites.applyAffix(spec, "swift")
	assert(swift.health == 54, "elite health is multiplied")
	assert(math.abs(swift.phases[1].speed - 13) < 1e-6, "swift moves faster")
	assert(math.abs(swift.phases[1].attacksById.a.cooldown - 2) < 1e-6, "swift attacks more often")
	assert(swift.phases[1].attacksById.a.windup == 0.5, "the windup telegraph is untouched")
	assert(spec.health == 30 and spec.phases[1].attacks[1].cooldown == 2.6, "the input spec is not mutated")
	local armored = Elites.applyAffix(spec, "armored")
	assert(armored.phases[1].speed == 10, "armored keeps its speed")
	assert(Elites.armorMax(50, "armored") == 2 * Elites.armorMax(50, "swift"), "armored doubles the armour")
end

local function testArmor()
	local state: ArmorState = { armor = 30, armorMax = 30, lastHitAt = 0 }
	local light = Elites.hit(state, 10, "light")
	assert(light.held and not light.broke and light.armor == 20, "a light hit chips and holds")
	local heavy = Elites.hit({ armor = 20, armorMax = 30, lastHitAt = 0 }, 10, "heavy")
	assert(heavy.held and heavy.broke and heavy.armor == 0, "a heavy hit breaks it, and the breaking hit held")
	local quiebre = Elites.hit(state, 10, "light", 1.15)
	assert(math.abs(quiebre.armor - 18.5) < 1e-9, "an armour bonus of 15% takes 15% more armour")
	local after = Elites.hit({ armor = 0, armorMax = 30, lastHitAt = 0 }, 10, "light")
	assert(not after.held and not after.broke, "broken armour no longer holds hitstun off")
	local stun = Elites.stunHit(state)
	assert(stun.held and stun.armor == 15, "a hard stun chips half and does not stun")
	local stunBreak = Elites.stunHit({ armor = 10, armorMax = 30, lastHitAt = 0 })
	assert(stunBreak.broke and not stunBreak.held, "a hard stun that breaks the armour stuns")
	local delay = Config.ELITE_ARMOR_REGEN_DELAY
	assert(not Elites.shouldRegen({ armor = 5, armorMax = 30, lastHitAt = 10 }, 10 + delay - 0.1), "no regen early")
	assert(Elites.shouldRegen({ armor = 0, armorMax = 30, lastHitAt = 10 }, 10 + delay), "regen after the delay")
	assert(not Elites.shouldRegen({ armor = 30, armorMax = 30, lastHitAt = 0 }, 99), "full armour does not regen")
end

function Elites.selfTest()
	testCounts()
	testPick()
	testAffix()
	testArmor()
end

return Elites
