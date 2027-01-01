--!strict
--[[
	The `≡` that opens the settings window: one button for every input mode, on every screen that has
	it. The screen gives it its place and its press; the button is `Kit.IconButton`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Kit = require(script.Parent.kit)

local HIT = Kit.Theme.CONTROL.HIT

local SettingsButton = {}

type Props = {
	-- Of the square it is centred in.
	size: number,
	anchorPoint: Vector2?,
	position: UDim2?,
	zIndex: number?,
	onActivated: () -> (),
}

-- Its side in design units, so a screen can leave room for it: the hit area, wider than what is drawn.
function SettingsButton.size(touch: boolean): number
	return if touch then HIT.touch else HIT.pointer
end

-- A gamepad has a button of its own for the window, so the focus never stops here.
local function skipFocus(button: GuiButton?)
	if button then
		button.Selectable = false
	end
end

function SettingsButton.Button(props: Props): any
	return React.createElement("Frame", {
		AnchorPoint = props.anchorPoint,
		Position = props.position,
		Size = UDim2.fromOffset(props.size, props.size),
		BackgroundTransparency = 1,
		ZIndex = Kit.useLayer(props.zIndex),
	}, {
		Button = React.createElement(Kit.IconButton, {
			name = "SettingsButton",
			icon = "menu",
			glyph = "settings",
			buttonRef = skipFocus,
			onActivated = props.onActivated,
			anchorPoint = Vector2.new(0.5, 0.5),
			position = UDim2.fromScale(0.5, 0.5),
			zIndex = props.zIndex,
		}),
	})
end

return SettingsButton
