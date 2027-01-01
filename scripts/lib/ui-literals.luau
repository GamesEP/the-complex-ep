--!strict
--[[
	Finds what a screen's Luau writes by hand that a token should carry, for `scripts/audit-ui-literals.luau`
	(docs/ui-design-system.md, "What the checks count"). Pure: sources in, findings out.

	It reads tokens rather than lines, so a value is found wherever it was put: on the next line, in a
	constant or a table of the same file, in what a local function returns, or in the argument a helper
	hands on to a `Thickness`. What it cannot follow is a value from another module that is not a token,
	and a field read through a loop variable.
]]

local Lexer = require("./luau-lexer")

local Literals = {}

export type Finding = { path: string, line: number, rule: string, text: string, waiver: string? }
export type Waiver = { path: string, line: number, reason: string, used: boolean }
export type Source = { path: string, text: string, isScreen: boolean }
export type Report = { findings: { Finding }, waivers: { Waiver } }

type Token = Lexer.Token
type Range = { from: number, to: number }
type Fn = { params: { string }, returns: { Range }, scope: number, finish: number }
type Decl = {
	at: number,
	values: { Range },
	fields: { [string]: { Range } },
	fn: Fn?,
	param: { fn: Fn, index: number }?,
}
type Scope = { parent: number, names: { [string]: { Decl } } }
type Parsed = {
	source: Source,
	lines: { string },
	tokens: { Token },
	close: { [number]: number },
	container: { [number]: string },
	scopeAt: { [number]: number },
	scopes: { Scope },
	fnAt: { [number]: Fn },
	exported: { [string]: Fn },
}
-- What one property takes. `allows` is asked about each number in its value.
type Rule = { name: string, allows: ((file: Parsed, at: number, value: number) -> boolean)?, takesText: boolean? }

--=============================================================================
-- Rules
--=============================================================================

local function text(file: Parsed, at: number): string
	local token = file.tokens[at]
	return if token then token.text else ""
end

local function never(): boolean
	return false
end

local function isNone(_: Parsed, _at: number, value: number): boolean
	return value == 0
end

-- Drawn or not drawn. What is between is how much of a surface is left.
local function isAllOrNothing(_: Parsed, _at: number, value: number): boolean
	return value == 0 or value == 1
end

-- Nothing, or a token doubled or halved: the arithmetic `make ui-lint` allows too.
local function isScaled(file: Parsed, at: number, value: number): boolean
	local before, after = text(file, at - 1), text(file, at + 1)
	local isFactor = before == "*" or before == "/" or after == "*" or after == "/"
	return value == 0 or (isFactor and (value == 1 or value == 2))
end

-- Under everything, or an offset from a layer.
local function isOffset(file: Parsed, at: number, value: number): boolean
	local before = text(file, at - 1)
	return value == 0 or before == "+" or before == "-"
end

-- A `zIndex` prop is an offset already (`ui/kit/Layer.luau`). From `Layer.MODAL` up it is a layer.
local function isSmallOffset(_: Parsed, _at: number, value: number): boolean
	return value < 100
end

local TEXT: Rule = { name = "text size" }
local RADIUS: Rule = { name = "radius" }
local STROKE: Rule = { name = "stroke" }
local ORDER: Rule = { name = "layer" }
local OPACITY: Rule = { name = "opacity", allows = isAllOrNothing }
local SPACING: Rule = { name = "spacing", allows = isScaled }
local MOTION: Rule = { name = "motion", allows = isNone }
local MIX: Rule = { name = "colour", allows = isAllOrNothing }

