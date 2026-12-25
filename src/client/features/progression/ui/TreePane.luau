--!strict
-- The branch selector and the chosen branch, drawn left to right: 1, 2, the A path above the B
-- path, and the top (plans/gdd/unlocks.md). Hook-free: the root owns every hook.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local Progression = require(Shared.features.progression.Progression)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local Items = require(script.Parent.Items)
local Parts = require(script.Parent.Parts)

local TreePane = {}

local COLUMNS = 5
-- Lane 0 runs through the middle, -1 is the A path and 1 the B path.
local PLACES = {
	["1"] = { column = 1, lane = 0 },
	["2"] = { column = 2, lane = 0 },
	a1 = { column = 3, lane = -1 },
	a2 = { column = 4, lane = -1 },
	b1 = { column = 3, lane = 1 },
	b2 = { column = 4, lane = 1 },
	top = { column = 5, lane = 0 },
} :: { [string]: { column: number, lane: number } }

local NODE = 48
local TILE_PAD = 4
local TITLE_HEIGHT = 38
local LINE = 3
local SCROLLBAR = 4

type Point = { x: number, y: number }

type Grid = {
	columnWidth: number,
	tileHeight: number,
	showsTitle: boolean,
	contentHeight: number,
	-- Tops of the three lanes, by lane.
	laneTop: { [number]: number },
}

-- A tile shows its title only where two lanes of such tiles fit; the detail pane always has it.
local function gridOf(sizes: Parts.Sizes, rect: Parts.Rect): Grid
	local bare = 2 * TILE_PAD + NODE + 2 * sizes.smallLine
	local titled = bare + TITLE_HEIGHT
	local showsTitle = 2 * titled + Parts.TOUCH_GAP <= rect.height
	local tileHeight = if showsTitle then titled else bare
	local spare = rect.height - 2 * tileHeight
	local laneGap = math.clamp(math.floor(spare / 3), Parts.TOUCH_GAP, 32)
	local used = 2 * tileHeight + laneGap
	local contentHeight = math.max(rect.height, used)
	local top = math.floor((contentHeight - used) / 2)
	return {
		columnWidth = (rect.width - 2 * SCROLLBAR) / COLUMNS,
		tileHeight = tileHeight,
		showsTitle = showsTitle,
		contentHeight = contentHeight,
		laneTop = {
			[-1] = top,
			[0] = top + (tileHeight + laneGap) / 2,
			[1] = top + tileHeight + laneGap,
		},
	}
end

local function nodeCentre(grid: Grid, slot: string): Point
	local place = PLACES[slot]
	return {
		x = SCROLLBAR + (place.column - 0.5) * grid.columnWidth,
		y = grid.laneTop[place.lane] + TILE_PAD + NODE / 2,
	}
end

local function line(from: Point, to: Point, lit: boolean)
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((from.x + to.x) / 2, (from.y + to.y) / 2),
		Size = UDim2.fromOffset(math.abs(to.x - from.x) + LINE, math.abs(to.y - from.y) + LINE),
		BackgroundColor3 = if lit then ui.BRONZE else ui.IRON_DARK,
		BorderSizePixel = 0,
		-- Two connectors share the stretch before a fork, and the lit one is the one to see.
		ZIndex = if lit then 6 else 5,
	})
end

local function addConnector(children: { [string]: any }, name: string, from: Point, to: Point, lit: boolean)
	if from.y == to.y then
		children[name] = line(from, to, lit)
		return
	end
	local middle = (from.x + to.x) / 2
	children[`{name}_Out`] = line(from, { x = middle, y = from.y }, lit)
	children[`{name}_Turn`] = line({ x = middle, y = from.y }, { x = middle, y = to.y }, lit)
	children[`{name}_In`] = line({ x = middle, y = to.y }, to, lit)
end

