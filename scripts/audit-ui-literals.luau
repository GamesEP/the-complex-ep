--!strict
--[[
	Counts what a screen writes by hand that a token or a `ui/kit` component should carry
	(docs/ui-design-system.md, "What the checks count").

	  lune run scripts/audit-ui-literals.luau               # `make ui-audit`: each one, and the waivers
	  lune run scripts/audit-ui-literals.luau --check       # fail when a file is over its baseline
	  lune run scripts/audit-ui-literals.luau --update      # lower the baseline to what is there now
	  lune run scripts/audit-ui-literals.luau --rebaseline  # rewrite it, up too: only when a rule changed
	  lune run scripts/audit-ui-literals.luau --selftest    # each rule against code it must and must not flag

	A colour, a font, a text size, a corner radius, a stroke width, a layer, an opacity, a gap or a
	duration written as a literal in a screen is a design the HTML page cannot show. A line that is none
	of those ends with `-- ui-audit: ok <why>`; the report lists every one. The baseline
	(`scripts/ui-literal-baseline.json`) holds what is left and only goes down.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Baseline = require("./lib/ui-baseline")
local Literals = require("./lib/ui-literals")

local BASELINE = "scripts/ui-literal-baseline.json"

-- Screens, the curtain included. The theme, the kit and the curtain's generated tokens are where the
-- literals belong; they are read for the helpers a screen calls.
local ROOTS = { "src/client/ui", "src/first" }
local SKIPPED = { "src/client/ui/theme/", "src/client/ui/kit/", "src/first/Tokens.luau" }
-- Here a file counts when it is in a `ui/` folder or makes interface itself.
local SEARCHED = { "src/client" }

-- These draw through `WorldMarker` or `Kit` and make no instance of their own.
local DRAWN_ELSEWHERE = {
	"src/client/features/enemies/EnemyAnimator/EnemyMarkers.luau",
	"src/client/features/revive/ReviveVisuals.luau",
	"src/client/features/hub/HubZones.luau",
}

-- A picture made of frames: the numbers of these rules are its drawing.
type Picture = { rules: { string }, why: string }
local PICTURES: { [string]: Picture } = {
	["src/client/core/GroundSigilFallback.luau"] = {
		rules = { "radius", "stroke" },
		why = "a sigil on the ground, in the units of its own 512 canvas",
	},
	["src/client/ui/GothicCursor.luau"] = {
		rules = { "layer" },
		why = "the order of the dagger's pieces, alone in their ScreenGui",
	},
}

local function startsWith(path: string, prefix: string): boolean
	return path:sub(1, #prefix) == prefix
end

local function walk(dir: string, into: { string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			walk(path, into)
		elseif path:match("%.luau$") then
			table.insert(into, path)
		end
	end
end

local function isIn(path: string, prefixes: { string }): boolean
	for _, prefix in prefixes do
		if startsWith(path, prefix) then
			return true
		end
	end
	return false
end

local function readSources(): { Literals.Source }
	local paths: { string } = {}
	for _, root in SEARCHED do
		walk(root, paths)
	end
	walk("src/first", paths)
	local sources: { Literals.Source } = {}
	for _, path in paths do
		local text = fs.readFile(path)
		local isScreen = not isIn(path, SKIPPED)
			and (
				isIn(path, ROOTS)
				or path:find("/ui/", 1, true) ~= nil
				or table.find(DRAWN_ELSEWHERE, path) ~= nil
				or Literals.drawsInterface(text)
			)
		if isScreen or isIn(path, SKIPPED) then
			table.insert(sources, { path = path, text = text, isScreen = isScreen })
		end
	end
	return sources
end

--=============================================================================
-- Self test
--=============================================================================

type Case = { rule: string, flagged: { string }, clean: { string } }

local CASES: { Case } = {
	{
		rule = "colour",
		flagged = {
			"local RED = Color3.fromRGB(200, 0, 0)",
			'item.BackgroundColor3 = Color3.fromHex("#fff")',
			"item.BackgroundColor3 = Color3\n\t.new(1, 0, 0)",
			'item.BackgroundColor3 = BrickColor.new("Really red").Color',
			"local make = Color3",
			"item.BackgroundColor3 = Theme.PANEL:Lerp(Theme.TEXT, 0.35)",
			"local SHARE = 0.35\nitem.BackgroundColor3 = Theme.PANEL:Lerp(Theme.TEXT, SHARE)",
			"label.Text = '<font color=\"#ff0000\">x</font>'",
		},
		clean = {
			"item.BackgroundColor3 = Theme.DANGER",
			"item.BackgroundColor3 = Theme.PANEL:Lerp(Theme.TEXT, Theme.OPACITY.HOVER)",
			"local function paint(color: Color3?, tones: { [string]: Color3 }): Color3 return color end",
			"part.CFrame = part.CFrame:Lerp(goal, 0.35)",
			"-- it was Color3.fromRGB(1, 2, 3)",
			'local id = "#12"',
		},
	},
	{
		rule = "font",
		flagged = {
			"label.Font = Enum.Font.Gotham",
			'label.Font = "Gotham"',
			"label.FontFace = Font.new(id, Enum.FontWeight.Bold)",
			'label.FontFace = Font.fromName("Balthazar")',
			"local WEIGHT = Enum.FontWeight.Bold",
			'label.Font = Enum["Font"].Gotham',
		},
		clean = {
			"label.Font = Theme.DATA_FONT",
			"label.Font = Theme.TYPE[role].font",
			'label.Font = if kind == "data" then Theme.DATA_FONT else Theme.BODY_FONT',
		},
	},
	{
		rule = "text size",
		flagged = {
			"label.TextSize = 14",
			"label.TextSize =\n\t14",
			"local SIZE = 14\nlabel.TextSize = SIZE",
			"local size\nif small then\n\tsize = 12\nelse\n\tsize = Theme.TYPE.BODY.wide\nend\nlabel.TextSize = size",
			"local SIZES = { title = 18 }\nlabel.TextSize = SIZES.title",
			"local M = {}\nM.SIZE = 18\nlabel.TextSize = M.SIZE",
			"local function sizeOf() return 14 end\nlabel.TextSize = sizeOf()",
			"local function grow(n) return n * scale end\nlabel.TextSize = grow(14)",
			"local function line(text, size)\n\tlabel.TextSize = size\nend\nline('a', 14)",
			"local function line(size)\n\tlabel.TextSize = size\nend\nlocal function head(size)\n\tline(size)\nend\nhead(14)",
			"create('TextLabel', { TextSize = if compact then 14 else Theme.TYPE.BODY.wide })",
			"create(Kit.Emblem, { size = 18 })",
			"local BIG = 18\ncreate(Kit.Emblem, { size = BIG })",
			"create('TextLabel', { ['TextSize'] = 14 })",
			"label.TextScaled = true",
			"TextService:GetTextSize(words, 14, font, room)",
		},
		clean = {
			"label.TextSize = Theme.TYPE.BODY.wide",
			"local ROLE = Theme.TYPE.LABEL\nlabel.TextSize = ROLE.wide",
			"label.TextSize = if count > 3 then Theme.TYPE.BODY.wide else Theme.TYPE.LABEL.wide",
			"label.TextSize = sizes[2]",
			"create(Kit.Stack, { size = UDim2.new(1, -8, 0, 40) })",
			"local SIZE = UDim2.fromOffset(240, 40)\ncreate(Kit.Stack, { size = SIZE })",
			"local size = 14\nlocal function of(size)\n\tlabel.TextSize = size\nend",
			"do\n\tlocal size = 14\nend\nlocal size = Theme.TYPE.BODY.wide\nlabel.TextSize = size",
			"export type Props = { size: number, TextSize: number }",
			"local columns = 3\nitem.Size = UDim2.fromScale(1 / columns, 1)",
		},
	},
	{
		rule = "radius",
		flagged = {
			"corner.CornerRadius = UDim.new(0, 6)",
			"corner.CornerRadius = UDim.new(0.5, 0)",
			"local ROUND = UDim.new(0, 6)\ncorner.CornerRadius = ROUND",
			"local function round(item, radius)\n\tcorner.CornerRadius = UDim.new(0, radius or Theme.CORNER)\nend\nround(item, 6)",
		},
		clean = {
			"corner.CornerRadius = UDim.new(0, Theme.CORNER)",
			"local function round(item, radius)\n\tcorner.CornerRadius = UDim.new(0, radius or Theme.CORNER)\nend\nround(item)",
		},
	},
	{
		rule = "stroke",
		flagged = {
			"line.Thickness = 2",
			"frame.BorderSizePixel = 1",
			"function Marker.edge(item, color, thickness)\n\tline.Thickness = thickness\nend\nMarker.edge(item, tone, 2)",
		},
		clean = {
			"line.Thickness = Theme.STROKE",
			"frame.BorderSizePixel = 0",
			"frame.ScrollBarThickness = 6",
		},
	},
	{
		rule = "layer",
		flagged = {
			"gui.DisplayOrder = 40",
			"local DISPLAY_ORDER = 40\nmount({ displayOrder = DISPLAY_ORDER })",
			"gui.DisplayOrder = Theme.LAYER.HUD + 1",
			"frame.ZIndex = 5",
			"create(Kit.Panel, { zIndex = 100 })",
		},
		clean = {
			"gui.DisplayOrder = Theme.LAYER.HUD",
			"frame.ZIndex = 0",
			"frame.ZIndex = zIndex + 1",
			"frame.ZIndex = Kit.useLayer(1)",
			"create(Kit.Panel, { zIndex = 2 })",
		},
	},
	{
		rule = "opacity",
		flagged = {
			"frame.BackgroundTransparency = 0.25",
			"local DIM = 0.4\nframe.BackgroundTransparency = 1 - DIM",
			"frame.BackgroundTransparency = value:map(function(v)\n\treturn 1 - v * 0.6\nend)",
			"stroke.Transparency = 0.5",
		},
		clean = {
			"frame.BackgroundTransparency = 1",
			"frame.BackgroundTransparency = 1 - Theme.OPACITY.PLATE",
			"frame.Visible = value:map(function(v)\n\treturn v > 0.01\nend)",
			"fade.Transparency = NumberSequence.new(0.4, 1)",
		},
	},
	{
		rule = "spacing",
		flagged = {
			"list.Padding = UDim.new(0, 6)",
			"create(Kit.Stack, { gap = 10 })",
			"create(Kit.Stack, { gap = Theme.SPACE.S + 3 })",
			"local function pad(amount)\n\tinset.PaddingLeft = UDim.new(0, amount)\nend\npad(12)",
		},
		clean = {
			"list.Padding = UDim.new(0, Theme.SPACE.S)",
			"create(Kit.Stack, { gap = 0 })",
			"create(Kit.Stack, { gap = Theme.SPACE.S / 2 })",
			"item.Position = UDim2.fromOffset(12, 7)",
			"local beside = Theme.SPACE.S + 32",
		},
	},
	{
		rule = "motion",
		flagged = { "TweenService:Create(item, TweenInfo.new(0.25), goal)" },
		clean = { "TweenService:Create(item, TweenInfo.new(Theme.MOTION.FAST), goal)", "task.wait(0.25)" },
	},
}

local function selfTest()
	local failures: { string } = {}
	local function found(code: string): { Literals.Finding }
		return Literals.scan({ { path = "src/client/features/x/ui/Screen.luau", text = code, isScreen = true } }).findings
	end
	local ran = 0
	for _, case in CASES do
		for _, code in case.flagged do
			ran += 1
			local isFlagged = false
			for _, finding in found(code) do
				isFlagged = isFlagged or finding.rule == case.rule
			end
			if not isFlagged then
				table.insert(failures, `{case.rule}: not flagged:\n{code}`)
			end
		end
		for _, code in case.clean do
			ran += 1
			for _, finding in found(code) do
				table.insert(failures, `{finding.rule}: flagged and should not be:\n{code}`)
			end
		end
	end

	local function expect(isTrue: boolean, what: string)
		ran += 1
		if not isTrue then
			table.insert(failures, what)
		end
	end
	local waived = found("label.TextSize = 14 -- ui-audit: ok a fixture")[1]
	expect(waived ~= nil and waived.waiver == "a fixture", "a waiver with a reason waives its line")
	local bare = found("label.TextSize = 14 -- ui-audit: ok")[1]
	expect(bare ~= nil and bare.waiver == nil, "a waiver without a reason waives nothing")
	local far = found("local SIZE = 14\nlabel.TextSize = SIZE -- ui-audit: ok a fixture")[1]
	expect(far ~= nil and far.waiver ~= nil, "a waiver works where the constant is used")
	expect(Literals.drawsInterface('Instance.new("TextLabel")'), "a file that makes a label is a screen")
	expect(
		not Literals.drawsInterface('local gui: ScreenGui = Curtain.build("Frame")'),
		"one that is handed a gui is not"
	)

	for _, failure in failures do
		print(`FAIL  {failure}\n`)
	end
	if #failures > 0 then
		process.exit(1)
	end
	print(`OK — {ran} UI literal fixture(s).`)
end

--=============================================================================
-- Command line
--=============================================================================

local mode = process.args[1]
if mode and not table.find({ "--check", "--update", "--rebaseline", "--selftest" }, mode) then
	print(`error: unknown argument "{mode}"`)
	process.exit(1)
end
if mode == "--selftest" then
	selfTest()
	return
end

local report = Literals.scan(readSources())
local counts: Baseline.Counts = {}
local kinds: { [string]: number } = {}
local byFile: { [string]: { string } } = {}
local waived: { string } = {}
local total = 0
for _, finding in report.findings do
	local picture = PICTURES[finding.path]
	if picture and table.find(picture.rules, finding.rule) then
		continue
	elseif finding.waiver then
		table.insert(waived, `{finding.path}:{finding.line}: {finding.rule}: {finding.waiver}`)
		continue
	end
	total += 1
	counts[finding.path] = (counts[finding.path] or 0) + 1
	kinds[finding.rule] = (kinds[finding.rule] or 0) + 1
	byFile[finding.path] = byFile[finding.path] or {}
	table.insert(byFile[finding.path], string.format("  %4d  %-9s  %s", finding.line, finding.rule, finding.text))
end
local stale: { string } = {}
for _, waiver in report.waivers do
	if not waiver.used then
		local why = if waiver.reason == "" then "has no reason" else "waives nothing: delete it"
		table.insert(stale, `FAIL  {waiver.path}:{waiver.line}: this \`ui-audit: ok\` {why}`)
	end
end

local function show(path: string)
	print(path)
	for _, line in byFile[path] or {} do
		print(line)
	end
end

local function printWaivers()
	print(`{#waived} waived:`)
	for _, line in waived do
		print(`  {line}`)
	end
end

if mode == "--update" or mode == "--rebaseline" then
	local over = Baseline.update(BASELINE, counts, mode == "--rebaseline")
	if #over > 0 then
		for _, path in over do
			show(path)
		end
		print("\nNot updated: the baseline only goes down. Remove the new literals first.")
		process.exit(1)
	end
	print(`Baseline written: {total} literal(s) in {#Baseline.sortedKeys(counts)} file(s).`)
	return
end

if mode == "--check" then
	local before = Baseline.read(BASELINE)
	local over, under = Baseline.compare(before, counts)
	for _, line in stale do
		print(line)
	end
	for _, path in over do
		print(`FAIL  {counts[path]} literal(s), the baseline is {before[path] or 0}:`)
		show(path)
	end
	if #over > 0 then
		print("\nA literal was added to a screen. Use a token (`Theme.*`) or a `ui/kit` component;")
		print('the baseline only goes down. docs/ui-design-system.md, "What the checks count".')
	elseif under > 0 then
		print(`{under} file(s) are under their baseline: run \`make ui-audit-update\` to lower it.`)
	end
	if #over > 0 or under > 0 or #stale > 0 then
		process.exit(1)
	end
	print(`OK — {total} UI literal(s) left in {#Baseline.sortedKeys(counts)} file(s), none above {BASELINE}.`)
	printWaivers()
	return
end

for _, path in Baseline.sortedKeys(byFile) do
	show(path)
end
local parts = {}
for _, kind in Baseline.sortedKeys(kinds) do
	table.insert(parts, `{kinds[kind]} {kind}`)
end
print(`\n{total} literal(s) in {#Baseline.sortedKeys(counts)} file(s): {table.concat(parts, ", ")}.`)
printWaivers()
for _, line in stale do
	print(line)
end
print("Not counted, a picture made of frames:")
for _, path in Baseline.sortedKeys(PICTURES) do
	print(`  {path}: {table.concat(PICTURES[path].rules, ", ")}: {PICTURES[path].why}`)
end
