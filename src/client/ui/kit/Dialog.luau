--!strict
--[[
	The two centred panels that are not a station (docs/ui-design-system.md, "Modal", "Moment"):
	`.k-modal` and `.k-moment` in ui-mockups/shared/kit.css. A modal is one decision over whatever is
	open; a moment is the start or the end of a run, with a headline, a crest and its next step. Both
	bring their scrim, which keeps every press, take Enter for their primary unless it says
	`isEnterBound = false`, and put Roblox's touch controls away.

	While one is open and uncovered, Enter and the gamepad's B are its own even when it has nothing to do
	with them, and so is the focus: it starts on the primary, or on the secondary where the primary
	destroys something or cannot be pressed, and goes back to what had it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Scaled = require(script.Parent.Parent.DesignScale)
local Holders = require(script.Parent.Parent.Holders)
local Layout = require(script.Parent.Parent.ScreenMetrics)
local Gothic = require(script.Parent.Parent.theme.GothicOrnaments)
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
local Type = require(script.Parent.Type)
local Parts = require(script.Parent.WindowParts)

local create = React.createElement

local Dialog = {}

local open = Holders.create()
-- Whether there is a modal or a moment on screen: an atom, for what has to keep off it.
Dialog.isOpen = open.isHeld

type Common = {
	name: string,
	title: string,
	-- At most three lines.
	body: string?,
	primary: Button.Props,
	secondary: Button.Props?,
	-- Why the primary is disabled.
	reason: string?,
	reasonTone: Color3?,
	-- What the gamepad's B does, and a modal's close button and scrim. Without it they do nothing.
	onClose: (() -> ())?,
	isCovered: boolean?,
	-- How long after it opens nothing in it can be pressed, by any input and without a sound: for one the
	-- game opens under a hand that is still fighting. It counts again when `name` changes.
	armSeconds: number?,
	-- `Kit.Station`'s, or `MenuFocus.use`'s. Given to the button the focus starts on.
	focusRef: any?,
	-- A ref to something in `children` the focus starts on instead: the first card of a choice.
	startRef: any?,
	presence: any?,
	width: number?,
	-- An offset, over what a modal already adds to be above any window.
	zIndex: number?,
	children: any?,
}

-- What a dialog says around its `children`, for how much room that leaves them.
export type Around = {
	-- The dialog's own `width`.
	width: number?,
	hasEyebrow: boolean?,
	-- How many lines `body` and `reason` take, which depends on the words. 0 without them.
	bodyLines: number?,
	reasonLines: number?,
	hasSecondary: boolean?,
}

-- Of the whole panel, of its padding, and of what is inside that.
type Box = { width: number, maxHeight: number, padX: number, padY: number }

local function boxOf(metrics: Layout.Metrics, inset: number, width: number, padX: number, padY: number): Box
	local margin = if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	return {
		width = math.min(width, metrics.room.X - 2 * margin),
		maxHeight = metrics.room.Y - inset - 2 * margin,
		padX = padX,
		padY = padY,
	}
end

local function modalBox(metrics: Layout.Metrics, inset: number, width: number?): Box
	local pad = if metrics.compact then Theme.SPACE.M else Theme.SPACE.L
	return boxOf(metrics, inset, math.min(width or Theme.MODAL_WIDTH, Theme.MODAL_MAX), pad, pad)
end

local function momentBox(metrics: Layout.Metrics, inset: number, width: number?): Box
	local isCompact = metrics.compact
	local whole = if isCompact then metrics.room.X else width or Theme.MOMENT_WIDTH
	return boxOf(metrics, inset, whole, if isCompact then Theme.SPACE.L else Theme.SPACE.XXL, Theme.SPACE.XL)
end

local function actionsHeight(metrics: Layout.Metrics, around: Around, isStacked: boolean): number
	local button = Button.height(metrics.touch)
	local reason = around.reasonLines or 0
	return button
		+ (if isStacked and around.hasSecondary then Theme.SPACE.S + button else 0)
		+ if reason > 0 then reason * Type.line("LABEL", metrics) + Theme.SPACE.S else 0
end

local function roomIn(box: Box, taken: number): Vector2
	return Vector2.new(box.width - 2 * box.padX, math.max(math.floor(box.maxHeight - 2 * box.padY - taken), 0))
end

-- What a moment leaves its `children`: their width, and the height they have before it outgrows the screen.
function Dialog.momentRoom(metrics: Layout.Metrics, inset: number, around: Around?): Vector2
	local given: Around = around or {}
	local gap = Theme.SPACE.S
	local lines = given.bodyLines or 0
	local words = Type.line("HERO", metrics) + gap
	words += if given.hasEyebrow then Type.line("LABEL", metrics) + gap else 0
	words += if lines > 0 then lines * Type.line("BODY", metrics) + gap else 0
	return roomIn(
		momentBox(metrics, inset, given.width),
		words + Theme.SPACE.XL + actionsHeight(metrics, given, metrics.compact)
	)
end

type State = {
	presence: any,
	isLeaving: boolean,
	isArmed: boolean,
	panelRef: any,
	-- Of the button the focus starts on.
	startRef: any,
	-- What makes a fitted panel as tall as its content: the content's props, and its height in real pixels.
	fitted: { [any]: any },
	contentPixels: any,
	onClose: (() -> ())?,
}

local function canPress(button: Button.Props): boolean
	return not button.isDisabled and not button.isBusy and button.onActivated ~= nil
end

local function takesEnter(button: Button.Props): boolean
	return canPress(button) and button.isEnterBound ~= false
end

local function startsOnSecondary(props: Common): boolean
	return props.secondary ~= nil and (props.primary.variant == "danger" or not canPress(props.primary))
end

-- Whether `name`, which is open, has been open for long enough to be pressed: `armSeconds`, and for a screen that
-- binds a key of its own to what a dialog does.
function Dialog.useArmed(name: string, seconds: number?, isOpen: boolean): boolean
	local armed, setArmed = React.useState(nil :: any)
	local wait = seconds or 0
	React.useEffect(function(): (() -> ())?
		setArmed(nil)
		if not isOpen or wait <= 0 then
			return nil
		end
		local thread = task.delay(wait, setArmed, name)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { name :: any, wait, isOpen })
	return wait <= 0 or armed == name
end

-- A panel does not size itself: the images of its stone, as tall as the panel, would count and leave it
-- taller than its words. The content does, in the middle of the panel, and the panel copies its height.
local function useFitted(): ({ [any]: any }, any)
	local pixels, setPixels = React.useBinding(0)
	local contentRef = React.useRef(nil :: GuiObject?)
	local props = React.useMemo(function(): { [any]: any }
		return {
			ref = contentRef,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			[React.Change.AbsoluteSize] = function(content: GuiObject)
				setPixels(content.AbsoluteSize.Y)
			end,
		}
	end, {})
	-- Before the first frame is drawn, where the signal may come after it.
	React.useLayoutEffect(function()
		local content = contentRef.current
		if content then
			setPixels(content.AbsoluteSize.Y)
		end
	end, {})
	return props, pixels
end

local function useDialog(props: Common, seconds: number): State
	local metrics = Scaled.useLayout()
	local primary, onClose = props.primary, props.onClose
	local isLeaving = Motion.isLeaving(props.presence)
	local isLive = not isLeaving and not props.isCovered
	local isArmed = Dialog.useArmed(props.name, props.armSeconds, not isLeaving)
	local startRef = React.useRef(nil :: GuiObject?)
	local given = props.startRef
	local panelRef = Capture.use(not isLeaving, isLive, function(): GuiObject?
		return (if given then given.current else nil) or startRef.current
	end)
	local fitted, contentPixels = useFitted()
	TouchControls.useHidden(metrics.touch)
	open.use(not isLeaving)
	Keys.use(
		`{props.name}Confirm`,
		Enum.KeyCode.Return,
		Keys.MODAL,
		if isLive
				and isArmed
				and takesEnter(primary)
			then function()
				(primary.onActivated :: any)(primary.id)
			end
			else nil,
		isLive
	)
	Keys.use(`{props.name}Close`, Enum.KeyCode.ButtonB, Keys.MODAL, if isLive and isArmed then onClose else nil, isLive)
	return {
		presence = Motion.useEntrance(props.presence, seconds),
		isLeaving = isLeaving,
		isArmed = isArmed,
		panelRef = panelRef,
		startRef = startRef,
		fitted = fitted,
		contentPixels = contentPixels,
		onClose = if onClose
			then function()
				if isArmed and not isLeaving then
					onClose()
				end
			end
			else nil,
	}
end

local function sentence(role: Type.Role, text: string, color: Color3, order: number, name: string): any
	return create(Type.Label, {
		name = name,
		role = role,
		text = text,
		color = color,
		alignment = Enum.TextXAlignment.Center,
		size = UDim2.fromScale(1, 0),
		automaticSize = Enum.AutomaticSize.Y,
		layoutOrder = order,
	})
end

-- The reason and the buttons: one over the other, or side by side with the primary last.
local function Actions(props: { dialog: Common, startRef: any, isStacked: boolean, layoutOrder: number })
	local dialog, isStacked = props.dialog, props.isStacked
	local height = Button.height(Scaled.useLayout().touch)
	local secondary = dialog.secondary
	local starts = Capture.useRefs(
		props.startRef,
		dialog.focusRef,
		if startsOnSecondary(dialog) and secondary then secondary.buttonRef else dialog.primary.buttonRef
	)
	local startName = if startsOnSecondary(dialog) then "Secondary" else "Primary"

	local function button(name: string, given: Button.Props, order: number, width: number): any
		local merged = Shapes.merge(given, {
			name = given.name or name,
			variant = given.variant or (if name == "Primary" then "primary" else "secondary"),
			buttonRef = if name == startName then starts else given.buttonRef,
			layoutOrder = order,
			size = if isStacked then UDim2.new(1, 0, 0, height) else UDim2.fromOffset(width, height),
		})
		if given.isEnterBound == false and given.glyph == "confirm" then
			merged.glyph = nil
		end
		return create(Button.Button, merged)
	end
	return create(Stack.Stack, { name = "Actions", layoutOrder = props.layoutOrder }, {
		Reason = if dialog.reason
			then sentence("LABEL", dialog.reason, Theme.textTone(dialog.reasonTone or Theme.MUTED), 1, "Reason")
			else nil,
		Buttons = create(Stack.Stack, {
			name = "Buttons",
			layoutOrder = 2,
			isHorizontal = not isStacked,
			gap = if isStacked then Theme.SPACE.S else Theme.SPACE.M,
			horizontal = Enum.HorizontalAlignment.Center,
			size = if isStacked then nil else UDim2.new(1, 0, 0, height),
		}, {
			Secondary = if secondary then button("Secondary", secondary, 1, Theme.FOOTER_SECONDARY) else nil,
			Primary = button("Primary", dialog.primary, 2, Theme.FOOTER_PRIMARY),
		}),
	})
end

-- In units of the design, which is scaled; an offset takes whole ones.
local function fittedSize(state: State, width: number, scale: number): any
	return Shapes.map(state.contentPixels, function(pixels: number)
		return UDim2.fromOffset(width, math.round(pixels / scale))
	end)
end

local function panel(name: string, state: State, zIndex: number, size: any, children: any): any
	return create(
		"Frame",
		Shapes.merge(Capture.GROUP, {
			ref = state.panelRef,
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = Parts.enter(state.presence, UDim2.new(0.5, 0, 0.5, Layout.inset() / 2)),
			Size = size,
			BackgroundTransparency = 1,
			Active = true,
			ZIndex = zIndex,
		}),
		create(Interact.Mode.Provider, {
			value = if state.isLeaving then "leaving" elseif state.isArmed then "live" else "arming",
		}, children)
	)
end

-- Without an `onClose` it must be answered: no close button, and its scrim does not close it.
export type ModalProps = Common

-- The actions are stacked with the primary last, on every screen. It sizes itself to its words.
function Dialog.Modal(props: ModalProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(Layer.MODAL + (props.zIndex or 0))
	local state = useDialog(props, Theme.MOTION.BASE)
	local onClose = state.onClose
	local box = modalBox(metrics, Layout.inset(), props.width)
	local pad = box.padX
	local beside = if onClose then Theme.ICON_FACE + Theme.SPACE.S else 0
	-- The close button's hit area is taller than the title under a finger.
	local under = if onClose and metrics.touch then Theme.SPACE.S else 0

	return create(React.Fragment, nil, {
		Scrim = Parts.scrim(Theme.OPACITY.SCRIM_MODAL, state.presence, zIndex, onClose, true),
		Panel = panel(props.name, state, zIndex + 1, fittedSize(state, box.width, metrics.scale), {
			Stone = Parts.stone(zIndex + 1, Theme.BRONZE),
			Content = create(
				"Frame",
				Shapes.merge(state.fitted, {
					Name = "Content",
					BackgroundTransparency = 1,
					ZIndex = zIndex + 4,
				}),
				{
					Pad = Shapes.pad(pad),
					Column = Shapes.list({ gap = Theme.SPACE.M }),
					Inside = Layer.at(zIndex + 5, {
						Title = create(Type.Label, {
							name = "Title",
							role = "PANEL_TITLE",
							text = props.title,
							color = Theme.GOLD_OLD,
							alignment = Enum.TextXAlignment.Center,
							isUpper = true,
							isTruncated = true,
							-- Clear of the close button on both sides, so it stays centred.
							size = UDim2.new(1, 0, 0, Theme.ICON_FACE + under),
							layoutOrder = 1,
							children = {
								Pad = create("UIPadding", {
									PaddingLeft = UDim.new(0, beside),
									PaddingRight = UDim.new(0, beside),
									PaddingBottom = UDim.new(0, under),
								}),
							},
						}),
						Body = if props.body then sentence("BODY", props.body, Theme.PARCHMENT, 2, "Body") else nil,
						Extra = if props.children
							then create(Stack.Stack, { layoutOrder = 3 }, props.children)
							else nil,
						Actions = create(
							Actions,
							{ dialog = props, startRef = state.startRef, isStacked = true, layoutOrder = 4 }
						),
					}),
				}
			),
			Close = if onClose
				then Layer.at(
					zIndex + 6,
					create(Button.Icon, {
						name = "Close",
						icon = "close",
						onActivated = onClose,
						anchorPoint = Vector2.new(0.5, 0.5),
						position = UDim2.new(1, -(pad + Theme.ICON_FACE / 2), 0, pad + Theme.ICON_FACE / 2),
					})
				)
				else nil,
		}),
	})
end

export type MomentProps = Common & {
	-- The small line over the headline: where, or how hard.
	eyebrow: string?,
	-- Of the headline: VITAL for a victory, DANGER for a defeat. Old gold without it.
	tone: Color3?,
	-- At most one, and none on a screen that is not a ceremony.
	hasCrest: boolean?,
	-- How wide what the screen has in an upper corner of its own is: on a compact one that is the panel's too,
	-- and the eyebrow and the title keep off it, on both sides.
	cornerRoom: number?,
}

-- Full screen on a compact one, its actions stacked at the bottom; a panel as tall as its words otherwise.
function Dialog.Moment(props: MomentProps)
	local metrics = Scaled.useLayout()
	local isCompact = metrics.compact
	local zIndex = Layer.use(props.zIndex)
	local state = useDialog(props, Theme.MOTION.SLOW)
	local box = momentBox(metrics, Layout.inset(), props.width)
	local size = if isCompact
		then UDim2.fromOffset(box.width, box.maxHeight)
		else fittedSize(state, box.width, metrics.scale)
	local cornerRoom = if isCompact then props.cornerRoom else nil
	local headSize = if cornerRoom
		then function(role: Type.Role): UDim2
			return UDim2.new(1, -2 * (cornerRoom + Theme.SPACE.S - box.padX), 0, Type.line(role, metrics))
		end
		else nil
	local content = if isCompact then { Size = UDim2.fromScale(1, 1) } else state.fitted

	return create(React.Fragment, nil, {
		Scrim = Parts.scrim(Theme.OPACITY.SCRIM_MODAL, state.presence, zIndex, nil, true),
		Panel = panel(props.name, state, zIndex + 1, size, {
			Stone = Parts.stone(
				zIndex + 1,
				Theme.GOLD_OLD,
				if props.hasCrest
					then create(Gothic.SkullCrest, { accentColor = props.tone, zIndex = zIndex + 3 })
					else nil
			),
			Content = create(
				"Frame",
				Shapes.merge(content, {
					Name = "Content",
					BackgroundTransparency = 1,
					ZIndex = zIndex + 4,
				}),
				{
					Pad = Shapes.pad(box.padX, box.padY),
					Column = create("UIListLayout", {
						Padding = UDim.new(0, Theme.SPACE.XL),
						VerticalFlex = if isCompact then Enum.UIFlexAlignment.SpaceBetween else nil,
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Inside = Layer.at(zIndex + 5, {
						Words = create(Stack.Stack, {
							name = "Words",
							horizontal = Enum.HorizontalAlignment.Center,
							layoutOrder = 1,
						}, {
							Eyebrow = if props.eyebrow
								then create(Type.Label, {
									name = "Eyebrow",
									role = "LABEL",
									text = props.eyebrow,
									color = Theme.MUTED,
									alignment = Enum.TextXAlignment.Center,
									isUpper = true,
									isTruncated = true,
									size = if headSize then headSize("LABEL") else nil,
									layoutOrder = 1,
								})
								else nil,
							Title = create(Type.Label, {
								name = "Title",
								role = "HERO",
								text = props.title,
								color = props.tone or Theme.GOLD_OLD,
								alignment = Enum.TextXAlignment.Center,
								isUpper = true,
								isTruncated = true,
								size = if headSize then headSize("HERO") else nil,
								layoutOrder = 2,
							}),
							Body = if props.body then sentence("BODY", props.body, Theme.PARCHMENT, 3, "Body") else nil,
							Extra = if props.children
								then create(Stack.Stack, { layoutOrder = 4 }, props.children)
								else nil,
						}),
						Actions = create(
							Actions,
							{ dialog = props, startRef = state.startRef, isStacked = isCompact, layoutOrder = 2 }
						),
					}),
				}
			),
		}),
	})
end

return Dialog
