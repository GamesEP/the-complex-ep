--!strict
--[[
	Lobby walk-in & prompt zones (`ElevatorRunZone` at North, `LobbyShopZone` at South).
	Walking onto the North elevator seal opens the party/run menu; walking up to the South
	Sanctuary Merchant opens the medieval shop. Stepping away closes the active menu without
	breaking immersion.

	The merchant and the weapon rack answer only while the `LOBBY_SHOPS` flag is on for this player.
	The flag can change while somebody is standing there, so it is followed rather than read once: off
	closes whichever shop is open.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Flags = require(ReplicatedStorage:WaitForChild("Shared").core.Flags)

local localPlayer = Players.LocalPlayer

local SHOPS_FLAG = "LOBBY_SHOPS"

local HubZones = {}

export type ZoneCallbacks = {
	onEnterElevator: (() -> ())?,
	onLeaveElevator: (() -> ())?,
	onEnterShop: (() -> ())?,
	onLeaveShop: (() -> ())?,
	onInteractWeaponRack: (() -> ())?,
	onLeaveWeaponRack: (() -> ())?,
}

local dismissedElevator = false
local dismissedShop = false
local activeCallbacks: ZoneCallbacks = {}

local function isInsideTrigger(pos: Vector3, trigger: BasePart): boolean
	local rel = trigger.CFrame:PointToObjectSpace(pos)
	local half = trigger.Size * 0.5
	return math.abs(rel.X) <= half.X and math.abs(rel.Z) <= half.Z and math.abs(rel.Y) <= half.Y + 4
end

local function shopsOpen(): boolean
	return Flags.on(localPlayer, SHOPS_FLAG)
end

-- Shows a shop's prompt only while the shops are open.
local function gateShopPrompt(prompt: ProximityPrompt)
	local function sync()
		prompt.Enabled = shopsOpen()
	end
	localPlayer:GetAttributeChangedSignal(Flags.attribute(SHOPS_FLAG)):Connect(sync)
	sync()
end

function HubZones.dismissElevator()
	dismissedElevator = true
	if activeCallbacks.onLeaveElevator then
		activeCallbacks.onLeaveElevator()
	end
end

function HubZones.dismissShop()
	dismissedShop = true
	if activeCallbacks.onLeaveShop then
		activeCallbacks.onLeaveShop()
	end
end

function HubZones.start(callbacks: ZoneCallbacks?)
	activeCallbacks = callbacks or {}
	local world = workspace:WaitForChild("World")
	local elevatorModel = world:FindFirstChild("ElevatorRunZone", true)
	local shopModel = world:FindFirstChild("LobbyShopZone", true)

	local elevatorTrigger = if elevatorModel then elevatorModel:FindFirstChild("Trigger") else nil
	local shopTrigger = if shopModel then shopModel:FindFirstChild("Trigger") else nil
	local rackModel = world:FindFirstChild("NorthWeaponRackW", true)
	local rackAnchor: BasePart? = nil
	if rackModel then
		local preferred = rackModel:FindFirstChild("Post")
			or rackModel:FindFirstChild("Base")
			or rackModel:FindFirstChildWhichIsA("BasePart")
		if preferred and preferred:IsA("BasePart") then
			rackAnchor = preferred
			local existingPrompt = preferred:FindFirstChildWhichIsA("ProximityPrompt")
			local prompt = existingPrompt or Instance.new("ProximityPrompt")
			prompt.Name = "WeaponRackPrompt"
			prompt.ActionText = "Examinar Armas"
			prompt.ObjectText = "Armería del Santuario"
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 12
			prompt.RequiresLineOfSight = false
			prompt.Parent = preferred
			gateShopPrompt(prompt)
			prompt.Triggered:Connect(function()
				if activeCallbacks.onInteractWeaponRack then
					activeCallbacks.onInteractWeaponRack()
				end
			end)
		end
	end

	if elevatorTrigger and elevatorTrigger:IsA("BasePart") then
		local prompt = elevatorTrigger:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt then
			prompt.Triggered:Connect(function()
				dismissedElevator = false
				if activeCallbacks.onEnterElevator then
					activeCallbacks.onEnterElevator()
				end
			end)
		end
	end

	if shopTrigger and shopTrigger:IsA("BasePart") then
		local prompt = shopTrigger:FindFirstChildWhichIsA("ProximityPrompt")
		if prompt then
			gateShopPrompt(prompt)
			prompt.Triggered:Connect(function()
				dismissedShop = false
				if activeCallbacks.onEnterShop then
					activeCallbacks.onEnterShop()
				end
			end)
		end
	end

	local inElevator = false
	local inShop = false

	RunService.Heartbeat:Connect(function()
		local character = localPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			return
		end
		local pos = root.Position

		if elevatorTrigger and elevatorTrigger:IsA("BasePart") then
			local nowIn = isInsideTrigger(pos, elevatorTrigger)
			if nowIn and not inElevator then
				inElevator = true
				if not dismissedElevator and activeCallbacks.onEnterElevator then
					activeCallbacks.onEnterElevator()
				end
			elseif not nowIn and inElevator then
				inElevator = false
				dismissedElevator = false
				if activeCallbacks.onLeaveElevator then
					activeCallbacks.onLeaveElevator()
				end
			end
		end

		if shopTrigger and shopTrigger:IsA("BasePart") then
			local nowIn = shopsOpen() and isInsideTrigger(pos, shopTrigger)
			if nowIn and not inShop then
				inShop = true
				if not dismissedShop and activeCallbacks.onEnterShop then
					activeCallbacks.onEnterShop()
				end
			elseif not nowIn and inShop then
				inShop = false
				dismissedShop = false
				if activeCallbacks.onLeaveShop then
					activeCallbacks.onLeaveShop()
				end
			end
		end

		if rackAnchor and (not shopsOpen() or (pos - rackAnchor.Position).Magnitude > 16) then
			if activeCallbacks.onLeaveWeaponRack then
				activeCallbacks.onLeaveWeaponRack()
			end
		end
	end)
end

return HubZones
