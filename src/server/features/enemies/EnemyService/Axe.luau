--!strict
--[[
	The axe Centinela's thrown battle-axe: the throw itself, and the axe left embedded in the floor
	when it misses, which the enemy must run back and pick up (`Motion` steps the retrieve). The
	flight is an ordinary entry in the projectile list, stepped by `Projectiles`. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local Remotes = require(Shared.core.Net.Remotes)
local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local Axe = {}

-- The dropped axe is kept this far clear of walls and props so it is always reachable.
local DROPPED_CLEARANCE_RADIUS = 1.8
-- The throw leaves the hand this far in front of the enemy, a little above shot height.
local THROW_SPAWN_OFFSET = 2.2
local THROW_HEIGHT_OFFSET = 0.5
-- Extra seconds of life past the time to cover `maxDistance`, so the distance check ends the
-- flight rather than the timer.
local THROW_LIFE_MARGIN = 0.5
-- The blade plane is rolled this far so the crescent reads from the isometric camera.
-- `Projectiles` spins the axe in the same tilted plane.
local BLADE_TILT_DEGREES = 76
Axe.BLADE_TILT_DEGREES = BLADE_TILT_DEGREES

local ctx: Types.Context = nil :: any
local projectiles: { Types.Projectile } = nil :: any

function Axe.init(context: Types.Context)
	ctx = context
	projectiles = context.projectiles
end

function Axe.clearDroppedAxe(enemy: Enemy)
	if enemy.droppedAxePart then
		enemy.droppedAxePart:Destroy()
		enemy.droppedAxePart = nil
	end
	enemy.droppedAxePos = nil
	enemy.axeInFlight = false
end

local function cloneBattleAxe(): (Model?, BasePart?)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild("EnemyBattleAxe")
	if not template or not template:IsA("Model") then
		return nil, nil
	end
	local axe = template:Clone()
	local pivot = axe.PrimaryPart or axe:FindFirstChild("Pivot")
	if not pivot or not pivot:IsA("BasePart") then
		axe:Destroy()
		return nil, nil
	end
	axe.PrimaryPart = pivot
	axe.WorldPivot = pivot.CFrame
	for _, desc in ipairs(axe:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	return axe, pivot
end

function Axe.createDroppedAxe(pos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "DroppedEnemyAxe"
	local safeXZ = Common.clampEnemyPos(pos, DROPPED_CLEARANCE_RADIUS)
	local base = Vector3.new(safeXZ.X, 0, safeXZ.Z)

	-- Soft glowing pickup field on the floor so players & the unarmed enemy spot the dropped axe.
	local ring = Instance.new("Part")
	ring.Name = "PickupRing"
	ring.Shape = Enum.PartType.Block
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.ForceField
	ring.Color = Color3.fromRGB(255, 145, 55)
	ring.Transparency = 0.35
	ring.Size = Vector3.new(4.4, 0.22, 4.4)
	ring.CFrame = CFrame.new(base.X, 0.12, base.Z)
	Common.attachSphereMesh(ring)
	ring.Parent = m

	-- Clone the real `.rbxmx` battle-axe embedded blade-first diagonally into the arena floor.
	local axeModel = cloneBattleAxe()
	if axeModel then
		axeModel.Name = "DroppedAxeModel"
		axeModel:PivotTo(CFrame.new(base.X, 1.35, base.Z) * CFrame.Angles(math.rad(-72), math.rad(25), math.rad(16)))
		axeModel.Parent = m
	end

	m.Parent = ctx.folder
	return m
end

function Axe.throwAxe(enemy: Enemy, target: BasePart, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local aim = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	if aim.Magnitude < 1e-3 then
		return
	end
	local dir = aim.Unit
	local atk = attack or Common.activePhaseSpec(enemy).attacksById.axeThrow
	local speed = (atk and atk.projectileSpeed) or 54
	local damage = (atk and atk.damage) or 18
	local maxDist = (atk and atk.params.maxDistance) or 40
	local spawnPos = Vector3.new(
		origin.X + dir.X * THROW_SPAWN_OFFSET,
		Config.PROJECTILE_HEIGHT + THROW_HEIGHT_OFFSET,
		origin.Z + dir.Z * THROW_SPAWN_OFFSET
	)

	enemy.axeInFlight = true
	enemy.model:SetAttribute(Attr.Enemy.AxeThrown, true)

	local folder = ctx.folder
	local axeModel, pivot = cloneBattleAxe()
	local part: BasePart
	if axeModel and pivot then
		axeModel.Name = "ThrownAxe"
		axeModel:PivotTo(CFrame.lookAt(spawnPos, spawnPos + dir) * CFrame.Angles(0, 0, math.rad(BLADE_TILT_DEGREES)))
		axeModel.Parent = folder
		part = pivot
	else
		local fallback = Instance.new("Part")
		fallback.Name = "ThrownAxe"
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanQuery = false
		fallback.CanTouch = false
		fallback.Material = Enum.Material.Neon
		fallback.Color = Color3.fromRGB(255, 92, 46)
		fallback.Size = Vector3.new(0.4, 1.4, 2.6)
		fallback.CFrame = CFrame.lookAt(spawnPos, spawnPos + dir)
		fallback.Parent = folder
		part = fallback
	end

	table.insert(projectiles, {
		part = part,
		model = axeModel,
		position = spawnPos,
		velocity = dir * speed,
		expiresAt = Common.now() + (maxDist / math.max(speed, 1)) + THROW_LIFE_MARGIN,
		damage = damage,
		reflected = false,
		isTracer = false,
		isAxe = true,
		originPos = spawnPos,
		maxDistance = maxDist,
		spinAngle = 0,
		canParry = true,
		shooter = enemy,
	})
	if enemy.hasJoints then
		Remotes.EnemyAnim:FireAllClients("strike", enemy.model, "axe")
	end
	Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", origin)
end

return Axe
