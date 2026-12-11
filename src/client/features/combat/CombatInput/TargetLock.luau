--!strict
--[[
	The client half of the soft target lock: reads the living enemy bodies out of `World.Enemies`
	and the locked one out of the shared context, and lets `shared/features/combat/Targeting`
	choose between them. The choice is pure and self-tested there; this file is the instance reads.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Melee = require(Shared.features.combat.Melee)
local Targeting = require(Shared.features.combat.Targeting)

local Context = require(script.Parent.Context)

local TargetLock = {}

local ctx: Context.Context = nil :: any

function TargetLock.init(context: Context.Context)
	ctx = context
end

-- Snapshots every living enemy body in `World.Enemies` as flat targets for `Melee.pickTarget`.
local function enemyTargets(): ({ Melee.Target }, { BasePart })
	local targets: { Melee.Target } = {}
	local bodies: { BasePart } = {}
	local world = workspace:FindFirstChild("World")
	local enemies = world and world:FindFirstChild("Enemies")
	if not enemies then
		return targets, bodies
	end
	for _, model in ipairs(enemies:GetChildren()) do
		if model:GetAttribute(Attr.Enemy.SmokeCloaked) == true then
			continue
		end
		local enemyBody = model:FindFirstChild("Body")
		if enemyBody and enemyBody:IsA("BasePart") then
			local radius = Targeting.bodyRadius(enemyBody.Size)
			table.insert(targets, { position = enemyBody.Position, radius = radius })
			table.insert(bodies, enemyBody)
		end
	end
	return targets, bodies
end

-- Resolves the attack/ability target: keeps `lockedTarget` while neutral (`moveDir == nil`) or
-- steering in its general direction (`TARGET_LOCK_CONE`); steering any other direction drops the
-- lock immediately and picks a new target in `moveDir` (or ends the lock if none is there).
function TargetLock.selectTarget(
	root: BasePart,
	moveDir: Vector3?,
	fallbackFacing: Vector3,
	clock: number
): (Melee.TargetPick?, BasePart?)
	local targets, bodies = enemyTargets()
	local preferredIndex: number? = nil
	local lockAlive =
		Targeting.isLockAlive(ctx.activeAction ~= nil, clock, ctx.lastEngageAt, Config.TARGET_LOCK_DURATION)
	local lockedTarget = ctx.lockedTarget
	if lockedTarget and lockAlive and lockedTarget:IsDescendantOf(workspace) then
		preferredIndex = table.find(bodies, lockedTarget)
	end
	local pick = Targeting.choose({
		origin = root.Position,
		moveDir = moveDir,
		fallbackFacing = fallbackFacing,
		targets = targets,
		preferredIndex = preferredIndex,
		range = Config.AIM_ASSIST_RANGE,
		cone = Config.AIM_ASSIST_CONE,
		angleWeight = Config.AIM_ASSIST_ANGLE_WEIGHT,
		lockCone = Config.TARGET_LOCK_CONE,
	})
	local targetBody: BasePart? = if pick then bodies[pick.index] else nil
	return pick, targetBody
end

-- Resolves the attack/ability target in Mouse Aim mode using the cursor ray direction & floor point.
-- When `assistEnabled` is false, returns `nil, nil` so attacks swing strictly along `cursorDir`.
function TargetLock.selectCursorTarget(
	root: BasePart,
	cursorDir: Vector3,
	cursorPoint: Vector3?,
	clock: number,
	assistEnabled: boolean
): (Melee.TargetPick?, BasePart?)
	if not assistEnabled then
		return nil, nil
	end
	local targets, bodies = enemyTargets()
	local preferredIndex: number? = nil
	local lockAlive =
		Targeting.isLockAlive(ctx.activeAction ~= nil, clock, ctx.lastEngageAt, Config.TARGET_LOCK_DURATION)
	local lockedTarget = ctx.lockedTarget
	if lockedTarget and lockAlive and lockedTarget:IsDescendantOf(workspace) then
		preferredIndex = table.find(bodies, lockedTarget)
	end
	local pick = Targeting.chooseCursor({
		origin = root.Position,
		cursorDir = cursorDir,
		cursorPoint = cursorPoint,
		targets = targets,
		preferredIndex = preferredIndex,
		range = Config.AIM_ASSIST_RANGE,
		cone = Config.MOUSE_AIM_ASSIST_CONE,
		lockCone = Config.MOUSE_AIM_LOCK_CONE,
		angleWeight = Config.AIM_ASSIST_ANGLE_WEIGHT,
		hoverPad = Config.MOUSE_AIM_HOVER_PAD,
		assistEnabled = assistEnabled,
	})
	local targetBody: BasePart? = if pick then bodies[pick.index] else nil
	return pick, targetBody
end

return TargetLock
