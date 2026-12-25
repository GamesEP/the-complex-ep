--!strict
--[[
	The blessings of the result plate (plans/gdd/ui.md, RunResult): the charges the player owns, to
	prepare for the next run. Nothing is sold here. Hook-free: `RunResult` reads the attributes and passes
	them in. What a charge does and when it is spent is in docs/monetization.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blessings = require(Shared.features.monetization.Blessings)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local ui = require(Client.ui.theme.Widgets)

local GAP = 6
-- The heading beside the buttons, on two lines, in text sizes.
local HEADING_WIDTH = 7
local MAX_BUTTON_WIDTH = 170
local PER_ROW_STACKED = 2

local NextBlessings = {}

export type Sizes = {
	-- The heading beside the buttons, or above them.
	wide: boolean,
	-- Inside the plate's padding.
	width: number,
	textSize: number,
	buttonHeight: number,
}

local function headingHeight(sizes: Sizes): number
	return if sizes.wide then 0 else sizes.textSize + 6
end

local function perRow(count: number, sizes: Sizes): number
	return if sizes.wide then math.max(count, 1) else PER_ROW_STACKED
end

-- The block's height in design units, so the plate knows whether it fits before drawing it. 0 with
-- nothing to prepare.
function NextBlessings.height(count: number, sizes: Sizes): number
	if count == 0 then
		return 0
	end
	local rows = math.ceil(count / perRow(count, sizes))
	return headingHeight(sizes) + rows * sizes.buttonHeight + (rows - 1) * GAP
end

local function optionButton(option: Blessings.Option, order: number, sizes: Sizes): any
	local isArmed = option.isArmed
	return React.createElement("TextButton", {
		Name = `Bless_{option.id}`,
		LayoutOrder = order,
		BackgroundColor3 = if isArmed then ui.BRONZE_DARK else ui.STONE_SLOT,
		BorderSizePixel = 0,
		Text = "",
		[React.Event.Activated] = function()
			SoundPlayer.play("uiClick")
			Remotes.ArmBlessing:FireServer(option.slot, if isArmed then "" else option.id)
		end,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, {
			color = if isArmed then ui.EMBER_CORE else ui.BRONZE,
			thickness = if isArmed then 2 else 1.4,
		}),
		Box = React.createElement(ui.CheckBox, { on = isArmed, zIndex = 2 }),
		Label = React.createElement("TextLabel", {
			Position = UDim2.fromOffset(ui.CHECK_SIZE + 18, 0),
			Size = UDim2.new(1, -(ui.CHECK_SIZE + 20), 1, 0),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = sizes.textSize,
			TextColor3 = if isArmed then ui.EMBER_CORE else ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = `{Config.BLESSINGS[option.id].name} ×{option.charges}`,
			ZIndex = 2,
		}),
	})
end

function NextBlessings.Panel(props: { layoutOrder: number, options: { Blessings.Option }, sizes: Sizes }): any
	local sizes = props.sizes
	local count = #props.options
	local left = if sizes.wide then HEADING_WIDTH * sizes.textSize else 0
	local columns = perRow(count, sizes)
	local buttonWidth = math.min(math.floor((sizes.width - left - GAP * (columns - 1)) / columns), MAX_BUTTON_WIDTH)

	local buttons: { [string]: any } = {
		Grid = React.createElement("UIGridLayout", {
			CellSize = UDim2.fromOffset(buttonWidth, sizes.buttonHeight),
			CellPadding = UDim2.fromOffset(GAP, GAP),
			FillDirectionMaxCells = columns,
			HorizontalAlignment = if sizes.wide then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for index, option in ipairs(props.options) do
		buttons[option.id] = optionButton(option, index, sizes)
	end
	local top = headingHeight(sizes)
	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, NextBlessings.height(count, sizes)),
		BackgroundTransparency = 1,
	}, {
		Heading = React.createElement("TextLabel", {
			Size = if sizes.wide then UDim2.new(0, left - GAP, 1, 0) else UDim2.new(1, 0, 0, top),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = sizes.textSize,
			TextWrapped = true,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = if sizes.wide then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			Text = "Para la próxima run",
		}),
		Buttons = React.createElement("Frame", {
			Position = UDim2.fromOffset(left, top),
			Size = UDim2.new(1, -left, 1, -top),
			BackgroundTransparency = 1,
		}, buttons),
	})
end

return NextBlessings
