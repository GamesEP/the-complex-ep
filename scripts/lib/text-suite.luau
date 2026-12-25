--!strict
--[[
	What the string tables must hold for no player to read a wrong or a missing word
	(docs/localization.md): the same keys and arguments in both languages, one text per id in
	`Config`, no key that nothing reads, and no sentence written outside the tables.

	`scripts/run-tests.luau` runs it as the `text` suite.
]]

local fs = require("@lune/fs")

local TextSuite = {}

type Table = { [string]: any }
type Fragment = { text: string, at: number }

-- Fields that end up on screen, whatever the screen.
local TEXT_FIELDS = {}
for name in
	string.gmatch(
		"Text text title label detail effect summary badge status note heading reason word description subtitle "
			.. "subLabel caption message hint ActionText ObjectText PlaceholderText displayName shortName damageLabel",
		"%a+"
	)
do
	TEXT_FIELDS[name] = true
end

-- Written for whoever builds the game, in whatever language they write it.
local DEVELOPER_ONLY = {
	"src/client/features/debug/",
	"src/server/features/debug/",
	"src/shared/features/debug/",
	"src/client/features/environment/ui/BuildStamp.luau",
	"src/shared/core/Config/Tonemapping.luau", -- the DevPanel's presets
	"src/shared/core/Strings/",
}

-- Literals that read the same in both languages. Kept short: a word belongs in the tables.
local SYMBOLS = {
	s = true, -- seconds, after a number
	X = true, -- the close button
	x = true, -- a multiplier
}

local function luauFiles(dir: string, into: { string })
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			luauFiles(path, into)
		elseif string.match(entry, "%.luau$") then
			table.insert(into, path)
		end
	end
end

local function isDeveloperOnly(path: string): boolean
	for _, prefix in DEVELOPER_ONLY do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- The self tests write sentences on purpose. StyLua closes every top-level function with an `end`
-- in the first column. The lines stay, so a line number still points at the source.
local function withoutTests(source: string): string
	local out = {}
	local inTest = false
	for line in string.gmatch(source .. "\n", "([^\n]*)\n") do
		local name = string.match(line, "^local function ([%w_]+)")
			or string.match(line, "^function [%w_]+[.:]([%w_]+)")
		if name and (name == "selfTest" or string.match(name, "^test%u") or string.match(name, "Sample")) then
			inTest = true
		end
		table.insert(out, if inTest then "" else line)
		if inTest and string.match(line, "^end") then
			inTest = false
		end
	end
	return table.concat(out, "\n")
end

-- The literal pieces of the string opening at `at`, and where it closes. An interpolation is code,
-- which may hold strings of its own.
local readString: (source: string, at: number, into: { Fragment }) -> number

local function readCode(
	source: string,
	at: number,
	into: { Fragment },
	stop: (string, number, number) -> boolean
): number
	local depth = 0
	while at <= #source do
		local c = string.sub(source, at, at)
		if stop(c, depth, at) then
			return at
		elseif c == '"' or c == "'" or c == "`" then
			at = readString(source, at, into)
		else
			if string.find("({[", c, 1, true) then
				depth += 1
			elseif string.find(")}]", c, 1, true) then
				depth -= 1
			end
			at += 1
		end
	end
	return at
end

function readString(source: string, at: number, into: { Fragment }): number
	local quote = string.sub(source, at, at)
	local text = {}
	local i = at + 1
	while i <= #source do
		local c = string.sub(source, i, i)
		if c == "\\" then
			i += 2
		elseif c == quote then
			break
		elseif quote == "`" and c == "{" then
			table.insert(text, "\0")
			i = readCode(source, i + 1, into, function(inner, depth)
				return inner == "}" and depth == 0
			end) + 1
		else
			table.insert(text, c)
			i += 1
		end
	end
	table.insert(into, { text = table.concat(text), at = at })
	return i + 1
end

local CONTINUES = { ["then"] = true, ["else"] = true, ["elseif"] = true, ["and"] = true, ["or"] = true }

