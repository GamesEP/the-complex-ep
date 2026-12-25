--!strict
--[[
	Client-side death-collapse clones for both Motor6D and skinned Gothic enemy rigs.

	Clones the `.rbxmx` template into the client-only corpse folder outside `World.Enemies` so
	target-locking (`CombatInput`) never latches onto a collapsing enemy, then poses and fades
	each clone every frame until it is destroyed. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local EnemyAnim = require(Shared.features.enemies.EnemyAnim)
local GothicRig = require(Shared.features.enemies.GothicRig)

local Client = script:FindFirstAncestor("Client")
local MeshBatch = require(Client.core.MeshBatch)

local Types = require(script.Parent.Types)
local EnemyShadows = require(script.Parent.EnemyShadows)
local RigPose = require(script.Parent.RigPose)

local EnemyDeaths = {}

-- Glowing visors and blades are dulled to this on death so a fallen unit reads as defeated.
local DEATH_EXTINGUISHED_COLOR = Color3.fromRGB(70, 35, 35)
local DEATH_SURFACE_COLOR = Color3.fromRGB(120, 100, 100)
local DEATH_MIN_DURATION = 0.05

local applyPose = RigPose.applyPose
local applyBonePose = RigPose.applyBonePose

local getCorpseFolder: () -> Folder = nil :: any
local deaths: { Types.DeathAnim } = nil :: any

function EnemyDeaths.init(context: Types.Context)
	getCorpseFolder = context.getCorpseFolder
	deaths = context.deaths
end

-- Death clones go outside `World.Enemies` so target-locking (`CombatInput`) never latches onto a
-- collapsing enemy; `step` poses and fades them.
function EnemyDeaths.spawn(modelName: string, cframe: CFrame)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if not template or not template:IsA("Model") then
		return
	end
	local clone = template:Clone()
	local body = clone.PrimaryPart or clone:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		clone:Destroy()
		return
	end
	clone.PrimaryPart = body
	body.CFrame = cframe
	if clone:GetAttribute(Attr.Enemy.SkinnedRig) ~= nil then
		MeshBatch.isolate(clone)
	end
	EnemyShadows.applyToCorpse(clone)
	clone.Parent = getCorpseFolder()

	local joints = RigPose.collectJoints(clone, body)
	local bones = RigPose.collectBones(clone)
	local parts: { { part: BasePart, baseTransparency: number } } = {}
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			-- Extinguish glowing visors/blades on death so fallen units read immediately as defeated.
			if desc.Material == Enum.Material.Neon then
				desc.Material = Enum.Material.SmoothPlastic
				desc.Color = DEATH_EXTINGUISHED_COLOR
			end
			local sa = desc:FindFirstChildWhichIsA("SurfaceAppearance")
			if sa then
				sa.Color = DEATH_SURFACE_COLOR
			end
			table.insert(parts, { part = desc, baseTransparency = desc.Transparency })
		end
	end

	local deathScaleAttr = clone:GetAttribute(Attr.Enemy.BoneScale)
	local deathGothic = GothicRig.profile(clone:GetAttribute(Attr.Enemy.SkinnedRig))
	table.insert(deaths, {
		model = clone,
		body = body,
		baseCFrame = cframe,
		joints = joints,
		bones = bones,
		gothic = deathGothic,
		boneScale = if type(deathScaleAttr) == "number" and deathScaleAttr > 0 then deathScaleAttr else 1,
		parts = parts,
		startedAt = os.clock(),
		duration = Config.ENEMY_DEATH_ANIM_SECONDS,
	})
end

-- Advance client-side death collapses and clean them up once faded out.
function EnemyDeaths.step(clock: number)
	for i = #deaths, 1, -1 do
		local d = deaths[i]
		local u = (clock - d.startedAt) / math.max(d.duration, DEATH_MIN_DURATION)
		if u >= 1 or not d.model.Parent then
			d.model:Destroy()
			table.remove(deaths, i)
		else
			local fadeAlpha: number
			if d.gothic and #d.bones > 0 then
				local bonePose, boneFade = GothicRig.deathPose(d.gothic, u)
				d.body.CFrame = d.baseCFrame
				applyBonePose(d.bones, bonePose, d.boneScale)
				fadeAlpha = boneFade
			else
				local rootDelta, limbs, motorFade = EnemyAnim.deathPose(u)
				d.body.CFrame = d.baseCFrame * rootDelta
				applyPose(d.joints, limbs)
				fadeAlpha = motorFade
			end
			if fadeAlpha > 0 then
				for _, entry in ipairs(d.parts) do
					entry.part.Transparency = entry.baseTransparency + (1 - entry.baseTransparency) * fadeAlpha
				end
			end
		end
	end
end

return EnemyDeaths
