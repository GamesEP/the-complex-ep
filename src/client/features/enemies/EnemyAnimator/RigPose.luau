--!strict
--[[
	Rig joints, skinned Gothic bones, and poses: finding the `Group`-tagged Motor6Ds on an enemy's
	`Body` or the `Bone` descendants on a skinned Gothic rig, choosing the pose a rig should be
	heading for this frame, and writing a pose onto its joints or bones.

	Holds no state. The live rigs and the death clones both pose through `applyPose` / `applyBonePose`.
	See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local EnemyAnim = require(Shared.features.enemies.EnemyAnim)
local GothicRig = require(Shared.features.enemies.GothicRig)

local Types = require(script.Parent.Types)

type BoneEntry = Types.BoneEntry
type JointEntry = Types.JointEntry
type Rig = Types.Rig

local RigPose = {}

-- Legs drop by this share of the torso's vertical offset, so a crouch bends the knees rather
-- than lifting the feet off the floor.
local HIP_DROP_FACTOR = 0.45
-- Floor on a hitstun's length, so a zero or tiny `PhaseDuration` never divides by zero.
local MIN_HITSTUN_SECONDS = 0.1
local JOINT_PREFIX = "Joint_"

-- Self-heal Part0/Part1 if Rojo live-sync ever dropped Instance Refs on a clone.
local function healMotorParts(model: Model, body: BasePart, motor: Motor6D)
	if not motor.Part0 then
		motor.Part0 = body
	end
	if not motor.Part1 and motor.Name:sub(1, #JOINT_PREFIX) == JOINT_PREFIX then
		local target = model:FindFirstChild(motor.Name:sub(#JOINT_PREFIX + 1))
		if target and target:IsA("BasePart") then
			motor.Part1 = target
		end
	end
end

function RigPose.collectJoints(model: Model, body: BasePart): { JointEntry }
	local entries: { JointEntry } = {}
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("Motor6D") then
			healMotorParts(model, body, child)
			local group = child:GetAttribute(Attr.Joint.Group)
			if type(group) == "string" and child.Part1 then
				table.insert(entries, {
					motor = child,
					restC0 = child.C0,
					group = group,
				})
			end
		end
	end
	return entries
end

-- Joints can replicate after the model does (CLAUDE.md), so this runs once per child at attach
-- and again for every late `ChildAdded`; `seenMotors` keeps a joint from registering twice.
function RigPose.registerMotor(model: Model, body: BasePart, rig: Rig, child: Instance)
	if not child:IsA("Motor6D") or rig.seenMotors[child] then
		return
	end
	healMotorParts(model, body, child)
	local group = child:GetAttribute(Attr.Joint.Group)
	if type(group) == "string" and child.Part1 then
		rig.seenMotors[child] = true
		table.insert(rig.joints, {
			motor = child,
			restC0 = child.C0,
			group = group,
		})
	end
end

function RigPose.applyPose(joints: { JointEntry }, pose: EnemyAnim.LimbPose)
	local rootDelta = pose.root or CFrame.identity
	-- Resolve the rig's torso pivot so head and shoulders follow `pose.torso` hierarchically
	-- (preventing floating detached arms/heads during crouches, twists, leaps, and recoil).
	local torsoPivot = CFrame.identity
	for _, entry in ipairs(joints) do
		if entry.group == "torso" then
			torsoPivot = entry.restC0
			break
		end
	end
	local torsoShift = torsoPivot * pose.torso * torsoPivot:Inverse()
	local hipDrop = CFrame.new(0, pose.torso.Position.Y * HIP_DROP_FACTOR, 0)

	for _, entry in ipairs(joints) do
		local delta = (pose :: any)[entry.group]
		if delta and entry.motor.Parent then
			if entry.group == "torso" then
				entry.motor.C0 = rootDelta * entry.restC0 * delta
			elseif entry.group == "head" or entry.group == "leftArm" or entry.group == "rightArm" then
				entry.motor.C0 = rootDelta * torsoShift * entry.restC0 * delta
			else
				entry.motor.C0 = rootDelta * hipDrop * entry.restC0 * delta
			end
		end
	end
end

function RigPose.resolveTargetPose(
	rig: Rig,
	phase: any,
	attackPose: any,
	phaseProgress: number,
	duration: any,
	hitCount: number,
	strikeElapsed: number,
	fireElapsed: number,
	isStunned: boolean,
	bossPhase: number,
	clock: number
): EnemyAnim.LimbPose
	if isStunned then
		return EnemyAnim.stunPose(clock)
	elseif phase == "bossPhaseShift" then
		return EnemyAnim.bossPhaseShiftPose(phaseProgress, clock)
	elseif phase == "holding" then
		return EnemyAnim.grabHoldPose(clock)
	elseif phase == "hitstun" then
		local stunDur = if type(duration) == "number" and duration > 0 then duration else Config.ENEMY_HITSTUN_LIGHT
		local stunU = math.clamp((clock - rig.hitstunStartedAt) / math.max(stunDur, MIN_HITSTUN_SECONDS), 0, 1)
		return EnemyAnim.hitstunPose(stunU, hitCount)
	elseif phase == "axeRetrieve" then
		return EnemyAnim.axeRetrievePose(rig.walkPhase)
	end

	-- Attack-specific poses (declared on `Config.ENEMY_ATTACKS` and replicated via `AttackPose`)
	-- take priority over recoil animations, except generic windups which yield to active strikes.
	local hasAttackPose = type(attackPose) == "string" and attackPose ~= ""
	local isGenericWindup = attackPose == "windup" or attackPose == "grabWindup"
	if hasAttackPose and not isGenericWindup then
		local evaluated = EnemyAnim.evaluateAttackPose(attackPose, phaseProgress, clock, rig.walkPhase, rig.weapon)
		if evaluated then
			return evaluated
		end
	end

	if strikeElapsed >= 0 and strikeElapsed < Config.ENEMY_STRIKE_ANIM_SECONDS then
		local u = strikeElapsed / Config.ENEMY_STRIKE_ANIM_SECONDS
		if rig.lastStrikeKind == "bossCone" or (rig.lastStrikeKind == "slam" and rig.kind:sub(1, 4) == "boss") then
			return EnemyAnim.bossConeStrikePose(u, clock)
		end
		return EnemyAnim.strikePose(u, rig.weapon)
	elseif fireElapsed >= 0 and fireElapsed < Config.ENEMY_FIRE_ANIM_SECONDS then
		return EnemyAnim.firePose(fireElapsed / Config.ENEMY_FIRE_ANIM_SECONDS, rig.weapon)
	elseif hasAttackPose then
		local evaluated = EnemyAnim.evaluateAttackPose(attackPose, phaseProgress, clock, rig.walkPhase, rig.weapon)
		if evaluated then
			return evaluated
		end
	elseif phase == "windup" then
		if rig.kind == "grabber" then
			return EnemyAnim.grabWindupPose(phaseProgress)
		end
		return EnemyAnim.windupPose(phaseProgress, rig.weapon)
	end

	local walk = EnemyAnim.walkPose(rig.walkPhase, rig.speedFactor, rig.weapon, rig.kind, bossPhase)
	return EnemyAnim.applyBanking(walk, rig.turnRate, rig.accel)
end

local function computeBoneRestRot(bone: Bone): CFrame
	-- Walk static Bone.CFrame chain (never Bone.Transform) so rest orientation stays exact even
	-- if Bones replicate lazily out of order mid-animation.
	local acc = CFrame.identity
	local cur: Instance? = bone
	while cur and cur:IsA("Bone") do
		acc = cur.CFrame * acc
		cur = cur.Parent
	end
	return acc.Rotation
end

function RigPose.collectBones(model: Model): { BoneEntry }
	local entries: { BoneEntry } = {}
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("Bone") then
			local restRot = computeBoneRestRot(desc)
			table.insert(entries, {
				bone = desc,
				name = desc.Name,
				restRot = restRot,
				restRotInv = restRot:Inverse(),
			})
		end
	end
	return entries
end

function RigPose.registerBone(rig: Rig, inst: Instance)
	if not inst:IsA("Bone") or rig.seenBones[inst] then
		return
	end
	rig.seenBones[inst] = true
	local restRot = computeBoneRestRot(inst)
	table.insert(rig.bones, {
		bone = inst,
		name = inst.Name,
		restRot = restRot,
		restRotInv = restRot:Inverse(),
	})
end

local function applyBonePose(bones: { BoneEntry }, pose: GothicRig.BonePose, boneScale: number)
	-- The rest rotations carry no position, so scaling the finished transform's offset is the same
	-- as scaling the pose's. The hottest loop in the client (about 850 bones at 64 enemies).
	local extraScale = boneScale - 1
	for _, entry in ipairs(bones) do
		local delta = pose[entry.name]
		if delta then
			local transform = entry.restRotInv * delta * entry.restRot
			entry.bone.Transform = if extraScale ~= 0 then transform + transform.Position * extraScale else transform
		end
	end
end

RigPose.applyBonePose = applyBonePose

-- One target pose table per skeleton, shared by every enemy on it: each is blended into its own
-- rig's `currentBonePose` before the next enemy is posed.
local targetScratch: { [GothicRig.Profile]: GothicRig.BonePose } = {}
-- Refilled for each enemy in turn, for the same reason.
local poseState: GothicRig.State = {
	phase = nil,
	phaseProgress = 0,
	isStunned = false,
	clock = 0,
	idleTime = 0,
	walkCycles = 0,
	speedFactor = 0,
}

function RigPose.stepGothicPose(
	rig: Rig,
	gothic: GothicRig.Profile,
	phase: any,
	phaseProgress: number,
	duration: any,
	hitCount: number,
	strikeElapsed: number,
	fireElapsed: number,
	isStunned: boolean,
	clock: number,
	blendRate: number
)
	local stunDur = if type(duration) == "number" and duration > 0 then duration else Config.ENEMY_HITSTUN_LIGHT
	poseState.phase = if type(phase) == "string" then phase else nil
	poseState.phaseProgress = phaseProgress
	poseState.isStunned = isStunned
	poseState.hitstunU = math.clamp((clock - rig.hitstunStartedAt) / math.max(stunDur, MIN_HITSTUN_SECONDS), 0, 1)
	poseState.strikeU = if strikeElapsed >= 0 then strikeElapsed / Config.ENEMY_STRIKE_ANIM_SECONDS else nil
	poseState.fireElapsed = fireElapsed
	poseState.lastWindupPhase = rig.lastWindupPhase
	poseState.clock = clock
	poseState.idleTime = rig.boneIdleTime
	poseState.walkCycles = rig.boneWalkCycles
	poseState.speedFactor = rig.speedFactor
	poseState.turnRate = rig.turnRate
	poseState.accel = rig.accel
	poseState.hitCount = hitCount
	poseState.strikeCount = rig.strikeCount

	local scratch = targetScratch[gothic]
	if not scratch then
		scratch = {}
		targetScratch[gothic] = scratch
	end
	local targetBonePose, snap = GothicRig.resolvePose(gothic, poseState, scratch)
	local current = rig.currentBonePose
	if snap then
		GothicRig.copy(gothic, targetBonePose, current)
	else
		GothicRig.blend(gothic, current, targetBonePose, blendRate, current)
	end
	applyBonePose(rig.bones, current, rig.boneScale)
	local stow = gothic.stow
	if stow and rig.attrs[stow.attribute] == true then
		for _, entry in ipairs(rig.bones) do
			if entry.name == stow.bone then
				entry.bone.Transform = entry.restRotInv * GothicRig.STOW_OFFSET * entry.restRot
			end
		end
	end
end

return RigPose
