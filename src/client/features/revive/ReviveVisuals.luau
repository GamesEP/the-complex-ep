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
local WorldMarker = require(Client.ui.WorldMarker)
local Theme = require(Client.ui.theme.Palette)

local ReviveVisuals = {}

type DownedRig = {
	veil: Part,
	arcs: { Part },
	billboard: BillboardGui,
	stripe: Frame,
	whoLabel: TextLabel,
	statusLabel: TextLabel,
	barFill: Frame,
	wasChanneling: boolean,
	-- What the words say: tenths of a second left, `WAITING`, or nil before the first time.
	shown: number?,
}

local rigs: { [Player]: DownedRig } = {}
local folder: Folder = nil :: any

-- The ring is a teammate's, and not red: red on the floor is an attack to dodge (CD-03). The word on the
-- beacon is, as in the squad's plate on the HUD.
local COLOR_DOWNED = Theme.ALLY
local COLOR_CHANNELING = Theme.VITAL
-- The beacon, in real pixels, and what its name may take of a line (ui-mockups/design/world-markers.html).
local BEACON_WIDTH = 192
local WHO_SHARE = 0.66
local WAITING = -1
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

	local pad = Theme.SPACE.S
	local barY = pad + WorldMarker.line("DATA") + Theme.SPACE.XS
	local size = UDim2.fromOffset(BEACON_WIDTH, barY + Theme.BAR.METER + pad)
	local billboard = WorldMarker.billboard(`DownedBeacon_{player.UserId}`, size)
	billboard.StudsOffset = Vector3.new(0, 4.4, 0)

	local plate, stripe = WorldMarker.plate(billboard, "BeaconPlate", size, COLOR_DOWNED)
	local whoLabel = WorldMarker.text(plate, "Who", "DATA", pad, WHO_SHARE)
	whoLabel.TextXAlignment = Enum.TextXAlignment.Left
	local statusLabel = WorldMarker.text(plate, "Status", "DATA", pad)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	local barFill = WorldMarker.meter(plate, "ReviveBar", barY, COLOR_CHANNELING)
	billboard.Parent = folder

	local rig: DownedRig = {
		veil = veil,
		arcs = arcs,
		billboard = billboard,
		stripe = stripe,
		whoLabel = whoLabel,
		statusLabel = statusLabel,
		barFill = barFill,
		wasChanneling = false,
		shown = nil,
	}
	rigs[player] = rig
	return rig
end

-- Only when they change: this is asked every frame.
local function writeWords(rig: DownedRig, player: Player, shown: number)
	if rig.shown == shown then
		return
	end
	rig.shown = shown
	local isWaiting = shown == WAITING
	rig.stripe.BackgroundColor3 = if isWaiting then COLOR_DOWNED else COLOR_CHANNELING
	rig.whoLabel.Text = if isWaiting then player.DisplayName else Text.t("revive.reviving")
	rig.statusLabel.TextColor3 = if isWaiting then Theme.DANGER_TEXT else COLOR_CHANNELING
	rig.statusLabel.Text = if isWaiting
		then Text.t("revive.downed")
		else Text.t("revive.seconds", { s = Text.number(shown / 10, 1) })
end

local seen: { [Player]: boolean } = {}

local function step()
	table.clear(seen)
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
					writeWords(rig, player, math.round(rem * 10))
				else
					writeWords(rig, player, WAITING)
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
