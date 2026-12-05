--!strict
--[[
	Generates the Studio-only `Workspace.EditorPreview` showcase (`temp/EditorPreview.rbxmx`) and
	the local dev Rojo project (`.dev.project.json`) from `default.project.json` + `assets/models/`.

	Option A (see `docs/editor-preview.md`):
	  - Lets developers inspect the Hub, all 5 Arenas, all Gothic enemies, all bosses, all 46
	    GothicProps, weapons, drops, projectiles, and VFX prefabs directly in Studio Edit mode.
	  - Both outputs are gitignored build artifacts; `default.project.json`, `game.rbxl`, CI, and
	    published servers stay untouched with zero duplicate geometry.
	  - `WorldBuilder.build()` destroys `Workspace.EditorPreview` on server boot so pressing Play
	    always runs the clean live `(0, 0, 0)` world with zero runtime cost.

	Usage:
	  lune run scripts/generate-editor-preview.luau [--project default.project.json]
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local Color3 = roblox.Color3
local UDim2 = roblox.UDim2
local Font = roblox.Font
local Enum = roblox.Enum

local MODELS_DIR = "assets/models"
local PROPS_DIR = "assets/models/GothicProps"
local PREVIEW_OUT = "temp/EditorPreview.rbxmx"
local DEV_PROJECT_OUT = ".dev.project.json"

local MAP_ORDER = {
	"ComplexHub.rbxmx",
	"ComplexArena.rbxmx",
	"ComplexArenaCross.rbxmx",
	"ComplexArenaReactor.rbxmx",
	"ComplexArenaCorridor.rbxmx",
	"ComplexArenaVault.rbxmx",
}

local MAP_X_POSITIONS: { [string]: number } = {
	["ComplexHub.rbxmx"] = 0,
	["ComplexArena.rbxmx"] = 180,
	["ComplexArenaCross.rbxmx"] = 400,
	["ComplexArenaReactor.rbxmx"] = 620,
	["ComplexArenaCorridor.rbxmx"] = 840,
	["ComplexArenaVault.rbxmx"] = 1060,
}

local NON_ENEMY_PREFIX_EXACT: { [string]: boolean } = {
	["EnemyBattleAxe.rbxmx"] = true,
}

local PLINTH_COLOR = Color3.fromRGB(34, 31, 36)
local SIGN_BG = Color3.fromRGB(22, 19, 25)
local SIGN_TEXT = Color3.fromRGB(236, 206, 140)
local PLINTH_TOP_Y = 0.5

local function parseProjectArg(): string
	local project = "default.project.json"
	local args = process.args
	local i = 1
	while i <= #args do
		if args[i] == "--project" and args[i + 1] then
			project = args[i + 1]
			i += 2
		else
			error(`unknown argument '{args[i]}' (usage: [--project <file>])`, 0)
		end
	end
	return project
end

local function listRbxmx(dir: string): { string }
	local out: { string } = {}
	if not fs.isDir(dir) then
		return out
	end
	for _, entry in fs.readDir(dir) do
		if string.sub(entry, -6) == ".rbxmx" and fs.isFile(`{dir}/{entry}`) then
			table.insert(out, entry)
		end
	end
	table.sort(out)
	return out
end

local function makeFolder(name: string, parent: any): any
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function makePlinth(name: string, centerX: number, centerZ: number, width: number, depth: number, parent: any)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.Slate
	p.Color = PLINTH_COLOR
	p.Size = Vector3.new(width, 1, depth)
	p.CFrame = CFrame.new(centerX, PLINTH_TOP_Y - 0.5, centerZ)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
end

local function makeSign(text: string, pos: any, width: number, height: number, parent: any)
	local board = Instance.new("Part")
	board.Name = `Label_{text}`
	board.Anchored = true
	board.CanCollide = false
	board.CastShadow = false
	board.Material = Enum.Material.SmoothPlastic
	board.Color = SIGN_BG
	board.Size = Vector3.new(width, height, 0.4)
	board.CFrame = CFrame.new(pos)
	board.Parent = parent

	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Top } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `Gui_{face.Name}`
		gui.Face = face
		gui.CanvasSize = Vector2.new(width * 24, height * 24)
		gui.LightInfluence = 0
		gui.AlwaysOnTop = false
		gui.Parent = board

		local label = Instance.new("TextLabel")
		label.Name = "Title"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = text
		label.TextColor3 = SIGN_TEXT
		label.TextScaled = true
		label.FontFace = Font.new("rbxasset://fonts/families/Fondamento.json")
		label.Parent = gui
	end
end

local function collectAll(root: any): { any }
	local items = root:GetDescendants()
	table.insert(items, root)
	return items
end

-- Computes an axis-aligned bounding box from every BasePart's oriented CFrame and Size.
local function modelBounds(root: any): (boolean, number, number, number, number, number, number)
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local found = false

	for _, inst in collectAll(root) do
		if inst:IsA("BasePart") then
			local okCf, cf = pcall(function()
				return inst.CFrame
			end)
			local okSz, sz = pcall(function()
				return inst.Size
			end)
			if okCf and okSz and cf and sz then
				found = true
				local p = cf.Position
				local rx, ry, rz =
					cf.RightVector * (sz.X * 0.5), cf.UpVector * (sz.Y * 0.5), cf.LookVector * (sz.Z * 0.5)
				local ex = math.abs(rx.X) + math.abs(ry.X) + math.abs(rz.X)
				local ey = math.abs(rx.Y) + math.abs(ry.Y) + math.abs(rz.Y)
				local ez = math.abs(rx.Z) + math.abs(ry.Z) + math.abs(rz.Z)
				minX = math.min(minX, p.X - ex)
				maxX = math.max(maxX, p.X + ex)
				minY = math.min(minY, p.Y - ey)
				maxY = math.max(maxY, p.Y + ey)
				minZ = math.min(minZ, p.Z - ez)
				maxZ = math.max(maxZ, p.Z + ez)
			end
		end
	end

	return found, minX, maxX, minY, maxY, minZ, maxZ
end

local function translateModel(root: any, dx: number, dy: number, dz: number)
	local offset = CFrame.new(dx, dy, dz)
	for _, inst in collectAll(root) do
		if inst:IsA("BasePart") then
			local okCf, cf = pcall(function()
				return inst.CFrame
			end)
			if okCf and cf then
				inst.CFrame = offset * cf
			end
			pcall(function()
				inst.Anchored = true
			end)
		elseif inst:IsA("Model") then
			local okPivot, wp = pcall(function()
				return inst.WorldPivot
			end)
			if okPivot and wp then
				pcall(function()
					inst.WorldPivot = offset * wp
				end)
			end
		end
	end
end

local function loadModel(path: string, fallbackName: string): any?
	local roots = roblox.deserializeModel(fs.readFile(path))
	if #roots == 0 then
		return nil
	end
	if #roots == 1 then
		return roots[1]
	end
	local wrapper = Instance.new("Model")
	wrapper.Name = fallbackName
	for _, r in roots do
		r.Parent = wrapper
	end
	return wrapper
end

local function placeGrounded(path: string, targetX: number, targetY: number, targetZ: number, parent: any): boolean
	local stem = string.sub(path:match("([^/]+)$") or path, 1, -7)
	local root = loadModel(path, stem)
	if not root then
		return false
	end
	local found, minX, maxX, minY, _maxY, minZ, maxZ = modelBounds(root)
	if found then
		local cx = (minX + maxX) * 0.5
		local cz = (minZ + maxZ) * 0.5
		translateModel(root, targetX - cx, targetY - minY, targetZ - cz)
	else
		translateModel(root, targetX, targetY, targetZ)
	end
	root.Parent = parent
	return true
end

local function placeGrid(
	files: { string },
	baseDir: string,
	startX: number,
	startZ: number,
	cols: number,
	stepX: number,
	stepZ: number,
	title: string,
	parent: any
): number
	if #files == 0 then
		return 0
	end
	local rows = math.ceil(#files / cols)
	local actualCols = math.min(#files, cols)
	local width = (actualCols - 1) * stepX + stepX + 8
	local depth = (rows - 1) * stepZ + stepZ + 8
	local centerX = startX + (actualCols - 1) * stepX * 0.5
	local centerZ = startZ + (rows - 1) * stepZ * 0.5

	makePlinth(`Plinth_{title}`, centerX, centerZ, width, depth, parent)
	makeSign(title, Vector3.new(centerX, 10, startZ - stepZ * 0.5 - 3), math.min(width, 46), 4.5, parent)

	local placed = 0
	for index, filename in files do
		local col = (index - 1) % cols
		local row = math.floor((index - 1) / cols)
		local x = startX + col * stepX
		local z = startZ + row * stepZ
		if placeGrounded(`{baseDir}/{filename}`, x, PLINTH_TOP_Y, z, parent) then
			placed += 1
		end
	end
	return placed
end

local function populateMaps(topFiles: { string }, parent: any): (number, { [string]: boolean })
	local used: { [string]: boolean } = {}
	local ordered: { string } = {}
	local available: { [string]: boolean } = {}
	for _, f in topFiles do
		available[f] = true
	end
	for _, f in MAP_ORDER do
		if available[f] then
			table.insert(ordered, f)
			used[f] = true
		end
	end
	for _, f in topFiles do
		if not used[f] and (string.sub(f, 1, 12) == "ComplexArena" or string.sub(f, 1, 10) == "ComplexHub") then
			table.insert(ordered, f)
			used[f] = true
		end
	end

	local placed = 0
	local extraX = 1280
	for _, filename in ordered do
		local x = MAP_X_POSITIONS[filename]
		if x == nil then
			x = extraX
			extraX += 220
		end
		local root = loadModel(`{MODELS_DIR}/{filename}`, string.sub(filename, 1, -7))
		if root then
			-- Maps already have their floor top aligned to Y = 0; preserve vertical placement.
			translateModel(root, x, 0, 0)
			root.Parent = parent
			local signZ = if filename == "ComplexHub.rbxmx" then 48 else 98
			makeSign(string.sub(filename, 1, -7), Vector3.new(x, 12, signZ), 34, 5, parent)
			placed += 1
		end
	end
	return placed, used
end

local function writeDevProject(baseProjectPath: string)
	local project = serde.decode("json", fs.readFile(baseProjectPath))
	project.tree = project.tree or {}
	project.tree.Workspace = project.tree.Workspace or {}
	project.tree.Workspace.EditorPreview = {
		["$path"] = PREVIEW_OUT,
	}
	fs.writeFile(DEV_PROJECT_OUT, serde.encode("json", project, true) .. "\n")
end

local function main()
	local baseProject = parseProjectArg()
	local topFiles = listRbxmx(MODELS_DIR)
	local propFiles = listRbxmx(PROPS_DIR)

	local preview = Instance.new("Folder")
	preview.Name = "EditorPreview"

	local mapsFolder = makeFolder("01_Maps", preview)
	local mapCount, used = populateMaps(topFiles, mapsFolder)

	local enemies: { string } = {}
	local bosses: { string } = {}
	local projVfx: { string } = {}
	local weaponsDrops: { string } = {}

	for _, filename in topFiles do
		if used[filename] then
			continue
		end
		if string.sub(filename, 1, 4) == "Boss" then
			table.insert(bosses, filename)
		elseif string.sub(filename, 1, 5) == "Enemy" and not NON_ENEMY_PREFIX_EXACT[filename] then
			table.insert(enemies, filename)
		elseif string.sub(filename, 1, 10) == "Projectile" or string.sub(filename, 1, 3) == "Vfx" then
			table.insert(projVfx, filename)
		else
			table.insert(weaponsDrops, filename)
		end
	end

	local enemyCount =
		placeGrid(enemies, MODELS_DIR, -40, 125, 10, 14, 18, `ENEMIES ({#enemies})`, makeFolder("02_Enemies", preview))
	local bossCount =
		placeGrid(bosses, MODELS_DIR, 130, 134, 4, 28, 28, `BOSSES ({#bosses})`, makeFolder("03_Bosses", preview))
	local propCount = placeGrid(
		propFiles,
		PROPS_DIR,
		-40,
		180,
		10,
		20,
		20,
		`GOTHIC PROPS ({#propFiles})`,
		makeFolder("04_GothicProps", preview)
	)
	local weaponCount = placeGrid(
		weaponsDrops,
		MODELS_DIR,
		190,
		180,
		6,
		16,
		16,
		`WEAPONS & DROPS ({#weaponsDrops})`,
		makeFolder("05_WeaponsAndDrops", preview)
	)
	local vfxCount = placeGrid(
		projVfx,
		MODELS_DIR,
		190,
		242,
		6,
		22,
		22,
		`PROJECTILES & VFX ({#projVfx})`,
		makeFolder("06_ProjectilesAndVfx", preview)
	)

	if not fs.isDir("temp") then
		fs.writeDir("temp")
	end
	-- Serialize as XML (.rbxmx) rather than binary (.rbxm): binary format shares one property
	-- chunk across every ParticleEmitter in the file and zero-fills newer Studio-only
	-- NumberSequence fields (e.g. AlphaErosion) with `0 0 0 0 0 0`, which Rojo rejects on sync.
	fs.writeFile(PREVIEW_OUT, roblox.serializeModel({ preview }, true))
	writeDevProject(baseProject)

	local total = mapCount + enemyCount + bossCount + propCount + weaponCount + vfxCount
	print(
		`editor-preview: wrote {PREVIEW_OUT} + {DEV_PROJECT_OUT}`
			.. ` ({total} models: {mapCount} maps, {enemyCount} enemies, {bossCount} bosses,`
			.. ` {propCount} props, {weaponCount} weapons/drops, {vfxCount} projectiles/VFX)`
	)
end

main()
