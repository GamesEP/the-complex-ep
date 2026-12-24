--!strict
--[[
	Players walk through each other in the Lobby (`plans/gdd/systems.md`, Hub).

	Up to `Config.HUB_MAX_PLAYERS` avatars share one small room, and anybody could otherwise stand in
	the elevator or in front of a stand and keep everyone else out of it. They still collide with the
	room itself. Only the Lobby's wiring starts this.
]]

local Players = game:GetService("Players")

local LobbyCollisions = {}

local GROUP = "LobbyPlayers"

local function assign(inst: Instance)
	if inst:IsA("BasePart") then
		inst.CollisionGroup = GROUP
	end
end

local function watchCharacter(character: Model)
	-- Connected before the sweep: accessories and late limbs arrive after CharacterAdded.
	character.DescendantAdded:Connect(assign)
	for _, desc in ipairs(character:GetDescendants()) do
		assign(desc)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

function LobbyCollisions.start()
	workspace:RegisterCollisionGroup(GROUP)
	workspace:CollisionGroupSetCollidable(GROUP, GROUP, false)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
end

return LobbyCollisions
