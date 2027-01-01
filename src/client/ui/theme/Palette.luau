--!strict
--[[
	The shared Dark Fantasy Gothic ("Reliquia Gótica") UI look, as values — inspired by Diablo and
	Darkest Dungeon: obsidian stone (#0d0d0d), weathered dark slate, forged iron, antique bronze
	(#8c6239), old gold (#c5a059), blood crimson (#800c0c), incandescent ember glow, and muted
	arcane magic accents (violet, cyan, steel blue) paired with dramatic serif typography.

	Values only, and generated: the one source is `ui-mockups/tokens.json`. Anything that *builds*
	something lives in `GothicOrnaments.luau` or `ui/kit`. Full token rationale and layout rules live in docs/ui-design-system.md.
]]

local Theme = {}

-- Every value below comes from ui-mockups/tokens.json, which the HTML designs read too. Change it
-- there and run `make ui-tokens`.
-- <ui-tokens> Generated from ui-mockups/tokens.json by `make ui-tokens`. Do not edit between the markers.
Theme.INK = Color3.fromRGB(13, 13, 15) -- #0d0d0f
Theme.OBSIDIAN = Color3.fromRGB(17, 16, 20) -- #111014
Theme.PANEL = Color3.fromRGB(22, 20, 25) -- #161419
Theme.STONE_SLOT = Color3.fromRGB(30, 27, 32) -- #1e1b20
Theme.STONE_SLOT_TOP = Color3.fromRGB(46, 42, 48) -- #2e2a30
Theme.STEEL = Color3.fromRGB(34, 31, 38) -- #221f26
Theme.STEEL_TOP = Color3.fromRGB(54, 49, 58) -- #36313a
Theme.IRON_DARK = Color3.fromRGB(46, 43, 47) -- #2e2b2f
Theme.IRON_LIGHT = Color3.fromRGB(116, 110, 114) -- #746e72
Theme.BRONZE = Color3.fromRGB(140, 98, 57) -- #8c6239
Theme.BRONZE_DARK = Color3.fromRGB(78, 52, 30) -- #4e341e
Theme.TEXT = Color3.fromRGB(238, 229, 210) -- #eee5d2
Theme.PARCHMENT = Color3.fromRGB(212, 200, 178) -- #d4c8b2
Theme.MUTED = Color3.fromRGB(154, 144, 134) -- #9a9086
Theme.GOLD_OLD = Color3.fromRGB(197, 160, 89) -- #c5a059
Theme.FOCUS = Color3.fromRGB(224, 174, 76) -- #e0ae4c
Theme.DANGER = Color3.fromRGB(218, 44, 52) -- #da2c34
Theme.VITAL = Color3.fromRGB(82, 198, 126) -- #52c67e
Theme.KINETIC = Color3.fromRGB(116, 198, 232) -- #74c6e8
Theme.EMBER = Color3.fromRGB(242, 132, 38) -- #f28426
Theme.EMBER_CORE = Color3.fromRGB(255, 206, 94) -- #ffce5e
Theme.ALLY = Color3.fromRGB(76, 152, 245) -- #4c98f5
Theme.GUARD = Color3.fromRGB(214, 204, 188) -- #d6ccbc
Theme.GRAB = Color3.fromRGB(204, 48, 104) -- #cc3068
Theme.OVERCHARGE = Color3.fromRGB(90, 190, 255) -- #5abeff
Theme.BLOOD = Color3.fromRGB(128, 12, 12) -- #800c0c
Theme.BLOOD_BRIGHT = Color3.fromRGB(196, 36, 38) -- #c42426
Theme.BLOOD_STEEL = Color3.fromRGB(67, 24, 29) -- #43181d
Theme.ARCANE_PURPLE = Color3.fromRGB(176, 96, 244) -- #b060f4
Theme.ARCANE_CYAN = Color3.fromRGB(108, 204, 228) -- #6ccce4
Theme.DANGER_TEXT = Color3.fromRGB(244, 104, 110) -- #f4686e
Theme.GRAB_TEXT = Color3.fromRGB(236, 102, 152) -- #ec6698
Theme.ARCANE_PURPLE_TEXT = Color3.fromRGB(192, 128, 248) -- #c080f8
Theme.ABILITY_2 = Color3.fromRGB(78, 208, 162) -- #4ed0a2
Theme.BUFF_DAMAGE = Color3.fromRGB(232, 82, 44) -- #e8522c
Theme.SMOKE = Color3.fromRGB(28, 12, 42) -- #1c0c2a
Theme.DEV_PANEL = Color3.fromRGB(12, 20, 29) -- #0c141d
Theme.DEV_CHIP = Color3.fromRGB(28, 42, 58) -- #1c2a3a
Theme.DEV_LINE = Color3.fromRGB(66, 88, 111) -- #42586f
Theme.DEV_TEXT = Color3.fromRGB(221, 231, 240) -- #dde7f0
Theme.DEV_MUTED = Color3.fromRGB(147, 166, 186) -- #93a6ba
Theme.DEV_ACCENT = Color3.fromRGB(185, 242, 39) -- #b9f227

Theme.FOCUS_RING = Theme.TEXT
Theme.HAZARD = Theme.FOCUS
Theme.BORDER = Theme.BRONZE
Theme.ABILITY_1 = Theme.FOCUS
Theme.ABILITY_3 = Theme.ARCANE_PURPLE
Theme.HEAVY = Theme.EMBER
Theme.BUFF_SPEED = Theme.KINETIC
Theme.BUFF_DEFENSE = Theme.GOLD_OLD

Theme.DISPLAY_FONT = Enum.Font.Antique
Theme.TITLE_FONT = Enum.Font.Merriweather
Theme.BODY_FONT = Enum.Font.Merriweather
Theme.DATA_FONT = Enum.Font.GothamBold
Theme.MONO_FONT = Theme.DATA_FONT

-- Design units against Config.UI_REFERENCE, like every other offset under a Scaled.Frame.
Theme.BUTTON_HEIGHT = 44
Theme.MARGIN = 20
Theme.MARGIN_COMPACT = 12
Theme.CORNER = 3
Theme.CORNER_TIGHT = 1
Theme.CORNER_ROUND = 999
Theme.ACCENT_WIDTH = 3
Theme.STROKE = 1.5
Theme.ACTUATOR_STROKE = 2.5
Theme.FOCUS_STROKE = 2
Theme.FOCUS_GAP = 1.5
Theme.HAIRLINE = 1
Theme.COIN = 10
Theme.TAG = 20
Theme.CHECK = 14
Theme.SWITCH_WIDTH = 40
Theme.SWITCH_HEIGHT = 20
Theme.KNOB = 18
Theme.RAIL = 6
Theme.PIP = 6
Theme.BADGE = 20
Theme.CHIP = 36
Theme.MARKER = 28
Theme.MARKER_ALERT = 48
Theme.PILL = 32
Theme.PILL_COMPACT = 28
Theme.CARD_WIDTH = 208
Theme.CARD_HEIGHT = 88
Theme.CARD_HEIGHT_COMPACT = 72
Theme.ICON_FACE = 36
Theme.ROW_READ = 32
Theme.WINDOW_WIDTH = 1040
Theme.WINDOW_HEIGHT = 600
Theme.ASIDE_WIDTH = 520
Theme.ASIDE_SIDE = 208
Theme.ASIDE_TOP = 64
Theme.FOOTER_PRIMARY = 240
Theme.FOOTER_SECONDARY = 160
Theme.EMPTY_WIDTH = 320
Theme.MODAL_WIDTH = 480
Theme.MODAL_MAX = 560
Theme.MOMENT_WIDTH = 640
Theme.TOAST_WIDTH = 560
Theme.HURT_ARC = 250
Theme.HURT_STROKE = 13
Theme.HURT_CORE = 4

Theme.SPACE = {
	XXS = 2,
	XS = 4,
	S = 8,
	M = 12,
	L = 16,
	XL = 24,
	XXL = 32,
}

-- A text role: its font, its size on a wide screen and on a compact or touch one, and how tall a line of each is.
Theme.TYPE = {
	HERO = {
		font = Theme.DISPLAY_FONT,
		wide = 44,
		compact = 36,
		wideLine = 51,
		compactLine = 42,
	},
	SCREEN_TITLE = {
		font = Theme.DISPLAY_FONT,
		wide = 28,
		compact = 24,
		wideLine = 33,
		compactLine = 28,
	},
	PANEL_TITLE = {
		font = Theme.DISPLAY_FONT,
		wide = 20,
		compact = 20,
		wideLine = 23,
		compactLine = 23,
	},
	TITLE = {
		font = Theme.TITLE_FONT,
		wide = 16,
		compact = 16,
		wideLine = 19,
		compactLine = 19,
	},
	BODY = {
		font = Theme.BODY_FONT,
		wide = 14,
		compact = 14,
		wideLine = 17,
		compactLine = 17,
	},
	LABEL = {
		font = Theme.DATA_FONT,
		wide = 12,
		compact = 14,
		wideLine = 14,
		compactLine = 17,
	},
	DATA_L = {
		font = Theme.DATA_FONT,
		wide = 22,
		compact = 22,
		wideLine = 26,
		compactLine = 26,
	},
	DATA = {
		font = Theme.DATA_FONT,
		wide = 14,
		compact = 14,
		wideLine = 17,
		compactLine = 17,
	},
	KEY = {
		font = Theme.DATA_FONT,
		wide = 12,
		compact = 14,
		wideLine = 14,
		compactLine = 17,
	},
	CURTAIN = {
		font = Theme.DISPLAY_FONT,
		wide = 36,
		compact = 36,
		wideLine = 42,
		compactLine = 42,
	},
}

-- Heights and hit areas: with a pointer, and on touch.
Theme.CONTROL = {
	BUTTON = { pointer = 40, touch = 60 },
	ROW = { pointer = 44, touch = 60 },
	HIT = { pointer = 36, touch = 60 },
	WINDOW_HEADER = { pointer = 56, touch = 56 },
	SHEET_HEADER = { pointer = 48, touch = 48 },
	ACTUATOR_MAIN = { pointer = 64, touch = 80 },
	ACTUATOR = { pointer = 48, touch = 64 },
}

Theme.ICON = {
	GLYPH_S = 16,
	GLYPH = 20,
	CHIP = 24,
	BUTTON = 32,
	ACTUATOR = 48,
	CARD = 56,
}

Theme.BAR = {
	OWN = 14,
	ALLY = 6,
	BOSS = 16,
	METER = 8,
}

Theme.OPACITY = {
	SCRIM = 0.45,
	SCRIM_MODAL = 0.6,
	PLATE = 0.8,
	HOVER = 0.08,
	PRESSED = 0.12,
	COOLING = 0.55,
	CHARGE = 0.28,
	RIM = 0.6,
	LOST = 0.6,
	HURT = 0.8,
	SMOKE = 0.62,
}

Theme.MOTION = {
	PRESS = 0.06,
	FAST = 0.12,
	BASE = 0.2,
	SLOW = 0.35,
	DRAIN = 0.4,
	PULSE = 1.6,
}

Theme.LAYER = {
	HURT = -1,
	HUD = 10,
	BANNER = 20,
	STATION = 40,
	NEWS = 45,
	MOMENT = 50,
	MODAL = 60,
	NOTICE = 65,
	SETTINGS = 70,
	DEV = 90,
	CURSOR = 250,
	CURTAIN = 950,
}
-- </ui-tokens>

-- The smallest text a screen may draw (docs/ui-design-system.md, "Typography"). `small` is a compact
-- or a touch screen, where a unit is fewer real pixels.
function Theme.labelSize(small: boolean): number
	return if small then 14 else 12
end

-- As far as `Config`'s own colours are from the token they stand for: Épica's violet is not quite ARCANE_PURPLE.
local SAME_TONE = 12 / 255

-- What a tone is in text under DATA_L's size: three of them are too dark on stone to be read that small
-- (docs/ui-design-system.md, "Colour"). Takes a binding too.
function Theme.textTone(tone: any): any
	if type(tone) == "table" and tone.map then
		return tone:map(Theme.textTone)
	elseif typeof(tone) ~= "Color3" then
		return tone
	end
	local function is(base: Color3): boolean
		return math.max(math.abs(tone.R - base.R), math.abs(tone.G - base.G), math.abs(tone.B - base.B)) <= SAME_TONE
	end
	if is(Theme.DANGER) then
		return Theme.DANGER_TEXT
	elseif is(Theme.GRAB) then
		return Theme.GRAB_TEXT
	elseif is(Theme.ARCANE_PURPLE) then
		return Theme.ARCANE_PURPLE_TEXT
	end
	return tone
end

-- Where the lines of the upgrade banner go, for it and for the toasts that take its place or go under it.
function Theme.upgradeBanner(compact: boolean, inset: number, roomWidth: number)
	-- Too narrow for a row beside the vitals: a phone held upright.
	local isColumn = compact and roomWidth < 800
	local hit, space = Theme.CONTROL.HIT.touch, Theme.SPACE
	return {
		-- Upright it starts under the settings button; otherwise 8 under the sector's plate with its second line,
		-- and on a wide screen also clear of a finger's button, which is taller than the line.
		top = inset
			+ (if isColumn then Theme.MARGIN_COMPACT + hit + space.S else Theme.MARGIN + (if compact then 42 else 62)),
		-- Sideways a phone has no button in this line: it is beside the sector's plate.
		header = if isColumn then hit elseif compact then Theme.PILL_COMPACT else Theme.ICON_FACE,
		gap = if compact and not isColumn then space.XS else space.S,
		-- How much lower the cards go on a wide touch screen: a finger's button hangs that far under the line.
		hang = if compact then 0 else space.M,
		isColumn = isColumn,
		-- The most the cards ever take (`UpgradeLayout`), `hang` included: a column of three, a row, a taller row.
		cards = if isColumn then 237 elseif compact then 88 else 105 + space.M,
	}
end

-- Width of the top-left vitals column, which the upgrade cards keep clear of.
function Theme.vitalsWidth(compact: boolean, roomWidth: number): number
	return math.min(if compact then 176 else 214, math.floor(roomWidth * 0.34))
end

function Theme.outline(instance: GuiObject, thickness: number?, color: Color3?): UIStroke
	local edge = Instance.new("UIStroke")
	edge.Color = color or Theme.BORDER
	edge.Thickness = thickness or Theme.STROKE
	edge.Transparency = 0.12
	edge.Parent = instance
	return edge
end

function Theme.round(instance: GuiObject, radius: number?): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or Theme.CORNER)
	corner.Parent = instance
	return corner
end

return Theme
