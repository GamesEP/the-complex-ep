-- Which universe is which, and what each one is allowed to do.
--
-- Roblox has no staging slot, so an environment here *is* a universe: DataStores, badges,
-- passes, products and analytics are all scoped to one, and nothing else on the platform
-- isolates them. See docs/environments.md.
local Config = {}

-- The three the template ships with. A game that wants a fourth (a soak universe, a per-team
-- sandbox) adds its name here and a row in ENV_IDS; nothing else knows the list is fixed.
Config.ENV_PRODUCTION = "production"
Config.ENV_DEVELOPMENT = "development"
Config.ENV_STUDIO = "studio"

--[[
	`game.GameId` -> environment name. The universe id, **not** the place id: a universe can hold
	several places and they all share its data, so the place is the wrong thing to key on.

	Find it on the experience's Creator Hub page, or print `game.GameId` from a published server.
]]
Config.ENV_UNIVERSES = {
	-- [1234567890] = Config.ENV_PRODUCTION,
	[10779446885] = Config.ENV_DEVELOPMENT,
} :: { [number]: string }

--[[
	What a published universe that is not in the table above is treated as.

	**Production, deliberately, and `Environment.selfTest` fails if this is changed to anything
	else.** The fallback is what a fresh clone runs under, and the two directions are not
	symmetric: guessing "development" hands everyone admin and dev-only cheats in a universe
	nobody registered — including the real production universe before somebody fills the table
	in. Guessing "production" costs a wrong monetization id, which fails loudly and harms nobody.

	An unrecognised universe is still a configuration error, so `Environment` reports one fault
	the first time it resolves. It shows up in `make logs` rather than in nothing at all.
]]
Config.ENV_DEFAULT = Config.ENV_PRODUCTION

--[[
	The ids that differ per universe, because Roblox scopes them per universe: game passes,
	developer products, badges. A place published to two universes is the same source with two
	sets of these, which is why they cannot be a plain number next to the code that spends them.

	Read through `Environment.id("KEY")`, which answers 0 for anything absent — the same "not
	uploaded yet" convention `Assets.id` uses, so a fresh clone is inert rather than broken.

	Studio has no row: purchases in Studio are simulated and free, so it borrows development's.
]]
Config.ENV_IDS = {
	[Config.ENV_PRODUCTION] = {
		-- The two places of the experience (docs/places.md). The Lobby is the start place; a Run
		-- is only ever reached by teleport. 0 means "not published yet": nothing teleports.
		LOBBY_PLACE_ID = 0,
		RUN_PLACE_ID = 0,
		-- What is sold for Robux (Config.PRODUCTS). 0 means "not created yet": it is not offered.
		PRODUCT_GROUP_REVIVE = 0,
		PRODUCT_BLESSING_EDGE = 0,
		PRODUCT_BLESSING_BULWARK = 0,
		PRODUCT_BLESSING_WIND = 0,
		PRODUCT_BLESSING_FORTUNE = 0,
		PRODUCT_ASH_BOOST = 0,
		-- The badges of four Hazañas (Config.FEATS). 0 means "not created yet": nothing is awarded.
		BADGE_FORTRESS_PURGED = 0,
		BADGE_DEAD_ZONE = 0,
		BADGE_FULL_COMPANY = 0,
		BADGE_UNBROKEN_OATH = 0,
		-- GAMEPASS_VIP = 0,
	},
	[Config.ENV_DEVELOPMENT] = {
		LOBBY_PLACE_ID = 87370482122621,
		RUN_PLACE_ID = 110709537241356,
		PRODUCT_GROUP_REVIVE = 3752190340,
		PRODUCT_BLESSING_EDGE = 3752191120,
		PRODUCT_BLESSING_BULWARK = 3752191254,
		PRODUCT_BLESSING_WIND = 3752191409,
		PRODUCT_BLESSING_FORTUNE = 3752191603,
		PRODUCT_ASH_BOOST = 3752191804,
		BADGE_FORTRESS_PURGED = 241295300823779,
		BADGE_DEAD_ZONE = 2405521938834848,
		BADGE_FULL_COMPANY = 3415350675006366,
		BADGE_UNBROKEN_OATH = 308219467360794,
		-- GAMEPASS_VIP = 0,
	},
} :: { [string]: { [string]: number } }

-- Which environment Studio borrows its ids from. Studio is not a universe — it runs against
-- whatever place file is open — so it has no id table of its own.
Config.ENV_STUDIO_BORROWS = Config.ENV_DEVELOPMENT

return Config
