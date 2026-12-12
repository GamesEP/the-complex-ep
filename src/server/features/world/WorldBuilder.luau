--!strict
--[[
	The Run place's world: one arena mounted at the origin, swapped per room.

	The arenas are authored in Studio. They sit side by side in `Workspace.Maps` so whoever opens
	the Run place sees and edits the real maps (`places/run/Workspace/Maps/`, docs/places.md). On
	boot `build` moves that folder into ServerStorage — before any client joins, so no client ever
	receives five arenas — and every room clones the one it needs to the origin, placing the
	SpawnLocation as an offset from that arena's pivot (CLAUDE.md, "Two kinds of world").

	Falls back to a minimal code-built room only if a map is absent, so a broken place never
	leaves players falling into the void.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Attr = require(ReplicatedStorage:WaitForChild("Shared").core.Attr)
local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local ArenaDressing = require(script.Parent.ArenaDressing)

local WorldBuilder = {}

-- The Studio-authored folder of arenas, and where it waits at runtime.
local MAPS_NAME = "Maps"
local stash: Instance? = nil

local function stashMaps(): Instance?
	local authored = workspace:FindFirstChild(MAPS_NAME)
	if authored then
		-- A reparent, not a copy: the arenas leave the replicated world in one step.
		authored.Parent = ServerStorage
		return authored
	end
	return ServerStorage:FindFirstChild(MAPS_NAME)
end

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
	local maps = stash
	local template = maps and (maps:FindFirstChild(arenaName) or maps:FindFirstChild(Config.ARENA_MODEL))
	if template and template:IsA("Model") then
		local arena = template:Clone()
		-- Re-stamp PrimaryPart and top-face PivotOffset: a map somebody rebuilt in Studio can lose
		-- its PrimaryPart, and Roblox resolves Model:GetPivot() through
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
	warn(`missing arena model "{arenaName}" under Workspace.Maps — using fallback room`)
	world:SetAttribute(Attr.World.ArenaModel, Config.ARENA_MODEL)
	return nil, buildFallback(world)
end

-- Swaps the active arena model inside `world` cleanly on room/floor transitions (`HS-13`).
-- Mounts the new Floor slab BEFORE destroying the old arena so no player ever falls into the void.
function WorldBuilder.swapArena(world: Instance, arenaName: string): CFrame
	if not world:IsA("Folder") then
		return CFrame.new(0, 0, 0)
	end
	local oldModels: { Instance } = {}
	for _, child in ipairs(world:GetChildren()) do
		if
			child:IsA("Model")
			and (child:GetAttribute(Attr.Map.IsArenaModel) == true or child.Name:sub(1, 12) == "ComplexArena")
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

function WorldBuilder.build(): Folder
	stash = stashMaps()

	local existing = workspace:FindFirstChild("World")
	if existing then
		existing:Destroy()
	end

	local world = Instance.new("Folder")
	world.Name = "World"

	local _, pivot = mountArena(world, Config.ARENA_MODEL)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	-- Resolved from the arena pivot so moving or rotating the room takes its spawn with it.
	spawn.CFrame = pivot * Config.SPAWN_OFFSET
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