local function nodeSeal(item: Items.Item, pulse: any, visible: any)
	local look = Items.LOOKS[item.state]
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TILE_PAD),
		Size = UDim2.fromOffset(NODE, NODE),
		BackgroundColor3 = ui.STEEL,
		BorderSizePixel = 0,
		ZIndex = 8,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER_ROUND }),
		Ring = React.createElement(ui.Outline, {
			color = look.ring,
			thickness = ui.ACTUATOR_STROKE,
			transparency = 0,
		}),
		Halo = if item.state == "affordable"
			then React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, 8, 1, 8),
				BackgroundTransparency = 1,
				ZIndex = 8,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER_ROUND }),
				Ring = React.createElement(ui.Outline, { color = look.ring, transparency = pulse }),
			})
			else nil,
		Emblem = Parts.emblem({
			item = item,
			diameter = NODE - 6,
			position = UDim2.fromScale(0.5, 0.5),
			visible = visible,
		}),
	})
end

local function nodeTile(props: {
	item: Items.Item,
	grid: Grid,
	centre: Point,
	sizes: Parts.Sizes,
	selected: boolean,
	pulse: any,
	emblemVisible: any,
	order: number,
	ref: any?,
	onSelect: (string) -> (),
})
	local item = props.item
	local grid = props.grid
	local sizes = props.sizes
	local look = Items.LOOKS[item.state]
	local price = Items.priceText(item)
	local captionY = TILE_PAD + NODE + (if grid.showsTitle then TITLE_HEIGHT else 0)
	return React.createElement("TextButton", {
		ref = props.ref,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(props.centre.x, props.centre.y - NODE / 2 - TILE_PAD),
		Size = UDim2.fromOffset(grid.columnWidth - Parts.TOUCH_GAP, grid.tileHeight),
		BackgroundColor3 = ui.STONE_SLOT,
		BackgroundTransparency = if props.selected then 0.1 else 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		SelectionOrder = props.order,
		Text = "",
		ZIndex = 7,
		[React.Event.Activated] = function()
			props.onSelect(item.id)
		end,
	}, {
		Corner = React.createElement(ui.Round),
		Edge = if props.selected
			then React.createElement(ui.Outline, { color = ui.HAZARD, thickness = 2, transparency = 0 })
			else nil,
		Seal = nodeSeal(item, props.pulse, props.emblemVisible),
		Title = if grid.showsTitle
			then Parts.label({
				text = item.title,
				font = ui.TITLE_FONT,
				color = if item.state == "locked" then ui.MUTED else ui.TEXT,
				position = UDim2.fromOffset(0, TILE_PAD + NODE + 2),
				size = UDim2.new(1, 0, 0, TITLE_HEIGHT - 2),
				alignX = Enum.TextXAlignment.Center,
				alignY = Enum.TextYAlignment.Top,
				wrapped = true,
			})
			else nil,
		State = Parts.label({
			text = look.word,
			font = ui.MONO_FONT,
			textSize = sizes.small,
			color = look.wordColor,
			position = UDim2.fromOffset(0, captionY),
			size = UDim2.new(1, 0, 0, sizes.smallLine),
			alignX = Enum.TextXAlignment.Center,
		}),
		Price = if price
			then Parts.label({
				text = price,
				font = ui.MONO_FONT,
				color = Items.priceColor(item),
				outlined = true,
				position = UDim2.fromOffset(0, captionY + sizes.smallLine),
				size = UDim2.new(1, 0, 0, sizes.smallLine),
				alignX = Enum.TextXAlignment.Center,
			})
			else nil,
	})
end

