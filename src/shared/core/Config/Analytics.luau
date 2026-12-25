--!strict
-- The names the Creator Hub dashboards show (docs/analytics.md). Renaming one there starts a new series
-- and leaves the old one on the chart. They are for us, not for players, so they are never translated.
local Config = {}

-- Which Roblox limits these spend is checked by `PlayEvents.selfTest`.
Config.ANALYTICS_LOBBY_FUNNEL = "Lobby"
Config.ANALYTICS_LOBBY_STEPS = { "Lobby joined", "Run launched" }

-- After the first room, one step per floor. Clearing the last floor is the victory.
Config.ANALYTICS_RUN_FUNNEL = "Run"
Config.ANALYTICS_RUN_STEPS = {
	"Run started",
	"Room 1 cleared",
	"Floor 1 cleared",
	"Floor 2 cleared",
	"Floor 3 cleared",
	"Floor 4 cleared",
	"Victory",
}

Config.ANALYTICS_EVENTS = {
	runStarted = "RunStarted",
	runRepeated = "RunRepeated",
	runLost = "RunLost",
	productBought = "ProductBought",
	cardOffered = "CardOffered",
}

-- Not `CURRENCY_NAME`, which is copy: a translated one would split the wallet chart.
Config.ANALYTICS_CURRENCY = "Cenizas"

-- What each payment and each purchase of Cenizas is called in the economy charts.
Config.ANALYTICS_SOURCES = { run = "RunPayout", feat = "Feat", trial = "WeeklyTrial" }
Config.ANALYTICS_SINKS = { node = "TreeNode", ability = "Ability", perk = "Perk" }

return Config
