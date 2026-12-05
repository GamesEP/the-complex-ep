--!strict
--[[
	Isolated Hub server service (`plans/gdd/systems.md`, `plans/roadmap.md HS-23`).

	Manages `World.ServerMode` (`"hub"` | `"run"`), mounts `ComplexHub.rbxmx` while in Hub mode,
	and places spawning players cleanly on the Hub staging bay. Visual isolation (hiding other
	players' avatars while keeping `Player` attributes replicated for the live server player list)
	is enforced locally by `client/features/hub/HubIsolation.luau`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local HubService = {}

local world: Instance = nil :: any
local worldBuilder: any = nil
local mode: "hub" | "run" = "hub"

local function placeAtHubSpawn(player: Player, pivot: CFrame)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = pivot * Config.HUB_SPAWN_OFFSET
	end
end

function HubService.isHub(): boolean
	return mode == "hub"
end

function HubService.getMode(): "hub" | "run"
	return mode
end

function HubService.enterHub()
	mode = "hub"
	if world then
		world:SetAttribute(Attr.World.ServerMode, "hub")
	end
	local pivot = CFrame.new(0, 0, 0)
	if worldBuilder and worldBuilder.swapHub then
		pivot = worldBuilder.swapHub(world, Config.HUB_MODEL)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid or humanoid.Health <= 0 then
			-- Auto-respawn is disabled during runs, so players returning to the Hub from the
			-- defeat screen need an explicit `LoadCharacterAsync()` (repositioned by `CharacterAdded`).
			task.spawn(function()
				if player.Parent then
					player:LoadCharacterAsync()
				end
			end)
		else
			placeAtHubSpawn(player, pivot)
		end
	end
end

function HubService.enterLocalRun()
	mode = "run"
	if world then
		world:SetAttribute(Attr.World.ServerMode, "run")
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function()
		if mode ~= "hub" then
			return
		end
		task.defer(function()
			if mode ~= "hub" then
				return
			end
			local hub = world and world:FindFirstChild(Config.HUB_MODEL)
			local pivot = if hub and hub:IsA("Model") then hub:GetPivot() else CFrame.new(0, 0, 0)
			placeAtHubSpawn(player, pivot)
		end)
	end)
end

function HubService.start(deps: {
	world: Instance,
	worldBuilder: any,
	initialMode: "hub" | "run",
})
	world = deps.world
	worldBuilder = deps.worldBuilder
	mode = deps.initialMode

	world:SetAttribute(Attr.World.ServerMode, mode)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end

	if mode == "hub" then
		HubService.enterHub()
	end
end

return HubService