-- Every string in the expression that starts at `at`.
local function stringsOfExpression(source: string, at: number): { Fragment }
	local found: { Fragment } = {}
	readCode(source, at, found, function(c, depth, position)
		if depth == 0 and (c == "," or c == ";" or c == "}" or c == ")") then
			return true
		end
		if c ~= "\n" or depth ~= 0 or not string.find(string.sub(source, at, position), "%S") then
			return false
		end
		local word = string.match(source, "^%s*(%a+)", position)
		return not (word and CONTINUES[word]) and not string.match(source, "^%s*%.%.", position)
	end)
	return found
end

-- `state == "owned"`, `values["Room"]` and `gui:FindFirstChild("Title")` name something; they draw nothing.
local function isLookup(source: string, at: number): boolean
	local before = string.sub(source, math.max(at - 40, 1), at - 1)
	return string.match(before, "[=~]=%s*$") ~= nil
		or string.match(before, "%[$") ~= nil
		or string.match(before, ":%u%a+%($") ~= nil
end

local function hasWord(text: string): boolean
	-- Interpolations, `%02d` and rich text tags are not words.
	local bare = string.gsub(string.gsub(string.gsub(text, "%z", " "), "%%%d*%a", " "), "<[^>]*>", " ")
	for word in string.gmatch(bare, "%a+") do
		if not SYMBOLS[word] then
			return true
		end
	end
	return false
end

-- `waiting`, `no-place` and `VfxPillarCore` name something in code; `Rayo` and `LIBRE` are words.
local function isIdentifier(text: string): boolean
	return string.match(text, "^%l[%w_%-]*$") ~= nil or string.match(text, "^%u[%w_]*%l[%w_]*%u[%w_]*$") ~= nil
end

local function formsOf(entry: any): { string }
	return if type(entry) == "table" then { entry.one, entry.other } else { entry }
end

local function argsOf(template: string): string
	local seen, names = {}, {}
	for name in string.gmatch(template, "{(%w+)}") do
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end
	table.sort(names)
	return table.concat(names, ",")
end

