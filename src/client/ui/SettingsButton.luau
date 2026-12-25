--!strict
--[[
	The `≡` that opens the settings window: one button for every input mode, on every screen that has
	it. The screen gives it its place and its press.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local ui = require(script.Parent.theme.Widgets)

local SettingsButton = {}

type Props = {
	size: number,
	anchorPoint: Vector2?,
	position: UDim2?,
	zIndex: number?,
	onActivated: () -> (),
}

-- Its side in design units, so a screen can leave room for it.
function SettingsButton.size(touch: boolean): number
	return if touch then 44 else 36
end

function SettingsButton.Button(props: Props): any
	return React.createElement("TextButton", {
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		-- A gamepad has a button of its own for the window, so the focus never stops here.
		Selectable = false,
		Font = ui.MONO_FONT,
		TextSize = 22,
		TextColor3 = ui.GOLD_OLD,
		Text = "≡",
		ZIndex = props.zIndex,
		[React.Event.Activated] = props.onActivated,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
	})
end

return SettingsButton
