--!strict
--[[
	Guadaña de Peste (`plagueScythe`): one pooled `SlashVfx` crescent (preset `plagueScythe`) sweeping
	right to left over the arc the server hits, with a few drops falling behind it. Nothing stays on
	the floor: green on the floor is the alchemist's poison. See docs/abilities.md.
]]

local Client = script:FindFirstAncestor("Client")
local SlashVfx = require(Client.core.SlashVfx)
local Vfx = require(Client.core.Vfx)

local PlagueScytheVfx = {}

-- `slashArc`'s bright outer edge, as a fraction of its plane's half width: dividing the range by it
-- puts that edge, not the texture's empty border, where the hit ends.
local BLADE_EDGE = 0.89

local SCYTHE_COLOR = Color3.fromRGB(150, 215, 70)
local DROP_END_COLOR = Color3.fromRGB(62, 104, 30)
-- Degrees off the facing, positive to the right, in the order the blade passes them.
local DROP_ANGLES = { 58, 29, 0, -29, -58 }
local DROP_STAGGER = 0.035
local DROP_REACH = 0.8
local DROP_COUNT = 3
local DROP_SPEED = NumberRange.new(1, 4)
local DROP_LIFETIME = NumberRange.new(0.28, 0.42)
local DROP_SIZE = 0.5
local DROP_GRAVITY = 42
local DROP_DRAG = 0.5
local DROP_EMISSION = 0.45

function PlagueScytheVfx.play(_caster: any, origin: Vector3, facing: Vector3, range: number)
	local dir = Vfx.flatUnit(facing)
	SlashVfx.play({
		preset = "plagueScythe",
		origin = origin,
		direction = dir,
		radius = range / BLADE_EDGE,
	})

	local aim = CFrame.lookAt(origin, origin + dir)
	for i, angle in ipairs(DROP_ANGLES) do
		local position = (aim * CFrame.Angles(0, math.rad(-angle), 0) * CFrame.new(0, 0, -range * DROP_REACH)).Position
		task.delay(i * DROP_STAGGER, function()
			Vfx.burst({
				position = position,
				color = SCYTHE_COLOR,
				fadeTo = DROP_END_COLOR,
				count = DROP_COUNT,
				speed = DROP_SPEED,
				lifetime = DROP_LIFETIME,
				size = DROP_SIZE,
				texture = "glow",
				gravity = DROP_GRAVITY,
				drag = DROP_DRAG,
				emission = DROP_EMISSION,
			})
		end)
	end
end

return PlagueScytheVfx
