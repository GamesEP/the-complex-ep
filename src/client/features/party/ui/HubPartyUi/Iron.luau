--!strict
-- The forged iron of the party window: its two gradients, cold and lit, and the small button of its rows,
-- which is lit while hovered or focused.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local Iron = {}

Iron.COLD = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 36, 42)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(24, 22, 26)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 13, 16)),
})

Iron.MOLTEN = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(168, 86, 26)),
	ColorSequenceKeypoint.new(0.48, Color3.fromRGB(116, 52, 16)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(64, 24, 10)),
})

function Iron.SmallButton(props: {
	order: number,
	hoverId: string,
	width: number,
	height: number,
	text: string,
	rimColor: Color3,
	textColor: Color3?,
	hovered: boolean,
	onHover: (string?) -> (),
	onActivated: () -> (),
})
	local hovered = props.hovered
	local function enter()
		props.onHover(props.hoverId)
	end
	local function leave()
		if hovered then
			props.onHover(nil)
		end
	end
	return React.createElement("TextButton", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(props.width, props.height),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 6,
		[React.Event.MouseEnter] = enter,
		[React.Event.MouseLeave] = leave,
		[React.Event.SelectionGained] = enter,
		[React.Event.SelectionLost] = leave,
		[React.Event.Activated] = props.onActivated,
	}, {
		Bg = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BorderSizePixel = 0,
			ZIndex = 5,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Grad = React.createElement("UIGradient", {
				Rotation = 90,
				Color = if hovered then Iron.MOLTEN else Iron.COLD,
			}),
		}),
		Edge = React.createElement(ui.Outline, {
			color = if hovered then ui.EMBER_CORE else props.rimColor,
			thickness = 1.4,
		}),
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 13,
			TextColor3 = if hovered then ui.EMBER_CORE else (props.textColor or ui.TEXT),
			TextStrokeColor3 = ui.INK,
			TextStrokeTransparency = 0.25,
			Text = props.text,
			ZIndex = 7,
		}),
	})
end

return Iron
