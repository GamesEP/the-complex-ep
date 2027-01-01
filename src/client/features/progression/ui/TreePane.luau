--!strict
--[[
	One branch of the tree, drawn left to right: 1, 2, the A path above the B path, and the top
	(plans/gdd/unlocks.md). Each node has its name under it, and then a check, a lock or its price.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local Items = require(script.Parent.Items)
local useKeptScroll = require(script.Parent.useKeptScroll)

local Theme = Kit.Theme

local COLUMNS = 5
local LANES = 2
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

-- How the gamepad's focus walks it. At the fork there are two nodes as near as each other, so the way
-- is said and not guessed: right takes the A path, down the B path. The rest is Roblox's own.
local LINKS: { { from: string, property: string, to: string } } = {
	{ from = "1", property = "NextSelectionRight", to = "2" },
	{ from = "2", property = "NextSelectionLeft", to = "1" },
	{ from = "2", property = "NextSelectionRight", to = "a1" },
	{ from = "2", property = "NextSelectionDown", to = "b1" },
	{ from = "a1", property = "NextSelectionLeft", to = "2" },
	{ from = "a1", property = "NextSelectionRight", to = "a2" },
	{ from = "a1", property = "NextSelectionDown", to = "b1" },
	{ from = "b1", property = "NextSelectionLeft", to = "2" },
	{ from = "b1", property = "NextSelectionRight", to = "b2" },
	{ from = "b1", property = "NextSelectionUp", to = "a1" },
	{ from = "a2", property = "NextSelectionLeft", to = "a1" },
	{ from = "a2", property = "NextSelectionRight", to = "top" },
	{ from = "a2", property = "NextSelectionDown", to = "b2" },
	{ from = "b2", property = "NextSelectionLeft", to = "b1" },
	{ from = "b2", property = "NextSelectionRight", to = "top" },
	{ from = "b2", property = "NextSelectionUp", to = "a2" },
	{ from = "top", property = "NextSelectionLeft", to = "a2" },
}

local NODE_STATES = {
	free = "owned",
	owned = "owned",
	affordable = "affordable",
	poor = "short",
	locked = "locked",
	unknown = "locked",
} :: { [string]: Kit.NodeState }

type Grid = {
	columnWidth: number,
	height: number,
	-- How many lines a name may take.
	names: number,
	tile: number,
	line: number,
}

-- From a disc to its name: clear of the notch that hangs from the selected one.
local UNDER = Theme.SPACE.S

-- A name takes two lines where two lanes of such nodes fit with air between them, and one where they do
-- not. Where that is still too tall, the pane scrolls.
local function gridOf(metrics: any, room: Vector2): Grid
	local line = Kit.textLine("BODY", metrics)
	local names = 2
	local function tileOf(): number
		return Theme.ICON.ACTUATOR + UNDER + (names + 1) * line
	end
	local function needed(): number
		return LANES * (tileOf() + Theme.SPACE.M)
	end
	if needed() > room.Y then
		names = 1
	end
	return {
		columnWidth = room.X / COLUMNS,
		height = math.max(room.Y, needed()),
		names = names,
		tile = tileOf(),
		line = line,
	}
end

local function discAt(grid: Grid, slot: string): Vector2
	local spot = PLACES[slot]
	return Vector2.new(
		(spot.column - 0.5) * grid.columnWidth,
		(2 + spot.lane) / 4 * grid.height - grid.tile / 2 + Theme.ICON.ACTUATOR / 2
	)
end

local function addConnector(children: { [string]: any }, name: string, from: Vector2, to: Vector2, lit: boolean)
	local function piece(suffix: string, a: Vector2, b: Vector2)
		children[name .. suffix] = React.createElement(Kit.Connector, {
			from = a,
			to = b,
			isOwned = lit,
			-- Two connectors share the stretch before a fork, and the lit one is the one to see.
			zIndex = if lit then 1 else 0,
		})
	end
	if from.Y == to.Y then
		piece("", from, to)
		return
	end
	local middle = (from.X + to.X) / 2
	piece("_Out", from, Vector2.new(middle, from.Y))
	piece("_Turn", Vector2.new(middle, from.Y), Vector2.new(middle, to.Y))
	piece("_In", Vector2.new(middle, to.Y), to)
end

-- What it is at a glance, without reading its ring: a check, a lock, or what it costs.
local function mark(item: Items.Item): any
	if Items.isOwned(item) then
		return React.createElement(Kit.Emblem, { id = "check", size = Theme.ICON.GLYPH_S, layoutOrder = 2 })
	elseif item.state == "locked" then
		return React.createElement(
			Kit.Emblem,
			{ id = "lock", size = Theme.ICON.GLYPH_S, isOff = true, layoutOrder = 2 }
		)
	end
	return React.cloneElement(Items.price(item), { layoutOrder = 2 })
end

local function words(item: Items.Item, grid: Grid, disc: Vector2): any
	local isDim = item.state == "locked" or item.state == "unknown"
	local isOneLine = grid.names == 1
	return React.createElement(Kit.Stack, {
		name = `Words_{item.id}`,
		gap = 0,
		horizontal = Enum.HorizontalAlignment.Center,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.fromOffset(disc.X, disc.Y + Theme.ICON.ACTUATOR / 2 + UNDER),
		size = UDim2.fromOffset(grid.columnWidth - Theme.SPACE.S, (grid.names + 1) * grid.line),
		zIndex = 2,
	}, {
		Name = React.createElement(Kit.Text, {
			role = "BODY",
			text = item.title,
			color = if isDim then Theme.MUTED else Theme.TEXT,
			alignment = Enum.TextXAlignment.Center,
			isTruncated = isOneLine,
			size = if isOneLine then nil else UDim2.fromScale(1, 0),
			automaticSize = if isOneLine then nil else Enum.AutomaticSize.Y,
			layoutOrder = 1,
		}),
		Mark = mark(item),
	})
end

-- The words press too, under the node's own button, which has the focus and how a press looks.
local function Tile(props: { id: string, position: UDim2, size: UDim2, onSelect: (id: string) -> () })
	return React.createElement("TextButton", {
		Name = `Tile_{props.id}`,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = props.position,
		Size = props.size,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		-- Over the lines, and under the node and its words.
		ZIndex = Kit.useLayer(1),
		[React.Event.Activated] = function()
			SoundPlayer.play("uiClick")
			props.onSelect(props.id)
		end,
	})
end

type Props = {
	branchId: string,
	items: { Items.Item },
	selected: string?,
	-- What the gamepad's focus starts on; the first node without one.
	focusId: string?,
	focusRef: any?,
	-- How far down it starts, where it scrolls.
	startAt: number,
	size: UDim2,
	position: UDim2?,
	-- The pane, in design units.
	room: Vector2,
	onSelect: (id: string, scroll: number) -> (),
}

return function(props: Props)
	local metrics = Scaled.useLayout()
	local canvasRef = React.useRef(nil :: Frame?)
	local pad = 2 * Theme.SPACE.M
	local inside = props.room - Vector2.new(pad, pad)
	local grid = gridOf(metrics, inside)
	local branchId = props.branchId
	local isScrolling = grid.height > inside.Y
	local scrollRef, scrollNow = useKeptScroll(props.startAt)
	local onSelect = props.onSelect
	local select = React.useCallback(function(id: string)
		onSelect(id, scrollNow())
	end, { onSelect, scrollNow } :: { any })

	React.useEffect(function()
		local canvas = canvasRef.current
		if not canvas then
			return
		end
		for _, link in LINKS do
			local from = canvas:FindFirstChild(`Node_{branchId}_{link.from}`, true)
			local to = canvas:FindFirstChild(`Node_{branchId}_{link.to}`, true)
			if from and to then
				(from :: any)[link.property] = to
			end
		end
		-- A pane that starts or stops scrolling builds its nodes again.
	end, { branchId :: any, isScrolling })

	local itemById: { [string]: Items.Item } = {}
	local focusSlot = "1"
	for _, item in ipairs(props.items) do
		itemById[item.id] = item
	end
	for _, def in ipairs(Config.TREE_NODES) do
		if def.branch == branchId and def.id == props.focusId then
			focusSlot = def.slot
		end
	end

	-- Keyed by slot, not id: a node stays the same button, focus included, when the branch changes.
	local children: { [string]: any } = {}
	local tileSize = UDim2.fromOffset(grid.columnWidth - Theme.SPACE.S, grid.tile)
	for _, def in ipairs(Config.TREE_NODES) do
		local item = itemById[def.id]
		if not item then
			continue
		end
		local disc = discAt(grid, def.slot)
		for _, needed in ipairs(def.requiresAny) do
			local before = itemById[needed]
			local slot = string.sub(needed, #branchId + 2)
			if before then
				local lit = Items.isOwned(item) and Items.isOwned(before)
				addConnector(children, `Line_{slot}_{def.slot}`, discAt(grid, slot), disc, lit)
			end
		end
		children[`Tile_{def.slot}`] = React.createElement(Tile, {
			id = item.id,
			onSelect = select,
			position = UDim2.fromOffset(disc.X, disc.Y - Theme.ICON.ACTUATOR / 2),
			size = tileSize,
		})
		children[`Node_{def.slot}`] = React.createElement(Kit.Node, {
			name = `Node_{item.id}`,
			id = item.id,
			icon = item.emblem,
			state = NODE_STATES[item.state],
			isSelected = item.id == props.selected,
			onActivated = select,
			buttonRef = if def.slot == focusSlot then props.focusRef else nil,
			anchorPoint = Vector2.new(0.5, 0.5),
			position = UDim2.fromOffset(disc.X, disc.Y),
			zIndex = 2,
		})
		children[`Words_{def.slot}`] = words(item, grid, disc)
	end

	return React.createElement(Kit.Pane, {
		name = "TreePane",
		position = props.position,
		size = props.size,
		isScrolling = isScrolling,
		scrollRef = scrollRef,
	}, {
		Canvas = React.createElement("Frame", {
			Name = "Canvas",
			ref = canvasRef,
			Size = UDim2.new(1, 0, 0, grid.height),
			BackgroundTransparency = 1,
			ZIndex = Kit.useLayer(),
		}, children),
	})
end
