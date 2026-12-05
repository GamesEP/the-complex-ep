--!strict
--[[
	Mounts the combat arena on server start by cloning the tracked `.rbxmx` model
	`ReplicatedStorage.Models.ComplexArena` (`assets/models/ComplexArena.rbxmx`) and placing the
	SpawnLocation as an offset from the arena's pivot (CLAUDE.md, "Two kinds of world").

	Falls back to a minimal code-built room only if the model template is absent so a broken
	mount never leaves players falling into the void.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attr = require(ReplicatedStorage:WaitForChild("Shared").core.Attr)
local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local ArenaDressing = require(script.Parent.ArenaDressing)

local WorldBuilder = {}

local FLOOR_THICKNESS = 4
local WALL_THICKNESS = 3

local function block(name: string, size: Vector3, position: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildFallback(world: Folder): CFrame
	local room = Config.ROOM_SIZE
	local height = Config.ROOM_WALL_HEIGHT
	local floor = block(
		"Floor",
		Vector3.new(room.X, FLOOR_THICKNESS, room.Y),
		Vector3.new(0, -FLOOR_THICKNESS / 2, 0),
		Config.ROOM_FLOOR_COLOR,
		world
	)
	floor.Material = Config.ROOM_FLOOR_MATERIAL

	local walls = {
		North = {
			Vector3.new(room.X + 2 * WALL_THICKNESS, height, WALL_THICKNESS),
			Vector3.new(0, height / 2, -(room.Y + WALL_THICKNESS) / 2),
		},
		South = {
			Vector3.new(room.X + 2 * WALL_THICKNESS, height, WALL_THICKNESS),
			Vector3.new(0, height / 2, (room.Y + WALL_THICKNESS) / 2),
		},
		West = {
			Vector3.new(WALL_THICKNESS, height, room.Y),
			Vector3.new(-(room.X + WALL_THICKNESS) / 2, height / 2, 0),
		},
		East = {
			Vector3.new(WALL_THICKNESS, height, room.Y),
			Vector3.new((room.X + WALL_THICKNESS) / 2, height / 2, 0),
		},
	}
	for name, spec in pairs(walls) do
		block(`Wall{name}`, spec[1], spec[2], Config.ROOM_WALL_COLOR, world)
	end
	return CFrame.new(0, 0, 0)
end

local function mountArena(world: Folder, arenaName: string): (Model?, CFrame)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and (models:FindFirstChild(arenaName) or models:FindFirstChild(Config.ARENA_MODEL))
	if template and template:IsA("Model") then
		local arena = template:Clone()
		-- Re-stamp PrimaryPart and top-face PivotOffset because Rojo 7 live-sync can drop
		-- Model.PrimaryPart on `.rbxmx` imports, and Roblox resolves Model:GetPivot() through
		-- PrimaryPart.CFrame * PrimaryPart.PivotOffset.
		local floor = arena.PrimaryPart or arena:FindFirstChild("Floor")
		if floor and floor:IsA("BasePart") then
			floor.PivotOffset = CFrame.new(0, floor.Size.Y / 2, 0)
			arena.PrimaryPart = floor
		end
		arena:SetAttribute(Attr.Map.IsArenaModel, true)
		arena:PivotTo(CFrame.new(0, 0, 0))
		ArenaDressing.dressArena(arena, arena.Name)
		arena.Parent = world
		world:SetAttribute(Attr.World.ArenaModel, arena.Name)
		return arena, arena:GetPivot()
	end
	warn(`missing arena model "{arenaName}" under ReplicatedStorage.Models — using fallback room`)
	world:SetAttribute(Attr.World.ArenaModel, Config.ARENA_MODEL)
	return nil, buildFallback(world)
end

-- Swaps the active `.rbxmx` arena model inside `world` cleanly on room/floor transitions (`HS-13`).
-- Mounts the new Floor slab BEFORE destroying the old arena or Hub so no player ever falls into the void.
function WorldBuilder.swapArena(world: Instance, arenaName: string): CFrame
	if not world:IsA("Folder") then
		return CFrame.new(0, 0, 0)
	end
	local oldModels: { Instance } = {}
	for _, child in ipairs(world:GetChildren()) do
		if
			child:IsA("Model")
			and (
				child:GetAttribute(Attr.Map.IsArenaModel) == true
				or child:GetAttribute(Attr.Map.IsHubModel) == true
				or child.Name:sub(1, 12) == "ComplexArena"
				or child.Name == Config.HUB_MODEL
			)
		then
			if child.Name == arenaName and child:GetAttribute(Attr.Map.IsArenaModel) == true then
				-- Already mounted: keep the arena geometry & pillars locked in place and refresh
				-- Gothic dressing so destructible barrels/crates/amphorae & chests reset per room.
				ArenaDressing.dressArena(child, arenaName)
				world:SetAttribute(Attr.World.ArenaModel, arenaName)
				return child:GetPivot()
			end
			table.insert(oldModels, child)
		end
	end

	local _, pivot = mountArena(world, arenaName)
	for _, old in ipairs(oldModels) do
		old:Destroy()
	end
	local spawn = world:FindFirstChild("Spawn")
	if spawn and spawn:IsA("SpawnLocation") then
		spawn.CFrame = pivot * Config.SPAWN_OFFSET
	end
	return pivot
end

-- Mounts the isolated Hub model (`assets/models/ComplexHub.rbxmx`) and swaps out any active arena
-- model without leaving a floorless frame (`HS-22` / `HS-23`).
function WorldBuilder.swapHub(world: Instance, hubName: string?): CFrame
	if not world:IsA("Folder") then
		return CFrame.new(0, 0, 0)
	end
	local targetName = hubName or Config.HUB_MODEL
	local oldModels: { Instance } = {}
	for _, child in ipairs(world:GetChildren()) do
		if
			child:IsA("Model")
			and (
				child:GetAttribute(Attr.Map.IsArenaModel) == true
				or child:GetAttribute(Attr.Map.IsHubModel) == true
				or child.Name:sub(1, 12) == "ComplexArena"
				or child.Name == targetName
			)
		then
			if child.Name == targetName and child:GetAttribute(Attr.Map.IsHubModel) == true then
				world:SetAttribute(Attr.World.ArenaModel, targetName)
				return child:GetPivot()
			end
			table.insert(oldModels, child)
		end
	end

	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(targetName)
	local pivot = CFrame.new(0, 0, 0)
	if template and template:IsA("Model") then
		local hub = template:Clone()
		local floor = hub.PrimaryPart or hub:FindFirstChild("Floor")
		if floor and floor:IsA("BasePart") then
			floor.PivotOffset = CFrame.new(0, floor.Size.Y / 2, 0)
			hub.PrimaryPart = floor
		end
		hub:SetAttribute(Attr.Map.IsHubModel, true)
		hub:PivotTo(CFrame.new(0, 0, 0))
		ArenaDressing.dressHub(hub)
		hub.Parent = world
		world:SetAttribute(Attr.World.ArenaModel, hub.Name)
		pivot = hub:GetPivot()
	else
		warn(`missing hub model "{targetName}" under ReplicatedStorage.Models — falling back to arena`)
		local _, fallbackPivot = mountArena(world, Config.ARENA_MODEL)
		pivot = fallbackPivot
	end

	for _, old in ipairs(oldModels) do
		old:Destroy()
	end
	local spawn = world:FindFirstChild("Spawn")
	if spawn and spawn:IsA("SpawnLocation") then
		spawn.CFrame = pivot * Config.HUB_SPAWN_OFFSET
	end
	return pivot
end

function WorldBuilder.build(initialMode: ("hub" | "run")?): Folder
	-- Remove the Studio-only EditorPreview showcase mounted by `.dev.project.json` before
	-- building the live world so players never see or simulate preview geometry.
	-- See docs/editor-preview.md.
	local preview = workspace:FindFirstChild("EditorPreview")
	if preview then
		preview:Destroy()
	end

	local existing = workspace:FindFirstChild("World")
	if existing then
		existing:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "World"

	-- Mount ComplexHub directly when booting in Hub mode so the server never wastes boot time
	-- cloning and immediately destroying the 180x180 combat arena.
	local pivot: CFrame
	local spawnOffset: CFrame
	if initialMode == "hub" then
		pivot = WorldBuilder.swapHub(world, Config.HUB_MODEL)
		spawnOffset = Config.HUB_SPAWN_OFFSET
	else
		local _, arenaPivot = mountArena(world, Config.ARENA_MODEL)
		pivot = arenaPivot
		spawnOffset = Config.SPAWN_OFFSET
	end

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	-- Resolved from the arena/hub pivot so moving or rotating the room takes its spawn with it.
	spawn.CFrame = pivot * spawnOffset
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Enabled = true
	-- No spawn shield. Roblox's default is a 10 s ForceField, which made the first wave unable to
	-- hurt anybody; a death resets the room, so there is nothing left to be shielded from.
	spawn.Duration = 0
	spawn.Parent = world

	world.Parent = workspace
	return world
end

return WorldBuilder
