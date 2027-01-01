--!strict
--[[
	The squad on the result (plans/gdd/ui.md, RunResult): one row per player with their title and their
	answer, or one line on a phone. Hook-free: `RunResult` reads the attributes and passes them in, and
	`ReplayStore` decides what each state says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ReplayStore = require(Client.features.run.stores.ReplayStore)
local Layout = require(Client.ui.ScreenMetrics)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

-- Of the name, the title and the status in a line.
local LINE_SHARES = { 0.32, 0.4, 0.28 }

export type Member = {
	userId: number,
	name: string,
	-- "" until the player has one.
	title: string,
	choice: string,
	trip: string,
}

local ReplayPanel = {}

local function toneOf(member: Member): Color3
	return if ReplayStore.isReady(member.choice, member.trip) then Theme.VITAL else Theme.MUTED
end

-- What a status takes at the end of a row: its own words, so a short one never cuts a title.
local function statusWidth(status: string, metrics: Layout.Metrics): number
	local size = Kit.textSize("LABEL", metrics)
	local words = TextService:GetTextSize(Text.upper(status), size, Theme.TYPE.LABEL.font, Vector2.one * math.huge)
	return math.ceil(words.X) + 2 * Theme.SPACE.XS
end

local function row(member: Member, index: number, metrics: Layout.Metrics): any
	local status = ReplayStore.status(member.choice, member.trip)
	return create(Kit.Row, {
		key = member.userId,
		name = `Member_{index}`,
		title = member.name,
		label = if member.title ~= "" then member.title else nil,
		labelColor = Theme.GOLD_OLD,
		trailing = create(Kit.Tag, { text = status, tone = toneOf(member) }),
		trailingWidth = statusWidth(status, metrics),
		layoutOrder = index,
	})
end

-- The same on one line, where a row does not fit.
local function line(member: Member, index: number, height: number): any
	local function cell(at: number, left: number, over: { [string]: any }): any
		local isLast = at == #LINE_SHARES
		over.isTruncated = true
		over.position = UDim2.fromScale(left, 0)
		over.size = UDim2.new(LINE_SHARES[at], if isLast then 0 else -Theme.SPACE.S, 1, 0)
		over.alignment = if isLast then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
		return create(Kit.Text, over)
	end
	return create(Kit.Stack, {
		key = member.userId,
		name = `Member_{index}`,
		size = UDim2.new(1, 0, 0, height),
		layoutOrder = index,
	}, {
		-- A frame of its own: the stack would place them one under the other.
		Cells = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, {
			Name = cell(1, 0, { role = "BODY", text = member.name }),
			Title = cell(2, LINE_SHARES[1], { role = "BODY", text = member.title, color = Theme.GOLD_OLD }),
			Status = cell(3, LINE_SHARES[1] + LINE_SHARES[2], {
				role = "LABEL",
				text = ReplayStore.status(member.choice, member.trip),
				color = toneOf(member),
				isUpper = true,
			}),
		}),
	})
end

export type Props = {
	members: { Member },
	-- One line each, and no heading.
	isCompact: boolean,
	metrics: Layout.Metrics,
	width: UDim,
	gap: number,
	layoutOrder: number,
}

function ReplayPanel.Squad(props: Props): any
	local rows: { any } = {}
	local lineHeight = Kit.textLine("BODY", props.metrics)
	for index, member in props.members do
		table.insert(
			rows,
			if props.isCompact then line(member, index, lineHeight) else row(member, index, props.metrics)
		)
	end
	return create(Kit.Stack, {
		name = "Squad",
		width = props.width,
		gap = props.gap,
		layoutOrder = props.layoutOrder,
	}, {
		Head = if props.isCompact
			then nil
			else create(Kit.Section, { title = Text.t("result.squad"), layoutOrder = 0 }),
		Rows = create(React.Fragment, nil, rows),
	})
end

return ReplayPanel
