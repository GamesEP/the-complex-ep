--!strict
--[[
	The Cenizas block of the result plate (plans/gdd/ui.md, roadmap RP-07): what the run paid, line
	by line, and the new balance. Hook-free: `RunResult` reads the attributes and passes them in.
	What each attribute means, and when it is absent, is in docs/progression.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.features.progression.Progression)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local StatRow = require(Client.features.run.ui.StatRow)
local ui = require(Client.ui.theme.Widgets)

-- Two lines of the unsaved notice at its text size.
local NOTICE_HEIGHT = 40

export type Earned = {
	enemies: number,
	rooms: number,
	floors: number,
	bosses: number,
	total: number,
}

export type Props = {
	layoutOrder: number,
	accent: Color3,
	-- nil when the run was not saved, which is not the same as having earned 0.
	earned: Earned?,
	wallet: number,
	rowHeight: number,
	rowGap: number,
}

local RunEarnings = {}

-- The block's height in design units, so the plate knows whether it fits before drawing it.
function RunEarnings.height(earned: Earned?, rowHeight: number, rowGap: number): number
	if not earned then
		return rowHeight + rowGap + NOTICE_HEIGHT
	end
	-- The heading and six rows, the divider, and the gaps between those eight.
	return 7 * rowHeight + 1 + 7 * rowGap
end

function RunEarnings.Panel(props: Props): any
	local rowHeight = props.rowHeight
	local children: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, props.rowGap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, rowHeight),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = 15,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "CENIZAS",
		}),
	}

	local function row(order: number, label: string, value: string, color: Color3?)
		return React.createElement(StatRow, {
			order = order,
			height = rowHeight,
			label = label,
			value = value,
			color = color,
		})
	end

	local earned = props.earned
	if earned then
		children.Enemies = row(2, "ENEMIGOS", `+{Progression.formatAmount(earned.enemies)}`)
		children.Rooms = row(3, "SALAS", `+{Progression.formatAmount(earned.rooms)}`)
		children.Floors = row(4, "PLANTAS", `+{Progression.formatAmount(earned.floors)}`)
		children.Bosses = row(5, "JEFES", `+{Progression.formatAmount(earned.bosses)}`)
		children.Divider = React.createElement("Frame", {
			LayoutOrder = 6,
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		})
		children.Total = row(7, "CENIZAS GANADAS", `+{Progression.formatAmount(earned.total)}`, props.accent)
		children.Wallet = row(8, "SALDO", Progression.formatAmount(props.wallet))
	else
		children.Unsaved = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, NOTICE_HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 14,
			TextWrapped = true,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = "Esta partida no se pudo guardar: no suma Cenizas.",
		})
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, RunEarnings.height(earned, rowHeight, props.rowGap)),
		BackgroundTransparency = 1,
	}, children)
end

return RunEarnings
