--!strict
-- One line of news over the game, with room for a button. See docs/ui-design-system.md#toast.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Layout = require(script.Parent.ScreenMetrics)
local Scaled = require(script.Parent.DesignScale)
local ui = require(script.Parent.theme.Widgets)

local TEXT_SIZE = 14
local PADDING = 10

export type Props = {
	name: string,
	text: string,
	accent: Color3,
	-- Drawn under the text.
	action: any?,
}

local function Toast(props: Props)
	local metrics = Scaled.useLayout()
	-- Wide: under the upgrade cards. Compact has no room there, so it takes the banner's header slot
	-- for a moment, between the sector pill and the cards. Only a screen so narrow that the text
	-- wraps to two lines lets it reach the cards. One with a button always goes under the cards, or a
	-- tap meant for a card could press it.
	local stack = ui.upgradeBanner(metrics.compact, Layout.inset())
	local top = if metrics.compact and not props.action
		then stack.top
		else stack.top + stack.header + stack.gap + stack.card + stack.gap

	return React.createElement(ui.Panel, {
		name = props.name,
		size = UDim2.fromOffset(0, 0),
		automaticSize = Enum.AutomaticSize.XY,
		padding = PADDING,
		accentColor = props.accent,
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, top),
	}, {
		List = props.action and React.createElement("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, PADDING),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Text = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = TEXT_SIZE,
			TextColor3 = ui.TEXT,
			-- One line wherever it fits; a narrower screen wraps it instead of clipping it.
			TextWrapped = true,
			Text = props.text,
		}, {
			MaxWidth = React.createElement("UISizeConstraint", {
				MaxSize = Vector2.new(metrics.room.X - 2 * (ui.MARGIN + PADDING) - ui.ACCENT_WIDTH, math.huge),
			}),
		}),
		Action = props.action,
	})
end

return Toast
