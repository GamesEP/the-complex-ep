--[[
	The shared Gothic Reliquary ("Reliquia Gótica") UI look, as values. Colours, fonts and the
	handful of sizes every screen is built from, so every screen shares one cohesive dark-fantasy
	medieval aesthetic: carved obsidian slate plates, antique brass hairline borders, burnished
	gold highlights, blood crimson combat cues, and warm parchment ivory typography.

	Values only. Anything that *builds* something is a component in `Widgets.luau` next door;
	the two helpers at the bottom survive here for per-frame draw loops that build instances by
	hand. Full token rationale and layout rules live in docs/ui-design-system.md.
]]

local Theme = {}

Theme.DISPLAY_FONT = Enum.Font.Merriweather
Theme.TITLE_FONT = Enum.Font.Merriweather
Theme.BODY_FONT = Enum.Font.Gotham
Theme.MONO_FONT = Enum.Font.GothamBold

-- Carved obsidian & forged-iron plate surfaces
Theme.INK = Color3.fromRGB(14, 12, 18)
Theme.PANEL = Color3.fromRGB(22, 19, 28)
Theme.STEEL = Color3.fromRGB(34, 29, 43)
Theme.STEEL_TOP = Color3.fromRGB(54, 46, 66)
Theme.PANEL_LIGHT = Theme.STEEL
Theme.BORDER = Color3.fromRGB(122, 96, 58)

-- Semantic Gothic accents shared across plates and circular rune medallions
Theme.HAZARD = Color3.fromRGB(222, 174, 72)
Theme.HIGHLIGHT = Theme.HAZARD
Theme.STRIKE = Color3.fromRGB(224, 42, 54)
Theme.KINETIC = Color3.fromRGB(132, 198, 245)
Theme.VITAL = Color3.fromRGB(72, 206, 126)

Theme.ABILITY_1 = Theme.HAZARD
Theme.ABILITY_2 = Color3.fromRGB(78, 208, 162)
Theme.ABILITY_3 = Color3.fromRGB(178, 108, 245)
Theme.GUARD = Color3.fromRGB(218, 208, 192)
Theme.HEAVY = Color3.fromRGB(242, 134, 48)
Theme.GRAB = Color3.fromRGB(214, 52, 114)

Theme.BUFF_DAMAGE = Color3.fromRGB(232, 78, 48)
Theme.BUFF_SPEED = Theme.KINETIC
Theme.BUFF_DEFENSE = Color3.fromRGB(218, 178, 86)

Theme.TEXT = Color3.fromRGB(244, 238, 226)
Theme.MUTED = Color3.fromRGB(168, 156, 148)

-- Design units against Config.UI_REFERENCE, like every other offset under a Scaled.Frame.
Theme.BUTTON_HEIGHT = 44
Theme.MARGIN = 20
Theme.CORNER = 3
Theme.CORNER_ROUND = 999
Theme.ACCENT_WIDTH = 3
Theme.STROKE = 1.5
Theme.ACTUATOR_STROKE = 2.5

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
