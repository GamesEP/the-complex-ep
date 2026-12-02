--!strict
--[[
	Client-side procedural animator for rigged `.rbxmx` enemies (walking, weapon-specific attack
	windup/strike, and client-side death collapse clones).

	Drives `Motor6D.C0` on `RenderStepped` for every enemy model in `World.Enemies` whose `Body`
	carries `Group`-tagged Motor6Ds (`torso`, `head`, `leftLeg`, `rightLeg`, `leftArm`, `rightArm`).
	Because the server only updates `Body.CFrame` (and phase attributes), limb animation runs at
	60 FPS with zero Humanoid overhead and zero server-replication jitter.

	Death animations clone the `.rbxmx` template into a client-only folder outside `World.Enemies`
	so target-locking (`CombatInput`) never latches onto a collapsing enemy. See docs/combat.md.

	This module owns the state and the frame; the work is in its children:
	  RigPose          Motor6D joints and skinned Gothic bones, target pose, applying a pose
	  EnemyTelegraphs  per-frame attack telegraphs
	  EnemyOverlays    per-frame alert, stun, axe, parry and Paso Fantasma overlays
	  EnemyVfx         one-shot effects and ballistics
	  EnemyDeaths      client-side death-collapse clones
	  ToxicPools       hazard-zone acid pools
	Each child that holds state gets it through `context` at require time below.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local EnemyAnim = require(Shared.features.enemies.EnemyAnim)
local GothicRig = require(Shared.features.enemies.GothicRig)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local Types = require(script.Types)
local RigPose = require(script.RigPose)
local ToxicPools = require(script.ToxicPools)
local EnemyVfx = require(script.EnemyVfx)
local EnemyDeaths = require(script.EnemyDeaths)
local EnemyTelegraphs = require(script.EnemyTelegraphs)
local EnemyOverlays = require(script.EnemyOverlays)

type Rig = Types.Rig

local EnemyAnimator = {}

-- Walk cycle: stride reaches full length at this ground speed (studs/s), eased in over
-- ~1/SPEED_SMOOTHING s, and never drops below MIN_STRIDE so an idle enemy still breathes.
local FULL_STRIDE_SPEED = 12
local SPEED_SMOOTHING = 10
local MIN_STRIDE = 0.35
-- Pose blend per second of frame time (clamped to a full snap).
local POSE_BLEND_RATE = 18
-- The opening of a ranged recoil snaps rather than blends, so the kick never blurs out.
local RECOIL_SNAP_SECONDS = 0.09
-- How long to wait for a replicating enemy's `Body`, and for a rebuilt World's `Enemies`.
local BODY_WAIT_SECONDS = 5
local ENEMIES_WAIT_SECONDS = 5

local rigs: { [Model]: Rig } = {}
local toxicPools: { [BasePart]: Types.ToxicPoolRig } = {}
local ballistics: { Types.BallisticChunk } = {}
local deaths: { Types.DeathAnim } = {}
local corpseFolder: Folder? = nil

-- Every per-rig VFX field `detachEnemy` must clear. A field added to `Rig` and missing here
-- outlives its enemy in the corpse folder.
local RIG_SINGLE_VFX_FIELDS = {
	"spinRing",
	"beamGuide",
	"beamOrb",
	"parryGlint",
	"slamOuter",
	"slamInner",
	"bossLeapOuter",
	"bossLeapInner",
	"bossNovaRing",
	"alertGui",
	"contactAura",
	"contactLight",
	"bossSweepBeam",
	"bossDashLine",
	"phantomBodyTrail",
	"phantomBladeTrail",
}

local RIG_LIST_VFX_FIELDS = {
	"spinTrails",
	"spinSparks",
	"spinRimSegs",
	"bossConeArc",
	"stunOrbs",
	"contactArcs",
	"contactBolts",
	"contactSparks",
	"contactRingSegs",
	"phantomTrailAttachments",
}

local function getCorpseFolder(): Folder
	if corpseFolder and corpseFolder.Parent then
		return corpseFolder
	end
	local existing = workspace:FindFirstChild("_EnemyCorpses")
	if existing and existing:IsA("Folder") then
		corpseFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "_EnemyCorpses"
	f.Parent = workspace
	corpseFolder = f
	return f
end

-- Every enemy VFX part goes in the corpse folder, outside `World.Enemies`, for the same reason the
-- death clones do: target-locking must never latch onto one.
local function makeVfxPart(
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?
): Part
	return Vfx.makeVfxPart(getCorpseFolder(), name, color, material, shape, transparency, smooth)
end

local function ensureRigPart(
	rig: Rig,
	field: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local existing = (rig :: any)[field]
	if existing and existing.Parent then
		return existing
	end
	local part = makeVfxPart(name, color, material, shape, transparency);
	(rig :: any)[field] = part
	return part
end

local function clearRigPart(rig: Rig, field: string)
	local inst = (rig :: any)[field]
	if inst then
		if inst.Parent then
			inst:Destroy()
		end
		(rig :: any)[field] = nil
	end
end

local function clearRigPartList(rig: Rig, field: string)
	local list = (rig :: any)[field]
	if list then
		Vfx.destroyPartList(list);
		(rig :: any)[field] = nil
	end
end

-- Handed to every child at require time, before `start` can run a frame. The tables are never
-- reassigned, so a child holding its own reference to one always sees the live state.
local context: Types.Context = {
	rigs = rigs,
	toxicPools = toxicPools,
	ballistics = ballistics,
	deaths = deaths,
	getCorpseFolder = getCorpseFolder,
	makeVfxPart = makeVfxPart,
	ensureRigPart = ensureRigPart,
	clearRigPart = clearRigPart,
	clearRigPartList = clearRigPartList,
}
ToxicPools.init(context)
EnemyVfx.init(context)
EnemyDeaths.init(context)
EnemyTelegraphs.init(context)
EnemyOverlays.init(context)

-- Hoisted so the per-rig frame below reads locals, not a module table per enemy per frame.
local WINDUP_PHASES = GothicRig.WINDUP_PHASES
local resolveTargetPose = RigPose.resolveTargetPose
local applyPose = RigPose.applyPose
local stepGothicPose = RigPose.stepGothicPose
local updateBeamTelegraph = EnemyTelegraphs.updateBeamTelegraph
local updateSlamTelegraph = EnemyTelegraphs.updateSlamTelegraph
local updateSpinTrails = EnemyTelegraphs.updateSpinTrails
local updateBossTelegraphs = EnemyTelegraphs.updateBossTelegraphs
local updateVoltaicArcs = EnemyTelegraphs.updateVoltaicArcs
local updateStatusOverlays = EnemyOverlays.updateStatusOverlays
local updatePhantomTrails = EnemyOverlays.updatePhantomTrails
local stepToxicPools = ToxicPools.step
local stepBallistics = EnemyVfx.stepBallistics
local stepDeaths = EnemyDeaths.step

local function detachEnemy(inst: Instance)
	if inst:IsA("BasePart") then
		ToxicPools.detach(inst)
		return
	end
	if not inst:IsA("Model") then
		return
	end
	local rig = rigs[inst]
	if rig then
		for _, field in ipairs(RIG_SINGLE_VFX_FIELDS) do
			clearRigPart(rig, field)
		end
		for _, field in ipairs(RIG_LIST_VFX_FIELDS) do
			clearRigPartList(rig, field)
		end
		for _, conn in ipairs(rig.connections) do
			conn:Disconnect()
		end
		rigs[inst] = nil
	end
end

local function newRig(inst: Model, body: BasePart): Rig
	local kindAttr = inst:GetAttribute(Attr.Enemy.Kind)
	local weaponAttr = inst:GetAttribute(Attr.Enemy.Weapon)
	local scaleAttr = inst:GetAttribute(Attr.Enemy.BoneScale)
	local gothic = GothicRig.profile(inst:GetAttribute(Attr.Enemy.SkinnedRig))
	return {
		model = inst,
		body = body,
		kind = if type(kindAttr) == "string" then kindAttr else inst.Name,
		weapon = if type(weaponAttr) == "string" then weaponAttr else "sword",
		joints = {},
		seenMotors = {},
		bones = {},
		seenBones = {},
		boneScale = if type(scaleAttr) == "number" and scaleAttr > 0 then scaleAttr else 1,
		gothic = gothic,
		currentBonePose = if gothic then GothicRig.neutral(gothic) else {},
		boneIdleTime = math.random() * 2,
		boneWalkCycles = math.random(),
		lastWindupPhase = nil,
		connections = {},
		lastPos = body.Position,
		walkPhase = math.random() * math.pi * 2,
		speedFactor = 0,
		currentPose = EnemyAnim.neutral(),
		strikeStartedAt = -math.huge,
		fireStartedAt = -math.huge,
		lastHitCount = 0,
		hitstunStartedAt = -math.huge,
		spinRing = nil,
		spinTrails = nil,
		spinSparks = nil,
		spinRimSegs = nil,
		beamGuide = nil,
		beamOrb = nil,
		parryGlint = nil,
		slamOuter = nil,
		slamInner = nil,
		bossConeArc = nil,
		bossLeapOuter = nil,
		bossLeapInner = nil,
		bossNovaRing = nil,
		alertGui = nil,
		stunOrbs = nil,
		contactAura = nil,
		contactArcs = nil,
		contactBolts = nil,
		contactSparks = nil,
		contactRingSegs = nil,
		contactLight = nil,
		nextBoltReseedAt = 0,
		boltSeeds = {},
		bossSweepBeam = nil,
		bossDashLine = nil,
		phantomBodyTrail = nil,
		phantomBladeTrail = nil,
		phantomTrailAttachments = nil,
		lastAfterimageAt = 0,
		afterimageIndex = 0,
	}
end

local function attachEnemy(inst: Instance)
	if
		inst:IsA("BasePart") and (inst.Name == "AreaHazardOuter" or inst:GetAttribute(Attr.Hazard.HazardZone) == true)
	then
		ToxicPools.attach(inst)
		return
	end
	if not inst:IsA("Model") or rigs[inst] then
		return
	end
	-- Descendants (`Body` and its Motor6D joints) can finish replicating after `ChildAdded` fires
	-- on the client (CLAUDE.md), so wait briefly for `Body` and subscribe to late-arriving joints.
	task.spawn(function()
		local body = inst:WaitForChild("Body", BODY_WAIT_SECONDS)
		if not body or not body:IsA("BasePart") or not inst.Parent or rigs[inst] then
			return
		end
		local rig = newRig(inst, body)
		for _, child in ipairs(body:GetChildren()) do
			RigPose.registerMotor(inst, body, rig, child)
		end
		for _, desc in ipairs(inst:GetDescendants()) do
			if desc:IsA("Bone") then
				RigPose.registerBone(rig, desc)
			end
		end
		table.insert(
			rig.connections,
			body.ChildAdded:Connect(function(child)
				RigPose.registerMotor(inst, body, rig, child)
			end)
		)
		table.insert(
			rig.connections,
			inst.DescendantAdded:Connect(function(desc)
				if desc:IsA("Bone") then
					RigPose.registerBone(rig, desc)
				end
			end)
		)
		table.insert(
			rig.connections,
			inst:GetAttributeChangedSignal(Attr.Enemy.Weapon):Connect(function()
				local nextWeapon = inst:GetAttribute(Attr.Enemy.Weapon)
				if type(nextWeapon) == "string" then
					rig.weapon = nextWeapon
				end
			end)
		)
		rigs[inst] = rig
	end)
end

local function stepRig(model: Model, rig: Rig, dt: number, clock: number, serverNow: number, blendRate: number)
	-- `Destroying` never fires on the client for a server-destroyed enemy (CLAUDE.md); a lost
	-- parent is the end-of-life signal.
	if not model.Parent or not rig.body.Parent then
		detachEnemy(model)
		return
	end
	if #rig.joints == 0 and #rig.bones == 0 then
		return
	end

	local pos = rig.body.Position
	local deltaXZ = Vector3.new(pos.X - rig.lastPos.X, 0, pos.Z - rig.lastPos.Z)
	rig.lastPos = pos
	local instSpeed = if dt > 1e-4 then deltaXZ.Magnitude / dt else 0
	local targetFactor = math.clamp(instSpeed / FULL_STRIDE_SPEED, 0, 1)
	rig.speedFactor += (targetFactor - rig.speedFactor) * math.clamp(dt * SPEED_SMOOTHING, 0, 1)
	rig.walkPhase += dt * Config.ENEMY_WALK_CYCLE_HZ * math.pi * 2 * math.max(rig.speedFactor, MIN_STRIDE)
	rig.boneIdleTime += dt
	rig.boneWalkCycles += dt * Config.ENEMY_WALK_CYCLE_HZ * math.max(rig.speedFactor, MIN_STRIDE)

	local phase = model:GetAttribute(Attr.Enemy.Phase)
	local attackPose = model:GetAttribute(Attr.Enemy.AttackPose)
	local startedAt = model:GetAttribute(Attr.Enemy.PhaseStartedAt)
	local duration = model:GetAttribute(Attr.Enemy.PhaseDuration)
	local phaseProgress = if type(startedAt) == "number"
			and type(duration) == "number"
			and duration > 0
		then math.clamp((serverNow - startedAt) / duration, 0, 1)
		else 1

	local hitCountAttr = model:GetAttribute(Attr.Enemy.HitCount)
	local hitCount = if type(hitCountAttr) == "number" then hitCountAttr else 0
	if hitCount ~= rig.lastHitCount then
		rig.lastHitCount = hitCount
		rig.hitstunStartedAt = clock
	end

	local strikeElapsed = clock - rig.strikeStartedAt
	local fireElapsed = clock - rig.fireStartedAt
	local stunnedUntil = model:GetAttribute(Attr.Enemy.StunnedUntil)
	local isStunned = phase == "stunned" or (type(stunnedUntil) == "number" and serverNow < stunnedUntil)
	local parryTelegraph = model:GetAttribute(Attr.Enemy.ParryTelegraph) == true

	updateBeamTelegraph(rig, model, pos, phase, phaseProgress, clock)
	updateSlamTelegraph(rig, model, pos, phase, phaseProgress, clock)
	updateSpinTrails(rig, pos, phase, clock)
	updateBossTelegraphs(rig, model, pos, phase, phaseProgress, clock)
	updateVoltaicArcs(rig, model, pos, phase, phaseProgress, clock)
	updateStatusOverlays(rig, model, pos, isStunned, parryTelegraph, clock)

	if type(phase) == "string" and WINDUP_PHASES[phase] then
		rig.lastWindupPhase = phase
	end

	local gothic = rig.gothic
	if gothic and #rig.bones > 0 then
		stepGothicPose(
			rig,
			model,
			gothic,
			phase,
			phaseProgress,
			duration,
			strikeElapsed,
			fireElapsed,
			isStunned,
			clock,
			blendRate
		)
	else
		local targetPose = resolveTargetPose(
			rig,
			phase,
			attackPose,
			phaseProgress,
			duration,
			hitCount,
			strikeElapsed,
			fireElapsed,
			isStunned,
			clock
		)
		-- Instant snap during high-speed spin, Paso Fantasma dash, or initial ranged recoil punch
		-- so fast kickback and dashes never blur out.
		if phase == "spin" or phase == "phantomStep" or (fireElapsed >= 0 and fireElapsed < RECOIL_SNAP_SECONDS) then
			rig.currentPose = targetPose
		else
			rig.currentPose = EnemyAnim.blend(rig.currentPose, targetPose, blendRate)
		end
		applyPose(rig.joints, rig.currentPose)
	end

	-- After posing, so an afterimage snapshots this frame's limbs or bones.
	updatePhantomTrails(rig, model, phase, strikeElapsed, parryTelegraph, clock)
end

local function onRenderStepped(dt: number)
	local clock = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local blendRate = math.clamp(dt * POSE_BLEND_RATE, 0, 1)

	for model, rig in pairs(rigs) do
		stepRig(model, rig, dt, clock, serverNow, blendRate)
	end
	stepToxicPools(clock)
	stepBallistics(dt, clock)
	stepDeaths(clock)
end

local function watchEnemiesFolder(enemiesFolder: Instance)
	for _, child in ipairs(enemiesFolder:GetChildren()) do
		attachEnemy(child)
	end
	enemiesFolder.ChildAdded:Connect(attachEnemy)
	enemiesFolder.ChildRemoved:Connect(detachEnemy)
end

-- Restarts the strike or fire animation clock on an enemy the server says just attacked.
local function stampRig(target: any, field: "strikeStartedAt" | "fireStartedAt")
	if typeof(target) == "Instance" and target:IsA("Model") then
		local rig = rigs[target]
		if rig then
			(rig :: any)[field] = os.clock()
		end
	end
end

local function onEnemyAnimEvent(eventKind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	if eventKind == "strike" then
		stampRig(arg1, "strikeStartedAt")
	elseif eventKind == "fire" then
		stampRig(arg1, "fireStartedAt")
	elseif eventKind == "beamFire" then
		stampRig(arg1, "fireStartedAt")
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			EnemyVfx.spawnBeamBlast(arg2, arg3, arg4)
		end
	elseif eventKind == "bossConeSmash" then
		stampRig(arg1, "strikeStartedAt")
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			EnemyVfx.spawnConeSmash(arg2, arg3, arg4)
		end
	elseif eventKind == "slamImpact" then
		stampRig(arg1, "strikeStartedAt")
		if typeof(arg2) == "Vector3" and type(arg3) == "number" then
			EnemyVfx.spawnSlamShockwave(arg2, arg3)
		end
	elseif eventKind == "explosion" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			local color = if typeof(arg3) == "Color3" then arg3 else nil
			EnemyVfx.spawnExplosion(arg1, arg2, color)
		end
	elseif eventKind == "toxicSplash" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyVfx.spawnToxicSplash(arg1, arg2)
		end
	elseif eventKind == "phantomSlash" then
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyVfx.spawnPhantomSlash(arg1, arg2)
		end
	elseif eventKind == "bossShockRing" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
			local color = if typeof(arg4) == "Color3" then arg4 else nil
			EnemyVfx.spawnBossShockRing(arg1, arg2, arg3, color)
		end
	elseif eventKind == "death" then
		if type(arg1) == "string" and typeof(arg3) == "CFrame" then
			EnemyDeaths.spawn(arg1, arg3)
		end
	end
end

function EnemyAnimator.start()
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		local enemiesFolder = world:WaitForChild("Enemies")
		watchEnemiesFolder(enemiesFolder)
		-- Re-hook if World is ever rebuilt.
		workspace.ChildAdded:Connect(function(child)
			if child.Name == "World" then
				local nextEnemies = child:WaitForChild("Enemies", ENEMIES_WAIT_SECONDS)
				if nextEnemies then
					watchEnemiesFolder(nextEnemies)
				end
			end
		end)
	end)

	Remotes.EnemyAnim.OnClientEvent:Connect(onEnemyAnimEvent)

	RunService.RenderStepped:Connect(onRenderStepped)
end

return EnemyAnimator
