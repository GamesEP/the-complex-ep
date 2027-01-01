--!strict
--[[
	Top-center: floor, room, difficulty, wave and hostiles, read from the attributes the server keeps on
	the World folder, in one line. A run with Containment Protocols names them on a second one. The plate
	ends above the upgrade cards (`Theme.upgradeBanner`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Text = require(Shared.core.Text)
local Protocols = require(Shared.features.run.Protocols)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

-- More than this many are counted instead of named where there is little room, and on a phone held upright. Where
-- it is said, the weekly trial takes the room of one: the reroll of the upgrade cards is beside the plate.
local COMPACT_NAMES = 3
local PORTRAIT_NAMES = 1

-- Upright each line has to be one: a second would reach the upgrade cards and the squad's letter.
export type Form = "wide" | "compact" | "portrait"

local function roomLabel(room: { [string]: any }, form: Form): (string, Color3)
	local diff = Difficulty.get(room.Difficulty)
	local floorIdx = if type(room.Floor) == "number" then math.floor(room.Floor) else 1
	local roomIdx = if type(room.Room) == "number" then math.floor(room.Room) else 1
	local roomCount = if type(room.RoomCount) == "number" then math.floor(room.RoomCount) else Config.ROOMS_PER_FLOOR
	local runState = room.RunState

	local args = {
		floor = floorIdx,
		nextFloor = floorIdx + 1,
		room = roomIdx,
		nextRoom = roomIdx + 1,
		rooms = roomCount,
		wave = room.Wave or 1,
		waves = room.WaveCount or 1,
		n = room.EnemiesLeft or 0,
		difficulty = Text.msg(`difficulty.{diff.id}.short`),
	}
	local function say(state: string): string
		return Text.t(if form == "wide" then `hud.sector.{state}` else `hud.sector.{state}.compact`, args)
	end

	if runState == "victory" then
		return say("victory"), Theme.VITAL
	end
	if runState == "defeat" then
		return say("defeat"), Theme.DANGER
	end
	if runState == "transition" or room.DoorOpen == true then
		local state = if roomIdx >= roomCount then "nextFloor" else "nextRoom"
		return if form == "portrait" then Text.t(`hud.sector.{state}.portrait`, args) else say(state), Theme.FOCUS
	end
	if runState ~= "fighting" and room.RoomState ~= "fighting" then
		return say("preparing"), Theme.MUTED
	end
	return say("fighting"), Theme.TEXT
end

-- The protocols this run is played with, or nil without any. A phone held upright has one short line for
-- them, which leaves out whose list it is.
local function protocolsLabel(room: { [string]: any }, form: Form): string?
	local ids = Protocols.parse(room.Protocols)
	if #ids == 0 then
		return nil
	end
	local isPortrait = form == "portrait"
	local parts: { string } = {}
	if room.WeeklyTrial == true and not isPortrait then
		table.insert(parts, Text.t("hud.sector.trial"))
	end
	local most = if isPortrait then PORTRAIT_NAMES else COMPACT_NAMES - #parts
	if form ~= "wide" and #ids > most then
		table.insert(
			parts,
			Text.t(if isPortrait then "hud.sector.protocols.portrait" else "hud.sector.protocols", { n = #ids })
		)
	else
		for _, id in ipairs(ids) do
			table.insert(parts, Text.t(`protocol.{id}.title`))
		end
	end
	local bonus = if type(room.ProtocolBonus) == "number" then room.ProtocolBonus else 0
	table.insert(parts, `+{math.round(bonus * 100)}%`)
	return table.concat(parts, " · ")
end

export type Props = {
	text: string,
	tone: Color3,
	protocols: string?,
	top: number,
	-- On a phone held upright, what is left between its neighbours. Otherwise it is in the middle of the
	-- room and as wide as what it says.
	slot: { left: number, width: number }?,
}

local function line(props: Props, name: string, role: string, text: string, color: Color3, layoutOrder: number): any
	local isInSlot = props.slot ~= nil
	return React.createElement(Kit.Text, {
		name = name,
		layoutOrder = layoutOrder,
		role = role,
		text = text,
		color = color,
		alignment = Enum.TextXAlignment.Center,
		isFitted = not isInSlot,
		size = if isInSlot then UDim2.fromScale(1, 0) else nil,
		automaticSize = if isInSlot then Enum.AutomaticSize.Y else nil,
	})
end

local function SectorHeader(props: Props)
	local slot, protocols = props.slot, props.protocols
	local anchorPoint = if slot then Vector2.zero else Vector2.new(0.5, 0)
	local position = if slot then UDim2.fromOffset(slot.left, props.top) else UDim2.new(0.5, 0, 0, props.top)
	if not slot and not protocols then
		return React.createElement(Kit.Pill, {
			name = "Sector",
			anchorPoint = anchorPoint,
			position = position,
			text = props.text,
			tone = props.tone,
		})
	end
	return React.createElement(Kit.Panel, {
		name = "Sector",
		anchorPoint = anchorPoint,
		position = position,
		width = if slot then UDim.new(0, slot.width) else nil,
		gap = 0,
		-- Two lines end where one and its padding would: the upgrade cards start right under them.
		padY = Theme.SPACE.XS,
		horizontal = Enum.HorizontalAlignment.Center,
	}, {
		State = line(props, "State", "DATA", props.text, Theme.textTone(props.tone), 1),
		Protocols = if protocols then line(props, "Protocols", "LABEL", protocols, Theme.EMBER_CORE, 2) else nil,
	})
end

return {
	roomLabel = roomLabel,
	protocolsLabel = protocolsLabel,
	SectorHeader = SectorHeader,
}
