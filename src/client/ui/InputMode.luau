--!strict
--[[
	Which device the prompts are for: the one place that listens to `PreferredInput` for them. The
	screens get it, with the control scheme, from `Scaled.useInput()`.

	Not the layout: a tablet with a gamepad is laid out for touch and shows the gamepad's buttons.
	`ScreenMetrics` decides the layout, and starts this.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Prompts = require(ReplicatedStorage:WaitForChild("Shared").features.controls.Prompts)

local InputMode = {}

InputMode.mode = Charm.atom("keyboard" :: Prompts.Mode)

local forcedTouch: boolean? = nil

local function read()
	InputMode.mode(Prompts.modeOf(UserInputService.PreferredInput.Name, forcedTouch))
end

-- The layout's test override (`LayoutTouch`), so that a phone laid out in Studio shows no keys.
function InputMode.force(touch: boolean?)
	forcedTouch = touch
	read()
end

function InputMode.start()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(read)
	read()
end

return InputMode
