--!strict
--[[
	The pieces `Window` and `Dialog` share: the stone they stand on, the scrim behind it, a window's
	header and its footer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Prompts = require(ReplicatedStorage:WaitForChild("Shared").features.controls.Prompts)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Layout = require(script.Parent.Parent.ScreenMetrics)
local Gothic = require(script.Parent.Parent.theme.GothicOrnaments)
local Theme = require(script.Parent.Parent.theme.Palette)
local Button = require(script.Parent.Button)
local Layer = require(script.Parent.Layer)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)

local create = React.createElement

local Parts = {}

-- The numbers a window is laid out with.
export type Plan = {
	size: Vector2,
	pad: number,
	header: number,
	control: number,
	isCompact: boolean,
	-- Where its centre goes: the room under Roblox's bar and, on a tablet, above the touch controls.
	middle: UDim2,
	-- A sheet on touch covers the thumbstick and the jump button. A window on a tablet stops above them.
	coversTouchControls: boolean,
}

export type Footer = {
	primary: Button.Props,
	secondary: Button.Props?,
	-- What leaves or destroys, apart from the other two: at the far left, and first in a stack.
	tertiary: Button.Props?,
	-- Why the primary is disabled, or what the last press did. A sentence, in its own case, and one line.
	reason: string?,
	reasonTone: Color3?,
}

export type Header = {
	title: string,
	subtitle: string?,
	currency: any?,
	onClose: () -> (),
	onBack: (() -> ())?,
	backRef: any?,
	closeRef: any?,
}

-- A frame and not a button: in the hub the player still walks away from a station. A modal's is
-- a button, and a press on it closes. One that must be answered, and a moment's, is a button that does
-- nothing (`isBlocking`): a frame lets a press through to the HUD and to the camera.
function Parts.scrim(opacity: number, presence: any, zIndex: number, onPress: (() -> ())?, isBlocking: boolean?): any
	local isButton = onPress ~= nil or isBlocking == true
	return create(
		if isButton then "TextButton" else "Frame",
		{
			Name = "Scrim",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.INK,
			BackgroundTransparency = Shapes.map(presence, function(shown: number)
				return 1 - opacity * shown
			end),
			BorderSizePixel = 0,
			ZIndex = zIndex,
			Active = if isButton then true else nil,
			Text = if isButton then "" else nil,
			AutoButtonColor = if isButton then false else nil,
			Selectable = if isButton then false else nil,
			-- Called with nothing: `Activated` brings the instance and the input.
			[React.Event.Activated] = if onPress
				then function()
					onPress()
				end
				else nil,
		} :: { [any]: any }
	)
end

-- Carved stone, its border and its spikes, as tall as what they back: in a frame of their own, so a
-- panel that sizes itself to its words never counts them.
function Parts.stone(zIndex: number, edge: Color3, crest: any?): any
	return create("Frame", {
		Name = "Stone",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(edge),
		Surface = create(Gothic.StoneSurface, { zIndex = zIndex }),
		Spikes = create(Gothic.CornerSpikes, { zIndex = zIndex + 2 }),
		Crest = crest,
	})
end

-- Where it is, a little lower until it has entered.
function Parts.enter(presence: any, place: UDim2): any
	return Shapes.map(presence, function(shown: number)
		return place + UDim2.fromOffset(0, (1 - shown) * Theme.SPACE.L)
	end)
end

function Parts.Header(props: Header & { plan: Plan })
	local metrics = Scaled.useLayout()
	local plan = props.plan
	local zIndex = Layer.use()
	local face = Theme.ICON_FACE
	local gap = Theme.SPACE.M
	local left = if props.onBack then face + gap else 0
	local nameLine = Type.line("SCREEN_TITLE", metrics)
	local wordsLine = Type.line("LABEL", metrics)

	-- As wide as the square the player sees; the button in it overhangs by its hit area, so what is
	-- seen stays on the padding.
	local function icon(name: string, order: number, onActivated: () -> (), ref: any): any
		return create("Frame", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(face, face),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
		}, {
			Button = create(Button.Icon, {
				name = name,
				icon = if name == "Back" then "back" else "close",
				onActivated = onActivated,
				buttonRef = ref,
				anchorPoint = Vector2.new(0.5, 0.5),
				position = UDim2.fromScale(0.5, 0.5),
			}),
		})
	end

	return create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, plan.header),
		BackgroundTransparency = 1,
		ZIndex = zIndex,
	}, {
		Line = Shapes.list({ isHorizontal = true, gap = gap }),
		BackSlot = if props.onBack then icon("Back", 1, props.onBack, props.backRef) else nil,
		-- Takes what the rest leaves, so a long title is cut before the balance and never runs under it.
		Words = create("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, -(left + face + gap), 1, 0),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
		}, {
			Flex = create("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }),
			Centre = Shapes.list({ vertical = Enum.VerticalAlignment.Center }),
			Title = create(Type.Label, {
				name = "Title",
				role = "SCREEN_TITLE",
				text = props.title,
				color = Theme.GOLD_OLD,
				isUpper = true,
				isTruncated = true,
				size = UDim2.new(1, 0, 0, nameLine),
				layoutOrder = 1,
			}),
			Subtitle = if props.subtitle
				then create(Type.Label, {
					name = "Subtitle",
					role = "LABEL",
					text = props.subtitle,
					color = Theme.MUTED,
					isTruncated = true,
					size = UDim2.new(1, 0, 0, wordsLine),
					layoutOrder = 2,
				})
				else nil,
		}),
		Currency = if props.currency then React.cloneElement(props.currency, { layoutOrder = 3 }) else nil,
		CloseSlot = icon("Close", 4, props.onClose, props.closeRef),
	})
