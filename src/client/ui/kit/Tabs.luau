--!strict
--[[
	Tabs and choices (docs/ui-design-system.md, "Tabs", "Settings controls"): `.k-tabs` and
	`.k-choices` in ui-mockups/shared/kit.css. The same option button in two arrangements: tabs divide
	the width they are given evenly, so they never spill past their window, and the gamepad's shoulders
	walk them; choices are a grid of two to four values of one setting.

	Instances: 5 per option, +1 selected, +1 with a detail.
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)

local Scaled = require(script.Parent.Parent.DesignScale)
local InputGlyph = require(script.Parent.Parent.theme.InputGlyph)
local Theme = require(script.Parent.Parent.theme.Palette)
local Button = require(script.Parent.Button)
local Interact = require(script.Parent.Interact)
local Layer = require(script.Parent.Layer)
local Shapes = require(script.Parent.Shapes)
local Type = require(script.Parent.Type)
local memo = require(script.Parent.Memo)

local create = React.createElement

local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 55

local Tabs = {}

export type Tab = {
	id: string,
	-- In its natural case: the tab puts it in capitals.
	label: string,
	-- A second line: what the choice costs, how many there are.
	detail: string?,
	detailColor: Color3?,
	isDisabled: boolean?,
}

type OptionProps = Interact.Common & {
	label: string,
	detail: string?,
	detailColor: Color3?,
	isSelected: boolean,
	onRef: ((id: string, instance: GuiButton?) -> ())?,
}

local function OptionView(props: OptionProps)
	local metrics = Scaled.useLayout()
	local container = React.useContext(Interact.Mode)
	local isOff = props.isDisabled == true or container == "busy"
	local press = Interact.use(not isOff, props.onActivated, props.id)
	local line = Type.line("LABEL", metrics)
	local isSelected = props.isSelected and not isOff
	local onRef, id = props.onRef, props.id :: any
	local ref = React.useCallback(function(instance: GuiButton?)
		if onRef then
			onRef(id, instance)
		end
	end, { onRef or false, id } :: { any })

	return Interact.surface(Shapes.merge(props, { buttonRef = ref }), press, Layer.use(props.zIndex), {
		size = props.size or UDim2.fromScale(1, 1),
		fill = if isOff then "steelOff" else "steel",
		edge = if isOff then Theme.IRON_DARK else Theme.BRONZE,
		hoverEdge = Theme.GOLD_OLD,
		isSelected = isSelected,
		marker = "bottom",
	}, {
		Label = create(Type.Label, {
			role = "LABEL",
			text = props.label,
			color = if isOff then Theme.MUTED elseif isSelected then Theme.FOCUS else Theme.TEXT,
			alignment = Enum.TextXAlignment.Center,
			isUpper = true,
			isTruncated = true,
			position = UDim2.new(0, Theme.SPACE.S, 0.5, if props.detail then -line else -line / 2),
			size = UDim2.new(1, -2 * Theme.SPACE.S, 0, line),
		}),
		Detail = if props.detail
			then create(Type.Label, {
				role = "LABEL",
				text = props.detail,
				color = Theme.textTone(props.detailColor or Theme.MUTED),
				alignment = Enum.TextXAlignment.Center,
				isTruncated = true,
				position = UDim2.new(0, Theme.SPACE.S, 0.5, 0),
				size = UDim2.new(1, -2 * Theme.SPACE.S, 0, line),
			})
			else nil,
	})
end
local Option = memo(OptionView)

export type Props = {
	-- Names the shoulder bindings, so two windows never share one.
	name: string,
	tabs: { Tab },
	selected: string,
	onSelect: (id: string) -> (),
	-- Whether the shoulders are this bar's: false while its window is closed or covered.
	isActive: boolean,
	-- Of the bar itself. Each tab is `Tab_<id>`.
	barName: string?,
	-- Called with each tab's button as it mounts, and with nil as it goes: to start the focus on one.
	-- The same function every render, or it is called again for all of them.
	onOptionRef: ((id: string, instance: GuiButton?) -> ())?,
	position: UDim2?,
	anchorPoint: Vector2?,
	size: UDim2?,
	layoutOrder: number?,
	zIndex: number?,
}

local function useShoulders(props: Props)
	local latest = React.useRef(props)
	latest.current = props
	-- Nor while the window waits or leaves.
	local container = React.useContext(Interact.Mode)
	local isActive = props.isActive and container == "live"
	React.useEffect(function(): (() -> ())?
		if not isActive then
			return nil
		end
		local function step(by: number)
			local now = latest.current
			if not now then
				return
			end
			for index, tab in now.tabs do
				if tab.id == now.selected then
					-- Past the ones that cannot be chosen, and nowhere when there is no other.
					for hop = 1, #now.tabs - 1 do
						local nextTab = now.tabs[(index - 1 + by * hop) % #now.tabs + 1]
						if not nextTab.isDisabled then
							SoundPlayer.play("uiClick")
							now.onSelect(nextTab.id)
							return
						end
					end
					return
				end
			end
		end
		local function bind(action: string, key: Enum.KeyCode, by: number)
			ContextActionService:BindActionAtPriority(action, function(_, state: Enum.UserInputState)
				if state == Enum.UserInputState.Begin then
					step(by)
				end
				return Enum.ContextActionResult.Sink
			end, false, ACTION_PRIORITY, key)
		end
		local previous, following = `{props.name}PreviousTab`, `{props.name}NextTab`
		bind(previous, Enum.KeyCode.ButtonL1, -1)
		bind(following, Enum.KeyCode.ButtonR1, 1)
		return function()
			ContextActionService:UnbindAction(previous)
			ContextActionService:UnbindAction(following)
		end
	end, { isActive :: any, props.name })
end

type Chooser = { selected: string?, onSelect: (id: string) -> (), onOptionRef: any }

local function option(tab: Tab, chooser: Chooser, size: UDim2, place: any): any
	return create(Option, {
		name = `Tab_{tab.id}`,
		id = tab.id,
		label = tab.label,
		detail = tab.detail,
		detailColor = tab.detailColor,
		isDisabled = tab.isDisabled,
		isSelected = tab.id == chooser.selected,
		onActivated = chooser.onSelect,
		onRef = chooser.onOptionRef,
		size = size,
		position = place,
	})
end

function Tabs.Tabs(props: Props)
	local metrics = Scaled.useLayout()
	local isGamepad = Scaled.useInput().mode == "gamepad"
	local zIndex = Layer.use(props.zIndex)
	useShoulders(props)

	local count = math.max(#props.tabs, 1)
	local gap = Theme.SPACE.XS
	-- With a gamepad the two ends hold the shoulders' glyphs.
	local glyph = Theme.ICON.CHIP
	local ends = if isGamepad then glyph + gap else 0
	-- Each one's share of what the glyphs and the gaps leave.
	local spare = 2 * ends + gap * (count - 1)
	local children: { [string]: any } = {}
	for index, tab in props.tabs do
		local before = index - 1
		children[`Tab_{tab.id}`] = option(
			tab,
			props :: any,
			UDim2.new(1 / count, -spare / count, 1, 0),
			UDim2.new(before / count, ends + before * (gap - spare / count), 0, 0)
		)
	end
	for side, action in { [0] = "tabPrevious", [1] = "tabNext" } do
		children[action] = create(InputGlyph, {
			action = action :: any,
			size = glyph,
			isGamepadOnly = true,
			anchorPoint = Vector2.new(side, 0.5),
			position = UDim2.fromScale(side, 0.5),
			zIndex = zIndex + 1,
		})
	end

	return create("Frame", {
		Name = props.barName or "Tabs",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = props.size or UDim2.new(1, 0, 0, Button.height(metrics.touch)),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, Layer.at(zIndex, children))
end

export type ChoicesProps = {
	options: { Tab },
	selected: string?,
	onSelect: (id: string) -> (),
	-- How many to a line: all of them, unless it says so.
	columns: number?,
	name: string?,
	onOptionRef: ((id: string, instance: GuiButton?) -> ())?,
	-- Of all of them: as wide as what holds it without one. Its height is its lines'.
	size: UDim2?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	zIndex: number?,
}

-- Two to four values of one setting. More than four are a list of rows, but for the skill tree's six
-- branches (docs/ui-design-system.md, "Settings controls").
function Tabs.Choices(props: ChoicesProps)
	local metrics = Scaled.useLayout()
	local zIndex = Layer.use(props.zIndex)
	local height = Button.height(metrics.touch)
	local gap = Theme.SPACE.S
	local columns = props.columns or math.max(#props.options, 1)
	local lines = math.ceil(#props.options / columns)
	local spare = gap * (columns - 1) / columns
	local children: { [string]: any } = {}
	for index, entry in props.options do
		local column, line = (index - 1) % columns, (index - 1) // columns
		children[`Tab_{entry.id}`] = option(
			entry,
			props :: any,
			UDim2.new(1 / columns, -spare, 0, height),
			UDim2.new(column / columns, column * (gap - spare), 0, line * (height + gap))
		)
	end
	return create("Frame", {
		Name = props.name or "Choices",
		Position = props.position,
		AnchorPoint = props.anchorPoint,
		Size = props.size or UDim2.new(1, 0, 0, lines * height + (lines - 1) * gap),
		BackgroundTransparency = 1,
		LayoutOrder = props.layoutOrder,
		ZIndex = zIndex,
	}, Layer.at(zIndex, children))
end

return Tabs
