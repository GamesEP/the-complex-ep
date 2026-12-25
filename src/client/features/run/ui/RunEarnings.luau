--!strict
--[[
	The Cenizas block of the result plate (plans/gdd/ui.md, roadmap RP-07): what the run paid, line
	by line, and the new balance. Hook-free: `RunResult` reads the attributes and passes them in.
	What each attribute means, and when it is absent, is in docs/progression.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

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
	-- What the protocols, the group's blessing and the player's boost added, and the weekly trial's prize;
	-- 0 is no line.
	protocols: number,
	blessing: number,
	boost: number,
	trial: number,
	total: number,
}

export type Props = {
	layoutOrder: number,
	accent: Color3,
	-- nil when the run was not saved, which is not the same as having earned 0.
	earned: Earned?,
	wallet: number,
}

local RunEarnings = {}

-- The block's height in design units, so the plate knows whether it fits before drawing it.
function RunEarnings.height(earned: Earned?): number
	if not earned then
		return StatRow.HEIGHT + StatRow.GAP + NOTICE_HEIGHT
	end
	-- The heading and at least six rows, the divider, and the gaps between them all.
	local rows = 7
	for _, extra in ipairs({ earned.protocols, earned.blessing, earned.boost, earned.trial }) do
		rows += if extra > 0 then 1 else 0
	end
	return rows * StatRow.HEIGHT + 1 + rows * StatRow.GAP
end

function RunEarnings.Panel(props: Props): any
	local children: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, StatRow.GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Heading = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, StatRow.HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = 15,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = Text.t("result.earned.title"),
		}),
	}

	local function row(order: number, label: string, value: string, color: Color3?)
		return React.createElement(StatRow.Row, {
			order = order,
			label = label,
			value = value,
			color = color,
		})
	end

	local earned = props.earned
	if earned then
		children.Enemies = row(2, Text.t("result.earned.enemies"), `+{Text.number(earned.enemies)}`)
		children.Rooms = row(3, Text.t("result.earned.rooms"), `+{Text.number(earned.rooms)}`)
		children.Floors = row(4, Text.t("result.earned.floors"), `+{Text.number(earned.floors)}`)
		children.Bosses = row(5, Text.t("result.earned.bosses"), `+{Text.number(earned.bosses)}`)
		if earned.protocols > 0 then
			children.Protocols = row(6, Text.t("result.earned.protocols"), `+{Text.number(earned.protocols)}`)
		end
		if earned.blessing > 0 then
			children.Blessing = row(7, Text.t("result.earned.blessing"), `+{Text.number(earned.blessing)}`)
		end
		if earned.boost > 0 then
			children.Boost = row(8, Text.t("result.earned.boost"), `+{Text.number(earned.boost)}`)
		end
		if earned.trial > 0 then
			children.Trial = row(9, Text.t("result.earned.trial"), `+{Text.number(earned.trial)}`, ui.GOLD_OLD)
		end
		children.Divider = React.createElement("Frame", {
			LayoutOrder = 10,
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = ui.BORDER,
			BorderSizePixel = 0,
		})
		children.Total = row(11, Text.t("result.earned.total"), `+{Text.number(earned.total)}`, props.accent)
		children.Wallet = row(12, Text.t("result.earned.wallet"), Text.number(props.wallet))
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
			Text = Text.t("result.unsaved"),
		})
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, RunEarnings.height(earned)),
		BackgroundTransparency = 1,
	}, children)
end

return RunEarnings
