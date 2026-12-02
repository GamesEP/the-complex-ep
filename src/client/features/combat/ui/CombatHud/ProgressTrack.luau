--!strict
--[[
	The thin filled bar every CombatHud plate draws progress with — health, revive, heavy charge,
	grab escape, boss HP — with optional evenly spaced tick marks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local DEFAULT_HEIGHT = 10

local function ProgressTrack(props: any)
	local height = props.height or DEFAULT_HEIGHT
	local children: { [string]: any } = {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Fill = React.createElement("Frame", {
			Size = props.fill,
			BackgroundColor3 = props.color,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		}),
	}

	if props.ticks then
		for index = 1, props.ticks do
			local frac = index / (props.ticks + 1)
			children[`Tick{index}`] = React.createElement("Frame", {
				Position = UDim2.fromScale(frac, 0),
				Size = UDim2.new(0, 1, 1, 0),
				BackgroundColor3 = ui.INK,
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
				ZIndex = 3,
			})
		end
	end

	return React.createElement("Frame", {
		Name = props.name or "Track",
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = ui.INK,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		LayoutOrder = props.order,
	}, children)
end

return ProgressTrack
