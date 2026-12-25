--!strict
--[[
	Firelight flicker on the Hub's torches and candelabras, so the room behind the Hub UI feels
	alive, and the smoke and flames that lighter effects switch off. Cosmetic and client-local.

	The lights are whatever the Lobby place has: every warm PointLight under `workspace.World`
	(more red than blue), which is how the room's fire is told from its cold stained-glass light.
	A light added in Studio flickers with the rest; nothing here names one.
]]

local RunService = game:GetService("RunService")

local VfxBudget = require(script.Parent.Parent.Parent.core.VfxBudget)

local HubAmbience = {}

-- Two sines per light, out of phase with its neighbours, so no two torches breathe together.
local SLOW_RATE, SLOW_DEPTH = 7.2, 0.1
local FAST_RATE, FAST_DEPTH = 15.8, 0.05
local PHASE_STEP = 1.37
local MIN_BRIGHTNESS = 0.25

local lights: { PointLight } = {}
local baseBrightness: { [PointLight]: number } = {}

local function isFire(inst: Instance): boolean
	return inst:IsA("PointLight") and inst.Color.R > inst.Color.B
end

local function adopt(inst: Instance)
	if isFire(inst) and baseBrightness[inst :: PointLight] == nil then
		local light = inst :: PointLight
		baseBrightness[light] = light.Brightness
		table.insert(lights, light)
	elseif inst:IsA("ParticleEmitter") then
		VfxBudget.adoptAmbience(inst)
	end
end

local function step()
	local t = os.clock()
	for index, light in ipairs(lights) do
		if light.Parent then
			local phase = index * PHASE_STEP
			local wave = math.sin(t * SLOW_RATE + phase) * SLOW_DEPTH
				+ math.sin(t * FAST_RATE + phase * 1.7) * FAST_DEPTH
			light.Brightness = math.max(baseBrightness[light] * (1 + wave), MIN_BRIGHTNESS)
		end
	end
end

function HubAmbience.start()
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		for _, desc in ipairs(world:GetDescendants()) do
			adopt(desc)
		end
		-- The room replicates before the parts inside it (docs/roblox-gotchas.md).
		world.DescendantAdded:Connect(adopt)
		RunService.Heartbeat:Connect(step)
	end)
end

return HubAmbience
