--!strict
--[[
	Finds the props in the Studio-owned worlds that are built from loose parts, and plans turning
	each into a copy of one shared Blender kit asset (docs/kits.md, "Converting part-built props").

	  lune run scripts/kitify-maps.luau [--out temp/kitify]

	Read-only: it reads the pulled place files under `places/` and writes three files to `--out`.
	  assets.json      one entry per distinct prop, its parts relative to its pivot (for Blender)
	  effects.rbxmx    the lights and particles those parts carried, per asset and socket
	  placements.json  every copy: its map, folder, name, asset, pivot, and the parts it replaces
	The map edit itself happens in Studio (`scripts/kitify-apply.luau`), never in these files.

	A prop is found by name (`RULES`): the worlds were generated with names like
	`NorthBanner_3_Cloth`, so `NorthBanner_3` is one banner. Two copies are the same asset when
	every part matches relative to the copy's pivot, under one of four 90° turns — so the banners
	on the north and west walls are one asset, and a banner of another size is a second one.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local MAPS = {
	{ place = "lobby", file = "places/lobby/Workspace/World/ComplexHub.rbxm" },
	{ place = "run", file = "places/run/Workspace/Maps/ComplexArena.rbxm" },
	{ place = "run", file = "places/run/Workspace/Maps/ComplexArenaCorridor.rbxm" },
	{ place = "run", file = "places/run/Workspace/Maps/ComplexArenaCross.rbxm" },
	{ place = "run", file = "places/run/Workspace/Maps/ComplexArenaReactor.rbxm" },
	{ place = "run", file = "places/run/Workspace/Maps/ComplexArenaVault.rbxm" },
}

-- Folders whose parts are left alone: code finds the Run's blast door by part name and animates
-- it (RunDirector), the bounds are invisible walls, and the Gothic dressing is already one mesh
-- per prop.
local EXCLUDED_FOLDERS = { BlastDoor = true, Bounds = true, GothicDressing = true }

-- A whole folder that is one prop. Parts a name rule claims first (a torch on a pillar) are not
-- part of it.
local FOLDER_RULES: { { pattern: string, kind: string } } = {
	{ pattern = "^CathedralPillar_", kind = "CathedralPillar" },
	{ pattern = "^CoverBunker_", kind = "CoverBunker" },
	{ pattern = "^ObservationBay$", kind = "ApseBay" },
	{ pattern = "^SectorElevator$", kind = "ElevatorGate" },
}

type Rule = (name: string) -> (string?, string?)

local function prefix(pattern: string, kind: string): Rule
	return function(name)
		local key = string.match(name, pattern)
		if key then
			return kind, key
		end
		return nil, nil
	end
end

-- `<Side>Merlon_<n>` and `<Side>MerlonCap_<n>` are one merlon: a key built from two captures.
local function paired(pattern: string, kind: string, build: (string, string) -> string): Rule
	return function(name)
		local a, b = string.match(name, pattern)
		if a and b then
			return kind, build(a, b)
		end
		return nil, nil
	end
end

local function fixed(pattern: string, kind: string, key: string): Rule
	return function(name)
		if string.match(name, pattern) then
			return kind, key
		end
		return nil, nil
	end
end

local RULES: { Rule } = {
	prefix("^(%a*Torch_%w+)_%a+$", "WallTorch"),
	prefix("^(%a*Banner_%d+)_", "Banner"),
	prefix("^(%a*Banner%u)_", "Banner"),
	prefix("^(%a*Window_%d+)_", "LancetWindow"),
	prefix("^(%a*Window%u)_", "LancetWindow"),
	prefix("^(Brazier%w+)_%a+$", "Brazier"),
	prefix("^(CandleAltar%u_%u)_", "CandleAltar"),
	paired("^(CandleAltar)%a+_(%d+)$", "CandleAltarHub", function(a, b)
		return `{a}_{b}`
	end),
	prefix("^(HubAltarCandles%u_%d+)_", "CandleTrio"),
	prefix("^(Tomb%u_%u)_", "Tomb"),
	paired("^(CryptGrate)%a+_(%d+)", "CryptGrate", function(a, b)
		return `{a}_{b}`
	end),
	prefix("^(Crypt%u%u)_", "CryptShrine"),
	prefix("^(Chest%u+_%w+)", "Chest"),
	fixed("^HubOakChest%a+$", "HubChest", "HubOakChest"),
	prefix("^(Bollard%u_%-?%d+)", "Bollard"),
	paired("^(Quad)%a+_(%-?%d+_%-?%d+)$", "QuadInlay", function(a, b)
		return `{a}_{b}`
	end),
	prefix("^(NorthWeaponRack%u)_", "WeaponRack"),
	paired("^(%a+)Merlon%a*_(%-?[%d%.]+)$", "Merlon", function(a, b)
		return `{a}Merlon_{b}`
	end),
	paired("^(%a+)Buttress%a*_(%d+)$", "Buttress", function(a, b)
		return `{a}Buttress_{b}`
	end),
	paired("^(%a+)Pinnacle_(%d+)$", "Buttress", function(a, b)
		return `{a}Buttress_{b}`
	end),
	paired("^(%a+)StonePier_(%d+)$", "PostFinial", function(a, b)
		return `{a}Post_{b}`
	end),
	paired("^(%a+)Post_(%-?%d+)$", "PostFinial", function(a, b)
		return `{a}Post_{b}`
	end),
	paired("^(%a+)PostFinial_(%-?%d+)$", "PostFinial", function(a, b)
		return `{a}Post_{b}`
	end),
	paired("^(%a+)_(%u%u)", "Belfry", function(a, b)
		local isBelfry = a == "WatchTower" or a == "WatchTowerCorbel" or string.sub(a, 1, 6) == "Belfry"
		return if isBelfry then `Belfry_{b}` else ""
	end),
	paired("^(Column)%a*_(%d+)", "HubColumn", function(a, b)
		return `{a}_{b}`
	end),
	fixed("^CenterDais", "CenterDais", "CenterDais"),
	fixed("^CenterSigil", "CenterDais", "CenterDais"),
	fixed("^CenterBrassSeal$", "CenterDais", "CenterDais"),
	fixed("^DaisMedallion", "CenterDais", "CenterDais"),
	fixed("^StagingDais", "StagingDais", "StagingDais"),
	fixed("^DaisSigil", "StagingDais", "StagingDais"),
	fixed("^DaisBrass", "StagingDais", "StagingDais"),
	fixed("^Apse", "ApseBayHub", "ApseBay"),
	fixed("^WestRose", "ApseBayHub", "ApseBay"),
	fixed("^WestApse", "ApseBayHub", "ApseBay"),
	fixed("^ObsGlass$", "ApseBayHub", "ApseBay"),
}

-- The arena's dais curbs belong to its dais, the Lobby's to its staging dais: same names.
local function daisCurb(name: string, root: string): (string?, string?)
	if string.match(name, "^DaisCurb%u$") then
		if root == "ComplexHub" then
			return "StagingDais", "StagingDais"
		end
		return "CenterDais", "CenterDais"
	end
	return nil, nil
end

local EFFECT_CLASSES = { PointLight = true, ParticleEmitter = true, SpotLight = true, SurfaceLight = true }

local function classify(part: any, folder: any, folderKind: string?, rootName: string): (string?, string?)
	local kind, key = daisCurb(part.Name, rootName)
	if kind then
		return kind, key
	end
	for _, rule in RULES do
		kind, key = rule(part.Name)
		if kind and key and key ~= "" then
			return kind, key
		end
	end
	if folderKind then
		return folderKind, folder.Name
	end
	return nil, nil
end

--------------------------------------------------------------------------------------------------
-- Signatures: what makes two copies the same asset
--------------------------------------------------------------------------------------------------

local function r(x: number, step: number): string
	local v = math.floor(x / step + 0.5) * step
	if math.abs(v) < step / 2 then
		v = 0
	end
	return string.format("%.3f", v)
end

local function colorHex(c: any): string
	return string.format(
		"%02X%02X%02X",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5)
	)
end

local function baseComponent(partName: string, key: string): string
	local rest = partName
	-- Strip the instance key where the name starts with it, then any numeric suffixes.
	local escaped = string.gsub(key, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
	rest = string.gsub(rest, "^" .. escaped .. "_?", "")
	rest = string.gsub(rest, "_%-?[%d%.]+", "")
	rest = string.gsub(rest, "%-?%d+$", "")
	rest = string.gsub(rest, "[^%w]", "")
	if rest == "" then
		return "Body"
	end
	return rest
end

local function effectsSignature(part: any): string
	local lines = {}
	for _, child in part:GetChildren() do
		if EFFECT_CLASSES[child.ClassName] then
			local xml = roblox.serializeModel({ child:Clone() }, true)
			xml = string.gsub(xml, 'referent="[^"]*"', "")
			table.insert(lines, child.ClassName .. ":" .. serde.hash("sha256", xml):sub(1, 10))
		end
	end
	table.sort(lines)
	return table.concat(lines, ",")
end

-- Two copies are the same asset when their parts coincide within this many studs. The worlds
-- were generated in floating point, and identical windows differ by 0.01 here and there.
local TOLERANCE = 0.05

type PartRec = {
	part: any,
	component: string,
	-- Shape, material, colour and flags: must be equal. Geometry is compared separately.
	look: string,
	rel: any,
	-- The part's shape as points in the pivot frame: a block's 8 corners, a ball's centre, a
	-- cylinder's two end centres. Comparing points rather than CFrame and Size is what makes a
	-- 5.4 x 2.8 block equal to a 2.8 x 5.4 one turned a quarter: the same box, written two ways.
	points: { any },
	extent: { number },
}

local function lookOf(part: any): string
	return table.concat({
		tostring(part.Shape),
		tostring(part.Material),
		colorHex(part.Color),
		r(part.Transparency, 0.01),
		r(part.Reflectance, 0.01),
		tostring(part.CanCollide),
		tostring(part.CanQuery),
		tostring(part.CanTouch),
		tostring(part.CastShadow),
		effectsSignature(part),
	}, "|")
end

local function pointsOf(rel: any, part: any): ({ any }, { number })
	local size = part.Size
	local half = size / 2
	local shape = tostring(part.Shape)
	-- Roblox keeps an uneven Ball's Size but draws a sphere of its smallest axis, and a Cylinder
	-- round at the smaller of Y and Z, so that is all that is compared of them.
	if shape == "Enum.PartType.Ball" then
		return { rel.Position }, { math.min(size.X, size.Y, size.Z) }
	elseif shape == "Enum.PartType.Cylinder" then
		local d = math.min(size.Y, size.Z)
		return { rel * Vector3.new(half.X, 0, 0), rel * Vector3.new(-half.X, 0, 0) }, { size.X, d }
	end
	local points = {}
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				table.insert(points, rel * Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
			end
		end
	end
	local extent = { size.X, size.Y, size.Z }
	table.sort(extent)
	return points, extent
end

local function describeIn(parts: { any }, key: string, frame: any): ({ PartRec }, any)
	-- Pivot: this frame's rotation, at the bottom centre of the copy's bounding box in it.
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, part in parts do
		local points = pointsOf(frame:Inverse() * part.CFrame, part)
		for _, p in points do
			lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
			hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
		end
	end
	local base = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
	local pivot = frame * CFrame.new(base)
	local recs: { PartRec } = {}
	for _, part in parts do
		local rel = pivot:Inverse() * part.CFrame
		local points, extent = pointsOf(rel, part)
		table.insert(recs, {
			part = part,
			component = baseComponent(part.Name, key),
			look = lookOf(part),
			rel = rel,
			points = points,
			extent = extent,
		})
	end
	return recs, pivot
end

-- Every point of `a` lies within TOLERANCE of a point of `b` (and the counts agree).
local function samePoints(a: { any }, b: { any }): boolean
	if #a ~= #b then
		return false
	end
	for _, p in a do
		local found = false
		for _, q in b do
			if (p - q).Magnitude <= TOLERANCE then
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

local function samePart(a: PartRec, b: PartRec): boolean
	if a.look ~= b.look or #a.extent ~= #b.extent then
		return false
	end
	for i, v in a.extent do
		if math.abs(v - b.extent[i]) > TOLERANCE then
			return false
		end
	end
	return samePoints(a.points, b.points)
end

-- Pairs every part of one copy with an unused, equal part of the other.
local function sameCopy(a: { PartRec }, b: { PartRec }): boolean
	if #a ~= #b then
		return false
	end
	local used = {}
	for _, ra in a do
		local found = false
		for j, rb in b do
			if not used[j] and samePart(ra, rb) then
				used[j] = true
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

-- Orientation-free: which parts a copy is made of, ignoring where they are.
local function partsKey(parts: { any }): string
	local looks = {}
	for _, part in parts do
		table.insert(looks, lookOf(part))
	end
	table.sort(looks)
	return table.concat(looks, "\n")
end

local function volume(part: any): number
	return part.Size.X * part.Size.Y * part.Size.Z
end

-- The yaw a copy's frames are built on: its largest visible part's most horizontal axis, modulo
-- a quarter turn. Four quarter turns of it are tried against every candidate asset, so a copy
-- turned 90° on the other wall still matches.
local function baseYaw(parts: { any }): number
	local anchor = parts[1]
	for _, part in parts do
		local visible = part.Transparency < 1
		if visible and (anchor.Transparency >= 1 or volume(part) > volume(anchor)) then
			anchor = part
		end
	end
	local cf = anchor.CFrame
	local axis = cf.RightVector
	for _, v in { cf.LookVector, cf.UpVector } do
		if math.abs(v.Y) < math.abs(axis.Y) then
			axis = v
		end
	end
	local yaw = math.atan2(axis.X, axis.Z)
	return yaw % (math.pi / 2)
end

type Asset = { name: string, kind: string, count: number, recs: { PartRec } }

-- The asset this copy is a copy of, and the pivot to place it at; or a new asset.
local function matchAsset(candidates: { Asset }, parts: { any }, key: string): (Asset?, { PartRec }, any)
	local yaw = baseYaw(parts)
	local first, firstPivot = nil, nil
	for turn = 0, 3 do
		local frame = CFrame.Angles(0, yaw + turn * math.pi / 2, 0)
		local recs, pivot = describeIn(parts, key, frame)
		if turn == 0 then
			first, firstPivot = recs, pivot
		end
		for _, asset in candidates do
			if sameCopy(recs, asset.recs) then
				return asset, recs, pivot
			end
		end
	end
	return nil, first :: { PartRec }, firstPivot
end

--------------------------------------------------------------------------------------------------
-- Collect, group, and write
--------------------------------------------------------------------------------------------------

local function argOut(): string
	local args = process.args
	for i, arg in args do
		if arg == "--out" and args[i + 1] then
			return args[i + 1]
		end
	end
	return "temp/kitify"
end

local function eligible(part: any): (boolean, string?)
	if part.ClassName ~= "Part" then
		return false, "not a plain Part"
	end
	for _, child in part:GetChildren() do
		if not EFFECT_CLASSES[child.ClassName] then
			return false, `has a {child.ClassName}`
		end
	end
	return true, nil
end

local function cfArray(cf: any): { number }
	return { cf:GetComponents() }
end

local outDir = argOut()
local buckets: { [string]: { Asset } } = {}
local assetList: { Asset } = {}
local perKind: { [string]: number } = {}
local maps = {}
local report = { unmatched = {} :: { [string]: number }, skipped = {} :: { string } }

for _, mapInfo in MAPS do
	local root = roblox.deserializeModel(fs.readFile(mapInfo.file))[1]
	local instances: { [string]: { kind: string, key: string, folder: any, parts: { any } } } = {}
	local order: { string } = {}
	local function walk(folder: any, path: string, folderKind: string?)
		for _, child in folder:GetChildren() do
			if child:IsA("Folder") then
				if not EXCLUDED_FOLDERS[child.Name] then
					local kind = nil
					for _, rule in FOLDER_RULES do
						if string.match(child.Name, rule.pattern) then
							kind = rule.kind
						end
					end
					walk(child, if path == "" then child.Name else `{path}/{child.Name}`, kind)
				end
			elseif child:IsA("BasePart") and folder ~= root then
				local kind, key = classify(child, folder, folderKind, root.Name)
				if kind and key then
					local id = `{path}|{key}`
					if not instances[id] then
						instances[id] = { kind = kind, key = key, folder = folder, parts = {} }
						table.insert(order, id)
					end
					table.insert(instances[id].parts, child)
				else
					local family = string.gsub(string.gsub(child.Name, "_%-?[%d%.]+", "#"), "%-?%d+$", "#")
					report.unmatched[family] = (report.unmatched[family] or 0) + 1
				end
			end
		end
	end
	walk(root, "", nil)

	local placements = {}
	for _, id in order do
		local inst = instances[id]
		local ok, why = true, nil
		for _, part in inst.parts do
			ok, why = eligible(part)
			if not ok then
				why = `{part.Name} {why}`
				break
			end
		end
		if #inst.parts < 2 then
			ok, why = false, "a single part"
		end
		if not ok then
			table.insert(report.skipped, `{mapInfo.file}: {id} ({why})`)
			continue
		end
		local bucket = `{inst.kind}\n{partsKey(inst.parts)}`
		local candidates = buckets[bucket] or {}
		buckets[bucket] = candidates
		local asset, recs, pivot = matchAsset(candidates, inst.parts, inst.key)
		if not asset then
			perKind[inst.kind] = (perKind[inst.kind] or 0) + 1
			local name = if perKind[inst.kind] == 1 then inst.kind else `{inst.kind}_{perKind[inst.kind]}`
			local created: Asset = { name = name, kind = inst.kind, count = 0, recs = recs }
			table.insert(candidates, created)
			table.insert(assetList, created)
			asset = created
		end
		assert(asset)
		asset.count += 1
		local partList = {}
		for _, rec in recs do
			table.insert(
				partList,
				{ name = rec.part.Name, position = { rec.part.CFrame.X, rec.part.CFrame.Y, rec.part.CFrame.Z } }
			)
		end
		local containerPath = string.match(id, "^(.-)|") :: string
		table.insert(placements, {
			folder = containerPath,
			name = inst.key,
			asset = asset.name,
			pivot = cfArray(pivot),
			parts = partList,
		})
	end
	table.insert(maps, { place = mapInfo.place, file = mapInfo.file, root = root.Name, instances = placements })
end

-- assets.json and effects.rbxmx: the first copy of each asset is its definition.
local assetsOut = {}
local effectsRoot = roblox.Instance.new("Folder")
effectsRoot.Name = "Effects"
for _, asset in assetList do
	local parts = {}
	local socketCount: { [string]: number } = {}
	local assetEffects = roblox.Instance.new("Folder")
	assetEffects.Name = asset.name
	for _, rec in asset.recs do
		local part = rec.part
		local socket = nil
		local effects = {}
		for _, child in part:GetChildren() do
			if EFFECT_CLASSES[child.ClassName] then
				table.insert(effects, child)
			end
		end
		if #effects > 0 then
			socketCount[rec.component] = (socketCount[rec.component] or 0) + 1
			local n = socketCount[rec.component]
			-- `Fx` keeps a socket's name clear of the merged mesh named after the same part.
			socket = if n == 1 then `Fx{rec.component}` else `Fx{rec.component}{n}`
			local socketFolder = roblox.Instance.new("Folder")
			socketFolder.Name = socket
			for _, effect in effects do
				effect:Clone().Parent = socketFolder
			end
			socketFolder.Parent = assetEffects
		end
		table.insert(parts, {
			component = rec.component,
			shape = string.match(tostring(part.Shape), "%.(%w+)$"),
			size = { part.Size.X, part.Size.Y, part.Size.Z },
			cframe = cfArray(rec.rel),
			material = string.match(tostring(part.Material), "%.(%w+)$"),
			color = colorHex(part.Color),
			transparency = part.Transparency,
			reflectance = part.Reflectance,
			collide = part.CanCollide,
			query = part.CanQuery,
			touch = part.CanTouch,
			shadow = part.CastShadow,
			socket = socket,
		})
	end
	if #assetEffects:GetChildren() > 0 then
		assetEffects.Parent = effectsRoot
	end
	table.insert(assetsOut, { name = asset.name, kind = asset.kind, copies = asset.count, parts = parts })
end

if not fs.isDir(outDir) then
	fs.writeDir(outDir)
end
fs.writeFile(`{outDir}/assets.json`, serde.encode("json", { assets = assetsOut }, true))
fs.writeFile(`{outDir}/placements.json`, serde.encode("json", { maps = maps }, true))
fs.writeFile(`{outDir}/effects.rbxmx`, roblox.serializeModel({ effectsRoot }, true))

-- The report: what became what, and what was left as loose parts.
local converted, copies = 0, 0
for _, map in maps do
	copies += #map.instances
	for _, inst in map.instances do
		converted += #inst.parts
	end
end
print(`kitify: {#assetsOut} asset(s), {copies} copies replacing {converted} parts`)
for _, asset in assetsOut do
	print(string.format("  %-22s %3d copies  %3d parts", asset.name, asset.copies, #asset.parts))
end
local families = {}
for family, n in report.unmatched do
	table.insert(families, `{family}x{n}`)
end
table.sort(families)
print(`left as loose parts: {table.concat(families, "  ")}`)
for _, line in report.skipped do
	print(`skipped: {line}`)
end
