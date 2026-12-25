--[[
	The shared Dark Fantasy Gothic ("Reliquia Gótica") UI look, as values — inspired by Diablo and
	Darkest Dungeon: obsidian stone (#0d0d0d), weathered dark slate, forged iron, antique bronze
	(#8c6239), old gold (#c5a059), blood crimson (#800c0c), incandescent ember glow, and muted
	arcane magic accents (violet, cyan, steel blue) paired with dramatic serif typography.

	Values only. Anything that *builds* something lives in `Widgets.luau` or `GothicOrnaments.luau`
	next door. Full token rationale and layout rules live in docs/ui-design-system.md.
]]

local Theme = {}

-- Dramatic medieval/serif typography for headers, cards, and parchment copy; crisp bold for
-- 60 fps numeric telemetry timers in CombatHud.
Theme.DISPLAY_FONT = Enum.Font.Antique
Theme.TITLE_FONT = Enum.Font.Merriweather
Theme.BODY_FONT = Enum.Font.Merriweather
Theme.MONO_FONT = Enum.Font.GothamBold

-- Carved obsidian, dark slate, and forged-iron surfaces
Theme.INK = Color3.fromRGB(13, 13, 15) -- #0d0d0f
Theme.OBSIDIAN = Color3.fromRGB(17, 16, 20)
Theme.PANEL = Color3.fromRGB(22, 20, 25)
Theme.STEEL = Color3.fromRGB(34, 31, 38)
Theme.STEEL_TOP = Color3.fromRGB(54, 49, 58)
Theme.PANEL_LIGHT = Theme.STEEL
Theme.IRON_DARK = Color3.fromRGB(46, 43, 47)
Theme.IRON_LIGHT = Color3.fromRGB(116, 110, 114)
Theme.STONE_SLOT = Color3.fromRGB(30, 27, 32)
Theme.STONE_SLOT_TOP = Color3.fromRGB(46, 42, 48)

-- Aged metals, blood wax, and incandescent forge embers
Theme.BRONZE = Color3.fromRGB(140, 98, 57) -- #8c6239
Theme.BRONZE_DARK = Color3.fromRGB(78, 52, 30)
Theme.GOLD_OLD = Color3.fromRGB(197, 160, 89) -- #c5a059
Theme.EMBER = Color3.fromRGB(242, 132, 38)
Theme.EMBER_CORE = Color3.fromRGB(255, 206, 94)
Theme.BLOOD = Color3.fromRGB(128, 12, 12) -- #800c0c
Theme.BLOOD_BRIGHT = Color3.fromRGB(196, 36, 38)
Theme.BORDER = Theme.BRONZE

-- Semantic Gothic & arcane accents shared across plates, upgrade cards, and circular medallions
Theme.HAZARD = Color3.fromRGB(224, 174, 76)
Theme.HIGHLIGHT = Theme.HAZARD
Theme.STRIKE = Color3.fromRGB(218, 44, 52)
Theme.KINETIC = Color3.fromRGB(116, 198, 232)
Theme.VITAL = Color3.fromRGB(82, 198, 126)

Theme.ARCANE_PURPLE = Color3.fromRGB(176, 96, 244)
Theme.ARCANE_CYAN = Color3.fromRGB(108, 204, 228)
Theme.ARCANE_BLUE = Color3.fromRGB(76, 152, 245)

Theme.ABILITY_1 = Theme.HAZARD
Theme.ABILITY_2 = Color3.fromRGB(78, 208, 162)
Theme.ABILITY_3 = Theme.ARCANE_PURPLE
Theme.GUARD = Color3.fromRGB(214, 204, 188)
Theme.HEAVY = Theme.EMBER
Theme.GRAB = Color3.fromRGB(204, 48, 104)

Theme.BUFF_DAMAGE = Color3.fromRGB(232, 82, 44)
Theme.BUFF_SPEED = Theme.KINETIC
Theme.BUFF_DEFENSE = Theme.GOLD_OLD

-- Bone ivory & weathered parchment ink
Theme.TEXT = Color3.fromRGB(238, 229, 210)
Theme.PARCHMENT = Color3.fromRGB(212, 200, 178)
Theme.MUTED = Color3.fromRGB(154, 144, 134)

-- Design units against Config.UI_REFERENCE, like every other offset under a Scaled.Frame.
Theme.BUTTON_HEIGHT = 44
Theme.MARGIN = 20
Theme.CORNER = 3
Theme.CORNER_ROUND = 999
Theme.ACCENT_WIDTH = 3
Theme.STROKE = 1.5
Theme.ACTUATOR_STROKE = 2.5

-- The smallest text a screen may draw (docs/ui-design-system.md, "Typography"). `small` is a compact
-- or a touch screen, where a unit is fewer real pixels.
function Theme.labelSize(small: boolean): number
	return if small then 14 else 12
end

-- The upgrade banner's vertical stack in design units, shared with what must keep off its cards.
-- `inset` is `Layout.inset()`.
function Theme.upgradeBanner(compact: boolean, inset: number)
	return {
		top = Theme.MARGIN + inset + (if compact then 42 else 52),
		header = 28,
		gap = 8,
		-- Taller where the cards are narrower: the text wraps to more lines.
		card = if compact then 120 else 94,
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
