--!strict
--[[
	Every check that can run without Studio, in one place: the syntax sweep, and the `selfTest`
	of every pure module and every store, loaded out of `src/` under `scripts/lib/sandbox.luau`.

	One entry point rather than one script per check, so CI, the publish workflow and `make test`
	all call the same command and a new suite reaches all three by being added to SUITES below.

	**The rule for adding a suite: if it needs a service, it does not belong here** — and the
	sandbox enforces that rather than trusting it, by handing every service an object that errors
	with the member name that reached for it. See docs/testing.md.

	  lune run scripts/run-tests.luau            # everything
	  lune run scripts/run-tests.luau --only ui
	  lune run scripts/run-tests.luau --list
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local Sandbox = require("./lib/sandbox")
local CombatSim = require("./lib/combat-sim-harness")
local TextSuite = require("./lib/text-suite")

local LAYOUT_SOURCE = "src/client/ui/ScreenMetrics.luau"
local INPUT_MODE_SOURCE = "src/client/ui/InputMode.luau"
local VFX_BUDGET_SOURCE = "src/client/core/VfxBudget.luau"
local FEATURES_DIR = "src/client/features"
local CHARM_DIR = "Packages/_Index/littensy_charm@0.11.0/charm/src"
local SHARED_DIR = "src/shared"

-- Everything that ships to Roblox, plus the lune scripts themselves — a broken script is just
-- as annoying to discover at the point of use.
local SYNTAX_ROOTS = { "src", "scripts" }

--=============================================================================
-- Module loading
--
-- The self tests print their own "passed" line, which is this script's job to decide. Their
-- output is collected instead and shown only for a suite that fails, where a warn on the way
-- down is usually the interesting part.
--=============================================================================

local output: { string } = {}

local function collect(...)
	local parts = {}
	for i = 1, select("#", ...) do
		table.insert(parts, tostring((select(i, ...))))
	end
	table.insert(output, table.concat(parts, " "))
end

-- The trees are nested (core/, features/), so a stubbed module cannot be a flat name — it is a
-- *path*. A vnode stands in for an Instance at one spot in that tree: indexing it walks down,
-- `Parent` walks up, and `FindFirstAncestor("Shared")` jumps to the root, which covers every way
-- one module names another. `require` gets the vnode and turns its path back into a file.
--
-- The client tree is kept apart by its own field: a shared path and a client path resolve to
-- different files, and conflating them would let a module quietly load the wrong realm's copy.
local cnode
function cnode(cpath: string): any
	return setmetatable({ __cpath = cpath }, {
		__index = function(t: any, key: string): any
			if key == "WaitForChild" then
				return function(_self: any, name: string): any
					return cnode(if t.__cpath == "" then name else `{t.__cpath}/{name}`)
				end
			end
			return cnode(if t.__cpath == "" then key else `{t.__cpath}/{key}`)
		end,
	})
end

local function vnode(vpath: string): any
	return setmetatable({ __vpath = vpath }, {
		__index = function(t: any, key: string): any
			if key == "Parent" then
				return vnode((t.__vpath:gsub("/?[^/]*$", "")))
			end
			if key == "FindFirstAncestor" then
				return function(_self: any, name: string): any
					if name == "Shared" then
						return vnode("")
					end
					if name == "Client" then
						return cnode("")
					end
					error(`FindFirstAncestor({name}) is not stubbed offline`)
				end
			end
			if key == "WaitForChild" then
				return function(_self: any, name: string): any
					return vnode(if t.__vpath == "" then name else `{t.__vpath}/{name}`)
				end
			end
			return vnode(if t.__vpath == "" then key else `{t.__vpath}/{key}`)
		end,
	})
end

-- Loaded once each and memoised by path, the same as a real `require`.
local loaded: { [string]: any } = {}

local function shared(vpath: any): any
	if vpath == "charm" then
		error("charm resolves through requireStub, not shared()")
	end
	if type(vpath) == "table" then
		vpath = rawget(vpath, "__vpath") or error("required something that is not a shared module")
	end
	if type(vpath) ~= "string" then
		error(`the sandbox only resolves shared modules by path, got {typeof(vpath)}`)
	end
	if loaded[vpath] then
		return loaded[vpath]
	end

	-- Config is a folder merged by its own init, and `script[name]` is not something a vnode can
	-- answer, so the sandbox assembles it the same way the real init does.
	if vpath == "core/Config" then
		loaded[vpath] = Sandbox.config()
		return loaded[vpath]
	end

	local source = `{SHARED_DIR}/{vpath}.luau`
	if not fs.isFile(source) then
		error(`required {vpath}, which is not a module under {SHARED_DIR}`)
	end

	loaded[vpath] = Sandbox.run(source, {
		script = vnode(vpath),
		require = shared,
		print = collect,
		warn = collect,
	})
	if vpath == "core/Text" then
		-- In play a missing text is reported and drawn as its id; here it fails the suite.
		loaded[vpath].onMissing = error
	end
	return loaded[vpath]
end

-- Charm, loaded the way a store gets it. It reaches for nothing outside the Luau standard
-- library, so it needs no stubs of its own — which is the only reason the modules that hold
-- their state in an atom can be checked offline at all.
--
-- `strict` and `frozen` both default to `isStudio()`, and there is no `game` out here, so they
-- would be off. Turned on deliberately: they catch a yielding effect and an in-place mutation of
-- a table inside an atom, which are exactly the two failures that are hardest to reproduce by
-- pressing Play, and here they cost microseconds.
local charmModule: any = nil

local function charm(): any
	if charmModule then
		return charmModule
	end
	local system = Sandbox.run(`{CHARM_DIR}/system.luau`, { print = collect, warn = collect })
	charmModule = Sandbox.run(`{CHARM_DIR}/init.luau`, {
		require = function(): any
			return system
		end,
		print = collect,
		warn = collect,
	})
	charmModule.flags.strict = true
	charmModule.flags.frozen = true
	return charmModule
end

-- One ReplicatedStorage for every client module checked offline: Packages holds charm, and
-- anything else asked for is the Shared tree's root vnode, so `.core.Config` and its neighbours
-- resolve the same way they do in the game.
local function replicatedStorageStub(): any
	return {
		WaitForChild = function(_self: any, name: string): any
			if name == "Packages" then
				return { charm = "charm" }
			end
			return vnode("")
		end,
	}
end

-- Faults reported by whatever module is loaded under the current harness. A suite that wants to
-- assert "did this path report?" swaps the real Diagnostics — which fires a RemoteEvent and
-- cannot load here at all — for this.
local faults: { { area: string, code: string, detail: string, fields: any } } = {}

local function diagnosticsDouble(): any
	table.clear(faults)
	return {
		fault = function(area: string, code: string, detail: string, fields: any)
			table.insert(faults, { area = area, code = code, detail = detail, fields = fields })
		end,
		stats = function(): any
			return {}
		end,
	}
end

local function requireStub(who: string, diagnostics: any?): (any) -> any
	return function(target: any): any
		if target == "charm" then
			return charm()
		end
		if type(target) == "table" and rawget(target, "__vpath") then
			return shared(target)
		end
		if type(target) == "table" and rawget(target, "__cpath") then
			local cpath = rawget(target, "__cpath")
			if cpath == "core/Diagnostics" then
				return diagnostics or diagnosticsDouble()
			end
			error(`{who} required a client module the sandbox does not stub: {cpath}`)
		end
		error(`{who} required something the sandbox does not stub: {tostring(target)}`)
	end
end

-- ScreenMetrics is a client module and reaches further than a shared one: a viewport off the
-- camera and an input mode off UserInputService. None of that is on the pure path `metrics`
-- takes, so the services are the erroring stub — if `metrics` ever touches one, this fails with
-- the member that did it rather than quietly testing something else.
local function layoutModule(): any
	local stub = requireStub("ScreenMetrics")
	local env: { [string]: any }
	env = {
		script = { Parent = { InputMode = "InputMode" } },
		workspace = Sandbox.service("workspace"),
		game = {
			GetService = function(_self: any, name: string): any
				if name == "ReplicatedStorage" then
					return replicatedStorageStub()
				end
				return Sandbox.service(name)
			end,
		},
		require = function(target: any): any
			return if target == "InputMode" then Sandbox.run(INPUT_MODE_SOURCE, env) else stub(target)
		end,
		print = collect,
		warn = collect,
	}
	return Sandbox.run(LAYOUT_SOURCE, env)
end

--=============================================================================
-- Suites
--=============================================================================

-- Lune appends its own traceback to a compile error, which is about this script rather than
-- about the file that failed to parse. Only the first line is useful.
local function firstLine(err: string): string
	return (err:gsub("\nstack traceback:.*$", ""):gsub("\n.*$", ""))
end

-- `rojo build` packs source, it does not read it. A file with a syntax error is packed verbatim,
-- the build succeeds, CI publishes it, and the error only surfaces when Roblox runs the script —
-- which for a ModuleScript means the first `require`, potentially mid-round.
--
-- It compiles, so it catches syntax and compile errors only. It does not resolve `require`s,
-- does not know Roblox's globals, and is not a type checker: a misspelled `Workspae` still gets
-- through, and `make globals` is what has anything to say about that.
local function syntaxSuite(): string
	local failures = {}
	local checked = 0

	local function walk(dir: string)
		if not fs.isDir(dir) then
			return
		end
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				walk(path)
			elseif entry:match("%.luau$") then
				checked += 1
				local ok, err = pcall(luau.load, fs.readFile(path), { debugName = path })
				if not ok then
					table.insert(failures, `{path}: {firstLine(tostring(err))}`)
				end
			end
		end
	end

	for _, root in SYNTAX_ROOTS do
		walk(root)
	end

	if #failures > 0 then
		error(`{#failures} of {checked} files failed to compile\n      ` .. table.concat(failures, "\n      "), 0)
	end
	return `{checked} Luau files compile`
end

-- Every pure module under `shared/features/` that carries a `selfTest`, rather than a list a new
-- one has to be added to. This is the suite most game rules belong in: extract the decision into
-- a module that touches no service, assert it here, and the Studio round trip stops being how
-- you find out.
local function sharedSuite(): string
	local tested = {}

	local function walk(dir: string, vprefix: string)
		if not fs.isDir(dir) then
			return
		end
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				walk(path, `{vprefix}{entry}/`)
			else
				local name = entry:match("^(.+)%.luau$")
				if name and name ~= "init" then
					local module = shared(`{vprefix}{name}`)
					if type(module) == "table" and module.selfTest then
						module.selfTest()
						table.insert(tested, `{vprefix}{name}`)
					end
				end
			end
		end
	end

	walk(`{SHARED_DIR}/features`, "features/")

	if #tested == 0 then
		return "no shared module carries a selfTest yet"
	end
	return table.concat(tested, ", ")
end

-- The pure modules in `shared/core/` — the vocabulary every feature is written in, rather than
-- any one feature's rules. Discovered by walking, like the two suites either side.
--
-- Every top-level file is loaded. Inside a folder only a module that *defines* a `selfTest` is,
-- and that is the boundary rather than an accident: the folders are where the parts that reach
-- for a service live. `Net/Remotes` creates a RemoteEvent at require time and cannot load out
-- here at all, while `Net/Contract` is pure and checks its own phases — writing a `selfTest` is
-- the module saying it has nothing to stub.
local function coreSuite(): string
	local tested = {}

	local function test(vpath: string)
		local module = shared(vpath)
		if type(module) == "table" and module.selfTest then
			module.selfTest()
			table.insert(tested, vpath)
		end
	end

	local function walk(dir: string, vprefix: string, nested: boolean)
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				walk(path, `{vprefix}{entry}/`, true)
				continue
			end
			local name = entry:match("^(.+)%.luau$")
			if not name or name == "init" then
				continue
			end
			if nested and not fs.readFile(path):find("function [%w_]+%.selfTest%(") then
				continue
			end
			test(`{vprefix}{name}`)
		end
	end
	walk(`{SHARED_DIR}/core`, "core/", false)

	-- The Studio start-up walk (`core/SelfTests`) cannot read source, so it requires every module
	-- in a core *Folder* — a directory with no init.luau; one with an init is a ModuleScript whose
	-- children are its parts — except the ones its SKIP names. Every one of those has to load
	-- here without a service, or it would be required at start-up for nothing and with whatever
	-- that service does; and every SKIP entry has to still name a module.
	local SelfTests = shared("core/SelfTests")
	local skipped: { [string]: boolean } = {}
	local unloadable: { string } = {}

	local function studioWalk(dir: string, vprefix: string)
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				if not fs.isFile(`{path}/init.luau`) then
					studioWalk(path, `{vprefix}{entry}/`)
				end
				continue
			end
			local name = entry:match("^(.+)%.luau$")
			if not name or name == "init" then
				continue
			end
			local vpath = `{vprefix}{name}`
			if SelfTests.SKIP[vpath] then
				skipped[vpath] = true
			elseif not pcall(shared, vpath) then
				table.insert(unloadable, vpath)
			end
		end
	end
	for _, entry in fs.readDir(`{SHARED_DIR}/core`) do
		local path = `{SHARED_DIR}/core/{entry}`
		if fs.isDir(path) and not fs.isFile(`{path}/init.luau`) then
			studioWalk(path, `core/{entry}/`)
		end
	end
	if #unloadable > 0 then
		table.sort(unloadable)
		error(
			`the Studio selfTest walk would require {table.concat(unloadable, ", ")}, which cannot load `
				.. "without a service — add it to SelfTests.SKIP",
			0
		)
	end
	for vpath in SelfTests.SKIP do
		if not skipped[vpath] then
			error(`SelfTests.SKIP names {vpath}, which is not a module in a core folder`, 0)
		end
	end

	if #tested == 0 then
		return "no core module carries a selfTest yet"
	end
	return table.concat(tested, ", ")
end

-- The pure rules that stay on the server because only the server has the state they guard —
-- the rate limiter's per-player buckets. Under `src/server/core/`, only a module that *defines*
-- a `selfTest` is loaded, the same boundary as the folders in `core` above: the rest reach for
-- remotes and services at require time.
--
-- A module here gets `Players` with an inert `PlayerRemoving` (forgetting a player is wiring,
-- not the rule under test) and nothing else: any other service is the erroring stub, and a
-- require is refused. A decision that needs more than that belongs in `shared/` instead.
local SERVER_CORE_DIR = "src/server/core"

local function serverCoreSuite(): string
	local tested = {}

	local function load(path: string): any
		return Sandbox.run(path, {
			game = {
				GetService = function(_self: any, name: string): any
					if name == "Players" then
						return { PlayerRemoving = { Connect = function() end } }
					end
					return Sandbox.service(name)
				end,
			},
			require = function(target: any): any
				error(`{path} required {tostring(target)} — a server-core selfTest cannot load other modules`)
			end,
			print = collect,
			warn = collect,
		})
	end

	local function walk(dir: string)
		for _, entry in fs.readDir(dir) do
			local path = `{dir}/{entry}`
			if fs.isDir(path) then
				walk(path)
				continue
			end
			if not entry:match("%.luau$") or not fs.readFile(path):find("function [%w_]+%.selfTest%(") then
				continue
			end
			local module = load(path)
			module.selfTest()
			table.insert(tested, (path:gsub(`^{SERVER_CORE_DIR}/`, ""):gsub("%.luau$", "")))
		end
	end
	walk(SERVER_CORE_DIR)

	if #tested == 0 then
		return "no server core module carries a selfTest yet"
	end
	return table.concat(tested, ", ")
end

-- How far the UI shrinks and when it restructures. A wrong threshold is a panel hanging off the
-- side of a phone, which is expensive to see and cheap to assert.
local function layoutSuite(): string
	local Config = shared("core/Config")
	layoutModule().selfTest()

	return `scale {Config.UI_MIN_SCALE}..1 against {Config.UI_REFERENCE.X}x{Config.UI_REFERENCE.Y}, `
		.. `compact under {Config.UI_COMPACT_WIDTH}x{Config.UI_COMPACT_HEIGHT}`
end

-- A client module that needs no service but the lookup that finds Shared and Charm.
local function pureClientModule(path: string, who: string): any
	return Sandbox.run(path, {
		game = {
			GetService = function(_self: any, service: string): any
				if service == "ReplicatedStorage" then
					return replicatedStorageStub()
				end
				return Sandbox.service(service)
			end,
		},
		require = requireStub(who),
		print = collect,
		warn = collect,
	})
end

-- Every store under every client feature, discovered by walking `features/*/stores/` rather than
-- listed here. A store is the seam between the plain modules and React, and its rules are
-- usually orderings that two clients and a stopwatch cannot be relied on to reproduce. Pure
-- Luau, no instance and no signal object, so they load with almost no stubs.
local function uiSuite(): string
	local tested = {}
	if not fs.isDir(FEATURES_DIR) then
		return "no client features yet"
	end
	for _, feature in fs.readDir(FEATURES_DIR) do
		local dir = `{FEATURES_DIR}/{feature}/stores`
		if not fs.isDir(dir) then
			continue
		end
		for _, entry in fs.readDir(dir) do
			local name = entry:match("^(.+)%.luau$")
			if not name then
				continue
			end
			local module = pureClientModule(`{dir}/{entry}`, `store {feature}/{name}`)
			if module.selfTest then
				module.selfTest()
				table.insert(tested, `{feature}/{name}`)
			end
		end
	end

	-- The one rule in `client/core` that is not a store and still needs no instance to be asserted.
	pureClientModule(VFX_BUDGET_SOURCE, "VfxBudget").selfTest()
	table.insert(tested, "core/VfxBudget")

	return table.concat(tested, ", ")
end

--=============================================================================
-- Attribute names
--
-- An attribute is addressed by nothing but its name, and a mismatch between the server's spelling
-- and the client's is a silent `nil` rather than an error — so every name comes from
-- `shared/core/Attr`, and this reads the source to hold everything to that. It is a scan, not a
-- parser: it knows the handful of shapes this codebase uses to name an attribute, and each check
-- below says which. See docs/net-contract.md.
--=============================================================================

local SRC_DIR = "src"
local ATTR_MODULE = `{SHARED_DIR}/core/Attr.luau`

-- The calls whose first argument is an attribute name. `useAttribute` is the React hook, whose
-- name is the second argument; it is matched separately.
local ATTRIBUTE_METHODS = { "SetAttribute", "GetAttribute", "GetAttributeChangedSignal" }

-- Blanks every comment while keeping strings and newlines, so a line number still points at the
-- source and a call written out in a comment (ScreenMetrics shows one for the command bar) is
-- not mistaken for code.
local function stripComments(source: string): string
	local out = table.create(#source)
	local i = 1
	local n = #source

	local function blank(from: number, to: number)
		for k = from, to do
			local c = string.sub(source, k, k)
			table.insert(out, if c == "\n" then "\n" else " ")
		end
	end

	local function longBracketEnd(at: number): number?
		local equals = string.match(source, "^%[(=*)%[", at)
		if not equals then
			return nil
		end
		local _, close = string.find(source, `]{equals}]`, at, true)
		return close or n
	end

	while i <= n do
		local c = string.sub(source, i, i)
		if c == "-" and string.sub(source, i + 1, i + 1) == "-" then
			local close = longBracketEnd(i + 2)
			local stop = close or (string.find(source, "\n", i, true) or n + 1) - 1
			blank(i, stop)
			i = stop + 1
		elseif c == "[" and longBracketEnd(i) then
			local stop = longBracketEnd(i) :: number
			table.insert(out, string.sub(source, i, stop))
			i = stop + 1
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n do
				local d = string.sub(source, j, j)
				if d == "\\" then
					j += 2
				elseif d == c or d == "\n" then
					break
				else
					j += 1
				end
			end
			table.insert(out, string.sub(source, i, j))
			i = j + 1
		else
			table.insert(out, c)
			i += 1
		end
	end
	return table.concat(out)
end

local function lineAt(source: string, position: number): number
	local _, newlines = string.gsub(string.sub(source, 1, position), "\n", "")
	return newlines + 1
end

-- The text from `position` to the `end` that closes the block opened on its line: the first line
-- after it that is indented no deeper than the opener and starts with `end`. Every file here is
-- StyLua-formatted, which is what makes indentation a reliable block boundary.
local function blockAfter(source: string, position: number): string
	local lineStart = position
	while lineStart > 1 and string.sub(source, lineStart - 1, lineStart - 1) ~= "\n" do
		lineStart -= 1
	end
	local indent = string.match(source, "^[\t ]*", lineStart) :: string
	local _, close = string.find(source, `\n{indent}end[%s%)]`, position)
	return string.sub(source, position, close or #source)
end

local function hasStringLiteral(text: string): boolean
	return string.find(text, "[\"'`]") ~= nil
end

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

-- Config keys that hold an attribute name as data: `readyAttribute`, a passive's `attribute`.
-- Anything whose key ends in "attribute" (any case) and whose value is a string.
local function configAttributeNames(value: any, path: string, into: { { path: string, name: string } }, seen: any)
	if type(value) ~= "table" or seen[value] then
		return
	end
	seen[value] = true
	for key, child in value do
		local childPath = if type(key) == "string" then `{path}.{key}` else `{path}[{key}]`
		if type(key) == "string" and type(child) == "string" and string.match(string.lower(key), "attribute$") then
			table.insert(into, { path = childPath, name = child })
		else
			configAttributeNames(child, childPath, into, seen)
		end
	end
end

local function attributesSuite(): string
	local Attr = shared("core/Attr")
	local groups = Attr.groups()

	local failures: { { path: string, line: number, message: string } } = {}
	local function fail(path: string, line: number, message: string)
		table.insert(failures, { path = path, line = line, message = message })
	end

	local files: { string } = {}
	luauFiles(SRC_DIR, files)
	table.sort(files)

	local references = 0
	for _, path in files do
		if path == ATTR_MODULE then
			continue
		end
		local source = stripComments(fs.readFile(path))
		local isConfig = string.find(path, `{Sandbox.CONFIG_DIR}/`, 1, true) == 1

		-- 1. A literal name in an attribute call.
		for _, method in ATTRIBUTE_METHODS do
			for at, literal in string.gmatch(source, "():" .. method .. "%(%s*([\"'`][^\"'`\n]*[\"'`]?)") do
				fail(path, lineAt(source, at), `{method}({literal}) — name it with Attr.<Group>.<Name>`)
			end
		end
		for at, literal in string.gmatch(source, "()%f[%w_]useAttribute%([^,()]*,%s*([\"'`][^\"'`\n]*[\"'`]?)") do
			fail(path, lineAt(source, at), `useAttribute(…, {literal}) — name it with Attr.<Group>.<Name>`)
		end

		-- 2. A literal in a `useAttributes` name list: written inline, or a local table passed by name.
		for at, list in string.gmatch(source, "()%f[%w_]useAttributes%([^,()]*,%s*(%b{})") do
			if hasStringLiteral(list) then
				fail(path, lineAt(source, at), "a literal in a useAttributes name list — use Attr constants")
			end
		end
		for listName in string.gmatch(source, "%f[%w_]useAttributes%([^,()]*,%s*([%a_][%w_]*)%s*%)") do
			for at, list in string.gmatch(source, `()local%s+{listName}%s*[:=][^\n]-(%b\{\})`) do
				if hasStringLiteral(list) then
					fail(
						path,
						lineAt(source, at),
						`a literal in {listName}, which useAttributes reads — use Attr constants`
					)
				end
			end
		end

		-- 3. A literal in a list that a loop feeds to an attribute call, one name per iteration
		--    (`for _, attr in ipairs({ ... }) do x:GetAttributeChangedSignal(attr)`).
		for at, var, list in
			string.gmatch(source, "()for%s+[%w_]+%s*,%s*([%a_][%w_]*)%s+in%s+i?pairs%(%s*(%b{})%s*%)%s+do")
		do
			local body = blockAfter(source, at)
			if
				hasStringLiteral(list)
				and (
					string.find(body, `Attribute%w*%(%s*{var}%s*[,%)]`)
					or string.find(body, `useAttribute%([^,()]*,%s*{var}%s*%)`)
				)
			then
				fail(
					path,
					lineAt(source, at),
					`a literal in the list {var} walks into an attribute call — use Attr constants`
				)
			end
		end

		-- 4. A literal compared with the name an `AttributeChanged` handler is given. Nothing in the
		--    tree does this today (every listener asks for one name with GetAttributeChangedSignal),
		--    which is exactly when the first one is worth catching.
		for at, param in string.gmatch(source, "()AttributeChanged:Connect%(function%(%s*([%a_][%w_]*)") do
			local body = blockAfter(source, at)
			if
				string.find(body, "%f[%w_]" .. param .. "%s*[=~]=%s*[\"'`]")
				or string.find(body, "[\"'`]%s*[=~]=%s*" .. param .. "%f[^%w_]")
			then
				fail(
					path,
					lineAt(source, at),
					`AttributeChanged compares {param} with a literal — use Attr constants`
				)
			end
		end

		-- 5. A literal held or compared as an attribute name outside Config (`readyAttribute = "…"`,
		--    `def.attribute == "…"`). Config is the one place a name is data; it is checked below.
		if not isConfig then
			for at, field in string.gmatch(source, "()([%w_]*[aA]ttribute)%s*=%s*[\"'`][^\"'`]") do
				fail(path, lineAt(source, at), `{field} = a literal — use Attr constants`)
			end
			for at, field in string.gmatch(source, "()([%w_%.]*[aA]ttribute)%s*[=~]=%s*[\"'`][^\"'`]") do
				fail(path, lineAt(source, at), `{field} compared with a literal — use Attr constants`)
			end
		end

		-- 6. Every `Attr.X` and `Attr.X.Y` names something the registry has. The registry throws on
		--    a miss at runtime too; this is the same check made offline, before anybody presses Play.
		for at, key, rest in string.gmatch(source, "()%f[%w_]Attr%.([%a_][%w_]*)([%.%w_]*)") do
			references += 1
			local line = lineAt(source, at)
			local root = rawget(Attr, key)
			if root == nil then
				fail(path, line, `Attr.{key} does not exist`)
			elseif type(root) == "table" then
				local name = string.match(rest, "^%.([%a_][%w_]*)")
				if not name then
					fail(path, line, `Attr.{key} used as a value — name one attribute in it`)
				elseif groups[key][name] == nil then
					fail(path, line, `Attr.{key}.{name} is not a registered attribute`)
				end
			end
		end
	end

	-- 7. Attribute names Config holds as data are registered under some group.
	local configNames: { { path: string, name: string } } = {}
	configAttributeNames(shared("core/Config"), "Config", configNames, {})
	local configFiles: { string } = {}
	luauFiles(Sandbox.CONFIG_DIR, configFiles)
	for _, entry in configNames do
		if Attr.isRegistered(entry.name) then
			continue
		end
		local where = Sandbox.CONFIG_DIR
		local line = 0
		for _, file in configFiles do
			local source = fs.readFile(file)
			local at = string.find(source, `"{entry.name}"`, 1, true)
			if at then
				where, line = file, lineAt(source, at)
				break
			end
		end
		fail(where, line, `{entry.path} = "{entry.name}" is not a registered attribute`)
	end

	if #failures > 0 then
		table.sort(failures, function(a, b)
			return if a.path == b.path then a.line < b.line else a.path < b.path
		end)
		local lines = {}
		for _, f in failures do
			table.insert(lines, `{f.path}:{f.line}: {f.message}`)
		end
		error(`{#failures} attribute name(s) bypass shared/core/Attr\n      ` .. table.concat(lines, "\n      "), 0)
	end

	local names = 0
	local groupCount = 0
	for _, set in groups do
		groupCount += 1
		for _ in set do
			names += 1
		end
	end
	return `{names} names in {groupCount} groups; {references} Attr references across {#files} files in src/, `
		.. `{#configNames} held by Config, no literals`
end

local function symmetrySuite(): string
	-- Ensures client (`CombatInput`) and server (`CombatService`) action handlers both route their
	-- status guards through `CombatState.canPerformAction` and `CombatState.blockCooldown`, so
	-- OverDriveCharging / Grabbed / Blocking / DebugNoCooldowns rules cannot silently drift apart.
	local checks: { { path: string, required: { string } } } = {
		{
			path = "src/client/features/combat/CombatInput/Status.luau",
			required = { "CombatState.canPerformAction", "CombatState.blockCooldown" },
		},
		{
			path = "src/client/features/combat/CombatInput/DefensiveInput.luau",
			required = { 'canPerform("dash")', 'canPerform("blockStart")', "blockCooldown()" },
		},
		{
			path = "src/client/features/combat/CombatInput/MeleeInput.luau",
			required = { 'canPerform("heavyCharge")', 'canPerform("heavyAttack")' },
		},
		{
			path = "src/server/features/combat/CombatService/CombatCommon.luau",
			required = { "CombatState.canPerformAction" },
		},
		{
			path = "src/server/features/combat/CombatService/init.luau",
			required = {
				'canPerform(player, "heavyCharge"',
				'canPerform(player, "heavyAttack"',
				'canPerform(player, "attack")',
				'canPerform(player, "dash")',
			},
		},
		{
			path = "src/server/features/combat/CombatService/CombatDefense.luau",
			required = { 'canPerform(player, "blockStart"', "CombatState.blockCooldown" },
		},
		{
			path = "src/server/features/combat/CombatService/CombatAbilities.luau",
			required = { 'canPerform(player, "ability")' },
		},
	}

	local missing: { string } = {}
	local verified = 0
	for _, entry in checks do
		local source = stripComments(fs.readFile(entry.path))
		for _, needle in entry.required do
			if not string.find(source, needle, 1, true) then
				table.insert(missing, `{entry.path}: missing shared guard call {needle}`)
			else
				verified += 1
			end
		end
	end

	if #missing > 0 then
		error(
			`{#missing} client/server combat guard symmetry failure(s)\n      ` .. table.concat(missing, "\n      "),
			0
		)
	end
	return `{verified} shared guard/cooldown hooks verified across {#checks} client & server modules`
end

local function combatSimSuite(): string
	local Vector3 = require("@lune/roblox").Vector3
	local Config = shared("core/Config")
	local Attr = shared("core/Attr")
	local totalFrames = 0

	-- 1. Buffered 3-hit combo + hitstop sync: holding sideways MoveDirection throughout 1->2->3
	-- produces ZERO locomotion-leak frames and accepts every chained swing in PlayerAnimator.
	do
		local sim = CombatSim.new(shared)
		sim:setEnemy({ pos = Vector3.new(0, 3, -5), radius = 1.5 })
		sim:setMoveDirection(Vector3.new(1, 0, 0))

		sim.CombatInput.beginAttack()
		local f1 = sim:stepFrames(1)
		sim.CombatInput.endAttack()
		local f2 = sim:stepFrames(3)
		sim:fireCombatVfx("hitConfirm", "light", Vector3.new(0, 3, -5), false, false)
		local f3 = sim:stepFrames(8)
		-- Buffer Attack 2 before hitstop-shifted cancelAt (0.24 + 0.035 = 0.275s -> ~17 frames).
		sim.CombatInput.beginAttack()
		local f4 = sim:stepFrames(1)
		sim.CombatInput.endAttack()
		local f5 = sim:stepFrames(12)
		totalFrames += #f1 + #f2 + #f3 + #f4 + #f5

		local reachedStep2 = false
		for _, batch in ipairs({ f1, f2, f3, f4, f5 }) do
			for _, f in ipairs(batch) do
				assert(
					f.walkSpeed == 0 and f.autoRotate == false,
					`buffered combo leaked locomotion on frame {f.frame} (phase={f.phase}, spd={f.walkSpeed})`
				)
				if f.comboStep == 2 then
					reachedStep2 = true
					assert(f.anim == "attack2", `expected PlayerAnimator attack2 on chain, got {f.anim}`)
				end
			end
		end
		assert(reachedStep2, "buffered Attack 2 must chain on frame 1 of recovery after hitstop")
	end

	-- 2. Recovery -> Lunge cancel: chaining out of recovery toward an enemy outside sweet-spot
	-- immediately clears prior activeAction, enters lunge with 1 velocity owner, then startup.
	do
		local sim = CombatSim.new(shared)
		sim:setEnemy({ pos = Vector3.new(0, 3, -4), radius = 1.2 })
		sim.CombatInput.beginAttack()
		sim:stepFrames(1)
		sim.CombatInput.endAttack()
		sim:stepFrames(17) -- past whiff cancelAt (0.27s) into recovery

		sim:clearEnemies()
		sim:setEnemy({ pos = Vector3.new(0, 3, -11), radius = 1.2 })
		sim:stepFrames(2) -- ensure Hit 1 is past whiff cancelAt (including Hit 1's 2-frame approach lunge)
		sim.CombatInput.beginAttack()
		local lungeFrames = sim:stepFrames(1)
		sim.CombatInput.endAttack()
		local afterLunge = sim:stepFrames(14)
		totalFrames += 20 + #lungeFrames + #afterLunge

		assert(lungeFrames[1].phase == "lunge", `expected lunge on recovery cancel, got {lungeFrames[1].phase}`)
		assert(not lungeFrames[1].hasActiveAction, "prior activeAction must be cleared upon entering lunge")
		assert(lungeFrames[1].velCount == 1, "lunge must own exactly 1 LinearVelocity")
		assert(lungeFrames[1].walkSpeed == 0 and not lungeFrames[1].autoRotate, "lunge keeps movement locked")
	end

	-- 3. Dodge-Offset (CD-01) & Block-Cancel: Dash preserves comboStep; Block cancels recovery & pose.
	do
		local sim = CombatSim.new(shared)
		sim.CombatInput.beginAttack()
		sim:stepFrames(2)
		sim.CombatInput.endAttack()
		sim.CombatInput.dash()
		local dashFrames = sim:stepFrames(15) -- 0.25s (> dash.cancelAt 0.22s, < COMBO_WINDOW 1.15s)
		assert(dashFrames[1].phase == "dash" and dashFrames[1].velCount == 1, "dash owns single velocity")

		sim.CombatInput.beginAttack()
		sim:stepFrames(2)
		sim.CombatInput.endAttack()
		local blockStart = sim:stepFrames(1)
		assert(blockStart[1].comboStep == 2, `Dodge Offset failed: expected comboStep 2, got {blockStart[1].comboStep}`)

		sim.CombatInput.beginBlock()
		sim.player:SetAttribute(Attr.Player.Blocking, true)
		local blkFrames = sim:stepFrames(2)
		totalFrames += 2 + #dashFrames + 3 + #blkFrames
		assert(blkFrames[1].phase == "guard" and blkFrames[1].velCount == 0, "Block-cancel halts motion")
		assert(blkFrames[1].anim == "-" and blkFrames[1].layer15 == "block", "Block-cancel clears Layer 2 pose")
	end

	-- 4. Recovery -> Heavy Charge on frame 1 of cancelAt (no 30ms polling stall, Layer 2 cleared).
	do
		local sim = CombatSim.new(shared)
		sim.CombatInput.beginAttack()
		local holdFrames = sim:stepFrames(20) -- > 0.22s delay and > 0.27s whiff cancelAt
		totalFrames += #holdFrames
		local enteredCharge = false
		for _, f in ipairs(holdFrames) do
			if f.phase == "charge" then
				enteredCharge = true
				assert(f.anim == "-", `Heavy Charge must clear prior swing anim, got {f.anim}`)
				assert(
					math.abs(f.walkSpeed - Config.MOVE_SPEED * Config.HEAVY_CHARGE_MOVE_MULTIPLIER) < 0.2,
					`expected charge WalkSpeed, got {f.walkSpeed}`
				)
				assert(f.autoRotate == true, "Heavy Charge re-enables AutoRotate")
				break
			end
		end
		assert(enteredCharge, "holding Attack must cancel recovery straight into Heavy Charge")
		sim.CombatInput.endAttack()
	end

	-- 5. Landing squash while Blocking: upper-body conflict stays 0 (asserted every frame in harness).
	do
		local sim = CombatSim.new(shared)
		local Enum = require("@lune/roblox").Enum
		sim.CombatInput.beginBlock()
		sim.player:SetAttribute(Attr.Player.Blocking, true)
		sim.humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		sim:stepFrames(2)
		sim.humanoid:ChangeState(Enum.HumanoidStateType.Landed)
		local landFrames = sim:stepFrames(4)
		totalFrames += 6
		assert(landFrames[1].layer15 == "block" and not landFrames[1].poseConflict, "land under Block has 0 conflict")
	end

	-- 6. Wall-contact Dash guard halts horizontal velocity cleanly on Heartbeat.
	do
		local sim = CombatSim.new(shared)
		sim.wallZ = -4
		sim:setMoveDirection(Vector3.new(0, 0, -1))
		sim.CombatInput.dash()
		local wallFrames = sim:stepFrames(10)
		totalFrames += #wallFrames
		assert(wallFrames[#wallFrames].velCount == 0, "wall guard must destroy Dash LinearVelocity on wall contact")
		assert(wallFrames[#wallFrames].pos.Z >= -4.5, "wall guard stops player before penetrating wall")
	end

	-- 7. Letting go of Attack between the charge firing and the blow landing keeps the Heavy Attack; a
	-- Dash in the same window still tells the server the charge is over.
	for _, dashes in ipairs({ false, true }) do
		local sim = CombatSim.new(shared)
		local function fired(name: string, value: any?): boolean
			for _, remote in ipairs(sim.remotesFired) do
				if remote.name == name and (value == nil or remote.args[1] == value) then
					return true
				end
			end
			return false
		end
		sim.CombatInput.beginAttack()
		local frames, charged, phase = 0, false, ""
		repeat
			phase = sim:stepFrames(1)[1].phase
			frames += 1
			charged = charged or phase == "charge"
			-- The server's answer, which outlives the client's own flag.
			sim.player:SetAttribute(Attr.Player.ChargingHeavy, fired("HeavyCharge", true))
		until (charged and phase ~= "charge") or frames >= 120
		assert(frames < 120 and not fired("HeavyAttack"), "the hold must reach the heavy windup")
		if dashes then
			sim.CombatInput.dash()
			sim.player:SetAttribute(Attr.Player.ChargingHeavy, not fired("HeavyCharge", false))
		end
		sim.CombatInput.endAttack()
		totalFrames += frames + #sim:stepFrames(20)
		assert(fired("HeavyAttack") == not dashes, "only a Dash stops a heavy that is on its way")
		assert(fired("HeavyCharge", false) == dashes, "only a Dash cancels the server's charge")
	end

	return `7 multi-frame scenarios passed ({totalFrames} simulated 60 Hz frames; 0 leaks, 0 velocity/pose conflicts)`
end

type Suite = {
	name: string,
	detail: string,
	run: () -> string,
}

local function textSuite(): string
	return TextSuite.run(
		stripComments,
		collect,
		shared("core/Config"),
		shared("core/Strings/es"),
		shared("core/Strings/en")
	)
end

-- With real Rojo on a small copy, because what a pull must never do is lose work (docs/places.md).
local function pullSuite(): string
	local result = process.exec("lune", { "run", "scripts/pull.luau", "--self-test" })
	assert(result.ok, result.stderr)
	return "saves come back whole, and a failed pull changes nothing"
end

local SUITES: { Suite } = {
	{ name = "syntax", detail = "every .luau file compiles", run = syntaxSuite },
	{ name = "shared", detail = "selfTest on every pure module under shared/features", run = sharedSuite },
	{ name = "core", detail = "selfTest on every pure module in shared/core", run = coreSuite },
	{
		name = "server-core",
		detail = "selfTest on every server/core module that defines one",
		run = serverCoreSuite,
	},
	{ name = "layout", detail = "ScreenMetrics.selfTest", run = layoutSuite },
	{ name = "ui", detail = "selfTest on every store under client features", run = uiSuite },
	{ name = "text", detail = "both string tables are whole, and nothing is written outside them", run = textSuite },
	{
		name = "attributes",
		detail = "every attribute name in src/ and Config comes from shared/core/Attr",
		run = attributesSuite,
	},
	{
		name = "symmetry",
		detail = "client/server combat action guards and block cooldown share CombatState rules",
		run = symmetrySuite,
	},
	{
		name = "combat-sim",
		detail = "deterministic 60 Hz multi-frame CombatInput + PlayerAnimator simulation",
		run = combatSimSuite,
	},
	{ name = "pull", detail = "scripts/pull.luau against real Rojo", run = pullSuite },
}

--=============================================================================
-- Arguments
--=============================================================================

local only: { [string]: boolean } = {}
local selective = false
local list = false

local args = process.args
local i = 1
while i <= #args do
	local a = args[i]
	if a == "--list" then
		list = true
		i += 1
	elseif a == "--only" then
		local name = args[i + 1] or error("--only needs a suite name")
		only[name] = true
		selective = true
		i += 2
	else
		error(`unknown argument {a} — expected --only <suite> or --list`)
	end
end

if list then
	for _, suite in SUITES do
		print(`{suite.name}  {suite.detail}`)
	end
	return
end

for name in only do
	local known = false
	for _, suite in SUITES do
		known = known or suite.name == name
	end
	if not known then
		print(`error: no suite named {name} — run with --list to see them`)
		process.exit(1)
	end
end

--=============================================================================
-- Run
--=============================================================================

local passed = 0
local failed = 0

for _, suite in SUITES do
	if selective and not only[suite.name] then
		continue
	end

	table.clear(output)
	local ok, result = pcall(suite.run)

	if ok then
		passed += 1
		print(`OK    {suite.name} — {result}`)
	else
		failed += 1
		print(`FAIL  {suite.name} — {firstLine(tostring(result))}`)
		-- The first line above is the assertion; the rest of a multi-line failure, and anything
		-- the module printed on its way down, belong under it.
		local rest = tostring(result):gsub("^[^\n]*\n?", ""):gsub("\nstack traceback:.*$", "")
		if rest ~= "" then
			print(rest)
		end
		for _, line in output do
			print(`      {line}`)
		end
	end
end

local function suites(count: number): string
	return count == 1 and "suite" or "suites"
end

print("")
if failed > 0 then
	print(`{failed} of {passed + failed} {suites(passed + failed)} failed`)
	process.exit(1)
end
print(`{passed} {suites(passed)} passed — no Studio needed for any of it.`)
