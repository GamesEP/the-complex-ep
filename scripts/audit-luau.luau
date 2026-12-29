--!strict
--[[
	Luau static & symbol-graph auditor for `src/`.

	Usage:
	  lune run scripts/audit-luau.luau --check
	  lune run scripts/audit-luau.luau --query ctx.activeAction
	  lune run scripts/audit-luau.luau --query Attr.Player.OverDriveCharging
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local SymbolGraph = require("./lib/symbol-graph")

local CONTEXT_ROOTS: { { name: string, dir: string, var: string, declFile: string } } = {
	{
		name = "CombatInput",
		dir = "src/client/features/combat/CombatInput",
		var = "ctx",
		declFile = "src/client/features/combat/CombatInput/Context.luau",
	},
	{
		name = "CombatService",
		dir = "src/server/features/combat/CombatService",
		var = "ctx",
		declFile = "src/server/features/combat/CombatService/Types.luau",
	},
}

-- Written for something outside `src/` to read.
local WRITE_ONLY_ALLOWED: { [string]: string } = {
	["Attr.Player.DebugFrameDump"] = "scripts/studio-probes.mjs",
}

local function runQuery(query: string)
	local hits: { SymbolGraph.AccessHit } = {}
	if string.sub(query, 1, 5) == "Attr." then
		for _, h in ipairs(SymbolGraph.scanAttrDir("src")) do
			if h.symbol == query then
				table.insert(hits, h)
			end
		end
	else
		local varName = string.match(query, "^([%w_]+)%.") or "ctx"
		for _, root in ipairs(CONTEXT_ROOTS) do
			if root.var == varName then
				for _, h in ipairs(SymbolGraph.scanContextFolder(root.dir, root.var)) do
					if h.symbol == query then
						table.insert(hits, h)
					end
				end
			end
		end
	end

	local counts: { [string]: number } = { WRITE = 0, MUTATE_SUBFIELD = 0, LISTEN = 0, READ = 0, DATA = 0 }
	for _, h in ipairs(hits) do
		counts[h.kind] = (counts[h.kind] or 0) + 1
	end

	print(
		`{query}: {#hits} hit(s) [WRITE={counts.WRITE}, MUTATE_SUBFIELD={counts.MUTATE_SUBFIELD}, LISTEN={counts.LISTEN}, READ={counts.READ}, DATA={counts.DATA}]`
	)
	for _, h in ipairs(hits) do
		local sub = if h.subField then `.{h.subField}` else ""
		print(`  [{h.kind}] {h.file}:{h.line} ({h.enclosingFn}) {h.symbol}{sub} — {h.snippet}`)
	end
end

-- Extracts field names initialized inside `Context.new()` so we can flag dead/unread fields.
local function declaredContextNewFields(path: string): { string }
	local source = fs.readFile(path)
	local body = string.match(source, "function%s+Context%.new%(%):%s*Context%s*return%s*(%b{})")
	if not body then
		return {}
	end
	local fields: { string } = {}
	for name in string.gmatch(body, "\n%s+([%a_][%w_]*)%s*=") do
		table.insert(fields, name)
	end
	return fields
end

local function runCheck()
	local failures: { string } = {}

	-- 1. Cross-feature require boundaries via `luau-lsp require-graph`.
	local violations, edgeCount = SymbolGraph.checkFeatureBoundaries()
	for _, v in ipairs(violations) do
		table.insert(failures, `cross-feature require: {v.from} ({v.fromFeature}) -> {v.to} ({v.toFeature})`)
	end

	-- 2. CombatInput Context field hygiene: every field initialized in Context.new() must be both
	-- written and read across `CombatInput/*`.
	local combatHits = SymbolGraph.scanContextFolder("src/client/features/combat/CombatInput", "ctx")
	local byField: { [string]: { writes: number, reads: number } } = {}
	for _, h in ipairs(combatHits) do
		local entry = byField[h.symbol]
		if not entry then
			entry = { writes = 0, reads = 0 }
			byField[h.symbol] = entry
		end
		if h.kind == "WRITE" or h.kind == "MUTATE_SUBFIELD" then
			entry.writes += 1
		else
			entry.reads += 1
		end
	end
	local declared = declaredContextNewFields("src/client/features/combat/CombatInput/Context.luau")
	for _, field in ipairs(declared) do
		local sym = `ctx.{field}`
		local stats = byField[sym]
		if not stats or stats.reads == 0 then
			table.insert(failures, `CombatInput/Context.luau: field "{field}" is never read`)
		elseif stats.writes == 0 then
			table.insert(failures, `CombatInput/Context.luau: field "{field}" is never written`)
		end
	end

	-- 3. Attr lifecycle: an attribute that is only ever written replicates for nobody.
	local attrHits = SymbolGraph.scanAttrDir("src")
	local attrStats: { [string]: { w: number, r: number, l: number, d: number } } = {}
	for _, h in ipairs(attrHits) do
		local s = attrStats[h.symbol]
		if not s then
			s = { w = 0, r = 0, l = 0, d = 0 }
			attrStats[h.symbol] = s
		end
		if h.kind == "WRITE" then
			s.w += 1
		elseif h.kind == "READ" then
			s.r += 1
		elseif h.kind == "LISTEN" then
			s.l += 1
		else
			s.d += 1
		end
	end
	local uniqueAttrs = 0
	for symbol, s in pairs(attrStats) do
		uniqueAttrs += 1
		if s.w > 0 and s.r + s.l + s.d == 0 and not WRITE_ONLY_ALLOWED[symbol] then
			table.insert(failures, `{symbol}: written but never read (make audit QUERY={symbol})`)
		end
	end

	if #failures > 0 then
		print(`FAIL  audit — {#failures} issue(s):`)
		for _, f in ipairs(failures) do
			print(`      {f}`)
		end
		process.exit(1)
	end

	print(
		`OK    audit — {edgeCount} require-graph edges (0 cross-feature violations); {#declared} CombatInput Context fields all read & written; {uniqueAttrs} Attr symbols traced ({#attrHits} sites)`
	)
end

local args = process.args
local query: string? = nil
local i = 1
while i <= #args do
	if args[i] == "--query" then
		query = args[i + 1] or error("--query requires a symbol name")
		i += 2
	elseif args[i] == "--check" then
		i += 1
	else
		error(`unknown argument "{args[i]}" — expected --check or --query <symbol>`)
	end
end

if query then
	runQuery(query)
else
	runCheck()
end
