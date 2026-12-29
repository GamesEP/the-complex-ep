--!strict
--[[
	The helpers every part of EnemyService uses: moving an enemy, keeping it in the room, replicating
	its phase, its telegraph highlight, and clearing the per-action fields an interrupt leaves
	behind. A leaf: it requires no other submodule. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Brain = require(Shared.features.enemies.Brain)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local Common = {}

local WALL_MARGIN = Config.ENEMY_WALL_MARGIN
local PHANTOM_FINISHER_OFFSET = Config.PHANTOM_FINISHER_OFFSET
local DEFAULT_FLAT_DIR = Vector3.new(0, 0, -1)

-- The server-owned burst every player sees: how opaque it starts, how long it grows and fades,
-- and when the part is destroyed (just after the tween ends).
local BURST_TRANSPARENCY = 0.18
local BURST_TWEEN_SECONDS = 0.32
local BURST_LIFETIME = 0.35

local TELEGRAPH_DEFAULT_COLOR = Color3.fromRGB(255, 190, 85)
local TELEGRAPH_FILL_TRANSPARENCY = 0.72
local TELEGRAPH_OUTLINE_TRANSPARENCY = 0.08

Common.WALL_MARGIN = WALL_MARGIN
Common.DEFAULT_FLAT_DIR = DEFAULT_FLAT_DIR

local ctx: Types.Context = nil :: any
local grid: typeof(ctx.grid) = nil :: any

function Common.init(context: Types.Context)
	ctx = context
	grid = context.grid
end

function Common.now(): number
	return workspace:GetServerTimeNow()
end

-- The stun an attacker takes when `player` parries it.
function Common.stunParried(enemy: Enemy, player: Player)
	ctx.api.stun(enemy, Config.PARRY_STUN_SECONDS + PermanentStats.of(player).parryStunSeconds)
end

-- Moves an enemy cleanly: rigged Motor6D models only update `Body.CFrame` so the client's
-- 60 FPS `Motor6D.C0` limb animations are never overwritten by server replication.
local function moveEnemy(enemy: Enemy, nextCFrame: CFrame)
	if enemy.hasJoints then
		enemy.body.CFrame = nextCFrame
	else
		enemy.model:PivotTo(nextCFrame)
	end
end
Common.moveEnemy = moveEnemy

local function activePhaseSpec(enemy: Enemy): EnemySpecs.ResolvedPhaseSpec
	return enemy.spec.phases[enemy.state.bossPhase] or enemy.spec.phases[1]
end
Common.activePhaseSpec = activePhaseSpec

function Common.enemyBaseY(enemy: Enemy): number
	return enemy.spec.size.Y / 2 + (enemy.spec.hoverHeight or 0)
end

function Common.syncPhase(enemy: Enemy, t: number)
	local state = enemy.state
	local activeAtk = if state.activeAttackId then activePhaseSpec(enemy).attacksById[state.activeAttackId] else nil
	enemy.model:SetAttribute(Attr.Enemy.Phase, state.phase)
	enemy.model:SetAttribute(Attr.Enemy.PhaseStartedAt, t)
	enemy.model:SetAttribute(Attr.Enemy.PhaseDuration, math.max((state.endsAt or 0) - t, 0))
	enemy.model:SetAttribute(Attr.Enemy.AttackPose, EnemySpecs.attackPoseForStage(activeAtk, state.stage))
end

function Common.resetBrainPreservingPhase(enemy: Enemy, t: number)
	local keepPhase = enemy.state.bossPhase
	local phaseSpec = enemy.spec.phases[keepPhase] or enemy.spec.phases[1]
	enemy.state = Brain.initial(t, phaseSpec, keepPhase)
end

-- Resolves the active arena layout's obstacle table dynamically whenever RunDirector swaps arenas.
local function activeObstacles(): { Arena.Obstacle }
	local worldRef = ctx.worldRef
	return Config.getArenaObstacles(worldRef and worldRef:GetAttribute(Attr.World.ArenaModel))
end
Common.activeObstacles = activeObstacles

-- Keeps any enemy (or grab hold point) strictly inside the room perimeter and outside every
-- solid arena structure/prop (pillars, bunkers, cryo tanks, crates, consoles, racks, pallets).
local function clampEnemyPos(candidate: Vector3, radius: number, extraMargin: number?): Vector3
	local margin = WALL_MARGIN + (extraMargin or 0)
	local obstacles = activeObstacles()
	local clamped = Arena.clamp(candidate, Config.ROOM_SIZE, margin)
	local cleared = Arena.avoidObstacles(clamped, radius, obstacles)
	local finalPos = Arena.clamp(cleared, Config.ROOM_SIZE, margin)
	-- If avoiding a wall-adjacent pillar pushed us past the room wall and clamping pushed us
	-- back into the pillar, nudge inward toward arena center until clear.
	if Arena.hitsObstacle(finalPos, radius, obstacles) then
		local inward = Vector3.new(-finalPos.X, 0, -finalPos.Z)
		local dir = if inward.Magnitude > 1e-3 then inward.Unit else Vector3.new(0, 0, 1)
		for stepIdx = 1, 8 do
			local probe = Arena.clamp(finalPos + dir * (stepIdx * 2.5), Config.ROOM_SIZE, margin)
			if not Arena.hitsObstacle(probe, radius, obstacles) then
				return probe
			end
		end
	end
	return finalPos
end
Common.clampEnemyPos = clampEnemyPos

function Common.randomHeading(): Vector3
	local angle = math.random() * math.pi * 2
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

local function flatDirTo(from: Vector3, to: Vector3, fallback: Vector3?): Vector3
	local delta = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if delta.Magnitude > 1e-3 then
		return delta.Unit
	end
	return fallback or DEFAULT_FLAT_DIR
end
Common.flatDirTo = flatDirTo

function Common.flatDirOrFacing(from: Vector3, to: Vector3, body: BasePart): Vector3
	local look = body.CFrame.LookVector
	local facing = Vector3.new(look.X, 0, look.Z)
	return flatDirTo(from, to, if facing.Magnitude > 1e-3 then facing.Unit else nil)
end

function Common.placeAndTrack(enemy: Enemy, pos: Vector3, lookAtPos: Vector3)
	local nextCFrame = if (lookAtPos - pos).Magnitude > 1e-3 then CFrame.lookAt(pos, lookAtPos) else CFrame.new(pos)
	moveEnemy(enemy, nextCFrame)
	grid:move(enemy, pos.X, pos.Z)
end

function Common.phantomFinisherPos(enemy: Enemy, position: Vector3, targetRoot: BasePart): Vector3
	local look = targetRoot.CFrame.LookVector
	local backFlat = Vector3.new(-look.X, 0, -look.Z)
	local fallback = if backFlat.Magnitude > 1e-3 then backFlat.Unit else DEFAULT_FLAT_DIR
	local offsetDir = flatDirTo(targetRoot.Position, position, fallback)
	return clampEnemyPos(targetRoot.Position + offsetDir * PHANTOM_FINISHER_OFFSET, enemy.radius)
end

local function attachSphereMesh(part: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end
Common.attachSphereMesh = attachSphereMesh

-- A short-lived visual the server owns, so every player sees it. Passing a distinct
-- `verticalRadius` renders a non-uniform oval via SpecialMesh (PartType.Ball clamps to a sphere).
function Common.burst(position: Vector3, radius: number, color: Color3, verticalRadius: number?)
	local part = Instance.new("Part")
	local heightRadius = verticalRadius or radius
	if math.abs(heightRadius - radius) > 1e-3 then
		part.Shape = Enum.PartType.Block
		attachSphereMesh(part)
	else
		part.Shape = Enum.PartType.Ball
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Transparency = BURST_TRANSPARENCY
	part.Size = Vector3.one * 2
	part.Position = position
	part.Parent = ctx.folder
	local targetSize = Vector3.new(radius * 2, heightRadius * 2, radius * 2)
	TweenService:Create(
		part,
		TweenInfo.new(BURST_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = targetSize, Transparency = 1 }
	):Play()
	task.delay(BURST_LIFETIME, function()
		part:Destroy()
	end)
end

local function setTelegraph(enemy: Enemy, on: boolean, color: Color3?)
	-- Crisp zero-bloom Highlight outline while telegraphing an attack or ability (never turns the
	-- whole body Neon, which over-blooms under AgX tonemapping). Destroyed immediately when off so
	-- active Highlights stay well under Roblox's 31-instance limit.
	local existing = enemy.model:FindFirstChild("TelegraphHighlight")
	if not on then
		if existing then
			existing:Destroy()
		end
		return
	end
	local tint = color or TELEGRAPH_DEFAULT_COLOR
	local hl: Highlight
	if existing and existing:IsA("Highlight") then
		hl = existing
	else
		hl = Instance.new("Highlight")
		hl.Name = "TelegraphHighlight"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = TELEGRAPH_FILL_TRANSPARENCY
		hl.OutlineTransparency = TELEGRAPH_OUTLINE_TRANSPARENCY
		hl.Parent = enemy.model
	end
	hl.FillColor = tint
	hl.OutlineColor = tint
end
Common.setTelegraph = setTelegraph

local function clearBossEffects(enemy: Enemy)
	enemy.myDashDir = nil
	enemy.myDashHit = nil
	enemy.mySweepBaseDir = nil
	table.clear(enemy.mySweepHitAt)
	enemy.gonGravityPos = nil
	if enemy.gonGravityRing and enemy.gonGravityRing.Parent then
		enemy.gonGravityRing:Destroy()
	end
	enemy.gonGravityRing = nil
	if enemy.gonGravityCore and enemy.gonGravityCore.Parent then
		enemy.gonGravityCore:Destroy()
	end
	enemy.gonGravityCore = nil
	if enemy.model and enemy.model.Parent then
		enemy.model:SetAttribute(Attr.Enemy.MyDashDir, nil)
		enemy.model:SetAttribute(Attr.Enemy.SweepDir, nil)
		enemy.model:SetAttribute(Attr.Enemy.SweepActive, false)
	end
end
Common.clearBossEffects = clearBossEffects

function Common.clearActionState(enemy: Enemy, opts: Types.ClearActionOpts?)
	enemy.burstLeft = 0
	enemy.lungeDirection = nil
	enemy.beamDirection = nil
	enemy.beamLocked = false
	if opts and opts.clearRush then
		enemy.rushDirection = nil
		enemy.rushHit = nil
	end
	if opts and opts.clearPhantom then
		enemy.phantomOrigin = nil
		enemy.phantomTarget = nil
		enemy.phantomStepIndex = 0
	end
	if opts and opts.clearBoss then
		enemy.bossConeDir = nil
		enemy.bossLeapOrigin = nil
		enemy.bossLeapTarget = nil
		clearBossEffects(enemy)
		enemy.model:SetAttribute(Attr.Enemy.BossConeDir, nil)
		enemy.model:SetAttribute(Attr.Enemy.BossLeapTarget, nil)
	end
	enemy.model:SetAttribute(Attr.Enemy.BeamDir, nil)
	enemy.model:SetAttribute(Attr.Enemy.BeamLocked, false)
	enemy.model:SetAttribute(Attr.Enemy.ParryTelegraph, false)
	enemy.model:SetAttribute(Attr.Enemy.AlertIcon, false)
	enemy.model:SetAttribute(Attr.Enemy.SlamRadius, nil)
	if opts and opts.clearTelegraph then
		setTelegraph(enemy, false)
	end
end

-- Back to its standing height: whatever cut a leap or a dive short left it in the air, and nothing
-- else brings it down.
function Common.settleOnGround(enemy: Enemy)
	local baseY = Common.enemyBaseY(enemy)
	local pos = enemy.body.Position
	if math.abs(pos.Y - baseY) > 0.05 then
		moveEnemy(enemy, CFrame.new(pos.X, baseY, pos.Z) * enemy.body.CFrame.Rotation)
		grid:move(enemy, pos.X, pos.Z)
	end
end

-- Reports the health a hit took; `before` is what it found. Never the overkill, nor what a boss's
-- phase shift gave back.
function Common.reportDamage(enemy: Enemy, before: number, by: Player?)
	local lost = before - math.max(enemy.health, 0)
	local onDamaged = ctx.onDamaged
	if onDamaged and lost > 0 then
		onDamaged(lost, enemy.spec.isBoss == true, by)
	end
end

-- The kind of the enemy whose hit is landing, nil when none is.
function Common.attackerKind(): string?
	return ctx.attackerKind
end

return Common
