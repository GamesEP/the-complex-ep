--!strict
--[[
	Brings a place saved from Studio back into the repo: `make pull PLACE=run INPUT=<file>`.

	  lune run scripts/pull.luau <lobby|run> <file> [--dry-run] [--code]
	  lune run scripts/pull.luau --self-test

	Studio owns `places/<place>/` and the service properties in `<place>.project.json`. Everything
	else a project mounts belongs to git, Wally or Blender, and is never written; `--code` (CODE=1)
	adds `src/`, for a script edited in Studio on purpose.

	`rojo syncback` overwrites files as it goes and says nothing about what it skips. So it runs on
	a copy under `temp/`, that copy is built and compared with the save, and only then are the
	changed files copied into the repo. A pull that fails or is interrupted has changed nothing.

	A map edited in Studio can reference new meshes, so the Run content manifest is rebuilt after it
	(`scripts/build-run-content.luau`) rather than left to fail `make check` later.

	Exits with 0 when the repo now holds everything the file does, 2 when it was pulled but
	something was left behind (all of it listed), and 1 when nothing was pulled. See docs/places.md.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local FileChanges = require("./lib/file-changes")
local Git = require("./lib/git")
local Leftovers = require("./lib/leftovers")

type Json = { [string]: any }
type Files = FileChanges.Files
type Change = FileChanges.Change
type Options = { code: boolean, dryRun: boolean }
type Outcome = { changes: { Change }, left: { string }, internal: { string } }

local PLACES = { "lobby", "run" }
local LEFT_BEHIND = 2
local MOST_LINES = 25

local function readJson(path: string): Json
	local ok, decoded = pcall(function()
		return serde.decode("json", fs.readFile(path))
	end)
	if not ok or type(decoded) ~= "table" then
		error(`{path} is missing or is not JSON`, 0)
	end
	return decoded
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = copy(item)
	end
	return out
end

-- Decoded values, never bytes: syncback rewrites 0.35 as 0.3499999940395355 and reorders keys.
local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, item in a do
		if not same(item, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

--=============================================================================
-- Files
--=============================================================================

local function readTree(root: string, dir: string, into: Files)
	if not fs.isDir(`{root}/{dir}`) then
		return
	end
	for _, name in fs.readDir(`{root}/{dir}`) do
		local path = `{dir}/{name}`
		if fs.isDir(`{root}/{path}`) then
			readTree(root, path, into)
		else
			into[path] = fs.readFile(`{root}/{path}`)
		end
	end
end

local function put(root: string, path: string, content: string?)
	local parent = path:match("^(.*)/[^/]+$")
	if content then
		fs.writeDir(if parent then `{root}/{parent}` else root)
		fs.writeFile(`{root}/{path}`, content)
		return
	end
	if fs.isFile(`{root}/{path}`) then
		fs.removeFile(`{root}/{path}`)
	end
	-- A folder left empty would come back as an instance in the next build.
	while parent and fs.isDir(`{root}/{parent}`) and #fs.readDir(`{root}/{parent}`) == 0 do
		fs.removeDir(`{root}/{parent}`)
		parent = parent:match("^(.*)/[^/]+$")
	end
end

-- All of them or none: a locked file must not leave half a world.
local function apply(root: string, changes: { Change })
	for index, change in changes do
		local ok, problem = pcall(put, root, change.path, change.new)
		if not ok then
			for undo = index, 1, -1 do
				pcall(put, root, changes[undo].path, changes[undo].old)
			end
			error(`could not write {change.path}, so everything was put back: {problem}`, 0)
		end
	end
end

--=============================================================================
-- The pull
--=============================================================================

-- What the pull may write, which is what gets copied. Every other mount stays where it is.
local function isWritable(path: string, options: Options): boolean
	return path:find("^places/") ~= nil or (options.code and path:find("^src/") ~= nil)
end

-- The children a project node names, apart from Rojo's own `$` keys.
local function childNames(node: Json): { string }
	local names: { string } = {}
	for key, child in node do
		if key:sub(1, 1) ~= "$" and type(child) == "table" then
			table.insert(names, key)
		end
	end
	return names
end

-- Calls `visit` with every mount of the project, `at` being its place in the tree.
local function eachMount(node: Json, at: string, visit: (node: Json, at: string) -> ())
	if type(node["$path"]) == "string" then
		visit(node, at)
	end
	for _, name in childNames(node) do
		eachMount(node[name], if at == "" then name else `{at}/{name}`, visit)
	end
end

-- The project for the copy. What is not copied is mounted from the repo, two folders up, and
-- syncback is told to leave it alone. What the project names and the save does not have is left out:
-- syncback refuses the whole file over it, and a file built before the project named it says nothing
-- about it.
local function stagedProject(project: Json, saved: any, options: Options): Json
	local staged = copy(project)
	local function prune(node: Json, instance: any)
		for _, name in childNames(node) do
			local child = instance:FindFirstChild(name)
			if child then
				prune(node[name], child)
			else
				node[name] = nil
			end
		end
	end
	prune(staged.tree, saved)
	eachMount(staged.tree, "", function(node, at)
		if not isWritable(node["$path"], options) then
			node["$path"] = `../../{node["$path"]}`
			table.insert(staged.syncbackRules.ignoreTrees, at)
		end
	end)
	return staged
end

-- Studio's half of a project file is the `$properties` and `$attributes`; its mounts are the repo's.
-- This is `project` with that half taken from `pulled`.
local function withPulled(project: Json, pulled: Json): Json
	local out = copy(project)
	local function take(node: Json, from: Json)
		node["$properties"] = from["$properties"]
		node["$attributes"] = from["$attributes"]
		for _, name in childNames(node) do
			-- Not in the save, so nothing about it changed.
			if from[name] then
				take(node[name], from[name])
			end
		end
	end
	take(out.tree, copy(pulled.tree))
	return out
end

local function rojo(arguments: { string })
	local result = process.exec("rojo", arguments)
	if not result.ok then
		error(`rojo {arguments[1]} failed, and nothing was changed:\n{result.stderr}`, 0)
	end
end

local function readSave(place: string, file: string): any
	local ok, saved = pcall(function()
		return roblox.deserializePlace(fs.readFile(file))
	end)
	if not ok then
		error(`{file} cannot be read as a Roblox place: {saved}`, 0)
	end
	local storage = saved:FindFirstChild("ReplicatedStorage")
	local stamp = if storage then storage:GetAttribute("Place") else nil
	if stamp ~= place then
		error(
			`{file} is stamped {if stamp == nil then "with no place" else `"{stamp}"`}, not "{place}". A file from `
				.. `'make place' carries the attribute Place on ReplicatedStorage. If this really is the {place} `
				.. `place, set it back in Studio and save; otherwise name the right PLACE.`,
			0
		)
	end
	return saved
end

-- Rojo has no syncback for Terrain, but it does build one from a model file.
local function stageTerrain(saved: any, stage: string, place: string)
	local terrain = saved:GetService("Workspace"):FindFirstChildOfClass("Terrain")
	if terrain then
		local model = if Leftovers.isUntouched(terrain) then nil else roblox.serializeModel({ terrain })
		put(stage, `places/{place}/Workspace/Terrain.rbxm`, model)
	end
end

local function tidyProject(project: Json, saved: any): Json
	for name, node in project.tree do
		local service = if type(node) == "table" then saved:FindFirstChildOfClass(name) else nil
		if service and node["$properties"] then
			local kept = Leftovers.tidyProperties(service, node["$properties"])
			node["$properties"] = if next(kept) then kept else nil
		end
	end
	return project
end

-- One line for each thing the build of the copy lacks, or one for a whole mount nobody pulls.
local function describe(
	root: string,
	found: { Leftovers.Leftover },
	project: Json,
	options: Options,
	known: ({ string }) -> { [string]: boolean }
): { string }
	local sources: { string } = {}
	for _, item in found do
		if item.source then
			table.insert(sources, item.source)
		end
	end
	local inGit = known(sources)
	local lines: { string } = {}
	local said: { [string]: boolean } = {}
	for _, item in found do
		-- A script git has in some commit is an older copy of the code, not an edit.
		if item.source and inGit[item.source] then
			continue
		end
		local line: string? = `{item.path}: {item.what}`
		eachMount(project.tree, "", function(node, at)
			local path: string = node["$path"]
			local prefix = at:gsub("/", ".")
			local isUnder = item.path == prefix or item.path:sub(1, #prefix + 1) == `{prefix}.`
			-- Rojo makes a script out of a JSON file, so git has the JSON and never the script.
			local inside = item.path:sub(#prefix + 2):gsub("%.", "/")
			if isUnder and item.source and fs.isFile(`{root}/{path}/{inside}.json`) then
				line = nil
			elseif isUnder and not isWritable(path, options) and not path:find("^src/") then
				line = `{prefix}: not the same as {path}/, which a pull never writes`
			end
		end)
		if line and not said[line] then
			said[line] = true
			table.insert(lines, line)
		end
	end
	return lines
end

local function pull(
	root: string,
	place: string,
	file: string,
	options: Options,
	known: ({ string }) -> { [string]: boolean }
): Outcome
	local saved = readSave(place, file)
	local projectName = `{place}.project.json`
	local project = readJson(`{root}/{projectName}`)

	local stage = `{root}/temp/pull-{place}`
	if fs.isDir(stage) then
		fs.removeDir(stage)
	end
	fs.writeDir(`{stage}/places`)
	fs.copy(`{root}/places/{place}`, `{stage}/places/{place}`)
	if options.code then
		fs.copy(`{root}/src`, `{stage}/src`)
	end

	local function stageProject(current: Json)
		local wanted = withPulled(project, current)
		fs.writeFile(`{stage}/{projectName}`, serde.encode("json", stagedProject(wanted, saved, options), true))
		return wanted
	end
	stageProject(project)
	rojo({ "syncback", `{stage}/{projectName}`, "--input", file, "--non-interactive" })
	stageTerrain(saved, stage, place)
	-- Written once more, so that what is checked is what the repo will hold.
	local wanted = stageProject(tidyProject(readJson(`{stage}/{projectName}`), saved))
	rojo({ "build", `{stage}/{projectName}`, "--output", `{stage}/check.rbxl` })
	local built = roblox.deserializePlace(fs.readFile(`{stage}/check.rbxl`))
	local ignored = (wanted.syncbackRules.ignoreProperties or {}) :: any
	local found, internal = Leftovers.find(saved, built, ignored)
	local left = describe(root, found, wanted, options, known)

	local current: Files, pulled: Files = {}, {}
	for _, dir in if options.code then { `places/{place}`, "src" } else { `places/{place}` } do
		readTree(root, dir, current)
		readTree(stage, dir, pulled)
	end
	if not same(project, wanted) then
		fs.writeFile(`{stage}/{projectName}`, serde.encode("json", wanted, true))
		rojo({ "fmt-project", `{stage}/{projectName}` })
		current[projectName] = fs.readFile(`{root}/{projectName}`)
		pulled[projectName] = fs.readFile(`{stage}/{projectName}`)
	end
	local changes = FileChanges.between(current, pulled)
	if not options.dryRun then
		apply(root, changes)
	end
	fs.removeDir(stage)
	return { changes = changes, left = left, internal = internal }
end

--=============================================================================
-- Self test
--=============================================================================

-- A folder called Marks with the attribute RBX_Migration, which only the engine can set.
local MARKED_BY_ENGINE = [[<roblox version="4"><Item class="Folder" referent="0"><Properties>
<string name="Name">Marks</string>
<BinaryString name="AttributesSerialize">AQAAAA0AAABSQlhfTWlncmF0aW9uAwE=</BinaryString>
</Properties></Item></roblox>]]

-- A small repo with the real run.project.json and the real Rojo.
local function writeTestRepo(root: string)
	if fs.isDir(root) then
		fs.removeDir(root)
	end
	put(root, "run.project.json", fs.readFile("run.project.json"))
	eachMount(readJson("run.project.json").tree, "", function(node)
		local path: string = node["$path"]
		if path:find("^places/") then
			put(root, `{path}/.gitkeep`, "")
		else
			put(root, `{path}/Module.luau`, "return 1\n")
		end
	end)
end

local function selfTest()
	local root = "temp/pull-selftest"
	local save = `{root}/save.rbxl`

	local function files(): Files
		local found: Files = {}
		for _, name in fs.readDir(root) do
			if fs.isDir(`{root}/{name}`) and name ~= "temp" then
				readTree(root, name, found)
			elseif fs.isFile(`{root}/{name}`) and name ~= "save.rbxl" then
				found[name] = fs.readFile(`{root}/{name}`)
			end
		end
		return found
	end
	local function editSave(change: (game: any) -> ())
		local game = roblox.deserializePlace(fs.readFile(save))
		change(game)
		fs.writeFile(save, roblox.serializePlace(game))
	end
	-- A fresh `make place`, then the change.
	local function edit(change: (game: any) -> ())
		rojo({ "build", `{root}/run.project.json`, "--output", save })
		editSave(change)
	end
	local function add(className: string, name: string, parent: any): any
		local instance: any = roblox.Instance.new(className :: any)
		instance.Name = name
		instance.Parent = parent
		return instance
	end
	local function run(options: { code: boolean?, dryRun: boolean? }?, inGit: string?): Outcome
		local given = options or {}
		return pull(root, "run", save, { code = given.code == true, dryRun = given.dryRun == true }, function()
			return if inGit then { [inGit] = true } else {}
		end)
	end
	local function refuses(expected: string, label: string)
		local before = files()
		local ok, problem = pcall(run)
		assert(not ok and tostring(problem):find(expected, 1, true), `{label}: {problem}`)
		assert(same(files(), before), `{label}: something was written`)
	end

	-- The runs below fake what git knows, so the real question is asked once. No repository, no answer.
	local committed = process.exec("git", { "show", "HEAD:run.project.json" })
	if committed.ok then
		local known = Git.known({ committed.stdout, "in no commit" })
		assert(known[committed.stdout] and not known["in no commit"], "git tells an older copy from an edit")
	end

	writeTestRepo(root)
	local untouched = files()

	-- One of everything a pull has lost before.
	local function editWorld(game: any)
		local world = game:GetService("Workspace")
		local model = add("Model", "Boss", world)
		model.ModelStreamingMode = roblox.Enum.ModelStreamingMode.Persistent
		model.LevelOfDetail = roblox.Enum.ModelLevelOfDetail.StreamingMesh
		add("ObjectValue", "Points", world).Value = model
		add("Terrain", "Terrain", world).WaterReflectance = 0.25
		add("Team", "Red", game:GetService("Teams"))
		game:GetService("Players").RespawnTime = 9
		add("LocalScript", "Loose", game:GetService("StarterPlayer").StarterPlayerScripts).Source = "print(1)"
	end
	edit(editWorld)
	assert(#run({ dryRun = true }).changes > 0 and same(files(), untouched), "a dry run writes nothing")
	local first = run()
	assert(#first.changes > 0 and #first.left == 0, `everything is pulled: {table.concat(first.left, "; ")}`)
	assert(files()["places/run/StarterPlayerScripts/Loose.client.luau"] == "print(1)", "a loose script gets a file")
	assert(#run().changes == 0, "pulling the same save again changes nothing")
	editSave(function(game)
		game:GetService("Workspace").Boss:SetAttribute("Health", 5)
	end)
	run()
	edit(function(game)
		local world = game:GetService("Workspace")
		assert(world.Points.Value == world.Boss, "a reference survives a change at one end")
		assert(world.Boss.ModelStreamingMode.Name == "Persistent", "the streaming mode is pulled")
		assert(world.Boss.LevelOfDetail.Name == "StreamingMesh", "the level of detail is pulled")
	end)

	local whole = files()
	edit(function(game)
		game:GetService("Teams").Parent = nil
		game:GetService("ServerScriptService").ServerPackages.Parent = nil
	end)
	assert(#run().changes == 0 and same(files(), whole), "a file built before a mount existed leaves that mount alone")

	-- What git, Wally and Blender own.
	local function editCode(game: any)
		game:GetService("ReplicatedStorage").Shared.Module.Source = "return 2\n"
	end
	local function editKits(game: any)
		add("Part", "Extra", game:GetService("ReplicatedStorage").Kits)
		game:GetService("ReplicatedStorage").Packages.Module.Source = "return 3\n"
	end
	local before = files()
	edit(editCode)
	local code = run()
	assert(#code.left == 1 and code.left[1]:find("Shared.Module", 1, true), "a script edit is reported")
	assert(same(files(), before), "and not written")
	assert(#run(nil, "return 2\n").left == 0, "unless git has it, which makes it an older copy")
	put(root, "src/shared/Ids.json", '{ "sound": 1 }')
	edit(function() end)
	put(root, "src/shared/Ids.json", '{ "sound": 2 }')
	assert(#run().left == 0, "or Rojo made it from a JSON file")
	put(root, "src/shared/Ids.json", nil)
	edit(editKits)
	assert(#run({ code = true }).left == 2 and same(files(), before), "kits and packages never, even with CODE")
	edit(editCode)
	assert(#run({ code = true }).left == 0, "CODE=1 pulls the script")
	assert(files()["src/shared/Module.luau"] == "return 2\n", "into src/")

	edit(function(game)
		add("Script", "Checks", game:GetService("TestService"))
		add("AvatarRules", "DefaultAvatarRules", game:GetService("AvatarSettings")):SetAttribute("Edited", true)
	end)
	assert(#run().left == 2, "work in a service no project mounts is reported")

	writeTestRepo(root)
	edit(function(game)
		add("Folder", "Marks", game:GetService("Workspace"))
		add("Part", "Floor", game:GetService("Workspace")).Transparency = 0.5
		add("Sky", "Sky", game:GetService("Lighting")).StarCount = 100
	end)
	run()
	-- What every save from Studio holds besides, taken from real ones. None of it is work.
	edit(function(game)
		game:GetService("Chat").BubbleChatEnabled = true
		add("StringValue", "InsertionHash", game:GetService("InsertService")).Value = "{hash}"
		local rules = add("AvatarRules", "DefaultAvatarRules", game:GetService("AvatarSettings"))
		add("AvatarBodyRules", "AvatarBodyRules", rules)
		add("Terrain", "Terrain", game:GetService("Workspace")).Decoration = true
		local lighting = game:GetService("Lighting")
		local script = game:GetService("ReplicatedStorage").Shared.Module
		script.ScriptGuid = "{guid}"
		script.SourceAssetId = 1 -- hidden, and in no list
		-- Studio writes the defaults out too.
		local floor = game:GetService("Workspace").Floor
		for _, name in { "Anchored", "CanCollide", "CastShadow", "Color", "TopSurface", "Reflectance" } do
			floor[name] = floor[name]
		end
		game:GetService("Workspace").Marks:Destroy()
		roblox.deserializeModel(MARKED_BY_ENGINE)[1].Parent = game:GetService("Workspace")
		lighting.FogColor = roblox.Color3.fromRGB(192, 192, 192)
		local world = game:GetService("Workspace")
		world.CurrentCamera = add("Camera", "Camera", world)
	end)
	local ordinary = run()
	assert(#ordinary.left == 0, `an ordinary save is pulled whole: {table.concat(ordinary.left, "; ")}`)
	assert(table.concat(ordinary.internal, " "):find("InsertService", 1, true), "and Studio's data is only mentioned")
	local changed = ordinary.changes[1]
	assert(not changed, `without a change to the repo: {changed and changed.path}`)

	-- Studio stores the time as TimeOfDay. A project with a ClockTime must not keep both.
	local clock = readJson(`{root}/run.project.json`)
	clock.tree.Lighting["$properties"].TimeOfDay = nil
	clock.tree.Lighting["$properties"].ClockTime = 14
	put(root, "run.project.json", serde.encode("json", clock))
	edit(function(game)
		local old = game:GetService("Lighting")
		local lighting = add("Lighting", "Lighting", nil)
		lighting.TimeOfDay = "20:00:00"
		old.Parent = nil
		lighting.Parent = game
	end)
	assert(#run().left == 0, "a new time of day is pulled")
	assert(
		readJson(`{root}/run.project.json`).tree.Lighting["$properties"].ClockTime == nil,
		"and replaces the old one"
	)

	edit(function(game)
		editCode(game)
		add("Part", "Twin", game:GetService("Workspace"))
		add("Part", "Twin", game:GetService("Workspace"))
	end)
	refuses("rojo syncback failed", "a failed syncback")
	edit(function(game)
		game:GetService("ReplicatedStorage"):SetAttribute("Place", "lobby")
	end)
	refuses('stamped "lobby"', "another place's file")
	edit(function(game)
		game:GetService("ReplicatedStorage"):SetAttribute("Place", nil)
	end)
	refuses("no place", "a file with no stamp")

	before = files()
	local broken = { { path = "src/new.luau", new = "x" }, { path = "run.project.json/under-a-file", new = "x" } }
	assert(not pcall(apply, root, broken) and same(files(), before), "a failed write puts the rest back")

	fs.removeDir(root)
	print("pull: self test passed")
end

--=============================================================================
-- The command
--=============================================================================

local function list(title: string, lines: { string })
	print(title)
	for index = 1, math.min(#lines, MOST_LINES) do
		print(`  {lines[index]}`)
	end
	if #lines > MOST_LINES then
		print(`  and {#lines - MOST_LINES} more`)
	end
end

local function report(place: string, file: string, options: Options, outcome: Outcome)
	local lines: { string } = {}
	for _, change in outcome.changes do
		local kind = if not change.old then "added  " elseif not change.new then "deleted" else "changed"
		table.insert(lines, `{kind} {change.path}`)
	end
	if #lines == 0 then
		print(`The repo already holds the world in {file}.`)
	else
		list(if options.dryRun then `Pulling {file} would write:` else `Pulled {file}. Review the diff:`, lines)
	end
	if #outcome.internal > 0 then
		print(`Not pulled, because Studio keeps them for itself: {table.concat(outcome.internal, ", ")}`)
	end
	if #outcome.left > 0 then
		print("")
		list(`WARNING: {file} also holds this, which is NOT in the repo:`, outcome.left)
		print("In a service the project does not mount? docs/places.md says how to add one.")
		print("Scripts: CODE=1 pulls them too. Not your edits? Then the file has an older copy: connect")
		print(`'make serve PLACE={place}', save and pull again. Until then do not run 'make place' or 'make dev':`)
		print("they replace the file, and this is the only copy.")
	end
end

if table.find(process.args, "--self-test") then
	selfTest()
	return
end

local place, file = process.args[1], process.args[2]
local options = {
	code = table.find(process.args, "--code") ~= nil,
	dryRun = table.find(process.args, "--dry-run") ~= nil,
}
local problem: string? = nil
if not place or not file or not table.find(PLACES, place) then
	problem = "usage: lune run scripts/pull.luau <lobby|run> <file> [--dry-run] [--code]"
elseif not fs.isFile(file) then
	problem = `{file} does not exist. Stop Play and save the place from Studio first.`
else
	local ok, outcome = pcall(pull, ".", place, file, options, Git.known)
	if ok then
		report(place, file, options, outcome)
		if not options.dryRun then
			local manifest = process.exec("lune", { "run", "scripts/build-run-content.luau" }, { stdio = "inherit" })
			if not manifest.ok then
				stdio.ewrite("pull: the world was pulled, but the Run content manifest could not be rebuilt\n")
				process.exit(1)
			end
		end
		if #outcome.left > 0 then
			process.exit(LEFT_BEHIND)
		end
	else
		problem = tostring(outcome)
	end
end
if problem then
	stdio.ewrite(`pull: {problem}\n`)
	process.exit(1)
end
