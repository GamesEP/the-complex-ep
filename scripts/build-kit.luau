--!strict
--[[
	The Lune half of the Blender kit pipeline (docs/kits.md). `scripts/kits.py` drives it.

	  lune run scripts/build-kit.luau assemble <Kit> <meta.json> <fetched.rbxm> <out.rbxmx> [effects.rbxmx]
	  lune run scripts/build-kit.luau check                     # `make kits-check`

	`assemble` turns the model Roblox built from an uploaded FBX into the asset the game clones.
	It keeps Roblox's own MeshParts rather than building new ones: only Roblox's importer computes
	a mesh's collision geometry (`PhysicalConfigData`), and a MeshPart written from scratch here
	would collide as whatever the engine guesses. Everything else is stamped from what Blender
	exported — names, materials, collision, sockets, attributes — so the result does not depend on
	how the importer felt about the FBX that day.

	`check` needs no Blender and no network: every kit asset in `assets/kits/` has a lock entry
	whose hash matches the file, and every file has the shape the game relies on.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = (roblox :: any).Enum
local Instance = roblox.Instance
local Vector3 = roblox.Vector3

local KITS_DIR = "assets/kits"
local MATERIALS = "blender/kits/materials.json"

-- The attribute names `server/features/kits/KitResolver` reads, registered in `shared/core/Attr`
-- as `Attr.Kit`. Spelled out here because Lune cannot require the game's modules.
local ATTR_ASSET = "KitAsset"
local ATTR_VERSION = "KitVersion"
local ATTR_OWNED = "KitOwned"

type PartMeta = {
	name: string,
	-- The Blender object, which is what the importer names the MeshPart. Absent in metadata
	-- written before parts could be renamed with `rbx_name`.
	object: string?,
	material: string?,
	color: { number }?,
	collide: boolean,
	touch: boolean?,
	query: boolean?,
	shadow: boolean,
	transparency: number?,
	reflectance: number?,
	-- Set for an `rbx_box` part: its real box, relative to the pivot (see export_kit.box_frame).
	box: { position: { number }, rotation: { { number } }, size: { number } }?,
	materialOverride: string?,
	colorOverride: string?,
}
type Meta = {
	name: string,
	hash: string,
	parts: { PartMeta },
	sockets: { { name: string, position: { number }, rotation: { { number } } } },
	attributes: { [string]: any },
}

local function fail(message: string): never
	stdio.ewrite(`build-kit: {message}\n`)
	process.exit(1)
	error("unreachable")
end

local function readJson(path: string): any
	if not fs.isFile(path) then
		fail(`{path} does not exist`)
	end
	return serde.decode("json", fs.readFile(path))
end

local function materialFor(part: PartMeta, materials: { [string]: any }): (any, any)
	local mapped = part.material and materials[part.material]
	local materialName = part.materialOverride or (mapped and mapped.material) or "Plastic"
	local material = (Enum.Material :: any)[materialName]
	if material == nil then
		fail(`part {part.name}: '{materialName}' is not a Roblox material`)
	end
	local color
	if part.colorOverride then
		color = Color3.fromHex(part.colorOverride)
	elseif mapped and mapped.color then
		color = Color3.fromHex(mapped.color)
	elseif part.color then
		color = Color3.new(part.color[1], part.color[2], part.color[3])
	else
		color = Color3.fromRGB(163, 162, 165)
	end
	return material, color
end

-- Every MeshPart in what Roblox built, by name. The importer names a MeshPart after the Blender
-- object and nests children inside their parent, so the walk has to go all the way down.
local function meshPartsByName(roots: { any }): { [string]: any }
	local found: { [string]: any } = {}
	local function visit(instance: any)
		if instance:IsA("MeshPart") then
			if found[instance.Name] then
				fail(`the uploaded model has two parts named {instance.Name}`)
			end
			found[instance.Name] = instance
		end
		for _, child in instance:GetChildren() do
			visit(child)
		end
	end
	for _, root in roots do
		visit(root)
	end
	return found
end

local function clearAttributes(instance: any)
	for key in instance:GetAttributes() do
		instance:SetAttribute(key, nil)
	end
end

local function stampPart(part: any, meta: PartMeta, materials: { [string]: any })
	-- Only a SurfaceAppearance (the textures the importer made) is the part's own; welds,
	-- attachments and nested parts the importer left are not.
	for _, child in part:GetChildren() do
		if not child:IsA("SurfaceAppearance") then
			child:Destroy()
		end
	end
	clearAttributes(part)
	local material, color = materialFor(meta, materials)
	part.Name = meta.name
	part.Anchored = true
	part.CanCollide = meta.collide
	part.CanTouch = if meta.touch == nil then meta.collide else meta.touch
	part.CanQuery = if meta.query == nil then true else meta.query
	part.CastShadow = meta.shadow
	part.Material = material
	part.Color = color
	part.Transparency = meta.transparency or 0
	part.Reflectance = meta.reflectance or 0
end

-- Lights and particles cannot be authored in Blender, so a kit keeps them beside its .blend:
-- `blender/kits/<Kit>.effects.rbxmx`, a Folder per asset holding a Folder per part or socket they
-- are copied onto. Returns the serialized folder, for the version stamp.
local function addEffects(model: any, primary: any, effectsPath: string?): string
	if effectsPath == nil or not fs.isFile(effectsPath) then
		return ""
	end
	local roots = roblox.deserializeModel(fs.readFile(effectsPath))
	local folder = roots[1] and roots[1]:FindFirstChild(model.Name)
	if folder == nil then
		return ""
	end
	for _, socketFolder in folder:GetChildren() do
		-- A part of the asset (an effect host: a ParticleEmitter fills its box) or a socket
		-- Attachment (a point).
		local host = model:FindFirstChild(socketFolder.Name) or primary:FindFirstChild(socketFolder.Name)
		if host == nil or not (host:IsA("BasePart") or host:IsA("Attachment")) then
			fail(`{model.Name}: {effectsPath} has effects for {socketFolder.Name}, which the asset does not have`)
		end
		for _, effect in socketFolder:GetChildren() do
			local clone = effect:Clone()
			clone:SetAttribute(ATTR_OWNED, true)
			clone.Parent = host
		end
	end
	-- Referents are random per serialization; without them the text is stable.
	local text = roblox.serializeModel({ folder }, true)
	return (string.gsub(text, 'referent="[^"]*"', ""))
end

local function frameOf(p: { number }, r: { { number } }): any
	return CFrame.new(p[1], p[2], p[3], r[1][1], r[1][2], r[1][3], r[2][1], r[2][2], r[2][3], r[3][1], r[3][2], r[3][3])
end

local function addSocket(primary: any, socket: any)
	local relative = frameOf(socket.position, socket.rotation)
	local attachment = Instance.new("Attachment")
	attachment.Name = socket.name
	attachment:SetAttribute(ATTR_OWNED, true)
	-- The asset's pivot is the origin, so the socket's pivot-relative frame is its world frame.
	attachment.CFrame = primary.CFrame:Inverse() * relative
	attachment.Parent = primary
end

local function assemble(kit: string, metaPath: string, fetchedPath: string, outPath: string, effectsPath: string?)
	local meta: Meta = readJson(metaPath)
	local materials = readJson(MATERIALS)
	local roots = roblox.deserializeModel(fs.readFile(fetchedPath))
	local found = meshPartsByName(roots)

	local model = Instance.new("Model")
	model.Name = meta.name
	local wanted: { [string]: boolean } = {}
	local parts = {}
	for _, partMeta in meta.parts do
		local objectName = partMeta.object or partMeta.name
		local part = found[objectName]
		if part == nil then
			local names = {}
			for name in found do
				table.insert(names, name)
			end
			table.sort(names)
			fail(
				`{meta.name}: part {objectName} is not in what Roblox imported ({table.concat(names, ", ")})`
					.. " — the upload is stale, or a name changed on the way"
			)
		end
		wanted[objectName] = true
		table.insert(parts, { part = part, meta = partMeta })
	end
	for name in found do
		if not wanted[name] then
			fail(`{meta.name}: Roblox imported a part {name} that Blender did not export`)
		end
	end

	-- Reparent every part before stripping any: a part nested in another would otherwise be
	-- destroyed with its parent's leftovers.
	for _, entry in parts do
		entry.part.Parent = model
	end
	for _, entry in parts do
		stampPart(entry.part, entry.meta, materials)
		local box = entry.meta.box
		if box then
			-- The importer turned this box's rotation into vertices. It is invisible, so its mesh
			-- may be stretched; what matters is the Size and turn a ParticleEmitter fills.
			entry.part.CFrame = frameOf(box.position, box.rotation)
			entry.part.Size = Vector3.new(box.size[1], box.size[2], box.size[3])
		end
	end

	-- The root object's part when the root is a mesh (it is exported first), else the first part.
	-- A Model with a PrimaryPart takes its pivot from that part's PivotOffset, not WorldPivot, and
	-- the importer leaves offsets from the FBX hierarchy there: the first Arch came out pivoted at
	-- (0, 0, 6). So the primary's offset is set to land exactly on the asset's origin, the other
	-- parts' cleared, and WorldPivot written too for the tools that read that one instead.
	local primary = parts[1].part
	for _, entry in parts do
		entry.part.PivotOffset = CFrame.new()
	end
	primary.PivotOffset = primary.CFrame:Inverse()
	model.PrimaryPart = primary
	model.WorldPivot = CFrame.new()
	for _, socket in meta.sockets do
		addSocket(primary, socket)
	end
	local effects = addEffects(model, primary, effectsPath)

	local keys = {}
	for key in meta.attributes do
		table.insert(keys, key)
	end
	table.sort(keys)
	for _, key in keys do
		model:SetAttribute(key, meta.attributes[key])
	end
	model:SetAttribute(ATTR_ASSET, `{kit}/{meta.name}`)
	-- An effects edit must reach every placed copy too, so it moves the version like a mesh edit.
	local version = if effects == "" then meta.hash else serde.hash("sha256", meta.hash .. effects)
	model:SetAttribute(ATTR_VERSION, string.sub(version, 1, 12))

	local dir = string.match(outPath, "^(.*)/[^/]+$")
	if dir and not fs.isDir(dir) then
		fs.writeDir(dir)
	end
	fs.writeFile(outPath, roblox.serializeModel({ model }, true))
	print(`build-kit: wrote {outPath} ({#parts} part(s), {#meta.sockets} socket(s))`)
end

local function checkModel(path: string, expectedAsset: string): string?
	local roots = roblox.deserializeModel(fs.readFile(path))
	local model = roots[1]
	if #roots ~= 1 or not model:IsA("Model") then
		return "is not a single Model"
	end
	if model.PrimaryPart == nil then
		return "has no PrimaryPart"
	end
	-- What `Model:GetPivot()` answers when there is a PrimaryPart. Off the origin, every copy placed
	-- by pivot stands somewhere else than Blender put it.
	local pivot = model.PrimaryPart.CFrame * model.PrimaryPart.PivotOffset
	if pivot.Position.Magnitude > 1e-3 or (pivot.LookVector - Vector3.new(0, 0, -1)).Magnitude > 1e-3 then
		return `pivots at {pivot.Position} facing {pivot.LookVector}, not the origin`
	end
	if model:GetAttribute(ATTR_ASSET) ~= expectedAsset then
		return `says it is {tostring(model:GetAttribute(ATTR_ASSET))}, not {expectedAsset}`
	end
	if type(model:GetAttribute(ATTR_VERSION)) ~= "string" then
		return `has no {ATTR_VERSION}`
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("MeshPart") and not string.find(tostring(descendant.MeshContent), "rbxassetid://%d+") then
			return `part {descendant.Name} has no uploaded mesh`
		end
	end
	return nil
end

local function check()
	local problems = {}
	local assetCount = 0
	if not fs.isDir(KITS_DIR) then
		print("build-kit: no kits")
		return
	end
	local kitDirs: { [string]: boolean } = {}
	for _, name in fs.readDir(KITS_DIR) do
		if fs.isDir(`{KITS_DIR}/{name}`) then
			kitDirs[name] = true
		end
	end
	for _, name in fs.readDir(KITS_DIR) do
		local kit = string.match(name, "^(.+)%.lock%.json$")
		if not kit then
			continue
		end
		kitDirs[kit] = nil
		local lock = readJson(`{KITS_DIR}/{name}`)
		local listed: { [string]: boolean } = {}
		for asset, entry in lock.assets do
			listed[`{asset}.rbxmx`] = true
			local path = `{KITS_DIR}/{kit}/{asset}.rbxmx`
			if not fs.isFile(path) then
				table.insert(problems, `{path}: in {name} but missing — run \`make kits KIT={kit}\``)
				continue
			end
			assetCount += 1
			if serde.hash("sha256", fs.readFile(path)) ~= entry.rbxmx then
				table.insert(problems, `{path}: differs from what \`make kits\` wrote — edited by hand?`)
			end
			local problem = checkModel(path, `{kit}/{asset}`)
			if problem then
				table.insert(problems, `{path}: {problem}`)
			end
		end
		if fs.isDir(`{KITS_DIR}/{kit}`) then
			for _, file in fs.readDir(`{KITS_DIR}/{kit}`) do
				if not listed[file] then
					table.insert(problems, `{KITS_DIR}/{kit}/{file}: not in {name} — not written by \`make kits\``)
				end
			end
		end
	end
	for kit in kitDirs do
		table.insert(problems, `{KITS_DIR}/{kit}/: no {kit}.lock.json beside it`)
	end
	if #problems > 0 then
		table.sort(problems)
		stdio.ewrite(`build-kit: {#problems} problem(s) in {KITS_DIR}/:\n`)
		for _, problem in problems do
			stdio.ewrite(`  {problem}\n`)
		end
		process.exit(1)
	end
	print(`build-kit: {assetCount} kit asset(s) in {KITS_DIR}/ match their locks`)
end

local args = process.args
if args[1] == "assemble" and (#args == 5 or #args == 6) then
	assemble(args[2], args[3], args[4], args[5], args[6])
elseif args[1] == "check" and #args == 1 then
	check()
else
	fail("usage: assemble <Kit> <meta.json> <fetched.rbxm> <out.rbxmx> [effects.rbxmx] | check")
end
