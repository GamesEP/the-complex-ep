--!strict
--[[
	Client-side visual Hub isolation (`plans/gdd/systems.md`, `plans/roadmap.md HS-23`).

	While `workspace.World:GetAttribute("ServerMode") == "hub"`, every other player's avatar is
	hidden locally (`LocalTransparencyModifier = 1` + visual emitters/billboards disabled) so each
	player sees an empty, calm staging bay while still receiving every replicated `Player`
	attribute (`PartyId`, `PartyPrivacy`, `PartyRole`, etc.) for the Hub player list. When entering
	a Run (`ServerMode == "run"`), all teammate avatars are immediately restored.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attr = require(ReplicatedStorage:WaitForChild("Shared").core.Attr)

local HubIsolation = {}

local localPlayer = Players.LocalPlayer
local world: Instance? = nil
local connections: { [Player]: { RBXScriptConnection } } = {}

local function isHubMode(): boolean
	return world ~= nil and world:GetAttribute(Attr.World.ServerMode) == "hub"
end

local function applyDescendantHidden(inst: Instance, hidden: boolean)
	if inst:IsA("BasePart") then
		inst.LocalTransparencyModifier = if hidden then 1 else 0
	elseif inst:IsA("Decal") then
		-- Matches both Decal and Texture (Texture inherits from Decal).
		-- Preserve original transparency via attribute on first hide.
		if hidden then
			if inst:GetAttribute(Attr.HubIsolation.OrigTrans) == nil then
				inst:SetAttribute(Attr.HubIsolation.OrigTrans, inst.Transparency)
			end
			inst.Transparency = 1
		else
			local orig = inst:GetAttribute(Attr.HubIsolation.OrigTrans)
			if type(orig) == "number" then
				inst.Transparency = orig
			end
		end
	elseif
		inst:IsA("BillboardGui")
		or inst:IsA("SurfaceGui")
		or inst:IsA("ParticleEmitter")
		or inst:IsA("PointLight")
		or inst:IsA("Beam")
		or inst:IsA("Trail")
	then
		if hidden then
			if inst:GetAttribute(Attr.HubIsolation.OrigEnabled) == nil then
				inst:SetAttribute(Attr.HubIsolation.OrigEnabled, (inst :: any).Enabled)
			end
			(inst :: any).Enabled = false
		else
			local orig = inst:GetAttribute(Attr.HubIsolation.OrigEnabled)
			if type(orig) == "boolean" then
				(inst :: any).Enabled = orig
			end
		end
	elseif inst:IsA("Humanoid") then
		inst.DisplayDistanceType = if hidden
			then Enum.HumanoidDisplayDistanceType.None
			else Enum.HumanoidDisplayDistanceType.Viewer
	end
end

local function setCharacterHidden(character: Model, hidden: boolean)
	for _, desc in ipairs(character:GetDescendants()) do
		applyDescendantHidden(desc, hidden)
	end
end

local function refreshAll()
	local hidden = isHubMode()
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= localPlayer and player.Character then
			setCharacterHidden(player.Character, hidden)
		end
	end
end

local function watchCharacter(player: Player, character: Model)
	if player == localPlayer then
		return
	end
	if isHubMode() then
		setCharacterHidden(character, true)
	end
	character.DescendantAdded:Connect(function(desc: Instance)
		if isHubMode() then
			applyDescendantHidden(desc, true)
		end
	end)
end

local function watchPlayer(player: Player)
	if player == localPlayer then
		return
	end
	local list: { RBXScriptConnection } = {}
	connections[player] = list
	table.insert(
		list,
		player.CharacterAdded:Connect(function(character: Model)
			watchCharacter(player, character)
		end)
	)
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

function HubIsolation.start()
	-- Wait for World asynchronously so HubIsolation never blocks early client bootstrap.
	task.spawn(function()
		local worldNode = workspace:WaitForChild("World")
		world = worldNode
		worldNode:GetAttributeChangedSignal(Attr.World.ServerMode):Connect(refreshAll)

		Players.PlayerAdded:Connect(watchPlayer)
		Players.PlayerRemoving:Connect(function(player: Player)
			local list = connections[player]
			if list then
				for _, conn in ipairs(list) do
					conn:Disconnect()
				end
				connections[player] = nil
			end
		end)

		for _, player in ipairs(Players:GetPlayers()) do
			watchPlayer(player)
		end
		refreshAll()
	end)
end

return HubIsolation
