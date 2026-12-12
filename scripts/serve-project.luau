--!strict
--[[
	Writes the project `make serve` hands to Rojo: `.serve.<place>.project.json`.

	  lune run scripts/serve-project.luau <place>

	It is `<place>.project.json` with every Studio-owned mount taken out — the `$path` of each
	service and its `$properties` — leaving only the code (`src/`, `Packages/`, `assets/models/`).

	Serving the place project itself would make the files the authority for the world too: Rojo
	would push `places/<place>/Workspace` over whatever is open in Studio, and a wall somebody
	moved and had not pulled yet would be put back the moment the plugin connected. Live sync is
	for code; the world travels the other way, through `make pull`. See docs/places.md.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

type Node = { [string]: any }

local function isCodePath(path: string): boolean
	return not path:find("^places/")
end

-- Keeps a node only for the code beneath it. Returns nil when there is none.
local function strip(node: Node, isService: boolean): Node?
	local kept: Node = {}
	local hasCode = false
	for key, value in node do
		if key == "$path" then
			if isCodePath(value) then
				kept[key] = value
				hasCode = true
			end
		elseif key == "$className" or key == "$attributes" then
			kept[key] = value
		elseif key:sub(1, 1) == "$" then
			-- `$properties` on a service are Studio's to set; on a code node there are none.
			if not isService then
				kept[key] = value
			end
		elseif type(value) == "table" then
			local child = strip(value, false)
			if child then
				kept[key] = child
				hasCode = true
			end
		end
	end
	return if hasCode then kept else nil
end

local place = process.args[1]
if place ~= "lobby" and place ~= "run" then
	stdio.ewrite("usage: lune run scripts/serve-project.luau <lobby|run>\n")
	process.exit(1)
end

local source = serde.decode("json", fs.readFile(`{place}.project.json`))
local tree: Node = { ["$className"] = "DataModel" }
for name, node in source.tree :: Node do
	if type(node) == "table" then
		local kept = strip(node, true)
		if kept then
			tree[name] = kept
		end
	end
end

local out = `.serve.{place}.project.json`
fs.writeFile(out, serde.encode("json", { name = `{source.name}-serve`, tree = tree }, true) .. "\n")
print(`serve-project: wrote {out}`)
