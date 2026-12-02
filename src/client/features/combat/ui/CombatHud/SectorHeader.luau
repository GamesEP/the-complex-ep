--!strict
--[[
	Top-center Sector Hazard pill: floor, room, difficulty, wave and hostiles, read from the
	attributes the server keeps on the World folder. `roomLabel` is the wording, `SectorHeader`
	the plate; `compact` swaps to the short form on small screens.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local PILL_PADDING = 7
local PILL_ACCENT_WIDTH = 4
local LABEL_HEIGHT = 18

local function roomLabel(room: { [string]: any }, compact: boolean): (string, Color3)
	local diff = Difficulty.get(room.Difficulty)
	local floorIdx = if type(room.Floor) == "number" then math.floor(room.Floor) else 1
	local roomIdx = if type(room.Room) == "number" then math.floor(room.Room) else 1
	local roomCount = if type(room.RoomCount) == "number" then math.floor(room.RoomCount) else Config.ROOMS_PER_FLOOR
	local runState = room.RunState

	if runState == "victory" then
		return if compact then "FORTALEZA PURGADA" else `P{floorIdx}  ✦  {diff.shortName}  ✦  FORTALEZA PURGADA`,
			ui.VITAL
	end
	if runState == "defeat" then
		return if compact then "DERROTA" else `P{floorIdx}  ✦  {diff.shortName}  ✦  CAÍDA EN COMBATE`, ui.STRIKE
	end
	if runState == "transition" or room.DoorOpen == true then
		if roomIdx >= roomCount then
			local nextFloor = floorIdx + 1
			if compact then
				return `PORTAL NORTE  ·  P{nextFloor} S1/{roomCount}`, ui.VITAL
			end
			return `PLANTA {floorIdx} PURGADA  ✦  CRUZA EL PORTAL NORTE → PLANTA {nextFloor} · SALA 1/{roomCount}`,
				ui.VITAL
		end
		local nextRoom = roomIdx + 1
		if compact then
			return `PORTAL NORTE  ·  SALA {nextRoom}/{roomCount}`, ui.VITAL
		end
		return `CÁMARA {roomIdx}/{roomCount} PURGADA  ✦  CRUZA EL PORTAL NORTE → SALA {nextRoom}/{roomCount}`,
			ui.VITAL
	end
	if runState ~= "fighting" and room.RoomState ~= "fighting" then
		return if compact
			then "PREPARANDO..."
			else `P{floorIdx} · SALA {roomIdx}/{roomCount}  ✦  {diff.shortName}  ✦  PREPARANDO`,
			ui.MUTED
	end
	local wave = room.Wave or 1
	local waveCount = room.WaveCount or 1
	local left = room.EnemiesLeft or 0
	if compact then
		return `S{roomIdx}/{roomCount} · O{wave}/{waveCount} · {left}`, diff.color
	end
	return `P{floorIdx} · SALA {roomIdx}/{roomCount}  ✦  {diff.shortName}  ✦  OLEADA {wave}/{waveCount}  ·  {left} ENEMIGOS`,
		diff.color
end

local function SectorHeader(props)
	return React.createElement("Frame", {
		Name = "TopCenter",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, props.topOffset),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		SectorBar = React.createElement(ui.Panel, {
			name = "SectorBar",
			order = 1,
			size = UDim2.fromOffset(0, 0),
			automaticSize = Enum.AutomaticSize.XY,
			padding = PILL_PADDING,
			accentColor = props.accent,
			accent = "left",
			accentWidth = PILL_ACCENT_WIDTH,
		}, {
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromOffset(0, LABEL_HEIGHT),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = if props.compact then 13 else 14,
				TextColor3 = ui.TEXT,
				Text = props.text,
			}),
		}),
	})
end

return {
	roomLabel = roomLabel,
	SectorHeader = SectorHeader,
}
