--!strict
--[[
	Roblox's thumbstick and jump button, put away while a screen covers them
	(docs/ui-design-system.md, "Safe areas and reserved zones"). A sheet on a phone fills the room and
	its panel sinks the touches, so the player could not walk with them anyway; drawn through it they
	only look broken. They come back as they were when the last screen that hid them goes.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local TouchControls = {}

-- For the touch controls that are the game's own, which go away with them.
TouchControls.isHidden = Charm.atom(false)

local holders = 0
local before = true

local function hide(): () -> ()
	if holders == 0 then
		before = GuiService.TouchControlsEnabled
		GuiService.TouchControlsEnabled = false
		TouchControls.isHidden(true)
	end
	holders += 1
	return function()
		holders -= 1
		if holders == 0 then
			GuiService.TouchControlsEnabled = before
			TouchControls.isHidden(false)
		end
	end
end

-- Hidden for as long as the caller is mounted and `isCovered`, which is only ever true on touch.
function TouchControls.useHidden(isCovered: boolean)
	React.useEffect(function(): (() -> ())?
		return if isCovered then hide() else nil
	end, { isCovered })
end

return TouchControls
