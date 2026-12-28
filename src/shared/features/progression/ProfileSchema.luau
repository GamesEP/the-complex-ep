--!strict
--[[
	What a saved player profile is, and when a loaded one cannot be trusted (plans/roadmap.md
	RP-04). Pure: loading, locking and saving are the server's.
]]

local Progression = require(script.Parent.Progression)

local ProfileSchema = {}

export type ProfileData = {
	version: number,
	revision: number, -- raised by saveAsync and the smoke test; proves which copy a server loaded
	progression: Progression.Profile, -- nested: what Progression.buy takes and returns
	blessings: { charges: { [string]: number }, armed: { [string]: string } }, -- armed: slot -> blessing id
	boostEndsAt: number, -- os.time(), 0 = none
	groupRevives: number,
	feats: { [string]: boolean }, -- the ones done; an id this build does not know is kept
	featRevives: number, -- teammates rescued, counted up to what the feat asks for
	weeklyTrial: number, -- last week paid, 0 = none
	clears: number, -- runs won; the first one unlocks the protocols
	purchaseIds: { string },
}

export type Fault = "newer" | "malformed"

-- Raise only when the meaning of an existing field changes. A new field needs no bump, and a bump
-- locks out every server still on the old build.
ProfileSchema.VERSION = 1

-- STEPS[n] rewrites a version n profile, in place, into version n + 1.
local STEPS: { [number]: (any) -> () } = {}

function ProfileSchema.empty(): ProfileData
	return {
		version = ProfileSchema.VERSION,
		revision = 0,
		progression = Progression.emptyProfile(),
		blessings = { charges = {}, armed = {} },
		boostEndsAt = 0,
		groupRevives = 0,
		feats = {},
		featRevives = 0,
		weeklyTrial = 0,
		clears = 0,
		purchaseIds = {},
	}
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, child in pairs(value) do
		out[key] = deepCopy(child)
	end
	return out
end

function ProfileSchema.copy(data: ProfileData): ProfileData
	return deepCopy(data)
end