local PROPERTIES: { [string]: Rule } = {
	TextSize = TEXT,
	textSize = TEXT,
	MaxTextSize = TEXT,
	MinTextSize = TEXT,
	-- `Kit.Emblem`, `ui.InputGlyph`: a number where an icon token belongs. A `UDim2` is geometry.
	size = TEXT,
	LineHeight = { name = "text size", allows = isAllOrNothing },
	CornerRadius = RADIUS,
	cornerRadius = RADIUS,
	radius = RADIUS,
	Thickness = STROKE,
	thickness = STROKE,
	stroke = STROKE,
	BorderSizePixel = { name = "stroke", allows = isNone },
	DisplayOrder = ORDER,
	displayOrder = ORDER,
	ZIndex = { name = "layer", allows = isOffset },
	zIndex = { name = "layer", allows = isSmallOffset },
	BackgroundTransparency = OPACITY,
	TextTransparency = OPACITY,
	TextStrokeTransparency = OPACITY,
	ImageTransparency = OPACITY,
	ScrollBarImageTransparency = OPACITY,
	GroupTransparency = OPACITY,
	Transparency = OPACITY,
	transparency = OPACITY,
	opacity = OPACITY,
	gap = SPACING,
	padding = SPACING,
	Padding = SPACING,
	CellPadding = SPACING,
	PaddingTop = SPACING,
	PaddingBottom = SPACING,
	PaddingLeft = SPACING,
	PaddingRight = SPACING,
	Font = { name = "font", takesText = true },
	FontFace = { name = "font", takesText = true },
	font = { name = "font", takesText = true },
}

-- Outside a `ui/` folder these are a part's, in the world.
local OF_PARTS: { [string]: boolean } = { Transparency = true, transparency = true }

-- The engine's own functions that take one by position.
local ENGINE_SLOTS: { [string]: { [number]: Rule } } = {
	["TweenInfo.new"] = { MOTION },
	GetTextSize = { [2] = TEXT },
}

-- A place or a size in the room, or the shape of a gradient: geometry, whatever is in it.
local GEOMETRY: { [string]: boolean } = {
	UDim2 = true,
	Vector2 = true,
	Vector3 = true,
	CFrame = true,
	Rect = true,
	NumberSequence = true,
	NumberRange = true,
}

local COMPARISONS: { [string]: boolean } =
	{ ["<"] = true, [">"] = true, ["<="] = true, [">="] = true, ["=="] = true, ["~="] = true }

--=============================================================================
-- Structure: which bracket closes which, what is in scope, where a value ends
--=============================================================================

local NOT_OPERANDS: { [string]: boolean } = {}
for word in
	("and or not if then else elseif return in do while until repeat for local function end break"):gmatch("%a+")
do
	NOT_OPERANDS[word] = true
end
local JOINS: { [string]: boolean } =
	{ ["and"] = true, ["or"] = true, ["then"] = true, ["else"] = true, ["elseif"] = true }
local OPENERS: { [string]: boolean } = { ["("] = true, ["["] = true, ["{"] = true }
local CLOSERS: { [string]: boolean } = { [")"] = true, ["]"] = true, ["}"] = true }

local function endsOperand(token: Token?): boolean
	if not token then
		return false
	end
	if token.kind == "ident" then
		return token.text == "end" or not NOT_OPERANDS[token.text]
	end
	return token.kind ~= "op" or CLOSERS[token.text] == true
end

-- The last token of the value that starts at `from`.
local function valueEnd(file: Parsed, from: number): number
	local tokens = file.tokens
	local at, ifs = from, 0
	while at <= #tokens do
		local token = tokens[at]
		local word = token.text
		if token.kind == "ident" then
			if word == "function" and file.fnAt[at] then
				at = file.fnAt[at].finish
			elseif word == "if" and not endsOperand(tokens[at - 1]) then
				ifs += 1
			elseif word == "then" or word == "elseif" or word == "else" then
				if ifs == 0 then
					return at - 1
				end
				ifs -= if word == "else" then 1 else 0
			elseif at > from and not JOINS[word] and endsOperand(tokens[at - 1]) then
				return at - 1
			elseif NOT_OPERANDS[word] and not JOINS[word] and word ~= "not" then
				return at - 1
			end
		elseif token.kind == "op" then
			if OPENERS[word] then
				at = file.close[at] or #tokens
			elseif CLOSERS[word] or word == "," or word == ";" then
				return at - 1
			end
		end
		at += 1
	end
	return #tokens
end

