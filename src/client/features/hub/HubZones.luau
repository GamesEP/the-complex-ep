--!strict
--[[
	Lobby walk-in & prompt zones: `ElevatorRunZone` (North) opens the party/run menu,
	`LobbyShopZone` (South) the merchant, and `LobbyTreeZone` (East) the permanent unlocks.
	Stepping away closes the active menu without breaking immersion.

	The merchant and the weapon rack answer only while the `LOBBY_SHOPS` flag is on for this player.
	The flag can change while somebody is standing there, so it is followed rather than read once: off
	closes whichever shop is open.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local Diagnostics = require(script.Parent.Parent.Parent.core.Diagnostics)
local Flags = require(ReplicatedStorage:WaitForChild("Shared").core.Flags)

local localPlayer = Players.LocalPlayer

local SHOPS_FLAG = "LOBBY_SHOPS"

local HubZones = {}

export type ZoneCallbacks = {
	onEnterElevator: (() -> ())?,
	onLeaveElevator: (() -> ())?,
	onEnterShop: (() -> ())?,
	onLeaveShop: (() -> ())?,
	onEnterTree: (() -> ())?,
	onLeaveTree: (() -> ())?,
	onInteractWeaponRack: (() -> ())?,
	onLeaveWeaponRack: (() -> ())?,
}

local RACK_LEAVE_DISTANCE = 16
-- A prompt reaches past its trigger. A stand opened from out there closes this much further away.
local PROMPT_LEAVE_MARGIN = 4

-- One stand: a model in the world with a `Trigger` part and a prompt inside it.
type Zone = {
	model: string,
	onEnter: (() -> ())?,
	onLeave: (() -> ())?,
	-- Follows the `LOBBY_SHOPS` flag.
	isShop: boolean,
	-- Closed by hand while still inside: it stays closed until the player steps out or uses the prompt.
	dismissed: boolean,
	inside: boolean,
	-- Set while open from outside the trigger: how far away it closes.
	leaveBeyond: number?,
	trigger: BasePart?,
}

local zones: { [string]: Zone } = {}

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

local function call(callback: (() -> ())?)
	if callback then
		callback()
	end
end

local function dismiss(name: string)
	local zone = zones[name]
	if zone then
		-- Closed from outside, there is nothing to step out of: the next walk in opens it.
		zone.dismissed = zone.inside
		zone.leaveBeyond = nil
		call(zone.onLeave)
	end
end

function HubZones.dismissElevator()
	dismiss("elevator")
end

function HubZones.dismissShop()
	dismiss("shop")
end

function HubZones.dismissTree()
	dismiss("tree")
end

local function writePrompt(prompt: ProximityPrompt, stand: string)
	-- Or Roblox may translate our own translation.
	prompt.AutoLocalize = false
	prompt.ActionText = Text.t(`prompt.{stand}.action`)
	prompt.ObjectText = Text.t(`prompt.{stand}.object`)
end

local function bindZone(world: Instance, stand: string, zone: Zone)
	local model = world:FindFirstChild(zone.model, true)
	local trigger = if model then model:FindFirstChild("Trigger") else nil
	if not trigger or not trigger:IsA("BasePart") then
		Diagnostics.fault(
			"hub",
			"zone-missing",
			`{zone.model} has no Trigger: its stand opens nothing`,
			{ model = zone.model }
		)
		return
	end
	zone.trigger = trigger
	local prompt = trigger:FindFirstChildWhichIsA("ProximityPrompt")
	if prompt then
		-- The room is Studio's and its prompts carry the Spanish; each player reads their own here.
		writePrompt(prompt, stand)
		if zone.isShop then
			gateShopPrompt(prompt)
		end
		prompt.Triggered:Connect(function()
			zone.dismissed = false
			if not zone.inside then
				zone.leaveBeyond = prompt.MaxActivationDistance + PROMPT_LEAVE_MARGIN
			end
			call(zone.onEnter)
		end)
	end
end

local function stepZone(zone: Zone, pos: Vector3)
	local trigger = zone.trigger
	if not trigger then
		return
	end
	local nowIn = (not zone.isShop or shopsOpen()) and isInsideTrigger(pos, trigger)
	if nowIn and not zone.inside then
		zone.inside = true
		zone.leaveBeyond = nil
		if not zone.dismissed then
			call(zone.onEnter)
		end
	elseif not nowIn and zone.inside then
		zone.inside = false
		zone.dismissed = false
		call(zone.onLeave)
	elseif zone.leaveBeyond then
		local closed = zone.isShop and not shopsOpen()
		if closed or (pos - trigger.Position).Magnitude > zone.leaveBeyond then
			zone.leaveBeyond = nil
			call(zone.onLeave)
		end
	end
end

local function bindWeaponRack(world: Instance, onInteract: (() -> ())?): BasePart?
	local rackModel = world:FindFirstChild("NorthWeaponRackW", true)
	local anchor = if rackModel
		then rackModel:FindFirstChild("Post") or rackModel:FindFirstChild("Base") or rackModel:FindFirstChildWhichIsA(
			"BasePart"
		)
		else nil
	if not anchor or not anchor:IsA("BasePart") then
		return nil
	end
	local prompt = anchor:FindFirstChildWhichIsA("ProximityPrompt") or Instance.new("ProximityPrompt")
	prompt.Name = "WeaponRackPrompt"
	writePrompt(prompt, "weapons")
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	gateShopPrompt(prompt)
	prompt.Triggered:Connect(function()
		call(onInteract)
	end)
	return anchor
end

function HubZones.start(callbacks: ZoneCallbacks?)
	local given: ZoneCallbacks = callbacks or {}
	local function zone(model: string, onEnter: (() -> ())?, onLeave: (() -> ())?, isShop: boolean): Zone
		return {
			model = model,
			onEnter = onEnter,
			onLeave = onLeave,
			isShop = isShop,
			dismissed = false,
			inside = false,
			leaveBeyond = nil,
			trigger = nil,
		}
	end
	zones = {
		elevator = zone("ElevatorRunZone", given.onEnterElevator, given.onLeaveElevator, false),
		shop = zone("LobbyShopZone", given.onEnterShop, given.onLeaveShop, true),
		tree = zone("LobbyTreeZone", given.onEnterTree, given.onLeaveTree, false),
	}

	local world = workspace:WaitForChild("World")
	for stand, entry in zones do
		bindZone(world, stand, entry)
	end
	local rackAnchor = bindWeaponRack(world, given.onInteractWeaponRack)

	RunService.Heartbeat:Connect(function()
		local character = localPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			return
		end
		local pos = root.Position
		for _, entry in zones do
			stepZone(entry, pos)
		end
		if rackAnchor and (not shopsOpen() or (pos - rackAnchor.Position).Magnitude > RACK_LEAVE_DISTANCE) then
			call(given.onLeaveWeaponRack)
		end
	end)
end

return HubZones
