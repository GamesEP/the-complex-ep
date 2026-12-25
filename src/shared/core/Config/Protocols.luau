--!strict
-- Containment Protocols and the weekly trial (plans/gdd/systems.md "Protocolos de Contención",
-- plans/gdd/progression.md "Reto semanal", roadmap RP-33). The pure rules that read these are
-- shared/features/run/Protocols.luau.
local Config = {}

-- `shown` is the `{v}` of its text (`protocol.<id>.effect`), from the number applied.
export type ProtocolDef = { shown: number, bonus: number }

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
		shown = percentOver(Config.PROTOCOL_HORDE_COUNT_MULT),
		bonus = 0.1,
	},
	steel = {
		shown = Config.PROTOCOL_STEEL_EXTRA_ELITES,
		bonus = 0.1,
	},
	haste = {
		shown = percentOver(Config.PROTOCOL_HASTE_MOVE_MULT),
		bonus = 0.1,
	},
	blood = {
		shown = percentOver(Config.PROTOCOL_BLOOD_DAMAGE_MULT),
		bonus = 0.1,
	},
	drought = {
		shown = percentUnder(Config.PROTOCOL_DROUGHT_HEAL_MULT),
		bonus = 0.05,
	},
	frailBond = {
		shown = Config.PROTOCOL_FRAIL_BOND_REVIVE_SECONDS,
		bonus = 0.05,
	},
} :: { [string]: ProtocolDef }

-- The weekly trial: one pair of protocols, the same for everyone, that needs no unlock.
Config.WEEKLY_TRIAL_MIN_DIFFICULTY = "normal"
-- Paid once a week for clearing this floor in it. No extra multiplies it.
Config.WEEKLY_TRIAL_FLOOR = 3
Config.WEEKLY_TRIAL_PAYOUT = 300

return Config
