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
	title: string,
	effect: string,
	stat: MetaStat,
	amount: number,
	cost: number,
	-- Owning any one of these opens the node; empty means it is open from the start.
	requiresAny: { string },
}

export type TreeBranchDef = { id: string, displayName: string }

export type AbilityUnlockDef = { id: string, cost: number }

export type RunPerkDef = {
	id: string,
	title: string,
	effect: string,
	stat: MetaStat,
	amount: number,
	cost: number,
	requiresAny: { string },
}

Config.CURRENCY_NAME = "Cenizas"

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

-- `{v}` in an effect becomes the amount as shown: a whole percent, or the number itself when
-- `flat`. Written once, so the text cannot promise a different number from the one applied.
type NodeText = { title: string, effect: string, stat: MetaStat, amount: number, flat: boolean? }

local BRANCHES: { { id: string, displayName: string, nodes: { [TreeSlot]: NodeText } } } = {
	{
		id = "vitality",
		displayName = "VITALIDAD",
		nodes = {
			["1"] = { title = "Sangre Firme", effect = "+{v} vida", stat = "maxHealth", amount = 5, flat = true },
			["2"] = {
				title = "Cáliz Recio",
				effect = "+{v}% curación recibida",
				stat = "healingTaken",
				amount = 0.10,
			},
			a1 = { title = "Piel de Hierro", effect = "+{v} vida", stat = "maxHealth", amount = 5, flat = true },
			a2 = { title = "Corazón de Piedra", effect = "+{v} vida", stat = "maxHealth", amount = 5, flat = true },
			b1 = {
				title = "Sed Contenida",
				effect = "+{v} vida al eliminar",
				stat = "lifeOnKill",
				amount = 1,
				flat = true,
			},
			b2 = {
				title = "Cáliz Rebosante",
				effect = "+{v}% curación recibida",
				stat = "healingTaken",
				amount = 0.10,
			},
			top = { title = "Voluntad de Piedra", effect = "+{v} vida", stat = "maxHealth", amount = 10, flat = true },
		},
	},
	{
		id = "offense",
		displayName = "OFENSIVA",
		nodes = {
			["1"] = { title = "Filo Templado", effect = "+{v}% daño", stat = "damage", amount = 0.03 },
			["2"] = { title = "Golpe Certero", effect = "+{v}% crítico", stat = "crit", amount = 0.03 },
			a1 = { title = "Acero Pesado", effect = "+{v}% daño", stat = "damage", amount = 0.03 },
			a2 = { title = "Mano Firme", effect = "+{v}% daño", stat = "damage", amount = 0.04 },
			b1 = { title = "Ojo del Verdugo", effect = "+{v}% crítico", stat = "crit", amount = 0.03 },
			b2 = { title = "Quiebre", effect = "+{v}% daño al blindaje", stat = "eliteArmorDamage", amount = 0.15 },
			top = { title = "Sentencia", effect = "+{v}% remate y pesado", stat = "heavyFinisherDamage", amount = 0.08 },
		},
	},
	{
		id = "mobility",
		displayName = "MOVILIDAD",
		nodes = {
			["1"] = { title = "Paso Ágil", effect = "+{v}% velocidad", stat = "speed", amount = 0.03 },
			["2"] = {
				title = "Impulso Largo",
				effect = "+{v}% distancia del Dash",
				stat = "dashDistance",
				amount = 0.05,
			},
			a1 = { title = "Zancada Firme", effect = "+{v}% velocidad", stat = "speed", amount = 0.03 },
			a2 = { title = "Viento de Nave", effect = "+{v}% velocidad", stat = "speed", amount = 0.03 },
			b1 = { title = "Sombra Larga", effect = "+{v}% distancia del Dash", stat = "dashDistance", amount = 0.05 },
			b2 = {
				title = "Reflejo",
				effect = "+{v} s de esquiva perfecta",
				stat = "perfectDodgeWindow",
				amount = 0.02,
				flat = true,
			},
			top = {
				title = "Paso Fantasmal",
				effect = "La esquiva perfecta ralentiza {v} s más",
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
		displayName = "MAESTRÍA",
		nodes = {
			["1"] = {
				title = "Pulso Rúnico",
				effect = "-{v}% recarga de habilidades",
				stat = "abilityCooldown",
				amount = 0.03,
			},
			["2"] = { title = "Temple", effect = "-{v}% carga del pesado", stat = "heavyCharge", amount = 0.05 },
			a1 = {
				title = "Cadencia Arcana",
				effect = "-{v}% recarga de habilidades",
				stat = "abilityCooldown",
				amount = 0.04,
			},
			a2 = {
				title = "Eco Arcano",
				effect = "+{v}% duración de habilidades",
				stat = "abilityDuration",
				amount = 0.10,
			},
			b1 = { title = "Brazo Templado", effect = "-{v}% carga del pesado", stat = "heavyCharge", amount = 0.05 },
			b2 = { title = "Resonancia", effect = "+{v}% puntos de estilo", stat = "styleGain", amount = 0.08 },
			top = {
				title = "Dominio",
				effect = "-{v}% recarga de habilidades",
				stat = "abilityCooldown",
				amount = 0.05,
			},
		},
	},
	{
		-- No parry bonus here: any amount above 0 switches on the whole Represalia Sagrada wave.
		id = "guard",
		displayName = "GUARDIA",
		nodes = {
			["1"] = { title = "Guardia Firme", effect = "+{v}% bloqueo", stat = "blockReduction", amount = 0.02 },
			["2"] = {
				title = "Ojo Atento",
				effect = "+{v} s de ventana de parry",
				stat = "parryWindow",
				amount = 0.02,
				flat = true,
			},
			a1 = { title = "Muro", effect = "+{v}% bloqueo", stat = "blockReduction", amount = 0.03 },
			a2 = {
				title = "Devolución",
				effect = "+{v}% daño de disparos devueltos",
				stat = "parryProjectileDamage",
				amount = 0.20,
			},
			b1 = {
				title = "Muñeca Rápida",
				effect = "-{v}% recarga del bloqueo",
				stat = "blockCooldown",
				amount = 0.10,
			},
			b2 = {
				title = "Temple del Muro",
				effect = "+{v} s de ventana de parry",
				stat = "parryWindow",
				amount = 0.02,
				flat = true,
			},
			top = {
				title = "Represalia",
				effect = "El parry aturde {v} s más",
				stat = "parryStunSeconds",
				amount = 0.3,
				flat = true,
			},
		},
	},
	{
		id = "fellowship",
		displayName = "HERMANDAD",
		nodes = {
			["1"] = {
				title = "Pan Compartido",
				effect = "+{v}% curación a aliados",
				stat = "healingGiven",
				amount = 0.10,
			},
			["2"] = {
				title = "Vuelta en Pie",
				effect = "Revives con +{v}% de vida",
				stat = "reviveHealth",
				amount = 0.05,
			},
			a1 = { title = "Aliento Hondo", effect = "Revives con +{v}% de vida", stat = "reviveHealth", amount = 0.05 },
			a2 = {
				title = "Regreso Seguro",
				effect = "+{v} s de inmunidad al revivir",
				stat = "reviveImmunitySeconds",
				amount = 0.5,
				flat = true,
			},
			b1 = { title = "Fortuna", effect = "+{v}% probabilidad de drop", stat = "dropChance", amount = 0.02 },
			b2 = { title = "Reparto", effect = "+{v}% duración de buffs", stat = "buffDuration", amount = 0.10 },
			top = {
				title = "Misericordia",
				effect = "Golpe de Gracia: +{v} de cura",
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

local function shownAmount(node: NodeText): string
	if node.flat then
		return (string.gsub(tostring(node.amount), "%.", ","))
	end
	return tostring(math.round(node.amount * 100))
end

Config.TREE_BRANCHES = {} :: { TreeBranchDef }
Config.TREE_NODES = {} :: { TreeNodeDef }
for _, branch in ipairs(BRANCHES) do
	table.insert(Config.TREE_BRANCHES, { id = branch.id, displayName = branch.displayName })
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
			title = node.title,
			effect = (string.gsub(node.effect, "{v}", shownAmount(node))),
			stat = node.stat,
			amount = node.amount,
			cost = shape.cost,
			requiresAny = requiresAny,
		})
	end
end

-- Everyone drafts from these; the rest join a player's 1-of-3 pool once bought.
Config.FREE_ABILITIES = { "spin", "stinger", "healPulse" }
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
		title = "Mano del Destino I",
		effect = "Vuelve a tirar 1 oferta por run",
		stat = "rerolls",
		amount = 1,
		cost = 400,
		requiresAny = {},
	},
	{
		id = "reroll_2",
		title = "Mano del Destino II",
		effect = "Vuelve a tirar 2 ofertas por run",
		stat = "rerolls",
		amount = 1,
		cost = 900,
		requiresAny = { "reroll_1" },
	},
	{
		id = "fast_revive",
		title = "Aliento del Santuario",
		effect = "Revives a un aliado en 3,5 s",
		stat = "reviveSeconds",
		amount = 1.5,
		cost = 500,
		requiresAny = {},
	},
	{
		id = "fourth_card",
		title = "Visión Amplia",
		effect = "Las ofertas de sala muestran 4 tarjetas",
		stat = "upgradeChoices",
		amount = 1,
		cost = 1200,
		requiresAny = {},
	},
} :: { RunPerkDef }

return Config
