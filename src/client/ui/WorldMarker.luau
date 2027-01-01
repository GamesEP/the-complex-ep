--!strict
--[[
	What a marker over something in the world is drawn from (docs/ui-design-system.md, "World-space
	markers"): the kit's plate, marker, emblem and bar as plain instances, from the same tokens. Not
	React, because whoever owns a marker moves it every frame, and there is one per enemy.

	A BillboardGui is outside the `UIScale`, so a unit here is a real pixel on every screen. That is why
	only the roles with one size everywhere are offered.

	Design: ui-mockups/design/world-markers.html. Each function builds once; nothing here runs per frame.
]]

local Client = script:FindFirstAncestor("Client")
local EmblemParts = require(Client.ui.kit.EmblemParts)
local Theme = require(Client.ui.theme.Palette)

local WorldMarker = {}

export type Role = "TITLE" | "BODY" | "DATA"

local CENTRE = Vector2.new(0.5, 0.5)
-- What a plate's stripe and its padding take, on the left and on both sides.
local INSET_LEFT = Theme.ACCENT_WIDTH + Theme.SPACE.S
local INSET = INSET_LEFT + Theme.SPACE.S

function WorldMarker.billboard(name: string, size: UDim2): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = size
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	-- Or Roblox may translate our own translation.
	gui.AutoLocalize = false
	-- A border is drawn outside its frame.
	gui.ClipsDescendants = false
	return gui
end

local function frame(parent: Instance, name: string, color: Color3): Frame
	local made = Instance.new("Frame")
	made.Name = name
	made.BackgroundColor3 = color
	made.BorderSizePixel = 0
	made.Parent = parent
	return made
end

function WorldMarker.edge(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
end

-- `Kit.Panel` with a tone: the plate, and the stripe that says whose or what it is.
function WorldMarker.plate(parent: Instance, name: string, size: UDim2, tone: Color3): (Frame, Frame)
	local plate = frame(parent, name, Theme.PANEL)
	plate.AnchorPoint = CENTRE
	plate.Position = UDim2.fromScale(0.5, 0.5)
	plate.Size = size
	plate.BackgroundTransparency = 1 - Theme.OPACITY.PLATE
	Theme.round(plate)
	WorldMarker.edge(plate, Theme.IRON_DARK, Theme.STROKE)
	local stripe = frame(plate, "Tone", tone)
	stripe.Position = UDim2.fromOffset(0, Theme.CORNER)
	stripe.Size = UDim2.new(0, Theme.ACCENT_WIDTH, 1, -2 * Theme.CORNER)
	return plate, stripe
end

-- `Kit.Marker`, as large as its billboard: the disc a shape stands on.
function WorldMarker.disc(parent: Instance, name: string, tone: Color3): Frame
	local disc = frame(parent, name, Theme.INK)
	disc.Size = UDim2.fromScale(1, 1)
	disc.BackgroundTransparency = 1 - Theme.OPACITY.PLATE
	Theme.round(disc, Theme.CORNER_ROUND)
	WorldMarker.edge(disc, tone, Theme.FOCUS_STROKE)
	return disc
end

-- An emblem of `EmblemParts` in the middle of a square `parent`, `share` of its size. With a rim it
-- is read with no disc under it. None of the kit's rings: no marker uses one.
function WorldMarker.emblem(parent: Instance, id: string, tone: Color3, share: number, hasRim: boolean)
	local function draw(name: string, part: EmblemParts.Part, color: Color3): Frame
		local piece = frame(parent, name, color)
		piece.AnchorPoint = CENTRE
		piece.Position = UDim2.fromScale(0.5 + (part.x - 0.5) * share, 0.5 + (part.y - 0.5) * share)
		piece.Size = UDim2.fromScale(part.w * share, part.h * share)
		piece.Rotation = part.rotation or (if part.shape == "diamond" then 45 else 0)
		if part.shape == "round" then
			Theme.round(piece, Theme.CORNER_ROUND)
		end
		return piece
	end
	-- Every outline before any fill, or the outline of one part would cut the one drawn before it.
	if hasRim then
		for index, part in EmblemParts.PARTS[id] do
			WorldMarker.edge(draw(`Rim{index}`, part, Theme.INK), Theme.INK, Theme.HAIRLINE)
		end
	end
	for index, part in EmblemParts.PARTS[id] do
		draw(`Part{index}`, part, if part.isInk then Theme.INK else tone)
	end
end

-- Where something `height` tall goes in a plate, `y` down from its top: between its paddings, or `share` of that.
local function across(item: GuiObject, y: number, height: number, share: number)
	item.Position = UDim2.fromOffset(INSET_LEFT, y)
	item.Size = UDim2.new(share, -math.round(INSET * share), 0, height)
end

-- One line of text in a plate, `WorldMarker.line` tall.
function WorldMarker.text(plate: Frame, name: string, role: Role, y: number, share: number?): TextLabel
	local entry = Theme.TYPE[role]
	local label = Instance.new("TextLabel")
	label.Name = name
	across(label, y, entry.wideLine, share or 1)
	label.BackgroundTransparency = 1
	label.Font = entry.font
	label.TextSize = entry.wide
	label.TextColor3 = Theme.TEXT
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = plate
	return label
end

function WorldMarker.line(role: Role): number
	return Theme.TYPE[role].wideLine
end

-- Makes a frame the track of a `Kit.Bar`.
function WorldMarker.dressTrack(track: Frame)
	track.BackgroundColor3 = Theme.INK
	WorldMarker.edge(track, Theme.IRON_DARK, Theme.HAIRLINE)
end

-- A meter in a plate, empty: this is its fill, whose `Size` is its owner's to set.
function WorldMarker.meter(plate: Frame, name: string, y: number, tone: Color3): Frame
	local track = frame(plate, name, Theme.INK)
	across(track, y, Theme.BAR.METER, 1)
	WorldMarker.dressTrack(track)
	local fill = frame(track, "Fill", tone)
	fill.Size = UDim2.fromScale(0, 1)
	return fill
end

return WorldMarker
