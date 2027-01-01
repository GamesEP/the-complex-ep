--!strict
--[[
	The emblems of what enemies leave on the player, as boxes and circles placed in fractions of the emblem
	(`Kit.Emblem`). The buffs of a drop have the emblem of the action they help, and an ability's has the ability's.
	`make ui-tokens` copies `PARTS` to ui-mockups/shared/kit-data.js, for ui-mockups/design/combat-hud.html.
]]

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local PARTS: { [string]: { Kit.Part } } = {
	-- A snowflake.
	frost = {
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.12, h = 0.94 },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.12, h = 0.94, rotation = 60 },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.12, h = 0.94, rotation = -60 },
	},
	-- A ball on its chain.
	shackle = {
		{ shape = "ring", x = 0.24, y = 0.24, w = 0.28, h = 0.28 },
		{ shape = "rect", x = 0.45, y = 0.45, w = 0.3, h = 0.1, rotation = 45 },
		{ shape = "round", x = 0.68, y = 0.68, w = 0.5, h = 0.5 },
	},
	-- A shield split down the middle.
	armorShred = {
		{ shape = "diamond", x = 0.5, y = 0.6, w = 0.46, h = 0.46 },
		{ shape = "rect", x = 0.5, y = 0.37, w = 0.66, h = 0.46 },
		{ shape = "rect", x = 0.44, y = 0.34, w = 0.13, h = 0.6, rotation = 28, isInk = true },
		{ shape = "rect", x = 0.56, y = 0.7, w = 0.13, h = 0.5, rotation = -28, isInk = true },
	},
	-- A drop sliding over ice.
	iceSlip = {
		{ shape = "diamond", x = 0.62, y = 0.34, w = 0.36, h = 0.36 },
		{ shape = "rect", x = 0.2, y = 0.34, w = 0.24, h = 0.1 },
		{ shape = "rect", x = 0.5, y = 0.74, w = 0.94, h = 0.12 },
		{ shape = "rect", x = 0.5, y = 0.93, w = 0.56, h = 0.1 },
	},
	-- An eye crossed out.
	smokeBlind = {
		{ shape = "round", x = 0.5, y = 0.5, w = 0.96, h = 0.56 },
		{ shape = "round", x = 0.5, y = 0.5, w = 0.34, h = 0.34, isInk = true },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.22, h = 1.04, rotation = 45, isInk = true },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.1, h = 1.04, rotation = 45 },
	},
}

return { PARTS = PARTS }
