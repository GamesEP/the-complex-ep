--!strict
--[[
	The parts of the dev tools and the one way they talk to the server (docs/debug-tools.md): the `.dev-*`
	classes of `ui-mockups/design/dev-panel.html`. Flat, cold and lime, so nobody takes them for the game's
	interface; the states, the hit areas, the type and the layers are the kit's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)
local Interact = require(Client.ui.kit.Interact)
local Shapes = require(Client.ui.kit.Shapes)

local DevLayout = require(script.Parent.DevLayout)

local create = React.createElement
local Theme = Kit.Theme
local SPACE = Theme.SPACE

local DevPrimitives = {}

function DevPrimitives.send(action: string, payload: { [string]: any }?)
	Remotes.AdminCommand:FireServer(action, payload or {})
end

-- A stripe down the left side, short of the corners, which it would square off.
local function stripe(color: Color3, zIndex: number): any
	return create("Frame", {
		Position = UDim2.fromOffset(0, Theme.CORNER),
		Size = UDim2.new(0, Theme.ACCENT_WIDTH, 1, -2 * Theme.CORNER),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	})
end

export type PanelProps = {
	name: string,
	size: UDim2,
	position: UDim2?,
	layoutOrder: number?,
	-- Over the fight, which shows through it. One that is not keeps every press for itself.
	isOverlay: boolean?,
	gap: number?,
	children: any?,
}

-- A plate with a column in it.
function DevPrimitives.Panel(props: PanelProps)
	local zIndex = Kit.useLayer()
	return create("Frame", {
		Name = props.name,
		Size = props.size,
		Position = props.position,
		Active = not props.isOverlay,
		BackgroundColor3 = Theme.DEV_PANEL,
		BackgroundTransparency = if props.isOverlay then 1 - Theme.OPACITY.PLATE else 0,
		BorderSizePixel = 0,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(Theme.DEV_LINE, Theme.HAIRLINE),
		Stripe = stripe(Theme.DEV_ACCENT, zIndex + 1),
		Inside = create("Frame", {
			Position = UDim2.fromOffset(SPACE.S + Theme.ACCENT_WIDTH, SPACE.S),
			Size = UDim2.new(1, -2 * SPACE.S - Theme.ACCENT_WIDTH, 1, -2 * SPACE.S),
			BackgroundTransparency = 1,
			ZIndex = zIndex + 1,
		}, {
			Column = Shapes.list({ gap = props.gap or SPACE.S }),
			Content = create(Kit.Raise, { above = 2 }, props.children),
		}),
	})
end

-- One line of text, or a binding of it.
function DevPrimitives.Line(props: {
	name: string,
	text: any,
	color: Color3?,
	layoutOrder: number?,
	size: UDim2?,
	isWrapped: boolean?,
})
	return create(Kit.Text, {
		name = props.name,
		role = "LABEL",
		text = props.text,
		color = Theme.textTone(props.color or Theme.DEV_TEXT),
		isTruncated = not props.isWrapped,
		size = if props.isWrapped then UDim2.fromScale(1, 0) else props.size,
		automaticSize = if props.isWrapped then Enum.AutomaticSize.Y else nil,
		layoutOrder = props.layoutOrder,
	})
end

function DevPrimitives.SectionHeader(props: { name: string, text: string, order: number })
	return create(Kit.Text, {
		name = props.name,
		role = "LABEL",
		text = props.text,
		color = Theme.DEV_MUTED,
		isUpper = true,
		isTruncated = true,
		layoutOrder = props.order,
	})
end

-- What is pressed, whatever it holds: the surface, its states and the gamepad's ring.
local function surface(props: any, size: UDim2, automaticSize: Enum.AutomaticSize?, children: { [string]: any }): any
	local press = Interact.use(true, props.onActivated)
	local zIndex = Kit.useLayer()
	local state = press.state
	local fill = if props.active then Theme.DEV_ACCENT else Theme.DEV_CHIP
	if state.isPressed then
		fill = fill:Lerp(Theme.INK, Theme.OPACITY.PRESSED)
	elseif state.isHovered then
		fill = fill:Lerp(Theme.TEXT, Theme.OPACITY.HOVER)
	end
	children.Face = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = fill,
		BorderSizePixel = 0,
		ZIndex = zIndex,
	}, {
		Corner = Shapes.corner(),
		Edge = Shapes.edge(Theme.DEV_LINE, Theme.HAIRLINE),
		Stripe = if props.tone then stripe(props.tone, zIndex + 1) else nil,
	})
	return Interact.surface(
		{ name = props.name, position = props.position, layoutOrder = props.order },
		press,
		zIndex,
		{ size = size, automaticSize = automaticSize },
		children
	)
