--!strict
--[[
	The interface over an enemy's head: the outline of its health bar, the alert before a big attack,
	and the "this one is after you" chevron. Each mark is built the first frame it is needed. What is a
	3D part, a Highlight or a Trail is `EnemyOverlays`. See docs/combat.md.

	Design: ui-mockups/design/world-markers.html.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)

local Client = script:FindFirstAncestor("Client")
local WorldMarker = require(Client.ui.WorldMarker)
local Theme = require(Client.ui.theme.Palette)

local Types = require(script.Parent.Types)

type Rig = Types.Rig

local EnemyMarkers = {}

local ALERT_HEIGHT = 3.4 -- above the top of the body
local ALERT_BOB = 0.32
local ALERT_BOB_FREQ = 14
-- Of its disc, as an actuator's emblem is.
local ALERT_EMBLEM_SHARE = 0.5
-- It stands on its height and is not centred on it: centred, it hid the health bar on a phone, where
-- a stud is half the pixels and the disc is not.
local ALERT_ANCHOR = Vector2.new(0, 0.5)

-- A billboard and not a Highlight: up to 25 enemies can target one player, and Roblox draws only 31
-- Highlights in total (CD-03).
local TARGET_MARK_HEIGHT = 0.9 -- above the top of the body
-- The chevron hangs from its height, for the same reason. It fills the middle half of its box.
local TARGET_MARK_ANCHOR = Vector2.new(0, -0.24)

local localUserId = Players.LocalPlayer.UserId

local clearRigPart: (rig: Rig, field: string) -> () = nil :: any

function EnemyMarkers.init(context: Types.Context)
	clearRigPart = context.clearRigPart
end

-- The server builds the bars, with their colours, and moves their fills (`EnemyService/Spawn`, `Elite`); this
-- makes them the kit's. By instance, as each replicates: a model can arrive before what is in it.
function EnemyMarkers.dress(inst: Instance)
	if inst:IsA("BillboardGui") then
		if inst.Name == "Health" then
			inst.ClipsDescendants = false
		end
	elseif inst:IsA("Frame") and (inst.Name == "HealthBack" or inst.Name == "ArmorBack") then
		WorldMarker.dressTrack(inst)
	end
end

local function createAlert(body: BasePart): BillboardGui
	local gui = WorldMarker.billboard("EnemyAlertIcon", UDim2.fromOffset(Theme.MARKER_ALERT, Theme.MARKER_ALERT))
	gui.SizeOffset = ALERT_ANCHOR
	gui.Adornee = body
	local disc = WorldMarker.disc(gui, "AlertDisc", Theme.EMBER)
	WorldMarker.emblem(disc, "alert", Theme.EMBER, ALERT_EMBLEM_SHARE, false)
	gui.Parent = body
	return gui
end

-- Before a grab, a rush or Paso Fantasma: the server says when.
local function updateAlert(rig: Rig, clock: number)
	if rig.attrs[Attr.Enemy.AlertIcon] ~= true then
		clearRigPart(rig, "alertGui")
		return
	end
	local alert = rig.alertGui
	if not alert or not alert.Parent then
		alert = createAlert(rig.body)
		rig.alertGui = alert
	end
	if alert then
		local bob = ALERT_BOB * math.abs(math.sin(clock * ALERT_BOB_FREQ))
		alert.StudsOffset = Vector3.new(0, rig.body.Size.Y / 2 + ALERT_HEIGHT + bob, 0)
	end
end

local function createTargetMark(body: BasePart): BillboardGui
	local gui = WorldMarker.billboard("TargetMark", UDim2.fromOffset(Theme.MARKER, Theme.MARKER))
	gui.SizeOffset = TARGET_MARK_ANCHOR
	gui.StudsOffset = Vector3.new(0, body.Size.Y / 2 + TARGET_MARK_HEIGHT, 0)
	gui.Adornee = body
	WorldMarker.emblem(gui, "down", Theme.DANGER, 1, true)
	gui.Parent = body
	return gui
end

local function updateTargetMark(rig: Rig)
	local targeted = rig.attrs[Attr.Enemy.TargetUserId] == localUserId
	local mark = rig.targetMark
	if mark then
		if mark.Enabled ~= targeted then
			mark.Enabled = targeted
		end
	elseif targeted then
		rig.targetMark = createTargetMark(rig.body)
	end
end

function EnemyMarkers.update(rig: Rig, clock: number)
	updateAlert(rig, clock)
	updateTargetMark(rig)
end

return EnemyMarkers