end

function Parts.footerHeight(footer: Footer, plan: Plan, metrics: Layout.Metrics): number
	if not plan.isCompact then
		return plan.control
	end
	local height = plan.control
	if footer.secondary or footer.tertiary then
		height += Theme.SPACE.S + plan.control
	end
	return height + if footer.reason then Theme.SPACE.S + Type.line("LABEL", metrics) else 0
end

-- The primary full width at the bottom, where a thumb expects it, and the other two on one line above:
-- three lines of buttons left a phone's sheet no body.
local function stacked(footer: Footer, plan: Plan, height: number, place: any): { [string]: any }
	local children: { [string]: any } = {}
	local y = height - plan.control
	local full = UDim2.new(1, 0, 0, plan.control)
	children.Primary = place("Primary", footer.primary, UDim2.fromOffset(0, y), full)
	y -= plan.control + Theme.SPACE.S
	local isShared = footer.secondary ~= nil and footer.tertiary ~= nil
	local size = if isShared then UDim2.new(0.5, -Theme.SPACE.S / 2, 0, plan.control) else full
	if footer.tertiary then
		children.Tertiary = place("Tertiary", footer.tertiary, UDim2.fromOffset(0, y), size)
	end
	if footer.secondary then
		local left = if isShared then UDim2.new(0.5, Theme.SPACE.S / 2, 0, y) else UDim2.fromOffset(0, y)
		children.Secondary = place("Secondary", footer.secondary, left, size)
	end
	return children
end

-- Of fixed widths from the right, so the reason beside them has a known room.
local function aside(footer: Footer, place: any): ({ [string]: any }, number, number)
	local children: { [string]: any } = {}
	local primary, secondary = Theme.FOOTER_PRIMARY, Theme.FOOTER_SECONDARY
	local right = primary
	children.Primary = place("Primary", footer.primary, UDim2.new(1, -right, 0, 0), UDim2.new(0, primary, 1, 0))
	if footer.secondary then
		right += Theme.SPACE.M + secondary
		children.Secondary =
			place("Secondary", footer.secondary, UDim2.new(1, -right, 0, 0), UDim2.new(0, secondary, 1, 0))
	end
	local left = 0
	if footer.tertiary then
		left = secondary + Theme.SPACE.M
		children.Tertiary = place("Tertiary", footer.tertiary, UDim2.new(), UDim2.new(0, secondary, 1, 0))
	end
	return children, left, right + Theme.SPACE.M
end

export type FooterProps = {
	footer: Footer,
	plan: Plan,
	height: number,
	primaryRef: any,
	isBusy: boolean?,
	-- Enter presses the primary.
	showsEnter: boolean?,
}

function Parts.Footer(props: FooterProps)
	local footer, plan = props.footer, props.plan
	local metrics = Scaled.useLayout()
	-- A gamepad presses what has the focus, and there the ring is the prompt.
	local mode = Scaled.useInput().mode
	local prompt: Prompts.Action? = if props.showsEnter and mode == "keyboard" then "confirm" else nil

	local function place(name: string, given: Button.Props, position: UDim2, size: UDim2): any
		return create(
			Button.Button,
			Shapes.merge(given, {
				name = given.name or name,
				variant = given.variant or (if name == "Primary" then "primary" else nil),
				glyph = given.glyph or (if name == "Primary" then prompt else nil),
				buttonRef = if name == "Primary" then props.primaryRef else given.buttonRef,
				isDisabled = given.isDisabled or props.isBusy,
				position = position,
				size = size,
			})
		)
	end

	local children, left, right = {} :: { [string]: any }, 0, 0
	if plan.isCompact then
		children = stacked(footer, plan, props.height, place)
	else
		children, left, right = aside(footer, place)
	end
	if footer.reason then
		children.Reason = create(Type.Label, {
			name = "Reason",
			role = "LABEL",
			text = footer.reason,
			color = Theme.textTone(footer.reasonTone or Theme.MUTED),
			alignment = if plan.isCompact then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right,
			isTruncated = true,
			position = UDim2.fromOffset(left, 0),
			size = if plan.isCompact
				then UDim2.new(1, 0, 0, Type.line("LABEL", metrics))
				else UDim2.new(1, -(left + right), 1, 0),
		})
	end

	return create("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.yAxis,
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, props.height),
		BackgroundTransparency = 1,
		ZIndex = Layer.use(),
	}, children)
end

return Parts
