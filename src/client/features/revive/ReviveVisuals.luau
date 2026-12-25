--!strict
--[[
	Diegetic ground revive ring & overhead beacon for downed teammates (`plans/gdd/ui.md`,
	`plans/roadmap.md HS-30`).

	Watches every player's `Downed`, `ReviveProgress` and `ReviveSeconds` attributes. When a player enters `Downed`,
	mounts a high-contrast 8-stud (`Config.ALLY_REVIVE_RADIUS`) ground ring + inner radial progress
	disc + overhead BillboardGui (`CAÍDO`, then the seconds left), smoothly following their position and
	cleaning up immediately on revive, reset, or disconnect.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local ReviveVisuals = {}

type DownedRig = {
	veil: Part,
	arcs: { Part },
	billboard: BillboardGui,
	statusLabel: TextLabel,
	barFill: Frame,
	wasChanneling: boolean,
}

local rigs: { [Player]: DownedRig } = {}
local folder: Folder = nil :: any

local COLOR_DOWNED = Color3.fromRGB(255, 76, 86)
local COLOR_CHANNELING = Color3.fromRGB(68, 240, 152)
local COLOR_BEACON_BG = Color3.fromRGB(14, 17, 23)
local COLOR_TRACK_BG = Color3.fromRGB(28, 34, 44)
local ARC_COUNT = 12
local VEIL_HEIGHT = 0.16
local VEIL_Y = 0.14
local ARC_Y = 0.22
local ARC_LEN_OVERLAP = 1.24
local PULSE_FREQ = 4.5
local SPIN_RATE = 0.45

local function destroyRig(player: Player)
	local rig = rigs[player]
	if not rig then
		return
	end
	rigs[player] = nil
	if rig.veil.Parent then
		rig.veil:Destroy()
	end
	Vfx.destroyPartList(rig.arcs)
	if rig.billboard.Parent then
		rig.billboard:Destroy()
	end
end

local function createRig(player: Player): DownedRig
	local diam = Config.ALLY_REVIVE_RADIUS * 2

	local veil = Vfx.part({
		parent = folder,
		name = `ReviveVeil_{player.UserId}`,
		color = COLOR_DOWNED,
		material = Enum.Material.ForceField,
		transparency = 0.72,
		size = Vector3.new(diam, VEIL_HEIGHT, diam),
	})

	local arcs: { Part } = {}
	for i = 1, ARC_COUNT do
		local seg = Vfx.part({
			parent = folder,
			name = `ReviveArc_{player.UserId}_{i}`,
			color = COLOR_DOWNED,
			material = Enum.Material.Neon,
			transparency = 0.32,
		})
		table.insert(arcs, seg)
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = `DownedBeacon_{player.UserId}`
	billboard.Size = UDim2.fromOffset(170, 46)
	billboard.StudsOffset = Vector3.new(0, 4.4, 0)
	billboard.AlwaysOnTop = true
	billboard.AutoLocalize = false
	billboard.Parent = folder

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = COLOR_BEACON_BG
	frame.BackgroundTransparency = 0.14
	frame.BorderSizePixel = 0
	frame.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_DOWNED
	stroke.Thickness = 1.6
	stroke.Parent = frame

	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(6, 4)
	label.Size = UDim2.new(1, -12, 0, 20)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Code
	label.TextSize = 12
	label.TextColor3 = COLOR_DOWNED
	label.Text = Text.t("revive.downed", { name = player.DisplayName })
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = frame

	local track = Instance.new("Frame")
	track.Position = UDim2.fromOffset(8, 28)
	track.Size = UDim2.new(1, -16, 0, 10)
	track.BackgroundColor3 = COLOR_TRACK_BG
	track.BorderSizePixel = 0
	track.Parent = frame

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = COLOR_CHANNELING
	barFill.BorderSizePixel = 0
	barFill.Parent = track

	local rig: DownedRig = {
		veil = veil,
		arcs = arcs,
		billboard = billboard,
		statusLabel = label,
		barFill = barFill,
		wasChanneling = false,
	}
	rigs[player] = rig
	return rig
end

local function step()
	local seen: { [Player]: boolean } = {}
	local radius = Config.ALLY_REVIVE_RADIUS
	local arcLen = (2 * math.pi * radius) / ARC_COUNT * ARC_LEN_OVERLAP
	local clock = os.clock()

	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute(Attr.Player.Downed) == true then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				seen[player] = true
				local rig = rigs[player] or createRig(player)
				local progAttr = player:GetAttribute(Attr.Player.ReviveProgress)
				local progress = if type(progAttr) == "number" then math.clamp(progAttr, 0, 1) else 0
				local channeling = progress > 0.005

				local pos = root.Position
				if channeling and not rig.wasChanneling then
					SoundPlayer.play("reviveChannel", pos)
				end
				rig.wasChanneling = channeling
				local pulse = 0.5 + 0.5 * math.sin(clock * PULSE_FREQ)
				rig.veil.CFrame = CFrame.new(pos.X, VEIL_Y, pos.Z)
				rig.veil.Color = if channeling then COLOR_CHANNELING else COLOR_DOWNED
				rig.veil.Transparency = if channeling then (0.55 - 0.14 * progress) else (0.72 + 0.1 * pulse)

				-- 12 smooth rounded perimeter arcs that illuminate clockwise as revive fills 0..1.
				local spinOffset = clock * SPIN_RATE
				for i, seg in ipairs(rig.arcs) do
					local segFrac = i / ARC_COUNT
					local lit = channeling and segFrac <= (progress + 1 / ARC_COUNT * 0.35)
					local a = spinOffset + (i / ARC_COUNT) * math.pi * 2
					local pt = Vector3.new(pos.X + math.cos(a) * radius, ARC_Y, pos.Z + math.sin(a) * radius)
					local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
					seg.Size = Vector3.new(if lit then 0.44 else 0.28, if lit then 0.2 else 0.14, arcLen)
					seg.CFrame = CFrame.lookAt(pt, pt + tangent)
					seg.Color = if lit then COLOR_CHANNELING else COLOR_DOWNED
					seg.Transparency = if lit then 0.12 else (0.45 + 0.14 * pulse)
				end

				rig.billboard.Adornee = root
				rig.barFill.Size = UDim2.fromScale(progress, 1)
				if channeling then
					-- The server's own channel length: rescuers' perks and extra helpers shorten it.
					local secondsAttr = player:GetAttribute(Attr.Player.ReviveSeconds)
					local seconds = if type(secondsAttr) == "number" and secondsAttr > 0
						then secondsAttr
						else Config.ALLY_REVIVE_SECONDS
					local rem = math.max((1 - progress) * seconds, 0)
					rig.statusLabel.TextColor3 = COLOR_CHANNELING
					rig.statusLabel.Text = Text.t("revive.reviving", { s = Text.number(rem, 1) })
				else
					rig.statusLabel.TextColor3 = COLOR_DOWNED
					rig.statusLabel.Text = Text.t("revive.downed", { name = player.DisplayName })
				end
			end
		end
	end

	for player, _ in pairs(rigs) do
		if not seen[player] then
			destroyRig(player)
		end
	end
end

function ReviveVisuals.start()
	folder = Instance.new("Folder")
	folder.Name = "ReviveVisuals"
	folder.Parent = workspace

	Players.PlayerRemoving:Connect(destroyRig)
	RunService.Heartbeat:Connect(step)
end

return ReviveVisuals
