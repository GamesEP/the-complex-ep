--!strict
--[[
	The container of every station screen (docs/ui-design-system.md, "Window (wide) and sheet
	(compact)"): `.k-window` in ui-mockups/shared/kit.css. A centred window on a wide screen, a sheet
	under Roblox's bar on a compact one, and in both every control of the menu inside the panel: title,
	currency and close in the header, tabs under it, the actions in the footer.

	On a compact sheet the list step never has a footer: three rows are all a phone shows of it, and a
	stacked footer leaves one. The actions go in the step a row leads to.

	It owns the keys its own controls answer: Enter presses an enabled primary, which shows it, unless that
	primary says `isEnterBound = false`; and while there is a
	step to go back to, the gamepad's B goes back instead of closing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Layout = require(script.Parent.Parent.ScreenMetrics)
local Theme = require(script.Parent.Parent.theme.Palette)
local Button = require(script.Parent.Button)
local Capture = require(script.Parent.Capture)
local Interact = require(script.Parent.Interact)
local Keys = require(script.Parent.Keys)
local Layer = require(script.Parent.Layer)
local Motion = require(script.Parent.Motion)
local Shapes = require(script.Parent.Shapes)
local Stack = require(script.Parent.Stack)
local TouchControls = require(script.Parent.TouchControls)
local Parts = require(script.Parent.WindowParts)

local create = React.createElement

local Window = {}

export type Footer = Parts.Footer
export type Plan = Parts.Plan

export type Props = {
	name: string,
	title: string,
	-- One line under the title, in its own case.
	subtitle: string?,
	onClose: () -> (),
	-- Given on a compact screen that is one step into the menu: the header then starts with it.
	onBack: (() -> ())?,
	-- A `Kit.Currency`, before the close button.
	currency: any?,
	-- A `Kit.Tabs`. Without it the body starts under the header.
	tabs: any?,
	footer: Footer?,
	-- The whole window waits on the server: a word with its ellipsis, over the body.
	busy: string?,
	-- Another window is open over this one, and the keys are that one's.
	isCovered: boolean?,
	-- `Kit.Station`'s. With a step to go back to, the window puts it on what the step is for: the
	-- primary, or Back while that is disabled. In the first step it is the screen's to place.
	focusRef: any?,
	presence: any?,
	width: number?,
	height: number?,
	-- Opens over a live run: on a compact screen it is no sheet but a narrow window in the middle, with
	-- the health plate and the touch controls in sight and in use around it.
	isAside: boolean?,
	zIndex: number?,
	children: any?,
}

-- Between the HUD's column and the action arc. Held upright a phone has no sides to leave, so there it
-- is under the health plate and over the touch controls.
local function asidePlan(metrics: Layout.Metrics, inset: number): (Vector2, number)
	local margin = Theme.MARGIN_COMPACT
	local isPortrait = metrics.room.X < metrics.room.Y
	local side = if isPortrait then margin else Theme.ASIDE_SIDE
	local top = inset + margin + if isPortrait then Theme.ASIDE_TOP else 0
	local bottom = margin + if isPortrait then Layout.band() else 0
	return Vector2.new(math.min(Theme.ASIDE_WIDTH, metrics.room.X - 2 * side), metrics.room.Y - top - bottom),
		(top - bottom) / 2
end

-- For a screen that places something against the window, and for the rule of the touch controls.
function Window.plan(metrics: Layout.Metrics, inset: number, width: number?, height: number?, isAside: boolean?): Plan
	local isCompact = metrics.compact
	local margin = if isCompact then Theme.MARGIN_COMPACT else Theme.MARGIN
	local roomWidth = metrics.room.X - 2 * margin
	-- A tablet keeps its touch controls under a window, so the window stays above them.
	local band = if isCompact then 0 else Layout.band()
	local roomHeight = metrics.room.Y - inset - band - 2 * margin
	local sheet, middle = Vector2.new(roomWidth, roomHeight), (inset - band) / 2
	if isCompact and isAside then
		sheet, middle = asidePlan(metrics, inset)
	end
	return {
		size = if isCompact
			then sheet
			else Vector2.new(
				math.min(width or Theme.WINDOW_WIDTH, Theme.WINDOW_WIDTH, roomWidth),
				math.min(height or Theme.WINDOW_HEIGHT, Theme.WINDOW_HEIGHT, roomHeight)
			),
		pad = if isCompact then Theme.SPACE.M else Theme.SPACE.L,
		header = if isCompact then Theme.CONTROL.SHEET_HEADER.pointer else Theme.CONTROL.WINDOW_HEADER.pointer,
		control = Button.height(metrics.touch),
		isCompact = isCompact,
		middle = UDim2.new(0.5, 0, 0.5, middle),
		coversTouchControls = isCompact and metrics.touch and not isAside,
	}
end

local function canPress(button: Button.Props?): boolean
	return button ~= nil and not button.isDisabled and not button.isBusy and button.onActivated ~= nil
end

local function takesEnter(button: Button.Props?): boolean
	return button ~= nil and canPress(button) and button.isEnterBound ~= false
end

local function content(props: Props, plan: Plan, metrics: Layout.Metrics, zIndex: number): { [string]: any }
	local gap = Theme.SPACE.S
	local footer = props.footer
	local under = plan.header + gap + Theme.HAIRLINE + gap
	local bodyTop = under + if props.tabs then plan.control + gap else 0
	local footerHeight = if footer then Parts.footerHeight(footer, plan, metrics) else 0
	local isBusy = props.busy ~= nil
	local isPrimaryNext = not isBusy and canPress(if footer then footer.primary else nil)
	local stepRef = if props.onBack then props.focusRef else nil

	return {
		Pad = Shapes.pad(plan.pad),
		Header = create(Parts.Header, {
			title = props.title,
			subtitle = props.subtitle,
			currency = props.currency,
			onClose = props.onClose,
			onBack = props.onBack,
			backRef = if isPrimaryNext then nil else stepRef,
			plan = plan,
		}),
		Divider = create(Stack.Divider, { position = UDim2.fromOffset(0, plan.header + gap) }),
		Tabs = if props.tabs
			then create("Frame", {
				Name = "TabsSlot",
				Position = UDim2.fromOffset(0, under),
				Size = UDim2.new(1, 0, 0, plan.control),
				BackgroundTransparency = 1,
				ZIndex = zIndex,
			}, {
				Tabs = if isBusy then create(Interact.Mode.Provider, { value = "busy" }, props.tabs) else props.tabs,
			})
			else nil,
		Body = create("Frame", {
			Name = "Body",
			Position = UDim2.fromOffset(0, bodyTop),
			Size = UDim2.new(1, 0, 1, -(bodyTop + if footer then footerHeight + gap else 0)),
			BackgroundTransparency = 1,
			ZIndex = zIndex,
		}, if props.busy then { Busy = create(Stack.Empty, { text = props.busy }) } else props.children),
		Footer = if footer
			then create(Parts.Footer, {
				footer = footer,
				plan = plan,
				height = footerHeight,
				isBusy = isBusy,
				showsEnter = not isBusy and takesEnter(footer.primary),
				primaryRef = if isPrimaryNext and stepRef then stepRef else footer.primary.buttonRef,
			})
			else nil,
	}
end

-- Rendered directly under a `Scaled.Frame`.
function Window.Window(props: Props)
	local metrics = Scaled.useLayout()
	local inset = Layout.inset()
	local plan = Window.plan(metrics, inset, props.width, props.height, props.isAside)
	local zIndex = Layer.use(props.zIndex)
	local presence = Motion.useEntrance(props.presence)
	local primary = if props.footer then props.footer.primary else nil
	local onBack = props.onBack
	local isLeaving = Motion.isLeaving(props.presence)
	local isLive = not props.isCovered and not isLeaving

	TouchControls.useHidden(plan.coversTouchControls)
	Keys.use(
		`{props.name}Confirm`,
		Enum.KeyCode.Return,
		Keys.WINDOW,
		if isLive
				and not props.busy
				and primary
				and takesEnter(primary)
			then function()
				(primary.onActivated :: any)(primary.id)
			end
			else nil
	)
	Keys.use(`{props.name}Back`, Enum.KeyCode.ButtonB, Keys.WINDOW, if isLive then onBack else nil)

	return create(React.Fragment, nil, {
		Scrim = Parts.scrim(Theme.OPACITY.SCRIM, presence, zIndex),
		Panel = create(
			"Frame",
			Shapes.merge(Capture.GROUP, {
				Name = props.name,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = Parts.enter(presence, plan.middle),
				Size = UDim2.fromOffset(plan.size.X, plan.size.Y),
				BackgroundTransparency = 1,
				-- Clicks inside it never turn the camera.
				Active = true,
				ZIndex = zIndex + 1,
			}),
			{
				Stone = Parts.stone(zIndex + 1, Theme.BRONZE),
				Content = create(
					"Frame",
					{
						Name = "Content",
						Size = UDim2.fromScale(1, 1),
						BackgroundTransparency = 1,
						ZIndex = zIndex + 4,
					},
					create(
						Interact.Mode.Provider,
						{ value = if isLeaving then "leaving" else "live" },
						Layer.at(zIndex + 5, content(props, plan, metrics, zIndex + 5))
					)
				),
			}
		),
	})
end

return Window
