--!strict
--[[
	Second half of converting part-built props to a kit (docs/kits.md, "Converting part-built
	props"). Reads `temp/kitify/placements.json` from `scripts/kitify-maps.luau` and writes one
	Studio script per map, to run in the Edit datamodel of a place that has the kit:

	  lune run scripts/kitify-apply.luau <lobby|run> <Kit> [--out temp/kitify]
	  node scripts/studio.mjs execute_luau @temp/kitify/apply-<Map>.json

	For every copy, the script finds each part it replaces by name *and* position, and touches
	nothing unless all of them are where the analysis saw them: a map edited since the analysis
	ran is reported, not half-converted. Then it places a clone of the kit asset at the copy's
	pivot, named after the copy (`NorthBanner_3`), and deletes the parts. Save the place and
	`make pull` it: the map files under `places/` are only ever written by the pull.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local ROOTS = {
	lobby = { "World" },
	run = { "Maps" },
}

local function fail(message: string): never
	stdio.ewrite(`kitify-apply: {message}\n`)
	return process.exit(1)
end

local args = process.args
local place, kit = args[1], args[2]
if ROOTS[place] == nil or kit == nil then
	fail("usage: lune run scripts/kitify-apply.luau <lobby|run> <Kit> [--out temp/kitify]")
end
local outDir = "temp/kitify"
for i, arg in args do
	if arg == "--out" and args[i + 1] then
		outDir = args[i + 1]
	end
end

-- Runs inside Studio. `DATA` is spliced in as JSON and decoded there, so nothing in the map
-- names can break the Luau around it.
local STUDIO_SCRIPT = [==[
local HttpService = game:GetService("HttpService")
local data = HttpService:JSONDecode(DATA)
local kits = game:GetService("ReplicatedStorage"):FindFirstChild("Kits")
local kit = kits and kits:FindFirstChild(data.kit)
if kit == nil then
	return "no ReplicatedStorage.Kits." .. data.kit .. " in this place: build it with the kit first"
end
local root = workspace
for _, segment in data.root do
	root = root and root:FindFirstChild(segment)
end
if root == nil then
	return "no " .. table.concat(data.root, ".") .. " in Workspace"
end

local function resolve(path)
	local folder = root
	for segment in string.gmatch(path, "[^/]+") do
		folder = folder and folder:FindFirstChild(segment)
	end
	return folder
end

local placed, skipped, removed = 0, {}, 0
for _, copy in data.instances do
	local folder = resolve(copy.folder)
	local parts, missing = {}, nil
	if folder == nil then
		missing = "folder " .. copy.folder
	else
		for _, want in copy.parts do
			local at = Vector3.new(want.position[1], want.position[2], want.position[3])
			local found = nil
			for _, child in folder:GetChildren() do
				if child.Name == want.name and child:IsA("BasePart") and (child.Position - at).Magnitude < 0.01 then
					found = child
					break
				end
			end
			if found == nil then
				missing = want.name
				break
			end
			table.insert(parts, found)
		end
	end
	local template = kit:FindFirstChild(copy.asset)
	if template == nil then
		missing = "kit asset " .. copy.asset
	end
	if missing then
		table.insert(skipped, copy.folder .. "/" .. copy.name .. " (" .. missing .. ")")
		continue
	end
	local model = template:Clone()
	model.Name = copy.name
	model:PivotTo(CFrame.new(table.unpack(copy.pivot)))
	model.Parent = folder
	for _, part in parts do
		part:Destroy()
		removed += 1
	end
	placed += 1
end
local report = string.format("%s: placed %d copies, removed %d parts, skipped %d", data.map, placed, removed, #skipped)
for _, line in skipped do
	report ..= "\n  skipped " .. line
end
return report
]==]

local placements = serde.decode("json", fs.readFile(`{outDir}/placements.json`))
local written = 0
for _, map in placements.maps do
	if map.place ~= place then
		continue
	end
	local root = table.clone(ROOTS[place])
	table.insert(root, map.root)
	local data = { kit = kit, map = map.root, root = root, instances = map.instances }
	local json = serde.encode("json", data)
	local code = `local DATA = {string.format("%q", json)}\n{STUDIO_SCRIPT}`
	local path = `{outDir}/apply-{map.root}.json`
	fs.writeFile(path, serde.encode("json", { code = code, datamodel_type = "Edit" }))
	print(`kitify-apply: {path} ({#map.instances} copies)`)
	written += 1
end
if written == 0 then
	fail(`no maps for {place} in {outDir}/placements.json`)
end
