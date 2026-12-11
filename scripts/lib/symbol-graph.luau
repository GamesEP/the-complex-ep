--!strict
--[[
	Token-stream symbol graph and `luau-lsp require-graph` analyzer for Luau sources.
	Complements `luau-lsp` (whose `references` omits direct LHS table-field assignments) by
	classifying `WRITE`, `MUTATE_SUBFIELD`, `LISTEN`, `READ`, and `DATA` sites across shared
	context tables (`ctx.*`) and `Attr.<Group>.<Key>` references, plus cross-feature require checks.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Lexer = require("./luau-lexer")

local SymbolGraph = {}

export type AccessKind = "WRITE" | "MUTATE_SUBFIELD" | "READ" | "LISTEN" | "DATA"

export type AccessHit = {
	file: string,
	line: number,
	col: number,
	enclosingFn: string,
	symbol: string,
	subField: string?,
	kind: AccessKind,
	snippet: string,
}

export type BoundaryViolation = {
	from: string,
	to: string,
	fromFeature: string,
	toFeature: string,
}

local ASSIGN_OPS = {
	["="] = true,
	["+="] = true,
	["-="] = true,
	["*="] = true,
	["/="] = true,
	["%="] = true,
	["^="] = true,
	["..="] = true,
	["//="] = true,
}

local STMT_BOUNDARIES = {
	["then"] = true,
	["do"] = true,
	["return"] = true,
	["local"] = true,
	["function"] = true,
	[")"] = true,
	["}"] = true,
	["end"] = true,
	["elseif"] = true,
	["else"] = true,
	["until"] = true,
}

function SymbolGraph.collectLuauFiles(dir: string, into: { string })
	if not fs.isDir(dir) then
		return
	end
	for _, entry in fs.readDir(dir) do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			SymbolGraph.collectLuauFiles(path, into)
		elseif string.match(entry, "%.luau$") then
			table.insert(into, path)
		end
	end
end

local function isAssignmentTarget(tokens: { Lexer.Token }, startIdx: number, endIdx: number): boolean
	local prevTok = tokens[startIdx - 1]
	if prevTok and ASSIGN_OPS[prevTok.text] then
		return false
	end
	local nextTok = tokens[endIdx + 1]
	if nextTok and ASSIGN_OPS[nextTok.text] then
		return true
	end
	if nextTok and nextTok.text == "," then
		local k = endIdx + 2
		while k <= #tokens do
			local tk = tokens[k].text
			if tk == "=" then
				return true
			elseif STMT_BOUNDARIES[tk] then
				return false
			end
			k += 1
		end
	end
	return false
end

local function readFunctionName(tokens: { Lexer.Token }, fnIdx: number): string?
	local parts: { string } = {}
	local k = fnIdx + 1
	while k <= #tokens do
		local tk = tokens[k]
		if tk.kind == "ident" or tk.text == "." or tk.text == ":" then
			table.insert(parts, tk.text)
			k += 1
		else
			break
		end
	end
	if #parts > 0 then
		return table.concat(parts)
	end
	return nil
end

-- Traces `ctx.<field>` direct reads/writes AND 1-hop local aliases (`local activeAction = ctx.activeAction`
-- followed by `activeAction.cancelAt = ...`).
function SymbolGraph.scanContextFile(file: string, source: string, ctxVarName: string): { AccessHit }
	local tokens = Lexer.tokenize(source)
	local lines = string.split(source, "\n")
	local hits: { AccessHit } = {}
	local aliases: { [string]: string } = {}
	local currentFn = "<module>"

	local i = 1
	while i <= #tokens do
		local t = tokens[i]
		if t.text == "function" then
			local fnName = readFunctionName(tokens, i)
			if fnName then
				currentFn = fnName
				table.clear(aliases)
			end
		elseif
			t.text == "local"
			and tokens[i + 1]
			and tokens[i + 1].kind == "ident"
			and tokens[i + 2]
			and tokens[i + 2].text == "="
			and tokens[i + 3]
			and tokens[i + 3].text == ctxVarName
			and tokens[i + 4]
			and tokens[i + 4].text == "."
			and tokens[i + 5]
			and tokens[i + 5].kind == "ident"
		then
			aliases[tokens[i + 1].text] = tokens[i + 5].text
		end

		if t.kind == "ident" and t.text == ctxVarName and tokens[i + 1] and tokens[i + 1].text == "." then
			local fieldTok = tokens[i + 2]
			if fieldTok and fieldTok.kind == "ident" then
				local endIdx = i + 2
				local subField: string? = nil
				if
					tokens[endIdx + 1]
					and tokens[endIdx + 1].text == "."
					and tokens[endIdx + 2]
					and tokens[endIdx + 2].kind == "ident"
				then
					subField = tokens[endIdx + 2].text
					endIdx += 2
				elseif tokens[endIdx + 1] and tokens[endIdx + 1].text == "[" then
					-- Map/table entry access: `ctx.sharedAbilityReadyAt[abilityId] = ...`
					local depth = 1
					local k = endIdx + 2
					while k <= #tokens and depth > 0 do
						if tokens[k].text == "[" then
							depth += 1
						elseif tokens[k].text == "]" then
							depth -= 1
						end
						k += 1
					end
					if depth == 0 then
						subField = "[]"
						endIdx = k - 1
					end
				end
				local write = isAssignmentTarget(tokens, i, endIdx)
				local kind: AccessKind = if write and subField
					then "MUTATE_SUBFIELD"
					elseif write then "WRITE"
					else "READ"
				table.insert(hits, {
					file = file,
					line = fieldTok.line,
					col = fieldTok.col,
					enclosingFn = currentFn,
					symbol = `{ctxVarName}.{fieldTok.text}`,
					subField = subField,
					kind = kind,
					snippet = (lines[fieldTok.line] or ""):gsub("^%s+", ""),
				})
				i = endIdx + 1
				continue
			end
		elseif t.kind == "ident" and aliases[t.text] and tokens[i + 1] and tokens[i + 1].text == "." then
			local subTok = tokens[i + 2]
			if subTok and subTok.kind == "ident" then
				local endIdx = i + 2
				if isAssignmentTarget(tokens, i, endIdx) then
					table.insert(hits, {
						file = file,
						line = subTok.line,
						col = subTok.col,
						enclosingFn = currentFn,
						symbol = `{ctxVarName}.{aliases[t.text]}`,
						subField = subTok.text,
						kind = "MUTATE_SUBFIELD",
						snippet = (lines[subTok.line] or ""):gsub("^%s+", ""),
					})
				end
				i = endIdx + 1
				continue
			end
		end
		i += 1
	end

	return hits
end

function SymbolGraph.scanContextFolder(folderDir: string, ctxVarName: string): { AccessHit }
	local files: { string } = {}
	SymbolGraph.collectLuauFiles(folderDir, files)
	table.sort(files)
	local all: { AccessHit } = {}
	for _, path in ipairs(files) do
		local hits = SymbolGraph.scanContextFile(path, fs.readFile(path), ctxVarName)
		for _, h in ipairs(hits) do
			table.insert(all, h)
		end
	end
	return all
end

-- Classifies an `Attr.<Group>.<Key>` occurrence based on the enclosing call expression (`SetAttribute`,
-- `GetAttribute`, `GetAttributeChangedSignal`, `useAttribute`, `useAttributes`, or data table).
local function classifyAttrCall(tokens: { Lexer.Token }, attrIdx: number): AccessKind
	-- Walk backward up to 8 tokens looking for `(` preceded by a method/function name.
	local depth = 0
	local k = attrIdx - 1
	local limit = math.max(1, attrIdx - 16)
	while k >= limit do
		local tk = tokens[k].text
		if tk == ")" or tk == "}" then
			depth += 1
		elseif tk == "(" then
			if depth == 0 then
				local callee = tokens[k - 1]
				if callee and callee.kind == "ident" then
					if callee.text == "SetAttribute" then
						return "WRITE"
					elseif callee.text == "GetAttributeChangedSignal" then
						return "LISTEN"
					elseif
						callee.text == "GetAttribute"
						or callee.text == "useAttribute"
						or callee.text == "useAttributes"
					then
						return "READ"
					end
				end
				break
			else
				depth -= 1
			end
		elseif tk == "{" then
			if depth == 0 then
				-- Inside a list passed to `useAttributes(inst, { Attr.Player.X, ... })`?
				local beforeBrace = tokens[k - 1]
				local k2 = k - 1
				while k2 >= math.max(1, k - 6) do
					if tokens[k2].text == "useAttributes" then
						return "READ"
					end
					k2 -= 1
				end
				if beforeBrace then
					return "DATA"
				end
			else
				depth -= 1
			end
		end
		k -= 1
	end
	return "DATA"
end

function SymbolGraph.scanAttrFile(file: string, source: string): { AccessHit }
	local tokens = Lexer.tokenize(source)
	local lines = string.split(source, "\n")
	local hits: { AccessHit } = {}
	local currentFn = "<module>"

	local i = 1
	while i <= #tokens do
		local t = tokens[i]
		if t.text == "function" then
			local fnName = readFunctionName(tokens, i)
			if fnName then
				currentFn = fnName
			end
		end

		if
			t.kind == "ident"
			and t.text == "Attr"
			and tokens[i + 1]
			and tokens[i + 1].text == "."
			and tokens[i + 2]
			and tokens[i + 2].kind == "ident"
			and tokens[i + 3]
			and tokens[i + 3].text == "."
			and tokens[i + 4]
			and tokens[i + 4].kind == "ident"
		then
			local groupName = tokens[i + 2].text
			local keyName = tokens[i + 4].text
			local kind = classifyAttrCall(tokens, i)
			table.insert(hits, {
				file = file,
				line = t.line,
				col = t.col,
				enclosingFn = currentFn,
				symbol = `Attr.{groupName}.{keyName}`,
				subField = nil,
				kind = kind,
				snippet = (lines[t.line] or ""):gsub("^%s+", ""),
			})
			i += 5
			continue
		end
		i += 1
	end

	return hits
end

function SymbolGraph.scanAttrDir(rootDir: string): { AccessHit }
	local files: { string } = {}
	SymbolGraph.collectLuauFiles(rootDir, files)
	table.sort(files)
	local all: { AccessHit } = {}
	for _, path in ipairs(files) do
		if path ~= "src/shared/core/Attr.luau" then
			local hits = SymbolGraph.scanAttrFile(path, fs.readFile(path))
			for _, h in ipairs(hits) do
				table.insert(all, h)
			end
		end
	end
	return all
end

local function featureOf(path: string): (string?, string?)
	local norm = string.gsub(path, "\\", "/")
	local realm, feat = string.match(norm, "src/(client)/features/([^/]+)/")
	if realm and feat then
		return realm, feat
	end
	realm, feat = string.match(norm, "src/(server)/features/([^/]+)/")
	if realm and feat then
		return realm, feat
	end
	return nil, nil
end

-- Queries `luau-lsp require-graph` to verify feature boundary isolation: no feature under
-- `src/client/features/<A>` or `src/server/features/<A>` may require another feature `<B>` in the
-- same realm by path (`CLAUDE.md`).
function SymbolGraph.checkFeatureBoundaries(): ({ BoundaryViolation }, number)
	if not fs.isFile("sourcemap.json") then
		process.exec("rojo", { "sourcemap", "default.project.json", "--output", "sourcemap.json" })
	end
	local res = process.exec("luau-lsp", {
		"require-graph",
		"--sourcemap=sourcemap.json",
		"--base-luaurc=.luaurc",
		"--platform=roblox",
		"src",
	})
	if not res.ok then
		error(`luau-lsp require-graph failed: {res.stderr}`)
	end
	local graph = serde.decode("json", res.stdout)
	local nodes: { string } = graph.nodes or {}
	local edges: { { any } } = graph.edges or {}
	local violations: { BoundaryViolation } = {}

	local function resolveNode(ref: any): string?
		if type(ref) == "string" then
			return ref
		elseif type(ref) == "number" then
			return nodes[ref + 1]
		end
		return nil
	end

	for _, edge in ipairs(edges) do
		local fromPath = resolveNode(edge[1])
		local toPath = resolveNode(edge[2])
		if fromPath and toPath then
			local fromRealm, fromFeat = featureOf(fromPath)
			local toRealm, toFeat = featureOf(toPath)
			if fromRealm and toRealm and fromRealm == toRealm and fromFeat ~= toFeat then
				table.insert(violations, {
					from = fromPath,
					to = toPath,
					fromFeature = `{fromRealm}/{fromFeat}`,
					toFeature = `{toRealm}/{toFeat}`,
				})
			end
		end
	end

	return violations, #edges
end

return SymbolGraph
