--!strict
--[[
	The button (docs/ui-design-system.md, "Button"): `.k-btn` in ui-mockups/shared/kit.css. Primary is
	the one thing a screen is for, danger is what cannot be undone, and the icon button is a 36 square
	inside a hit area that is the floor for the device.

	As wide as its words with their padding, or what `size` says. Instances: 6, +1 per glyph or icon
	and what that one draws.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Prompts = require(Shared.features.controls.Prompts)
local Text = require(Shared.core.Text)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local InputGlyph = require(script.Parent.Parent.theme.InputGlyph)
local Theme = require(script.Parent.Parent.theme.Palette)
local Emblem = require(script.Parent.Emblem)
local Fill = require(script.Parent.Fill)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Motion = require(script.Parent.Motion)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local Button = {}

-- More than a surface's press: on words alone that much is not seen.
local QUIET_PRESS = 3 * Theme.OPACITY.PRESSED

export type Variant = "primary" | "secondary" | "danger" | "quiet"

export type Props = Interact.Common & {
	-- In its natural case: the button puts it in capitals.
	text: string,
	variant: Variant?,
	-- Waiting on the server: `text` is then the verb with its ellipsis.
	isBusy: boolean?,
	isSelected: boolean?,
	-- The full width of what holds it.
	isBlock: boolean?,
	-- As low as a hit area may be, for one inside a row or a pane.
	isInline: boolean?,
	-- An emblem's id, drawn at its left edge.
	icon: string?,
	-- The input that presses it, drawn at its right edge.
	glyph: Prompts.Action?,
	-- Of the primary of a window, a modal or a moment: false when Enter must not press it, and it then has
	-- no prompt for Enter. Another key's `glyph` stays.
	isEnterBound: boolean?,
}

local PRESSED_QUIET = Theme.MUTED:Lerp(Theme.INK, QUIET_PRESS)

type Look = { fill: Fill.Kind?, edge: Color3?, ink: Color3 }

local function lookOf(variant: Variant, isSelected: boolean, isOff: boolean): Look
	if variant == "quiet" then
		return { ink = Theme.MUTED }
	elseif isOff then
		-- Flat and grey, but as readable as any other label: it says what cannot be done yet.
		return { fill = "steelOff", edge = Theme.IRON_DARK, ink = Theme.MUTED }
	elseif variant == "primary" then
		return { fill = "focus", edge = Theme.FOCUS, ink = Theme.INK }
	elseif variant == "danger" then
		return { fill = "blood", edge = Theme.DANGER, ink = Theme.TEXT }
	end
	return { fill = "steel", edge = Theme.BRONZE, ink = if isSelected then Theme.FOCUS else Theme.TEXT }
end

-- What the input at the right edge leaves the words: more for a key with a name, such as ENTER.
local function glyphRoom(action: Prompts.Action, input: any): number
	local key = Prompts.prompt(action, input.mode, input.scheme).text
	local isNamed = key ~= nil and key ~= Prompts.LEFT_MOUSE and key ~= Prompts.RIGHT_MOUSE and (utf8.len(key) or 1) > 1
	return if isNamed then Theme.ICON.CARD + 2 * Theme.SPACE.S else Theme.SPACE.L + Theme.ICON.GLYPH + Theme.SPACE.S
end

function Button.height(isTouch: boolean): number
	return if isTouch then Theme.CONTROL.BUTTON.touch else Theme.CONTROL.BUTTON.pointer
end

local function underlined(text: string): string
	local escaped = text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	return `<u>{escaped}</u>`
end

local function ButtonView(props: Props)
	local metrics = Scaled.useLayout()
	local isOff = props.isDisabled == true or props.isBusy == true
	local press = Interact.use(not isOff, props.onActivated, props.id)
	local zIndex = Layer.use(props.zIndex)
	local variant: Variant = props.variant or "secondary"
	local look = lookOf(variant, props.isSelected == true, isOff)
	local height = if props.isInline
		then (if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer)
		else Button.height(metrics.touch)
	local size = props.size or (if props.isBlock then UDim2.new(1, 0, 0, height) else nil)
	-- The label goes down with the press.
	local down =
		Motion.use(if press.state.isPressed then Theme.HAIRLINE else 0, Theme.MOTION.PRESS, { isMovement = true })
	local input = Scaled.useInput()
	local hasGlyph = props.glyph ~= nil and input.mode ~= "touch"
	-- It has no surface to light or to darken, so its words answer: a line under them, and INK over them.
	local isQuiet = variant == "quiet"
	local isUnderlined = isQuiet and (press.state.isHovered or press.state.isPressed)
	local ink = if isQuiet and press.state.isPressed then PRESSED_QUIET else look.ink
	local text = Text.upper(props.text)

	return Interact.surface(props, press, zIndex, {
		size = size or UDim2.fromOffset(0, height),
		automaticSize = if size then nil else Enum.AutomaticSize.X,
		fill = look.fill,
		edge = look.edge,
		hoverEdge = if variant == "primary"
			then Theme.EMBER_CORE
			elseif variant == "danger" then Theme.DANGER
			else Theme.GOLD_OLD,
		isSelected = props.isSelected and not isOff,
		marker = "bottom",
	}, {
		Label = create("TextLabel", {
			Position = Shapes.map(down, function(offset: number)
				return UDim2.fromOffset(0, offset)
			end),
			Size = if size then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 1),
			AutomaticSize = if size then nil else Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = Type.font("TITLE"),
			TextSize = Type.size("TITLE", metrics),
			TextColor3 = ink,
			TextTruncate = if size then Enum.TextTruncate.AtEnd else Enum.TextTruncate.None,
			RichText = isUnderlined,
			Text = if isUnderlined then underlined(text) else text,
			ZIndex = zIndex + 1,
		}, {
			-- On the label and not on the button, whose ring, glyph and icon hang from its real edges.
			Pad = create("UIPadding", {
				PaddingLeft = UDim.new(0, Theme.SPACE.L + if props.icon then Theme.ICON.CHIP + Theme.SPACE.S else 0),
				PaddingRight = UDim.new(
					0,
					if hasGlyph and props.glyph then glyphRoom(props.glyph, input) else Theme.SPACE.L
				),
			}),
		}),
		Icon = if props.icon
			then create(Emblem.Emblem, {
				id = props.icon,
				size = Theme.ICON.CHIP,
				tone = look.ink,
				anchorPoint = Vector2.new(0, 0.5),
				position = UDim2.new(0, Theme.SPACE.M, 0.5, 0),
			})
			else nil,
		Glyph = if hasGlyph and not isOff
			then create(InputGlyph, {
				action = props.glyph,
				size = Theme.ICON.GLYPH,
				isPlain = variant == "primary",
				color = if variant == "primary" then Theme.INK else nil,
				anchorPoint = Vector2.new(1, 0.5),
				position = UDim2.new(1, -Theme.SPACE.S, 0.5, 0),
				zIndex = zIndex + 2,
			})
			else nil,
	})
end
Button.Button = memo(ButtonView)

export type IconProps = Interact.Common & {
	-- One of `EmblemParts`: `close`, `back`, `menu`, `plus`, `reroll`…
	icon: string,
	-- The input that presses it, hanging from its lower corner.
	glyph: Prompts.Action?,
	-- What it opens is open.
	isSelected: boolean?,
}

-- Close, back and the like. The button is its hit area; the square drawn inside it is what the player sees.
local function IconView(props: IconProps)
	local metrics = Scaled.useLayout()
	local isOff = props.isDisabled == true
	local press = Interact.use(not isOff, props.onActivated, props.id)
	local zIndex = Layer.use(props.zIndex)
	local state = press.state
	local hit = if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer
	local isSelected = props.isSelected == true and not isOff
	local edge = if isOff
		then Theme.IRON_DARK
		elseif isSelected then Theme.FOCUS
		elseif state.isHovered then Theme.GOLD_OLD
		else Theme.BRONZE

	return Interact.surface(props, press, zIndex, { size = UDim2.fromOffset(hit, hit), hasOwnFocus = true }, {
		Face = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(Theme.ICON_FACE, Theme.ICON_FACE),
			BorderSizePixel = 0,
			ZIndex = zIndex + 1,
		}, {
			Corner = Shapes.corner(),
			Fill = Fill(if isOff then "steelOff" else "steel", state.isHovered, state.isPressed),
			Edge = create(Interact.Edge, { color = edge }),
			Marker = if isSelected then Interact.marker("bottom", zIndex + 2) else nil,
			Sign = create(Emblem.Emblem, {
				id = props.icon,
				size = Theme.ICON.GLYPH_S,
				tone = if isOff then Theme.MUTED else Theme.TEXT,
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
				zIndex = 1,
			}),
			Glyph = if props.glyph and not isOff
				then create(InputGlyph, {
					action = props.glyph,
					size = Theme.ICON.GLYPH_S,
					-- Grows inwards: this button sits at the edge of the screen, and a key can have a long name.
					anchorPoint = Vector2.new(1, 0.5),
					position = UDim2.fromScale(1, 1),
					zIndex = zIndex + 4,
				})
				else nil,
			Focus = if state.isFocused then create(Interact.FocusRing, { zIndex = 2 }) else nil,
		}),
	})
end
Button.Icon = memo(IconView)

return Button
