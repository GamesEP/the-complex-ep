--!strict
--[[
	The strip of Roblox's own bar, from side to side: what of ours shares it and where each one ends. Every screen
	starts under it, so on a phone held sideways a toast that would cover something goes here; a build that is not
	production has the `BuildStamp` at its left and the `DevPanel`'s buttons at its right. The team's give way to
	the player's: while a toast is in it, the stamp and the quick bar are away.

	In design units. See docs/ui-design-system.md#toast and #build-stamp.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Holders = require(script.Parent.Holders)
local Layout = require(script.Parent.ScreenMetrics)
local Theme = require(script.Parent.theme.Palette)

local SPACE = Theme.SPACE

local TopStrip = {}

-- Where the stamp ends at the latest and the dev tools start, as a share of the screen. A phone held upright has
-- no toast there, so it may take more.
local STAMP_END, STAMP_END_UPRIGHT = 0.32, 0.7
-- The stamp is never narrower than this, which shows a commit's seven letters, wherever Roblox's buttons end.
TopStrip.STAMP_MIN = 84
-- How wide each of the dev tools' two buttons is.
TopStrip.PILL = 68

local taken = Holders.create()
-- Whether a toast is in the strip now, and the hook of the one that is.
TopStrip.isTaken = taken.isHeld
TopStrip.useToast = taken.use

local function marginOf(metrics: Layout.Metrics): number
	return if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
end

-- Where Roblox's own buttons end. They come and go (chat, voice), so it is followed.
function TopStrip.useBarEnd(metrics: Layout.Metrics): number
	local pixels, setPixels = React.useState(GuiService.TopbarInset.Min.X)
	React.useEffect(function()
		local function read()
			setPixels(GuiService.TopbarInset.Min.X)
		end
		read()
		local connection = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(read)
		return function()
			connection:Disconnect()
		end
	end, {})
	return pixels / metrics.scale
end

-- From where to where the build stamp may go.
function TopStrip.stamp(metrics: Layout.Metrics, barEnd: number): (number, number)
	local left = math.max(barEnd + SPACE.S, marginOf(metrics))
	local isUpright = metrics.compact and metrics.room.X < metrics.room.Y
	local share = if isUpright then STAMP_END_UPRIGHT else STAMP_END
	return left, math.max(metrics.room.X * share, left + TopStrip.STAMP_MIN)
end

-- The most a toast in the middle of it takes: clear of Roblox's buttons, and of the dev tools' two.
function TopStrip.toastWidth(metrics: Layout.Metrics, barEnd: number): number
	local buttons = marginOf(metrics) + 2 * TopStrip.PILL + SPACE.S
	return metrics.room.X - 2 * (math.max(barEnd, buttons) + SPACE.S)
end

return TopStrip
