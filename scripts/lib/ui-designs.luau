--!strict
--[[
	What a design page may not have, for `scripts/lint-ui-designs.luau` (docs/ui-design-system.md, "What
	the checks count"): what Roblox cannot draw, a look that is no token, and a name nobody has.
]]

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Designs = {}

Designs.KIT = "ui-mockups/shared/kit.css"
Designs.PAGES = "ui-mockups/design"

local KIT = Designs.KIT
local TOKENS = "ui-mockups/shared/tokens.css"
local TOKEN_SOURCE = "ui-mockups/tokens.json"
-- What a page links, and with it the classes and the variables that are not its own.
local SHARED = {
	KIT,
	TOKENS,
	"ui-mockups/shared/reliquia.css",
	"ui-mockups/shared/stage.js",
	"ui-mockups/shared/kit.js",
	"ui-mockups/shared/kit-data.js",
}
-- It documents the modifiers that have no rule of their own in the CSS.
local AUTHORING = "ui-mockups/AUTHORING.md"

local COLOUR = "a colour literal: use a colour token, var(--…), or a color-mix of two"

local IMAGE = "an image: draw from boxes, or upload an image asset and name it"
local FLAT = "a turn in depth: a frame only turns and scales in its plane"
local OWN_CSS = "CSS a script makes: write it in the page's <style>, where this reads it"

-- Anywhere in the file, comments aside, in lower case.
local FORBIDDEN: { { find: string, why: string } } = {
	{ find = "%f[%w]rgba?%(", why = COLOUR },
	{ find = "%f[%w]hsla?%(", why = COLOUR },
	{ find = "%f[%w]hwb%(", why = COLOUR },
	{ find = "%f[%w]oklch%(", why = COLOUR },
	{ find = "%f[%w]oklab%(", why = COLOUR },
	{ find = "%f[%w]lch%(", why = COLOUR },
	{ find = "%f[%w]lab%(", why = COLOUR },
	{ find = "%f[%w]color%(", why = COLOUR },
	{ find = "%f[%w]light%-dark%(", why = COLOUR },
	{ find = "%f[%w]device%-cmyk%(", why = COLOUR },
	{ find = "%sbgcolor=", why = COLOUR },
	{ find = "@media", why = "a media query: the viewport is simulated, branch on body.is-compact / is-touch" },
	{ find = "text%-shadow", why = "a text shadow: use a UIStroke-like outline or nothing" },
	{ find = "radial%-gradient", why = "a radial gradient: UIGradient is straight" },
	{ find = "conic%-gradient", why = "a conic gradient: UIGradient is straight" },
	{ find = "repeating%-linear%-gradient", why = "a repeating gradient: UIGradient runs once" },
	{ find = "clip%-path", why = "a clip path: frames are boxes" },
	{ find = "%f[%w]skew[XY]?%(", why = "a skew: a frame only turns and scales" },
	{ find = "%f[%w]rotate[xyz3]d?%(", why = FLAT },
	{ find = "%f[%w]translate[z3]d?%(", why = FLAT },
	{ find = "%f[%w]scale[z3]d?%(", why = FLAT },
	{ find = "%f[%w]matrix3d%(", why = FLAT },
	{ find = "%f[%w]matrix%(", why = "a matrix: a frame only turns and scales" },
	{ find = "%f[%w]perspective%(", why = "a perspective: a frame only turns and scales" },
	{ find = "<svg", why = "an SVG: draw from boxes, or upload an image asset and name it" },
	{ find = "<img", why = IMAGE },
	{ find = "<picture", why = IMAGE },
	{ find = "<canvas", why = IMAGE },
	{ find = "<video", why = IMAGE },
	{ find = "<iframe", why = "another page inside this one" },
	{ find = "<font[%s>]", why = "a font of its own: use a .t-… class" },
	{ find = "url%(", why = IMAGE },
	{ find = "image%-set%(", why = IMAGE },
	{ find = "@import", why = "a stylesheet of its own: a page links the shared ones" },
	{ find = "@font%-face", why = "a font of its own: use var(--font-…)" },
	{ find = "@container", why = "a container query: branch on body.is-compact / is-touch" },
	{ find = "@supports", why = "a feature query: Roblox draws it or it does not" },
	{ find = "@layer", why = "a cascade layer: a page's rules come after the kit's already" },
	{ find = "%.csstext", why = OWN_CSS },
	{ find = "%.insertrule", why = OWN_CSS },
	{ find = "adoptedstylesheets", why = OWN_CSS },
	{ find = "createelement%(%s*[\"']style", why = OWN_CSS },
}

local COLOUR_NAMES: { [string]: boolean } = {}
for name in
	([[aliceblue antiquewhite aqua aquamarine azure beige bisque black blanchedalmond blue blueviolet
	brown burlywood cadetblue chartreuse chocolate coral cornflowerblue cornsilk crimson cyan darkblue
	darkcyan darkgoldenrod darkgray darkgreen darkgrey darkkhaki darkmagenta darkolivegreen darkorange
	darkorchid darkred darksalmon darkseagreen darkslateblue darkslategray darkslategrey darkturquoise
	darkviolet deeppink deepskyblue dimgray dimgrey dodgerblue firebrick floralwhite forestgreen fuchsia
	gainsboro ghostwhite gold goldenrod gray green greenyellow grey honeydew hotpink indianred indigo
	ivory khaki lavender lavenderblush lawngreen lemonchiffon lightblue lightcoral lightcyan
	lightgoldenrodyellow lightgray lightgreen lightgrey lightpink lightsalmon lightseagreen lightskyblue
	lightslategray lightslategrey lightsteelblue lightyellow lime limegreen linen magenta maroon
	mediumaquamarine mediumblue mediumorchid mediumpurple mediumseagreen mediumslateblue
	mediumspringgreen mediumturquoise mediumvioletred midnightblue mintcream mistyrose moccasin
	navajowhite navy oldlace olive olivedrab orange orangered orchid palegoldenrod palegreen
	paleturquoise palevioletred papayawhip peachpuff peru pink plum powderblue purple rebeccapurple red
	rosybrown royalblue saddlebrown salmon sandybrown seagreen seashell sienna silver skyblue slateblue
	slategray slategrey snow springgreen steelblue tan teal thistle tomato turquoise violet wheat white
	whitesmoke yellow yellowgreen canvas canvastext accentcolor accentcolortext activetext buttonborder
	buttonface buttontext field fieldtext graytext highlighttext linktext mark marktext selecteditem
	selecteditemtext visitedtext]]):gmatch("%a+")
do
	COLOUR_NAMES[name] = true
end

-- Whose value can hold a colour. A custom property can too.
local function takesColour(property: string): boolean
	return property:find("color", 1, true) ~= nil
		or property:match("^background") ~= nil
		or property:match("^border") ~= nil
		or property:match("^outline") ~= nil
		or property:match("^%-webkit%-text%-") ~= nil
		or property == "box-shadow"
		or property == "fill"
		or property == "stroke"
		or property:sub(1, 2) == "--"
end

-- What a page may set on a component: the knobs `kit.css` reads. Everything else is the tokens'.
local KNOBS: { [string]: boolean } = {}
local TOKEN_NAMES: { [string]: boolean } = {}
for name in fs.readFile(TOKENS):gmatch("(%-%-[%w-]+)%s*:") do
	TOKEN_NAMES[name] = true
end
for name in fs.readFile(KIT):gmatch("var%((%-%-[%w-]+)") do
	KNOBS[name] = not TOKEN_NAMES[name]
end

local SHARED_TEXT = ""
for _, path in SHARED do
	SHARED_TEXT ..= fs.readFile(path) .. "\n"
end
-- Everything a page can name that is written in the shared files.
local SHARED_NAMES: { [string]: boolean } = {}
for name in SHARED_TEXT:gmatch("%f[%-]%-%-[%a][%w-]*") do
	SHARED_NAMES[name] = true
end
local SHARED_CLASSES: { [string]: boolean } = {}
-- A class named in a selector: of a stylesheet, or of a string a script looks one up with.
local function selected(text: string, isSheet: boolean, into: { [string]: boolean })
	if isSheet then
		for name in text:gmatch("%.(%a[%w_-]*)") do
			into[name] = true
		end
		return
	end
	for quoted in text:gmatch("[\"'`]([^\"'`\n]*)[\"'`]") do
		for name in (" " .. quoted):gmatch("[%s>+~(,%w%]]%.(%a[%w_-]*)") do
			into[name] = true
		end
	end
end
for _, path in SHARED do
	selected(fs.readFile(path), path:match("%.css$") ~= nil, SHARED_CLASSES)
end
for name in fs.readFile(AUTHORING):gmatch("`(%a[%w-]*)`") do
	SHARED_CLASSES[name] = true
end
local KIT_CLASSES: { [string]: boolean } = {}
for name in fs.readFile(KIT):gmatch("%.(k%-[%w-]+)") do
	KIT_CLASSES[name] = true
end

-- The weight a font token has: GothamBold is always bold.
local WEIGHTS: { [string]: string } = {}
for name, font in serde.decode("json", fs.readFile(TOKEN_SOURCE)).font do
	local role = name:lower():gsub("_font$", ""):gsub("_", "-")
	WEIGHTS[`--font-{role}`] = tostring(font.weight)
end

-- A family of tokens: a page does not add to it, whatever it calls the new one.
local FAMILIES =
	{ "space", "type", "leading", "font", "corner", "margin", "motion", "layer", "opacity", "icon", "control", "bar" }

-- The words of a value, with whatever is inside brackets kept whole.
local function words(value: string): { string }
	local list = {}
	local depth = 0
	local word = ""
	for index = 1, #value do
		local char = value:sub(index, index)
		if char == "(" then
			depth += 1
		elseif char == ")" then
			depth -= 1
		end
		if depth == 0 and (char == " " or char == "," or char == "/") then
			if word ~= "" then
				table.insert(list, word)
			end
			word = ""
		else
			word ..= char
		end
	end
	if word ~= "" then
		table.insert(list, word)
	end
	return list
end

-- The parts of a list, split at its own commas.
local function parts(value: string): { string }
	local list = {}
	local depth, from = 0, 1
	for index = 1, #value do
		local char = value:sub(index, index)
		if char == "(" then
			depth += 1
		elseif char == ")" then
			depth -= 1
		elseif char == "," and depth == 0 then
			table.insert(list, (value:sub(from, index - 1):match("^%s*(.-)%s*$")) :: string)
			from = index + 1
		end
	end
	table.insert(list, (value:sub(from):match("^%s*(.-)%s*$")) :: string)
	return list
end

-- A length from the scale: a token, or tokens with the arithmetic the Luau does on them. Halving and
-- doubling a token is that arithmetic; three units added to one is a gap of its own.
type Own = { [string]: { string } }

local function isScaled(word: string, own: Own, seen: { [string]: boolean }): boolean
	if word == "0" or word == "auto" or word == "inherit" then
		return true
	end
	local name = word:match("^var%((%-%-[%w-]+)%)$")
	if name then
		-- One of the page's own is as good as what the page gave it.
		for _, value in if TOKEN_NAMES[name] then {} else own[name] or {} do
			for _, given in words(value) do
				if not seen[name] and not isScaled(given, own, { [name] = true }) then
					return false
				end
			end
		end
		return true
	end
	if not word:match("^calc%(") or not word:find("var(--", 1, true) then
		return false
	end
	local bare = word:gsub("var%(%-%-[%w-]+%)", "T")
	for number, unit in bare:gmatch("([%d%.]+)([%a%%]*)") do
		if unit ~= "" and unit ~= "%" then
			return false
		end
		if unit == "" and number ~= "1" and number ~= "2" then
			return false
		end
	end
	return true
end

local function isSpacing(property: string): boolean
	return property == "gap"
		or property:match("^%a+%-gap$") ~= nil
		or property:match("^padding") ~= nil
		or (property:match("^margin") ~= nil)
end

-- The width of a line: nothing, or sums of tokens. A raw length in it is a stroke of its own.
local function lineFault(value: string, own: Own): string?
	local why = "a stroke of its own: use var(--stroke), var(--hairline) or another width token"
	for _, word in words(value) do
		if word == "thin" or word == "medium" or word == "thick" then
			return why
		end
		local name = word:match("^var%((%-%-[%w-]+)%)$")
		local given = if name and not TOKEN_NAMES[name] then own[name] or {} else { word }
		for _, width in given do
			for number in width:gmatch("%f[%w%.]([%d%.]+)px") do
				if tonumber(number) ~= 0 then
					return why
				end
			end
		end
	end
	return nil
end

local function shadowFault(value: string, own: Own): string?
	if value == "none" then
		return nil
	end
	-- Two solid strokes, one outside the other, are two UIStrokes.
	for _, stroke in parts(value) do
		local list = words((stroke:gsub("^inset%s+", "")))
		-- A hairline along one edge is a frame.
		local isLine = stroke:match("^inset%s") ~= nil and list[1] == "0" and list[3] == "0" and list[4] == "0"
		if not isLine and not (list[1] == "0" and list[2] == "0" and list[3] == "0" and #list == 5) then
			return "a soft shadow: only `0 0 0 <width> <colour>` is a UIStroke"
		end
		local why = lineFault(table.concat(list, " ", 1, math.min(#list, 4)), own)
		if why then
			return why
		end
	end
	return nil
end

local function leadingFault(value: string, isKit: boolean): string?
	-- The kit centres one line in a box that has a height.
	if value:match("^var%(%-%-leading%-[%w-]+%)$") or (isKit and (value == "1" or value:match("^var%("))) then
		return nil
	end
	return "a line height of its own: use var(--leading-…), or a .t-… class"
end

local function fontFault(property: string, value: string, isKit: boolean): string?
	if value == "inherit" then
		return nil
	end
	if property == "font-family" then
		return if value:match("^var%(%-%-font%-[%w-]+%)$") then nil else "a font of its own: use var(--font-…)"
	end
	if property == "font-size" then
		return if value:match("^var%(%-%-type%-[%w-]+%)$")
			then nil
			else "a text size of its own: use a type role, var(--type-…) or a .t-… class"
	end
	local hasSize, font = false, nil
	local weight, leading = "400", value:match("/%s*(%S+)")
	for _, word in words(value) do
		hasSize = hasSize or word:match("^var%(%-%-type%-[%w-]+%)$") ~= nil
		font = font or word:match("^var%((%-%-font%-[%w-]+)%)$")
		weight = word:match("^%d%d%d$") or (if word == "bold" then "700" else weight)
	end
	if not hasSize or not font then
		return "a font of its own: `font` takes var(--type-…) and var(--font-…)"
	end
	if WEIGHTS[font] and WEIGHTS[font] ~= weight then
		return `weight {weight}: var({font}) is a font of {WEIGHTS[font]}, and has no other`
	end
	return leadingFault(leading or "normal", isKit)
end

local function colourFault(property: string, value: string): string?
	if value:find("#%x%x%x") then
		return COLOUR
	end
	if takesColour(property) then
		local bare = value:lower():gsub("%-%-[%w-]+", "")
		for name in bare:gmatch("%a+") do
			if COLOUR_NAMES[name] then
				return `{COLOUR} ("{name}")`
			end
		end
	end
	return nil
end

local function tokenFault(property: string, isKit: boolean): string?
	if TOKEN_NAMES[property] then
		return `{property} is a token: a page uses it and never sets it (ui-mockups/tokens.json)`
	end
	if isKit or KNOBS[property] then
		return nil
	end
	for _, family in FAMILIES do
		if property:match(`^%-%-{family}%-`) then
			return `{property} is not a token: add it to ui-mockups/tokens.json or use one that is`
		end
	end
	return nil
end

-- Roblox has no property for them.
local NOT_DRAWN: { [string]: string } = {
	["letter-spacing"] = "spaced letters: a TextLabel has no tracking",
	["word-spacing"] = "spaced words: a TextLabel has no tracking",
	["font-style"] = "a slant of its own: a font token is one face",
	["font-variant"] = "a variant of its own: a font token is one face",
	["font-stretch"] = "a width of its own: a font token is one face",
	["font-weight"] = "a weight of its own: a font token has its weight",
	["writing-mode"] = "text that runs down: a TextLabel's lines run across",
	["shape-outside"] = "text around a shape: a TextLabel is a box",
	["zoom"] = "a scale of its own: the stage has the UIScale",
}

-- Units of the browser's window or of a font the game does not have. The stage is in design units.
local function unitFault(value: string): string?
	local bare = value:gsub("%-%-[%w-]+", "")
	for number, unit in bare:gmatch("%f[%w%.](%.?%d[%d%.]*)(%a+)") do
		if
			table.find({
				"em",
				"rem",
				"ex",
				"ch",
				"lh",
				"vw",
				"vh",
				"vmin",
				"vmax",
				"dvh",
				"svh",
				"pt",
				"pc",
				"cm",
				"mm",
				"in",
			}, unit)
		then
			return `{number}{unit}: a length is in px, which is a design unit, or a share`
		end
	end
	return nil
end

-- Why a declaration cannot be built, or nil.
local function fault(property: string, given: string, isKit: boolean, own: Own): string?
	local value = (given:gsub("%s*!%s*important%s*$", ""))
	local why = colourFault(property, value)
	if why then
		return why
	end
	why = unitFault(value)
	if why then
		return why
	end
	if property:sub(1, 2) == "--" then
		return tokenFault(property, isKit)
	elseif NOT_DRAWN[property] then
		return if value == "normal" or value == "inherit" or value == "none" then nil else NOT_DRAWN[property]
	elseif property == "text-align" and value == "justify" then
		return "justified text: a TextLabel has left, centre and right"
	elseif property == "line-height" then
		return if value == "inherit" then nil else leadingFault(value, isKit)
	elseif property == "box-shadow" then
		return shadowFault(value, own)
	elseif property == "font" or property == "font-size" or property == "font-family" then
		return fontFault(property, value, isKit)
	elseif property:match("^border.*radius$") then
		for _, word in words(value) do
			-- An emblem's part is rounded by a share of its emblem, as its Luau builder does.
			local isShare = word:match("^calc%(var%(%-%-e%)")
			if word ~= "0" and word ~= "inherit" and not word:match("^var%(%-%-corner[%w-]*%)$") and not isShare then
				return "a radius of its own: use var(--corner), var(--corner-tight) or var(--corner-round)"
			end
		end
	elseif property:match("^border") or property:match("^outline") then
		for _, style in { "dashed", "dotted", "double", "groove", "ridge" } do
			if value:find(style, 1, true) then
				return `a {style} line: a UIStroke is solid`
			end
		end
		return if property == "outline-offset" then nil else lineFault(value, own)
	elseif property:match("^%-webkit%-text%-stroke") then
		return lineFault(value, own)
	elseif property:match("filter$") then
		return "a filter: Roblox has no blur or drop shadow on a frame"
	elseif property:match("^mask") or property:match("^%-webkit%-mask") then
		return "a mask: frames are boxes"
	elseif property == "mix-blend-mode" or property == "background-blend-mode" then
		return "a blend mode: a frame only covers what is under it"
	elseif property == "opacity" and not isKit then
		return "an opacity on a container: use a tone, or a kit class's .is-off / .is-disabled"
	elseif property:match("^transition") or property:match("^animation") then
		if not isKit then
			return "motion of its own: the kit classes have it, with the durations of Theme.MOTION"
		end
		for time in value:gmatch("%f[%w%.][%d%.]+m?s%f[%W]") do
			return `{time} is off the motion scale: use var(--motion-…)`
		end
		if property == "transition" and value ~= "none" and not value:find("var(--motion-", 1, true) then
			return "a transition without a duration of the motion scale: use var(--motion-…)"
		end
	elseif isSpacing(property) then
		for _, word in words(value) do
			if not isScaled(word, own, {}) then
				return `{word} is off the spacing scale: use var(--space-…)`
			end
		end
	end
	return nil
end

local function lineOf(text: string, at: number): number
	local _, count = text:sub(1, at):gsub("\n", "\n")
	return count + 1
end

-- Blanked, so the lines still count.
local function blank(text: string): string
	return (text:gsub("[^\n]", " "))
end

-- What a page says how it looks, and a kit class has already.
local function isLook(property: string, value: string): boolean
	if value == "inherit" or value == "none" or value == "transparent" then
		return false
	end
	return property == "color"
		or property == "font"
		or property == "line-height"
		or property == "text-transform"
		or property == "box-shadow"
		or property:match("^font%-") ~= nil
		or property:match("^background") ~= nil
		or property:match("^border") ~= nil
		or property:match("^outline") ~= nil
end

-- The element a selector ends in: `.pane > .k-row:not(.is-off)` is `.k-row`.
local function subject(selector: string): string
	local bare = selector
	repeat
		local count
		bare, count = bare:gsub("%b()", "")
	until count == 0
	return bare:match("([^%s>+~]*)%s*$") or ""
end

-- The literal words of a `class="…"`, in the markup or in a string a script joins: what is outside the
-- quotes of the script is an expression, and its strings count when they are what it gives.
local function classWords(text: string, from: number): { { at: number, word: string } }
	local found: { { at: number, word: string } } = {}
	local function take(at: number, finish: number)
		local piece = text:sub(at, finish)
		for start, word in piece:gmatch("()([%w_-]+)") do
			local first, last =
				at + (start :: any) :: number - 1, at + ((start :: any) :: number) + #(word :: string) - 1
			-- Half a name, joined to a value: `"brief-" + what`.
			local before, after = text:sub(first - 1, first - 1), text:sub(last, last)
			local isCut = (after == "'" and (word :: string):sub(-1) == "-")
				or (after == '"' and (word :: string):sub(-1) == "-")
				or (before == "'" and (word :: string):sub(1, 1) == "-")
			if not isCut then
				table.insert(found, { at = first, word = word :: string })
			end
		end
	end
	local at = from
	while at <= #text do
		local stop = text:find("[\"'<>\n]", at)
		if not stop then
			break
		end
		take(at, stop - 1)
		if text:sub(stop, stop) ~= "'" then
			break
		end
		-- An expression, up to the quote that takes the markup up again.
		at = stop + 1
		local isClosed = false
		while at <= #text do
			local quote = text:find("[\"'\n]", at)
			if not quote or text:sub(quote, quote) == "\n" then
				return found
			end
			local before = text:sub(1, quote - 1):match("(%S+)%s*$") or ""
			if text:sub(quote, quote) == "'" and before:sub(-1) == "+" then
				at = quote + 1
				break
			end
			local close = text:find(text:sub(quote, quote), quote + 1, true)
			if not close then
				return found
			end
			local last = before:sub(-1)
			if isClosed and last ~= ":" then
				return found
			end
			if last == "?" or last == ":" or last == "+" or before == "||" or before == "(" then
				-- It may close the attribute itself: `(on ? ' lit">' : '">')`.
				local finish = text:sub(quote, close - 1):find('"', 2, true)
				isClosed = isClosed or finish ~= nil
				take(quote + 1, if finish then quote + finish - 2 else close - 1)
			end
			at = close + 1
		end
	end
	return found
end

-- Every name an instance has in the client's Luau.
local luauNames: { [string]: boolean }? = nil
local function namesInLuau(): { [string]: boolean }
	if luauNames then
		return luauNames
	end
	local names: { [string]: boolean } = {}
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local path = `{dir}/{name}`
			if fs.isDir(path) then
				walk(path)
			elseif name:match("%.luau$") then
				local text = fs.readFile(path)
				for word in text:gmatch("[\"'`]([%a_][%w_]*)[\"'`]") do
					names[word] = true
				end
				for word in text:gmatch("([%a_][%w_]*)%s*=[^=]") do
					names[word] = true
				end
			end
		end
	end
	walk("src/client")
	walk("src/first")
	luauNames = names
	return names
end

local STRICT: { [string]: boolean } = {
	font = true,
	["font-size"] = true,
	["font-family"] = true,
	["border-radius"] = true,
	["line-height"] = true,
}

export type Problem = { line: number, why: string }

-- Everything in `source` that cannot be built as drawn. `path` says whether it is the kit.
function Designs.check(path: string, source: string): { Problem }
	local problems: { Problem } = {}
	local isKit = path == KIT
	local text = source:gsub("/%*.-%*/", blank):gsub("<!%-%-.-%-%->", blank)
	text = ("\n" .. text)
		:gsub("\n(%s*)(//[^\n]*)", function(indent: string, comment: string)
			return "\n" .. indent .. blank(comment)
		end)
		:sub(2)
	local seen: { [string]: boolean } = {}
	local function report(at: number, why: string)
		local line = lineOf(text, at)
		if not seen[`{line}:{why}`] then
			seen[`{line}:{why}`] = true
			table.insert(problems, { line = line, why = why })
		end
	end

	-- What the page gives each of its own variables.
	local own: Own = {}
	for name, value in text:gmatch("(%-%-%a[%w-]*)%s*:%s*([^;{}\"'<>]+)") do
		own[name] = own[name] or {}
		table.insert(own[name], ((value :: string):gsub("%s+$", "")))
	end

	local lower = text:lower()
	for _, rule in FORBIDDEN do
		local from = 1
		while true do
			local at, finish = lower:find(rule.find, from)
			if not at or not finish then
				break
			end
			report(at, rule.why)
			from = finish + 1
		end
	end

	-- `property: value` between two offsets. A value may hold the name of a font in quotes: in a
	-- stylesheet it is part of the value, and elsewhere it ends it, in front of a tag or an attribute.
	local function declarations(first: number, last: number, isSheet: boolean)
		local pattern = if isSheet then "([%a-][%w-]*)%s*:%s*([^;{}<>]+)" else "([%a-][%w-]*)%s*:%s*([^;{}\"'<>]+)"
		local from = first
		while true do
			local at, finish, property, value = text:find(pattern, from)
			if not at or not finish or at > last then
				break
			end
			-- `a:hover` and the like: what is before a `{` is a selector, and no property has a dot before it.
			local isSelector = text:sub(finish + 1, finish + 1) == "{"
			local name = (property :: string):lower()
			local given = (value :: string):gsub("%s+$", "")
			local why = if isSelector or name == "content" then nil else fault(name, given, isKit, own)
			if why then
				report(at, why)
			end
			from = if isSelector then at + #(property :: string) else finish + 1
		end
	end

	local sheets: { { from: number, to: number } } = {}
	if isKit or path:match("%.css$") then
		table.insert(sheets, { from = 1, to = #text })
	else
		local from = 1
		while true do
			local _, open = lower:find("<style[^>]*>", from)
			local close = open and lower:find("</style>", open, true)
			if not open or not close then
				break
			end
			table.insert(sheets, { from = open + 1, to = close - 1 })
			from = close
		end
		if #sheets > 1 then
			report(sheets[2].from, "a second <style>: a page has one, in its <head>")
		end
	end
	local outside = 1
	for _, sheet in sheets do
		declarations(outside, sheet.from - 1, false)
		declarations(sheet.from, sheet.to, true)
		outside = sheet.to + 1
	end
	declarations(outside, #text, false)

	-- `'font-size:' + n`, which has no value to read.
	for at, property in text:gmatch("()([%a-]+)%s*:%s*[\"'`]%s*%+") do
		if STRICT[property :: string] then
			report((at :: any) :: number, `a {property} that a script works out: use a token or a .t-… class`)
		end
	end

	-- `node.style.background = "#fff"` and `style.setProperty("--tone", "red")`.
	for at, property, value in text:gmatch("()%.style%.([%a]+)%s*=%s*([^;\n]*)") do
		local name = (property :: string):gsub("%u", function(letter: string)
			return "-" .. letter:lower()
		end)
		local quoted = (value :: string):match("^[\"'`]([^\"'`]*)")
		local why = if quoted then fault(name, quoted, isKit, own) else nil
		if not quoted and STRICT[name] then
			why = `a {name} that a script works out: use a token or a .t-… class`
		end
		if why then
			report((at :: any) :: number, why)
		end
	end
	for at, property, value in text:gmatch("()setProperty%(%s*[\"'`]([%w-]+)[\"'`]%s*,%s*[\"'`]([^\"'`]*)") do
		local why = fault(property :: string, value :: string, isKit, own)
		if why then
			report((at :: any) :: number, why)
		end
	end
	-- A colour kept in a script for later: a whole string that is one.
	for at in text:gmatch("()[\"'`]#%x%x%x%x*[\"'`]") do
		report((at :: any) :: number, COLOUR)
	end

	-- A name nobody gives a value draws nothing, and says nothing.
	local mentioned: { [string]: boolean } = {}
	for name in text:gmatch("[\"'`](%-%-%a[%w-]*)[\"'`]") do
		mentioned[name] = true
	end
	for at, name in text:gmatch("()var%((%-%-%a[%w-]*)%)") do
		local key = name :: string
		-- `var(--rarity-' + id` is cut before it gets here.
		if not (TOKEN_NAMES[key] or SHARED_NAMES[key] or own[key] or mentioned[key]) then
			report((at :: any) :: number, `{key} is nobody's: no token, no knob and nothing of this page`)
		end
	end
	if isKit then
		return problems
	end

	for at, tag in text:gmatch("()(<link[^>]*>)") do
		local href = (tag :: string):match("href=[\"']([^\"']*)") or ""
		if
			(tag :: string):find("stylesheet", 1, true) and not table.find(SHARED, (href:gsub("^%.%./", "ui-mockups/")))
		then
			report((at :: any) :: number, `{href}: a page links reliquia.css and kit.css, and no other stylesheet`)
		end
	end
	for at, source in text:gmatch("()<script[^>]-src=[\"']([^\"']*)") do
		if not table.find(SHARED, ((source :: string):gsub("^%.%./", "ui-mockups/"))) then
			report((at :: any) :: number, `{source}: a page loads the shared scripts, and no other`)
		end
	end

	-- A component's look is the kit's.
	local ownClasses: { [string]: boolean } = {}
	for script in text:gmatch("<script[^>]*>(.-)</script>") do
		selected(script, false, ownClasses)
	end
	for _, sheet in sheets do
		local css = text:sub(sheet.from, sheet.to)
		selected(css, true, ownClasses)
		for at, selectors, body in css:gmatch("()([^{}]+)(%b{})") do
			local start = sheet.from + ((at :: any) :: number) - 1 + #((selectors :: string):match("^%s*") or "")
			for name in (selectors :: string):gmatch("%.(k%-[%w-]+)") do
				if not KIT_CLASSES[name] then
					report(start, `.{name} is not in kit.css: a k-… class is the kit's (design/kit.html)`)
				end
			end
			for _, selector in parts(selectors :: string) do
				local class = subject(selector):match("%.(k%-[%w-]+)")
				if class and not selector:find("::", 1, true) then
					for property, value in (body :: string):gmatch("([%a-][%w-]*)%s*:%s*([^;{}]+)") do
						if isLook(property, ((value :: string):gsub("%s+$", ""))) then
							report(
								start,
								`{property} of .{class}: a page lays a kit class out, and the kit says how it looks`
							)
						end
					end
				end
			end
		end
	end

	local from = 1
	while true do
		local _, open = text:find('%f[%w]class="', from)
		if not open then
			break
		end
		for _, class in classWords(text, open + 1) do
			local name = class.word
			if name:match("^k%-") and not KIT_CLASSES[name] then
				report(class.at, `.{name} is not in kit.css: a k-… class is the kit's (design/kit.html)`)
			elseif not (SHARED_CLASSES[name] or ownClasses[name]) then
				report(class.at, `.{name} has no rule: not in the kit, and not in this page`)
			end
		end
		from = open + 1
	end

	-- `data-m`, which tools/measure.sh pairs with an instance. The specimens of the kit are not a screen.
	if path ~= `{Designs.PAGES}/kit.html` then
		for at, name in text:gmatch('()data%-m="([%a_][%w_]*)"') do
			if not namesInLuau()[name :: string] then
				report((at :: any) :: number, `data-m="{name}" names no instance of the Luau`)
			end
		end
	end
	-- Two in one section that is written out. What a script joins, the stage checks when it measures.
	local markup = text:gsub("<script.->.-</script>", blank)
	for at, section in markup:gmatch("()(<section.-</section>)") do
		local names: { [string]: boolean } = {}
		for offset, name in (section :: string):gmatch('()data%-m="([^"]*)"') do
			if names[name :: string] then
				report(((at :: any) :: number) + ((offset :: any) :: number), `data-m="{name}" twice in one section`)
			end
			names[name :: string] = true
		end
	end
	return problems
end

return Designs
