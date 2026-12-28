--!strict
--[[
	What `scripts/pull.luau` asks git: is this script an older copy of ours, or an edit made in Studio?
	Outside a repository the answer is "nothing is known", so a pull still works on a downloaded copy.
]]

local process = require("@lune/process")
local serde = require("@lune/serde")

local Git = {}

local function run(arguments: { string }, stdin: string?): string?
	-- Only inside `stdio`: Lune ignores a `stdin` beside it without a word.
	local ok, result = pcall(process.exec, "git", arguments, { stdio = { stdin = stdin } })
	return if ok and result.ok then result.stdout else nil
end

-- The id git gives a file with this content.
local function blob(content: string): string
	return serde.hash("sha1", `blob {#content}\0{content}`)
end

-- Which of these contents git holds, in any commit: overwriting those loses nothing.
function Git.known(contents: { string }): { [string]: boolean }
	local known: { [string]: boolean } = {}
	if #contents == 0 then
		return known
	end
	local byId: { [string]: string } = {}
	local ids: { string } = {}
	for _, content in contents do
		local id = blob(content)
		byId[id] = content
		table.insert(ids, id)
	end
	for id in (run({ "cat-file", "--batch-check" }, table.concat(ids, "\n") .. "\n") or ""):gmatch("(%x+) blob %d+") do
		known[byId[id]] = true
	end
	return known
end

return Git
