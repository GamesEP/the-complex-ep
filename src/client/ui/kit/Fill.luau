--!strict
--[[
	The surface of something pressable: a straight gradient, lighter at the top, as carved stone and
	iron are. One `ColorSequence` per surface and state, built once and shared by every instance.
	`--top` and `--surface` in ui-mockups/shared/kit.css.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.theme.Palette)

-- `steel`: buttons and tabs. `slot`: rows and cards. `blood`: what cannot be undone. `focus`: the
-- primary. `steelOff` and `slotOff`: cannot be pressed, and so flat.
export type Kind = "steel" | "slot" | "blood" | "focus" | "steelOff" | "slotOff"

type Fill = { rest: ColorSequence, lit: ColorSequence, down: ColorSequence }

local function fill(top: Color3, bottom: Color3): Fill
	local function mixed(with: Color3, share: number): ColorSequence
		return ColorSequence.new(top:Lerp(with, share), bottom:Lerp(with, share))
	end
	return {
		rest = ColorSequence.new(top, bottom),
		lit = mixed(Theme.TEXT, Theme.OPACITY.HOVER),
		down = mixed(Theme.INK, Theme.OPACITY.PRESSED),
	}
end

local FILLS: { [Kind]: Fill } = {
	steel = fill(Theme.STEEL_TOP, Theme.STEEL),
	slot = fill(Theme.STONE_SLOT_TOP, Theme.STONE_SLOT),
	blood = fill(Theme.BLOOD_STEEL, Theme.STEEL),
	focus = fill(Theme.FOCUS, Theme.FOCUS),
	steelOff = fill(Theme.STEEL, Theme.STEEL),
	slotOff = fill(Theme.STONE_SLOT, Theme.STONE_SLOT),
}

-- For an instance whose own background is white, which a UIGradient multiplies.
return function(kind: Kind, isHovered: boolean?, isPressed: boolean?): any
	local states = FILLS[kind]
	return React.createElement("UIGradient", {
		Rotation = 90,
		Color = if isPressed then states.down elseif isHovered then states.lit else states.rest,
	})
end
