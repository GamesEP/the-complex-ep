--!strict
--[[
	The Containment Protocols of the group (plans/gdd/ui.md, Protocolos): the weekly trial as one
	button, the six toggles and what they add. The leader chooses; everyone else sees the same without
	being able to change it. Hook-free: `ProtocolChoice` decides what each part says.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local Protocols = require(Shared.features.run.Protocols)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local ui = require(Client.ui.theme.Widgets)

local ProtocolChoice = require(script.Parent.Parent.Parent.stores.ProtocolChoice)
local Iron = require(script.Parent.Iron)

local GAP = 8
local CELL_GAP = 6
local CELL_PAD = 6
local CHECK = 14
local TEXT_X = 10 + CHECK + 10
local BONUS_WIDTH = 44
local TOTAL_WIDTH = 140
-- What the longest effect takes on one line, in units of its text size.
local LONGEST_EFFECT = 23.5

type Sizes = {
	pad: number,
	-- Both lines of text, and the height of what is pressed at least.
	title: number,
	small: number,
	press: number,
	columns: number,
	cellWidth: number,
	cellHeight: number,
}

local function sizesOf(width: number, compact: boolean, touch: boolean): Sizes
	local large = compact or touch
	local pad = if compact then 10 else 12
	local inner = width - 2 * pad
	local small = if large then 14 else 12
	local columns = if inner >= 680 then 3 elseif inner >= 440 then 2 else 1
	local cellWidth = math.floor((inner - CELL_GAP * (columns - 1)) / columns)
	local lines = if cellWidth - TEXT_X - 8 >= LONGEST_EFFECT * small then 1 else 2
	local press = if touch then 60 else 44
	return {
		pad = pad,
		title = if large then 16 else 15,
		small = small,
		press = press,
		columns = columns,
		cellWidth = cellWidth,
		cellHeight = math.max(press, 2 * CELL_PAD + 18 + lines * (small + 2)),
	}
end

-- Sends the choice with `ids` turned on, or off if all of them already are.
local function press(ids: { string })
	local current = ProtocolChoice.current(Players.LocalPlayer:GetAttribute(Attr.Player.PartyProtocols))
	local allOn = true
	for _, id in ipairs(ids) do
		allOn = allOn and table.find(current, id) ~= nil
	end
	local text = ProtocolChoice.with(current, ids, not allOn)
	SoundPlayer.play("uiClick")
	ProtocolChoice.send(text)
	Remotes.SetProtocols:FireServer(text)
end

local function label(props: {
	text: string,
	font: Enum.Font,
	textSize: number,
	color: Color3,
	position: UDim2,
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

local function checkBox(on: boolean, enabled: boolean)
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(CHECK, CHECK),
		BackgroundColor3 = ui.INK,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, {
		Edge = React.createElement(ui.Outline, {
			color = if on then ui.EMBER_CORE elseif enabled then ui.GOLD_OLD else ui.IRON_LIGHT,
			thickness = 1.4,
		}),
		Fill = if on
			then React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(1, -4, 1, -4),
				BackgroundColor3 = ui.EMBER_CORE,
				BorderSizePixel = 0,
				ZIndex = 7,
			})
			else nil,
	})
end

-- One thing that is on or off: the trial or a protocol. On is lit and has its box filled, so the
-- colour is not the only sign. One that cannot be pressed keeps the gamepad's focus and ignores the
-- press, or a member could not go through them.
local function Switch(props: {
	name: string,
	order: number,
	size: UDim2?,
	title: string,
	detail: string,
	bonus: string?,
	on: boolean,
	enabled: boolean,
	hot: boolean,
	sizes: Sizes,
	onHover: (string?) -> (),
	onPress: () -> (),
})
	local on, enabled = props.on, props.enabled
	local hot = props.hot and enabled
	local sizes = props.sizes
	local rim = if on then ui.EMBER_CORE elseif hot then ui.GOLD_OLD else ui.BRONZE_DARK
	local textRight = TEXT_X + (if props.bonus then BONUS_WIDTH + 6 else 0) + 8
	local function enter()
		props.onHover(props.name)
	end
	local function leave()
		if props.hot then
			props.onHover(nil)
		end
	end
	return React.createElement("TextButton", {
		Name = props.name,
		LayoutOrder = props.order,
		Size = props.size,
		BackgroundColor3 = if on then ui.BRONZE_DARK elseif hot then ui.STEEL_TOP else ui.STONE_SLOT,
		BackgroundTransparency = if on or enabled then 0 else 0.35,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		SelectionOrder = props.order,
		Text = "",
		ZIndex = 5,
		[React.Event.MouseEnter] = enter,
		[React.Event.MouseLeave] = leave,
		[React.Event.SelectionGained] = enter,
		[React.Event.SelectionLost] = leave,
		[React.Event.Activated] = function()
			if enabled then
				props.onPress()
			end
		end,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, { color = rim, thickness = if on then 2 else 1.4 }),
		Box = checkBox(on, enabled),
		Title = label({
			text = props.title,
			font = ui.DISPLAY_FONT,
			textSize = sizes.title,
			color = if on then ui.EMBER_CORE elseif enabled then ui.TEXT else ui.MUTED,
			position = UDim2.fromOffset(TEXT_X, CELL_PAD),
			size = UDim2.new(1, -textRight, 0, 18),
		}),
		Bonus = if props.bonus
			then label({
				text = props.bonus,
				font = ui.MONO_FONT,
				textSize = sizes.small,
				color = if on then ui.EMBER_CORE elseif enabled then ui.GOLD_OLD else ui.MUTED,
				position = UDim2.new(1, -(BONUS_WIDTH + 8), 0, CELL_PAD),
				size = UDim2.fromOffset(BONUS_WIDTH, 18),
				alignX = Enum.TextXAlignment.Right,
			})
			else nil,
		Detail = label({
			text = props.detail,
			font = ui.BODY_FONT,
			textSize = sizes.small,
			color = if on or enabled then ui.PARCHMENT else ui.MUTED,
			position = UDim2.fromOffset(TEXT_X, CELL_PAD + 19),
			size = UDim2.new(1, -(TEXT_X + 8), 1, -(CELL_PAD + 19 + 2)),
			wrapped = true,
		}),
	})
