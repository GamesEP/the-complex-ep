--!strict
--[[
	Writes the UI tokens the game and the HTML designs share, from the one file that defines them
	(docs/ui-design-system.md, "Designing a screen").

	  lune run scripts/build-ui-tokens.luau           # `make ui-tokens`: rewrite the outputs
	  lune run scripts/build-ui-tokens.luau --check   # `make ui-tokens-check`: fail on drift

	Reads `ui-mockups/tokens.json` and writes the block between the `<ui-tokens>` markers of
	`src/client/ui/theme/Palette.luau`, the whole of `ui-mockups/shared/tokens.css`, and the few that code
	which cannot read `Palette` draws with: the loading curtain's in `src/first/Tokens.luau`, as it runs before
	`Palette` has replicated, and the enemies' health bar's in `src/shared/core/BarColors.luau`, as the server builds it. A
	colour, a text size or a layer changed in only one of them is a design the game does not match.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local SOURCE = "ui-mockups/tokens.json"
local LUAU_OUT = "src/client/ui/theme/Palette.luau"
local CSS_OUT = "ui-mockups/shared/tokens.css"
local FIRST_OUT = "src/first/Tokens.luau"
local BARS_OUT = "src/shared/core/BarColors.luau"
local OPEN = "-- <ui-tokens>"
local CLOSE = "-- </ui-tokens>"

local text = fs.readFile(SOURCE)
local tokens = serde.decode("json", text)

-- JSON objects have no order once decoded, and the order the file is written in is the one a
-- reader of either output expects. So the keys are sorted by where they sit in the text.
local function ordered(section: string): { string }
	local _, sectionAt = text:find(`"{section}"%s*:`)
	assert(sectionAt, `{SOURCE} has no "{section}"`)
	local keys = {}
	local at = {}
	for key in tokens[section] do
		if key ~= "$comment" then
			local found = text:find(`"{key}"%s*:`, sectionAt)
			assert(found, `{section}.{key} not found in the text of {SOURCE}`)
			at[key] = found
			table.insert(keys, key)
		end
	end
	table.sort(keys, function(a, b)
		return at[a] < at[b]
	end)
	return keys
end

local function rgb(hex: string): (number, number, number)
	local r, g, b = hex:match("^#(%x%x)(%x%x)(%x%x)$")
	assert(r and g and b, `not a colour: {hex}`)
	return tonumber(r, 16) :: number, tonumber(g, 16) :: number, tonumber(b, 16) :: number
end

local function kebab(name: string): string
	return (name:lower():gsub("_", "-"))
end

local function number(value: number): string
	return (string.format("%.4f", value):gsub("0+$", ""):gsub("%.$", ""))
end

--=============================================================================
-- Luau
--=============================================================================

local function luauBlock(): string
	local lines = {
		`{OPEN} Generated from {SOURCE} by \`make ui-tokens\`. Do not edit between the markers.`,
	}
	local function add(line: string)
		table.insert(lines, line)
	end

	for _, name in ordered("color") do
		local hex = tokens.color[name]
		local r, g, b = rgb(hex)
		add(`Theme.{name} = Color3.fromRGB({r}, {g}, {b}) -- {hex:lower()}`)
	end
	add("")
	for _, name in ordered("colorAlias") do
		add(`Theme.{name} = Theme.{tokens.colorAlias[name]}`)
	end
	add("")
	for _, name in ordered("font") do
		add(`Theme.{name} = Enum.Font.{tokens.font[name].roblox}`)
	end
	for _, name in ordered("fontAlias") do
		add(`Theme.{name} = Theme.{tokens.fontAlias[name]}`)
	end
	add("")
	add("-- Design units against Config.UI_REFERENCE, like every other offset under a Scaled.Frame.")
	for _, name in ordered("size") do
		add(`Theme.{name} = {number(tokens.size[name])}`)
	end

	local function flat(section: string, constant: string)
		add("")
		add(`Theme.{constant} = \{`)
		for _, name in ordered(section) do
			add(`\t{name} = {number(tokens[section][name])},`)
		end
		add("}")
	end
	flat("space", "SPACE")

	add("")
	add(
		"-- A text role: its font, its size on a wide screen and on a compact or touch one, and how tall a line of each is."
	)
	add("Theme.TYPE = {")
	for _, name in ordered("type") do
		local role = tokens.type[name]
		add(`\t{name} = \{`)
		add(`\t\tfont = Theme.{role.font},`)
		add(`\t\twide = {role.wide},`)
		add(`\t\tcompact = {role.compact},`)
		add(`\t\twideLine = {role.wideLine},`)
		add(`\t\tcompactLine = {role.compactLine},`)
		add("\t},")
	end
	add("}")

	add("")
	add("-- Heights and hit areas: with a pointer, and on touch.")
	add("Theme.CONTROL = {")
	for _, name in ordered("control") do
		local control = tokens.control[name]
		add(`\t{name} = \{ pointer = {control.pointer}, touch = {control.touch} },`)
	end
	add("}")

	flat("icon", "ICON")
	flat("bar", "BAR")
	flat("opacity", "OPACITY")
	flat("motion", "MOTION")
	flat("layer", "LAYER")
	add(CLOSE)
	return table.concat(lines, "\n")
end

local function luauFile(): string
	local current = fs.readFile(LUAU_OUT)
	local first = current:find(OPEN, 1, true)
	local _, last = current:find(CLOSE, 1, true)
	assert(first and last, `{LUAU_OUT} has lost its {OPEN} ... {CLOSE} markers`)
	return current:sub(1, first - 1) .. luauBlock() .. current:sub(last + 1)
end

--=============================================================================
-- ReplicatedFirst
--=============================================================================

-- What `src/first/Curtain.luau` reads. It has no UIScale, so a role there has one size on every screen.
local FIRST = {
	color = { "INK", "BLOOD_BRIGHT", "GOLD_OLD", "PARCHMENT" },
	type = { "CURTAIN", "DATA" },
	space = { "XXS", "S", "M" },
	layer = { "CURTAIN" },
}

local function firstFile(): string
	local lines = {
		"--!strict",
		`-- Generated from {SOURCE} by \`make ui-tokens\`. Do not edit. The few tokens the curtain draws with, under`,
		"-- the names they have in `client/ui/theme/Palette`, which has not replicated when it goes up.",
		"return table.freeze({",
	}
	for _, name in FIRST.color do
		local r, g, b = rgb(tokens.color[name])
		table.insert(lines, `\t{name} = Color3.fromRGB({r}, {g}, {b}),`)
	end
	for _, name in FIRST.type do
		local role = tokens.type[name]
		local font = tokens.font[role.font].roblox
		assert(role.wide == role.compact, `{name}: the curtain does not know how large the screen is`)
		table.insert(lines, `\t{name} = \{ font = Enum.Font.{font}, size = {role.wide}, line = {role.wideLine} },`)
	end
	for _, section in { "space", "layer" } do
		local entries = {}
		for _, name in FIRST[section] do
			table.insert(entries, `{name} = {number(tokens[section][name])}`)
		end
		table.insert(lines, `\t{section:upper()} = \{ {table.concat(entries, ", ")} },`)
	end
	table.insert(lines, "})")
	return table.concat(lines, "\n") .. "\n"
end

--=============================================================================
-- The server
--=============================================================================

-- What each colour of a bar over an enemy is, by what it does there.
local BARS = { { "TRACK", "INK" }, { "ENEMY", "DANGER" } }

local function barsFile(): string
	local lines = {
		"--!strict",
		`-- Generated from {SOURCE} by \`make ui-tokens\`. Do not edit. The colours of the bar the server builds over an`,
		"-- enemy, which the client's `EnemyMarkers` finishes: one it never reaches still has them.",
		"return table.freeze({",
	}
	for _, entry in BARS do
		local r, g, b = rgb(tokens.color[entry[2]])
		table.insert(lines, `\t{entry[1]} = Color3.fromRGB({r}, {g}, {b}), -- {entry[2]}`)
	end
	table.insert(lines, "})")
	return table.concat(lines, "\n") .. "\n"
end

--=============================================================================
-- CSS
--=============================================================================

local function cssFile(): string
	local lines = {
		`/* Generated from {SOURCE} by \`make ui-tokens\`. Do not edit. */`,
		":root {",
	}
	local function add(line: string)
		table.insert(lines, line)
	end

	for _, name in ordered("color") do
		add(`  --{kebab(name)}: {tokens.color[name]:lower()};`)
	end
	for _, name in ordered("colorAlias") do
		add(`  --{kebab(name)}: var(--{kebab(tokens.colorAlias[name])});`)
	end
	local function fontVar(name: string): string
		return `--font-{kebab((name:gsub("_FONT$", "")))}`
	end
	for _, name in ordered("font") do
		add(`  {fontVar(name)}: {tokens.font[name].css};`)
	end
	for _, name in ordered("fontAlias") do
		add(`  {fontVar(name)}: var({fontVar(tokens.fontAlias[name])});`)
	end
	for _, name in ordered("size") do
		add(`  --{kebab(name)}: {number(tokens.size[name])}px;`)
	end
	for _, name in ordered("space") do
		add(`  --space-{kebab(name)}: {number(tokens.space[name])}px;`)
	end
	for _, name in ordered("type") do
		add(`  --type-{kebab(name)}: {tokens.type[name].wide}px;`)
		add(`  --leading-{kebab(name)}: {tokens.type[name].wideLine}px;`)
	end
	for _, name in ordered("control") do
		add(`  --control-{kebab(name)}: {tokens.control[name].pointer}px;`)
	end
	for _, name in ordered("icon") do
		add(`  --icon-{kebab(name)}: {number(tokens.icon[name])}px;`)
	end
	for _, name in ordered("bar") do
		add(`  --bar-{kebab(name)}: {number(tokens.bar[name])}px;`)
	end
	for _, name in ordered("opacity") do
		add(`  --opacity-{kebab(name)}: {number(tokens.opacity[name] * 100)}%;`)
	end
	for _, name in ordered("motion") do
		add(`  --motion-{kebab(name)}: {number(tokens.motion[name])}s;`)
	end
	for _, name in ordered("layer") do
		add(`  --layer-{kebab(name)}: {number(tokens.layer[name])};`)
	end
	add("}")

	add("")
	add("/* A compact or a touch screen: a unit is fewer real pixels, so the small roles grow. */")
	add("body.is-compact, body.is-touch {")
	for _, name in ordered("type") do
		local role = tokens.type[name]
		if role.compact ~= role.wide then
			add(`  --type-{kebab(name)}: {role.compact}px;`)
			add(`  --leading-{kebab(name)}: {role.compactLine}px;`)
		end
	end
	add("}")
	add("/* What is in the world is in real pixels on every screen, and has the wide sizes there too. */")
	add("body .t-pixels {")
	for _, name in ordered("type") do
		local role = tokens.type[name]
		if role.compact ~= role.wide then
			add(`  --type-{kebab(name)}: {role.wide}px;`)
			add(`  --leading-{kebab(name)}: {role.wideLine}px;`)
		end
	end
	add("}")
	add("body.is-compact { --margin: var(--margin-compact); }")
	add("body.is-touch {")
	for _, name in ordered("control") do
		local control = tokens.control[name]
		if control.touch ~= control.pointer then
			add(`  --control-{kebab(name)}: {control.touch}px;`)
		end
	end
	add("}")

	add("")
	add("/* Text roles: a screen picks one of these, never a font or a size. */")
	for _, name in ordered("type") do
		local role = tokens.type[name]
		local font = tokens.font[role.font]
		add(
			`.t-{kebab(name)} \{ font: {font.weight} var(--type-{kebab(name)}) / var(--leading-{kebab(name)}) var({fontVar(
				role.font
			)}); }`
		)
	end
	return table.concat(lines, "\n") .. "\n"
end

--=============================================================================
-- Write or check
--=============================================================================

local outputs = {
	{ path = LUAU_OUT, content = luauFile() },
	{ path = CSS_OUT, content = cssFile() },
	{ path = FIRST_OUT, content = firstFile() },
	{ path = BARS_OUT, content = barsFile() },
}

if process.args[1] == "--check" then
	local stale = {}
	for _, output in outputs do
		if not fs.isFile(output.path) or fs.readFile(output.path) ~= output.content then
			table.insert(stale, output.path)
		end
	end
	if #stale > 0 then
		stdio.ewrite(`error: out of step with {SOURCE}: {table.concat(stale, ", ")}\n`)
		stdio.ewrite("       edit the tokens file and run `make ui-tokens`; never edit the outputs.\n")
		process.exit(1)
	end
	print(`OK — UI tokens match {SOURCE}.`)
else
	for _, output in outputs do
		fs.writeFile(output.path, output.content)
		print(`wrote {output.path}`)
	end
end