-- Whether two copies of a profile hold the same data.
function ProfileSchema.isSame(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, child in pairs(a) do
		if not ProfileSchema.isSame(child, b[key]) then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- A whole, finite number >= 0. NaN fails the floor comparison.
local function isCount(value: any): boolean
	return type(value) == "number" and value >= 0 and value < math.huge and value == math.floor(value)
end

local function isTrue(value: any): boolean
	return value == true
end

-- A data store cannot save a string that is not UTF-8.
local function isString(value: any): boolean
	return type(value) == "string" and utf8.len(value) ~= nil
end

local function isMap(value: any, holds: (any) -> boolean): boolean
	if type(value) ~= "table" then
		return false
	end
	for key, child in pairs(value) do
		if not isString(key) or not holds(child) then
			return false
		end
	end
	return true
end

-- Strings at 1..n with no gaps: the data store cannot save any other shape as an array.
local function isStringList(value: any): boolean
	if type(value) ~= "table" then
		return false
	end
	local count = 0
	for _ in pairs(value) do
		count += 1
	end
	for index = 1, count do
		if not isString(value[index]) then
			return false
		end
	end
	return true
end

-- Whether `data` can be saved and loaded again. Only the fields this build knows are checked; a
-- newer build's extras pass through. `version` is for the self test.
function ProfileSchema.isValid(data: any, version: number?): boolean
	local progression, blessings = data.progression, data.blessings
	return data.version == (version or ProfileSchema.VERSION)
		and type(progression) == "table"
		and type(blessings) == "table"
		and isCount(progression.currency)
		and isMap(progression.nodes, isTrue)
		and isMap(progression.abilities, isTrue)
		and isMap(progression.perks, isTrue)
		and isMap(blessings.charges, isCount)
		and isMap(blessings.armed, isString)
		and isCount(data.revision)
		and isCount(data.boostEndsAt)
		and isCount(data.groupRevives)
		and isCount(data.weeklyTrial)
		and isCount(data.clears)
		and isMap(data.feats, isTrue)
		and isCount(data.featRevives)
		and isStringList(data.purchaseIds)
end

-- Adds what `defaults` has and `data` lacks. A value of the wrong type is left for `isValid`.
local function fill(data: any, defaults: any)
	for key, default in pairs(defaults) do
		if data[key] == nil then
			data[key] = default
		elseif type(data[key]) == "table" and type(default) == "table" then
			fill(data[key], default)
		end
	end
end

-- The usable copy of a loaded profile, or why it cannot be used. Never changes `raw`: on a fault
-- the caller saves the original back untouched. `version` and `steps` are for the self test.
function ProfileSchema.prepare(raw: any, version: number?, steps: { [number]: (any) -> () }?): (ProfileData?, Fault?)
	if type(raw) ~= "table" then
		return nil, "malformed"
	end
	-- A table too deep or cyclic to copy overflows the stack.
	local copied, data = pcall(deepCopy, raw)
	if not copied then
		return nil, "malformed"
	end
	local current = version or ProfileSchema.VERSION
	local saved = data.version
	if not isCount(saved) or saved < 1 then
		return nil, "malformed"
	end
	if saved > current then
		return nil, "newer"
	end

	local migrations = steps or STEPS
	-- A missing step errors here too, so a bump without one refuses instead of half-loading.
	local migrated = pcall(function()
		for from = saved, current - 1 do
			migrations[from](data)
		end
	end)
	if not migrated then
		return nil, "malformed"
	end
	data.version = current

	fill(data, ProfileSchema.empty())
	if not ProfileSchema.isValid(data, current) then
		return nil, "malformed"
	end
	return data, nil
end

--=============================================================================
-- Self test
--=============================================================================

local function testLoading()
	local fresh = ProfileSchema.prepare(ProfileSchema.empty())
	assert(
		fresh and fresh.progression.currency == 0 and fresh.version == ProfileSchema.VERSION,
		"an empty profile is valid"
	)

	local old: any = {
		version = 1,
		progression = { currency = 90, nodes = { vitality_1 = true } },
		feats = { retired = true },
		later = { 7 },
	}
	local filled = ProfileSchema.prepare(old)
	assert(filled and filled.progression.currency == 90 and filled.progression.nodes.vitality_1, "saved values survive")
	assert(filled.clears == 0, "a profile saved before the protocols has won nothing yet")
	assert(filled.groupRevives == 0 and next(filled.progression.perks) == nil, "a field added later starts empty")
	assert(filled.featRevives == 0, "a profile saved before the Hazañas has rescued nobody")
	assert(filled.feats.retired and ProfileSchema.isValid(filled), "a feat this build does not know is saved again")
	assert((filled :: any).later[1] == 7, "a field this build does not know is kept")
	assert(old.groupRevives == nil and filled.progression ~= old.progression, "the loaded table is never changed")
end

local function testRefusals()
	local function fault(change: (any) -> ()): string?
		local data: any = ProfileSchema.empty()
		change(data)
		return select(2, ProfileSchema.prepare(data))
	end
	assert(fault(function(d)
		d.version = ProfileSchema.VERSION + 1
	end) == "newer", "an older server refuses a newer profile")
	assert(fault(function(d)
		d.version = "1"
	end) == "malformed", "a version must be a whole number")
	assert(fault(function(d)
		d.progression.currency = "90"
	end) == "malformed", "currency is a number")
	assert(fault(function(d)
		d.progression.currency = -1
	end) == "malformed", "currency is never negative")
	assert(fault(function(d)
		d.clears = 0.5
	end) == "malformed", "wins are whole")
	assert(fault(function(d)
		d.progression.nodes = { vitality_1 = 1 }
	end) == "malformed", "owned means true")
	assert(fault(function(d)
		d.blessings.charges = { edge = 0.5 }
	end) == "malformed", "charges are whole")
	assert(fault(function(d)
		d.purchaseIds = { 5 }
	end) == "malformed", "purchase ids are strings")
	assert(fault(function(d)
		d.feats = { ["\255"] = true }
	end) == "malformed", "text the data store cannot save is refused")
	assert(select(2, ProfileSchema.prepare("x")) == "malformed", "a profile is a table")
	assert(fault(function(d)
		d.later = d
	end) == "malformed", "a table that cannot be copied is refused, not thrown")
end

local function testIsValid()
	local data: any = ProfileSchema.empty()
	data.later = { 7 }
	assert(ProfileSchema.isValid(data), "a field this build does not know is allowed")
	data.progression.currency = 0 / 0
	assert(not ProfileSchema.isValid(data), "NaN is not a currency")
	data.progression.currency = 0
	data.version += 1
	assert(not ProfileSchema.isValid(data), "a version the next load would refuse")
end

local function testIsSame()
	local data = ProfileSchema.empty()
	data.progression.nodes.vitality_1 = true
	local other = ProfileSchema.copy(data)
	assert(ProfileSchema.isSame(data, other), "a copy holds the same")
	other.progression.nodes.vitality_2 = true
	assert(not ProfileSchema.isSame(data, other), "something added is a difference")
	assert(not ProfileSchema.isSame(other, data), "and so is something missing")
end

local function testMigration()
	-- Add, then multiply: a step repeated or out of order gives another number.
	local steps = {
		[1] = function(d: any)
			d.groupRevives += 2
		end,
		[2] = function(d: any)
			d.groupRevives *= 5
		end,
	}
	local moved = ProfileSchema.prepare(ProfileSchema.empty(), 3, steps)
	assert(moved and moved.version == 3 and moved.groupRevives == 10, "each step runs once, in order")
	local broken = {
		[1] = function()
			error("x")
		end,
	}
	assert(select(2, ProfileSchema.prepare(ProfileSchema.empty(), 2, broken)) == "malformed", "a failed step refuses")
end

function ProfileSchema.selfTest()
	testLoading()
	testRefusals()
	testIsValid()
	testIsSame()
	testMigration()
end

return ProfileSchema
