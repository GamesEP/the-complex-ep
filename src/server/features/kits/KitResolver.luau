--!strict
--[[
	Swaps every stale copy of a Blender kit asset in the world for the current one (docs/kits.md).

	Blender owns what a kit asset looks like; Studio owns where its copies stand. A copy dragged
	into a map in Studio is a snapshot of the asset on that day, and the map file keeps that
	snapshot after Blender has moved on. So on boot, before anything reads the world, each copy
	whose `KitVersion` differs from the template's in `ReplicatedStorage.Kits` is replaced by a
	fresh clone at the same pivot and scale. Players always see the current asset, and the map
	file only has to be refreshed for the people editing it (`make kit-refresh`).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local KitRef = require(Shared.features.kits.KitRef)

local KitResolver = {}

type Record = (string, string, string, { [string]: any }?) -> ()
export type Report = { refreshed: number, current: number, missing: number }

local function findTemplate(kits: Instance?, ref: unknown): Model?
	local kit, asset = KitRef.parse(ref)
	if not kits or not kit or not asset then
		return nil
	end
	local folder = kits:FindFirstChild(kit)
	local template = folder and folder:FindFirstChild(asset)
	return if template and template:IsA("Model") then template else nil
end

-- What a Studio author added to the copy rather than to the asset — a light, a prompt, a script
-- — moves to the fresh copy. A part never does: parts are the asset's, and a part the template
-- no longer has must go with the old version.
local function carryAdditions(placed: Model, fresh: Model)
	for _, child in placed:GetChildren() do
		if not child:IsA("BasePart") and not fresh:FindFirstChild(child.Name) then
			child.Parent = fresh
		end
	end
end

local function replace(placed: Model, template: Model)
	local fresh = template:Clone()
	fresh.Name = placed.Name
	for key, value in KitRef.mergeAttributes(placed:GetAttributes(), template:GetAttributes()) do
		fresh:SetAttribute(key, value)
	end
	for _, tag in CollectionService:GetTags(placed) do
		CollectionService:AddTag(fresh, tag)
	end
	carryAdditions(placed, fresh)
	local scale = placed:GetScale()
	if scale ~= 1 then
		fresh:ScaleTo(scale)
	end
	fresh:PivotTo(placed:GetPivot())
	fresh.Parent = placed.Parent
	placed:Destroy()
end

-- Every copy under `root`, checked against `kits`. Plain so `make kit-refresh` can run the same
-- swap in Studio's Edit datamodel.
function KitResolver.resolve(root: Instance, kits: Instance?, record: Record?): Report
	local report = { refreshed = 0, current = 0, missing = 0 }
	-- Collected first: replacing while walking would visit the fresh copies too.
	local placed: { Model } = {}
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute(Attr.Kit.Asset) ~= nil then
			table.insert(placed, descendant)
		end
	end
	for _, copy in placed do
		local ref = copy:GetAttribute(Attr.Kit.Asset)
		local template = findTemplate(kits, ref)
		if not template then
			report.missing += 1
			if record then
				record("kits", "missing-template", "a placed kit asset names no template", {
					ref = tostring(ref),
					path = copy:GetFullName(),
				})
			end
		elseif KitRef.needsRefresh(copy:GetAttribute(Attr.Kit.Version), template:GetAttribute(Attr.Kit.Version)) then
			replace(copy, template)
			report.refreshed += 1
		else
			report.current += 1
		end
	end
	return report
end

-- Before any feature reads the world: the Run's WorldBuilder clones arenas out of Workspace.Maps,
-- and a stale copy cloned there would be stale in every room.
function KitResolver.start(deps: { record: Record? })
	local report = KitResolver.resolve(workspace, ReplicatedStorage:FindFirstChild("Kits"), deps.record)
	if deps.record and (report.refreshed > 0 or report.missing > 0) then
		deps.record("kits", "resolved", "placed kit assets checked", report)
	end
end

return KitResolver