-- The values between two brackets, split at their own commas.
local function arguments(file: Parsed, open: number): { Range }
	local list: { Range } = {}
	local close = file.close[open] or #file.tokens
	local at = open + 1
	while at < close do
		local finish = math.max(valueEnd(file, at), at)
		table.insert(list, { from = at, to = finish })
		at = finish + 2
	end
	return list
end

local function parameters(file: Parsed, open: number): { string }
	local names: { string } = {}
	local at, angles, expects = open + 1, 0, true
	while at < (file.close[open] or 0) do
		local token = file.tokens[at]
		if expects then
			table.insert(names, token.text)
			expects = false
		elseif OPENERS[token.text] then
			at = file.close[at] or at
		elseif token.text == "<" then
			angles += 1
		elseif token.text == ">" then
			angles -= 1
		elseif token.text == "," and angles == 0 then
			expects = true
		end
		at += 1
	end
	return names
end

local function declare(file: Parsed, scope: number, name: string, at: number): Decl
	local decl: Decl = { at = at, values = {}, fields = {} }
	local names = file.scopes[scope].names
	names[name] = names[name] or {}
	table.insert(names[name], decl)
	return decl
end

local function lookup(file: Parsed, name: string, at: number): Decl?
	local scope = file.scopeAt[at]
	while scope and scope > 0 do
		local found: Decl? = nil
		for _, decl in file.scopes[scope].names[name] or {} do
			if decl.at < at then
				found = decl
			end
		end
		if found then
			return found
		end
		scope = file.scopes[scope].parent
	end
	return nil
end

type Block = { kind: string, at: number, scope: number, fn: Fn? }

