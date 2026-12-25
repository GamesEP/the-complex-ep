--!strict
--[[
	The blessings and the products (plans/gdd/ui.md, Bendiciones): who fills each of the group's two
	slots, what the player owns, and what is for sale. Pressing a blessing prepares a charge; the button
	beside it opens Roblox's window. Hook-free: `BlessingChoice` decides what each part says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Products = require(Client.core.Products)
local SoundPlayer = require(Client.core.SoundPlayer)
local ui = require(Client.ui.theme.Widgets)

local BlessingChoice = require(script.Parent.Parent.Parent.stores.BlessingChoice)
local ProductPurchase = require(script.Parent.Parent.Parent.stores.ProductPurchase)
local Iron = require(script.Parent.Iron)

local GAP = 8
local CELL_GAP = 6
local CELL_PAD = 6
local TITLE_HEIGHT = 18
local TEXT_X = 10 + ui.CHECK_SIZE + 10
local BUY_WIDTH = 108
local OWNED_WIDTH = 60
local SLOT_HEIGHT = 24
-- What the longest line of each kind takes, in units of its text size.
local LONGEST_BLESSING = 24
local LONGEST_LINE = 24
-- Two columns of blessings, and the two slots side by side, from these widths on.
local TWO_COLUMNS = 660
local SLOTS_IN_A_ROW = 440

type Sizes = {
	pad: number,
	-- The two sizes of text, and the height of what is pressed at least.
	title: number,
	small: number,
	press: number,
	inner: number,
	columns: number,
	cellWidth: number,
	cellHeight: number,
}

local function linesOf(length: number, width: number, textSize: number): number
	return if width >= length * textSize then 1 else 2
end

local function sizesOf(width: number, compact: boolean, touch: boolean): Sizes
	local large = compact or touch
	local pad = if compact then 10 else 12
	local inner = width - 2 * pad
	local small = if large then 14 else 12
	local press = if touch then 60 else 44
	local columns = if inner >= TWO_COLUMNS then 2 else 1
	local cellWidth = math.floor((inner - CELL_GAP * (columns - 1)) / columns)
	local lines = linesOf(LONGEST_BLESSING, cellWidth - BUY_WIDTH - CELL_GAP - TEXT_X - 8, small)
	return {
		pad = pad,
		title = if large then 16 else 15,
		small = small,
		press = press,
		inner = inner,
		columns = columns,
		cellWidth = cellWidth,
		cellHeight = math.max(press, 2 * CELL_PAD + TITLE_HEIGHT + lines * (small + 3)),
	}
end

-- Yields while Roblox's window is open.
local function buy(row: BlessingChoice.Row)
	local purchase = ProductPurchase.begin(row.id, row.held)
	if not purchase then
		return
	end
	SoundPlayer.play("uiClick")
	local isAccepted = Products.prompt(row.id)
	ProductPurchase.finish(purchase, isAccepted)
	if isAccepted then
		task.delay(ProductPurchase.LATE_SECONDS, ProductPurchase.expire, purchase)
	end
end

local function label(props: {
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3,
	position: UDim2?,
	size: UDim2,
	alignX: Enum.TextXAlignment?,
	wrapped: boolean?,
})
	return React.createElement("TextLabel", {
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		Font = props.font,
		TextSize = props.textSize,
		TextColor3 = props.color,
		TextXAlignment = props.alignX or Enum.TextXAlignment.Left,
		TextYAlignment = if props.wrapped then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center,
		TextWrapped = props.wrapped == true,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = props.text,
		ZIndex = 7,
	})
end

type Hover = { hoveredKey: string?, onHover: (string?) -> () }

-- What lights a button up: the mouse over it, or the gamepad's focus.
local function hoverEvents(name: string, hover: Hover): { [any]: any }
	local function enter()
		hover.onHover(name)
	end
	local function leave()
		if hover.hoveredKey == name then
			hover.onHover(nil)
		end
	end
	return {
		[React.Event.MouseEnter] = enter,
		[React.Event.MouseLeave] = leave,
		[React.Event.SelectionGained] = enter,
		[React.Event.SelectionLost] = leave,
	}
end

-- One that opens nothing keeps the gamepad's focus and ignores the press; its label says why.
local function buyButton(row: BlessingChoice.Row, offer: BlessingChoice.Buy, sizes: Sizes, hover: Hover)
	local name = `buy_{row.id}`
	local hot = offer.isOffer and hover.hoveredKey == name
	local props: { [any]: any } = hoverEvents(name, hover)
	props.Name = name
	props.AnchorPoint = Vector2.new(1, 0)
	props.Position = UDim2.fromScale(1, 0)
	props.Size = UDim2.new(0, BUY_WIDTH, 1, 0)
	props.BackgroundColor3 = if hot then ui.STEEL_TOP else ui.STEEL
	props.BackgroundTransparency = if offer.isOffer then 0 else 0.35
	props.BorderSizePixel = 0
	props.AutoButtonColor = false
	props.Font = ui.DISPLAY_FONT
	props.TextSize = sizes.small
	props.TextColor3 = if hot then ui.EMBER_CORE elseif offer.isOffer then ui.TEXT else ui.MUTED
	props.Text = offer.label
	props.ZIndex = 5
	props[React.Event.Activated] = function()
		if offer.isOffer then
			buy(row)
		end
	end
	return React.createElement("TextButton", props, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, {
			color = if hot then ui.EMBER_CORE elseif offer.isOffer then ui.GOLD_OLD else ui.IRON_LIGHT,
			thickness = 1.4,
		}),
	})
