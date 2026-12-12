--!strict
--[[
	Pulls a place saved from Studio back into the repo: `make pull PLACE=run INPUT=<file>`.

	  lune run scripts/pull.luau <place> <input.rbxl> [--dry-run] [--code]

	Studio is the authority for everything a place project mounts from `places/<place>/` — the
	world, the lighting, anything a designer adds under a service — and this is the command that
	turns a Studio save into a diff somebody can review. It is `rojo syncback` plus the two
	things syncback alone gets wrong for a tracked repo:

	  1. Rojo stamps a fresh random id on every Model that has a PrimaryPart, so each pull
	     rewrites every map whether or not anybody touched it. Files that differ only by those
	     ids are put back byte for byte, which leaves `git status` listing what changed.
	  2. The place file carries a copy of every script as of whenever it was built, and syncback
	     would write those over `src/` — reverting any commit made since. Git is the authority
	     for code (`make serve` pushes it into Studio), so `src/` is put back unless `--code`
	     asks for a script edited in Studio to be pulled too.
	  3. A map edited in Studio can reference new meshes, so the Run content manifest is rebuilt
	     (`scripts/build-run-content.luau`) rather than left to fail `make check` later.

	See docs/places.md.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local stdio = require("@lune/stdio")

local PLACES = { lobby = true, run = true }

local function fail(message: string): never
	stdio.ewrite(`pull: {message}\n`)
	return process.exit(1)
end

local function isModelFile(name: string): boolean
	return name:match("%.rbxmx?$") ~= nil
end

local function snapshot(dir: string, into: { [string]: string })
	if not fs.isDir(dir) then
		return
	end
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			snapshot(path, into)
		elseif isModelFile(name) then
			into[path] = fs.readFile(path)
		end
	end
end

-- The same instances as XML, with Rojo's per-pull ids replaced by the order they are met in.
-- Only ever compared, never written: the bytes on disk stay Rojo's own.
local function canonical(bytes: string): string?
	local ok, instances = pcall(roblox.deserializeModel, bytes)
	if not ok then
		return nil
	end
	local renamed: { [string]: string } = {}
	local count = 0
	local function visit(instance: any)
		local attributes = instance:GetAttributes()
		local names: { string } = {}
		for name in attributes do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local value = attributes[name]
			if type(value) == "string" and (name == "Rojo_Id" or name:find("^Rojo_Target_") ~= nil) then
				if not renamed[value] then
					count += 1
					renamed[value] = `id-{count}`
				end
				instance:SetAttribute(name, renamed[value])
			end
		end
		for _, child in instance:GetChildren() do
			visit(child)
		end
	end
	for _, instance in instances do
		visit(instance)
	end
	local serialized, xml = pcall(roblox.serializeModel, instances, true)
	return if serialized then xml else nil
end

local CODE_ROOT = "src"

local function snapshotAll(dir: string, into: { [string]: string })
	for _, name in fs.readDir(dir) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			snapshotAll(path, into)
		else
			into[path] = fs.readFile(path)
		end
	end
end

-- Puts `src/` back exactly as it was. Returns how many files the Studio copy disagreed on.
local function restoreCode(before: { [string]: string }): number
	local after: { [string]: string } = {}
	snapshotAll(CODE_ROOT, after)
	local differing = 0
	for path, old in before do
		if after[path] ~= old then
			differing += 1
			local parent = path:match("^(.*)/[^/]+$")
			if parent and not fs.isDir(parent) then
				fs.writeDir(parent)
			end
			fs.writeFile(path, old)
		end
	end
	for path in after do
		if before[path] == nil then
			differing += 1
			fs.removeFile(path)
		end
	end
	return differing
end

local function restoreUntouched(before: { [string]: string }): number
	local restored = 0
	for path, old in before do
		if fs.isFile(path) then
			local new = fs.readFile(path)
			if new ~= old then
				local was, now = canonical(old), canonical(new)
				if was ~= nil and was == now then
					fs.writeFile(path, old)
					restored += 1
				end
			end
		end
	end
	return restored
end

local place = process.args[1]
local input = process.args[2]
local dryRun = table.find(process.args, "--dry-run") ~= nil
local withCode = table.find(process.args, "--code") ~= nil

if not place or not PLACES[place] then
	fail("usage: lune run scripts/pull.luau <lobby|run> <input.rbxl> [--dry-run] [--code]")
end
if not input or not fs.isFile(input) then
	fail(`{input or "<input>"} does not exist — stop Play and save the place from Studio first`)
end

local project = `{place}.project.json`
local before: { [string]: string } = {}
snapshot(`places/{place}`, before)
local codeBefore: { [string]: string } = {}
if not withCode and not dryRun then
	snapshotAll(CODE_ROOT, codeBefore)
end

local arguments = { "syncback", project, "--input", input }
if dryRun then
	table.insert(arguments, "--list")
	table.insert(arguments, "--dry-run")
else
	table.insert(arguments, "--non-interactive")
end
local result = process.exec("rojo", arguments, { stdio = "inherit" })
if not result.ok then
	fail(`rojo syncback failed for {project}`)
end
if dryRun then
	process.exit(0)
end

if not withCode then
	local differing = restoreCode(codeBefore)
	if differing > 0 then
		print(`pull: {differing} file(s) under src/ differ in the Studio file and were NOT pulled`)
		print("      (git owns code; rerun with CODE=1 if a script was edited in Studio on purpose)")
	end
end

local restored = restoreUntouched(before)
if restored > 0 then
	print(`pull: {restored} model file(s) differed only by Rojo's per-pull ids and were left as they were`)
end

local manifest = process.exec("lune", { "run", "scripts/build-run-content.luau" }, { stdio = "inherit" })
if not manifest.ok then
	fail("could not rebuild the Run content manifest")
end

print("")
print(`Pulled {input} into places/{place}/ and {project}. Review before committing:`)
print(`  git status --short places/{place} {project}{if withCode then " src" else ""}`)
