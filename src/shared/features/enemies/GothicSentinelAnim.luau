--!strict
--[[
	Pure 14-bone keyframe animation sampler for the skinned single-mesh Gothic Sentinel
	(`assets/models/EnemyMelee.rbxmx`).

	Ports the 6 verified 30 FPS animations authored in Blender (`Idle_Detailed`, `Walk_Detailed`,
	`Attack_Combo`, `PhantomStep`, `Hitstun`, `Death_Detailed`) into character-space bone delta
	CFrames. `EnemyAnimator` maps each delta into the imported `Bone`'s local space via
	`restRot:Inverse() * delta * restRot` on `RenderStepped`, so animation stays invariant to
	importer bone-axis flips, runs at 60 FPS with zero Humanoid overhead, and stays 100% testable
	offline under `make test`. See docs/combat.md.
]]

local GothicSentinelAnim = {}

export type BonePose = { [string]: CFrame }

type RawBoneKey = { number } -- { pitchDeg, yawDeg, rollDeg } or { pitch, yaw, roll, dx, dy, dz }
type RawKeyframe = {
	frame: number,
	bones: { [string]: RawBoneKey },
}

type BakedKeyframe = {
	time: number,
	bones: BonePose,
}

type Clip = {
	duration: number,
	keyframes: { BakedKeyframe },
}

GothicSentinelAnim.FPS = 30

GothicSentinelAnim.BONES = {
	"Root",
	"Spine",
	"Chest",
	"Head",
	"Cloak_Tail",
	"UpperArm_L",
	"Forearm_L",
	"UpperArm_R",
	"Forearm_R",
	"Sword",
	"Thigh_L",
	"Shin_L",
	"Thigh_R",
	"Shin_R",
}

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function smoothstep(t: number): number
	local u = clamp01(t)
	return u * u * (3 - 2 * u)
end

-- Converts a Blender-authored character-space key `{ pitchDeg, yawDeg, rollDeg [, dx, dy, dz] }`
-- (Blender: -Y forward, +Z up, +X left) into a Roblox character-space delta CFrame
-- (Roblox: -Z forward, +Y up, +X right).
local function toRobloxDelta(raw: RawBoneKey): CFrame
	local rx = -math.rad(raw[1])
	local ry = math.rad(raw[2])
	local rz = -math.rad(raw[3])
	local rot = CFrame.fromEulerAngles(rx, ry, rz, Enum.RotationOrder.ZYX)
	if #raw >= 6 then
		return CFrame.new(-raw[4], raw[6], raw[5]) * rot
	end
	return rot
end

