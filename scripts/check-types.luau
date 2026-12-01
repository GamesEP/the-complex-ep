--!strict
--[[
	The type-error ratchet: `luau-lsp analyze` over `src`, with the `TypeError` count of every file
	compared against `scripts/type-baseline.json`.

	`make analyze` cannot gate — the tree has never been at zero, and a check that always fails
	stops being run. This one gates on *direction* instead: a file may not get worse, a file that
	is clean must stay clean, and a file that got better has its number lowered so it cannot drift
	back. See plans/structure-hardening.md (SH-03).

	  lune run scripts/check-types.luau               # fail if any file is above its baseline
	  lune run scripts/check-types.luau --update      # lower the baseline to today's counts
	  lune run scripts/check-types.luau --rebaseline  # rewrite it unconditionally (toolchain bump)

	Needs `make sourcemap` and `make lsp-defs` first, the same as `make analyze`.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local BASELINE = "scripts/type-baseline.json"
local SOURCEMAP = "sourcemap.json"
local DEFINITIONS = ".lsp/globalTypes.d.luau"

-- The exact invocation `make analyze` and `make globals` use. If those change, this changes with
-- them: a count taken under different flags is a different number, and the baseline means nothing.
local ANALYZE_ARGS = {
	"analyze",
	`--sourcemap={SOURCEMAP}`,
	`--definitions={DEFINITIONS}`,
	"--base-luaurc=.luaurc",
	"--platform=roblox",
	"src",
}

-- Only real type errors are ratcheted. Lints (`DeprecatedApi`, `ImplicitReturn`, …) are reported
-- by the same run but are style findings, and gating on them would make this a lint gate nobody
-- asked for.
local COUNTED_KIND = "TypeError"

--=============================================================================
-- Arguments
--=============================================================================

local mode: "check" | "update" | "rebaseline" = "check"
for _, arg in process.args do
	if arg == "--update" then
		mode = "update"
	elseif arg == "--rebaseline" then
		mode = "rebaseline"
	else
		print(`error: unknown argument "{arg}" — expected --update or --rebaseline`)
		process.exit(1)
	end
end

--=============================================================================
-- Prerequisites
--
-- Without a sourcemap luau-lsp cannot resolve a single `require`, and without the definitions it
-- knows none of Roblox's API — either way it still "succeeds", with hundreds of errors that have
-- nothing to do with the code. Refusing up front is the difference between a clear message and a
-- baseline comparison that blames every file in the tree.
--=============================================================================

local function requireFile(path: string, target: string)
	if not fs.isFile(path) then
		print(`error: {path} is missing — run 'make {target}' first`)
		process.exit(1)
	end
end

requireFile(SOURCEMAP, "sourcemap")
requireFile(DEFINITIONS, "lsp-defs")

--=============================================================================
-- Run and parse
--=============================================================================

-- luau-lsp names a file by absolute path, so it is made repo-relative before it becomes a key —
-- otherwise the baseline would only match on the machine that wrote it. Backslashes are folded
-- so a Windows run produces the same keys as Linux and CI.
local function normalise(path: string): string
	return (path:gsub("\\", "/"))
end

local root = normalise(process.cwd)
if root:sub(-1) ~= "/" then
	root ..= "/"
end

local function relative(path: string): string
	path = normalise(path)
	if path:sub(1, #root) == root then
		return path:sub(#root + 1)
	end
	return path
end

type Diagnostic = { line: number, col: number, message: string }

local result = process.exec("luau-lsp", ANALYZE_ARGS)
-- Diagnostics go to stdout and the [INFO]/[WARN] chatter to stderr, but which stream carries what
-- is not a contract — read both, the same as the `2>&1` in the Makefile.
local output = result.stdout .. "\n" .. result.stderr

local counts: { [string]: number } = {}
local diagnostics: { [string]: { Diagnostic } } = {}
local headers = 0

-- A diagnostic header is `<path> [game/…](line,col): Kind: message`, where the `[game/…]` part
-- is the DataModel path and is absent for a file the sourcemap does not place. A message can run
-- over several lines ("caused by:", the expected and actual types), and those continuation lines
-- never start with a path followed by `(line,col): Kind:`, so a header is matched as a whole
-- line rather than by "this line mentions a .luau file". Continuation lines are kept with the
-- header before them, because "Expected this to be" on its own tells nobody anything.
local current: Diagnostic? = nil
for rawLine in output:gmatch("[^\r\n]+") do
	local path, lineNo, colNo, kind, message = rawLine:match("^(.-%.luau?) %[[^%]]*%]%((%d+),(%d+)%): (%a+): ?(.*)$")
	if not path then
		path, lineNo, colNo, kind, message = rawLine:match("^(.-%.luau?)%((%d+),(%d+)%): (%a+): ?(.*)$")
	end
	if path and lineNo and colNo and kind and message then
		headers += 1
		current = nil
		if kind == COUNTED_KIND then
			local key = relative(path)
			local list = diagnostics[key] or {}
			diagnostics[key] = list
			local diagnostic = {
				line = tonumber(lineNo) :: number,
				col = tonumber(colNo) :: number,
				message = message,
			}
			table.insert(list, diagnostic)
			current = diagnostic
		end
	elseif rawLine:match("^%[%u+%] ") then
		-- luau-lsp's own [INFO]/[WARN] logging, never part of a diagnostic.
		current = nil
	elseif current then
		current.message ..= "\n" .. rawLine
	end
end

-- luau-lsp reports a site once per context it checked it in, and how many contexts that is depends
-- on the order the filesystem lists `src` — adding or deleting an unrelated file changes it. So a
-- file's count is its distinct sites (line, column, full message), never the raw repeats, or the
-- ratchet fails on a change that added no error at all.
for key, list in diagnostics do
	local seen: { [string]: boolean } = {}
	local distinct = 0
	for _, d in list do
		local site = `{d.line}:{d.col}:{d.message}`
		if not seen[site] then
			seen[site] = true
			distinct += 1
		end
	end
	counts[key] = distinct
end

-- luau-lsp exits non-zero whenever it finds anything, so the exit code alone means nothing. A
-- non-zero exit with not one diagnostic in the output, though, is the tool failing to run.
if not result.ok and headers == 0 then
	print("error: luau-lsp analyze failed without reporting any diagnostics:")
	print(output)
	process.exit(1)
end

local total = 0
for _, n in counts do
	total += n
end

--=============================================================================
-- Baseline
--=============================================================================

local function sortedKeys(t: { [string]: number }): { string }
	local keys = {}
	for key in t do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

-- Written by hand rather than through serde so the keys come out sorted, one per line: the diff
-- of this file is the review of a re-baseline, and a reshuffled object makes it unreadable.
local function writeBaseline(current: { [string]: number })
	local lines = {}
	for _, key in sortedKeys(current) do
		if current[key] > 0 then
			table.insert(lines, `\t{serde.encode("json", key)}: {current[key]}`)
		end
	end
	local body = if #lines == 0 then "{}\n" else "{\n" .. table.concat(lines, ",\n") .. "\n}\n"
	fs.writeFile(BASELINE, body)
end

if mode == "rebaseline" then
	writeBaseline(counts)
	print(`Rebaselined {BASELINE}: {total} type errors across {#sortedKeys(counts)} files.`)
	print("This is for a toolchain bump only — the diff of the baseline is the review.")
	return
end

if not fs.isFile(BASELINE) then
	print(`error: {BASELINE} is missing — run with --rebaseline to create it`)
	process.exit(1)
end

local baseline: { [string]: number } = serde.decode("json", fs.readFile(BASELINE))

--=============================================================================
-- Compare
--=============================================================================

local files: { [string]: boolean } = {}
for key in counts do
	files[key] = true
end
for key in baseline do
	files[key] = true
end
local ordered = {}
for key in files do
	table.insert(ordered, key)
end
table.sort(ordered)

local worse = 0
local better = 0
for _, key in ordered do
	local now = counts[key] or 0
	local allowed = baseline[key] or 0
	if now > allowed then
		worse += 1
		if allowed == 0 then
			print(`FAIL  {key}: {now} type error(s), and it is not in the baseline`)
		else
			print(`FAIL  {key}: {now} type errors, baseline allows {allowed}`)
		end
		-- Which of them is new cannot be known from counts alone, so the whole file's list is shown.
		-- luau-lsp reports a site once per context it checked it in, so repeats are folded.
		local shown: { [string]: boolean } = {}
		for _, d in diagnostics[key] or {} do
			local text = `{key}:{d.line}: {d.message}`
			if not shown[text] then
				shown[text] = true
				print("      " .. text:gsub("\n", "\n        "))
			end
		end
	elseif now < allowed then
		better += 1
		print(`lower {key}: {now} type error(s), baseline still says {allowed}`)
	end
end

if mode == "update" then
	if worse > 0 then
		print("")
		print(`error: {worse} file(s) went up — --update only lowers the baseline. Fix them first.`)
		process.exit(1)
	end
	writeBaseline(counts)
	print(`Updated {BASELINE}: {total} type errors across {#sortedKeys(counts)} files.`)
	return
end

print("")
if worse > 0 then
	print(`{worse} file(s) above the type-error baseline — fix the new errors; the baseline only goes down.`)
	process.exit(1)
end
if better > 0 then
	print(`{better} file(s) improved — run 'lune run scripts/check-types.luau --update' to lock that in.`)
end
print(`OK — {total} type errors, none above {BASELINE}.`)
