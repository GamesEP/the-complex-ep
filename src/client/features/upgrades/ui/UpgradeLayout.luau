--!strict
--[[
	Where the lines of the upgrade banner go and how large its cards are (docs/upgrades.md, "Where the cards
	go"). The script of ui-mockups/design/upgrade-choice.html does the same arithmetic.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BannerPlan = require(ReplicatedStorage:WaitForChild("Shared").features.upgrades.BannerPlan)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)
local Layout = require(Client.ui.ScreenMetrics)
local TouchArc = require(Client.ui.TouchArc)

local Theme = Kit.Theme
local SPACE = Theme.SPACE

-- The style rank's column beside the settings button, on a phone held sideways (combat's `StyleBadge`).
local RANK_WIDTH = 112
-- Lines of effect a card has: on a wide screen, in a row of a phone, and in a column of one.
local LINES = { wide = 3, compact = 2, column = 1 }
-- Cards to a line on a phone held upright; four would not fit its upper half one over another.
local PAIRS_FROM = 4
-- Under this a card has no emblem; with less for its words, they are the brief ones; and so is an effect with
-- less than this over all its lines.
local MIN_WITH_EMBLEM = 200
local WHOLE_WORDS = 170
local WHOLE_EFFECT = 400

local UpgradeLayout = {}

export type Cards = {
	x: number,
	y: number,
	width: number,
	cellHeight: number,
	columns: number,
	hasEmblem: boolean,
	isBrief: boolean,
	isEffectBrief: boolean,
}

export type Place = {
	top: number,
	header: number,
	-- The middle of the header's line.
	centre: number,
	-- Where the button to deal again or go back has its middle when it is not in the header: on a phone.
	action: Vector2?,
	isColumn: boolean,
	cards: Cards,
}

-- `Kit.Card` from its top padding to its bottom one, with this many lines of effect: the last one ends over the
-- line inside an infusion's frame (`UpgradeChoice`'s `Trim`), and not on it.
local function heightFor(lines: number, metrics: Layout.Metrics): number
	local words = Kit.textLine("LABEL", metrics) + SPACE.XXS + Kit.textLine("TITLE", metrics) + SPACE.XXS
	return SPACE.S + words + lines * Kit.textLine("BODY", metrics) + SPACE.XS + SPACE.XXS
end

-- The end of the cards' room: the screen's margin, or the touch buttons at their height.
local function rightOf(metrics: Layout.Metrics, margin: number, top: number, bottom: number, jumpClear: number): number
	local boxes: { BannerPlan.Box } = {}
	if metrics.touch then
		for _, rect in TouchArc.rects(metrics.room, jumpClear) do
			table.insert(boxes, { Min = rect.Min, Max = rect.Max })
		end
	end
	return BannerPlan.rightLimit(metrics.room.X - margin, top, bottom, SPACE.S, boxes)
end

-- `inset` is `Layout.inset()`, and `jumpClear` is `Layout.jumpClearance()`.
function UpgradeLayout.place(count: number, metrics: Layout.Metrics, inset: number, jumpClear: number): Place
	local compact, room = metrics.compact, metrics.room.X
	local stack = Theme.upgradeBanner(compact, inset, room)
	local isColumn = stack.isColumn
	local margin = if compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	local columns = if not isColumn then count elseif count >= PAIRS_FROM then 2 else 1
	local lines = if not compact then LINES.wide elseif columns == 1 then LINES.column else LINES.compact
	local cellHeight = heightFor(lines, metrics)
	local rows = math.ceil(count / columns)
	local y = stack.top + stack.header + stack.gap + (if metrics.touch then stack.hang else 0)
	local bottom = y + rows * cellHeight + (rows - 1) * SPACE.M
	local left = margin + Theme.vitalsWidth(compact, room) + SPACE.S
	local right = rightOf(metrics, margin, y, bottom, jumpClear)
	local row = if isColumn
		then {
			x = left,
			width = math.floor(right - left),
			cardWidth = math.floor((right - left - SPACE.M * (columns - 1)) / columns),
		}
		else BannerPlan.row(columns, SPACE.M, room, left, right)

	local hasEmblem = row.cardWidth >= MIN_WITH_EMBLEM
	local icon = if compact then Theme.ICON.BUTTON else Theme.ICON.CARD
	local words = row.cardWidth - (if hasEmblem then SPACE.S + icon + SPACE.M else SPACE.M) - SPACE.S

	-- The input is on the label's line; the label is smaller on a wide screen, and leaves it that room.
	local key = if compact and not metrics.touch then Theme.ICON.GLYPH + SPACE.S else 0

	local hit = if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer
	local rowEnd = row.x + row.width
	local actionEnd = if isColumn
		-- Not the row's, which is whole units: the style rank is as near as it can be.
		then right
		else math.min(rowEnd, room - margin - hit - SPACE.S - RANK_WIDTH - SPACE.S)
	return {
		top = stack.top,
		header = stack.header,
		centre = if isColumn then (left + actionEnd - hit - SPACE.S) / 2 else room / 2,
		action = if compact then Vector2.new(actionEnd - hit / 2, y - SPACE.S - Theme.CONTROL.HIT.touch / 2) else nil,
		isColumn = isColumn,
		cards = {
			x = row.x,
			y = y,
			width = row.width,
			cellHeight = cellHeight,
			columns = columns,
			hasEmblem = hasEmblem,
			isBrief = words - key < WHOLE_WORDS,
			isEffectBrief = words * lines < WHOLE_EFFECT,
		},
	}
end

return UpgradeLayout
