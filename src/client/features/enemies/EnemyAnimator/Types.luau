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
local Vfx = require(Client.core.Vfx)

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
	walkPhase: number,
	speedFactor: number,
	currentPose: EnemyAnim.LimbPose,
	strikeStartedAt: number,
	fireStartedAt: number,
	lastHitCount: number,
	hitstunStartedAt: number,
	spinRing: Part?,
	spinTrails: { Part }?,
	spinSparks: { Part }?,
	spinRimSegs: { Part }?,
	beamGuide: Part?,
	beamOrb: Part?,
	parryGlint: Part?,
	slamOuter: Part?,
	slamInner: Part?,
	bossConeArc: { Part }?,
	bossLeapOuter: Part?,
	bossLeapInner: Part?,
	bossNovaRing: Part?,
	alertGui: BillboardGui?,
	stunOrbs: { Part }?,
	contactAura: Part?,
	contactArcs: { Part }?,
	contactBolts: { Part }?,
	contactSparks: { Part }?,
	contactRingSegs: { Part }?,
	contactLight: PointLight?,
	nextBoltReseedAt: number,
	boltSeeds: { BoltSeed },
	bossSweepBeam: Part?,
	bossDashLine: Part?,
	phantomBodyTrail: Trail?,
	phantomBladeTrail: Trail?,
	phantomTrailAttachments: { Attachment }?,
	lastAfterimageAt: number,
	afterimageIndex: number,
}

export type ToxicBubble = {
	part: Part,
	angle: number,
	distFrac: number,
	speed: number,
	phase: number,
	maxSize: number,
	maxRise: number,
}

export type ToxicPoolRig = {
	source: BasePart,
	radius: number,
	anchor: Part,
	swirls: { Part },
	rim: Vfx.Circle,
	bubbles: { ToxicBubble },
	emitter: ParticleEmitter,
}

export type BallisticChunk = {
	part: Part,
	velocity: Vector3,
	gravity: number,
	startedAt: number,
	duration: number,
	baseSize: Vector3,
	stretch: boolean,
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

export type MakeVfxPart = (
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?
) -> Part

export type EnsureRigPart = (
	rig: Rig,
	field: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
) -> Part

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
