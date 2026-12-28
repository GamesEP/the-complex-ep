--!strict
--[[
	What a Studio save holds that the repo does not: the check behind `make pull`.

	Syncback skips what it does not know, or was told to ignore, without a word. So after a pull the
	repo is built again and every instance, property, attribute and tag of the save is looked up in
	that build. Whatever is missing or different was not pulled.

	It cannot see a value Lune cannot read (`Instance.Capabilities`, terrain colours) or a property
	newer than Lune's list of them. See docs/places.md.
]]

local roblox = require("@lune/roblox")

local Leftovers = {}

export type Leftover = {
	path: string,
	what: string,
	source: string?, -- of the script that was left behind, when that is all that differs
}

-- A save holds some fifty services, and in most of them Studio and the engine only keep notes for
-- themselves, more with every version. So work is what is in a service the project mounts, or in
-- one of these, which no place mounts but somebody can edit: Avatar Settings has its own window in
-- Studio, and TestService holds scripts. `Chat` is not one: it set up the chat that
-- TextChatService replaced, and Studio changes its properties by itself.
local EDITED_BY_HAND = { "AvatarSettings", "TestService" }

type Ignored = { [string]: { string } }

-- What Studio puts in every place. While nobody has changed one, it is not work.
local MADE_BY_STUDIO = { "AvatarRules", "StarterCharacterScripts", "Terrain" }

-- One step of a colour channel. Defaults are rounded, and a save has the exact step.
local COLOR_STEP = 1 / 256

-- Derived, or the instance's place in the tree, which the walk itself compares.
local SKIPPED = { Parent = true, Name = true, CurrentCamera = true, UniqueId = true, HistoryId = true }

local database = roblox.getReflectionDatabase()
local namesOf: { [string]: { string } } = {}
local hiddenNames: { [string]: boolean } = {}

local function propertiesOf(className: string): { string }
	if namesOf[className] then
		return namesOf[className]
	end
	local names: { string } = {}
	local class = database:GetClass(className)
	while class do
		for name, property in class.Properties do
			local tags = property.Tags
			if not SKIPPED[name] and not table.find(tags, "ReadOnly") and not table.find(tags, "Deprecated") then
				table.insert(names, name)
				hiddenNames[name] = table.find(tags, "Hidden") ~= nil
			end
		end
		class = if class.Superclass then database:GetClass(class.Superclass) else nil
	end
	table.sort(names)
	namesOf[className] = names
	return names
end

local function get(instance: any, name: string): any
	return instance[name]
end

local function read(instance: any, name: string): any
	-- One without a value and without a known default raises.
	local ok, value = pcall(get, instance, name)
	if not ok then
		return nil
	end
	-- A reference points into its own tree, so two of them are compared by where they point.
	return if typeof(value) == "Instance" then value:GetFullName() else value
end

local function sameValue(a: any, b: any): boolean
	if typeof(a) == "Color3" and typeof(b) == "Color3" then
		return math.max(math.abs(a.R - b.R), math.abs(a.G - b.G), math.abs(a.B - b.B)) < COLOR_STEP
	end
	if typeof(a) == "Content" and typeof(b) == "Content" then
		-- No image and an empty address are the same.
		return (a.Uri or "") == (b.Uri or "")
	end
	return a == b or (a ~= a and b ~= b)
end

local function isIgnored(ignored: Ignored, instance: any, property: string): boolean
	for className, names in ignored do
		if table.find(names, property) and instance:IsA(className) then
			return true
		end
	end
	return false
end

-- The names of what differs in the instance itself, children aside.
local function differences(saved: any, built: any, ignored: Ignored): { string }
	local found: { string } = {}
	for _, name in propertiesOf(saved.ClassName) do
		-- A value the file does not have cannot be left behind: a save has `TimeOfDay` and leaves
		-- `ClockTime`, the same thing, out.
		local value = read(saved, name)
		if value ~= nil and not sameValue(value, read(built, name)) and not isIgnored(ignored, saved, name) then
			table.insert(found, name)
		end
	end
	local before, after = saved:GetAttributes(), built:GetAttributes()
	for _, side in { before, after } do
		for name in side do
			-- Rojo's own, which carry a reference from one file to another, and the engine's own:
			-- nobody else can set an attribute that starts with RBX.
			local isTheirs = name == "Rojo_Id" or name:find("^Rojo_Target_") ~= nil or name:find("^RBX") ~= nil
			local label = `attribute {name}`
			if not isTheirs and not sameValue(before[name], after[name]) and not table.find(found, label) then
				table.insert(found, label)
			end
		end
	end
	local tags, builtTags = saved:GetTags(), built:GetTags()
	table.sort(tags)
	table.sort(builtTags)
	if table.concat(tags, "\0") ~= table.concat(builtTags, "\0") then
		table.insert(found, "tags")
	end
	return found
end

type Unused = { [string]: { any } }

local function keyOf(instance: any): string
	return `{instance.ClassName}\0{instance.Name}`
end

local function byKey(instances: { any }): Unused
	local grouped: Unused = {}
	for _, instance in instances do
		local key = keyOf(instance)
		grouped[key] = grouped[key] or {}
		table.insert(grouped[key], instance)
	end
	return grouped
