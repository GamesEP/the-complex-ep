--!strict
--[[
	The "VOLVER A TIRAR" chip in the upgrade banner's header (`UpgradeChoice.luau`), shown only while
	`UpgradeStore.canReroll()`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local CHIP_HEIGHT = 20

export type RerollButtonProps = {
	order: number,
	rerolls: number,
	touch: boolean,
	onActivate: () -> (),
}

local function RerollButton(props: RerollButtonProps)
	return React.createElement("TextButton", {
		LayoutOrder = props.order,
		-- On touch the clear button is taller than the header and hangs over both its edges, so a
		-- finger gets a full-size target and the cards stay where they are.
		Size = UDim2.fromOffset(0, if props.touch then ui.BUTTON_HEIGHT else CHIP_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		[React.Event.Activated] = props.onActivate,
	}, {
		Chip = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(0, CHIP_HEIGHT),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = ui.STEEL,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.2 }),
			Pad = React.createElement(ui.Pad, { left = 8, right = 8 }),
			Row = React.createElement("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Text = React.createElement("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.fromOffset(0, CHIP_HEIGHT),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = ui.labelSize(props.touch),
				TextColor3 = ui.TEXT,
				Text = Text.t("upgrades.reroll", { n = props.rerolls }),
			}),
			Prompt = React.createElement(ui.InputGlyph, { layoutOrder = 2, action = "reroll", size = 16 }),
		}),
	})
end

return RerollButton
