--!strict
--[[
	Compact Gothic music volume toggle button (`MÚSICA: 100%` / `75%` / `50%` / `25%` / `OFF`).
	Lives in `client/ui/` so any place can mount it without cross-feature requires.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script.Parent.Parent
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local ui = require(Client.ui.theme.Widgets)

local VOLUME_STEPS = { 1, 0.75, 0.5, 0.25, 0 }

local function nearestStepIndex(scale: number): number
	local bestIdx = 1
	local bestDist = math.huge
	for i, v in ipairs(VOLUME_STEPS) do
		local d = math.abs(v - scale)
		if d < bestDist then
			bestDist = d
			bestIdx = i
		end
	end
	return bestIdx
end

local function formatLabel(scale: number): string
	if scale <= 0.01 then
		return "MÚSICA: OFF"
	end
	return `MÚSICA: {math.round(scale * 100)}%`
end

local function MusicVolumeOverlay(): any
	local metrics = Scaled.useLayout()
	local stepIndex, setStepIndex = React.useState(function()
		return nearestStepIndex(SoundPlayer.getBgmVolumeScale())
	end)

	local scale = VOLUME_STEPS[stepIndex] or 1
	local compact = metrics.compact
	local topOffset = ui.MARGIN + Layout.inset()

	return React.createElement(Scaled.Frame, nil, {
		Button = React.createElement("TextButton", {
			Name = "MusicVolumeButton",
			AnchorPoint = Vector2.new(0, 0),
			Position = UDim2.new(0, ui.MARGIN, 0, topOffset),
			Size = UDim2.fromOffset(if compact then 108 else 128, if compact then 26 else 30),
			BackgroundColor3 = ui.OBSIDIAN,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = ui.MONO_FONT,
			TextSize = if compact then 10 else 11,
			TextColor3 = if scale > 0 then ui.GOLD_OLD else ui.BRONZE,
			Text = formatLabel(scale),
			[React.Event.Activated] = function()
				SoundPlayer.play("uiClick")
				local nextIdx = (stepIndex % #VOLUME_STEPS) + 1
				setStepIndex(nextIdx)
				SoundPlayer.setBgmVolumeScale(VOLUME_STEPS[nextIdx])
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
			Stroke = React.createElement(ui.Outline, {
				color = if scale > 0 then ui.BRONZE else ui.BLOOD,
				thickness = 1.2,
			}),
		}),
	})
end

local MusicVolumeButton = {}

function MusicVolumeButton.start()
	return UI.mount("MusicVolumeButton", function()
		return React.createElement(MusicVolumeOverlay)
	end, { displayOrder = 47 })
end

return MusicVolumeButton
