--!strict
--[[
	The one way an emblem is drawn (docs/ui-design-system.md, "Icons"): `.k-emblem` and `.k-medallion`
	in ui-mockups/shared/kit.css. By id, from the kit's own set (`EmblemParts`) or the sculpted ones
	(`theme/CardEmblems`), or from a feature's parts. One thing has one emblem, at any size.

	Instances, flat: 1, +1 per part and +1 per round one; over `ICON.CHIP`, +1 per part for its INK rim,
	which at a row's size is not seen. Sculpted: 3 and its glyph's, about 15: not for a long list.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Diagnostics = require(Client.core.Diagnostics)

local CardEmblems = require(script.Parent.Parent.theme.CardEmblems)
local Theme = require(script.Parent.Parent.theme.Palette)
local EmblemParts = require(script.Parent.EmblemParts)
local Layer = require(script.Parent.Layer)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Emblem = {}

export type Part = EmblemParts.Part

-- A ring's stroke, as a share of its emblem.
local RING_SHARE = 0.09
-- The canvas the sculpted emblems are written on, and the layers their parts take.
local CANVAS = 56
local SCULPTED_BASE = 1
-- How far over its own layer an emblem may draw: what goes over one starts here.
-- `make ui-tokens` fails when a sculpted one needs more.
Emblem.LAYERS = 8
-- The emblem inside a medallion, and how much of its tone the rim keeps.
local MEDALLION_SHARE = 0.86
local MEDALLION_RIM = 0.35

local unknown: { [string]: boolean } = {}

-- Once per id: a list of them would say it for every row, and for every render.
local function reportUnknown(id: string)
	if not unknown[id] then
		unknown[id] = true
		Diagnostics.fault("ui", "emblem-unknown", "no emblem has this id", { id = id })
	end
end

-- Nil when nothing is called `id`: a `?` is drawn instead, as the designs do.
local function glyphOf(id: string, tone: Color3, zIndex: number): { [string]: any }?
	return CardEmblems.glyph(CardEmblems.kindOf(id) or id, tone, zIndex)
end

local function question(tone: Color3): { [string]: any }
	return {
		Unknown = create(Type.Label, {
			role = "DATA",
			text = "?",
			color = tone,
			alignment = Enum.TextXAlignment.Center,
			size = UDim2.fromScale(1, 1),
		}),
	}
end

local function flat(parts: { Part }, size: number, tone: Color3, zIndex: number): { [string]: any }
	local children: { [string]: any } = {}
	local hasRim = size > Theme.ICON.CHIP
	for index, part in parts do
		local isRing = part.shape == "ring"
		local isRound = isRing or part.shape == "round"
		local fill = if part.isInk then Theme.INK else tone
		children[`Part{index}`] = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(part.x, part.y),
			Size = UDim2.fromScale(part.w, part.h),
			Rotation = part.rotation or (if part.shape == "diamond" then 45 else 0),
			BackgroundColor3 = fill,
			BackgroundTransparency = if isRing then 1 else 0,
			BorderSizePixel = 0,
			-- One layer: a tie falls back to tree order, which is the order they were written in.
			ZIndex = zIndex,
		}, {
			Corner = if isRound then Shapes.corner(Theme.CORNER_ROUND) else nil,
			Edge = if isRing or hasRim
				then create("UIStroke", {
					Color = if isRing then fill else Theme.INK,
					Thickness = if isRing then size * RING_SHARE else Theme.HAIRLINE,
				})
				else nil,
		})
	end
	return children
end

export type Props = {
	-- An ability or card id (`spin`, `stat_dmg`), a sculpted kind (`runicBlade`), or one of `EmblemParts`.
	id: string?,
	-- Or the boxes of a feature's own.
	parts: { Part }?,
	size: number,
	tone: Color3?,
	-- Cannot be had or pressed: grey, whatever its tone.
	isOff: boolean?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
	name: string?,
}

local function EmblemView(props: Props)
	local zIndex = Layer.use(props.zIndex)
	local tone = if props.isOff then Theme.MUTED else props.tone or Theme.TEXT
	local id = props.id or ""
	local parts = props.parts or EmblemParts.PARTS[id]
	local children: { [string]: any }
	if parts then
		children = flat(parts, props.size, tone, zIndex)
	else
		local glyph = glyphOf(id, tone, zIndex + SCULPTED_BASE)
		if not glyph then
			reportUnknown(id)
		end
		children = if not glyph
			then question(tone)
			else {
				Canvas = create("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(CANVAS, CANVAS),
					BackgroundTransparency = 1,
					ZIndex = zIndex,
				}, {
					Scale = create("UIScale", { Scale = props.size / CANVAS }),
					Glyph = create(React.Fragment, nil, glyph),
				}),
			}
	end
	return create("Frame", {
		Name = props.name or "Emblem",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, children)
end
Emblem.Emblem = memo(EmblemView)

-- The emblem in a recessed disc with a rim of its own colour: a card, a list of abilities, a detail pane.
local function MedallionView(props: Props)
	local zIndex = Layer.use(props.zIndex)
	local tone = if props.isOff then Theme.MUTED else props.tone or Theme.TEXT
	return create("Frame", {
		Name = props.name or "Medallion",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundColor3 = Theme.OBSIDIAN,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(Theme.CORNER_ROUND),
		Rim = Shapes.edge(tone, nil, MEDALLION_RIM),
		Content = Layer.at(
			zIndex + 1,
			create(Emblem.Emblem, {
				id = props.id,
				parts = props.parts,
				size = props.size * MEDALLION_SHARE,
				tone = tone,
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
			})
		),
	})
end
Emblem.Medallion = memo(MedallionView)

return Emblem