end

-- The left part of a row: the product, and the button that prepares it when there is a charge.
local function rowBody(row: BlessingChoice.Row, sizes: Sizes, hover: Hover)
	local arm = row.arm
	local name = `arm_{row.id}`
	local isArmed = arm ~= nil and arm.isArmed
	local hot = arm ~= nil and hover.hoveredKey == name
	local textX = if Config.BLESSINGS[row.id] then TEXT_X else 10
	local props: { [any]: any } = if arm then hoverEvents(name, hover) else {}
	props.Name = name
	props.Size = UDim2.new(1, if row.buy then -(BUY_WIDTH + CELL_GAP) else 0, 1, 0)
	props.BackgroundColor3 = if isArmed then ui.BRONZE_DARK elseif hot then ui.STEEL_TOP else ui.STONE_SLOT
	props.BorderSizePixel = 0
	props.ZIndex = 5
	if arm then
		props.AutoButtonColor = false
		props.Text = ""
		props[React.Event.Activated] = function()
			SoundPlayer.play("uiClick")
			Remotes.ArmBlessing:FireServer(arm.slot, arm.id)
		end
	end
	return React.createElement(if arm then "TextButton" else "Frame", props, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, {
			color = if isArmed then ui.EMBER_CORE elseif hot then ui.GOLD_OLD else ui.BRONZE_DARK,
			thickness = if isArmed then 2 else 1.4,
		}),
		Box = if arm then React.createElement(ui.CheckBox, { on = isArmed, zIndex = 6 }) else nil,
		Title = label({
			text = row.title,
			font = ui.DISPLAY_FONT,
			textSize = sizes.title,
			color = if isArmed then ui.EMBER_CORE else ui.TEXT,
			position = UDim2.fromOffset(textX, CELL_PAD),
			size = UDim2.new(1, -(textX + (if row.owned then OWNED_WIDTH + 6 else 0) + 8), 0, TITLE_HEIGHT),
		}),
		Owned = if row.owned
			then label({
				text = row.owned,
				font = ui.MONO_FONT,
				textSize = sizes.small,
				color = ui.EMBER_CORE,
				position = UDim2.new(1, -(OWNED_WIDTH + 8), 0, CELL_PAD),
				size = UDim2.fromOffset(OWNED_WIDTH, TITLE_HEIGHT),
				alignX = Enum.TextXAlignment.Right,
			})
			else nil,
		Detail = label({
			text = table.concat(row.detail, "\n"),
			font = ui.BODY_FONT,
			textSize = sizes.small,
			color = ui.PARCHMENT,
			position = UDim2.fromOffset(textX, CELL_PAD + TITLE_HEIGHT + 1),
			size = UDim2.new(1, -(textX + 8), 1, -(CELL_PAD + TITLE_HEIGHT + 1)),
			wrapped = true,
		}),
	})
end

local function productRow(row: BlessingChoice.Row, order: number, size: UDim2?, sizes: Sizes, hover: Hover)
	return React.createElement("Frame", {
		LayoutOrder = order,
		Size = size,
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, {
		Body = rowBody(row, sizes, hover),
		Buy = if row.buy then buyButton(row, row.buy, sizes, hover) else nil,
	})
end

-- The blessings in a grid, and what is not one below, across the whole panel.
local function productRows(view: BlessingChoice.View, sizes: Sizes, hover: Hover): { [string]: any }
	local grid: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.fromOffset(sizes.cellWidth, sizes.cellHeight),
			CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP),
			FillDirectionMaxCells = sizes.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local children: { [string]: any } = {}
	local count = 0
	for index, row in ipairs(view.rows) do
		if Config.BLESSINGS[row.id] then
			count += 1
			grid[`Product_{row.id}`] = productRow(row, index, nil, sizes, hover)
		else
			local width = sizes.inner - (if row.buy then BUY_WIDTH + CELL_GAP else 0) - 18
			local lines = #row.detail * linesOf(LONGEST_LINE, width, sizes.small)
			local height = math.max(sizes.press, 2 * CELL_PAD + TITLE_HEIGHT + lines * (sizes.small + 3))
			children[`Product_{row.id}`] = productRow(row, 10 + index, UDim2.new(1, 0, 0, height), sizes, hover)
		end
	end
	if count > 0 then
		local lines = math.ceil(count / sizes.columns)
		children.Blessings = React.createElement("Frame", {
			LayoutOrder = 10,
			Size = UDim2.new(1, 0, 0, lines * sizes.cellHeight + (lines - 1) * CELL_GAP),
			BackgroundTransparency = 1,
			ZIndex = 4,
		}, grid)
	end
	return children
