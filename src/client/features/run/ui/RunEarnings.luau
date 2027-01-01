--!strict
--[[
	The Cenizas of the result (plans/gdd/ui.md, roadmap RP-07): what the run paid, line by line, and the
	new balance. Hook-free: `RunResult` reads the attributes and passes them in. What each attribute
	means, and when it is absent, is in docs/progression.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local create = React.createElement

type Source = { id: string, attribute: string, isExtra: boolean?, tone: Color3? }

-- In the order they are read. An extra that added nothing has no line.
local SOURCES: { Source } = {
	{ id = "enemies", attribute = Attr.Player.RunEarnedEnemies },
	{ id = "rooms", attribute = Attr.Player.RunEarnedRooms },
	{ id = "floors", attribute = Attr.Player.RunEarnedFloors },
	{ id = "bosses", attribute = Attr.Player.RunEarnedBosses },
	{ id = "protocols", attribute = Attr.Player.RunEarnedProtocols, isExtra = true },
	{ id = "blessing", attribute = Attr.Player.RunEarnedBlessing, isExtra = true },
	{ id = "boost", attribute = Attr.Player.RunEarnedBoost, isExtra = true },
	{ id = "trial", attribute = Attr.Player.RunEarnedTrial, isExtra = true, tone = Theme.GOLD_OLD },
}

export type Line = { id: string, amount: number, tone: Color3? }
export type Earned = { lines: { Line }, total: number, wallet: number }

local RunEarnings = {}

-- nil when the run was not saved for this player, which is not the same as having earned 0. The
-- attributes outlive a profile that stopped being ready, so the status is read with them.
function RunEarnings.read(player: { [string]: any }): Earned?
	local total = player[Attr.Player.RunEarnedTotal]
	if player[Attr.Player.ProfileStatus] ~= "ready" or type(total) ~= "number" then
		return nil
	end
	local lines: { Line } = {}
	for _, source in SOURCES do
		local amount = player[source.attribute] or 0
		if amount > 0 or not source.isExtra then
			table.insert(lines, { id = source.id, amount = amount, tone = source.tone })
		end
	end
	return { lines = lines, total = total, wallet = player[Attr.Player.Currency] or 0 }
end

local function totalFact(earned: Earned, order: number): any
	return create(Kit.Fact, {
		name = "Fact_total",
		label = Text.t("result.earned.total"),
		value = `+{Text.number(earned.total)}`,
		tone = Theme.VITAL,
		layoutOrder = order,
	})
end

local function facts(earned: Earned, hasTotal: boolean): any
	local children: { [string]: any } = {}
	local count = #earned.lines
	for index, line in earned.lines do
		children[line.id] = create(Kit.Fact, {
			name = `Fact_earned_{line.id}`,
			label = Text.t(`result.earned.{line.id}`),
			value = `+{Text.number(line.amount)}`,
			tone = line.tone,
			layoutOrder = index,
		})
	end
	children.Line = create(Kit.Divider, { layoutOrder = count + 1 })
	children.Total = if hasTotal then totalFact(earned, count + 2) else nil
	children.Wallet = create(Kit.Fact, {
		name = "Fact_wallet",
		label = Text.t("result.earned.wallet"),
		amount = Text.number(earned.wallet),
		layoutOrder = count + 3,
	})
	return create(Kit.Stack, { gap = Theme.SPACE.XS, layoutOrder = 2 }, children)
end

-- What was earned, by itself: for under a list that scrolls.
function RunEarnings.Total(props: { earned: Earned, width: UDim }): any
	return create(Kit.Stack, { gap = Theme.SPACE.XS, width = props.width }, {
		Line = create(Kit.Divider, { layoutOrder = 1 }),
		Total = totalFact(props.earned, 2),
	})
end

export type ColumnProps = { earned: Earned?, hasTotal: boolean, width: UDim, layoutOrder: number }

function RunEarnings.Column(props: ColumnProps): any
	return create(Kit.Stack, { name = "Ashes", width = props.width, layoutOrder = props.layoutOrder }, {
		Head = create(Kit.Section, { title = Text.t("result.earned.title"), layoutOrder = 1 }),
		Facts = if props.earned then facts(props.earned, props.hasTotal) else nil,
		Unsaved = if props.earned
			then nil
			else create(Kit.Text, {
				name = "Unsaved",
				role = "BODY",
				text = Text.t("result.unsaved"),
				size = UDim2.fromScale(1, 0),
				automaticSize = Enum.AutomaticSize.Y,
				layoutOrder = 2,
			}),
	})
end

return RunEarnings
