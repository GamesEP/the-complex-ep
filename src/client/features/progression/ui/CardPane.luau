--!strict
--[[
	The tabs that are a grid of cards: the abilities and the perks, which are pressed to select them, and
	the Hazañas, which are only read and so take the whole width.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local Items = require(script.Parent.Items)
local useKeptScroll = require(script.Parent.useKeptScroll)

local Theme = Kit.Theme

local CardPane = {}

-- A Hazaña's focus ring is ours, so Roblox is given nothing to draw.
local NO_SELECTION_IMAGE = Instance.new("Frame")
NO_SELECTION_IMAGE.BackgroundTransparency = 1

local function columnsOf(metrics: any): number
	return if metrics.compact and metrics.room.X < metrics.room.Y then 1 else 2
end

-- The cards in lines, as tall as all of them: `place(index)` is where each goes.
local function Grid(props: { count: number, columns: number, rowHeight: number, children: any? })
	local lines = math.ceil(props.count / props.columns)
	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, lines * props.rowHeight + (lines - 1) * Theme.SPACE.S),
		BackgroundTransparency = 1,
		ZIndex = Kit.useLayer(),
	}, props.children)
end

local function place(index: number, columns: number, rowHeight: number): (UDim2, UDim2)
	local gap = Theme.SPACE.S
	local column, line = (index - 1) % columns, (index - 1) // columns
	local spare = gap * (columns - 1) / columns
	return UDim2.new(column / columns, column * (gap - spare), 0, line * (rowHeight + gap)),
		UDim2.new(1 / columns, -spare, 0, rowHeight)
end

-- `focusId` is what the gamepad's focus starts on, and `startAt` how far down the list does: both where
-- the player left them on their way to the detail of a compact screen.
function CardPane.Goods(props: {
	items: { Items.Item },
	selected: string?,
	focusId: string?,
	focusRef: any?,
	startAt: number,
	size: UDim2,
	onSelect: (id: string, scroll: number) -> (),
})
	local metrics = Scaled.useLayout()
	local scrollRef, scrollNow = useKeptScroll(props.startAt)
	local onSelect = props.onSelect
	local select = React.useCallback(function(id: string)
		onSelect(id, scrollNow())
	end, { onSelect, scrollNow } :: { any })
	local columns = columnsOf(metrics)
	local height = Kit.cardHeight(metrics.compact)
	local focused = 1
	for index, item in ipairs(props.items) do
		if item.id == props.focusId then
			focused = index
		end
	end

	local cards: { [string]: any } = {}
	for index, item in ipairs(props.items) do
		local position, size = place(index, columns, height)
		cards[item.id] = React.createElement(Kit.Card, {
			name = `Item_{item.id}`,
			id = item.id,
			icon = item.emblem,
			eyebrow = Items.WORDS[item.state],
			title = item.title,
			body = item.effect,
			tone = item.tone,
			corner = Items.price(item),
			isSelected = item.id == props.selected,
			onActivated = select,
			buttonRef = if index == focused then props.focusRef else nil,
			position = position,
			size = size,
		})
	end
	return React.createElement(Kit.List, {
		name = "ListPane",
		size = props.size,
		scrollRef = scrollRef,
		status = if #props.items == 0 then { text = Text.t("tree.list.empty") } else nil,
	}, {
		Grid = React.createElement(Grid, { count = #props.items, columns = columns, rowHeight = height }, cards),
	})
end

local function featWords(item: Items.FeatItem): string
	local words: { string } = {}
	if item.state ~= "unknown" then
		table.insert(words, Text.t(if item.state == "owned" then "tree.feat.done" else "tree.feat.pending"))
	end
	if item.count and item.def.target then
		table.insert(words, `{item.count}/{item.def.target}`)
	end
	if item.def.badgeKey then
		table.insert(words, Text.t("tree.feat.badge"))
	end
	return if #words == 0 then Items.WORDS.unknown else table.concat(words, " · ")
end

-- There is nothing to press in it, but it takes the gamepad's focus: that is how the list scrolls.
local function FeatCard(props: { item: Items.FeatItem, position: UDim2, size: UDim2, focusRef: any? })
	local metrics = Scaled.useLayout()
	local isGamepad = Scaled.useInput().mode == "gamepad"
	local isFocused, setFocused = React.useState(false)
	local item = props.item
	local def = item.def
	local isDone = item.state == "owned"
	local icon = if metrics.compact then Theme.ICON.BUTTON else Theme.ICON.CARD
	local beside = Theme.SPACE.S + icon + Theme.SPACE.M
	return React.createElement("Frame", {
		Name = `Feat_{def.id}`,
		ref = props.focusRef,
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		Selectable = true,
		SelectionImageObject = NO_SELECTION_IMAGE,
		ZIndex = Kit.useLayer(),
		[React.Event.SelectionGained] = function()
			setFocused(true)
		end,
		[React.Event.SelectionLost] = function()
			setFocused(false)
		end,
	}, {
		Card = React.createElement(Kit.Card, {
			icon = item.emblem,
			eyebrow = featWords(item),
			title = Text.t(`feat.{def.id}.title`),
			body = Text.t(`feat.{def.id}.ask`, { n = def.target or Config.PARTY_MAX_PLAYERS }),
			tone = if isDone then Theme.VITAL else nil,
			corner = React.createElement(Kit.Currency, { amount = `+{Text.number(def.reward)}`, isOff = isDone }),
			footer = if item.count and def.target
				then React.createElement(Kit.Bar, {
					name = `Progress_{def.id}`,
					value = item.count / def.target,
					tone = if isDone then Theme.VITAL else Theme.EMBER,
					size = UDim2.new(1, -(beside + Theme.SPACE.S), 0, Theme.BAR.METER),
				})
				else nil,
			size = UDim2.fromScale(1, 1),
		}),
		Focus = if isFocused and isGamepad then React.createElement(Kit.FocusRing, { zIndex = 4 }) else nil,
	})
end

function CardPane.Feats(props: { items: { Items.FeatItem }, focusRef: any? })
	local columns = columnsOf(Scaled.useLayout())
	-- The same on a phone, where a counted one still needs its bar under the words.
	local height = Theme.CARD_HEIGHT
	local cards: { [string]: any } = {}
	for index, item in ipairs(props.items) do
		local position, size = place(index, columns, height)
		cards[item.def.id] = React.createElement(FeatCard, {
			item = item,
			position = position,
			size = size,
			focusRef = if index == 1 then props.focusRef else nil,
		})
	end
	return React.createElement(Kit.List, {
		name = "FeatPane",
		status = if #props.items == 0 then { text = Text.t("tree.list.empty") } else nil,
	}, {
		Grid = React.createElement(Grid, { count = #props.items, columns = columns, rowHeight = height }, cards),
	})
end

return CardPane
