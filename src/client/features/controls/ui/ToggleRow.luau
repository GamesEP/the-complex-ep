--!strict
-- One on/off row of the settings window: what it does, a line about it, and its state.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local ui = require(Client.ui.theme.Widgets)

-- Over the window's stone (see ControlsModal).
local CONTENT_Z = 5
-- What a finger needs.
local HEIGHT = 44

local function ToggleRow(props: {
	order: number,
	label: string,
	detail: string,
	value: boolean,
	onToggle: () -> (),
})
	local labelSize = Scaled.useLabelSize()
	return React.createElement("TextButton", {
		ZIndex = CONTENT_Z,
		Name = `Toggle_{props.order}`,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, HEIGHT),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = ui.OBSIDIAN,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		[React.Event.Activated] = props.onToggle,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Pad = React.createElement(ui.Pad, { left = 10, right = 10, top = 6, bottom = 6 }),
		Words = React.createElement("Frame", {
			ZIndex = CONTENT_Z,
			Size = UDim2.new(1, -68, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, {
			Stack = React.createElement("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
			Label = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 17),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = props.label,
			}),
			Detail = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				LayoutOrder = 2,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = labelSize,
				TextColor3 = ui.MUTED,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = props.detail,
			}),
		}),
		Pill = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(56, 22),
			BackgroundColor3 = if props.value then ui.VITAL else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = labelSize,
			TextColor3 = if props.value then ui.INK else ui.MUTED,
			Text = Text.t(if props.value then "settings.on" else "settings.off"),
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
		}),
	})
end

return ToggleRow
