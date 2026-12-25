--!strict
--[[
	The group's part of the result plate (plans/gdd/ui.md, RunResult): one row per player with their
	title and their answer, and the line above the buttons. Hook-free: `RunResult` reads the attributes
	and passes them in, and `ReplayStore` decides what each state says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ReplayStore = require(Client.features.run.stores.ReplayStore)
local ui = require(Client.ui.theme.Widgets)

-- A name, a title and a status fit on one line from this width on, in text sizes.
local ONE_LINE_WIDTH = 34
local LINE_SPACE = 6
local ROW_GAP = 4
local COLUMN_GAP = 8
local DIVIDER_GAP = 6

export type Member = {
	userId: number,
	name: string,
	-- "" until the player has one.
	title: string,
	choice: string,
	trip: string,
}

local ReplayPanel = {}

local function isOneLine(width: number, textSize: number): boolean
	return width >= ONE_LINE_WIDTH * textSize
end

local function rowHeight(width: number, textSize: number): number
	return (if isOneLine(width, textSize) then 1 else 2) * (textSize + LINE_SPACE)
end

-- Heights in design units, so the plate knows whether it fits before drawing it.
function ReplayPanel.height(count: number, width: number, textSize: number): number
	return 1 + DIVIDER_GAP + count * rowHeight(width, textSize) + (count - 1) * ROW_GAP
end

function ReplayPanel.noteHeight(width: number, textSize: number): number
	return rowHeight(width, textSize)
end

local function rowText(props: {
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3,
	position: UDim2,
	size: UDim2,
	alignX: Enum.TextXAlignment?,
}): any
	return React.createElement("TextLabel", {
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		Font = props.font,
		TextSize = props.textSize,
		TextColor3 = props.color,
		TextXAlignment = props.alignX or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = props.text,
	})
end

local function memberRow(member: Member, order: number, width: number, textSize: number): any
	local oneLine = isOneLine(width, textSize)
	local line = textSize + LINE_SPACE
	local top = if oneLine then 0 else line
	local status = ReplayStore.status(member.choice, member.trip)
	return React.createElement("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, rowHeight(width, textSize)),
		BackgroundTransparency = 1,
	}, {
		Name = rowText({
			text = member.name,
			font = ui.TITLE_FONT,
			textSize = textSize,
			color = ui.TEXT,
			position = UDim2.new(),
			size = if oneLine then UDim2.new(0.38, -COLUMN_GAP, 0, line) else UDim2.new(1, 0, 0, line),
		}),
		Title = rowText({
			text = member.title,
			font = ui.BODY_FONT,
			textSize = textSize,
			color = ui.GOLD_OLD,
			position = UDim2.new(if oneLine then 0.38 else 0, 0, 0, top),
			size = UDim2.new(if oneLine then 0.32 else 0.54, 0, 0, line),
		}),
		Status = rowText({
			text = status,
			font = ui.MONO_FONT,
			textSize = textSize,
			color = if ReplayStore.isReady(member.choice, member.trip) then ui.VITAL else ui.MUTED,
			position = UDim2.new(if oneLine then 0.7 else 0.54, 0, 0, top),
			size = UDim2.new(if oneLine then 0.3 else 0.46, 0, 0, line),
			alignX = Enum.TextXAlignment.Right,
		}),
	})
end

function ReplayPanel.Panel(props: { layoutOrder: number, members: { Member }, width: number, textSize: number }): any
	local rows: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, ROW_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, member in ipairs(props.members) do
		rows[`Member_{member.userId}`] = memberRow(member, index, props.width, props.textSize)
	end
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, ReplayPanel.height(#props.members, props.width, props.textSize)),
		BackgroundTransparency = 1,
	}, {
		Divider = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		}),
		Rows = React.createElement("Frame", {
			Position = UDim2.fromOffset(0, 1 + DIVIDER_GAP),
			Size = UDim2.new(1, 0, 1, -1 - DIVIDER_GAP),
			BackgroundTransparency = 1,
		}, rows),
	})
end

function ReplayPanel.Note(props: { layoutOrder: number, text: string, width: number, textSize: number }): any
	return React.createElement("TextLabel", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, ReplayPanel.noteHeight(props.width, props.textSize)),
		BackgroundTransparency = 1,
		Font = ui.BODY_FONT,
		TextSize = props.textSize,
		TextWrapped = true,
		TextColor3 = ui.TEXT,
		Text = props.text,
	})
end

return ReplayPanel
