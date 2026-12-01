--!strict
--[[
	The output half every model generator shares: where to write, and how.

	`--out <dir>` (or `--out=<dir>`) redirects a generator away from `assets/models`, which is what
	lets `scripts/build-models.luau --check` regenerate into `temp/` and compare without touching a
	tracked file. The default is relative to the working directory, so run generators from the repo
	root — rokit only resolves `lune` inside the repo anyway.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local ModelOutput = {}

ModelOutput.DEFAULT_OUT_DIR = "assets/models"

-- Rejects anything it does not recognise: a typo'd `--otu temp/x` must not silently overwrite
-- the tracked models in the default directory.
function ModelOutput.outDir(): string
	local args = process.args
	local outDir = ModelOutput.DEFAULT_OUT_DIR
	local i = 1
	while i <= #args do
		local arg = args[i]
		local inline = string.match(arg, "^%-%-out=(.+)$")
		if inline then
			outDir = inline
		elseif arg == "--out" then
			local value = args[i + 1]
			if value == nil or value == "" then
				error("--out needs a directory")
			end
			outDir = value
			i += 1
		else
			error(`unknown argument '{arg}' (expected --out <dir>)`)
		end
		i += 1
	end
	return outDir
end

-- Two families naming the same file would otherwise be last-writer-wins, and the check would pass
-- on whichever model happened to be written second.
local written: { [string]: boolean } = {}

function ModelOutput.write(outDir: string, fileName: string, model: any)
	if written[fileName] then
		error(`{fileName} is generated twice`)
	end
	written[fileName] = true
	if not fs.isDir(outDir) then
		fs.writeDir(outDir)
	end
	local xml = roblox.serializeModel({ model }, true)
	local path = `{outDir}/{fileName}`
	fs.writeFile(path, xml)
	print(`wrote {path} ({#xml} bytes)`)
end

return ModelOutput
