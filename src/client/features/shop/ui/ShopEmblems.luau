--!strict
--[[
	The emblem of each kind of thing the merchant sells, as boxes and circles placed in fractions of the
	emblem (`Kit.Emblem`). `make ui-tokens` copies `PARTS` to ui-mockups/shared/kit-data.js, which is what
	ui-mockups/design/hub-shop.html draws.
]]

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local ShopEmblems = {}

local PARTS: { [string]: { Kit.Part } } = {
	-- A stoppered flask.
	consumibles = {
		{ shape = "rect", x = 0.5, y = 0.12, w = 0.36, h = 0.1 },
		{ shape = "rect", x = 0.5, y = 0.28, w = 0.2, h = 0.24 },
		{ shape = "round", x = 0.5, y = 0.66, w = 0.6, h = 0.6 },
	},
	-- A medallion with its stone.
	reliquias = {
		{ shape = "ring", x = 0.5, y = 0.5, w = 0.74, h = 0.74 },
		{ shape = "diamond", x = 0.5, y = 0.5, w = 0.3, h = 0.3 },
	},
	-- A flame over an altar.
	bendiciones = {
		{ shape = "diamond", x = 0.5, y = 0.14, w = 0.14, h = 0.14 },
		{ shape = "diamond", x = 0.5, y = 0.44, w = 0.38, h = 0.38 },
		{ shape = "rect", x = 0.5, y = 0.78, w = 0.14, h = 0.16 },
		{ shape = "rect", x = 0.5, y = 0.9, w = 0.7, h = 0.1 },
	},
}

ShopEmblems.PARTS = PARTS

function ShopEmblems.parts(category: string): { Kit.Part }
	return PARTS[category] or PARTS.reliquias
end

return ShopEmblems
