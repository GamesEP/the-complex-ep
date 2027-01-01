--!strict
--[[
	A charge that rises through a shape without a CanvasGroup: a UIGradient turned upright whose
	transparency steps at the charge (docs/ui-design-system.md, "Circular cooldown clipping").
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Shapes = require(script.Parent.Shapes)

-- Half the width of the step, and how near either end is the end.
local EDGE = 0.002
local NEAR = 0.005

local function steps(charge: number, filled: number): NumberSequence
	if charge <= NEAR then
		return NumberSequence.new(1)
	elseif charge >= 1 - NEAR then
		return NumberSequence.new(filled)
	end
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, filled),
		NumberSequenceKeypoint.new(charge - EDGE, filled),
		NumberSequenceKeypoint.new(charge + EDGE, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- For a frame or a UIStroke. `charge` is 0..1 or a binding of it; `filled` the transparency under it.
return function(charge: any, filled: number): any
	return React.createElement("UIGradient", {
		Rotation = -90,
		Transparency = Shapes.map(charge, function(value: number)
			return steps(value, filled)
		end),
	})
end
