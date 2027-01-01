--!strict
--[[
	Where the fight's touch actuators are, wrapped round Roblox's jump button: the combat HUD draws them
	there, and what opens over the fight keeps off them (docs/ui-design-system.md, "Safe areas and
	reserved zones"). In design units.
]]

local Theme = require(script.Parent.theme.Palette)

-- How far the right and the bottom edge of each one are from the corner.
type Place = { right: number, bottom: number }

local TouchArc = {}

-- The arc does not collapse into the corner when the jump button reports a tiny footprint.
TouchArc.MIN_CLEAR = 146

-- From the screen's own corner.
local function places(clear: number): { [string]: Place }
	return {
		Attack = { right = 12, bottom = clear + 4 },
		Dash = { right = clear + 4, bottom = 12 },
		Block = { right = clear + 76, bottom = 12 },
		Slot1 = { right = clear + 4, bottom = 84 },
		Slot2 = { right = math.max(100, clear - 46), bottom = math.max(156, clear + 10) },
		Slot3 = { right = 20, bottom = clear + 92 },
	}
end

-- The box of each one from the room's top-left. `clear` is how much of the corner the jump button keeps
-- (`Layout.jumpClearance()`), and never counts as less than `MIN_CLEAR`.
function TouchArc.rects(room: Vector2, clear: number): { [string]: Rect }
	local rects: { [string]: Rect } = {}
	for name, place in places(math.max(clear, TouchArc.MIN_CLEAR)) do
		local control = if name == "Attack" then Theme.CONTROL.ACTUATOR_MAIN else Theme.CONTROL.ACTUATOR
		local corner = room - Vector2.new(place.right, place.bottom)
		rects[name] = Rect.new(corner - Vector2.one * control.touch, corner)
	end
	return rects
end

return TouchArc