end

-- Whose blessing each slot of the group has.
local function slotsRow(view: BlessingChoice.View, sizes: Sizes)
	local isRow = sizes.inner >= SLOTS_IN_A_ROW
	local children: { [string]: any } = {}
	for index, slot in ipairs(view.slots) do
		children[`Slot_{index}`] = React.createElement("Frame", {
			Position = if isRow
				then UDim2.new((index - 1) / #view.slots, 0, 0, 0)
				else UDim2.fromOffset(0, (index - 1) * SLOT_HEIGHT),
			Size = UDim2.new(if isRow then 1 / #view.slots else 1, 0, 0, SLOT_HEIGHT),
			BackgroundTransparency = 1,
			ZIndex = 5,
		}, {
			Title = label({
				text = slot.title,
				font = ui.MONO_FONT,
				textSize = sizes.small,
				color = ui.MUTED,
				size = UDim2.new(0, 72, 1, 0),
			}),
			Text = label({
				text = slot.text,
				font = ui.TITLE_FONT,
				textSize = sizes.small,
				color = if slot.isFilled then ui.EMBER_CORE else ui.MUTED,
				position = UDim2.fromOffset(76, 0),
				size = UDim2.new(1, -80, 1, 0),
			}),
		})
	end
	return React.createElement("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, SLOT_HEIGHT * (if isRow then 1 else #view.slots)),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, children)
end

-- Beside the squad the panel covers the list of players, and this row gives it back.
local function headerRow(hover: Hover, onBack: () -> ())
	return React.createElement("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Title = label({
			text = Text.t("hub.tab.blessings"),
			font = ui.DISPLAY_FONT,
			textSize = 19,
			color = ui.GOLD_OLD,
			size = UDim2.new(1, -92, 1, 0),
		}),
		Back = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(84, 28),
			BackgroundTransparency = 1,
			ZIndex = 5,
		}, {
			Button = React.createElement(Iron.SmallButton, {
				order = 1,
				hoverId = "blessings_back",
				width = 84,
				height = 28,
				text = Text.t("hub.tab.roster"),
				rimColor = ui.BRONZE,
				textColor = ui.PARCHMENT,
				hovered = hover.hoveredKey == "blessings_back",
				onHover = hover.onHover,
				onActivated = onBack,
			}),
		}),
	})
end

export type Props = {
	layoutOrder: number,
	width: number,
	compact: boolean,
	touch: boolean,
	view: BlessingChoice.View,
	hoveredKey: string?,
	onHover: (string?) -> (),
	-- Only where the panel takes the place of the player list.
	onBack: (() -> ())?,
}

local function BlessingsPanel(props: Props)
	local view = props.view
	local sizes = sizesOf(props.width, props.compact, props.touch)
	local hover: Hover = { hoveredKey = props.hoveredKey, onHover = props.onHover }
	local children = productRows(view, sizes, hover)
	children.Pad = React.createElement(ui.Pad, { amount = sizes.pad })
	children.Stack = React.createElement("UIListLayout", {
		Padding = UDim.new(0, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	children.Header = if props.onBack then headerRow(hover, props.onBack) else nil
	children.Slots = slotsRow(view, sizes)
	children.Status = React.createElement("TextLabel", {
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, sizes.small + 4),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = ui.TITLE_FONT,
		TextSize = sizes.small,
		TextColor3 = ui.MUTED,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = view.status,
		ZIndex = 6,
	})
	return React.createElement("Frame", {
		Name = "BlessingsPanel",
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(0, props.width, 1, 0),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 3,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = ui.IRON_DARK, thickness = 1.4 }),
		Body = React.createElement("ScrollingFrame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = true,
			Selectable = false,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = ui.BRONZE,
			CanvasSize = UDim2.fromScale(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ZIndex = 4,
		}, children),
	})
end

return BlessingsPanel