-- Brackets, blocks and functions. An `if` that is a value has no `end`.
local function structure(file: Parsed)
	local tokens = file.tokens
	local stack: { Block } = {}
	local scope = 1
	local loopNames: { string } = {}
	local ofValue: { [number]: boolean } = {}

	for at, token in tokens do
		if token.text == "(" or token.text == "{" or token.text == "[" then
			if token.kind == "op" then
				table.insert(stack, { kind = token.text, at = at, scope = scope })
			end
		elseif token.kind == "op" and CLOSERS[token.text] then
			local block = table.remove(stack)
			if block then
				file.close[block.at] = at
			end
		end
	end
	stack = {}

	local function open(kind: string, at: number): Block
		local block: Block = { kind = kind, at = at, scope = scope }
		table.insert(stack, block)
		return block
	end
	local function enter()
		table.insert(file.scopes, { parent = scope, names = {} })
		scope = #file.scopes
	end

	for at, token in tokens do
		local top = stack[#stack]
		file.scopeAt[at] = scope
		file.container[at] = if top then top.kind else ""
		local word = token.text
		if token.kind == "op" then
			if OPENERS[word] then
				open(word, at)
			elseif CLOSERS[word] and top then
				table.remove(stack)
			end
			continue
		elseif token.kind ~= "ident" then
			continue
		end
		-- A field may be called `end` only after a dot, and Luau allows neither.
		if word == "if" then
			local before = tokens[at - 1]
			local isValue = before ~= nil
				and before.text ~= ";"
				and not endsOperand(before)
				and (
					before.kind == "op"
					or before.text == "return"
					or before.text == "and"
					or before.text == "or"
					or before.text == "not"
					or before.text == "if"
					or before.text == "elseif"
					or before.text == "in"
					or ofValue[at - 1] == true
				)
			open(if isValue then "if value" else "if", at)
		elseif word == "then" and top then
			if top.kind == "if value" then
				ofValue[at] = true
			else
				enter()
			end
		elseif word == "elseif" and top and top.kind == "if" then
			scope = top.scope
		elseif word == "else" and top then
			if top.kind == "if value" then
				ofValue[at] = true
				table.remove(stack)
			else
				scope = top.scope
				enter()
			end
		elseif word == "for" then
			loopNames = {}
			local name = at + 1
			while tokens[name] and tokens[name].text ~= "in" and tokens[name].text ~= "=" do
				if tokens[name].kind == "ident" and tokens[name - 1].text ~= ":" then
					table.insert(loopNames, tokens[name].text)
				end
				name += 1
			end
		elseif word == "do" or word == "repeat" then
			open(word, at)
			enter()
			for _, name in loopNames do
				declare(file, scope, name, at)
			end
			loopNames = {}
		elseif word == "function" then
			local paren = at + 1
			while tokens[paren] and tokens[paren].text ~= "(" do
				paren += 1
			end
			local fn: Fn = { params = parameters(file, paren), returns = {}, scope = 0, finish = #tokens }
			file.fnAt[at] = fn
			if text(file, at - 1) == "local" then
				declare(file, scope, text(file, at + 1), at).fn = fn
			elseif text(file, at + 2) == "." then
				file.exported[`{text(file, at + 1)}.{text(file, at + 3)}`] = fn
			end
			open("function", at).fn = fn
			enter()
			fn.scope = scope
			for index, name in fn.params do
				declare(file, scope, name, at).param = { fn = fn, index = index }
			end
		elseif (word == "end" or word == "until") and top then
			table.remove(stack)
			scope = top.scope
			if top.fn then
				top.fn.finish = at
			end
		end
	end
end

-- What each name was given, here and by every later assignment.
local function bind(file: Parsed)
	local tokens = file.tokens
	local returnsOf: { [number]: Fn } = {}
	for _, fn in file.fnAt do
		returnsOf[fn.scope] = fn
	end
	for at, token in tokens do
		if token.kind == "ident" and token.text == "local" and text(file, at + 1) ~= "function" then
			local names: { string } = { text(file, at + 1) }
			local next = at + 2
			while tokens[next] and tokens[next].text ~= "=" do
				local word = tokens[next].text
				if word == "," then
					table.insert(names, text(file, next + 1))
					next += 1
				elseif OPENERS[word] then
					next = file.close[next] or next
				elseif tokens[next].kind == "ident" and (endsOperand(tokens[next - 1]) or NOT_OPERANDS[word]) then
					break
				elseif tokens[next].kind == "ident" and text(file, next - 1) == "?" then
					break
				end
				next += 1
			end
			local values: { Range } = {}
			if text(file, next) == "=" then
				repeat
					local finish = valueEnd(file, next + 1)
					table.insert(values, { from = next + 1, to = finish })
					next = finish + 1
				until text(file, next) ~= ","
			end
			for index, name in names do
				table.insert(declare(file, file.scopeAt[at], name, next - 1).values, values[index])
			end
		elseif token.kind == "ident" and token.text == "return" then
			local scope = file.scopeAt[at]
			while scope > 0 and not returnsOf[scope] do
				scope = file.scopes[scope].parent
			end
			local finish = valueEnd(file, at + 1)
			if scope > 0 and finish > at then
				table.insert(returnsOf[scope].returns, { from = at + 1, to = finish })
			end
		end
	end
	for at, token in tokens do
		local isAssignment = token.kind == "op" and (token.text == "=" or token.text:match("^[%+%-%*/]=$") ~= nil)
		if not isAssignment or file.container[at] == "{" or tokens[at - 1].kind ~= "ident" then
			continue
		end
		local value: Range = { from = at + 1, to = valueEnd(file, at + 1) }
		if text(file, at - 2) == "." then
			local decl = lookup(file, text(file, at - 3), at)
			if decl and text(file, at - 4) ~= "." then
				local field = text(file, at - 1)
				decl.fields[field] = decl.fields[field] or {}
				table.insert(decl.fields[field], value)
			end
		else
			local decl = lookup(file, text(file, at - 1), at)
			if decl then
				table.insert(decl.values, value)
			end
		end
	end
end

local function parse(source: Source): Parsed
	local lines: { string } = {}
	for line in (source.text .. "\n"):gmatch("([^\n]*)\n") do
		table.insert(lines, line)
	end
	local file: Parsed = {
		source = source,
		lines = lines,
		tokens = Lexer.tokenize(source.text),
		close = {},
		container = {},
		scopeAt = {},
		scopes = { { parent = 0, names = {} } },
		fnAt = {},
		exported = {},
	}
	structure(file)
	bind(file)
	return file
end

--=============================================================================
-- Following a value to its numbers
--=============================================================================

type Env = { [Decl]: { range: Range, env: any } }
type Walk = {
	file: Parsed,
	rule: Rule,
	-- The token that is not one of the system's.
	onLiteral: (at: number) -> (),
	-- A parameter that ends up in this property: whoever calls with a number writes one.
	onParam: (fn: Fn, index: number) -> (),
	seen: { [Range]: boolean },
}

-- `name = value` of a table constructor.
local function fieldOf(file: Parsed, open: number, name: string): Range?
	for _, entry in arguments(file, open) do
		if text(file, entry.from) == name and text(file, entry.from + 1) == "=" then
			return { from = entry.from + 2, to = entry.to }
		end
	end
	return nil
end

local follow: (walk: Walk, range: Range, env: Env) -> ()

local function followOnce(walk: Walk, range: Range, env: Env)
	if not walk.seen[range] then
		walk.seen[range] = true
		follow(walk, range, env)
		walk.seen[range] = nil
	end
end

local function callArguments(walk: Walk, open: number, env: Env, skipsScale: boolean)
	for index, argument in arguments(walk.file, open) do
		-- `UDim.new(0, …)` carries a zero that is not a size.
		local isScale = skipsScale and index == 1 and text(walk.file, argument.from) == "0"
		if not isScale then
			follow(walk, argument, env)
		end
	end
end

-- A name that starts at `at`. Returns the last token it used.
local function followName(walk: Walk, at: number, env: Env): number
	local file = walk.file
	local name = text(file, at)
	local last, path = at, {} :: { string }
	while (text(file, last + 1) == "." or text(file, last + 1) == ":") and file.tokens[last + 2].kind == "ident" do
		last += 2
		table.insert(path, text(file, last))
	end
	local decl = lookup(file, name, at)
	if text(file, last + 1) == "(" then
		local open = last + 1
		local finish = file.close[open] or #file.tokens
		local called = if #path == 0
			then decl and decl.fn
			elseif #path == 1 then file.exported[`{name}.{path[1]}`]
			else nil
		if called then
			local given: Env = {}
			local list = arguments(file, open)
			for index, param in called.params do
				local of = file.scopes[called.scope].names[param]
				if of and list[index] then
					given[of[1]] = { range = list[index], env = env }
				end
			end
			for _, value in called.returns do
				followOnce(walk, value, given)
			end
		elseif not GEOMETRY[name] and path[#path] ~= "useLayer" then
			callArguments(walk, open, env, name == "UDim")
		end
		return finish
	end
	if not decl then
		return last
	end
	if decl.param then
		if env[decl] then
			followOnce(walk, env[decl].range, env[decl].env)
		elseif #path == 0 then
			walk.onParam(decl.param.fn, decl.param.index)
		end
		return last
	end
	if #path == 0 then
		for _, value in decl.values do
			followOnce(walk, value, env)
		end
	elseif #path == 1 then
		for _, value in decl.fields[path[1]] or {} do
			followOnce(walk, value, env)
		end
		for _, value in decl.values do
			local field = if text(file, value.from) == "{" then fieldOf(file, value.from, path[1]) else nil
			if field then
				-- A fresh range each time, so the guard is on its table.
				if not walk.seen[value] then
					walk.seen[value] = true
					follow(walk, field, env)
					walk.seen[value] = nil
				end
			end
		end
	end
	return last
end

follow = function(walk: Walk, range: Range, env: Env)
	local file, tokens = walk.file, walk.file.tokens
	local at = range.from
	while at <= range.to do
		local token = tokens[at]
		local word = token.text
		if token.kind == "number" then
			local isCompared = COMPARISONS[text(file, at - 1)] or COMPARISONS[text(file, at + 1)]
			local value = tonumber((word:gsub("_", ""))) or 1
			local allows = walk.rule.allows or never
			if not isCompared and not allows(file, at, value) then
				walk.onLiteral(at)
			end
		elseif token.kind == "string" then
			if walk.rule.takesText and not COMPARISONS[text(file, at - 1)] and not COMPARISONS[text(file, at + 1)] then
				walk.onLiteral(at)
			end
		elseif token.kind == "ident" then
			if word == "function" then
				local fn = file.fnAt[at]
				for _, value in fn.returns do
					followOnce(walk, value, env)
				end
				at = fn.finish
			elseif word == "if" or word == "elseif" then
				-- What is asked is not what is drawn.
				while at < range.to and tokens[at].text ~= "then" do
					at = if OPENERS[tokens[at].text] then (file.close[at] or at) + 1 else at + 1
				end
			elseif not NOT_OPERANDS[word] and text(file, at - 1) ~= "." and text(file, at - 1) ~= "::" then
				at = followName(walk, at, env)
			end
		elseif word == "[" then
			at = file.close[at] or at
		end
		at += 1
	end
end

--=============================================================================
-- Scanning
--=============================================================================

local function snippet(line: string): string
	return ((line:match("^%s*(.-)%s*$") or "") :: string):sub(1, 120)
end

type Add = (file: Parsed, at: number, rule: string, usedAt: number?) -> ()

-- What is a literal wherever it is written: a colour, a font.
local function scanWords(file: Parsed, add: Add)
	for at, token in file.tokens do
		local before, after = text(file, at - 1), text(file, at + 1)
		if token.kind == "string" then
			local lower = token.text:lower()
			if lower:find("#%x%x%x%x%x%x") or lower:find("%f[%w]rgb%(") then
				add(file, at, "colour")
			end
			if lower:find("<font[^>]*%ssize=") then
				add(file, at, "text size")
			end
			if lower:find("<font[^>]*%sface=") or lower:find("<font[^>]*%sweight=") then
				add(file, at, "font")
			end
		elseif token.kind ~= "ident" or before == "." then
			continue
		elseif token.text == "Color3" or token.text == "BrickColor" or token.text == "Font" then
			local rule = if token.text == "Font" then "font" else "colour"
			local member = text(file, at + 2)
			local makes = after == "." and (member:match("^from") or member == "new" or token.text == "BrickColor")
			-- `local rgb = Color3`: what it makes afterwards has another name.
			local isAlias = before == "=" and after ~= "." and file.container[at] ~= "{"
			if makes or after == "[" or isAlias then
				add(file, at, rule)
			end
		elseif token.text == "Enum" and (after == "." or after == "[") and text(file, at + 2):find("^[\"']?Font") then
			add(file, at, "font")
		end
	end
end

local function isColour(file: Parsed, range: Range): boolean
	for at = range.from, range.to do
		local word = text(file, at)
		if word == "Theme" or word == "Tokens" or word:lower():find("colou?r") or word:lower():find("tone") then
			return true
		end
	end
	return false
end

-- Every finding of the screens in `sources`. The rest are read for the helpers they export.
function Literals.scan(sources: { Source }): Report
	local files: { Parsed } = {}
	local exported: { [string]: Fn } = {}
	for _, source in sources do
		local file = parse(source)
		table.insert(files, file)
		for name, fn in file.exported do
			exported[name] = fn
		end
	end

	local findings: { Finding } = {}
	local waivers: { Waiver } = {}
	local waiverAt: { [string]: Waiver } = {}
	for _, file in files do
		for number, line in file.lines do
			local reason = if file.source.isScreen then line:match("%-%-.*ui%-audit: ok%s*(.-)%s*$") else nil
			if reason then
				local waiver = { path = file.source.path, line = number, reason = reason :: string, used = false }
				waiverAt[`{file.source.path}:{number}`] = waiver
				table.insert(waivers, waiver)
			end
		end
	end

	local seen: { [string]: boolean } = {}
	local function add(file: Parsed, at: number, rule: string, usedAt: number?)
		local path = file.source.path
		local key = `{path}:{at}:{rule}`
		if seen[key] or not file.source.isScreen then
			return
		end
		seen[key] = true
		local line = file.tokens[at].line
		local usedOn = if usedAt then file.tokens[usedAt].line else line
		local waiver = waiverAt[`{path}:{line}`] or waiverAt[`{path}:{usedOn}`]
		-- One without a reason waives nothing.
		if waiver and waiver.reason ~= "" then
			waiver.used = true
		else
			waiver = nil
		end
		table.insert(findings, {
			path = path,
			line = line,
			rule = rule,
			text = snippet(file.lines[line]) .. if usedOn ~= line then ` (used on line {usedOn})` else "",
			waiver = if waiver then waiver.reason else nil,
		})
	end

	-- Which parameters end in which property. It grows while helpers call helpers.
	local slots: { [Fn]: { [number]: { [string]: Rule } } } = {}
	local grew = false
	local function check(file: Parsed, range: Range, rule: Rule, usedAt: number)
		follow({
			file = file,
			rule = rule,
			seen = {},
			onLiteral = function(at: number)
				add(file, at, rule.name, usedAt)
			end,
			onParam = function(fn: Fn, index: number)
				slots[fn] = slots[fn] or {}
				slots[fn][index] = slots[fn][index] or {}
				if not slots[fn][index][rule.name] then
					slots[fn][index][rule.name] = rule
					grew = true
				end
			end,
		}, range, {})
	end

	for _, file in files do
		scanWords(file, add)
		local isInUi = file.source.path:find("/ui/", 1, true) ~= nil
		for at, token in file.tokens do
			if token.kind ~= "op" or token.text ~= "=" then
				continue
			end
			local name = text(file, at - 1)
			-- `["TextSize"] = 14`
			if name == "]" then
				name = text(file, at - 2):gsub("[\"']", "")
			elseif file.container[at] ~= "{" and text(file, at - 2) ~= "." then
				continue
			end
			local value: Range = { from = at + 1, to = valueEnd(file, at + 1) }
			local rule = PROPERTIES[name]
			if name == "TextScaled" and text(file, at + 1) == "true" then
				add(file, at + 1, "text size")
			elseif rule and (isInUi or not OF_PARTS[name]) then
				check(file, value, rule, at)
			end
		end
	end

	for _ = 1, 6 do
		grew = false
		for _, file in files do
			for at, token in file.tokens do
				if token.text ~= "(" or token.kind ~= "op" or at == 1 or file.tokens[at - 1].kind ~= "ident" then
					continue
				end
				local callee = text(file, at - 1)
				local owner = if text(file, at - 2) == "." then text(file, at - 3) else nil
				if text(file, at - 2) == "function" then
					continue
				end
				local engine = ENGINE_SLOTS[if owner then `{owner}.{callee}` else callee]
				local fn: Fn? = nil
				if owner then
					fn = exported[`{owner}.{callee}`]
				elseif text(file, at - 2) ~= ":" then
					local decl = lookup(file, callee, at)
					fn = decl and decl.fn
				end
				if callee == "Lerp" then
					local list = arguments(file, at)
					if #list == 2 and isColour(file, list[1]) then
						check(file, list[2], MIX, at)
					end
				elseif engine or (fn and slots[fn]) then
					for index, argument in arguments(file, at) do
						if engine and engine[index] then
							check(file, argument, engine[index], at)
						end
						for _, rule in if fn and slots[fn] then slots[fn][index] or {} else {} do
							check(file, argument, rule, at)
						end
					end
				end
			end
		end
		if not grew then
			break
		end
	end

	table.sort(findings, function(a: Finding, b: Finding): boolean
		if a.path ~= b.path then
			return a.path < b.path
		elseif a.line ~= b.line then
			return a.line < b.line
		end
		return a.rule < b.rule
	end)
	return { findings = findings, waivers = waivers }
end

local CLASSES = { "ScreenGui", "BillboardGui", "SurfaceGui", "Frame", "ScrollingFrame", "CanvasGroup", "UIStroke" }
for _, kind in { "Text", "Image" } do
	for _, part in { "Label", "Button", "Box" } do
		table.insert(CLASSES, kind .. part)
	end
end

-- Whether a file makes interface, wherever it is.
function Literals.drawsInterface(source: string): boolean
	for _, class in CLASSES do
		if source:find(`Instance%.new%(%s*["']{class}["']`) or source:find(`[cC]reate%a*%(%s*["']{class}["']`) then
			return true
		end
	end
	return false
end

return Literals
