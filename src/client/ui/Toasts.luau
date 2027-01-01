--!strict
--[[
	Where a `Kit.Toast` goes over a fight and over a dialog, and for how long, for the two screens that put one over
	everything: `RunNotice` and `ProfileNotice`. They share the places, and this is why they never share one at the
	same time. In design units. See docs/ui-design-system.md#toast.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Layout = require(script.Parent.ScreenMetrics)
local TopStrip = require(script.Parent.TopStrip)
local Theme = require(script.Parent.theme.Palette)

local SPACE = Theme.SPACE

local Toasts = {}

export type Place = {
	-- The middle of its top edge.
	position: UDim2,
	-- The most it takes, when that is less than `Kit.Toast`'s own.
	maxWidth: number?,
	-- In the strip of Roblox's bar, which whoever shows it says with `TopStrip.useToast`.
	isInStrip: boolean,
}

local function inStrip(metrics: Layout.Metrics, barEnd: number): Place
	return {
		position = UDim2.fromOffset(metrics.room.X / 2, Theme.MARGIN_COMPACT),
		maxWidth = TopStrip.toastWidth(metrics, barEnd),
		isInStrip = true,
	}
end

-- Right under the sector's plate, or under the upgrade cards while there are any. A phone held sideways has no
-- room under those: there it goes over the sector's plate, in the strip. Clear of the vitals on both.
function Toasts.overFight(metrics: Layout.Metrics, inset: number, barEnd: number, hasOffer: boolean): Place
	local room = metrics.room.X
	local banner = Theme.upgradeBanner(metrics.compact, inset, room)
	local top = banner.top
	if hasOffer then
		if metrics.compact and not banner.isColumn then
			return inStrip(metrics, barEnd)
		end
		top += banner.header + banner.gap + banner.cards + banner.gap
	elseif banner.isColumn then
		-- The style rank is right over it, and a little taller than the button the banner starts under.
		top += SPACE.M
	end
	local left, right, maxWidth = 0, room, nil :: number?
	if metrics.compact then
		left = Theme.MARGIN_COMPACT + Theme.vitalsWidth(true, room) + SPACE.S
		-- Upright it has what is right of the vitals, as the cards do; sideways it stays in the middle.
		right = room - (if banner.isColumn then Theme.MARGIN_COMPACT else left)
		maxWidth = right - left
	end
	return { position = UDim2.fromOffset((left + right) / 2, top), maxWidth = maxWidth, isInStrip = false }
end

-- With no fight under it: in the same line, from side to side.
function Toasts.overLobby(metrics: Layout.Metrics, inset: number, barEnd: number): Place
	local place = Toasts.overFight(metrics, inset, barEnd, true)
	if place.isInStrip then
		return place
	end
	return { position = UDim2.new(0.5, 0, 0, place.position.Y.Offset), isInStrip = false }
end

-- Over what opens in the middle of the screen: at the top margin. On a phone a moment fills the screen: held
-- sideways, in the strip; upright, where that has no width for it, under a moment's headline.
function Toasts.overDialog(metrics: Layout.Metrics, inset: number, barEnd: number): Place
	local isUpright = metrics.room.X < metrics.room.Y
	if metrics.compact and not isUpright then
		return inStrip(metrics, barEnd)
	end
	local top = inset
		+ (
			if metrics.compact
				then Theme.MARGIN_COMPACT + SPACE.XL + Theme.TYPE.HERO.compactLine + SPACE.S
				else Theme.MARGIN
		)
	return { position = UDim2.new(0.5, 0, 0, top), isInStrip = false }
end

-- Whether to show `isOn` now: never while `isHeld`, then for `seconds` whole, and then no more until it turns
-- on again.
function Toasts.useOnce(isOn: boolean, isHeld: boolean, seconds: number): boolean
	local isDone, setDone = React.useState(false)
	local isShown = isOn and not isHeld and not isDone
	React.useEffect(function()
		if not isOn then
			setDone(false)
		end
	end, { isOn })
	React.useEffect(function(): (() -> ())?
		if not isShown then
			return nil
		end
		local thread = task.delay(seconds, setDone, true)
		return function()
			-- It may be this very thread that ends it, which cannot cancel itself.
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { isShown })
	return isShown
end

return Toasts
