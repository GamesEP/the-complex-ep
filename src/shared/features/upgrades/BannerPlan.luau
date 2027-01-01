--!strict
--[[
	How wide the upgrade cards are and where their row starts (docs/upgrades.md, "Where the cards go").
	Pure: what is on the screen around them comes from `UpgradeLayout`, in design units from the room's
	top-left. ui-mockups/design/upgrade-choice.html does the same sums.
]]

local BannerPlan = {}

-- A card narrower than the first is used only when there is no more room; one wider than the second is mostly empty.
local MIN_CARD = 240
local MAX_CARD = 288

export type Box = { Min: Vector2, Max: Vector2 }
export type Row = { x: number, cardWidth: number, width: number }

-- How far right a row between `top` and `bottom` goes: `limit`, or `clear` short of the first of `boxes` at its height.
function BannerPlan.rightLimit(limit: number, top: number, bottom: number, clear: number, boxes: { Box }): number
	for _, box in boxes do
		if box.Min.Y < bottom + clear and box.Max.Y > top - clear then
			limit = math.min(limit, box.Min.X - clear)
		end
	end
	return limit
end

-- In the middle of the room while the cards fit between `left` and its mirror; wider than that, from `left` on.
function BannerPlan.row(count: number, gap: number, roomWidth: number, left: number, right: number): Row
	local gaps = gap * (count - 1)
	local centred = math.clamp((roomWidth - 2 * left - gaps) / count, MIN_CARD, MAX_CARD)
	local cardWidth = math.floor(math.min(centred, (right - left - gaps) / count))
	local width = cardWidth * count + gaps
	return { x = math.max(left, (roomWidth - width) / 2), cardWidth = cardWidth, width = width }
end

function BannerPlan.selfTest()
	-- A 667x375 phone: the third ability's button is at the height of the cards, and Attack under them.
	local slot3: Box = { Min = Vector2.new(868.9, 233.7), Max = Vector2.new(932.9, 297.7) }
	local attack: Box = { Min = Vector2.new(860.9, 305.7), Max = Vector2.new(940.9, 385.7) }
	local right = BannerPlan.rightLimit(940.9, 176.9, 262.9, 8, { slot3, attack })
	assert(math.abs(right - 860.9) < 0.01, "the row stops short of the button beside it, and of no other")
	for count = 3, 4 do
		local row = BannerPlan.row(count, 12, 952.9, 196, right)
		assert(row.x >= 196 and row.x + row.width <= right, `{count} cards fit between the vitals and the buttons`)
	end
	local wide = BannerPlan.row(3, 12, 1920, 242, 1900)
	assert(wide.cardWidth == MAX_CARD and wide.x == (1920 - wide.width) / 2, "with room to spare they are centred")
end

return BannerPlan