local function checkLanguages(es: Table, en: Table, problems: { string })
	for key, entry in es do
		local other = en[key]
		if other == nil then
			table.insert(problems, `{key} is not in English`)
			continue
		end
		local wanted = argsOf(formsOf(entry)[#formsOf(entry)])
		for language, value in { es = entry, en = other } :: { [string]: any } do
			for _, form in formsOf(value) do
				if form == "" then
					table.insert(problems, `{key} is empty in {language}`)
				elseif argsOf(form) ~= wanted then
					table.insert(problems, `{key} takes \{{argsOf(form)}} in {language} and \{{wanted}} in Spanish`)
				end
			end
		end
	end
	for key in en do
		if es[key] == nil then
			table.insert(problems, `{key} is not in Spanish`)
		end
	end
end

local function idsOf(defs: any): { string }
	local ids = {}
	for key, def in defs do
		table.insert(ids, if type(def) == "string" then def elseif type(key) == "string" then key else def.id)
	end
	return ids
end

-- The texts every id in Config must have. A def added without its text fails here.
local function families(Config: any): { [string]: { string } }
	local bosses, rooms, infusions, upgrades = {}, {}, {}, {}
	for kind, def in Config.ENEMY_KINDS do
		if def.isBoss then
			table.insert(bosses, kind)
		end
	end
	for _, floor in Config.FLOORS do
		for _, room in floor.pool do
			table.insert(rooms, room.id)
		end
		if floor.bossRoom then
			table.insert(rooms, floor.bossRoom.id)
		end
	end
	for _, list in { Config.INFUSIONS, Config.INFUSION_DUOS } do
		table.move(idsOf(list), 1, #list, #infusions + 1, infusions)
	end
	for _, list in { Config.STAT_UPGRADES, Config.PASSIVE_UPGRADES } do
		table.move(idsOf(list), 1, #list, #upgrades + 1, upgrades)
	end
	return {
		["ability.%s.name"] = idsOf(Config.ABILITIES),
		["ability.%s.effect"] = idsOf(Config.ABILITIES),
		["enemy.%s.name"] = idsOf(Config.ENEMY_KINDS),
		["enemy.%s.title"] = bosses,
		["room.%s.name"] = rooms,
		["difficulty.%s.short"] = Config.DIFFICULTY_ORDER,
		["difficulty.%s.description"] = Config.DIFFICULTY_ORDER,
		["rarity.%s"] = Config.UPGRADE_RARITY_ORDER,
		["upgrade.%s.title"] = upgrades,
		["upgrade.%s.effect"] = upgrades,
		["infusion.%s.title"] = infusions,
		["infusion.%s.effect"] = infusions,
		["infusion.family.%s"] = idsOf(Config.INFUSION_FAMILIES),
		["infusion.slot.%s"] = Config.INFUSION_SLOTS,
		["protocol.%s.title"] = Config.PROTOCOL_ORDER,
		["protocol.%s.effect"] = Config.PROTOCOL_ORDER,
		["product.%s.title"] = Config.PRODUCT_ORDER,
		["product.%s.effect"] = Config.PRODUCT_ORDER,
		["feat.%s.title"] = idsOf(Config.FEATS),
		["feat.%s.ask"] = idsOf(Config.FEATS),
		["branch.%s.name"] = idsOf(Config.TREE_BRANCHES),
		["node.%s.title"] = idsOf(Config.TREE_NODES),
		["node.%s.effect"] = idsOf(Config.TREE_NODES),
		["perk.%s.title"] = idsOf(Config.RUN_PERKS),
		["perk.%s.effect"] = idsOf(Config.RUN_PERKS),
		["shop.category.%s"] = idsOf(Config.SHOP_CATEGORIES),
		["shop.%s.name"] = idsOf(Config.SHOP_ITEMS),
		["shop.%s.badge"] = idsOf(Config.SHOP_ITEMS),
		["shop.%s.description"] = idsOf(Config.SHOP_ITEMS),
		["weapon.category.%s"] = idsOf(Config.WEAPON_SHOP_CATEGORIES),
		["weapon.%s.name"] = idsOf(Config.WEAPON_SHOP_ITEMS),
		["weapon.%s.badge"] = idsOf(Config.WEAPON_SHOP_ITEMS),
		["weapon.%s.damage"] = idsOf(Config.WEAPON_SHOP_ITEMS),
		["weapon.%s.description"] = idsOf(Config.WEAPON_SHOP_ITEMS),
	}
end

local function checkFamilies(Config: any, es: Table, problems: { string })
	for shape, ids in families(Config) do
		local expected: { [string]: boolean } = {}
		for _, id in ids do
			local key = string.format(shape, id)
			expected[key] = true
			if es[key] == nil then
				table.insert(problems, `{key} is missing: Config has the id`)
			end
		end
		local pattern = `^{string.gsub(string.gsub(shape, "%.", "%%."), "%%s", "[%%w_]+")}$`
		for key in es do
			if string.match(key, pattern) and not expected[key] then
				table.insert(problems, `{key} is a text for an id Config does not have`)
			end
		end
	end
end

-- Which keys something in `src` names, whole or through a template such as `feat.{id}.title`.
local function checkUse(sources: { [string]: string }, es: Table, problems: { string })
	local roots: { [string]: boolean } = {}
	for key in es do
		roots[string.match(key, "^%w+") :: string] = true
	end
	local literals: { [string]: boolean } = {}
	local templates: { [string]: boolean } = {}
	for path, source in sources do
		for text in string.gmatch(source, '"([%w_]+%.[%w_.]+)"') do
			literals[text] = true
		end
		for text in string.gmatch(source, "`([%w_{][%w_.{}]*%.[%w_.{}]*)`") do
			templates[text] = true
		end
		for text in string.gmatch(source, 'Text%.%a+%(%s*"([^"]+)"') do
			if es[text] == nil and not string.match(path, "core/Text%.luau$") then
				table.insert(problems, `{path} asks for {text}, which is in no table`)
			end
		end
	end

	local used: { [string]: boolean } = {}
	for key in es do
		used[key] = literals[key]
	end
	local tails: { string } = {}
	for template in templates do
		local tail = string.match(template, "^{[%w_.]+}(%.[%w_.]+)$")
		local isWhole = string.match(template, "^(%w+)%.") ~= nil
		if tail then
			table.insert(tails, tail)
			continue
		elseif isWhole and not roots[string.match(template, "^%w+") :: string] then
			continue
		end
		local shape = string.gsub(string.gsub(template, "%.%f[^%w_}]", "."), "{[^}]*}", "\0")
		local pattern = `^{string.gsub(string.gsub(shape, "%.", "%%."), "%z", "[%%w_]+")}$`
		-- `{kind}.{id}.title` would vouch for every three-part title, so it only speaks for the tree.
		local speaksFor = if isWhole then "" else "^[np][oe][dr][ek]%."
		local matched = false
		for key in es do
			if string.match(key, pattern) and string.match(key, speaksFor) then
				used[key] = true
				matched = true
			end
		end
		if isWhole and string.find(template, "{", 1, true) and not matched then
			table.insert(problems, `\`{template}\` names no key`)
		end
	end
	-- `{cause}.me` is used when what it extends is.
	for _, tail in tails do
		for key in es do
			if string.sub(key, -#tail) == tail and used[string.sub(key, 1, -#tail - 1)] then
				used[key] = true
			end
		end
	end
	for key in es do
		if not used[key] then
			table.insert(problems, `{key} is read by nothing`)
		end
	end
end

local function lineAt(source: string, position: number): number
	local _, newlines = string.gsub(string.sub(source, 1, position), "\n", "")
	return newlines + 1
end

-- Sentences outside the tables: a literal in a field that is drawn, and anywhere at all one that is
-- plainly written for a player (an accent, or words in capitals).
local function checkLiterals(sources: { [string]: string }, es: Table, problems: { string })
	for path, source in sources do
		if isDeveloperOnly(path) or path == "src/first/Curtain.luau" then
			continue
		end
		local reported: { [number]: boolean } = {}
		local function report(fragment: Fragment)
			local text = string.gsub(fragment.text, "%z", "{}")
			if not reported[fragment.at] and es[text] == nil and not isLookup(source, fragment.at) then
				reported[fragment.at] = true
				table.insert(problems, `{path}:{lineAt(source, fragment.at)} writes "{text}" outside the tables`)
			end
		end
		for field, at in string.gmatch(source, "%f[%w_]([%a]+)%s*=%f[^=]()") do
			-- `name` is copy in Config and an Instance's name everywhere else.
			local isText = TEXT_FIELDS[field] or (field == "name" and string.match(path, "/Config/"))
			if isText and string.sub(source, at, at) ~= "=" then
				for _, fragment in stringsOfExpression(source, at) do
					local text = fragment.text
					if hasWord(text) and not isIdentifier(text) and not string.match(text, "^[%z%w_]+%.[%z%w_.]+$") then
						report(fragment)
					end
				end
			end
		end
		local all: { Fragment } = {}
		readCode(source, 1, all, function()
			return false
		end)
		for _, fragment in all do
			local text = fragment.text
			-- Not \151 and \183, which are × and ÷.
			if string.match(text, "\195[\128-\150\152-\182\184-\191]") or string.match(text, "%u%u+ %u%u+") then
				report(fragment)
			end
		end
	end
end

-- The server knows no player's language, so it may name a text and never write one.
local function checkServer(sources: { [string]: string }, problems: { string })
	for path, source in sources do
		if string.match(path, "^src/server/") and string.match(source, "%f[%w]Text%.[trnu]%a*%(") then
			table.insert(problems, `{path} writes a sentence on the server: send Text.msg`)
		end
	end
end

-- `stripComments` and `log` are the runner's; `Config`, `es` and `en` are the real modules.
function TextSuite.run(
	stripComments: (string) -> string,
	log: (string) -> (),
	Config: any,
	es: Table,
	en: Table
): string
	local paths: { string } = {}
	luauFiles("src", paths)
	local sources: { [string]: string } = {}
	for _, path in paths do
		sources[path] = withoutTests(stripComments(fs.readFile(path)))
	end

	local problems: { string } = {}
	checkLanguages(es, en, problems)
	checkFamilies(Config, es, problems)
	checkUse(sources, es, problems)
	checkLiterals(sources, es, problems)
	checkServer(sources, problems)
	table.sort(problems)
	for _, problem in problems do
		log(problem)
	end
	assert(#problems == 0, `{#problems} problems in the texts`)

	local count = 0
	for _ in es do
		count += 1
	end
	return `{count} texts in Spanish and English, each one read by something in src/`
end

return TextSuite