function TreePane.Tree(props: {
	rect: Parts.Rect,
	sizes: Parts.Sizes,
	branchId: string,
	items: { Items.Item },
	selected: string?,
	pulse: any,
	scroll: any,
	onScroll: (ScrollingFrame) -> (),
	firstItemRef: any,
	onSelect: (string) -> (),
})
	local rect = props.rect
	local grid = gridOf(props.sizes, rect)
	local overflows = grid.contentHeight > rect.height

	local itemById: { [string]: Items.Item } = {}
	for _, item in ipairs(props.items) do
		itemById[item.id] = item
	end
	local centres: { [string]: Point } = {}
	for _, def in ipairs(Config.TREE_NODES) do
		if def.branch == props.branchId then
			centres[def.id] = nodeCentre(grid, def.slot)
		end
	end

	-- Keyed by slot, not id: the first node stays the same button, focus included, when the branch
	-- changes.
	local children: { [string]: any } = {}
	for _, def in ipairs(Config.TREE_NODES) do
		local item = itemById[def.id]
		local centre = centres[def.id]
		if not item or not centre then
			continue
		end
		for _, required in ipairs(def.requiresAny) do
			local from = centres[required]
			if from then
				local lit = Items.isOwned(item) and Items.isOwned(itemById[required])
				addConnector(children, `Line_{required}_{def.slot}`, from, centre, lit)
			end
		end
		children[`Node_{def.slot}`] = nodeTile({
			item = item,
			grid = grid,
			centre = centre,
			sizes = props.sizes,
			selected = props.selected == item.id,
			pulse = props.pulse,
			emblemVisible = if overflows
				then Parts.inView(props.scroll, centre.y - NODE / 2, centre.y + NODE / 2, rect.height)
				else true,
			order = PLACES[def.slot].column,
			ref = if def.slot == "1" then props.firstItemRef else nil,
			onSelect = props.onSelect,
		})
	end

	return React.createElement("ScrollingFrame", {
		Position = Parts.position(rect),
		Size = Parts.size(rect),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Active = true,
		Selectable = false,
		ScrollingEnabled = overflows,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = SCROLLBAR,
		ScrollBarImageColor3 = ui.BRONZE,
		CanvasSize = UDim2.fromOffset(0, if overflows then grid.contentHeight else 0),
		ZIndex = 4,
		[React.Change.CanvasPosition] = props.onScroll,
	}, children)
end

local function ownedCount(branchId: string, profile: Progression.Profile?): string
	local total = 0
	local owned = 0
	for _, def in ipairs(Config.TREE_NODES) do
		if def.branch == branchId then
			total += 1
			if profile and profile.nodes[def.id] then
				owned += 1
			end
		end
	end
	return `{if profile then tostring(owned) else "—"}/{total}`
end

function TreePane.Branches(props: {
	rect: Parts.Rect,
	columns: number,
	sizes: Parts.Sizes,
	branchId: string,
	profile: Progression.Profile?,
	onSelect: (string) -> (),
})
	local sizes = props.sizes
	local gap = Parts.TOUCH_GAP
	local children: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.fromOffset(
				math.floor((props.rect.width - gap * (props.columns - 1)) / props.columns),
				sizes.row
			),
			CellPadding = UDim2.fromOffset(gap, gap),
			FillDirectionMaxCells = props.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, branch in ipairs(Config.TREE_BRANCHES) do
		local active = branch.id == props.branchId
		children[`Branch_{branch.id}`] = React.createElement("TextButton", {
			LayoutOrder = index,
			BackgroundColor3 = if active then ui.BRONZE_DARK else ui.STONE_SLOT,
			BorderSizePixel = 0,
			Text = "",
			ZIndex = 6,
			[React.Event.Activated] = function()
				props.onSelect(branch.id)
			end,
		}, {
			Corner = React.createElement(ui.Round),
			Edge = React.createElement(ui.Outline, { color = if active then ui.HAZARD else ui.IRON_LIGHT }),
			Name = Parts.label({
				text = Text.t(`branch.{branch.id}.name`),
				font = ui.MONO_FONT,
				textSize = sizes.small,
				color = if active then ui.TEXT else ui.PARCHMENT,
				anchorPoint = Vector2.new(0, 1),
				position = UDim2.fromScale(0, 0.5),
				size = UDim2.new(1, 0, 0, sizes.smallLine),
				alignX = Enum.TextXAlignment.Center,
			}),
			Count = Parts.label({
				text = ownedCount(branch.id, props.profile),
				font = ui.MONO_FONT,
				textSize = sizes.small,
				color = if active then ui.TEXT else ui.MUTED,
				position = UDim2.fromScale(0, 0.5),
				size = UDim2.new(1, 0, 0, sizes.smallLine),
				alignX = Enum.TextXAlignment.Center,
			}),
		})
	end
	return React.createElement("Frame", {
		Position = Parts.position(props.rect),
		Size = Parts.size(props.rect),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, children)
end

return TreePane
