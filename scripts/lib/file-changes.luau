--!strict
--[[
	Which files a pull has to write. Studio and Rojo save the same world with other bytes each time:
	new ids, keys in another order. A file that says the same as the one in the repo stays as it is,
	so the diff shows what somebody did.
]]

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local FileChanges = {}

export type Files = { [string]: string }
export type Change = { path: string, old: string?, new: string? }

-- `text` for comparing, and the ids that tie the two ends of a reference together.
type Normal = { text: string, ids: { string } }

local function sortedKeys(from: { [string]: any }): { string }
	local keys = {}
	for key in from do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

-- JSON with its keys in order.
local function sorted(value: any): string
	if type(value) ~= "table" then
		return `{typeof(value)} {value}`
	end
	local parts: { string } = {}
	for key, item in value do
		table.insert(parts, `{key}={sorted(item)}`)
	end
	table.sort(parts)
	return `\{{table.concat(parts, ",")}}`
end

-- Rojo writes a random `Rojo_Id` into both ends of a reference, new in every pull, so each is
-- replaced by its order of appearance. The ids Studio gives every instance say nothing either.
local function normalize(path: string, bytes: string): Normal
	local ids: { string } = {}
	local function nameOf(id: string): string
		if not table.find(ids, id) then
			table.insert(ids, id)
		end
		return `id-{table.find(ids, id)}`
	end
	local function visit(instance: any)
		local attributes = instance:GetAttributes()
		for _, name in sortedKeys(attributes) do
			if name == "Rojo_Id" or name:find("^Rojo_Target_") then
				instance:SetAttribute(name, nameOf(tostring(attributes[name])))
			end
		end
		for _, child in instance:GetChildren() do
			visit(child)
		end
	end

	if path:find("%.json$") then
		local decoded = serde.decode("json", bytes)
		local function rename(node: any)
			for _, key in sortedKeys(node) do
				if type(node[key]) == "table" and #node[key] == 0 then
					rename(node[key])
				elseif key:find("^Rojo_") and type(node[key]) == "string" then
					node[key] = nameOf(node[key])
				end
			end
		end
		rename(decoded)
		return { text = sorted(decoded), ids = ids }
	elseif not path:find("%.rbxmx?$") then
		return { text = bytes, ids = ids }
	end
	local instances = roblox.deserializeModel(bytes)
	for _, instance in instances do
		visit(instance)
	end
	local xml = roblox.serializeModel(instances, true):gsub('<UniqueId name="[^"]*">[^<]*</UniqueId>', "")
	return { text = xml, ids = ids }
end

function FileChanges.between(current: Files, wanted: Files): { Change }
	local changes: { Change } = {}
	-- Removals first: on a disk that ignores case, a renamed file would otherwise remove itself.
	for _, path in sortedKeys(current) do
		if wanted[path] == nil then
			table.insert(changes, { path = path, old = current[path] })
		end
	end
	local newIds: { [string]: boolean } = {}
	local onlyIds: { [string]: { string } } = {}
	local function write(path: string, ids: { string })
		table.insert(changes, { path = path, old = current[path], new = wanted[path] })
		for _, id in ids do
			newIds[id] = true
		end
	end
	for _, path in sortedKeys(wanted) do
		local old, new = current[path], wanted[path]
		if old ~= new then
			local after = normalize(path, new)
			-- One that cannot be read, say with a merge conflict in it, is simply replaced.
			local readable, before = pcall(normalize, path, old or "")
			local ids = after.ids
			if old and readable and before.text == after.text then
				onlyIds[path] = ids
			else
				write(path, ids)
			end
		end
	end
	-- A file that differs only by its ids stays as it is, unless the other end of a reference is
	-- being written with the new one.
	local settled
	repeat
		settled = true
		for path, ids in onlyIds do
			for _, id in ids do
				if newIds[id] then
					write(path, ids)
					onlyIds[path] = nil
					settled = false
					break
				end
			end
		end
	until settled
	return changes
end

return FileChanges
