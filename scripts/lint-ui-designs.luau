--!strict
--[[
	Keeps the HTML designs inside what Roblox can draw and what the tokens name
	(docs/ui-design-system.md, "What the checks count").

	  lune run scripts/lint-ui-designs.luau                # `make ui-lint`: fail over the baseline
	  lune run scripts/lint-ui-designs.luau <file>…        # everything in those files, baseline aside
	  lune run scripts/lint-ui-designs.luau --all          # everything in every file, baseline aside
	  lune run scripts/lint-ui-designs.luau --update       # lower the baseline to what is there now
	  lune run scripts/lint-ui-designs.luau --rebaseline   # rewrite it, up too: only when a rule changed
	  lune run scripts/lint-ui-designs.luau --selftest     # each rule against what it must and must not flag

	Reads `ui-mockups/shared/kit.css` and every `ui-mockups/design/*.html`. A design that uses a blur, a
	colour of its own or a gap off the scale looks fine in a browser and cannot be built as drawn. It
	reads CSS in a stylesheet, in a `style` attribute and in what a script writes, by pattern: it catches
	slips, not somebody set on getting past it. `scripts/ui-lint-baseline.json` holds what the pages had
	when a rule was added, and only goes down.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Baseline = require("./lib/ui-baseline")
local Designs = require("./lib/ui-designs")

local BASELINE = "scripts/ui-lint-baseline.json"

--=============================================================================
-- Self test
--=============================================================================

local function page(css: string, body: string): string
	return `<style>\n{css}\n</style>\n<body>{body}</body>`
end

-- Every one is flagged with a reason that has these words, or is clean.
type Case = { why: string, flagged: { string }, clean: { string } }

local CASES: { Case } = {
	{
		why = "colour literal",
		flagged = {
			page(".a { color: #fff; }", ""),
			page(".a { background: RGB(0 0 0); }", ""),
			page(".a { border: var(--stroke) solid Red; }", ""),
			page(".a { background: ButtonFace; }", ""),
			page("", '<i style="--tone: gold"></i>'),
			page("", '<script>node.style.background = "#fff";</script>'),
		},
		clean = {
			page(".a { color: var(--text); background: color-mix(in srgb, var(--ink) 50%, transparent); }", ""),
			page("/* was #fff */", ""),
		},
	},
	{
		why = "text size of its own",
		flagged = {
			page(".a { font-size: 14px; }", ""),
			page(".a { --big: 14px; font-size: var(--big); }", ""),
			page("", '<i style="font-size: 14px"></i>'),
		},
		clean = { page(".a { font-size: var(--type-body); }", "") },
	},
	{
		why = "font of its own",
		flagged = {
			page('.a { font-family:"Arial"; }', ""),
			page(".a { font: 700 14px var(--font-data); }", ""),
			page("", "<font size=3>x</font>"),
		},
		clean = {
			page(".a { font: 700 var(--type-data) / var(--leading-data) var(--font-data); }", ""),
			page(".a { font-family: var(--font-data); }", ""),
		},
	},
	{
		why = "a script works out",
		flagged = {
			page("", "<script>html += '<i style=\"font-size:' + n + 'px\"></i>';</script>"),
			page("", "<script>node.style.fontSize = n + 'px';</script>"),
		},
		clean = { page("", "<script>node.style.width = n + 'px';</script>") },
	},
	{
		why = "weight",
		flagged = {
			page(".a { font-weight: 900; }", ""),
			page(".a { font: 400 var(--type-data) / var(--leading-data) var(--font-data); }", ""),
		},
		clean = {},
	},
	{
		why = "line height of its own",
		flagged = {
			page(".a { line-height: 1.4; }", ""),
			page(".a { font: 700 var(--type-data) / 1.15 var(--font-data); }", ""),
		},
		clean = { page(".a { line-height: var(--leading-body); }", "") },
	},
	{
		why = "radius of its own",
		flagged = { page(".a { border-radius: 6px; }", ""), page(".a { border-top-left-radius: 6px; }", "") },
		clean = { page(".a { border-radius: var(--corner); }", "") },
	},
	{
		why = "stroke of its own",
		flagged = {
			page(".a { box-shadow: 0 0 0 2px var(--ink); }", ""),
			page(".a { border: 2px solid var(--ink); }", ""),
			page(".a { border-width: thin; }", ""),
			page(".a { --line: 2px; box-shadow: 0 0 0 var(--line) var(--ink); }", ""),
			page(".a { -webkit-text-stroke: 1px var(--ink); }", ""),
		},
		clean = {
			page(".a { box-shadow: 0 0 0 var(--stroke) var(--ink); border: 0; }", ""),
			page(".a { box-shadow: inset 0 calc(var(--hairline) * -1) 0 0 var(--ink); outline-offset: 3px; }", ""),
		},
	},
	{
		why = "off the spacing scale",
		flagged = {
			page(".a { gap: 10px; }", ""),
			page(".a { --gap: 13px; gap: var(--gap); }", ""),
			page(".a { padding: 0 calc(var(--space-s) + 3px); }", ""),
		},
		clean = {
			page(".a { --gap: var(--space-s); gap: var(--gap); margin: 0 !important; }", ""),
			page(".a { width: 240px; top: calc(var(--inset) + 72px); }", ""),
		},
	},
	{
		why = "a length is in px",
		flagged = { page(".a { width: 20em; }", ""), page(".a { height: calc(50vh - 8px); }", "") },
		clean = { page(".a { width: 50%; height: 20px; grid-template-columns: 1fr 2fr; }", "") },
	},
	{
		why = "tracking",
		flagged = { page(".a { letter-spacing: .1px; }", "") },
		clean = { page(".a { letter-spacing: normal; }", "") },
	},
	{
		why = "in its plane",
		flagged = { page(".a { transform: rotateX(20deg); }", ""), page(".a { transform: translate3d(0, 0, 0); }", "") },
		clean = { page(".a { transform: translate(-50%, 0) rotate(45deg) scale(2); }", "") },
	},
	{
		why = "runs once",
		flagged = { page(".a { background: repeating-linear-gradient(90deg, var(--ink), var(--steel)); }", "") },
		clean = { page(".a { background: linear-gradient(90deg, var(--ink), var(--steel)); }", "") },
	},
	{
		why = "an image",
		flagged = { page("", "<canvas></canvas>"), page('.a { background: URL("x.png"); }', "") },
		clean = {},
	},
	{
		why = "where this reads it",
		flagged = { page("", "<script>node.style.cssText = css;</script>") },
		clean = {},
	},
	{
		why = "stylesheet",
		flagged = { page('@import "mine.css";', ""), '<link rel="stylesheet" href="mine.css">' },
		clean = { '<link rel="stylesheet" href="../shared/kit.css">' },
	},
	{
		why = "a second <style>",
		flagged = { page("", "") .. "<style></style>" },
		clean = {},
	},
	{
		why = "shared scripts",
		flagged = { '<script src="https://x.test/a.js"></script>' },
		clean = { '<script src="../shared/kit.js" defer></script>' },
	},
	{
		why = "is nobody's",
		flagged = { page(".a { color: var(--dangr); }", "") },
		clean = {
			page(".a { width: var(--mine); }", '<script>node.style.setProperty("--mine", n + "px");</script>'),
			page(".a { top: var(--inset); color: var(--tone, var(--text)); }", ""),
		},
	},
	{
		why = "has no rule",
		flagged = {
			page("", '<i class="shoop"></i>'),
			page("", '<script>html += \'<i class="truncate\' + (on ? " shoop" : "") + \'"></i>\';</script>'),
		},
		clean = {
			page(".shop { width: 20px; }", '<i class="shop truncate"></i>'),
			page("", "<script>html += '<i class=\"truncate' + (on ? ' upper\">' : '\">') + say + \"</i>\";</script>"),
			page(
				"",
				'<script>html += \'<i class="truncate\' + (kind === "shoop" ? " upper" : cls) + \'"></i>\';</script>'
			),
		},
	},
	{
		why = "is not in kit.css",
		flagged = { page("", '<i class="k-buton"></i>'), page(".k-mine { width: 20px; }", "") },
		clean = { page("", '<i class="k-btn primary"></i>') },
	},
	{
		why = "how it looks",
		flagged = { page(".a > .k-row { background: var(--ink); }", "") },
		clean = {
			page(".a > .k-row { width: 50%; --tone: var(--ember); }", ""),
			page(".k-row > .a { background: var(--ink); }", ""),
			page(".a:not(.k-row) { background: var(--ink); }", ""),
		},
	},
	{
		why = "names no instance",
		flagged = { page("", '<i data-m="NobodyHasThisName"></i>') },
		clean = { page("", '<i data-m="DetailPane"></i>') },
	},
	{
		why = "twice in one section",
		flagged = { page("", '<section><i data-m="DetailPane"></i><i data-m="DetailPane"></i></section>') },
		clean = {
			page("", '<section><i data-m="DetailPane"></i></section><section><i data-m="DetailPane"></i></section>'),
		},
	},
}

local function selfTest()
	local failures: { string } = {}
	local ran = 0
	for _, case in CASES do
		for _, source in case.flagged do
			ran += 1
			local isFlagged = false
			for _, problem in Designs.check("fixture.html", source) do
				isFlagged = isFlagged or problem.why:find(case.why, 1, true) ~= nil
			end
			if not isFlagged then
				table.insert(failures, `"{case.why}": not flagged:\n{source}`)
			end
		end
		for _, source in case.clean do
			ran += 1
			for _, problem in Designs.check("fixture.html", source) do
				table.insert(failures, `flagged and should not be: {problem.why}\n{source}`)
			end
		end
	end
	for _, failure in failures do
		print(`FAIL  {failure}\n`)
	end
	if #failures > 0 then
		process.exit(1)
	end
	print(`OK — {ran} UI design fixture(s).`)
end

--=============================================================================
-- Command line
--=============================================================================

local mode: string? = nil
local files: { string } = {}
for _, arg in process.args do
	if arg:sub(1, 2) ~= "--" then
		table.insert(files, arg)
	elseif table.find({ "--all", "--update", "--rebaseline", "--selftest" }, arg) then
		mode = arg
	else
		print(`error: unknown argument "{arg}"`)
		process.exit(1)
	end
end
if mode == "--selftest" then
	selfTest()
	return
end

local isWhole = #files == 0
if isWhole then
	table.insert(files, Designs.KIT)
	for _, name in fs.readDir(Designs.PAGES) do
		if name:match("%.html$") then
			table.insert(files, `{Designs.PAGES}/{name}`)
		end
	end
elseif mode then
	print(`error: {mode} takes no files`)
	process.exit(1)
end
table.sort(files)

local counts: Baseline.Counts = {}
local found: { [string]: { Designs.Problem } } = {}
local total = 0
for _, path in files do
	local problems = Designs.check(path, fs.readFile(path))
	table.sort(problems, function(a: Designs.Problem, b: Designs.Problem): boolean
		return if a.line == b.line then a.why < b.why else a.line < b.line
	end)
	if #problems > 0 then
		counts[path] = #problems
		found[path] = problems
		total += #problems
	end
end

local function show(path: string)
	for _, problem in found[path] or {} do
		print(`{path}:{problem.line}: {problem.why}`)
	end
end

if mode == "--update" or mode == "--rebaseline" then
	local over = Baseline.update(BASELINE, counts, mode == "--rebaseline")
	for _, path in over do
		show(path)
	end
	if #over > 0 then
		print("\nNot updated: the baseline only goes down. Fix the new ones first.")
		process.exit(1)
	end
	print(`Baseline written: {total} thing(s) in {#Baseline.sortedKeys(counts)} file(s).`)
	return
end

if not isWhole or mode == "--all" then
	for _, path in Baseline.sortedKeys(counts) do
		show(path)
	end
	print(`\n{total} thing(s) in {#files} design file(s) that Roblox cannot draw or the tokens do not name.`)
	process.exit(if total > 0 then 1 else 0)
end

local over, under = Baseline.compare(Baseline.read(BASELINE), counts)
for _, path in over do
	show(path)
end
if #over > 0 then
	print(`\n{#over} file(s) have more that Roblox cannot draw or the tokens do not name than {BASELINE} allows.`)
elseif under > 0 then
	print(`{under} file(s) are under their baseline: run \`make ui-lint-update\` to lower it.`)
end
if #over > 0 or under > 0 then
	process.exit(1)
end
local left = if total > 0
	then `{total} thing(s) left from before a rule (\`--all\` lists them)`
	else "nothing left to fix"
print(`OK — {#files} design file(s) use only tokens and what Roblox can draw; {left}.`)
