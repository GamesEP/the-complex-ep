--!strict
-- The Hazañas, one row each: what it asks, its Cenizas, whether it is done, how far a counted one is, and
-- whether it gives a badge. Nothing is bought here, so a row says it all and there is no detail pane.
-- Hook-free: the root owns every hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local Items = require(script.Parent.Items)
local Parts = require(script.Parent.Parts)

local FeatPane = {}

local GAP = Parts.TOUCH_GAP
local SCROLLBAR = 4
local ROW_PAD = 6
local TITLE_LINE = 20
local LINE = 18
local BAR = 8
-- "+300 Cenizas" at 14 units.
local SIDE_WIDTH = 112
-- "25/25" at 14 units.
local COUNT_WIDTH = 48
local NOTICE_HEIGHT = 24
-- Narrower than this, what it asks takes two lines: there is no other place to read it whole.
local ONE_LINE_FROM = 560

local function rowHeight(item: Items.FeatItem, sizes: Parts.Sizes, isNarrow: boolean): number
	local text = TITLE_LINE + (if isNarrow then 2 * LINE else LINE) + (if item.count then LINE else 0)
	local side = sizes.smallLine + LINE + (if item.def.badgeKey then sizes.smallLine else 0)
	return math.max(sizes.row, 2 * ROW_PAD + math.max(text, side))
end

local function progressBar(count: number, target: number, order: number)
	return React.createElement("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, LINE),
		BackgroundTransparency = 1,
		ZIndex = 7,
	}, {
		Track = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, -(COUNT_WIDTH + GAP), 0, BAR),
			BackgroundColor3 = ui.INK,
			BorderSizePixel = 0,
			ZIndex = 8,
		}, {
			Corner = React.createElement(ui.Round),
			Edge = React.createElement(ui.Outline, { color = ui.IRON_LIGHT }),
			Fill = React.createElement("Frame", {
				Size = UDim2.fromScale(count / target, 1),
				BackgroundColor3 = if count >= target then ui.VITAL else ui.HAZARD,
				BorderSizePixel = 0,
				ZIndex = 9,
			}, { Corner = React.createElement(ui.Round) }),
		}),
		Count = Parts.label({
			text = `{count}/{target}`,
			font = ui.MONO_FONT,
			anchorPoint = Vector2.new(1, 0),
			position = UDim2.fromScale(1, 0),
			size = UDim2.new(0, COUNT_WIDTH, 1, 0),
			alignX = Enum.TextXAlignment.Right,
		}),
	})
end

