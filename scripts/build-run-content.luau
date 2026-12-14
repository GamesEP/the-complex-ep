--!strict
--[[
	Lists every content id the Run place will ask a client to download, so the Lobby can warm
	them while a party forms (`client/features/travel/RunPreloader`, docs/places.md).

	  lune run scripts/build-run-content.luau           # `make run-content`: rewrite the manifest
	  lune run scripts/build-run-content.luau --check   # `make run-content-check`: fail on drift

	Reads the models the Run mounts (`assets/models/`, `assets/kits/`) and its Studio-authored maps
	(`places/run/`), and writes the sorted asset ids, grouped by kind, to
	`src/shared/core/Assets/RunContent.json`. Sounds and images uploaded from `assets/` are not
	listed: the client already has those ids in `AssetIds.json`.

	Deterministic — a sorted list from tracked files — which is what lets `--check` gate on it.
	`make pull` reruns it, since a map edited in Studio is the usual way the set changes.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local stdio = require("@lune/stdio")

local SOURCES = { "assets/models", "assets/kits", "places/run" }
local OUT = "src/shared/core/Assets/RunContent.json"

-- A bare id says nothing about what it is, and `ContentProvider:PreloadAsync` given a string
-- assumes an image: every mesh in the list then fails with "Asset type does not match requested
-- type" and warms nothing (seen on the first Lobby Play). So the kind is read off the property
-- that holds the id, and the client preloads through an instance of the matching class.
local function kindOf(property: string): string
	return if property:find("^Mesh") then "mesh" else "image"
end

type Found = { [string]: { [string]: boolean } }

local function collectIds(text: string, into: Found)
	for property, id in text:gmatch('name="([%w_]+)">%s*<ur[il]>rbxassetid://(%d+)') do
		into[kindOf(property)][id] = true
	end
	for property, id in text:gmatch('name="([%w_]+)">%s*<ur[il]>[^<]-roblox%.com/asset/%?id=(%d+)') do
		into[kindOf(property)][id] = true
	end
end

local function scan(dir: string, into: Found)
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			scan(path, into)
		elseif name:match("%.rbxmx$") then
			collectIds(fs.readFile(path), into)
		elseif name:match("%.rbxm$") then
			-- A binary model is compressed, so its ids are not in the bytes to be matched; the
			-- XML form of the same instances is.
			collectIds(roblox.serializeModel(roblox.deserializeModel(fs.readFile(path)), true), into)
		end
	end
end

local function sorted(set: { [string]: boolean }): { string }
	local ids: { string } = {}
	for id in set do
		table.insert(ids, id)
	end
	-- As strings: asset ids exceed 2^53 soon enough, and the client only ever builds a URI.
	table.sort(ids, function(a: string, b: string): boolean
		if #a ~= #b then
			return #a < #b
		end
		return a < b
	end)
	return ids
end

local function build(): string
	local found: Found = { mesh = {}, image = {} }
	for _, dir in SOURCES do
		if fs.isDir(dir) then
			scan(dir, found)
		end
	end
	-- Keys spelled out in a fixed order: `serde.encode` does not promise one for a dictionary,
	-- and `--check` compares bytes.
	local function list(ids: { string }): string
		if #ids == 0 then
			return "[]"
		end
		return '[\n    "' .. table.concat(ids, '",\n    "') .. '"\n  ]'
	end
	return `\{\n  "image": {list(sorted(found.image))},\n  "mesh": {list(sorted(found.mesh))}\n}\n`
end

local expected = build()
if table.find(process.args, "--check") then
	local current = if fs.isFile(OUT) then fs.readFile(OUT) else ""
	if current ~= expected then
		stdio.ewrite(`build-run-content: {OUT} is stale — run 'make run-content'\n`)
		process.exit(1)
	end
	print(`OK — {OUT} matches the Run place's models and maps.`)
else
	fs.writeFile(OUT, expected)
	print(`build-run-content: wrote {OUT}`)
end