end

-- Takes the sibling that matches `child` exactly out of `unused`: several may share a name.
local takeSame: (unused: Unused, child: any, ignored: Ignored) -> boolean

-- Whether `b` has everything `a` does.
local function isSame(a: any, b: any, ignored: Ignored): boolean
	if a.ClassName ~= b.ClassName or a.Name ~= b.Name or #differences(a, b, ignored) > 0 then
		return false
	end
	local unused = byKey(b:GetChildren())
	for _, child in a:GetChildren() do
		if not takeSame(unused, child, ignored) then
			return false
		end
	end
	return true
end

function takeSame(unused: Unused, child: any, ignored: Ignored): boolean
	local candidates = unused[keyOf(child)] or {}
	for index, candidate in candidates do
		if isSame(child, candidate, ignored) then
			table.remove(candidates, index)
			return true
		end
	end
	return false
end

-- Whether Studio made this instance and nobody has changed it, or anything in it.
function Leftovers.isUntouched(instance: any): boolean
	if not table.find(MADE_BY_STUDIO, instance.ClassName) then
		return false
	end
	local function isDefault(part: any): boolean
		for _, name in differences(part, roblox.Instance.new(part.ClassName), {}) do
			-- Grass, which new places have on. It shows nowhere until somebody sculpts.
			if part.ClassName ~= "Terrain" or name ~= "Decoration" then
				return false
			end
		end
		for _, child in part:GetChildren() do
			-- The rules in AvatarRules are always there. A child of the other two is somebody's.
			if part.ClassName ~= "AvatarRules" or not isDefault(child) then
				return false
			end
		end
		return true
	end
	return isDefault(instance)
end

-- The project's `$properties` for a service, without what syncback gets wrong or only repeats.
function Leftovers.tidyProperties(service: any, properties: { [string]: any }): { [string]: any }
	local kept: { [string]: any } = {}
	local untouched = roblox.Instance.new(service.ClassName)
	local names = propertiesOf(service.ClassName)
	for name, value in properties do
		local saved = read(service, name)
		local isKnown = table.find(names, name) ~= nil
		-- Syncback keeps what was in the project and is not in the save, such as a `ClockTime` beside
		-- the new `TimeOfDay`.
		local isStale = isKnown and saved == nil
		local isDefault = isKnown and typeof(saved) == "Color3" and sameValue(saved, read(untouched, name))
		if not (isStale or isDefault) then
			kept[name] = value
		end
	end
	return kept
end

-- Everything in `saved` that `built` does not have, and the names of the services that hold
-- something, or of hidden properties, that are nobody's work. `ignored` is `syncbackRules.ignoreProperties`.
function Leftovers.find(saved: any, built: any, ignored: Ignored): ({ Leftover }, { string })
	local found: { Leftover } = {}
	local internal: { string } = {}
	local function note(what: string)
		if not table.find(internal, what) then
			table.insert(internal, what)
		end
	end

	local function missing(instance: any)
		if Leftovers.isUntouched(instance) then
			return
		end
		local children = instance:GetChildren()
		-- A folder is what is in it: one that went away in git with old scripts is no loss.
		if instance.ClassName == "Folder" and #children > 0 then
			for _, child in children do
				missing(child)
			end
			return
		end
		local isScript = instance:IsA("LuaSourceContainer") and #children == 0
		table.insert(found, {
			path = instance:GetFullName(),
			what = `the {instance.ClassName}`,
			source = if isScript then instance.Source else nil,
		})
	end

	local function compare(a: any, b: any)
		local names: { string } = {}
		for _, name in differences(a, b, ignored) do
			-- Nobody sees a hidden property in Studio, so nobody edited it there.
			if hiddenNames[name] then
				note(`{a.ClassName}.{name}`)
			else
				table.insert(names, name)
			end
		end
		if #names > 0 then
			table.insert(found, {
				path = a:GetFullName(),
				what = table.concat(names, ", "),
				source = if #names == 1 and names[1] == "Source" then a.Source else nil,
			})
		end
		local unused = byKey(b:GetChildren())
		local changed: { any } = {}
		for _, child in a:GetChildren() do
			-- The camera is where somebody was looking, not work.
			local isCamera = a.ClassName == "Workspace" and child == a.CurrentCamera
			if not isCamera and not takeSame(unused, child, ignored) then
				table.insert(changed, child)
			end
		end
		for _, child in changed do
			local other = table.remove(unused[keyOf(child)] or {}, 1)
			if other then
				compare(child, other)
			else
				missing(child)
			end
		end
	end

	for _, service in saved:GetChildren() do
		local other = built:FindFirstChildOfClass(service.ClassName)
		if other or table.find(EDITED_BY_HAND, service.ClassName) then
			compare(service, other or roblox.Instance.new(service.ClassName))
		else
			-- Lune calls a class it does not know "Instance", and has nothing to compare it with.
			local isKnown = service.ClassName ~= "Instance"
			local hasData = isKnown and #differences(service, roblox.Instance.new(service.ClassName), {}) > 0
			if hasData or #service:GetChildren() > 0 then
				note(service.Name)
			end
		end
	end
	return found, internal
end

return Leftovers
