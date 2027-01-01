--!strict
--[[
	The emblem of each weapon of the armory, as boxes and circles placed in fractions of the emblem
	(`Kit.Emblem`): upright blades, told apart by their silhouette at a row's size. `make ui-tokens` copies
	`PARTS` to ui-mockups/shared/kit-data.js, which is what ui-mockups/design/weapon-shop.html draws.
]]

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local WeaponEmblems = {}

local PARTS: { [string]: { Kit.Part } } = {
	-- A plain longsword.
	espada_hierro = {
		{ shape = "diamond", x = 0.5, y = 0.1, w = 0.12, h = 0.12 },
		{ shape = "rect", x = 0.5, y = 0.38, w = 0.17, h = 0.56 },
		{ shape = "rect", x = 0.5, y = 0.8, w = 0.1, h = 0.2 },
		{ shape = "rect", x = 0.5, y = 0.69, w = 0.54, h = 0.1 },
		{ shape = "round", x = 0.5, y = 0.92, w = 0.16, h = 0.16 },
	},
	-- A needle of a blade over a cup guard.
	estoque_bronce = {
		{ shape = "rect", x = 0.5, y = 0.34, w = 0.08, h = 0.66 },
		{ shape = "rect", x = 0.5, y = 0.84, w = 0.09, h = 0.24 },
		{ shape = "round", x = 0.5, y = 0.69, w = 0.36, h = 0.18 },
		{ shape = "rect", x = 0.5, y = 0.76, w = 0.5, h = 0.07 },
		{ shape = "round", x = 0.5, y = 0.94, w = 0.12, h = 0.12 },
	},
	-- As broad as it is heavy.
	mandoble_sepulcro = {
		{ shape = "diamond", x = 0.5, y = 0.15, w = 0.2, h = 0.2 },
		{ shape = "rect", x = 0.5, y = 0.42, w = 0.29, h = 0.54 },
		{ shape = "rect", x = 0.5, y = 0.85, w = 0.12, h = 0.24 },
		{ shape = "rect", x = 0.5, y = 0.71, w = 0.84, h = 0.12 },
	},
	-- Two runes along the blade, and a guard of two points.
	hoja_albor = {
		{ shape = "diamond", x = 0.5, y = 0.13, w = 0.15, h = 0.15 },
		{ shape = "rect", x = 0.5, y = 0.4, w = 0.21, h = 0.54 },
		{ shape = "diamond", x = 0.5, y = 0.27, w = 0.06, h = 0.06, isInk = true },
		{ shape = "diamond", x = 0.5, y = 0.46, w = 0.06, h = 0.06, isInk = true },
		{ shape = "rect", x = 0.5, y = 0.84, w = 0.1, h = 0.24 },
		{ shape = "rect", x = 0.5, y = 0.7, w = 0.5, h = 0.09 },
		{ shape = "diamond", x = 0.24, y = 0.7, w = 0.16, h = 0.16 },
		{ shape = "diamond", x = 0.76, y = 0.7, w = 0.16, h = 0.16 },
	},
}

WeaponEmblems.PARTS = PARTS

function WeaponEmblems.parts(id: string): { Kit.Part }
	return PARTS[id] or PARTS.espada_hierro
end

return WeaponEmblems