local function bakeClip(rawKeys: { RawKeyframe }): Clip
	local baked: { BakedKeyframe } = {}
	local lastFrame = rawKeys[#rawKeys].frame
	local duration = math.max((lastFrame - 1) / GothicSentinelAnim.FPS, 1 / GothicSentinelAnim.FPS)
	for _, kf in ipairs(rawKeys) do
		local pose: BonePose = {}
		for _, bname in ipairs(GothicSentinelAnim.BONES) do
			local raw = kf.bones[bname]
			if raw then
				pose[bname] = toRobloxDelta(raw)
			else
				pose[bname] = CFrame.identity
			end
		end
		table.insert(baked, {
			time = (kf.frame - 1) / GothicSentinelAnim.FPS,
			bones = pose,
		})
	end
	return {
		duration = duration,
		keyframes = baked,
	}
end

-- Shared vigilant combat guard base (matches `guard` in `build_gothic_sentinel_detailed_anim.py`).
local GUARD: { [string]: RawBoneKey } = {
	Root = { 0, 0, 0, 0, 0, -0.06 },
	Spine = { 4, -6, 0 },
	Chest = { 3, -6, 0 },
	Head = { -5, 11, 0 },
	Cloak_Tail = { 6, 0, 2 },
	Thigh_L = { -14, 0, 2 },
	Shin_L = { 18, 0, 0 },
	Thigh_R = { -8, 0, -2 },
	Shin_R = { 12, 0, 0 },
	UpperArm_L = { -10, -8, 6 },
	Forearm_L = { -14, -10, 0 },
	UpperArm_R = { 6, 6, -6 },
	Forearm_R = { -16, 4, 0 },
	Sword = { -6, 0, 0 },
}

local function mergeGuard(overrides: { [string]: RawBoneKey }): { [string]: RawBoneKey }
	local out = table.clone(GUARD)
	for k, v in pairs(overrides) do
		out[k] = v
	end
	return out
end

-- 1. IDLE_DETAILED (60 frames, 2.0 s loop): 2-stage breathing, head scan, cape wind billow.
local CLIP_IDLE = bakeClip({
	{ frame = 1, bones = GUARD },
	{
		frame = 16,
		bones = mergeGuard({
			Root = { 0, 0, 0, 0, 0, -0.02 },
			Spine = { 2, -4, 0 },
			Chest = { -1, -4, 0 },
			Head = { -2, 16, -2 },
			Cloak_Tail = { 13, 0, 4 },
			UpperArm_L = { -14, -10, 8 },
			Forearm_L = { -18, -12, 0 },
			UpperArm_R = { 2, 8, -8 },
			Forearm_R = { -20, 6, 0 },
			Sword = { -10, 0, 0 },
		}),
	},
	{
		frame = 31,
		bones = mergeGuard({
			Root = { 0, 0, 0, 0, 0, -0.07 },
			Spine = { 5, -8, 0 },
			Chest = { 4, -8, 0 },
			Head = { -6, 6, 2 },
			Cloak_Tail = { 5, 0, -1 },
			UpperArm_L = { -8, -6, 5 },
			Forearm_L = { -12, -8, 0 },
			UpperArm_R = { 8, 4, -5 },
			Forearm_R = { -14, 2, 0 },
			Sword = { -4, 0, 0 },
		}),
	},
	{
		frame = 46,
		bones = mergeGuard({
			Root = { 0, 0, 0, 0, 0, -0.03 },
			Spine = { 2, -5, 0 },
			Chest = { 0, -5, 0 },
			Head = { -3, 12, 0 },
			Cloak_Tail = { 11, 0, 3 },
			UpperArm_L = { -12, -9, 7 },
			Forearm_L = { -16, -11, 0 },
			UpperArm_R = { 4, 7, -7 },
			Forearm_R = { -18, 5, 0 },
			Sword = { -8, 0, 0 },
		}),
	},
	{ frame = 61, bones = GUARD },
})

-- 2. WALK_DETAILED (32 frames, 1.07 s loop): Contact / Down / Passing / Up with knee bends.
local WALK_CONTACT_L: { [string]: RawBoneKey } = {
	Root = { 0, 0, 0, 0, 0, -0.08 },
	Spine = { 6, 8, 2 },
	Chest = { 6, -14, -2 },
	Head = { -8, 8, 0 },
	Cloak_Tail = { 10, 0, 4 },
	Thigh_L = { -30, 0, 0 },
	Shin_L = { 8, 0, 0 },
	Thigh_R = { 22, 0, 0 },
	Shin_R = { 26, 0, 0 },
	UpperArm_L = { 6, -6, 6 },
	Forearm_L = { -16, -10, 0 },
	UpperArm_R = { -14, 4, -8 },
	Forearm_R = { -12, 2, 0 },
	Sword = { 4, 0, 0 },
}

local CLIP_WALK = bakeClip({
	{ frame = 1, bones = WALK_CONTACT_L },
	{
		frame = 5,
		bones = {
			Root = { 0, 0, 0, 0, 0, -0.18 },
			Spine = { 9, 5, 3 },
			Chest = { 8, -8, -3 },
			Head = { -11, 4, 0 },
			Cloak_Tail = { 12, 0, 6 },
			Thigh_L = { -24, 0, 0 },
			Shin_L = { 30, 0, 0 },
			Thigh_R = { 10, 0, 0 },
			Shin_R = { 46, 0, 0 },
			UpperArm_L = { 2, -8, 6 },
			Forearm_L = { -20, -10, 0 },
			UpperArm_R = { -10, 2, -10 },
			Forearm_R = { -14, 2, 0 },
			Sword = { 6, 0, 0 },
		},
	},
	{
		frame = 9,
		bones = {
			Root = { 0, 0, 0, 0, 0, 0.04 },
			Spine = { 5, 0, 0 },
			Chest = { 4, 0, 0 },
			Head = { -6, 0, 0 },
			Cloak_Tail = { 8, 0, 0 },
			Thigh_L = { 4, 0, 0 },
			Shin_L = { 6, 0, 0 },
			Thigh_R = { -28, 0, 0 },
			Shin_R = { 44, 0, 0 },
			UpperArm_L = { -8, -10, 6 },
			Forearm_L = { -18, -10, 0 },
			UpperArm_R = { 4, 4, -8 },
			Forearm_R = { -12, 2, 0 },
			Sword = { 4, 0, 0 },
		},
	},
	{
		frame = 17,
		bones = {
			Root = { 0, 0, 0, 0, 0, -0.08 },
			Spine = { 6, -8, -2 },
			Chest = { 6, 14, 2 },
			Head = { -8, -8, 0 },
			Cloak_Tail = { 10, 0, -4 },
			Thigh_L = { 22, 0, 0 },
			Shin_L = { 26, 0, 0 },
			Thigh_R = { -30, 0, 0 },
			Shin_R = { 8, 0, 0 },
			UpperArm_L = { -18, -12, 8 },
			Forearm_L = { -20, -10, 0 },
			UpperArm_R = { 10, 6, -10 },
			Forearm_R = { -10, 2, 0 },
			Sword = { 8, 0, 0 },
		},
	},
	{
		frame = 21,
		bones = {
			Root = { 0, 0, 0, 0, 0, -0.18 },
			Spine = { 9, -5, -3 },
			Chest = { 8, 8, 3 },
			Head = { -11, -4, 0 },
			Cloak_Tail = { 12, 0, -6 },
			Thigh_L = { 10, 0, 0 },
			Shin_L = { 46, 0, 0 },
			Thigh_R = { -24, 0, 0 },
			Shin_R = { 30, 0, 0 },
			UpperArm_L = { -14, -10, 8 },
			Forearm_L = { -24, -10, 0 },
			UpperArm_R = { 6, 4, -10 },
			Forearm_R = { -12, 2, 0 },
			Sword = { 6, 0, 0 },
		},
	},
	{
		frame = 25,
		bones = {
			Root = { 0, 0, 0, 0, 0, 0.04 },
			Spine = { 5, 0, 0 },
			Chest = { 4, 0, 0 },
			Head = { -6, 0, 0 },
			Cloak_Tail = { 8, 0, 0 },
			Thigh_L = { -28, 0, 0 },
			Shin_L = { 44, 0, 0 },
			Thigh_R = { 4, 0, 0 },
			Shin_R = { 6, 0, 0 },
			UpperArm_L = { -4, -8, 6 },
			Forearm_L = { -18, -10, 0 },
			UpperArm_R = { -4, 4, -8 },
			Forearm_R = { -12, 2, 0 },
			Sword = { 4, 0, 0 },
		},
	},
	{ frame = 33, bones = WALK_CONTACT_L },
})

-- 3. ATTACK_COMBO (48 frames, 1.6 s): Windup coil -> Diagonal Slash -> Reverse Backhand Cleave.
local CLIP_ATTACK_COMBO = bakeClip({
	{ frame = 1, bones = GUARD },
	{
		frame = 10,
		bones = {
			Root = { 0, 0, 0, 0, 0.16, -0.18 },
			Spine = { -4, -18, -3 },
			Chest = { -10, -24, -4 },
			Head = { 12, 38, 0 },
			Cloak_Tail = { 22, 18, 12 },
			Thigh_L = { -26, 0, 4 },
			Shin_L = { 30, 0, 0 },
			Thigh_R = { 16, 0, -4 },
			Shin_R = { 18, 0, 0 },
			UpperArm_L = { -24, -20, 10 },
			Forearm_L = { -28, -22, 0 },
			UpperArm_R = { -66, -24, -24 },
			Forearm_R = { -38, -10, 0 },
			Sword = { -32, 0, -14 },
		},
	},
	{
		frame = 16,
		bones = {
			Root = { 0, 0, 0, 0, -0.34, -0.14 },
			Spine = { 8, 12, 3 },
			Chest = { 10, 16, 4 },
			Head = { -14, -24, 0 },
			Cloak_Tail = { 14, -14, -10 },
			Thigh_L = { 18, 0, 2 },
			Shin_L = { 14, 0, 0 },
			Thigh_R = { -32, 0, -2 },
			Shin_R = { 32, 0, 0 },
			UpperArm_L = { 18, 16, 20 },
			Forearm_L = { -10, 8, 0 },
			UpperArm_R = { -44, 30, 10 },
			Forearm_R = { -16, 12, 0 },
			Sword = { -14, 14, 10 },
		},
	},
	{
		frame = 24,
		bones = {
			Root = { 0, 0, 0, 0, -0.26, -0.24 },
			Spine = { 12, 20, 4 },
			Chest = { 12, 28, 6 },
			Head = { -18, -40, 0 },
			Cloak_Tail = { 8, -14, -8 },
			Thigh_L = { 10, 0, 4 },
			Shin_L = { 28, 0, 0 },
			Thigh_R = { -36, 0, -4 },
			Shin_R = { 42, 0, 0 },
			UpperArm_L = { 10, 12, 18 },
			Forearm_L = { -24, -10, 0 },
			UpperArm_R = { -26, 48, 22 },
			Forearm_R = { -24, 18, 0 },
			Sword = { -16, 20, 14 },
		},
	},
	{
		frame = 31,
		bones = {
			Root = { 0, 0, 0, 0, -0.44, -0.06 },
			Spine = { 8, -16, -4 },
			Chest = { 6, -26, -6 },
			Head = { -12, 36, 0 },
			Cloak_Tail = { 20, 16, 12 },
			Thigh_L = { -26, 0, 4 },
			Shin_L = { 22, 0, 0 },
			Thigh_R = { 16, 0, -4 },
			Shin_R = { 16, 0, 0 },
			UpperArm_L = { -22, -24, 12 },
			Forearm_L = { -24, -20, 0 },
			UpperArm_R = { -48, -42, -28 },
			Forearm_R = { -12, -16, 0 },
			Sword = { -14, -18, -12 },
		},
	},
	{
		frame = 37,
		bones = {
			Root = { 0, 0, 0, 0, -0.28, -0.10 },
			Spine = { 6, -12, -2 },
			Chest = { 4, -18, -2 },
			Head = { -8, 26, 0 },
			Cloak_Tail = { 12, 8, 6 },
			Thigh_L = { -20, 0, 2 },
			Shin_L = { 22, 0, 0 },
			Thigh_R = { 6, 0, -2 },
			Shin_R = { 14, 0, 0 },
			UpperArm_L = { -16, -16, 8 },
			Forearm_L = { -20, -14, 0 },
			UpperArm_R = { -16, -24, -16 },
			Forearm_R = { -10, -6, 0 },
			Sword = { 0, -6, 0 },
		},
	},
	{ frame = 49, bones = GUARD },
})

-- 4. PHANTOMSTEP (36 frames, 1.2 s): Low predator crouch -> Aerodynamic dash -> Ambush slash.
local CLIP_PHANTOM_STEP = bakeClip({
	{ frame = 1, bones = GUARD },
	{
		frame = 7,
		bones = {
			Root = { 0, 0, 0, 0, 0.14, -0.44 },
			Spine = { 22, -12, 0 },
			Chest = { 18, -14, 0 },
			Head = { -32, 24, 0 },
			Cloak_Tail = { -10, 0, 4 },
			Thigh_L = { -46, 0, 6 },
			Shin_L = { 62, 0, 0 },
			Thigh_R = { -16, 0, -6 },
			Shin_R = { 54, 0, 0 },
			UpperArm_L = { -20, -26, 10 },
			Forearm_L = { -28, -24, 0 },
			UpperArm_R = { 26, -20, -26 },
			Forearm_R = { -14, -12, 0 },
			Sword = { -6, -10, 0 },
		},
	},
	{
		frame = 15,
		bones = {
			Root = { 0, 0, 0, 0, -0.60, -0.26 },
			Spine = { 22, -14, 0 },
			Chest = { 18, -18, 0 },
			Head = { -34, 28, 0 },
			Cloak_Tail = { 16, 0, 6 },
			Thigh_L = { -36, 0, 4 },
			Shin_L = { 42, 0, 0 },
			Thigh_R = { 46, 0, -4 },
			Shin_R = { 38, 0, 0 },
			UpperArm_L = { -14, -22, 12 },
			Forearm_L = { -24, -20, 0 },
			UpperArm_R = { 28, -22, -34 },
			Forearm_R = { -16, -12, 0 },
			Sword = { -10, -12, -10 },
		},
	},
	{
		frame = 22,
		bones = {
			Root = { 0, 0, 0, 0, -0.78, -0.14 },
			Spine = { 12, 18, 4 },
			Chest = { 12, 24, 6 },
			Head = { -20, -36, 0 },
			Cloak_Tail = { 18, -18, -10 },
			Thigh_L = { 22, 0, 4 },
			Shin_L = { 18, 0, 0 },
			Thigh_R = { -38, 0, -4 },
			Shin_R = { 38, 0, 0 },
			UpperArm_L = { 16, 18, 22 },
			Forearm_L = { -12, 8, 0 },
			UpperArm_R = { -46, 36, 14 },
			Forearm_R = { -16, 16, 0 },
			Sword = { -14, 16, 12 },
		},
	},
	{ frame = 37, bones = GUARD },
})

-- 5. HITSTUN (20 frames, 0.67 s): Sharp impact flinch & recovery to guard.
local CLIP_HITSTUN = bakeClip({
	{ frame = 1, bones = GUARD },
	{
		frame = 5,
		bones = {
			Root = { 0, 0, 0, 0, 0.30, -0.14 },
			Spine = { -16, 12, 6 },
			Chest = { -22, 16, 6 },
			Head = { -24, -18, -6 },
			Cloak_Tail = { -12, -12, -8 },
			Thigh_L = { -22, 0, 8 },
			Shin_L = { 24, 0, 0 },
			Thigh_R = { 10, 0, -8 },
			Shin_R = { 20, 0, 0 },
			UpperArm_L = { -26, 20, 28 },
			Forearm_L = { -18, 12, 0 },
			UpperArm_R = { -32, -22, -28 },
			Forearm_R = { -20, -14, 0 },
			Sword = { -14, 0, 0 },
		},
	},
	{
		frame = 12,
		bones = {
			Root = { 0, 0, 0, 0, 0.16, -0.10 },
			Spine = { -4, 4, 2 },
			Chest = { -6, 6, 2 },
			Head = { -8, -6, 0 },
			Cloak_Tail = { 14, 6, 4 },
			Thigh_L = { -16, 0, 4 },
			Shin_L = { 20, 0, 0 },
			Thigh_R = { -2, 0, -4 },
			Shin_R = { 16, 0, 0 },
			UpperArm_L = { -14, 4, 14 },
			Forearm_L = { -16, -2, 0 },
			UpperArm_R = { -10, -4, -14 },
			Forearm_R = { -16, 0, 0 },
			Sword = { -6, 0, 0 },
		},
	},
	{ frame = 21, bones = GUARD },
})

-- 6. DEATH_DETAILED (42 frames, 1.4 s): Recoil -> Right knee drop with sword plant -> Collapse flat.
local CLIP_DEATH = bakeClip({
	{ frame = 1, bones = GUARD },
	{
		frame = 7,
		bones = {
			Root = { -14, 0, 0, 0, 0.28, -0.16 },
			Spine = { -12, -8, 0 },
			Chest = { -18, -10, 0 },
			Head = { -24, 12, 0 },
			Cloak_Tail = { -8, 0, 0 },
			Thigh_L = { -20, 0, 6 },
			Shin_L = { 26, 0, 0 },
			Thigh_R = { 12, 0, -6 },
			Shin_R = { 20, 0, 0 },
			UpperArm_L = { -22, 16, 24 },
			Forearm_L = { -24, 10, 0 },
			UpperArm_R = { -28, -18, -26 },
			Forearm_R = { -26, -12, 0 },
			Sword = { -10, 0, 0 },
		},
	},
	{
		frame = 17,
		bones = {
			Root = { 8, 0, 0, 0, 0.42, -0.82 },
			Spine = { 18, -6, 0 },
			Chest = { 20, -8, 0 },
			Head = { 10, 6, 0 },
			Cloak_Tail = { -4, 0, 4 },
			Thigh_L = { -64, 0, 6 },
			Shin_L = { 68, 0, 0 },
			Thigh_R = { 6, 0, -6 },
			Shin_R = { 88, 0, 0 },
			UpperArm_L = { -10, -14, 16 },
			Forearm_L = { -14, -8, 0 },
			UpperArm_R = { 10, -8, -18 },
			Forearm_R = { 12, 0, 0 },
			Sword = { 16, 0, 0 },
		},
	},
	{
		frame = 32,
		bones = {
			Root = { -86, 6, 0, 0, 1.50, -1.82 },
			Spine = { -2, 0, 0 },
			Chest = { -2, 0, 0 },
			Head = { -10, -10, 0 },
			Cloak_Tail = { 12, 0, 0 },
			Thigh_L = { -10, 0, 10 },
			Shin_L = { 14, 0, 0 },
			Thigh_R = { -4, 0, -12 },
			Shin_R = { 10, 0, 0 },
			UpperArm_L = { -12, 14, 38 },
			Forearm_L = { -18, 10, 0 },
			UpperArm_R = { -16, -16, -42 },
			Forearm_R = { -14, -10, 0 },
			Sword = { 20, -12, 0 },
		},
	},
	{
		frame = 43,
		bones = {
			Root = { -87, 6, 0, 0, 1.52, -1.84 },
			Spine = { 0, 0, 0 },
			Chest = { 0, 0, 0 },
			Head = { -8, -12, 0 },
			Cloak_Tail = { -4, 0, 0 },
			Thigh_L = { -8, 0, 12 },
			Shin_L = { 10, 0, 0 },
			Thigh_R = { -2, 0, -14 },
			Shin_R = { 6, 0, 0 },
			UpperArm_L = { -8, 16, 42 },
			Forearm_L = { -14, 12, 0 },
			UpperArm_R = { -12, -18, -46 },
			Forearm_R = { -10, -12, 0 },
			Sword = { 24, -14, 0 },
		},
	},
})

local CLIPS: { [string]: Clip } = {
	Idle_Detailed = CLIP_IDLE,
	Walk_Detailed = CLIP_WALK,
	Attack_Combo = CLIP_ATTACK_COMBO,
	PhantomStep = CLIP_PHANTOM_STEP,
	Hitstun = CLIP_HITSTUN,
	Death_Detailed = CLIP_DEATH,
}

function GothicSentinelAnim.neutral(): BonePose
	local pose: BonePose = {}
	for _, bname in ipairs(GothicSentinelAnim.BONES) do
		pose[bname] = CFrame.identity
	end
	return pose
end

function GothicSentinelAnim.blend(a: BonePose, b: BonePose, alpha: number): BonePose
	local t = clamp01(alpha)
	local out: BonePose = {}
	for _, bname in ipairs(GothicSentinelAnim.BONES) do
		local ca = a[bname] or CFrame.identity
		local cb = b[bname] or CFrame.identity
		out[bname] = ca:Lerp(cb, t)
	end
	return out
end

function GothicSentinelAnim.sampleClip(clipName: string, timeSeconds: number, looped: boolean?): BonePose
	local clip = CLIPS[clipName]
	if not clip then
		return GothicSentinelAnim.neutral()
	end
	local t = if looped then (timeSeconds % clip.duration) else math.clamp(timeSeconds, 0, clip.duration)
	local kfs = clip.keyframes
	local prev = kfs[1]
	local nextKf = kfs[#kfs]
	for i = 1, #kfs - 1 do
		if t >= kfs[i].time and t <= kfs[i + 1].time then
			prev = kfs[i]
			nextKf = kfs[i + 1]
			break
		end
	end
	local span = nextKf.time - prev.time
	local alpha = if span > 1e-5 then smoothstep((t - prev.time) / span) else 1
	return GothicSentinelAnim.blend(prev.bones, nextKf.bones, alpha)
end

-- Locomotion: blends `Idle_Detailed` and `Walk_Detailed` smoothly by normalized move speed.
function GothicSentinelAnim.locomotionPose(idleTime: number, walkTime: number, speedFactor: number): BonePose
	local s = clamp01(speedFactor)
	if s <= 0.02 then
		return GothicSentinelAnim.sampleClip("Idle_Detailed", idleTime, true)
	elseif s >= 0.98 then
		return GothicSentinelAnim.sampleClip("Walk_Detailed", walkTime, true)
	end
	local idle = GothicSentinelAnim.sampleClip("Idle_Detailed", idleTime, true)
	local walk = GothicSentinelAnim.sampleClip("Walk_Detailed", walkTime, true)
	return GothicSentinelAnim.blend(idle, walk, s)
end

-- Telegraph windup (`progress` in [0, 1]): drives frames 1..10 of `Attack_Combo` (deep overhead coil).
function GothicSentinelAnim.windupPose(progress: number): BonePose
	local windupEnd = 9 / GothicSentinelAnim.FPS
	return GothicSentinelAnim.sampleClip("Attack_Combo", clamp01(progress) * windupEnd, false)
end

-- Strike follow-through (`progress` in [0, 1]): drives frames 10..49 of `Attack_Combo` (2-hit cleave).
function GothicSentinelAnim.strikePose(progress: number): BonePose
	local startT = 9 / GothicSentinelAnim.FPS
	local endT = CLIP_ATTACK_COMBO.duration
	return GothicSentinelAnim.sampleClip("Attack_Combo", startT + clamp01(progress) * (endT - startT), false)
end

-- Paso Fantasma dash stance: samples the crouched aerodynamic dash streak (frames 7..17 of `PhantomStep`).
function GothicSentinelAnim.phantomStepPose(progress: number): BonePose
	local startT = 6 / GothicSentinelAnim.FPS
	local dashT = 16 / GothicSentinelAnim.FPS
	return GothicSentinelAnim.sampleClip("PhantomStep", startT + clamp01(progress) * (dashT - startT), false)
end

-- Hitstun stagger (`progress` in [0, 1]): plays `Hitstun` clip with subtle hit-alternating recoil.
function GothicSentinelAnim.hitstunPose(progress: number): BonePose
	return GothicSentinelAnim.sampleClip("Hitstun", clamp01(progress) * CLIP_HITSTUN.duration, false)
end

-- Dazed stagger sway while hard-stunned (parry, Tank war cry, Support shockwave).
function GothicSentinelAnim.stunPose(clock: number): BonePose
	local sway = math.sin(clock * 5.2)
	local wobble = math.cos(clock * 7.4)
	local base = GothicSentinelAnim.sampleClip("Hitstun", 4 / GothicSentinelAnim.FPS, false)
	base.Spine = toRobloxDelta({ 14 + wobble * 4, sway * 10, sway * 6 })
	base.Chest = toRobloxDelta({ 12 - wobble * 3, sway * 8, sway * 5 })
	base.Head = toRobloxDelta({ 18 + wobble * 6, -sway * 16, sway * 10 })
	base.Cloak_Tail = toRobloxDelta({ 8 + wobble * 5, -sway * 8, 0 })
	return base
end

-- Death collapse (`progress` in [0, 1]): returns `(bonePose, fadeAlpha)` playing `Death_Detailed`
-- (recoil -> drop to one knee planting sword -> collapse flat onto floor -> fade out).
function GothicSentinelAnim.deathPose(progress: number): (BonePose, number)
	local u = clamp01(progress)
	local animU = math.min(u / 0.78, 1)
	local pose = GothicSentinelAnim.sampleClip("Death_Detailed", animU * CLIP_DEATH.duration, false)
	local fadeAlpha = if u <= 0.68 then 0 elseif u >= 1 then 1 else clamp01((u - 0.68) / 0.32)
	return pose, fadeAlpha
end

--=============================================================================
-- Self test
--=============================================================================

function GothicSentinelAnim.selfTest()
	-- Every clip returns all 14 bones with valid CFrames.
	for clipName, _ in pairs(CLIPS) do
		local pose = GothicSentinelAnim.sampleClip(clipName, 0.25, false)
		for _, bname in ipairs(GothicSentinelAnim.BONES) do
			assert(pose[bname] ~= nil, `clip {clipName} must populate bone {bname}`)
		end
	end

	-- Walk cycle articulates thighs AND knees differently across phases.
	local walkA = GothicSentinelAnim.sampleClip("Walk_Detailed", 4 / 30, true)
	local walkB = GothicSentinelAnim.sampleClip("Walk_Detailed", 20 / 30, true)
	assert(walkA.Thigh_L ~= walkA.Thigh_R, "walk stride separates left and right thighs")
	assert(walkA.Shin_L ~= walkB.Shin_L, "walk cycle articulates knees across stride")
	assert(walkA.Cloak_Tail ~= CFrame.identity, "walk cycle animates cape trail")

	-- Attack windup and strike produce distinct sword/arm/torso motion.
	local w0 = GothicSentinelAnim.windupPose(0)
	local w1 = GothicSentinelAnim.windupPose(1)
	local sImpact = GothicSentinelAnim.strikePose(0.18)
	assert(w0.UpperArm_R ~= w1.UpperArm_R, "attack windup raises right arm")
	assert(w1.UpperArm_R ~= sImpact.UpperArm_R and w1.Sword ~= sImpact.Sword, "attack strike sweeps arm and sword")

	-- PhantomStep drops Root into aerodynamic dash crouch and leans forward.
	local ps = GothicSentinelAnim.phantomStepPose(0.85)
	assert(ps.Root.Position.Y < -0.2 and ps.Root.Position.Z < -0.3, "phantom step drops low and surges forward")

	-- Death drops to knee mid-clip and settles flat on the floor with fadeAlpha reaching 1.
	local dMid, fadeMid = GothicSentinelAnim.deathPose(0.32)
	local dEnd, fadeEnd = GothicSentinelAnim.deathPose(1)
	assert(dMid.Shin_R ~= CFrame.identity, "death kneels on right knee mid-collapse")
	assert(dEnd.Root.Position.Y < -1.5 and dEnd.Root.Position.Z > 1.0, "death collapses down and back onto floor")
	assert(fadeMid == 0 and fadeEnd == 1, "death fades out only after collapsing")
end

return GothicSentinelAnim
