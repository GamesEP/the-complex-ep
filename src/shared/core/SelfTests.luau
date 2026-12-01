--!strict
--[[
	The Studio start-up selfTests: every shared module that carries a `selfTest`, found by walking
	rather than listed, so the server bootstrap cannot drift from what `make test` runs. It had:
	a hand-written list there missed six of the modules the offline runner discovers.

	It walks what the offline `shared` and `core` suites walk, by the same rules (see
	scripts/run-tests.luau and docs/testing.md):

	  - `Shared.features`: every ModuleScript, at any depth.
	  - `Shared.core`: every ModuleScript directly in it, and every ModuleScript in a Folder under
	    it except those in SKIP. A ModuleScript's own children are its parts (Config's, Assets'
	    manifest) and are not walked.

	Offline, a nested core module is loaded only when its source defines a `selfTest`. A running
	game cannot read source, so SKIP is the Studio half of that rule, and the `core` suite fails
	when a module this walk would require cannot load without a service — which is how a new one
	ends up here rather than being required at start-up for nothing.
]]

local SelfTests = {}

-- Paths relative to Shared, as the offline runner names them.
SelfTests.SKIP = {
	-- Creates the game's RemoteEvents on the server at require time.
	["core/Net/Remotes"] = true,
} :: { [string]: boolean }

type Found = { path: string, fullName: string, module: ModuleScript }

local function walk(node: Instance, prefix: string, intoModules: boolean, into: { Found })
	for _, child in node:GetChildren() do
		local path = `{prefix}/{child.Name}`
		if child:IsA("ModuleScript") then
			if not SelfTests.SKIP[path] then
				table.insert(into, { path = path, fullName = child:GetFullName(), module = child })
			end
			if intoModules then
				walk(child, path, intoModules, into)
			end
		elseif child:IsA("Folder") then
			walk(child, path, intoModules, into)
		end
	end
end

-- Runs every selfTest under `shared` (ReplicatedStorage.Shared) in full-name order, and errors on
-- the first that fails, naming the module. Returns how many ran.
function SelfTests.run(shared: Instance): number
	local found: { Found } = {}
	walk(shared:WaitForChild("features"), "features", true, found)
	for _, child in shared:WaitForChild("core"):GetChildren() do
		if child:IsA("ModuleScript") then
			table.insert(found, { path = `core/{child.Name}`, fullName = child:GetFullName(), module = child })
		elseif child:IsA("Folder") then
			walk(child, `core/{child.Name}`, false, found)
		end
	end
	table.sort(found, function(a: Found, b: Found): boolean
		return a.fullName < b.fullName
	end)

	local ran = 0
	for _, entry in found do
		local loaded, result = pcall(require, entry.module)
		if not loaded then
			error(`selfTest: could not require {entry.fullName}: {result}`, 0)
		end
		-- rawget: a module whose table errors on an unknown key (Attr's groups do) must not fail
		-- the walk for not having a selfTest.
		local selfTest = if type(result) == "table" then rawget(result, "selfTest") else nil
		if type(selfTest) == "function" then
			local passed, err = pcall(selfTest)
			if not passed then
				error(`selfTest failed in {entry.fullName}: {err}`, 0)
			end
			ran += 1
		end
	end
	return ran
end

return SelfTests