end

local function totalLabel(view: ProtocolChoice.View, sizes: Sizes, position: UDim2, height: number)
	return label({
		text = view.total,
		font = ui.MONO_FONT,
		textSize = sizes.small,
		color = if view.count > 0 then ui.EMBER_CORE else ui.MUTED,
		position = position,
		size = UDim2.fromOffset(TOTAL_WIDTH, height),
		alignX = Enum.TextXAlignment.Right,
	})
end

-- Beside the squad the panel covers the list of players, and this row gives it back.
local function headerRow(view: ProtocolChoice.View, sizes: Sizes, props: Props, onBack: () -> ())
	return React.createElement("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Title = label({
			text = "PROTOCOLOS",
			font = ui.DISPLAY_FONT,
			textSize = 19,
			color = ui.GOLD_OLD,
			position = UDim2.fromOffset(0, 0),
			size = UDim2.new(1, -(TOTAL_WIDTH + 96), 1, 0),
		}),
		Total = totalLabel(view, sizes, UDim2.new(1, -(TOTAL_WIDTH + 92), 0, 0), 28),
		Back = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(84, 28),
			BackgroundTransparency = 1,
			ZIndex = 5,
		}, {
			Button = React.createElement(Iron.SmallButton, {
				order = 1,
				hoverId = "protocols_back",
				width = 84,
				height = 28,
				text = "AGENTES",
				rimColor = ui.BRONZE,
				textColor = ui.PARCHMENT,
				hovered = props.hoveredKey == "protocols_back",
				onHover = props.onHover,
				onActivated = onBack,
			}),
		}),
	})
end

local function statusRow(view: ProtocolChoice.View, sizes: Sizes, showsTotal: boolean)
	return React.createElement("Frame", {
		LayoutOrder = 3,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 5,
	}, {
		Text = React.createElement("TextLabel", {
			Size = UDim2.new(1, if showsTotal then -(TOTAL_WIDTH + 8) else 0, 0, sizes.small + 4),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = sizes.small,
			TextColor3 = if view.locked then ui.HAZARD else ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = view.status,
			ZIndex = 6,
		}),
		Total = if showsTotal then totalLabel(view, sizes, UDim2.new(1, -TOTAL_WIDTH, 0, 0), sizes.small + 4) else nil,
	})
end

local function toggleGrid(view: ProtocolChoice.View, sizes: Sizes, props: Props)
	local children: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.fromOffset(sizes.cellWidth, sizes.cellHeight),
			CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP),
			FillDirectionMaxCells = sizes.columns,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, toggle in ipairs(view.toggles) do
		local name = `Protocol_{toggle.id}`
		children[name] = React.createElement(Switch, {
			name = name,
			order = index,
			title = toggle.title,
			detail = toggle.effect,
			bonus = toggle.bonus,
			on = toggle.on,
			enabled = toggle.enabled,
			hot = props.hoveredKey == name,
			sizes = sizes,
			onHover = props.onHover,
			onPress = function()
				press({ toggle.id })
			end,
		})
	end
	local rows = math.ceil(#view.toggles / sizes.columns)
	return React.createElement("Frame", {
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, rows * sizes.cellHeight + (rows - 1) * CELL_GAP),
		BackgroundTransparency = 1,
		ZIndex = 4,
	}, children)
end

export type Props = {
	layoutOrder: number,
	width: number,
	compact: boolean,
	touch: boolean,
	view: ProtocolChoice.View,
	-- `Attr.World.TrialWeek`; nil until it arrives.
	week: number?,
	hoveredKey: string?,
	onHover: (string?) -> (),
	-- Only where the panel takes the place of the player list.
	onBack: (() -> ())?,
}

local function ProtocolsPanel(props: Props)
	local view = props.view
	local sizes = sizesOf(props.width, props.compact, props.touch)
	local trial, week = view.trial, props.week
	return React.createElement("Frame", {
		Name = "ProtocolsPanel",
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
		}, {
			Pad = React.createElement(ui.Pad, { amount = sizes.pad }),
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Header = if props.onBack then headerRow(view, sizes, props, props.onBack) else nil,
			Trial = if trial and week
				then React.createElement(Switch, {
					name = "Protocol_trial",
					order = 2,
					size = UDim2.new(1, 0, 0, math.max(sizes.press, 46)),
					title = trial.title,
					detail = trial.detail,
					on = trial.on,
					enabled = trial.enabled,
					hot = props.hoveredKey == "Protocol_trial",
					sizes = sizes,
					onHover = props.onHover,
					onPress = function()
						press(Protocols.weeklyPair(week))
					end,
				})
				else nil,
			Status = statusRow(view, sizes, props.onBack == nil),
			Toggles = toggleGrid(view, sizes, props),
		}),
	})
end

return ProtocolsPanel
