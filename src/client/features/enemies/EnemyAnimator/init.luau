--!strict
--[[
	Client-side procedural animator for rigged `.rbxmx` enemies (walking, weapon-specific attack
	windup/strike, and client-side death collapse clones).

	Drives `Motor6D.C0` on `RenderStepped` for every enemy model in `World.Enemies` whose `Body`
	carries `Group`-tagged Motor6Ds (`torso`, `head`, `leftLeg`, `rightLeg`, `leftArm`, `rightArm`),
	and skinned `Bone.Transform` for Gothic rigs (`SkinnedRig` attribute). Because the server only
	updates `Body.CFrame` (and phase attributes), limb animation runs every frame with no
	server-replication jitter.

	Death animations clone the `.rbxmx` template into a client-only folder outside `World.Enemies`
	so target-locking (`CombatInput`) never latches onto a collapsing enemy. See docs/combat.md.

	This module owns the state and the frame; the work is in its children:
	  RigPose          Motor6D joints and skinned Gothic bones, target pose, applying a pose
	  EnemyTelegraphs  per-frame attack telegraphs (including the pooled GroundAoE slam)
	  VoltaicCage      per-frame lightning cage around a surging Voltaico
	  EnemyMarkers     health bar colours, alert and target mark over the head
	  EnemyOverlays    per-frame relic shield, stun, axe, parry and Paso Fantasma overlays
	  EnemyVfx         one-shot enemy effects (GroundAoE, BeamVfx, ImpactVfx, Vfx) and ballistics
	  EnemyBossVfx     one-shot boss effects (Oh, My, Gon, OhMyGon)
	  EnemyExpandedVfx one-shot effects for expanded specialist enemies and synergies
	  EnemyDeaths      client-side death-collapse clones
	  EnemyShadows     whether enemies cast shadows (a player's setting)
	  ToxicPools       pooled GroundAoE hazard zones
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
local MeshBatch = require(Client.core.MeshBatch)
local Vfx = require(Client.core.Vfx)

local Types = require(script.Types)
local RigPose = require(script.RigPose)
local ToxicPools = require(script.ToxicPools)
local EnemyVfx = require(script.EnemyVfx)
local EnemyBossVfx = require(script.EnemyBossVfx)
local EnemyExpandedVfx = require(script.EnemyExpandedVfx)
local EnemyDeaths = require(script.EnemyDeaths)
local EnemyMarkers = require(script.EnemyMarkers)
local EnemyShadows = require(script.EnemyShadows)
local EnemyTelegraphs = require(script.EnemyTelegraphs)
local VoltaicCage = require(script.VoltaicCage)
local EnemyOverlays = require(script.EnemyOverlays)

type Rig = Types.Rig

local EnemyAnimator = {}

-- Walk cycle: stride reaches full length at this ground speed (studs/s), eased in over
-- ~1/SPEED_SMOOTHING s. Motor6D rigs keep a slight idle sway floor (`MIN_STRIDE`), while
-- skinned Gothic rigs slow their stride down cleanly when nearly stationary so feet don't shuffle.
local FULL_STRIDE_SPEED = 12
local SPEED_SMOOTHING = 10
local MIN_STRIDE = 0.35
local MIN_GOTHIC_STRIDE = 0.16
-- Exponential pose damping rates (1/s, frame-rate independent via `1 - exp(-rate * dt)`):
-- softer for idle/walk/windup transitions, brisk for hitstun, and razor-fast (yet pop-free)
-- for melee strike whips so limbs never teleport on windup->strike handover.
local POSE_BLEND_RATE = 14
local COMBAT_BLEND_RATE = 22
local STRIKE_BLEND_RATE = 36
-- A skinned enemy this far outside the view keeps its last pose. The margin covers its reach, its
-- shadow and the time its pose needs to catch up, so it is moving again before it can be seen.
local POSE_VIEW_MARGIN = 14
-- The opening of a ranged recoil snaps rather than blends, so the kick never blurs out.
local RECOIL_SNAP_SECONDS = 0.09
-- How long to wait for a replicating enemy's `Body`, and for a rebuilt World's `Enemies`.
local BODY_WAIT_SECONDS = 5
local ENEMIES_WAIT_SECONDS = 5
local GOTHIC_HIT_FLASH_SECONDS = 0.085
local HIT_FLASH_OUTLINE = Color3.fromRGB(255, 240, 200)
local EVADE_RING_COLOR = Color3.fromRGB(165, 212, 245)
local RUSH_SMOKE_COLOR = Color3.fromRGB(255, 195, 110)
local RUSH_SMOKE_END = Color3.fromRGB(120, 110, 105)
local RUSH_STEP_SMOKE = Color3.fromRGB(165, 155, 145)
local RUSH_STEP_SPARK = Color3.fromRGB(255, 180, 65)
local RUSH_STEP_END = Color3.fromRGB(75, 72, 70)
local MY_DASH_COLOR_A = Color3.fromRGB(184, 78, 255)
local MY_DASH_COLOR_B = Color3.fromRGB(224, 218, 255)
local LEAP_CORE_COLOR = Color3.fromRGB(255, 210, 95)
local LEAP_END_COLOR = Color3.fromRGB(255, 65, 32)
local FUSE_CORE_COLOR = Color3.fromRGB(255, 240, 140)
local FUSE_END_COLOR = Color3.fromRGB(255, 72, 28)
local SPIN_SPARK_CORE = Color3.fromRGB(255, 232, 165)
local SPIN_SPARK_END = Color3.fromRGB(255, 58, 108)
local BOSS_PHASE2_RED = Color3.fromRGB(255, 60, 88)
local BOSS_PHASE2_VIOLET = Color3.fromRGB(195, 75, 255)
local BOSS_PHASE2_CORE = Color3.fromRGB(255, 242, 250)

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
	"bossLeapOuter",
	"bossLeapInner",
	"bossNovaRing",
	"alertGui",
	"relicShieldBubble",
	"petrifyShell",
	"reliquaryLeak",
	"overheatRing",
	"smokeCloakShell",
	"contactLight",
	"bossSweepBeam",
	"bossSweepOuter",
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
	"boneShieldOrbs",
	"contactArcs",
	"contactBolts",
	"contactSparks",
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

local function makeVfxPart(spec: Types.PartSpec): Part
	return Vfx.part({
		parent = getCorpseFolder(),
		name = spec.name,
		color = spec.color,
		material = spec.material,
		shape = spec.shape,
		transparency = spec.transparency,
		smooth = spec.smooth,
	})
end

local function ensureRigPart(rig: Rig, spec: Types.RigPartSpec): Part
	local existing = (rig :: any)[spec.field]
	if existing and existing.Parent then
		return existing
	end
	local part = makeVfxPart(spec);
	(rig :: any)[spec.field] = part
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
EnemyBossVfx.init(context)
EnemyDeaths.init(context)
EnemyTelegraphs.init(context)
VoltaicCage.init(context)
EnemyMarkers.init(context)
EnemyOverlays.init(context)

local WINDUP_PHASES = GothicRig.WINDUP_PHASES
local resolveTargetPose = RigPose.resolveTargetPose
local applyPose = RigPose.applyPose
local stepGothicPose = RigPose.stepGothicPose
local updateBeamTelegraph = EnemyTelegraphs.updateBeamTelegraph
local updateSlamTelegraph = EnemyTelegraphs.updateSlamTelegraph
local updateSpinTrails = EnemyTelegraphs.updateSpinTrails
local updateBossTelegraphs = EnemyTelegraphs.updateBossTelegraphs
local updateVoltaicArcs = VoltaicCage.update
local updateMarkers = EnemyMarkers.update
local updateStatusOverlays = EnemyOverlays.updateStatusOverlays
local phantomTrailsActive = EnemyOverlays.phantomTrailsActive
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
		if rig.hitFlashHighlight and rig.hitFlashHighlight.Parent then
			rig.hitFlashHighlight:Destroy()
		end
		rig.hitFlashHighlight = nil
		if rig.slamAoE then
			rig.slamAoE:release()
			rig.slamAoE = nil
		end
		if rig.contactAoE then
			rig.contactAoE:release()
			rig.contactAoE = nil
		end
		for _, field in ipairs(RIG_SINGLE_VFX_FIELDS) do
			clearRigPart(rig, field)
		end
		for _, field in ipairs(RIG_LIST_VFX_FIELDS) do
			clearRigPartList(rig, field)
		end
		for _, conn in ipairs(rig.connections) do
			conn:Disconnect()
		end
		EnemyShadows.detach(inst)
		rigs[inst] = nil
	end
end

local function newRig(inst: Model, body: BasePart): Rig
	local kindAttr = inst:GetAttribute(Attr.Enemy.Kind)
	local weaponAttr = inst:GetAttribute(Attr.Enemy.Weapon)
	local scaleAttr = inst:GetAttribute(Attr.Enemy.BoneScale)
	local gothic = GothicRig.profile(inst:GetAttribute(Attr.Enemy.SkinnedRig))
	local initLook = body.CFrame.LookVector
	local initYaw = math.atan2(initLook.X, initLook.Z)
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
		attrs = inst:GetAttributes(),
		lastPos = body.Position,
		lastYaw = initYaw,
		turnRate = 0,
		lastSpeed = 0,
		accel = 0,
		walkPhase = math.random() * math.pi * 2,
		speedFactor = 0,
		currentPose = EnemyAnim.neutral(),
		strikeStartedAt = -math.huge,
		strikeCount = 0,
		lastStrikeKind = nil,
		fireStartedAt = -math.huge,
		lastHitCount = 0,
		hitFlashUntil = 0,
		hitFlashHighlight = nil,
		hitstunStartedAt = -math.huge,
		spinRing = nil,
		spinTrails = nil,
		spinSparks = nil,
		spinRimSegs = nil,
		beamGuide = nil,
		beamOrb = nil,
		parryGlint = nil,
		slamAoE = nil,
		bossConeArc = nil,
		bossLeapOuter = nil,
		bossLeapInner = nil,
		bossNovaRing = nil,
		alertGui = nil,
		finishGlow = nil,
		targetMark = nil,
		relicShieldBubble = nil,
		stunOrbs = nil,
		contactAoE = nil,
		contactArcs = nil,
		contactBolts = nil,
		contactSparks = nil,
		contactLight = nil,
		nextBoltReseedAt = 0,
		boltSeeds = {},
		bossSweepBeam = nil,
		bossSweepOuter = nil,
		bossDashLine = nil,
		phantomBodyTrail = nil,
		phantomBladeTrail = nil,
		phantomTrailAttachments = nil,
		lastAfterimageAt = 0,
		afterimageIndex = 0,
		lastStepVfxAt = 0,
		lastPhase = nil,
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
	-- Tactical props in `World.Enemies` (`IceWallSegment`, `SmokeDecoy`) have no `Kind` attribute;
	-- skip enemy rigging so only real enemies spin up animators and overlays.
	if inst:GetAttribute(Attr.Enemy.Kind) == nil then
		return
	end
	task.spawn(function()
		local body = inst:WaitForChild("Body", BODY_WAIT_SECONDS)
		if not body or not body:IsA("BasePart") or not inst.Parent or rigs[inst] then
			return
		end
		local rig = newRig(inst, body)
		if rig.gothic then
			MeshBatch.isolate(inst)
		end
		EnemyShadows.attach(inst)
		for _, child in ipairs(body:GetChildren()) do
			RigPose.registerMotor(inst, body, rig, child)
		end
		for _, desc in ipairs(inst:GetDescendants()) do
			if desc:IsA("Bone") then
				RigPose.registerBone(rig, desc)
			end
			EnemyMarkers.dress(desc)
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
				EnemyMarkers.dress(desc)
				EnemyShadows.addPart(inst, desc)
			end)
		)
		table.insert(
			rig.connections,
			inst.AttributeChanged:Connect(function(name)
				rig.attrs[name] = inst:GetAttribute(name)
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

local function updateGothicHitFlash(rig: Rig, model: Model, clock: number)
	if not rig.gothic then
		return
	end
	if clock < rig.hitFlashUntil then
		local hl = rig.hitFlashHighlight
		if not hl or not hl.Parent then
			local created = Instance.new("Highlight")
			created.Name = "HitFlashHighlight"
			created.DepthMode = Enum.HighlightDepthMode.Occluded
			created.FillColor = Color3.new(1, 1, 1)
			created.OutlineColor = HIT_FLASH_OUTLINE
			created.FillTransparency = 0.25
			created.OutlineTransparency = 0.1
			created.Parent = model
			rig.hitFlashHighlight = created
		end
	elseif rig.hitFlashHighlight then
		if rig.hitFlashHighlight.Parent then
			rig.hitFlashHighlight:Destroy()
		end
		rig.hitFlashHighlight = nil
	end
end

local function onPhaseEntered(phaseStr: string, pos: Vector3, look: Vector3)
	if phaseStr == "evade" then
		Vfx.ring({
			position = Vector3.new(pos.X, 0.3, pos.Z),
			from = 0.8,
			to = 4.4,
			color = EVADE_RING_COLOR,
			duration = 0.24,
			width = 0.42,
		})
	elseif phaseStr == "rush" then
		Vfx.burst({
			position = Vector3.new(pos.X, 0.8, pos.Z),
			color = RUSH_SMOKE_COLOR,
			fadeTo = RUSH_SMOKE_END,
			count = 14,
			texture = "smoke",
			speed = NumberRange.new(10, 22),
			lifetime = NumberRange.new(0.3, 0.55),
			size = 1.6,
			spread = 55,
			drag = 4,
			emission = 0,
			direction = -look,
		})
	end
end

local function updatePhaseAccents(
	rig: Rig,
	model: Model,
	pos: Vector3,
	look: Vector3,
	phaseStr: string,
	phaseProgress: number,
	bossPhase: number,
	clock: number
)
	if phaseStr ~= rig.lastPhase then
		onPhaseEntered(phaseStr, pos, look)
		rig.lastPhase = phaseStr
	end

	if phaseStr == "myDash" and clock - rig.lastAfterimageAt >= 0.045 then
		rig.lastAfterimageAt = clock
		rig.afterimageIndex = (rig.afterimageIndex % 2) + 1
		local dashTint = if rig.afterimageIndex == 1 then MY_DASH_COLOR_A else MY_DASH_COLOR_B
		EnemyVfx.spawnPhantomStepGhost(model, dashTint)
	elseif phaseStr == "bossLeap" and clock - rig.lastStepVfxAt >= 0.065 then
		rig.lastStepVfxAt = clock
		Vfx.burst({
			position = pos,
			color = LEAP_CORE_COLOR,
			fadeTo = LEAP_END_COLOR,
			count = 6,
			texture = "glow",
			speed = NumberRange.new(4, 12),
			lifetime = NumberRange.new(0.22, 0.4),
			size = 1.1,
			spread = 65,
			drag = 3,
		})
	elseif (phaseStr == "rush" or phaseStr == "rushWindup") and clock - rig.lastStepVfxAt >= 0.095 then
		rig.lastStepVfxAt = clock
		Vfx.burst({
			position = Vector3.new(pos.X, 0.45, pos.Z) - look * 1.4,
			color = if phaseStr == "rush" then RUSH_STEP_SMOKE else RUSH_STEP_SPARK,
			fadeTo = RUSH_STEP_END,
			count = 5,
			texture = if phaseStr == "rush" then "smoke" else "spark",
			speed = NumberRange.new(6, 16),
			lifetime = NumberRange.new(0.24, 0.42),
			size = if phaseStr == "rush" then 1.4 else 0.45,
			spread = 45,
			drag = 4,
			emission = if phaseStr == "rush" then 0 else 1,
			direction = -look,
		})
	elseif phaseStr == "fuse" and clock - rig.lastStepVfxAt >= (0.14 - phaseProgress * 0.08) then
		rig.lastStepVfxAt = clock
		Vfx.burst({
			position = pos + Vector3.new(0, 1.0, 0),
			color = FUSE_CORE_COLOR,
			fadeTo = FUSE_END_COLOR,
			count = 5,
			speed = NumberRange.new(8, 20),
			lifetime = NumberRange.new(0.16, 0.3),
			size = 0.45 + phaseProgress * 0.3,
			drag = 3,
		})
	elseif phaseStr == "spin" and clock - rig.lastStepVfxAt >= 0.12 then
		rig.lastStepVfxAt = clock
		local a = math.random() * math.pi * 2
		Vfx.burst({
			position = Vector3.new(pos.X + math.cos(a) * 6.5, 0.45, pos.Z + math.sin(a) * 6.5),
			color = SPIN_SPARK_CORE,
			fadeTo = SPIN_SPARK_END,
			count = 4,
			speed = NumberRange.new(10, 20),
			lifetime = NumberRange.new(0.14, 0.26),
			size = 0.34,
			spread = 55,
			drag = 4,
		})
	elseif rig.kind == "bossOhMyGon" and bossPhase >= 2 and clock - rig.lastStepVfxAt >= 0.32 then
		rig.lastStepVfxAt = clock
		local a = math.random() * math.pi * 2
		Vfx.lightning({
			from = pos + Vector3.new(math.cos(a) * 1.5, 2.5, math.sin(a) * 1.5),
			to = Vector3.new(pos.X + math.cos(a + 0.8) * 7.5, 0.35, pos.Z + math.sin(a + 0.8) * 7.5),
			color = if math.random() > 0.5 then BOSS_PHASE2_RED else BOSS_PHASE2_VIOLET,
			coreColor = BOSS_PHASE2_CORE,
			duration = 0.22,
			segments = 5,
			jitter = 1.4,
			thickness = 0.26,
			branches = 1,
		})
	end
end

-- The view for this frame, set once by `onRenderStepped`: the camera's inverse and the tangents of
-- its half angles.
local viewInverse = CFrame.identity
local viewTanX, viewTanY = math.huge, math.huge

local function updateView()
	local camera = workspace.CurrentCamera
	if camera then
		local viewport = camera.ViewportSize
		viewInverse = camera.CFrame:Inverse()
		viewTanY = math.tan(math.rad(camera.FieldOfView) * 0.5)
		viewTanX = viewTanY * viewport.X / math.max(viewport.Y, 1)
	end
end

local function isNearView(pos: Vector3): boolean
	local seen = viewInverse * pos
	local depth = math.max(-seen.Z, 0)
	return math.abs(seen.X) <= depth * viewTanX + POSE_VIEW_MARGIN
		and math.abs(seen.Y) <= depth * viewTanY + POSE_VIEW_MARGIN
end

-- The boss phase is the World's, so it is read once a frame rather than once per enemy.
local function currentBossPhase(): number
	local world = workspace:FindFirstChild("World")
	local phase = world and world:GetAttribute(Attr.World.BossPhase)
	return if type(phase) == "number" and phase >= 1 then phase else 1
end

-- Speed, turn and stride for this frame, from how the server moved the body since the last one.
local function updateMotion(rig: Rig, pos: Vector3, look: Vector3, dt: number)
	local deltaXZ = Vector3.new(pos.X - rig.lastPos.X, 0, pos.Z - rig.lastPos.Z)
	rig.lastPos = pos
	local instSpeed = if dt > 1e-4 then deltaXZ.Magnitude / dt else 0
	local targetFactor = math.clamp(instSpeed / FULL_STRIDE_SPEED, 0, 1)
	rig.speedFactor += (targetFactor - rig.speedFactor) * math.clamp(dt * SPEED_SMOOTHING, 0, 1)

	local curYaw = math.atan2(look.X, look.Z)
	local dYaw = ((curYaw - rig.lastYaw + math.pi) % (math.pi * 2)) - math.pi
	rig.lastYaw = curYaw
	local instTurn = if dt > 1e-4 then math.clamp(dYaw / dt, -6, 6) else 0
	rig.turnRate += (instTurn - rig.turnRate) * math.clamp(dt * 12, 0, 1)
	local instAccel = if dt > 1e-4 then math.clamp((instSpeed - rig.lastSpeed) / (dt * 24), -1, 1) else 0
	rig.lastSpeed = instSpeed
	rig.accel += (instAccel - rig.accel) * math.clamp(dt * 8, 0, 1)

	rig.walkPhase += dt * Config.ENEMY_WALK_CYCLE_HZ * math.pi * 2 * math.max(rig.speedFactor, MIN_STRIDE)
	rig.boneIdleTime += dt
	rig.boneWalkCycles += dt * Config.ENEMY_WALK_CYCLE_HZ * math.max(rig.speedFactor, MIN_GOTHIC_STRIDE)
end

local function stepRig(
	model: Model,
	rig: Rig,
	dt: number,
	clock: number,
	serverNow: number,
	blendRate: number,
	bossPhase: number
)
	if not model.Parent or not rig.body.Parent then
		detachEnemy(model)
		return
	end
	if #rig.joints == 0 and #rig.bones == 0 then
		return
	end

	local attrs = rig.attrs
	local bodyCFrame = rig.body.CFrame
	local pos = bodyCFrame.Position
	local look = bodyCFrame.LookVector
	updateMotion(rig, pos, look, dt)

	local phase = attrs[Attr.Enemy.Phase]
	local attackPose = attrs[Attr.Enemy.AttackPose]
	local startedAt = attrs[Attr.Enemy.PhaseStartedAt]
	local duration = attrs[Attr.Enemy.PhaseDuration]
	local phaseProgress = if type(startedAt) == "number"
			and type(duration) == "number"
			and duration > 0
		then math.clamp((serverNow - startedAt) / duration, 0, 1)
		else 1

	local hitCountAttr = attrs[Attr.Enemy.HitCount]
	local hitCount = if type(hitCountAttr) == "number" then hitCountAttr else 0
	if hitCount ~= rig.lastHitCount then
		rig.lastHitCount = hitCount
		rig.hitstunStartedAt = clock
		if rig.gothic then
			rig.hitFlashUntil = clock + GOTHIC_HIT_FLASH_SECONDS
		end
	end
	updateGothicHitFlash(rig, model, clock)

	local strikeElapsed = clock - rig.strikeStartedAt
	local fireElapsed = clock - rig.fireStartedAt
	local stunnedUntil = attrs[Attr.Enemy.StunnedUntil]
	local isStunned = phase == "stunned" or (type(stunnedUntil) == "number" and serverNow < stunnedUntil)
	local parryTelegraph = attrs[Attr.Enemy.ParryTelegraph] == true

	updateBeamTelegraph(rig, pos, phase, phaseProgress, clock)
	updateSlamTelegraph(rig, pos, phase, phaseProgress, dt, clock)
	updateSpinTrails(rig, pos, phase, clock)
	updateBossTelegraphs(rig, pos, phase, phaseProgress, clock)
	updateVoltaicArcs(rig, pos, phase, phaseProgress, dt, clock)
	updateMarkers(rig, clock)
	updateStatusOverlays(rig, model, pos, isStunned, parryTelegraph, serverNow, clock)
	updatePhaseAccents(
		rig,
		model,
		pos,
		look,
		if type(phase) == "string" then phase else "",
		phaseProgress,
		bossPhase,
		clock
	)

	if type(phase) == "string" and WINDUP_PHASES[phase] then
		rig.lastWindupPhase = phase
	end

	local gothicRate = if strikeElapsed >= 0 and strikeElapsed < Config.ENEMY_STRIKE_ANIM_SECONDS
		then STRIKE_BLEND_RATE
		elseif
			phase == "hitstun"
			or isStunned
			or (type(phase) == "string" and WINDUP_PHASES[phase])
		then COMBAT_BLEND_RATE
		else POSE_BLEND_RATE
	local phantomActive, bladeActive = phantomTrailsActive(rig, phase, strikeElapsed, parryTelegraph)
	local gothic = rig.gothic
	if gothic and #rig.bones > 0 then
		-- Off screen only the bones stop: the clocks above still ran, so the pose resumes in step.
		-- A trail or afterimage left out there can still show, so those rigs pose anyway.
		if bladeActive or isNearView(pos) then
			stepGothicPose(
				rig,
				gothic,
				phase,
				phaseProgress,
				duration,
				hitCount,
				strikeElapsed,
				fireElapsed,
				isStunned,
				clock,
				1 - math.exp(-gothicRate * dt)
			)
		end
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
			bossPhase,
			clock
		)
		if phase == "spin" or phase == "phantomStep" or (fireElapsed >= 0 and fireElapsed < RECOIL_SNAP_SECONDS) then
			rig.currentPose = targetPose
		else
			rig.currentPose = EnemyAnim.blend(rig.currentPose, targetPose, blendRate)
		end
		applyPose(rig.joints, rig.currentPose)
	end

	updatePhantomTrails(rig, model, phantomActive, bladeActive, clock)
end

local function onRenderStepped(dt: number)
	local clock = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local blendRate = 1 - math.exp(-POSE_BLEND_RATE * dt)

	local bossPhase = currentBossPhase()
	updateView()

	for model, rig in pairs(rigs) do
		stepRig(model, rig, dt, clock, serverNow, blendRate, bossPhase)
	end
	stepToxicPools(dt, clock, serverNow)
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

local function getRigFromArg(target: any): Rig?
	if typeof(target) == "Instance" and target:IsA("Model") then
		return rigs[target]
	end
	return nil
end

local function recordRigStrike(target: any, kind: string)
	local rig = getRigFromArg(target)
	if rig then
		rig.strikeStartedAt = os.clock()
		rig.strikeCount += 1
		rig.lastStrikeKind = kind
	end
end

type AnimHandler = (arg1: any, arg2: any, arg3: any, arg4: any) -> ()

local ANIM_HANDLERS: { [string]: AnimHandler } = {
	strike = function(arg1)
		recordRigStrike(arg1, "melee")
	end,
	fire = function(arg1)
		local rig = getRigFromArg(arg1)
		if rig then
			rig.fireStartedAt = os.clock()
			EnemyVfx.spawnMuzzleFlash(rig)
		end
	end,
	beamFire = function(arg1, arg2, arg3, arg4)
		local rig = getRigFromArg(arg1)
		if rig then
			rig.fireStartedAt = os.clock()
		end
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			EnemyVfx.spawnBeamBlast(arg2, arg3, arg4)
		end
	end,
	bossConeSmash = function(arg1, arg2, arg3, arg4)
		recordRigStrike(arg1, "bossCone")
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" and type(arg4) == "number" then
			EnemyBossVfx.spawnConeSmash(arg2, arg3, arg4)
		end
	end,
	bossNova = function(arg1)
		if typeof(arg1) == "Vector3" then
			EnemyBossVfx.spawnBossNovaBurst(arg1)
		end
	end,
	bossPhaseShift = function(arg1, _arg2, arg3)
		if typeof(arg1) == "Vector3" then
			EnemyBossVfx.spawnBossPhaseShift(arg1, if typeof(arg3) == "Color3" then arg3 else nil)
		end
	end,
	myBlades = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyBossVfx.spawnMyBladesFlare(arg1, arg2)
		end
	end,
	gonGravityBurst = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyBossVfx.spawnGonGravityBurst(arg1, arg2)
		end
	end,
	bossShockRing = function(arg1, arg2, arg3, arg4)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
			EnemyBossVfx.spawnBossShockRing(arg1, arg2, arg3, if typeof(arg4) == "Color3" then arg4 else nil)
		end
	end,
	contactSurge = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyVfx.spawnContactSurgeBurst(arg1, arg2)
		end
	end,
	contactZap = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyVfx.spawnContactZap(arg1, arg2)
		end
	end,
	areaLaunch = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyVfx.spawnAreaLaunch(arg1, arg2)
		end
	end,
	phantomHop = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyVfx.spawnPhantomHop(arg1, arg2)
		end
	end,
	slamImpact = function(arg1, arg2, arg3)
		recordRigStrike(arg1, "slam")
		if typeof(arg2) == "Vector3" and type(arg3) == "number" then
			EnemyVfx.spawnSlamShockwave(arg2, arg3)
		end
	end,
	explosion = function(arg1, arg2, arg3)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyVfx.spawnExplosion(arg1, arg2, if typeof(arg3) == "Color3" then arg3 else nil)
		end
	end,
	toxicSplash = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyVfx.spawnToxicSplash(arg1, arg2)
		end
	end,
	phantomSlash = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" then
			EnemyVfx.spawnPhantomSlash(arg1, arg2)
		end
	end,
	preacherBuff = function(arg1, arg2)
		local rig = getRigFromArg(arg1)
		if rig and rig.body.Parent then
			EnemyVfx.spawnPreacherBuff(
				rig.body.Position + Vector3.new(0, 3.2, 0),
				if type(arg2) == "table" then arg2 else {}
			)
		end
	end,
	gargoyleDive = function(arg1, arg2)
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			EnemyVfx.spawnGargoyleDive(arg1, arg2)
		end
	end,
	jailerChain = function(_arg1, arg2, arg3)
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" then
			EnemyVfx.spawnJailerChain(arg2, arg3)
		end
	end,
	shadowVanish = function(arg1)
		if typeof(arg1) == "Vector3" then
			EnemyVfx.spawnShadowVanish(arg1)
		end
	end,
	death = function(arg1, _arg2, arg3)
		if type(arg1) == "string" and typeof(arg3) == "CFrame" then
			EnemyDeaths.spawn(arg1, arg3)
		end
	end,
}

local function onEnemyAnimEvent(eventKind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	local handler = ANIM_HANDLERS[eventKind]
	if handler then
		handler(arg1, arg2, arg3, arg4)
	else
		EnemyExpandedVfx.handle(eventKind, arg1, arg2, arg3, arg4)
	end
end

EnemyAnimator.setShadows = EnemyShadows.setEnabled

function EnemyAnimator.start()
	task.spawn(function()
		local world = workspace:WaitForChild("World")
		local enemiesFolder = world:WaitForChild("Enemies")
		watchEnemiesFolder(enemiesFolder)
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
