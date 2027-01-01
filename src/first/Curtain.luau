--!strict
--[[
	The Gothic loading curtain, as a plain ScreenGui anyone can build.

	It lives in ReplicatedFirst because it has three users and the earliest of them runs before
	anything else has replicated: `Loader` puts it up on the first frame of a join, the travel
	feature hands one to `TeleportService:SetTeleportGui` so it stays up *across* the place change,
	and `LoadingCurtain` fades it out once the room is ready. One builder, so the three are the
	same picture and the hand-over between them has no visible seam. See docs/places.md, and
	ui-mockups/design/curtains.html for the picture.

	Real pixels, with no UIScale: the screen's size is not known yet on the first frame, and a curtain
	that arrives with a teleport was built by the other place. So everything in it fits the narrowest phone.

	No scripts inside: Roblox does not run scripts in a teleport GUI.
]]

local Players = game:GetService("Players")

-- Waited for: nothing promises that what is beside a script in ReplicatedFirst arrived with it.
local Tokens = require(script.Parent:WaitForChild("Tokens"))

local Curtain = {}

-- Its own words, not `shared/core/Text`: this runs before ReplicatedStorage has arrived, and
-- waiting for the string tables is exactly the blank screen it exists to cover. Same rule as
-- `Text.languageOf`: Spanish for an `es` locale, English for any other. See docs/localization.md.
local WORDS = {
	es = {
		title = "EL COMPLEJO",
		joining = "DESPERTANDO EL SANTUARIO...",
		toRun = "DESCENDIENDO AL COMPLEJO...",
		toLobby = "VOLVIENDO AL SANTUARIO...",
	},
	en = {
		title = "THE COMPLEX",
		joining = "WAKING THE SANCTUARY...",
		toRun = "DESCENDING INTO THE COMPLEX...",
		toLobby = "RETURNING TO THE SANCTUARY...",
	},
}
local words = if string.match(string.lower(Players.LocalPlayer.LocaleId), "^es") then WORDS.es else WORDS.en

-- Found by this name in PlayerGui by whoever takes the curtain over.
Curtain.NAME = "ComplexLoadingCurtain"

-- What each trip says under the title.
Curtain.JOINING = words.joining
Curtain.TO_RUN = words.toRun
Curtain.TO_LOBBY = words.toLobby

local LINE_WIDTH = 220

-- One line across the screen, `y` from its middle.
local function label(
	name: string,
	text: string,
	role: typeof(Tokens.CURTAIN),
	color: Color3,
	anchorY: number,
	y: number
): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.AnchorPoint = Vector2.new(0, anchorY)
	item.Position = UDim2.new(0, 0, 0.5, y)
	item.Size = UDim2.new(1, 0, 0, role.line)
	item.BackgroundTransparency = 1
	item.Font = role.font
	item.Text = text
	item.TextSize = role.size
	item.TextColor3 = color
	return item
end

function Curtain.build(subtitleText: string): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = Curtain.NAME
	gui.DisplayOrder = Tokens.LAYER.CURTAIN
	gui.IgnoreGuiInset = true
	gui.AutoLocalize = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- `LoadingCurtain` finds the four by their names and fades them.
	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Tokens.INK
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local accentLine = Instance.new("Frame")
	accentLine.Name = "AccentLine"
	accentLine.AnchorPoint = Vector2.new(0.5, 0.5)
	accentLine.Position = UDim2.fromScale(0.5, 0.5)
	accentLine.Size = UDim2.fromOffset(LINE_WIDTH, Tokens.SPACE.XXS)
	accentLine.BackgroundColor3 = Tokens.BLOOD_BRIGHT
	accentLine.BorderSizePixel = 0
	accentLine.Parent = backdrop

	label("Title", words.title, Tokens.CURTAIN, Tokens.GOLD_OLD, 1, -Tokens.SPACE.S).Parent = backdrop
	label("Subtitle", subtitleText, Tokens.DATA, Tokens.PARCHMENT, 0, Tokens.SPACE.M).Parent = backdrop

	return gui
end

return Curtain
