--!strict
--[[
	Top-center Gothic stone & wrought-iron Sector Banner: floor, room, difficulty, wave and
	hostiles, read from the attributes the server keeps on the World folder. Framed with a top
	skull crest and spiked circular side medallions (`docs/ui-design-system.md`). A run with
	Containment Protocols names them on a second line, and the bar grows down to the upgrade cards.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Protocols = require(Shared.features.run.Protocols)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Gothic = ui.Gothic

-- More than this many are counted instead of named where there is little room.
local COMPACT_NAMES = 3
-- What the second line adds to the bar, by whether the screen is compact.
local PROTOCOLS_HEIGHT = { [true] = 12, [false] = 10 }
local PROTOCOLS_CHAR_WIDTH = 6.2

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

-- The protocols this run is played with, or nil without any.
local function protocolsLabel(room: { [string]: any }, compact: boolean): string?
	local ids = Protocols.parse(room.Protocols)
	if #ids == 0 then
		return nil
	end
	local parts: { string } = {}
	if room.WeeklyTrial == true then
		table.insert(parts, "RETO SEMANAL")
	end
	if compact and #ids > COMPACT_NAMES then
		table.insert(parts, `{#ids} PROTOCOLOS`)
	else
		for _, id in ipairs(ids) do
			table.insert(parts, Config.PROTOCOLS[id].title)
		end
	end
	local bonus = if type(room.ProtocolBonus) == "number" then room.ProtocolBonus else 0
	table.insert(parts, `+{math.round(bonus * 100)}%`)
	return table.concat(parts, " · ")
end

type SectorHeaderProps = {
	topOffset: number,
	text: string,
	protocols: string?,
	accent: Color3?,
	compact: boolean?,
}

local function SectorHeader(props: SectorHeaderProps)
	local accent = props.accent or ui.GOLD_OLD
	local compact = props.compact == true
	local protocols = props.protocols
	local textH = if compact then 28 else 36
	-- Down to where the upgrade cards begin (`ui.upgradeBanner`), and no further.
	local barH = textH + (if protocols then PROTOCOLS_HEIGHT[compact] else 0)
	local charW = if compact then 8 else 8.8
	local longest = math.max(#props.text * charW, if protocols then #protocols * PROTOCOLS_CHAR_WIDTH else 0)
	local barW = math.clamp(
		math.floor(longest) + (if compact then 34 else 68),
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
				Size = UDim2.new(1, 0, 0, if protocols then textH - 4 else textH),
				BackgroundTransparency = 1,
				-- Compact, it is all counters.
				Font = if compact then ui.MONO_FONT else ui.DISPLAY_FONT,
				TextSize = if compact then 14 else 16,
				TextColor3 = ui.TEXT,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.25,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = props.text,
				ZIndex = 5,
			}),
			Protocols = if protocols
				then React.createElement("TextLabel", {
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 0, 1, -4),
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					Font = ui.TITLE_FONT,
					TextSize = ui.labelSize(compact),
					TextColor3 = ui.EMBER_CORE,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Text = protocols,
					ZIndex = 5,
				})
				else nil,
		}),
	})
end

return {
	roomLabel = roomLabel,
	protocolsLabel = protocolsLabel,
	SectorHeader = SectorHeader,
}