local function column(props: { position: UDim2, size: UDim2, children: { [string]: any } })
	local children = props.children
	children.Stack = React.createElement("UIListLayout", {
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return React.createElement("Frame", {
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		ZIndex = 7,
	}, children)
end

local function featRow(props: {
	item: Items.FeatItem,
	order: number,
	height: number,
	sizes: Parts.Sizes,
	isNarrow: boolean,
	emblemVisible: any,
	ref: any?,
})
	local item, sizes = props.item, props.sizes
	local def = item.def
	local isDone = item.state == "owned"
	local textX = sizes.row + 4
	return React.createElement("Frame", {
		ref = props.ref,
		LayoutOrder = props.order,
		Size = UDim2.new(1, -(SCROLLBAR + GAP), 0, props.height),
		BackgroundColor3 = if isDone then ui.STEEL_TOP else ui.STONE_SLOT,
		BorderSizePixel = 0,
		-- There is nothing to press, but it is how a gamepad scrolls the list.
		Selectable = true,
		ZIndex = 6,
	}, {
		Corner = React.createElement(ui.Round),
		Edge = React.createElement(ui.Outline, { color = if isDone then ui.VITAL else ui.IRON_DARK }),
		Emblem = Parts.emblem({
			item = item,
			diameter = sizes.row - 10,
			position = UDim2.new(0, sizes.row / 2 + 2, 0.5, 0),
			visible = props.emblemVisible,
		}),
		Text = column({
			position = UDim2.fromOffset(textX, 0),
			size = UDim2.new(1, -(textX + SIDE_WIDTH + 2 * GAP), 1, 0),
			children = {
				Title = Parts.label({
					text = Text.t(`feat.{def.id}.title`),
					font = ui.TITLE_FONT,
					textSize = if props.isNarrow then 14 else 16,
					size = UDim2.new(1, 0, 0, TITLE_LINE),
					order = 1,
				}),
				Ask = Parts.label({
					text = Text.t(`feat.{def.id}.ask`, { n = def.target or Config.PARTY_MAX_PLAYERS }),
					color = ui.PARCHMENT,
					size = UDim2.new(1, 0, 0, if props.isNarrow then 2 * LINE else LINE),
					alignY = if props.isNarrow then Enum.TextYAlignment.Top else nil,
					wrapped = props.isNarrow,
					order = 2,
				}),
				Progress = if item.count and def.target then progressBar(item.count, def.target, 3) else nil,
			},
		}),
		Side = column({
			position = UDim2.new(1, -(SIDE_WIDTH + GAP), 0, 0),
			size = UDim2.new(0, SIDE_WIDTH, 1, 0),
			children = {
				State = Parts.label({
					text = if isDone
						then Text.t("tree.feat.done")
						elseif item.state == "unknown" then ""
						else Text.t("tree.feat.pending"),
					font = ui.MONO_FONT,
					textSize = sizes.small,
					color = if isDone then ui.TEXT else ui.MUTED,
					size = UDim2.new(1, 0, 0, sizes.smallLine),
					alignX = Enum.TextXAlignment.Right,
					order = 1,
				}),
				Reward = Parts.label({
					text = Text.t("tree.feat.reward", { n = def.reward, currency = Text.t("currency.name") }),
					font = ui.MONO_FONT,
					color = if isDone then ui.PARCHMENT else ui.TEXT,
					size = UDim2.new(1, 0, 0, LINE),
					alignX = Enum.TextXAlignment.Right,
					order = 2,
				}),
				Badge = if def.badgeKey
					then Parts.label({
						text = Text.t("tree.feat.badge"),
						font = ui.MONO_FONT,
						textSize = sizes.small,
						color = ui.GOLD_OLD,
						size = UDim2.new(1, 0, 0, sizes.smallLine),
						alignX = Enum.TextXAlignment.Right,
						order = 3,
					})
					else nil,
			},
		}),
	})
end

function FeatPane.List(
	props: {
		rect: Parts.Rect,
		sizes: Parts.Sizes,
		items: { Items.FeatItem },
		-- What to say while there is no profile to read; nil once there is one.
		notLoaded: string?,
		scroll: any,
		onScroll: (ScrollingFrame) -> (),
		firstItemRef: any,
	}
)
	local rect, sizes = props.rect, props.sizes
	local isNarrow = rect.width < ONE_LINE_FROM
	local listTop = if props.notLoaded then NOTICE_HEIGHT + GAP else 0
	local listHeight = rect.height - listTop
	local rows: { [string]: any } = {
		Pad = React.createElement(ui.Pad, { amount = GAP / 2 }),
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local top = GAP / 2
	for index, item in ipairs(props.items) do
		local height = rowHeight(item, sizes, isNarrow)
		rows[`Feat_{item.def.id}`] = featRow({
			item = item,
			order = index,
			height = height,
			sizes = sizes,
			isNarrow = isNarrow,
			emblemVisible = Parts.inView(props.scroll, top, top + height, listHeight),
			ref = if index == 1 then props.firstItemRef else nil,
		})
		top += height + GAP
	end
	return React.createElement("Frame", {
		Position = Parts.position(rect),
		Size = Parts.size(rect),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Notice = if props.notLoaded
			then Parts.label({
				text = props.notLoaded,
				color = ui.PARCHMENT,
				size = UDim2.new(1, 0, 0, NOTICE_HEIGHT),
			})
			else nil,
		List = React.createElement("ScrollingFrame", {
			Position = UDim2.fromOffset(0, listTop),
			Size = UDim2.new(1, 0, 0, listHeight),
			BackgroundColor3 = ui.OBSIDIAN,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			Active = true,
			Selectable = false,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = SCROLLBAR,
			ScrollBarImageColor3 = ui.BRONZE,
			CanvasSize = UDim2.fromOffset(0, top - GAP / 2),
			ZIndex = 5,
			[React.Change.CanvasPosition] = props.onScroll,
		}, rows),
	})
end

return FeatPane
