--!strict
--[[
	Where the dev tools go: the numbers of `ui-mockups/design/dev-panel.html`. Everything keeps off the
	player's own health, the thumbstick and the action arc; the launcher is in the band of Roblox's own
	buttons, where no screen of the game goes, at its right end: the build stamp has the left.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local Client = script:FindFirstAncestor("Client")
local Layout = require(Client.ui.ScreenMetrics)
local TopStrip = require(Client.ui.TopStrip)
local TouchArc = require(Client.ui.TouchArc)
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme
local SPACE = Theme.SPACE

local DevLayout = {}

local DRAWER_WIDTH = 352 -- ends before the boss's bar
-- Its longest line fits; on touch the text and the close button are larger.
local OVERLAY_WIDTH, OVERLAY_WIDTH_TOUCH = 360, 464
-- Under the style badge with its squad line, and over the readout of the action arc.
local BADGE_HEIGHT = 76
local READOUT_HEIGHT = 144
local BOSS_HEIGHT = 48 -- of its plate, over the touch arc on a phone held upright

export type Box = { position: Vector2, size: Vector2 }

local function isPortrait(metrics: Layout.Metrics): boolean
	return metrics.compact and metrics.room.X < metrics.room.Y
end
DevLayout.isPortrait = isPortrait

function DevLayout.margin(metrics: Layout.Metrics): number
	return if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
end

function DevLayout.hit(metrics: Layout.Metrics): number
	return if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer
end

-- Between two things to press.
function DevLayout.gap(metrics: Layout.Metrics): number
	return if metrics.touch then SPACE.S else SPACE.XS
end

-- The lowest a thing at the right edge may go.
function DevLayout.arcTop(metrics: Layout.Metrics): number
	if metrics.touch then
		return TouchArc.rects(metrics.room, Layout.jumpClearance()).Slot3.Min.Y - SPACE.S
	end
	return metrics.room.Y - READOUT_HEIGHT - SPACE.S
end

-- The whole of its line: the quick bar takes what its two buttons leave. `barEnd` is `TopStrip.useBarEnd`'s.
function DevLayout.launcher(metrics: Layout.Metrics, barEnd: number): Box
	local room = metrics.room
	local _, stampEnd = TopStrip.stamp(metrics, barEnd)
	local left = stampEnd + SPACE.S
	local height = DevLayout.hit(metrics) + 2 * Theme.HAIRLINE
	return {
		position = Vector2.new(left, math.max((Layout.inset() - height) / 2, 0)),
		size = Vector2.new(room.X - DevLayout.margin(metrics) - left, height),
	}
end

function DevLayout.quickWidth(metrics: Layout.Metrics, barEnd: number): number
	return DevLayout.launcher(metrics, barEnd).size.X - 2 * (TopStrip.PILL + DevLayout.gap(metrics))
end

-- The quick bar when that band has no room for it.
function DevLayout.quickAlone(metrics: Layout.Metrics): Box
	local margin = DevLayout.margin(metrics)
	local height = DevLayout.hit(metrics) + 2 * Theme.HAIRLINE
	return {
		position = Vector2.new(margin, DevLayout.arcTop(metrics) - BOSS_HEIGHT - SPACE.S - height),
		size = Vector2.new(metrics.room.X - 2 * margin, height),
	}
end

-- On a compact screen: between the HUD's column and the touch arc, as the settings window is. Upright a phone
-- has no sides to leave, so there it goes under the health plate and over the arc, which is over the thumbstick.
local function compactBox(metrics: Layout.Metrics): Box
	local margin, room = Theme.MARGIN_COMPACT, metrics.room
	local top = Layout.inset() + margin
	if isPortrait(metrics) then
		top += Theme.ASIDE_TOP
		return {
			position = Vector2.new(margin, top),
			size = Vector2.new(room.X - 2 * margin, DevLayout.arcTop(metrics) - top),
		}
	end
	local arcLeft = TouchArc.rects(room, Layout.jumpClearance()).Block.Min.X
	return {
		position = Vector2.new(Theme.ASIDE_SIDE, top),
		size = Vector2.new(math.min(Theme.ASIDE_WIDTH, arcLeft - SPACE.S - Theme.ASIDE_SIDE), room.Y - top - margin),
	}
end

-- The panel. Wide, it starts under the upgrade cards, so an offer can be read while it is open.
function DevLayout.drawer(metrics: Layout.Metrics): Box
	if metrics.compact then
		return compactBox(metrics)
	end
	local banner = Theme.upgradeBanner(false, Layout.inset(), metrics.room.X)
	local top = banner.top + banner.header + banner.gap + banner.cards + SPACE.S
	return {
		position = Vector2.new(Theme.MARGIN, top),
		size = Vector2.new(DRAWER_WIDTH, metrics.room.Y - top - Theme.MARGIN - Layout.band()),
	}
end

-- The column of metrics, recorder and log: its box ends where the last of them must.
function DevLayout.overlays(metrics: Layout.Metrics): Box
	if metrics.compact then
		return compactBox(metrics)
	end
	local width = if metrics.touch then OVERLAY_WIDTH_TOUCH else OVERLAY_WIDTH
	local top = Layout.inset() + Theme.MARGIN + BADGE_HEIGHT + SPACE.S
	return {
		position = Vector2.new(metrics.room.X - Theme.MARGIN - width, top),
		size = Vector2.new(width, DevLayout.arcTop(metrics) - top),
	}
end

-- The first part of an overlay: `count` lines beside its close button, whichever is taller.
function DevLayout.topHeight(metrics: Layout.Metrics, count: number, gap: number): number
	local line = Kit.textLine("LABEL", metrics)
	return math.max(DevLayout.hit(metrics), count * line + (count - 1) * gap)
end

function DevLayout.metricsHeight(metrics: Layout.Metrics): number
	return 2 * SPACE.S + DevLayout.topHeight(metrics, 6, SPACE.XXS)
end

function DevLayout.recorderHeight(metrics: Layout.Metrics): number
	return 2 * SPACE.S
		+ DevLayout.topHeight(metrics, 3, 0)
		+ SPACE.S
		+ Theme.ICON.CHIP
		+ SPACE.S
		+ DevLayout.hit(metrics)
end

-- How many of the newest lines of the log fit under the overlays that are open.
function DevLayout.logLines(metrics: Layout.Metrics, hasMetrics: boolean, hasRecorder: boolean): number
	local above = (if hasMetrics then DevLayout.metricsHeight(metrics) + SPACE.S else 0)
		+ (if hasRecorder then DevLayout.recorderHeight(metrics) + SPACE.S else 0)
	local free = DevLayout.overlays(metrics).size.Y - above - 3 * SPACE.S - DevLayout.hit(metrics)
	local each = Kit.textLine("LABEL", metrics) + SPACE.XXS
	return math.clamp((free + SPACE.XXS) // each, 1, Config.DEBUG_LOG_VISIBLE_ENTRIES)
end

return DevLayout
