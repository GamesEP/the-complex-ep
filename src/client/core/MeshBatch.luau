--!strict
--[[
	Gives a skinned model a render batch of its own.

	The engine merges every skinned mesh on screen into shared batches and rebuilds the whole batch
	when any one member is added, removed, shown, hidden or gains a `Highlight`. With 64 enemies one
	telegraph outline or one afterimage cost about 10 ms of a frame. A model that holds a `Humanoid`
	is batched alone, so the same change rebuilds only itself. Nothing about the picture changes.

	The Humanoid is client-only and inert: no state machine, no name or health display, and no
	server ever sees it. See docs/combat.md.
]]

local MeshBatch = {}

local HUMANOID_NAME = "RenderBatch"

function MeshBatch.isolate(model: Model)
	if model:FindFirstChildOfClass("Humanoid") then
		return
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.Name = HUMANOID_NAME
	humanoid.EvaluateStateMachine = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.Parent = model
end

return MeshBatch
