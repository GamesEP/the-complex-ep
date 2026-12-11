--!strict
--[[
	Line- and column-accurate Luau lexer for offline static auditing (`scripts/audit-luau.luau`).
	Skips comments while tracking line numbers accurately so token-stream analyzers can distinguish
	LHS writes, sub-field mutations, reads, and attribute listeners without regex false positives.
]]

local Lexer = {}

export type TokenKind = "ident" | "number" | "string" | "op"

export type Token = {
	kind: TokenKind,
	text: string,
	line: number,
	col: number,
}

local THREE_CHAR_OPS = {
	["..."] = true,
	["..="] = true,
	["//="] = true,
}

local TWO_CHAR_OPS = {
	["+="] = true,
	["-="] = true,
	["*="] = true,
	["/="] = true,
	["%="] = true,
	["^="] = true,
	["=="] = true,
	["~="] = true,
	["<="] = true,
	[">="] = true,
	[".."] = true,
	["//"] = true,
	["::"] = true,
	["->"] = true,
}

local function matchLongBracket(source: string, pos: number): (number?, number?)
	if string.sub(source, pos, pos) ~= "[" then
		return nil, nil
	end
	local j = pos + 1
	local n = #source
	while j <= n and string.sub(source, j, j) == "=" do
		j += 1
	end
	if string.sub(source, j, j) == "[" then
		return j - pos - 1, j + 1
	end
	return nil, nil
end

local function consumeLongString(
	source: string,
	startAfterOpen: number,
	eqCount: number,
	line: number,
	col: number
): (number, number, number)
	local closer = "]" .. string.rep("=", eqCount) .. "]"
	local closeStart, closeEnd = string.find(source, closer, startAfterOpen, true)
	local endPos = closeEnd or #source
	local slice = string.sub(source, startAfterOpen, closeEnd or #source)
	local _, nl = string.gsub(slice, "\n", "")
	if nl > 0 then
		line += nl
		local lastNl = string.match(slice, ".*\n()")
		col = if lastNl then (#slice - (lastNl :: number) + 2) else 1
	else
		col += (endPos - startAfterOpen + 1)
	end
	return endPos + 1, line, col
end

local function isIdentStart(b: number): boolean
	return (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or b == 95
end

local function isIdentCont(b: number): boolean
	return isIdentStart(b) or (b >= 48 and b <= 57)
end

local function isDigit(b: number): boolean
	return b >= 48 and b <= 57
end

function Lexer.tokenize(source: string): { Token }
	local tokens: { Token } = {}
	local n = #source
	local i = 1
	local line = 1
	local col = 1

	while i <= n do
		local c = string.sub(source, i, i)
		local b = string.byte(source, i)

		-- Whitespace
		if c == "\n" then
			line += 1
			col = 1
			i += 1
		elseif c == " " or c == "\t" or c == "\r" then
			col += 1
			i += 1
		-- Comments (`--` or `--[=[...]=]`)
		elseif c == "-" and string.sub(source, i + 1, i + 1) == "-" then
			local eqCount, afterOpen = matchLongBracket(source, i + 2)
			if eqCount and afterOpen then
				i, line, col = consumeLongString(source, afterOpen, eqCount, line, col + (afterOpen - i))
			else
				local nl = string.find(source, "\n", i + 2, true)
				if nl then
					i = nl + 1
					line += 1
					col = 1
				else
					break
				end
			end
		-- Long string `[=[...]=]`
		elseif c == "[" and (string.sub(source, i + 1, i + 1) == "[" or string.sub(source, i + 1, i + 1) == "=") then
			local eqCount, afterOpen = matchLongBracket(source, i)
			if eqCount and afterOpen then
				local startLine, startCol = line, col
				local startPos = i
				i, line, col = consumeLongString(source, afterOpen, eqCount, line, col + (afterOpen - i))
				table.insert(tokens, {
					kind = "string",
					text = string.sub(source, startPos, i - 1),
					line = startLine,
					col = startCol,
				})
			else
				table.insert(tokens, { kind = "op", text = "[", line = line, col = col })
				i += 1
				col += 1
			end
		-- Quoted / interpolated strings
		elseif c == '"' or c == "'" or c == "`" then
			local startLine, startCol = line, col
			local startPos = i
			local quote = c
			i += 1
			col += 1
			while i <= n do
				local d = string.sub(source, i, i)
				if d == "\\" then
					if string.sub(source, i + 1, i + 1) == "\n" then
						line += 1
						col = 1
					else
						col += 2
					end
					i += 2
				elseif d == quote then
					i += 1
					col += 1
					break
				elseif d == "\n" then
					line += 1
					col = 1
					i += 1
					if quote ~= "`" then
						break
					end
				else
					i += 1
					col += 1
				end
			end
			table.insert(tokens, {
				kind = "string",
				text = string.sub(source, startPos, i - 1),
				line = startLine,
				col = startCol,
			})
		-- Identifiers & keywords
		elseif isIdentStart(b) then
			local startPos = i
			local startCol = col
			i += 1
			col += 1
			while i <= n and isIdentCont(string.byte(source, i)) do
				i += 1
				col += 1
			end
			table.insert(tokens, {
				kind = "ident",
				text = string.sub(source, startPos, i - 1),
				line = line,
				col = startCol,
			})
		-- Numbers
		elseif isDigit(b) then
			local startPos = i
			local startCol = col
			i += 1
			col += 1
			while i <= n do
				local nb = string.byte(source, i)
				local nc = string.sub(source, i, i)
				if isIdentCont(nb) or nc == "." then
					i += 1
					col += 1
				else
					break
				end
			end
			table.insert(tokens, {
				kind = "number",
				text = string.sub(source, startPos, i - 1),
				line = line,
				col = startCol,
			})
		else
			local s3 = string.sub(source, i, i + 2)
			local s2 = string.sub(source, i, i + 1)
			if THREE_CHAR_OPS[s3] then
				table.insert(tokens, { kind = "op", text = s3, line = line, col = col })
				i += 3
				col += 3
			elseif TWO_CHAR_OPS[s2] then
				table.insert(tokens, { kind = "op", text = s2, line = line, col = col })
				i += 2
				col += 2
			else
				table.insert(tokens, { kind = "op", text = c, line = line, col = col })
				i += 1
				col += 1
			end
		end
	end

	return tokens
end

return Lexer
