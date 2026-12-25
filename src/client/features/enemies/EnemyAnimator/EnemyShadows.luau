--!strict
--[[
	Whether the enemies cast shadows: the "Sombras de enemigos" preference (docs/controls.md).

	Only the parts whose model casts one are touched, so turning it back on gives a shadow to nothing
	that never had it.
]]

local EnemyShadows = {}

local enabled = true
local casters: { [Model]: { BasePart } } = {}

-- One part of an attached enemy. They can replicate after their model does.
function EnemyShadows.addPart(model: Model, instance: Instance)
	local parts = casters[model]
	if parts and instance:IsA("BasePart") and instance.CastShadow then
		table.insert(parts, instance)
		instance.CastShadow = enabled
	end
end

function EnemyShadows.attach(model: Model)
	casters[model] = {}
	for _, desc in ipairs(model:GetDescendants()) do
		EnemyShadows.addPart(model, desc)
	end
end

function EnemyShadows.detach(model: Model)
	casters[model] = nil
end

-- A fallen enemy lives for a moment, so it only takes the value of when it fell.
function EnemyShadows.applyToCorpse(clone: Model)
	if enabled then
		return
	end
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CastShadow = false
		end
	end
end

function EnemyShadows.setEnabled(on: boolean)
	if on == enabled then
		return
	end
	enabled = on
	for _, parts in pairs(casters) do
		for _, part in ipairs(parts) do
			part.CastShadow = on
		end
	end
end

return EnemyShadows
