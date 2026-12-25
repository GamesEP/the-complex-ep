--!strict
--[[
	What the server accepts from a client's Diagnostic batch, field by field.

	The batch is untrusted input headed for persistent storage, so nothing here trusts a shape:
	every field is re-read and re-clipped, the batch is capped, and a malformed entry ends the
	batch with a reason rather than a partial write of somebody's junk. `LogSink.onClientReport`
	records what this accepts, in order, then refuses with the reason. See docs/telemetry.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local ClientReport = {}

-- Long enough for every area and code the client writes; short enough that a key in the
-- causes table cannot be used to store anything.
local MAX_AREA = 24
local MAX_CODE = 48
-- They are a key in what gets stored, and every one the client writes is a plain name.
local NAME = "^[%w%-_%.]+$"

export type Entry = {
	area: string,
	code: string,
	detail: string,
	-- The client's own `k=v` field text, clipped. Stored under `from` beside the identity the
	-- server stamps, never as the fields table itself.
	fields: string,
	count: number,
}

-- The entries to record, in order, and the reason to refuse the batch if one turned up. Entries
-- before a malformed one are still returned: they were valid, and the original handler recorded
-- them before it reached the bad one.
function ClientReport.parse(batch: any): ({ Entry }, string?)
	local entries: { Entry } = {}
	if type(batch) ~= "table" then
		return entries, "not a list"
	end
	for _, item in ipairs(batch) do
		if #entries >= Config.DIAG_CLIENT_BATCH then
			break
		end
		if type(item) ~= "table" then
			return entries, "entry not a table"
		end
		local area, code = item.area, item.code
		if type(area) ~= "string" or type(code) ~= "string" or #area > MAX_AREA or #code > MAX_CODE then
			return entries, "bad area/code"
		end
		if not area:match(NAME) or not code:match(NAME) then
			return entries, "bad area/code"
		end
		local count = tonumber(item.count) or 1
		if count ~= count or count < 1 or count > 1e9 then
			return entries, "bad count"
		end
		table.insert(entries, {
			area = area,
			code = code,
			detail = if type(item.detail) == "string" then item.detail else "",
			fields = if type(item.fields) == "string" then item.fields:sub(1, Config.DIAG_MAX_DETAIL) else "",
			count = math.floor(count),
		})
	end
	return entries, nil
end

function ClientReport.selfTest()
	local function entry(overrides: { [string]: any }): { [string]: any }
		local e: { [string]: any } = { area = "ui", code = "atlas-full", detail = "d", fields = "k=v", count = 3 }
		for k, v in overrides do
			e[k] = v
		end
		return e
	end

	-- Not a list at all.
	local none, why = ClientReport.parse("junk")
	assert(#none == 0 and why == "not a list", "a non-table batch is refused")

	-- A clean entry comes through with every field re-read.
	local ok, okWhy = ClientReport.parse({ entry({ count = 2.7 }) })
	assert(okWhy == nil and #ok == 1, "a clean entry is accepted")
	assert(ok[1].area == "ui" and ok[1].code == "atlas-full" and ok[1].detail == "d", "fields carried over")
	assert(ok[1].fields == "k=v" and ok[1].count == 2, "count floored, fields kept")

	-- Defaults: no count is one, a non-string detail or fields is empty.
	local defaults = ClientReport.parse({ entry({ count = "nope", detail = 5, fields = {} }) })
	assert(defaults[1].count == 1 and defaults[1].detail == "" and defaults[1].fields == "", "defaults")

	-- The fields text is clipped to DIAG_MAX_DETAIL.
	local long = ClientReport.parse({ entry({ fields = string.rep("x", Config.DIAG_MAX_DETAIL + 50) }) })
	assert(#long[1].fields == Config.DIAG_MAX_DETAIL, "fields clipped")

	-- Every malformed shape ends the batch with its reason, keeping what came before it.
	local cases: { { any } } = {
		{ "entry not a table", "string" },
		{ "bad area/code", entry({ area = 7 }) },
		{ "bad area/code", entry({ code = false }) },
		{ "bad area/code", entry({ area = string.rep("a", MAX_AREA + 1) }) },
		{ "bad area/code", entry({ code = string.rep("c", MAX_CODE + 1) }) },
		{ "bad area/code", entry({ code = "" }) },
		{ "bad area/code", entry({ code = "a\255b" }) },
		{ "bad count", entry({ count = 0 }) },
		{ "bad count", entry({ count = 2e9 }) },
		{ "bad count", entry({ count = 0 / 0 }) },
	}
	for i, case in cases do
		local got, reason = ClientReport.parse({ entry({}), case[2], entry({}) })
		assert(reason == case[1], `case {i}: expected "{case[1]}", got {tostring(reason)}`)
		assert(#got == 1, `case {i}: the entry before the bad one is kept, the one after is not read`)
	end

	-- At the limits, still accepted.
	local edge = ClientReport.parse({
		entry({ area = string.rep("a", MAX_AREA), code = string.rep("c", MAX_CODE), count = 1e9 }),
	})
	assert(#edge == 1 and edge[1].count == 1e9, "area, code and count at their limits are accepted")

	-- The cap: anything past DIAG_CLIENT_BATCH is not read, malformed or not.
	local batch: { any } = {}
	for _ = 1, Config.DIAG_CLIENT_BATCH do
		table.insert(batch, entry({}))
	end
	table.insert(batch, "past the cap")
	local capped, cappedWhy = ClientReport.parse(batch)
	assert(#capped == Config.DIAG_CLIENT_BATCH and cappedWhy == nil, "batch capped before validating the rest")
end

return ClientReport
