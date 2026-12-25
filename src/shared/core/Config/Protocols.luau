--!strict
-- Containment Protocols and the weekly trial (plans/gdd/systems.md "Protocolos de Contención",
-- plans/gdd/progression.md "Reto semanal", roadmap RP-33). The pure rules that read these are
-- shared/features/run/Protocols.luau.
local Config = {}

export type ProtocolDef = { title: string, effect: string, bonus: number }

-- What each one changes in the Run.
Config.PROTOCOL_HORDE_COUNT_MULT = 1.25
Config.PROTOCOL_STEEL_EXTRA_ELITES = 1
Config.PROTOCOL_HASTE_MOVE_MULT = 1.15
Config.PROTOCOL_BLOOD_DAMAGE_MULT = 1.25
Config.PROTOCOL_DROUGHT_HEAL_MULT = 0.5
Config.PROTOCOL_FRAIL_BOND_REVIVE_SECONDS = 3

-- Also the order they are listed, encoded and paired in: moving one changes every week's pair.
Config.PROTOCOL_ORDER = { "horde", "steel", "haste", "blood", "drought", "frailBond" }

local function percentOver(mult: number): number
	return math.round((mult - 1) * 100)
end

local function percentUnder(mult: number): number
	return math.round((1 - mult) * 100)
end

-- `bonus` is a fraction of the base payout. All of them together reach
-- `CURRENCY_EXTRA_MAX.protocols`.
Config.PROTOCOLS = {
	horde = {
		title = "Horda",
		effect = `{percentOver(Config.PROTOCOL_HORDE_COUNT_MULT)}% más enemigos por oleada`,
		bonus = 0.1,
	},
	steel = {
		title = "Acero",
		effect = `+{Config.PROTOCOL_STEEL_EXTRA_ELITES} élite por oleada, desde la planta 1`,
		bonus = 0.1,
	},
	haste = {
		title = "Prisa",
		effect = `Los enemigos se mueven un {percentOver(Config.PROTOCOL_HASTE_MOVE_MULT)}% más rápido`,
		bonus = 0.1,
	},
	blood = {
		title = "Sangre Cara",
		effect = `Los enemigos hacen un {percentOver(Config.PROTOCOL_BLOOD_DAMAGE_MULT)}% más de daño`,
		bonus = 0.1,
	},
	drought = {
		title = "Sequía",
		effect = `Los drops de curación curan un {percentUnder(Config.PROTOCOL_DROUGHT_HEAL_MULT)}% menos`,
		bonus = 0.05,
	},
	frailBond = {
		title = "Lazo Frágil",
		effect = `Revivir a un compañero cuesta {Config.PROTOCOL_FRAIL_BOND_REVIVE_SECONDS} segundos más`,
		bonus = 0.05,
	},
} :: { [string]: ProtocolDef }

-- The weekly trial: one pair of protocols, the same for everyone, that needs no unlock.
Config.WEEKLY_TRIAL_MIN_DIFFICULTY = "normal"
-- Paid once a week for clearing this floor in it. No extra multiplies it.
Config.WEEKLY_TRIAL_FLOOR = 3
Config.WEEKLY_TRIAL_PAYOUT = 300

return Config
