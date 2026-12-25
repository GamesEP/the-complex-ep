--!strict
-- One on/off row of the settings window: what it does, a line about it, and its state.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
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
	return React.createElement("TextButton", {
		ZIndex = CONTENT_Z,
		Name = `Toggle_{props.order}`,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, HEIGHT),
		BackgroundColor3 = ui.OBSIDIAN,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		[React.Event.Activated] = props.onToggle,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Pad = React.createElement(ui.Pad, { left = 10, right = 10, top = 6, bottom = 6 }),
		Label = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			Size = UDim2.new(1, -68, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 12,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.label,
		}),
		Detail = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.new(1, -68, 0, 14),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 10,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.detail,
		}),
		Pill = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(56, 22),
			BackgroundColor3 = if props.value then ui.VITAL else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 11,
			TextColor3 = if props.value then ui.INK else ui.MUTED,
			Text = Text.t(if props.value then "settings.on" else "settings.off"),
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
		}),
	})
end

return ToggleRow
