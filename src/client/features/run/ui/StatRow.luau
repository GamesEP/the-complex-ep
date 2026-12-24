--!strict
-- One "label ... value" line of the result plate, shared by `RunResult` and `RunEarnings`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

export type Props = {
	order: number,
	label: string,
	value: string,
	color: Color3?,
}

local StatRow = {
	HEIGHT = 24,
	GAP = 4,
}

function StatRow.Row(props: Props): any
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, StatRow.HEIGHT),
		BackgroundTransparency = 1,
	}, {
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromScale(0.58, 1),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 13,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.label,
		}),
		Value = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.42, 1),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 15,
			TextColor3 = props.color or ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = props.value,
		}),
	})
end

return StatRow
