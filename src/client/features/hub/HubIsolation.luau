--!strict
--[[
	Client-local visual isolation of the Hub (`plans/gdd/systems.md`, `plans/roadmap.md HS-23`).

	In the Lobby every other player's avatar is hidden on this client — body, accessories,
	particles, lights and the overhead nameplate — so the Hub reads as the player's own room. The
	`Player` objects and their attributes still replicate, which is what the roster is built from.

	Only the Lobby's client wiring starts this, so there is nothing to restore: a Run is another
	place, with another client, where this module never runs. See docs/hub-and-party.md.
]]

local Players = game:GetService("Players")

local HubIsolation = {}

local localPlayer = Players.LocalPlayer

local function hide(inst: Instance)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = 1
	elseif inst:IsA("Decal") then
		-- Decal and Texture (Texture inherits from Decal): a face decal ignores its part's
		-- LocalTransparencyModifier.
		inst.Transparency = 1
	elseif
		inst:IsA("ParticleEmitter")
		or inst:IsA("BillboardGui")
		or inst:IsA("SurfaceGui")
		or inst:IsA("PointLight")
		or inst:IsA("SpotLight")
		or inst:IsA("SurfaceLight")
		or inst:IsA("Highlight")
		or inst:IsA("Beam")
		or inst:IsA("Trail")
	then
		(inst :: any).Enabled = false
	elseif inst:IsA("Humanoid") then
		inst.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function watchCharacter(character: Model)
	for _, desc in ipairs(character:GetDescendants()) do
		hide(desc)
	end
	-- A character replicates before the parts inside it (docs/roblox-gotchas.md), so most of the
	-- body arrives after this ran. The connection dies with the character.
	character.DescendantAdded:Connect(hide)
end

local function watchPlayer(player: Player)
	if player == localPlayer then
		return
	end
	-- Connections on a Player are dropped when the Player is destroyed on leave.
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
end

function HubIsolation.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
end

return HubIsolation
