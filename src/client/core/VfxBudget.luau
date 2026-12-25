--!strict
--[[
	How much of the decoration to draw: the "Efectos ligeros" and "Zonas de suelo ligeras"
	preferences (docs/controls.md).

	Only sparks, smoke, debris, lights and ambience ask here. A telegraph, a danger ring, a zone's
	edge or the marker on a character never does: those are what the player reads to stay alive, and
	lighter effects must not change them (docs/combat.md, "Effect primitives").
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").core.Config)

local VfxBudget = {}

local reduced = false
local groundReduced = false
-- The world's own emitters that are on by default: flames, smoke, dust.
local ambience: { [ParticleEmitter]: RBXScriptConnection } = {}

-- For the count of one burst: sparks, smoke puffs or debris.
function VfxBudget.count(n: number): number
	if not reduced or n <= 0 then
		return n
	end
	return math.max(1, math.floor(n * Config.REDUCED_VFX_COUNT_MULT))
end

function VfxBudget.allowsLights(): boolean
	return not reduced
end

-- The halo, smoke, sparks, scrolling lines and light of a ground zone that has already hit. Its pool or
-- seal, which is what says where it hurts, is not one of them.
function VfxBudget.drawsGroundExtras(): boolean
	return not groundReduced
end

function VfxBudget.setGroundReduced(on: boolean)
	groundReduced = on
end

-- Takes charge of an emitter that belongs to the scenery: off while effects are light, on after.
function VfxBudget.adoptAmbience(emitter: ParticleEmitter)
	if ambience[emitter] or not emitter.Enabled then
		return
	end
	-- A client never sees `Destroying` for what the server removed (docs/roblox-gotchas.md). It is
	-- given back switched on, so a room that comes back is adopted like a new one.
	ambience[emitter] = emitter.AncestryChanged:Connect(function()
		if not emitter:IsDescendantOf(workspace) then
			ambience[emitter]:Disconnect()
			ambience[emitter] = nil
			emitter.Enabled = true
		end
	end)
	emitter.Enabled = not reduced
end

function VfxBudget.setReduced(on: boolean)
	if on == reduced then
		return
	end
	reduced = on
	for emitter in pairs(ambience) do
		emitter.Enabled = not on
	end
end

function VfxBudget.selfTest()
	assert(VfxBudget.count(40) == 40 and VfxBudget.allowsLights(), "everything is drawn by default")
	VfxBudget.setReduced(true)
	assert(VfxBudget.count(40) == math.floor(40 * Config.REDUCED_VFX_COUNT_MULT), "a burst keeps its share")
	assert(VfxBudget.count(1) == 1, "a burst never disappears: it is also what says that a hit landed")
	assert(VfxBudget.count(0) == 0, "nothing stays nothing")
	assert(not VfxBudget.allowsLights(), "no flash lights")
	VfxBudget.setReduced(false)
	assert(VfxBudget.count(40) == 40 and VfxBudget.allowsLights(), "and it all comes back")

	assert(VfxBudget.drawsGroundExtras(), "a zone is drawn whole by default")
	VfxBudget.setGroundReduced(true)
	assert(not VfxBudget.drawsGroundExtras(), "a lighter zone has no extras")
	assert(VfxBudget.count(40) == 40 and VfxBudget.allowsLights(), "and changes nothing outside the zones")
	VfxBudget.setGroundReduced(false)
end

return VfxBudget
