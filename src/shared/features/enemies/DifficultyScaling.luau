--!strict
--[[
	How a difficulty tier and the party size scale enemies: wave counts, damage, movement/attack
	speeds, and health, from `Config.DIFFICULTIES`. The tiers themselves are `core/Difficulty`.

	Boss kinds (`spec.isBoss == true`) keep their count at 1 while still scaling health (for
	difficulty & 1-4 player co-op), damage, and movement speed.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local Difficulty = require(script.Parent.Parent.Parent.core.Difficulty)

local DifficultyScaling = {}

local ATTACK_DAMAGE_FIELDS = {
	"damage",
	"impactDamage",
	"tickDamage",
	"enemyDamage",
}

local ATTACK_SPEED_FIELDS = {
	"speed",
	"projectileSpeed",
}

local function scaleDamage(value: number, mult: number): number
	return math.max(1, math.round(value * mult * 10) / 10)
end

-- `base` under the difficulty `resolved` was scaled for: for damage that is not one of its attack fields.
function DifficultyScaling.extraDamage(resolved: { damageMultiplier: number? }, base: number): number
	return scaleDamage(base, resolved.damageMultiplier or 1)
end

function DifficultyScaling.coopWaveMultiplier(playerCount: number?): number
	local clamped = math.clamp(math.floor(playerCount or 1), 1, Config.PARTY_MAX_PLAYERS)
	return Config.COOP_WAVE_COUNT_SCALE[clamped] or 1.0
end

function DifficultyScaling.coopBossHealthMultiplier(playerCount: number?): number
	local clamped = math.clamp(math.floor(playerCount or 1), 1, Config.PARTY_MAX_PLAYERS)
	return Config.COOP_BOSS_HEALTH_SCALE[clamped] or 1.0
end

-- Scales an enemy count for `kind` under `diffId` and `playerCount` (1..4). Boss kinds never duplicate.
function DifficultyScaling.scaleCount(kind: string, baseCount: number, diffId: any, playerCount: number?): number
	if baseCount <= 0 then
		return 0
	end
	local kindSpec = Config.ENEMY_KINDS[kind]
	if kindSpec and kindSpec.isBoss == true then
		return math.floor(baseCount)
	end
	local diff = Difficulty.get(diffId)
	local coopMult = DifficultyScaling.coopWaveMultiplier(playerCount)
	return math.max(1, math.round(baseCount * diff.countMultiplier * coopMult))
end

function DifficultyScaling.scaleWave(
	wave: { [string]: number },
	diffId: any,
	playerCount: number?
): { [string]: number }
	local out: { [string]: number } = {}
	for kind, count in pairs(wave) do
		local scaled = DifficultyScaling.scaleCount(kind, count, diffId, playerCount)
		if scaled > 0 then
			out[kind] = scaled
		end
	end
	return out
end

-- Returns a deep-scaled copy of a `ResolvedEnemySpec` (produced by `EnemySpecs.resolveRaw`),
-- scaling base health, passive/grab damage, movement speed, and every phase's attack damage &
-- speed uniformly for `diffId` and `playerCount`.
function DifficultyScaling.scaleResolvedSpec(
	resolved: { [string]: any },
	diffId: any,
	playerCount: number?
): { [string]: any }
	local diff = Difficulty.get(diffId)
	local scaled = table.clone(resolved)
	scaled.damageMultiplier = diff.damageMultiplier
	if type(scaled.health) == "number" then
		local coopHp = if scaled.isBoss == true then DifficultyScaling.coopBossHealthMultiplier(playerCount) else 1.0
		scaled.health = math.max(1, math.round(scaled.health * diff.healthMultiplier * coopHp))
	end
	if type(scaled.speed) == "number" then
		scaled.speed = scaled.speed * diff.speedMultiplier
	end
	if type(scaled.grabDamagePerSecond) == "number" and scaled.grabDamagePerSecond > 0 then
		scaled.grabDamagePerSecond = scaleDamage(scaled.grabDamagePerSecond, diff.damageMultiplier)
	end
	if type(scaled.passiveContactDamage) == "number" and scaled.passiveContactDamage > 0 then
		scaled.passiveContactDamage = scaleDamage(scaled.passiveContactDamage, diff.damageMultiplier)
	end

	local scaledPhases = {}
	for i, phase in ipairs(resolved.phases or {}) do
		local nextPhase = table.clone(phase)
		if type(nextPhase.speed) == "number" then
			nextPhase.speed = nextPhase.speed * diff.speedMultiplier
		end
		local nextAttacks = {}
		local nextById: { [string]: any } = {}
		for _, atk in ipairs(phase.attacks or {}) do
			-- Annotated: inferred, the numeric writes below would give the copy a string->number indexer
			-- and make `nextAtk.id` a number.
			local nextAtk: { [string]: any } = table.clone(atk)
			nextAtk.params = if atk.params then table.clone(atk.params) else {}
			for _, key in ipairs(ATTACK_DAMAGE_FIELDS) do
				if type(nextAtk[key]) == "number" and nextAtk[key] > 0 then
					nextAtk[key] = scaleDamage(nextAtk[key], diff.damageMultiplier)
				end
			end
			for _, key in ipairs(ATTACK_SPEED_FIELDS) do
				if type(nextAtk[key]) == "number" and nextAtk[key] > 0 then
					nextAtk[key] = nextAtk[key] * diff.speedMultiplier
				end
			end
			table.insert(nextAttacks, nextAtk)
			nextById[nextAtk.id] = nextAtk
		end
		nextPhase.attacks = nextAttacks
		nextPhase.attacksById = nextById
		scaledPhases[i] = nextPhase
	end
	scaled.phases = scaledPhases
	return scaled
end

-- A copy of a resolved spec that walks `mult` times as fast in every phase. Its attacks keep their own
-- speed, unlike under a difficulty (the Prisa protocol, plans/gdd/systems.md).
function DifficultyScaling.scaleMovement(resolved: { [string]: any }, mult: number): { [string]: any }
	if mult == 1 then
		return resolved
	end
	local scaled = table.clone(resolved)
	if type(scaled.speed) == "number" then
		scaled.speed *= mult
	end
	local phases = {}
	for i, phase in ipairs(resolved.phases or {}) do
		local nextPhase = table.clone(phase)
		if type(nextPhase.speed) == "number" then
			nextPhase.speed *= mult
		end
		phases[i] = nextPhase
	end
	scaled.phases = phases
	return scaled
end

--=============================================================================
-- Self test
--=============================================================================

function DifficultyScaling.selfTest()
	local e = Difficulty.get("easy")
	local z = Difficulty.get("deadzone")

	-- Wave scaling keeps at least 1 enemy per non-zero kind and scales up in Zona Muerta,
	-- while boss kinds never duplicate regardless of difficulty.
	local scaledEasy = DifficultyScaling.scaleWave({ melee = 4, ranged = 2 }, "easy")
	local scaledDead = DifficultyScaling.scaleWave({ melee = 4, ranged = 2 }, "deadzone")
	assert(
		scaledEasy.melee == math.max(1, math.round(4 * e.countMultiplier)) and scaledEasy.ranged >= 1,
		"easy trims enemy count cleanly"
	)
	assert(
		scaledDead.melee == math.round(4 * z.countMultiplier) and scaledDead.ranged == math.round(2 * z.countMultiplier),
		"Zona Muerta swells wave size"
	)
	assert(
		DifficultyScaling.scaleCount("bossOh", 1, "easy") == 1
			and DifficultyScaling.scaleCount("bossOh", 1, "deadzone") == 1,
		"boss count never duplicates"
	)

	-- Resolved spec scaling recalibrates health, speed, and all phase attack damage/speed without mutating source.
	local sample = {
		health = 100,
		speed = 20,
		phases = {
			{
				phaseIndex = 1,
				speed = 20,
				attacks = {
					{ id = "strike", damage = 10, speed = 50, params = {} },
					{ id = "slam", damage = 20, projectileSpeed = 40, params = {} },
					-- Typed so the entries may differ in shape; inferred, the first one fixes the element type.
				} :: { { [string]: any } },
			},
			{
				phaseIndex = 2,
				speed = 24,
				attacks = {
					{ id = "strike", damage = 12, speed = 60, params = {} },
				},
			},
		},
	}
	local deadSpec = DifficultyScaling.scaleResolvedSpec(sample, "deadzone")
	assert(
		sample.health == 100 and sample.phases[1].attacks[1].damage == 10,
		"scaleResolvedSpec never mutates base spec"
	)
	assert(
		deadSpec.health == math.round(100 * z.healthMultiplier)
			and deadSpec.phases[1].attacksById.strike.damage == scaleDamage(10, z.damageMultiplier)
			and deadSpec.phases[1].attacksById.slam.damage == scaleDamage(20, z.damageMultiplier)
			and deadSpec.phases[2].attacksById.strike.damage == scaleDamage(12, z.damageMultiplier),
		"Zona Muerta scales health and every phase's attack damage"
	)
	assert(
		DifficultyScaling.extraDamage(deadSpec :: any, 5) == scaleDamage(5, z.damageMultiplier)
			and DifficultyScaling.extraDamage(sample :: any, 5) == 5,
		"damage outside the attack fields follows the tier too"
	)
	assert(math.abs(deadSpec.speed - 20 * z.speedMultiplier) < 1e-5, "Zona Muerta scales movement speed")
	assert(
		math.abs(deadSpec.phases[1].attacksById.slam.projectileSpeed - 40 * z.speedMultiplier) < 1e-5,
		"Zona Muerta scales attack projectile speed"
	)

	-- Co-op scaling (1..4 players): waves swell smoothly, bosses never duplicate, boss HP scales up.
	local soloWave = DifficultyScaling.scaleWave({ melee = 4, bossOh = 1 }, "normal", 1)
	local duoWave = DifficultyScaling.scaleWave({ melee = 4, bossOh = 1 }, "normal", 2)
	local quadWave = DifficultyScaling.scaleWave({ melee = 4, bossOh = 1 }, "normal", 4)
	assert(
		soloWave.melee == 4 and duoWave.melee > soloWave.melee and quadWave.melee > duoWave.melee,
		"co-op wave counts scale 1->4"
	)
	assert(soloWave.bossOh == 1 and duoWave.bossOh == 1 and quadWave.bossOh == 1, "co-op never duplicates bosses")

	local bossBase =
		{ health = 1000, isBoss = true, speed = 15, phases = { { phaseIndex = 1, speed = 15, attacks = {} } } }
	local boss1 = DifficultyScaling.scaleResolvedSpec(bossBase, "normal", 1)
	local boss4 = DifficultyScaling.scaleResolvedSpec(bossBase, "normal", 4)
	assert(boss1.health == 1000 and boss4.health > boss1.health, "boss HP scales for 4-player co-op")
	local mobBase = { health = 100, speed = 15, phases = { { phaseIndex = 1, speed = 15, attacks = {} } } }
	local mob1 = DifficultyScaling.scaleResolvedSpec(mobBase, "normal", 1)
	local mob4 = DifficultyScaling.scaleResolvedSpec(mobBase, "normal", 4)
	assert(mob1.health == mob4.health, "regular enemy HP stays crisp in co-op while count scales")

	-- The Prisa protocol: walking only, in every phase, bosses included.
	local bossTwo = table.clone(sample) :: { [string]: any }
	bossTwo.isBoss = true
	local quick = DifficultyScaling.scaleMovement(bossTwo, 1.15)
	assert(math.abs(quick.speed - 23) < 1e-6, "it walks faster")
	assert(
		math.abs(quick.phases[1].speed - 23) < 1e-6 and math.abs(quick.phases[2].speed - 27.6) < 1e-6,
		"in every phase"
	)
	assert(
		quick.phases[1].attacks[1].speed == 50 and quick.phases[1].attacks[2].projectileSpeed == 40,
		"its attacks and shots do not"
	)
	assert(sample.speed == 20 and sample.phases[1].speed == 20, "scaleMovement never mutates the spec it is given")
end

return DifficultyScaling
