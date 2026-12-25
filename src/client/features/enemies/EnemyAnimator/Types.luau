--!strict
--[[
	The shapes the enemy animator's submodules share: a rigged enemy and the client-only effects
	that outlive a frame, plus the context `init` owns and hands to each submodule's `init`.
	See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EnemyAnim = require(Shared.features.enemies.EnemyAnim)
local GothicRig = require(Shared.features.enemies.GothicRig)

local Client = script:FindFirstAncestor("Client")
local GroundAoE = require(Client.core.GroundAoE)
local PartBatch = require(Client.core.Vfx.PartBatch)

export type JointEntry = {
	motor: Motor6D,
	restC0: CFrame,
	group: string,
}

export type BoneEntry = {
	bone: Bone,
	name: string,
	restRot: CFrame,
	restRotInv: CFrame,
}

export type BoltSeed = { angle: number, distFrac: number, jitter1: Vector3, jitter2: Vector3, colorIdx: number }

export type Rig = {
	model: Model,
	body: BasePart,
	kind: string,
	weapon: string,
	joints: { JointEntry },
	seenMotors: { [Motor6D]: boolean },
	bones: { BoneEntry },
	seenBones: { [Bone]: boolean },
	boneScale: number,
	-- The skinned Gothic rig's clip profile, from the model's `SkinnedRig` attribute (nil for the
	-- Motor6D rigs). See shared/features/enemies/GothicRig.
	gothic: GothicRig.Profile?,
	currentBonePose: GothicRig.BonePose,
	boneIdleTime: number,
	boneWalkCycles: number,
	-- The windup phase seen last, so a strike after a slam or throw windup plays that tail.
	lastWindupPhase: string?,
	connections: { RBXScriptConnection },
	lastPos: Vector3,
	lastYaw: number,
	turnRate: number,
	lastSpeed: number,
	accel: number,
	walkPhase: number,
	speedFactor: number,
	currentPose: EnemyAnim.LimbPose,
	strikeStartedAt: number,
	strikeCount: number,
	lastStrikeKind: string?,
	fireStartedAt: number,
	lastHitCount: number,
	hitFlashUntil: number,
	hitFlashHighlight: Highlight?,
	hitstunStartedAt: number,
	spinRing: Part?,
	spinTrails: { Part }?,
	spinSparks: { Part }?,
	spinRimSegs: { Part }?,
	beamGuide: Part?,
	beamOrb: Part?,
	parryGlint: Part?,
	slamAoE: GroundAoE.Handle?,
	bossConeArc: { Part }?,
	bossLeapOuter: Part?,
	bossLeapInner: Part?,
	bossNovaRing: Part?,
	alertGui: BillboardGui?,
	-- Every attribute on `model`, kept current by `AttributeChanged`. The frame reads about twenty
	-- per enemy, and a `GetAttribute` each was a sixth of the animator's cost.
	attrs: { [string]: any },
	-- Golpe de Gracia glow (CD-07), parented to the enemy model, so it dies with it.
	finishGlow: Highlight?,
	-- "This one is after you" mark (CD-03), parented to the body.
	targetMark: BillboardGui?,
	relicShieldBubble: Part?,
	boneShieldOrbs: { Part }?,
	petrifyShell: Part?,
	reliquaryLeak: Part?,
	overheatRing: Part?,
	smokeCloakShell: Part?,
	stunOrbs: { Part }?,
	contactAoE: GroundAoE.Handle?,
	contactArcs: { Part }?,
	contactBolts: { Part }?,
	contactSparks: { Part }?,
	-- The three lists above as one batch, for the per-frame redraw.
	contactBatch: PartBatch.PartBatch?,
	contactLight: PointLight?,
	nextBoltReseedAt: number,
	boltSeeds: { BoltSeed },
	bossSweepBeam: Part?,
	bossSweepOuter: Part?,
	bossDashLine: Part?,
	phantomBodyTrail: Trail?,
	phantomBladeTrail: Trail?,
	phantomTrailAttachments: { Attachment }?,
	lastAfterimageAt: number,
	afterimageIndex: number,
	lastStepVfxAt: number,
	lastPhase: string?,
}

export type ToxicPoolRig = {
	source: BasePart,
	handle: GroundAoE.Handle,
}

export type BallisticChunk = {
	part: Part,
	velocity: Vector3,
	gravity: number,
	startedAt: number,
	duration: number,
	baseSize: Vector3,
	stretch: boolean,
	-- Where `stepBallistics` last put the part; read from the part on its first step.
	cframe: CFrame?,
}

export type DeathAnim = {
	model: Model,
	body: BasePart,
	baseCFrame: CFrame,
	joints: { JointEntry },
	bones: { BoneEntry },
	gothic: GothicRig.Profile?,
	boneScale: number,
	parts: { { part: BasePart, baseTransparency: number } },
	startedAt: number,
	duration: number,
}

export type PartSpec = {
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?,
}

export type RigPartSpec = {
	field: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?,
}

export type MakeVfxPart = (spec: PartSpec) -> Part

export type EnsureRigPart = (rig: Rig, spec: RigPartSpec) -> Part

-- The tables are created once by `init` and never reassigned, so a submodule may keep its own
-- local reference to each: an emptied table is cleared in place, never replaced.
export type Context = {
	rigs: { [Model]: Rig },
	toxicPools: { [BasePart]: ToxicPoolRig },
	ballistics: { BallisticChunk },
	deaths: { DeathAnim },
	getCorpseFolder: () -> Folder,
	makeVfxPart: MakeVfxPart,
	ensureRigPart: EnsureRigPart,
	clearRigPart: (rig: Rig, field: string) -> (),
	clearRigPartList: (rig: Rig, field: string) -> (),
}

return {}
