--!strict
--[[
	The Gothic loading curtain, as a plain ScreenGui anyone can build.

	It lives in ReplicatedFirst because it has three users and the earliest of them runs before
	anything else has replicated: `Loader` puts it up on the first frame of a join, the travel
	feature hands one to `TeleportService:SetTeleportGui` so it stays up *across* the place change,
	and `LoadingCurtain` fades it out once the room is ready. One builder, so the three are the
	same picture and the hand-over between them has no visible seam. See docs/places.md.

	No scripts inside: Roblox does not run scripts in a teleport GUI.
]]

local Players = game:GetService("Players")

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

local BACKDROP = Color3.fromRGB(10, 9, 14)
local ACCENT = Color3.fromRGB(185, 34, 46)
local TITLE_COLOR = Color3.fromRGB(244, 238, 226)
local SUBTITLE_COLOR = Color3.fromRGB(218, 174, 72)
local DISPLAY_ORDER = 950

local function label(name: string, text: string, font: Enum.Font, size: number, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Font = font
	item.Text = text
	item.TextSize = size
	item.TextColor3 = color
	return item
end

function Curtain.build(subtitleText: string): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = Curtain.NAME
	gui.DisplayOrder = DISPLAY_ORDER
	gui.IgnoreGuiInset = true
	gui.AutoLocalize = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = BACKDROP
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local accentLine = Instance.new("Frame")
	accentLine.Name = "AccentLine"
	accentLine.AnchorPoint = Vector2.new(0.5, 0.5)
	accentLine.Position = UDim2.new(0.5, 0, 0.5, 4)
	accentLine.Size = UDim2.fromOffset(220, 2)
	accentLine.BackgroundColor3 = ACCENT
	accentLine.BorderSizePixel = 0
	accentLine.Parent = backdrop

	local title = label("Title", words.title, Enum.Font.Merriweather, 32, TITLE_COLOR)
	title.AnchorPoint = Vector2.new(0.5, 1)
	title.Position = UDim2.new(0.5, 0, 0.5, -6)
	title.Size = UDim2.fromOffset(420, 42)
	title.Parent = backdrop

	local subtitle = label("Subtitle", subtitleText, Enum.Font.GothamBold, 13, SUBTITLE_COLOR)
	subtitle.AnchorPoint = Vector2.new(0.5, 0)
	subtitle.Position = UDim2.new(0.5, 0, 0.5, 14)
	subtitle.Size = UDim2.fromOffset(360, 24)
	subtitle.Parent = backdrop

	return gui
end

return Curtain
