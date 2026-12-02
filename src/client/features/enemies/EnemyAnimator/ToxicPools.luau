--!strict
--[[
	Pooled layered Ground AoE prefabs layered over every hazard zone the server places (Artillero
	mortar puddles, Gon's toxic floor). The server part is an invisible anchor carrying attributes
	(`HazardPreset`, `HazardRadius`, `HazardLaunchedAt`, `HazardTelegraph`, `HazardActive`,
	`HazardFade`); everything a player sees is driven by `GroundAoE` on the client.

	Pools are keyed by their server part, acquired on attach and released back to the pool when
	that part leaves `World.Enemies` or loses its parent. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)

local Types = require(script.Parent.Types)

type ToxicPoolRig = Types.ToxicPoolRig

local ToxicPools = {}

local toxicPools: { [BasePart]: ToxicPoolRig } = nil :: any

function ToxicPools.init(context: Types.Context)
	toxicPools = context.toxicPools
end

function ToxicPools.detach(source: BasePart)
	local pool = toxicPools[source]
	if not pool then
		return
	end
	toxicPools[source] = nil
	pool.handle:release()
end

function ToxicPools.attach(source: BasePart)
	if toxicPools[source] then
		return
	end
	local radAttr = source:GetAttribute(Attr.Hazard.HazardRadius)
	local radius = if type(radAttr) == "number" and radAttr > 0 then radAttr else (source.Size.X * 0.5)
	local presetAttr = source:GetAttribute(Attr.Hazard.HazardPreset)
	local presetName = if type(presetAttr) == "string" and presetAttr ~= "" then presetAttr else "artilleroAcid"
	local center = Vector3.new(source.Position.X, 0, source.Position.Z)

	local handle = GroundAoE.acquire(presetName, center, radius)
	if not handle then
		return
	end
	toxicPools[source] = {
		source = source,
		handle = handle,
	}
end

-- Advance pooled layered Ground AoE prefabs (Artillero / Gon mortar telegraph -> impact -> pool).
function ToxicPools.step(dt: number, clock: number, serverNow: number)
	for source, pool in pairs(toxicPools) do
		if not source.Parent then
			ToxicPools.detach(source)
			continue
		end
		local active = source:GetAttribute(Attr.Hazard.HazardActive) == true
		local fadeAttr = source:GetAttribute(Attr.Hazard.HazardFade)
		local fade = if type(fadeAttr) == "number" then math.clamp(fadeAttr, 0, 1) else 0
		local launchedAt = source:GetAttribute(Attr.Hazard.HazardLaunchedAt)
		local teleDur = source:GetAttribute(Attr.Hazard.HazardTelegraph)
		local u = if type(launchedAt) == "number"
				and type(teleDur) == "number"
				and teleDur > 0
			then math.clamp((serverNow - launchedAt) / teleDur, 0, 1)
			else 0.5
		pool.handle:step(dt, clock, u, active, fade)
	end
end

return ToxicPools
