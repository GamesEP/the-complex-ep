--!strict
--[[
	The rules for a placed copy of a Blender kit asset, with no instance in them (docs/kits.md).

	A map authored in Studio holds *copies* of kit assets, and Blender owns what those copies look
	like. `server/features/kits/KitResolver` reads the live values and asks this which copies are
	stale and what a fresh one keeps from the old.
]]

local KitRef = {}

-- "<Kit>/<Asset>", the `KitAsset` attribute's value. Both halves are file names, so neither can
-- hold a slash; anything else is a hand-typed value that names nothing.
function KitRef.parse(ref: unknown): (string?, string?)
	if type(ref) ~= "string" then
		return nil, nil
	end
	local kit, asset = string.match(ref, "^([%w_]+)/([%w_]+)$")
	return kit, asset
end

-- A copy with no version predates versions or was hand-made: refreshing it is always safe,
-- because the template is what Blender says the asset is.
function KitRef.needsRefresh(placedVersion: unknown, templateVersion: unknown): boolean
	return type(placedVersion) ~= "string" or placedVersion ~= templateVersion
end

-- The fresh copy's attributes. The template's win — they are what Blender exported, the identity
-- included — and anything set on the placed copy in Studio that the template does not define
-- survives, so a per-copy setting is not lost each time the asset changes.
function KitRef.mergeAttributes(placed: { [string]: any }, template: { [string]: any }): { [string]: any }
	local merged = table.clone(template)
	for key, value in placed do
		if merged[key] == nil then
			merged[key] = value
		end
	end
	return merged
end

local function testParse()
	local kit, asset = KitRef.parse("Crypt/Pillar_Broken")
	assert(kit == "Crypt" and asset == "Pillar_Broken", "a kit ref splits into kit and asset")
	assert(KitRef.parse("Crypt") == nil, "an asset with no kit names nothing")
	assert(KitRef.parse("Crypt/Sub/Pillar") == nil, "a nested path names nothing")
	assert(KitRef.parse("Crypt/Pillar Broken") == nil, "a name with a space is not a file name")
	assert(KitRef.parse(42) == nil, "a number names nothing")
	assert(KitRef.parse(nil) == nil, "no attribute names nothing")
end

local function testRefresh()
	assert(not KitRef.needsRefresh("abc123", "abc123"), "the current version stays")
	assert(KitRef.needsRefresh("abc123", "def456"), "an old version is replaced")
	assert(KitRef.needsRefresh(nil, "def456"), "a copy with no version is replaced")
end

local function testMerge()
	local merged = KitRef.mergeAttributes(
		{ KitAsset = "Crypt/Old", KitVersion = "old", Breakable = true, Hp = 1 },
		{ KitAsset = "Crypt/Pillar", KitVersion = "new", Hp = 50 }
	)
	assert(merged.KitAsset == "Crypt/Pillar" and merged.KitVersion == "new", "the template's identity wins")
	assert(merged.Hp == 50, "a value Blender exported wins over the placed copy's")
	assert(merged.Breakable == true, "a value only set in Studio survives the refresh")
end

function KitRef.selfTest()
	testParse()
	testRefresh()
	testMerge()
end

return KitRef
