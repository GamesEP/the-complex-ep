--!strict
--[[
	The kit's own emblems, as boxes and circles placed by their centre in fractions of the emblem
	(docs/ui-design-system.md, "Icons"): the core actions, and the marks menus and markers share.
	Abilities, stats, passives and infusions are `theme/CardEmblems`, and both are found by id through
	`Kit.Emblem`.

	Data only. `make ui-tokens` copies it to ui-mockups/shared/kit-data.js, so the designs draw the
	same numbers. A feature's own set does the same from a `PARTS` table in `features/<f>/ui/*Emblems.luau`.
]]

export type Part = {
	shape: "rect" | "round" | "ring" | "diamond",
	x: number,
	y: number,
	w: number,
	h: number,
	-- Degrees. A diamond is already turned 45.
	rotation: number?,
	-- Cut out of the emblem: drawn in `INK` instead of its tone.
	isInk: boolean?,
}

local PARTS: { [string]: { Part } } = {
	-- Core actions.
	attack = {
		{ shape = "rect", x = 0.6, y = 0.4, w = 0.14, h = 0.62, rotation = 45 },
		{ shape = "rect", x = 0.26, y = 0.74, w = 0.11, h = 0.22, rotation = 45 },
		{ shape = "rect", x = 0.37, y = 0.63, w = 0.42, h = 0.11, rotation = 45 },
		{ shape = "round", x = 0.17, y = 0.83, w = 0.16, h = 0.16 },
	},
	dash = {
		{ shape = "rect", x = 0.34, y = 0.36, w = 0.42, h = 0.12, rotation = 45 },
		{ shape = "rect", x = 0.34, y = 0.64, w = 0.42, h = 0.12, rotation = -45 },
		{ shape = "rect", x = 0.68, y = 0.36, w = 0.42, h = 0.12, rotation = 45 },
		{ shape = "rect", x = 0.68, y = 0.64, w = 0.42, h = 0.12, rotation = -45 },
	},
	block = {
		{ shape = "diamond", x = 0.5, y = 0.6, w = 0.46, h = 0.46 },
		{ shape = "rect", x = 0.5, y = 0.37, w = 0.66, h = 0.46 },
		{ shape = "rect", x = 0.5, y = 0.48, w = 0.08, h = 0.56, isInk = true },
	},

	-- Marks.
	menu = {
		{ shape = "rect", x = 0.5, y = 0.26, w = 0.7, h = 0.11 },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.7, h = 0.11 },
		{ shape = "rect", x = 0.5, y = 0.74, w = 0.7, h = 0.11 },
	},
	close = {
		{ shape = "rect", x = 0.5, y = 0.5, w = 1, h = 0.13, rotation = 45 },
		{ shape = "rect", x = 0.5, y = 0.5, w = 1, h = 0.13, rotation = -45 },
	},
	back = {
		{ shape = "rect", x = 0.44, y = 0.31, w = 0.58, h = 0.13, rotation = -45 },
		{ shape = "rect", x = 0.44, y = 0.69, w = 0.58, h = 0.13, rotation = 45 },
	},
	check = {
		{ shape = "rect", x = 0.3, y = 0.6, w = 0.34, h = 0.13, rotation = 45 },
		{ shape = "rect", x = 0.6, y = 0.48, w = 0.62, h = 0.13, rotation = -50 },
	},
	plus = {
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.72, h = 0.18 },
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.18, h = 0.72 },
	},
	lock = {
		{ shape = "ring", x = 0.5, y = 0.34, w = 0.36, h = 0.4 },
		{ shape = "rect", x = 0.5, y = 0.66, w = 0.68, h = 0.48 },
		{ shape = "rect", x = 0.5, y = 0.66, w = 0.1, h = 0.2, isInk = true },
	},
	alert = {
		{ shape = "rect", x = 0.5, y = 0.38, w = 0.2, h = 0.54 },
		{ shape = "round", x = 0.5, y = 0.82, w = 0.22, h = 0.22 },
	},
	down = {
		{ shape = "rect", x = 0.34, y = 0.5, w = 0.5, h = 0.17, rotation = 45 },
		{ shape = "rect", x = 0.66, y = 0.5, w = 0.5, h = 0.17, rotation = -45 },
	},
	target = {
		{ shape = "ring", x = 0.5, y = 0.5, w = 0.76, h = 0.76 },
		{ shape = "round", x = 0.5, y = 0.5, w = 0.24, h = 0.24 },
	},
	skull = {
		{ shape = "rect", x = 0.5, y = 0.76, w = 0.42, h = 0.3 },
		{ shape = "round", x = 0.5, y = 0.42, w = 0.76, h = 0.66 },
		{ shape = "round", x = 0.35, y = 0.46, w = 0.17, h = 0.17, isInk = true },
		{ shape = "round", x = 0.65, y = 0.46, w = 0.17, h = 0.17, isInk = true },
	},
	crown = {
		{ shape = "diamond", x = 0.2, y = 0.5, w = 0.26, h = 0.26 },
		{ shape = "diamond", x = 0.8, y = 0.5, w = 0.26, h = 0.26 },
		{ shape = "diamond", x = 0.5, y = 0.42, w = 0.34, h = 0.34 },
		{ shape = "rect", x = 0.5, y = 0.72, w = 0.76, h = 0.24 },
	},
	heart = {
		{ shape = "diamond", x = 0.5, y = 0.55, w = 0.46, h = 0.46 },
		{ shape = "round", x = 0.33, y = 0.39, w = 0.42, h = 0.42 },
		{ shape = "round", x = 0.67, y = 0.39, w = 0.42, h = 0.42 },
	},
	person = {
		{ shape = "rect", x = 0.5, y = 0.76, w = 0.7, h = 0.34 },
		{ shape = "round", x = 0.5, y = 0.32, w = 0.42, h = 0.42 },
	},
	door = {
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.58, h = 0.86 },
		{ shape = "round", x = 0.66, y = 0.52, w = 0.12, h = 0.12, isInk = true },
	},
	-- Draw the cards again.
	reroll = {
		{ shape = "rect", x = 0.5, y = 0.5, w = 0.74, h = 0.74 },
		{ shape = "round", x = 0.3, y = 0.3, w = 0.16, h = 0.16, isInk = true },
		{ shape = "round", x = 0.5, y = 0.5, w = 0.16, h = 0.16, isInk = true },
		{ shape = "round", x = 0.7, y = 0.7, w = 0.16, h = 0.16, isInk = true },
	},
	-- The permanent currency: an ember over its ash.
	ash = {
		{ shape = "diamond", x = 0.5, y = 0.36, w = 0.4, h = 0.4 },
		{ shape = "rect", x = 0.5, y = 0.74, w = 0.5, h = 0.11 },
		{ shape = "rect", x = 0.5, y = 0.9, w = 0.78, h = 0.11 },
	},
}

return { PARTS = PARTS }