end

export type ChipProps = {
	-- Without one, the instance is named by its key.
	name: string?,
	text: string,
	-- On, or the one that is chosen.
	active: boolean?,
	-- What it does, when that matters: a stripe, never the fill.
	tone: Color3?,
	-- As wide as its words without one.
	size: UDim2?,
	order: number?,
	onActivated: () -> (),
}

function DevPrimitives.ChipButton(props: ChipProps)
	local metrics = Scaled.useLayout()
	local hit = DevLayout.hit(metrics)
	local isFitted = props.size == nil
	local pad = if isFitted then SPACE.S else 0
	return surface(props, props.size or UDim2.fromOffset(0, hit), if isFitted then Enum.AutomaticSize.X else nil, {
		Label = create(Kit.Text, {
			role = "LABEL",
			text = props.text,
			color = if props.active then Theme.INK else Theme.DEV_TEXT,
			alignment = Enum.TextXAlignment.Center,
			isFitted = isFitted,
			isTruncated = not isFitted,
			size = UDim2.fromScale(if isFitted then 0 else 1, 1),
			children = {
				Pad = create("UIPadding", {
					PaddingLeft = UDim.new(0, pad + if props.tone then Theme.ACCENT_WIDTH else 0),
					PaddingRight = UDim.new(0, pad),
				}),
				Floor = if isFitted then create("UISizeConstraint", { MinSize = Vector2.new(hit, 0) }) else nil,
			},
		}),
	})
end

function DevPrimitives.CloseButton(props: { name: string, order: number?, onActivated: () -> () })
	local hit = DevLayout.hit(Scaled.useLayout())
	return surface(props, UDim2.fromOffset(hit, hit), nil, {
		Sign = create(Kit.Emblem, {
			id = "close",
			size = Theme.ICON.GLYPH_S,
			tone = Theme.DEV_TEXT,
			anchorPoint = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
		}),
	})
end

-- A command with a line of its own: a name, and two lines of what it will do.
function DevPrimitives.CommandCard(props: {
	title: string,
	body: string,
	tone: Color3?,
	order: number,
	onActivated: () -> (),
})
	local metrics = Scaled.useLayout()
	local title, body = Kit.textLine("LABEL", metrics), 2 * Kit.textLine("BODY", metrics)
	local left = SPACE.S + if props.tone then Theme.ACCENT_WIDTH else 0
	return surface(props, UDim2.new(1, 0, 0, 2 * SPACE.S + title + SPACE.XXS + body), nil, {
		Title = create(Kit.Text, {
			role = "LABEL",
			text = props.title,
			color = Theme.DEV_TEXT,
			isTruncated = true,
			position = UDim2.fromOffset(left, SPACE.S),
			size = UDim2.new(1, -left - SPACE.S, 0, title),
		}),
		Body = create(Kit.Text, {
			role = "BODY",
			text = props.body,
			color = Theme.DEV_MUTED,
			isClipped = true,
			verticalAlignment = Enum.TextYAlignment.Top,
			position = UDim2.fromOffset(left, SPACE.S + title + SPACE.XXS),
			size = UDim2.new(1, -left - SPACE.S, 0, body),
		}),
	})
end

-- Chips in as many lines as they need.
function DevPrimitives.WrapRow(props: { name: string, order: number, children: any? })
	return create(Kit.Stack, {
		name = props.name,
		isHorizontal = true,
		wraps = true,
		width = UDim.new(1, 0),
		gap = DevLayout.gap(Scaled.useLayout()),
		layoutOrder = props.order,
	}, props.children)
end

-- The top of an overlay: its lines, and its buttons at the right.
function DevPrimitives.OverlayTop(
	props: { height: number, actionsWidth: number, gap: number, actions: any, children: any? }
)
	return create(Kit.Stack, {
		name = "Top",
		size = UDim2.new(1, 0, 0, props.height),
		isHorizontal = true,
		vertical = Enum.VerticalAlignment.Top,
		layoutOrder = 1,
	}, {
		Words = create(Kit.Stack, {
			name = "Words",
			size = UDim2.new(1, -props.actionsWidth - SPACE.S, 1, 0),
			gap = props.gap,
			layoutOrder = 1,
		}, props.children),
		Actions = create(React.Fragment, nil, props.actions),
	})
end

return DevPrimitives
