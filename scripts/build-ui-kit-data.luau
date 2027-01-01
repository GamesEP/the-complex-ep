--!strict
--[[
	Writes what the HTML designs draw out of the game's own modules: every emblem, and the input each
	action shows (docs/ui-design-system.md, "Emblems in a design").

	  lune run scripts/build-ui-kit-data.luau           # part of `make ui-tokens`
	  lune run scripts/build-ui-kit-data.luau --check   # part of `make ui-tokens-check`

	The Luau is the authority. The sculpted emblems (`theme/CardEmblems`) are code, so their builders
	are run against a React that only records what it is asked for, and a colour that remembers the
	blend it came from: the designs then recolour an emblem the way the game does. The flat ones are
	`PARTS` tables. The uploaded textures behind some emblems are left out: a design has no images.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local Sandbox = require("./lib/sandbox")

local OUT = "ui-mockups/shared/kit-data.js"
local CARD_DIR = "src/client/ui/theme/CardEmblems"
local KIT_PARTS = "src/client/ui/kit/EmblemParts.luau"
local FEATURES = "src/client/features"
local SHARED = "src/shared"
-- The canvas the sculpted emblems are written on.
local CANVAS = 56
-- Where kit/Emblem.luau draws them from, and the layers it says they take.
local KIT_EMBLEM = "src/client/ui/kit/Emblem.luau"
local SCULPTED_BASE = 1
local LAYERS =
	assert(tonumber(fs.readFile(KIT_EMBLEM):match("Emblem%.LAYERS = (%d+)")), "Emblem.LAYERS has moved") :: number

--=============================================================================
-- Recording what a builder draws
--=============================================================================

type Tint = { css: string, Lerp: (Tint, Tint, number) -> Tint }

local function trim(value: number, places: number): string
	local text = string.format(`%.{places}f`, value)
	if text:find(".", 1, true) then
		text = text:gsub("0+$", ""):gsub("%.$", "")
	end
	return if text == "-0" then "0" else text
end

local function tint(css: string): Tint
	return {
		css = css,
		Lerp = function(self: Tint, other: Tint, alpha: number): Tint
			return tint(`color-mix(in srgb, {self.css} {trim((1 - alpha) * 100, 1)}%, {other.css})`)
		end,
	}
end

local function faded(css: string, transparency: number): string
	return if transparency <= 0
		then css
		else `color-mix(in srgb, {css} {trim((1 - transparency) * 100, 1)}%, transparent)`
end

local theme = setmetatable({}, {
	__index = function(_, name: string): Tint
		return tint(`var(--{(name:lower():gsub("_", "-"))})`)
	end,
})

type Element = { class: string, props: { [string]: any }, children: { [string]: Element } }

local react = {
	createElement = function(class: string, props: { [string]: any }?, children: { [string]: Element }?): Element
		return { class = class, props = props or {}, children = children or {} }
	end,
}

-- Stands for any module or service a file names at load and a builder never uses.
local function anything(): any
	local proxy: any
	proxy = setmetatable({}, {
		__index = function(_, _key)
			return proxy
		end,
		__call = function()
			return proxy
		end,
	})
	return proxy
end

local storage = {
	WaitForChild = function(_, name: string): any
		return if name == "Packages" then { react = "react" } else anything()
	end,
	-- No texture is uploaded as far as this is concerned.
	GetAttribute = function()
		return nil
	end,
}

local function loadCardEmblems(): any
	local loaded: { [string]: any } = {}
	local function load(name: string): any
		if loaded[name] then
			return loaded[name]
		end
		local siblings = setmetatable({ Parent = { Palette = "Palette" } }, {
			__index = function(_, key: string): string
				return key
			end,
		})
		local isInit = name == "init"
		loaded[name] = Sandbox.run(`{CARD_DIR}/{name}.luau`, {
			game = {
				GetService = function()
					return storage
				end,
			},
			ColorSequence = { new = function() end },
			ColorSequenceKeypoint = { new = function() end },
			script = if isInit
				then setmetatable({ Parent = { Palette = "Palette" } }, {
					__index = function(_, key: string): string
						return key
					end,
				})
				else { Parent = siblings },
			require = function(target: any): any
				if target == "react" then
					return react
				elseif target == "Palette" then
					return theme
				elseif type(target) == "string" then
					return load(target)
				end
				return anything()
			end,
		})
		return loaded[name]
	end
	return load("init")
end

-- One box as CSS: its centre, size and turn in the order kit.js reads them.
local function cssPart(element: Element): string
	local props = element.props
	local position, size = props.Position, props.Size
	local corner, edge = element.children.Round, element.children.Edge
	local width, height = size.X.Offset, size.Y.Offset
	local radius = 0
	if corner then
		local given = corner.props.CornerRadius
		radius = given.Scale * math.min(width, height) + given.Offset
	end
	local transparency = props.BackgroundTransparency or 0
	local fill = if transparency >= 1 then "" else faded(props.BackgroundColor3.css, transparency)
	local stroke, strokeWidth = "", 0
	if edge then
		stroke = faded(edge.props.Color.css, edge.props.Transparency or 0)
		strokeWidth = edge.props.Thickness
	end
	local function share(value: number): string
		return trim(value / CANVAS, 4)
	end
	return `[{share(position.X.Offset)},{share(position.Y.Offset)},{share(width)},{share(height)},`
		.. `{trim(props.Rotation or 0, 2)},{share(radius)},"{fill}",{share(strokeWidth)},"{stroke}"]`
end

local function sculpted(cards: any, kind: string): string
	local map = cards.glyph(kind, tint("var(--tone, var(--text))"), SCULPTED_BASE)
	local keys: { string } = {}
	for key in map do
		table.insert(keys, key)
	end
	-- As the game stacks them: by ZIndex. A tie is never between two parts that overlap.
	table.sort(keys, function(a, b)
		local left, right = map[a].props.ZIndex, map[b].props.ZIndex
		return if left == right then a < b else left < right
	end)
	local parts = {}
	for _, key in keys do
		assert(map[key].class == "Frame", `{kind}.{key} is a {map[key].class}: only boxes can be copied`)
		assert(
			map[key].props.ZIndex < LAYERS,
			`{kind}.{key} draws {map[key].props.ZIndex} layers up: raise LAYERS in {KIT_EMBLEM}`
		)
		table.insert(parts, cssPart(map[key]))
	end
	return `[{table.concat(parts, ",")}]`
end

--=============================================================================
-- Flat emblems and prompts
--=============================================================================

local function flat(parts: { any }): string
	local out = {}
	for _, part in parts do
		local tail = if part.isInk then `,{part.rotation or 0},1` elseif part.rotation then `,{part.rotation}` else ""
		table.insert(out, `["{part.shape}",{part.x},{part.y},{part.w},{part.h}{tail}]`)
	end
	return `[{table.concat(out, ",")}]`
end

local function featureSets(dir: string, into: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			featureSets(path, into)
		elseif name:match("Emblems%.luau$") then
			table.insert(into, path)
		end
	end
end

local function loadPrompts(): any
	local schemes = Sandbox.run(`{SHARED}/features/controls/ControlSchemes.luau`, {
		game = { GetService = anything },
		script = anything(),
		require = anything,
	})
	return Sandbox.run(`{SHARED}/features/controls/Prompts.luau`, {
		script = { Parent = { ControlSchemes = "ControlSchemes", Parent = { Parent = { core = { Text = "Text" } } } } },
		require = function(target: any): any
			return if target == "ControlSchemes" then schemes else anything()
		end,
	})
end

local function sortedKeys(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function build(): string
	local lines = {
		"/* Generated from the game's own modules by `make ui-tokens`. Do not edit. */",
		"window.KitData = {",
	}
	local function section(name: string, entries: { string })
		table.insert(lines, `  {name}: \{`)
		for _, entry in entries do
			table.insert(lines, `    {entry},`)
		end
		table.insert(lines, "  },")
	end

	local flats: { [string]: { any } } = {}
	local function addFlats(path: string, parts: { [string]: { any } })
		for id, list in parts do
			assert(flats[id] == nil, `{path}: an emblem called {id} already exists`)
			flats[id] = list
		end
	end
	addFlats(KIT_PARTS, Sandbox.run(KIT_PARTS).PARTS)
	local sets: { string } = {}
	featureSets(FEATURES, sets)
	table.sort(sets)
	for _, path in sets do
		local script = anything()
		local module = Sandbox.run(path, { game = anything(), script = script, require = anything })
		local parts = if type(module) == "table" then module.PARTS else nil
		assert(type(parts) == "table" and next(parts) ~= nil, `{path}: an *Emblems.luau returns its boxes as PARTS`)
		addFlats(path, parts)
	end
	local flatLines = {}
	for _, id in sortedKeys(flats) do
		table.insert(flatLines, `"{id}": {flat(flats[id])}`)
	end
	section("flat", flatLines)

	local cards = loadCardEmblems()
	local ids: { [string]: string } = {}
	for _, source in { cards.ABILITY_KINDS, cards.CARD_KINDS } do
		for id, kind in source do
			ids[id] = kind
		end
	end
	local infusions = Sandbox.run(`{Sandbox.CONFIG_DIR}/Infusions.luau`)
	for _, list in { infusions.INFUSIONS, infusions.INFUSION_DUOS } do
		for _, def in list do
			ids[def.id] = assert(cards.kindOf(def.id), `{def.id} has no emblem`)
		end
	end
	local kinds: { [string]: boolean } = {}
	for _, name in { "AbilityEmblems", "UpgradeEmblems" } do
		for kind in fs.readFile(`{CARD_DIR}/{name}.luau`):gmatch("\nfunction %a+%.(%a+)%(") do
			assert(not flats[kind], `{kind} is both a flat and a sculpted emblem`)
			kinds[kind] = true
		end
	end
	local sculptedLines = {}
	for _, kind in sortedKeys(kinds) do
		table.insert(sculptedLines, `"{kind}": {sculpted(cards, kind)}`)
	end
	section("sculpted", sculptedLines)

	local idLines = {}
	for _, id in sortedKeys(ids) do
		-- A kind of the same name is the emblem itself.
		if ids[id] ~= id then
			table.insert(idLines, `"{id}": "{ids[id]}"`)
		end
	end
	section("ids", idLines)

	local prompts = loadPrompts()
	local actions: { [string]: boolean } = {}
	local source = fs.readFile(`{SHARED}/features/controls/Prompts.luau`)
	local union = assert(source:match("export type Action =(.-)\n\n"), "Prompts.Action has moved")
	for action in union:gmatch('"([%w]+)"') do
		actions[action] = true
	end
	local promptLines = {}
	for _, action in sortedKeys(actions) do
		local key = prompts.prompt(action, "keyboard", "movement").text
		local button = prompts.prompt(action, "gamepad", "movement").button
		table.insert(promptLines, `"{action}": ["{key}","{prompts.buttonLabel(button)}"]`)
	end
	section("prompts", promptLines)
	table.insert(lines, "};")
	return table.concat(lines, "\n") .. "\n"
end

local content = build()
if process.args[1] == "--check" then
	if not fs.isFile(OUT) or fs.readFile(OUT) ~= content then
		stdio.ewrite(`error: {OUT} is out of step with the game's emblems and prompts: run \`make ui-tokens\`.\n`)
		process.exit(1)
	end
	print(`OK — {OUT} matches the game's emblems and prompts.`)
else
	fs.writeFile(OUT, content)
	print(`wrote {OUT}`)
end
