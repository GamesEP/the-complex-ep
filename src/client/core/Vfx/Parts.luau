--!strict
--[[
	Anchored, collision-free, query-free VFX part builders, bone-preserving skinned silhouettes,
	prefab template lookup, and segment/list helpers. See docs/combat.md, "Effect primitives".
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Diagnostics = require(script.Parent.Parent.Diagnostics)
local MeshBatch = require(script.Parent.Parent.MeshBatch)
local Types = require(script.Parent.Types)

local Parts = {}

local DEFAULT_PART_TRANSPARENCY = 0.25
local DEFAULT_LIFETIME_GRACE = 0.04
local SILHOUETTE_SKIP_TRANSPARENCY = 0.95
local SILHOUETTE_LIFETIME_GRACE = 0.05
local MIN_VECTOR_MAGNITUDE = 1e-3
local MIN_SEGMENT_LENGTH = 0.05

local templateCache: { [string]: Model } = {}

-- The flags every VFX part shares. CanQuery off is load-bearing, not tidiness: without it a
-- raycast or spatial query lands on the effect instead of whatever is behind it.
function Parts.inertPart(): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Looks up a tracked `.rbxmx` VFX prefab under `ReplicatedStorage.Models`, reporting a diagnostic
-- fault once on a miss rather than silently returning `nil`.
function Parts.getModelTemplate(name: string): Model?
	local cached = templateCache[name]
	if cached and cached.Parent then
		return cached
	end
	local models = ReplicatedStorage:FindFirstChild("Models")
	local found = models and models:FindFirstChild(name)
	if found and found:IsA("Model") then
		templateCache[name] = found
		return found
	end
	Diagnostics.fault("vfx", "missing-prefab", `VFX prefab model "{name}" not found under ReplicatedStorage.Models`, {
		prefab = name,
	})
	return nil
end

function Parts.flatUnit(direction: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	return if flat.Magnitude > MIN_VECTOR_MAGNITUDE then flat.Unit else (fallback or Vector3.new(0, 0, -1))
end

-- Creates an inert VFX part from a typed spec: smooth sphere-meshed unless `shape` is given or
-- `smooth == false`.
function Parts.part(spec: Types.PartSpec): Part
	local p = Parts.inertPart()
	if spec.name then
		p.Name = spec.name
	end
	p.Material = spec.material or Enum.Material.Neon
	p.Color = spec.color
	p.Transparency = if spec.transparency ~= nil then spec.transparency else 0
	if spec.shape then
		p.Shape = spec.shape
	elseif spec.smooth ~= false then
		-- Smooth tapered ellipsoid mesh eliminates sharp 90-degree boxy edges on ribbons,
		-- lightning bolts, shockwave rims, sparks, and slash arcs.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	if spec.size then
		p.Size = spec.size
	end
	if spec.cframe then
		p.CFrame = spec.cframe
	end
	p.Parent = spec.parent or workspace
	return p
end

-- Spawns a smooth tapered ellipsoid part (zero boxy or pointed edges) for silky arcs, trails,
-- shockwave rims, and energy streaks.
function Parts.smoothPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	return Parts.part({
		size = size,
		cframe = cframe,
		color = color,
		transparency = transparency,
		smooth = true,
	})
end

function Parts.spawnTweenedPart(spec: Types.TweenedPartSpec): Part
	local part = Parts.part({
		size = spec.size,
		cframe = spec.cframe,
		color = spec.color,
		shape = if spec.smooth then nil else spec.shape,
		smooth = spec.smooth == true,
		material = spec.material,
		transparency = if spec.transparency ~= nil then spec.transparency else DEFAULT_PART_TRANSPARENCY,
	})
	local info =
		TweenInfo.new(spec.duration, spec.style or Enum.EasingStyle.Quad, spec.direction or Enum.EasingDirection.Out)
	TweenService:Create(part, info, spec.goal):Play()
	Debris:AddItem(part, spec.lifetime or (spec.duration + DEFAULT_LIFETIME_GRACE))
	return part
end

-- Stretches `part` along the segment p0 -> p1 (its local Z), `thickness` square in cross-section.
function Parts.positionSegment(part: Part, p0: Vector3, p1: Vector3, thickness: number)
	local delta = p1 - p0
	local len = delta.Magnitude
	if len < MIN_VECTOR_MAGNITUDE then
		part.Size = Vector3.new(thickness, thickness, MIN_SEGMENT_LENGTH)
		part.CFrame = CFrame.new(p0)
		return
	end
	local mid = (p0 + p1) * 0.5
	part.Size = Vector3.new(thickness, thickness, len)
	part.CFrame = CFrame.lookAt(mid, p1)
end

local function cloneMeshSilhouette(desc: MeshPart): BasePart
	local boneTransforms: { [string]: CFrame } = {}
	for _, b in ipairs(desc:GetDescendants()) do
		if b:IsA("Bone") then
			boneTransforms[b.Name] = b.Transform
		end
	end
	local clonedMesh = desc:Clone()
	for _, ch in ipairs(clonedMesh:GetChildren()) do
		if not ch:IsA("Bone") then
			ch:Destroy()
		end
	end
	for _, b in ipairs(clonedMesh:GetDescendants()) do
		if b:IsA("Bone") then
			local tf = boneTransforms[b.Name]
			if tf then
				b.Transform = tf
			end
		end
	end
	clonedMesh.TextureID = ""
	return clonedMesh
end

-- Spawns a translucent neon silhouette of a model's current pose that fades to transparent and
-- self-cleans via Debris. Preserves skinned `MeshPart` bones and live `Bone.Transform` poses
-- (for Gothic rigs) as well as `Part` shapes.
function Parts.silhouette(spec: Types.SilhouetteSpec)
	local skipAlpha = spec.skipTransparency or SILHOUETTE_SKIP_TRANSPARENCY
	local skipName = spec.skipName
	local tweenInfo = TweenInfo.new(spec.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local ghost = Instance.new("Model")
	ghost.Name = spec.name
	local skinned = false
	for _, desc in ipairs(spec.model:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Transparency < skipAlpha and desc.Name ~= skipName then
			local copy: BasePart
			if desc:IsA("MeshPart") then
				copy = cloneMeshSilhouette(desc)
				skinned = true
			else
				local p = Instance.new("Part")
				if desc:IsA("Part") then
					p.Shape = desc.Shape
				end
				p.Size = desc.Size
				copy = p
			end
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = false
			copy.Material = Enum.Material.Neon
			copy.Color = spec.color
			copy.Transparency = spec.transparency
			copy.CFrame = desc.CFrame
			copy.Parent = ghost
			TweenService:Create(copy, tweenInfo, { Transparency = 1 }):Play()
		end
	end
	if skinned then
		-- An afterimage appears, fades and goes; in the shared batch each step rebuilt every enemy.
		MeshBatch.isolate(ghost)
	end
	ghost.Parent = spec.parent or workspace
	Debris:AddItem(ghost, spec.lifetime or (spec.duration + SILHOUETTE_LIFETIME_GRACE))
end

-- Destroys every part in `list` that is still parented. Leaves the list itself alone; clearing
-- the caller's reference is the caller's job.
function Parts.destroyPartList(list: { any }?)
	if not list then
		return
	end
	for _, p in ipairs(list) do
		if p.Parent then
			p:Destroy()
		end
	end
end

return Parts
