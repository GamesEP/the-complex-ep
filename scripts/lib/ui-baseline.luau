--!strict
--[[
	The ratchet of `make ui-audit-check` and `make ui-lint`: how many findings each file may still
	have, in a JSON file that only goes down. A file that reaches zero leaves it.
]]

local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Baseline = {}

export type Counts = { [string]: number }

function Baseline.sortedKeys(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

function Baseline.read(path: string): Counts
	return if fs.isFile(path) then serde.decode("json", fs.readFile(path)) else {}
end

-- The files over what `before` allows them, and how many are under it.
function Baseline.compare(before: Counts, counts: Counts): ({ string }, number)
	local over, under = {}, 0
	for _, path in Baseline.sortedKeys(counts) do
		if counts[path] > (before[path] or 0) then
			table.insert(over, path)
		end
	end
	for path, allowed in before do
		if (counts[path] or 0) < allowed then
			under += 1
		end
	end
	return over, under
end

local function write(path: string, counts: Counts)
	local lines = {}
	for _, key in Baseline.sortedKeys(counts) do
		table.insert(lines, `\t{serde.encode("json", key)}: {counts[key]}`)
	end
	fs.writeFile(path, if #lines == 0 then "{}\n" else "{\n" .. table.concat(lines, ",\n") .. "\n}\n")
end

-- Lowers it. Returns the files that are over, and then writes nothing, unless `isForced`: a rule was
-- added and it counts what was already there.
function Baseline.update(path: string, counts: Counts, isForced: boolean): { string }
	local over = Baseline.compare(Baseline.read(path), counts)
	if #over > 0 and not isForced then
		return over
	end
	write(path, counts)
	return {}
end

return Baseline
