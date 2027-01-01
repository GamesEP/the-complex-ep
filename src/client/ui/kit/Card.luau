--!strict
--[[
	The card (docs/ui-design-system.md, "Card"): `.k-card` in ui-mockups/shared/kit.css. Anything
	chosen or bought: its emblem, what kind it is, its name and one line of what it does. Its frame is
	its rarity's; the words say the rarity too.

	Instances: 7, its medallion's, +1 per line, glyph or price.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Prompts = require(Shared.features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Gothic = require(script.Parent.Parent.theme.GothicOrnaments)
local InputGlyph = require(script.Parent.Parent.theme.InputGlyph)
local Theme = require(script.Parent.Parent.theme.Palette)
local Emblem = require(script.Parent.Emblem)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Card = {}

-- Both sides of it together: less than the gap between two cards, so their glows never meet.
local GLOW_SPREAD = 2 * Theme.SPACE.XS

export type Props = Interact.Common & {
	icon: string?,
	parts: { Emblem.Part }?,
	-- Its kind, over the name: `Épica · Habilidad`. In capitals.
	eyebrow: string?,
	title: string,
	-- One line, the number first.
	body: string?,
	-- Of its frame, its eyebrow and its emblem: a rarity's, an ability's.
	tone: Color3?,
	isSelected: boolean?,
	-- At the upper right: the input that takes it, or what it costs (a `Kit.Currency`, a `Kit.Tag`).
	action: Prompts.Action?,
	corner: any?,
	-- How much the first line leaves it: a glyph's width unless it says so.
	cornerWidth: number?,
	-- Along the bottom, as wide as the words, which stop over it: a `Kit.Bar`, a `Kit.Pips`, a `Kit.Tag`.
	footer: any?,
	-- Its own, when it says one; otherwise a meter's.
	footerHeight: number?,
	-- Epic and legendary only.
	isGlowing: boolean?,
	-- What its press plays instead of `uiClick`; false for nothing, when `onActivated` plays its own.
	sound: Interact.Sound?,
}

function Card.height(isCompact: boolean): number
	return if isCompact then Theme.CARD_HEIGHT_COMPACT else Theme.CARD_HEIGHT
end

local function heightOfFooter(props: Props): number
	local footer = props.footer
	if not footer then
		return 0
	end
	local size = footer.props.size
	return props.footerHeight or (if size then size.Y.Offset else Theme.BAR.METER)
end

-- Bronze is the edge of something common, and too dark for words or for an emblem.
local function toneOf(props: Props): Color3?
	return if props.tone == Theme.BRONZE then nil else props.tone
end

local function words(props: Props, metrics: any, left: number, isOff: boolean): { [string]: any }
	local eyebrowLine = Type.line("LABEL", metrics)
	local nameLine = Type.line("TITLE", metrics)
	local top = Theme.SPACE.S
	local hasCorner = props.corner ~= nil or (props.action ~= nil and not isOff)
	local corner = if hasCorner then (props.cornerWidth or Theme.ICON.GLYPH) + Theme.SPACE.S else 0
	local under = if props.footer then Theme.SPACE.S + heightOfFooter(props) else 0
	local y = top
	local lines: { [string]: any } = {}
	if props.eyebrow then
		lines.Eyebrow = create(Type.Label, {
			role = "LABEL",
			text = props.eyebrow,
			color = if isOff then Theme.MUTED else Theme.textTone(toneOf(props) or Theme.MUTED),
			isUpper = true,
			isTruncated = true,
			position = UDim2.fromOffset(left, y),
			size = UDim2.new(1, -(left + Theme.SPACE.S + corner), 0, eyebrowLine),
		})
		y += eyebrowLine + Theme.SPACE.XXS
	end
	lines.Title = create(Type.Label, {
		name = "Title",
		role = "TITLE",
		text = props.title,
		color = if isOff then Theme.MUTED else Theme.TEXT,
		isTruncated = true,
		position = UDim2.fromOffset(left, y),
		size = UDim2.new(1, -(left + Theme.SPACE.S + if props.eyebrow then 0 else corner), 0, nameLine),
	})
	y += nameLine + Theme.SPACE.XXS
	if props.body then
		lines.Body = create(Type.Label, {
			role = "BODY",
			text = props.body,
			color = if isOff then Theme.MUTED else Theme.PARCHMENT,
			verticalAlignment = Enum.TextYAlignment.Top,
			position = UDim2.fromOffset(left, y),
			size = UDim2.new(1, -(left + Theme.SPACE.S), 1, -(y + under + Theme.SPACE.XS)),
			isClipped = true,
		})
	end
	return lines
end

local function CardView(props: Props)
	local metrics = Scaled.useLayout()
	local isOff = props.isDisabled == true
	local isStatic = props.onActivated == nil
	local press = Interact.use(not isOff and not isStatic, props.onActivated, props.id, isStatic, props.sound)
	local zIndex = Layer.use(props.zIndex)
	local hasIcon = props.icon ~= nil or props.parts ~= nil
	-- Its emblem gives way on a compact screen, where three of them share the width.
	local icon = if metrics.compact then Theme.ICON.BUTTON else Theme.ICON.CARD
	local left = if hasIcon then Theme.SPACE.S + icon + Theme.SPACE.M else Theme.SPACE.M
	local children = words(props, metrics, left, isOff)

	if hasIcon then
		children.Medallion = create(Emblem.Medallion, {
			id = props.icon,
			parts = props.parts,
			size = icon,
			tone = toneOf(props) or Theme.GOLD_OLD,
			isOff = isOff,
			anchorPoint = Vector2.new(0, 0.5),
			position = UDim2.new(0, Theme.SPACE.S, 0.5, 0),
		})
	end
	if props.corner then
		children.Corner = React.cloneElement(props.corner, {
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.new(1, -Theme.SPACE.S, 0, Theme.SPACE.XS),
		})
	elseif props.action and not isOff then
		children.Glyph = create(InputGlyph, {
			action = props.action,
			size = Theme.ICON.GLYPH,
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.new(1, -Theme.SPACE.XS, 0, Theme.SPACE.XS),
			zIndex = zIndex + 2,
		})
	end
	if props.footer then
		local given: UDim2? = props.footer.props.size
		children.Footer = create("Frame", {
			AnchorPoint = Vector2.yAxis,
			Position = UDim2.new(0, left, 1, -Theme.SPACE.S),
			Size = UDim2.new(1, -(left + Theme.SPACE.S), 0, heightOfFooter(props)),
			BackgroundTransparency = 1,
			ZIndex = zIndex + 1,
		}, {
			Inside = React.cloneElement(props.footer, {
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.fromScale(0, 0.5),
				-- The slot already stops where the words do, for one that was written to do it itself.
				size = if given and given.X.Scale == 1 then UDim2.new(1, 0, given.Y.Scale, given.Y.Offset) else given,
			}),
		})
	end
	if props.isGlowing and props.tone and not isOff then
		children.Glow = create(Gothic.GlowAura, {
			color = props.tone,
			spreadX = GLOW_SPREAD,
			spreadY = GLOW_SPREAD,
			zIndex = zIndex - 1,
		})
	end

	return Interact.surface(props, press, zIndex, {
		size = props.size or UDim2.fromOffset(Theme.CARD_WIDTH, Card.height(metrics.compact and not props.footer)),
		fill = if isOff then "slotOff" else "slot",
		edge = if isOff then Theme.IRON_DARK else props.tone or Theme.BRONZE,
		hoverEdge = Theme.GOLD_OLD,
		isSelected = props.isSelected and not isOff,
		marker = "left",
		isStatic = isStatic,
	}, children)
end
Card.Card = memo(CardView)

return Card
