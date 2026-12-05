--!strict
--[[
	Top-center Gothic stone & wrought-iron Sector Banner: floor, room, difficulty, wave and
	hostiles, read from the attributes the server keeps on the World folder. Framed with a top
	skull crest and spiked circular side medallions (`docs/ui-design-system.md`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Gothic = ui.Gothic

local function roomLabel(room: { [string]: any }, compact: boolean): (string, Color3)
	local diff = Difficulty.get(room.Difficulty)
	local floorIdx = if type(room.Floor) == "number" then math.floor(room.Floor) else 1
	local roomIdx = if type(room.Room) == "number" then math.floor(room.Room) else 1
	local roomCount = if type(room.RoomCount) == "number" then math.floor(room.RoomCount) else Config.ROOMS_PER_FLOOR
	local runState = room.RunState

	if runState == "victory" then
		return if compact then "FORTALEZA PURGADA" else `P{floorIdx}  ·  {diff.shortName}  ·  FORTALEZA PURGADA`,
			ui.GOLD_OLD
	end
	if runState == "defeat" then
		return if compact then "DERROTA" else `P{floorIdx}  ·  {diff.shortName}  ·  CAÍDA EN COMBATE`,
			ui.BLOOD_BRIGHT
	end
	if runState == "transition" or room.DoorOpen == true then
		if roomIdx >= roomCount then
			local nextFloor = floorIdx + 1
			if compact then
				return `PORTAL NORTE  ·  P{nextFloor} S1/{roomCount}`, ui.GOLD_OLD
			end
			return `PLANTA {floorIdx} PURGADA  ·  CRUZA EL PORTAL NORTE → PLANTA {nextFloor} · SALA 1/{roomCount}`,
				ui.GOLD_OLD
		end
		local nextRoom = roomIdx + 1
		if compact then
			return `PORTAL NORTE  ·  SALA {nextRoom}/{roomCount}`, ui.GOLD_OLD
		end
		return `CÁMARA {roomIdx}/{roomCount} PURGADA  ·  CRUZA EL PORTAL NORTE → SALA {nextRoom}/{roomCount}`,
			ui.GOLD_OLD
	end
	if runState ~= "fighting" and room.RoomState ~= "fighting" then
		return if compact
			then "PREPARANDO..."
			else `P{floorIdx} · SALA {roomIdx}/{roomCount}  ·  {diff.shortName}  ·  PREPARANDO`,
			ui.MUTED
	end
	local wave = room.Wave or 1
	local waveCount = room.WaveCount or 1
	local left = room.EnemiesLeft or 0
	if compact then
		return `S{roomIdx}/{roomCount} · O{wave}/{waveCount} · {left}`, diff.color
	end
	return `P{floorIdx} · SALA {roomIdx}/{roomCount}  ·  {diff.shortName}  ·  OLEADA {wave}/{waveCount}  ·  {left} ENEMIGOS`,
		diff.color
end

type SectorHeaderProps = {
	topOffset: number,
	text: string,
	accent: Color3?,
	compact: boolean?,
}

local function SectorHeader(props: SectorHeaderProps)
	local accent = props.accent or ui.GOLD_OLD
	local compact = props.compact == true
	local barH = if compact then 28 else 36
	local charW = if compact then 6.8 else 8.8
	local barW = math.clamp(
		math.floor(#props.text * charW) + (if compact then 34 else 68),
		if compact then 164 else 380,
		if compact then 420 else 720
	)

	return React.createElement("Frame", {
		Name = "TopCenter",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, props.topOffset + (if compact then 2 else 6)),
		Size = UDim2.fromOffset(barW, barH),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		SectorBar = React.createElement("Frame", {
			Name = "SectorBar",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, {
			Surface = React.createElement(Gothic.StoneSurface, {
				innerRimColor = ui.BRONZE,
				zIndex = 1,
			}),
			OuterIron = React.createElement(ui.Outline, {
				color = ui.IRON_LIGHT,
				thickness = 2.2,
				transparency = 0.18,
			}),
			Crest = if not compact
				then React.createElement(Gothic.SkullCrest, {
					scale = 0.72,
					accentColor = ui.IRON_LIGHT,
					eyeColor = accent,
					zIndex = 8,
				})
				else nil,
			MedallionL = if not compact
				then React.createElement(Gothic.SideMedallion, {
					side = "left",
					accentColor = accent,
					zIndex = 7,
				})
				else nil,
			MedallionR = if not compact
				then React.createElement(Gothic.SideMedallion, {
					side = "right",
					accentColor = accent,
					zIndex = 7,
				})
				else nil,
			Label = React.createElement("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if compact then 13 else 16,
				TextColor3 = ui.TEXT,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.25,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = props.text,
				ZIndex = 5,
			}),
		}),
	})
end

return {
	roomLabel = roomLabel,
	SectorHeader = SectorHeader,
}
