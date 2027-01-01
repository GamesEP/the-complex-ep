--!strict
--[[
	Compares where a design page and the game put the same elements
	(docs/ui-design-system.md, "Designing a screen", step 4).

	  lune run scripts/compare-ui.luau <design.txt> <studio.txt> [tolerance] [anchor]

	Both files hold `Name x y w h` lines in design units: one from `ui-mockups/tools/measure.sh`, one
	from `ui-mockups/tools/measure-studio.luau`. Only names in both are compared. Exits 1 when a
	number differs by more than the tolerance (default 2 units). With an anchor name, positions are
	measured from that element instead of from the room.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

type Rect = { number }

local function read(path: string): { [string]: Rect }
	local rects = {}
	for line in fs.readFile(path):gmatch("[^\n]+") do
		local name, x, y, w, h = line:match("^(%S+)%s+(-?[%d%.]+)%s+(-?[%d%.]+)%s+(-?[%d%.]+)%s+(-?[%d%.]+)")
		if name then
			rects[name] = { tonumber(x) :: number, tonumber(y) :: number, tonumber(w) :: number, tonumber(h) :: number }
		end
	end
	return rects
end

local designPath, studioPath = process.args[1], process.args[2]
assert(designPath and studioPath, "usage: compare-ui.luau <design.txt> <studio.txt> [tolerance]")
local tolerance = tonumber(process.args[3]) or 2
local design, studio = read(designPath), read(studioPath)

-- A viewport a pixel off changes the scale step and so the room; measured from an element both
-- sides have (a window), the layout inside it is the same.
local anchor = process.args[4]
if anchor then
	for _, rects in { design, studio } do
		local origin = rects[anchor]
		assert(origin, `anchor {anchor} is not in both lists`)
		local x, y = origin[1], origin[2]
		for _, rect in rects do
			rect[1] -= x
			rect[2] -= y
		end
	end
end

local names = {}
local onlyDesign = {}
for name in design do
	if studio[name] then
		table.insert(names, name)
	else
		table.insert(onlyDesign, name)
	end
end
table.sort(names)
table.sort(onlyDesign)

local FIELDS = { "x", "y", "w", "h" }
local failures = 0
for _, name in names do
	local a, b = design[name], studio[name]
	local off = {}
	for index, field in FIELDS do
		local delta = b[index] - a[index]
		if math.abs(delta) > tolerance then
			table.insert(off, string.format("%s %+.1f", field, delta))
		end
	end
	if #off > 0 then
		failures += 1
		print(
			string.format(
				"DIFF  %-28s design %.1f,%.1f %.1fx%.1f  game %.1f,%.1f %.1fx%.1f  (%s)",
				name,
				a[1],
				a[2],
				a[3],
				a[4],
				b[1],
				b[2],
				b[3],
				b[4],
				table.concat(off, ", ")
			)
		)
	end
end
for _, name in onlyDesign do
	print(`MISSING  {name} is in the design and not in the game`)
end

if #names == 0 then
	print("FAIL  no element of the design is in the game's list: wrong screen, wrong state or untagged page")
	process.exit(1)
end

if failures > 0 or #onlyDesign > 0 then
	print(`\n{failures} of {#names} element(s) differ by more than {tolerance} unit(s); {#onlyDesign} missing.`)
	process.exit(1)
end
print(`OK — {#names} element(s) within {tolerance} unit(s).`)
