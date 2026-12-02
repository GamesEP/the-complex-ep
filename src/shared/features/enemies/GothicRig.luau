--!strict
--[[
	Pure keyframe sampler for the skinned single-mesh Gothic enemy rigs (the four Centinelas, the
	four Cazadores, Detonante, Coloso, Artillero and Voltaico), selected by the model's
	`SkinnedRig` attribute.

	Clip data under `gothic/` is generated from the .blend files by
	`blender/animations/export_gothic_clips.py` — every key is the bone's own delta in Roblox mesh
	axes about its head, which `EnemyAnimator.applyBonePose` maps into `Bone.Transform`. A profile
	below only says which slice of which clip plays in which enemy phase. See docs/combat.md.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)

local GothicRig = {}

export type BonePose = { [string]: CFrame }

type Clip = {
	duration: number,
	times: { number },
	poses: { BonePose },
}

-- A slice of a clip in authored frames (0-based, 30 FPS), played by phase progress or by clock.
export type Slice = {
	clip: string,
	from: number?,
	to: number?,
	loop: boolean?,
	rate: number?,
	snap: boolean?,
}

export type Profile = {
	id: string,
	bones: { string },
	clips: { [string]: Clip },
	idle: string,
	walk: string,
	attack: string,
	-- Frame where the generic windup hands over to the strike tail of `attack`.
	impact: number,
	hitstun: string,
	death: string,
	-- Phase-driven poses, keyed by the server `Phase` attribute.
	specials: { [string]: Slice },
	-- Strike tails that replace `attack` after a special windup (the slam, the throw).
	strikes: { [string]: Slice },
	-- Locomotion phases that run the walk cycle faster (the axe enemy sprinting to its axe).
	sprints: { [string]: number },
	-- A weapon bone parked out of sight while a model attribute is true (the thrown axe). The
	-- weapon is part of the one skinned mesh, so it cannot be hidden by transparency alone.
	stow: { attribute: string, bone: string }?,
	-- The gun's recoil tail, played on the `fire`/`beamFire` event over `fireSeconds`.
	fire: Slice?,
	fireSeconds: number?,
	-- The barrel tip in the body Part's space, at the aim key a shot leaves from and at the
	-- rail-beam brace. The server never animates bones, so it spawns shots at
	-- `body.CFrame * muzzle`; measured by blender/animations/probe_gothic_muzzle.py.
	muzzle: Vector3?,
	beamMuzzle: Vector3?,
}

export type State = {
	phase: string?,
	phaseProgress: number,
	isStunned: boolean,
	hitstunU: number?,
	strikeU: number?,
	-- Seconds since the last `fire`/`beamFire` event (nil or negative when none is playing).
	fireElapsed: number?,
	lastWindupPhase: string?,
	clock: number,
	idleTime: number,
	walkCycles: number,
	speedFactor: number,
}

local FPS = 30

-- Default length of a gun's recoil tail; Config.ENEMY_FIRE_ANIM_SECONDS for the Motor6D rigs.
GothicRig.FIRE_SECONDS = 0.36

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function bake(data: any): ({ string }, { [string]: Clip })
	local bones: { string } = data.bones
	local clips: { [string]: Clip } = {}
	for name, raw in pairs(data.clips) do
		local times: { number } = {}
		local poses: { BonePose } = {}
		for _, key in ipairs(raw.keys) do
			local pose: BonePose = {}
			for _, bone in ipairs(bones) do
				local v = key[bone]
				if v then
					pose[bone] = CFrame.new(v[5] or 0, v[6] or 0, v[7] or 0, v[1], v[2], v[3], v[4])
				else
					pose[bone] = CFrame.identity
				end
			end
			table.insert(times, key.f / FPS)
			table.insert(poses, pose)
		end
		clips[name] = { duration = math.max(raw.frames / FPS, 1 / FPS), times = times, poses = poses }
	end
	return bones, clips
end

local function makeProfile(id: string, data: any, spec: any): Profile
	local bones, clips = bake(data)
	for _, field in ipairs({ "idle", "walk", "attack", "hitstun", "death" }) do
		assert(clips[spec[field]], `{id}: missing clip {spec[field]}`)
	end
	return {
		id = id,
		bones = bones,
		clips = clips,
		idle = spec.idle,
		walk = spec.walk,
		attack = spec.attack,
		impact = spec.impact,
		hitstun = spec.hitstun,
		death = spec.death,
		specials = spec.specials or {},
		strikes = spec.strikes or {},
		sprints = spec.sprints or {},
		stow = spec.stow,
		fire = spec.fire,
		fireSeconds = spec.fireSeconds,
		muzzle = spec.muzzle,
		beamMuzzle = spec.beamMuzzle,
	}
end

-- The four Cazadores share one clip set (blender/animations/gothic_ranged_kit.py): the gun lifts
-- from the carry to aim by frame 7, then the recoil tail plays on each shot.
local function cazador(
	name: string,
	data: any,
	options: { beam: boolean?, fireSeconds: number?, muzzle: Vector3, beamMuzzle: Vector3? }
): any
	local spec: any = {
		idle = "Idle_" .. name,
		walk = "Walk_" .. name,
		attack = "Fire_" .. name,
		impact = 7,
		hitstun = "Hitstun",
		death = "Death_" .. name,
		-- The back leap is short (0.34 s); the clip crouches, tucks and lands across it.
		specials = { evade = { clip = "Evade", from = 0, to = 12, snap = true } },
		fire = { clip = "Fire_" .. name, from = 7, to = data.clips["Fire_" .. name].frames },
		fireSeconds = options.fireSeconds,
		muzzle = options.muzzle,
		beamMuzzle = options.beamMuzzle,
	}
	if options.beam then
		spec.specials.beamCharge = { clip = "Beam_Charge", from = 0, to = 39 }
	end
	return spec
end

local PROFILES: { [string]: Profile } = {
	GothicSentinel = makeProfile("GothicSentinel", require(script.Parent.gothic.SentinelClips), {
		idle = "Idle_Detailed",
		walk = "Walk_Detailed",
		attack = "Attack_Combo",
		impact = 9,
		hitstun = "Hitstun",
		death = "Death_Detailed",
		-- Paso Fantasma: the crouched dash streak, frames 6..16.
		specials = { phantomStep = { clip = "PhantomStep", from = 6, to = 16, snap = true } },
	}),
	GothicMace = makeProfile("GothicMace", require(script.Parent.gothic.MaceClips), {
		idle = "Idle_Mace",
		walk = "Walk_Mace",
		attack = "Attack_Smash",
		impact = 13,
		hitstun = "Hitstun",
		death = "Death_Mace",
		-- Overhead hoist to the peak at frame 17, then the floor slam plays on `slamImpact`.
		specials = { slamWindup = { clip = "Slam_Windup", from = 0, to = 17 } },
		strikes = { slamWindup = { clip = "Slam_Windup", from = 17, to = 44 } },
	}),
	GothicDual = makeProfile("GothicDual", require(script.Parent.gothic.DualClips), {
		idle = "Idle_Dual",
		walk = "Walk_Dual",
		attack = "Attack_CrossSlash",
		impact = 9,
		hitstun = "Hitstun",
		death = "Death_Dual",
		-- One authored revolution per 24 frames; 1.9x matches the old rig's whirl speed.
		specials = { spin = { clip = "Tornado_Spin", loop = true, rate = 1.9, snap = true } },
	}),
	GothicAxe = makeProfile("GothicAxe", require(script.Parent.gothic.AxeClips), {
		idle = "Idle_Axe",
		walk = "Walk_Axe",
		attack = "Attack_Cleave",
		impact = 12,
		hitstun = "Hitstun",
		death = "Death_Axe",
		-- Javelin coil to frame 15, then the release whip plays on the throw's `strike`.
		specials = { axeThrowWindup = { clip = "Axe_Throw", from = 0, to = 15 } },
		strikes = { axeThrowWindup = { clip = "Axe_Throw", from = 15, to = 38 } },
		sprints = { axeRetrieve = 1.6 },
		stow = { attribute = Attr.Enemy.AxeThrown, bone = "Axe" },
	}),
	GothicDetonante = makeProfile("GothicDetonante", require(script.Parent.gothic.DetonanteClips), {
		idle = "Idle_Detonante",
		walk = "Run_Detonante",
		attack = "Fuse",
		impact = 20,
		hitstun = "Hitstun",
		death = "Death_Detonante",
		-- Hunch, arms thrown up, trembling, then flared open at the brink as the fuse runs out.
		specials = { fuse = { clip = "Fuse", from = 0, to = 24 } },
	}),
	GothicColoso = makeProfile("GothicColoso", require(script.Parent.gothic.ColosoClips), {
		idle = "Idle_Coloso",
		walk = "Walk_Coloso",
		-- The grab: the generic `windup` coils to frame 12, `lunge` drives the arms in and clamps.
		attack = "Grab",
		impact = 12,
		hitstun = "Hitstun",
		death = "Death_Coloso",
		specials = {
			lunge = { clip = "Grab", from = 12, to = 22 },
			holding = { clip = "Hold", loop = true },
			rushWindup = { clip = "Rush_Windup", from = 0, to = 21 },
			rush = { clip = "Rush", loop = true },
		},
	}),
	GothicArtillero = makeProfile("GothicArtillero", require(script.Parent.gothic.ArtilleroClips), {
		idle = "Idle_Artillero",
		walk = "Walk_Artillero",
		attack = "Mortar",
		impact = 16,
		hitstun = "Hitstun",
		death = "Death_Artillero",
		-- Brace and aim the hand-mortar skyward, then the launch recoil through the recovery.
		specials = {
			areaWindup = { clip = "Mortar", from = 0, to = 16 },
			recover = { clip = "Mortar", from = 16, to = 34 },
		},
	}),
	GothicVoltaico = makeProfile("GothicVoltaico", require(script.Parent.gothic.VoltaicoClips), {
		idle = "Idle_Voltaico",
		walk = "Walk_Voltaico",
		attack = "Surge",
		impact = 15,
		hitstun = "Hitstun",
		death = "Death_Voltaico",
		-- Coil tight, then flare the claws open; the aura stride loops while the surge is live.
		specials = {
			contactWindup = { clip = "Surge", from = 0, to = 15 },
			contactActive = { clip = "Surge_Active", loop = true },
		},
	}),
	GothicRifle = makeProfile(
		"GothicRifle",
		require(script.Parent.gothic.RifleClips),
		cazador("Rifle", require(script.Parent.gothic.RifleClips), {
			beam = true,
			muzzle = Vector3.new(-0.02, 2.13, -3.57),
			beamMuzzle = Vector3.new(0.01, 1.92, -3.52),
		})
	),
	GothicShotgun = makeProfile(
		"GothicShotgun",
		require(script.Parent.gothic.ShotgunClips),
		cazador("Shotgun", require(script.Parent.gothic.ShotgunClips), { muzzle = Vector3.new(0, 2.11, -2.55) })
	),
	GothicCannon = makeProfile(
		"GothicCannon",
		require(script.Parent.gothic.CannonClips),
		cazador("Cannon", require(script.Parent.gothic.CannonClips), {
			beam = true,
			muzzle = Vector3.new(-0.02, 2.13, -3.23),
			beamMuzzle = Vector3.new(0.01, 1.91, -3.18),
		})
	),
	-- The minigun's volley is six rounds 0.11 s apart, so its buzz plays over the whole burst.
	GothicMinigun = makeProfile(
		"GothicMinigun",
		require(script.Parent.gothic.MinigunClips),
		cazador(
			"Minigun",
			require(script.Parent.gothic.MinigunClips),
			{ fireSeconds = 0.7, muzzle = Vector3.new(0, 2.42, -3.11) }
		)
	),
}

-- Every phase that winds up into a strike, so the animator can remember which one came last.
GothicRig.WINDUP_PHASES = { windup = true, slamWindup = true, axeThrowWindup = true }

function GothicRig.profile(id: any): Profile?
	if type(id) ~= "string" then
		return nil
	end
	return PROFILES[id]
end

function GothicRig.neutral(profile: Profile): BonePose
	local pose: BonePose = {}
	for _, bone in ipairs(profile.bones) do
		pose[bone] = CFrame.identity
	end
	return pose
end

function GothicRig.blend(profile: Profile, a: BonePose, b: BonePose, alpha: number): BonePose
	local t = clamp01(alpha)
	local out: BonePose = {}
	for _, bone in ipairs(profile.bones) do
		out[bone] = (a[bone] or CFrame.identity):Lerp(b[bone] or CFrame.identity, t)
	end
	return out
end

function GothicRig.sampleClip(profile: Profile, clipName: string, timeSeconds: number, looped: boolean?): BonePose
	local clip = profile.clips[clipName]
	if not clip then
		return GothicRig.neutral(profile)
	end
	local t = if looped then timeSeconds % clip.duration else math.clamp(timeSeconds, 0, clip.duration)
	local times = clip.times
	local n = #times
	if t <= times[1] then
		return clip.poses[1]
	elseif t >= times[n] then
		return clip.poses[n]
	end
	for i = 1, n - 1 do
		if t <= times[i + 1] then
			local span = times[i + 1] - times[i]
			local alpha = if span > 1e-5 then (t - times[i]) / span else 1
			return GothicRig.blend(profile, clip.poses[i], clip.poses[i + 1], alpha)
		end
	end
	return clip.poses[n]
end

local function sampleSlice(profile: Profile, slice: Slice, progress: number, clock: number): BonePose
	if slice.loop then
		return GothicRig.sampleClip(profile, slice.clip, clock * (slice.rate or 1), true)
	end
	local from = (slice.from or 0) / FPS
	local to = if slice.to then slice.to / FPS else profile.clips[slice.clip].duration
	return GothicRig.sampleClip(profile, slice.clip, from + clamp01(progress) * (to - from), false)
end

local function locomotion(profile: Profile, state: State, walkRate: number): BonePose
	local walkDur = profile.clips[profile.walk].duration
	local walkT = state.walkCycles * walkRate * walkDur
	local s = clamp01(state.speedFactor)
	if walkRate > 1 or s >= 0.98 then
		return GothicRig.sampleClip(profile, profile.walk, walkT, true)
	end
	local idle = GothicRig.sampleClip(profile, profile.idle, state.idleTime, true)
	if s <= 0.02 then
		return idle
	end
	return GothicRig.blend(profile, idle, GothicRig.sampleClip(profile, profile.walk, walkT, true), s)
end

-- Dazed sway while hard-stunned (parry, Tank war cry, Support shockwave): the hitstun recoil
-- held at frame 4 with the torso and head wobbling on top.
local function stunPose(profile: Profile, clock: number): BonePose
	local sway = math.sin(clock * 5.2)
	local wobble = math.cos(clock * 7.4)
	local base = table.clone(GothicRig.sampleClip(profile, profile.hitstun, 4 / FPS, false))
	local function lean(bone: string, pitch: number, yaw: number, roll: number)
		if base[bone] then
			base[bone] = CFrame.Angles(math.rad(-pitch), math.rad(yaw), math.rad(roll)) * base[bone]
		end
	end
	lean("Spine", 6 + wobble * 4, sway * 10, sway * 6)
	lean("Chest", 5 - wobble * 3, sway * 8, sway * 5)
	lean("Head", 10 + wobble * 6, -sway * 16, sway * 10)
	return base
end

-- Returns the target pose for this frame and whether it should snap rather than blend in (fast
-- dashes and the spin, which would otherwise smear across the blend).
function GothicRig.resolvePose(profile: Profile, state: State): (BonePose, boolean)
	local phase = state.phase or ""
	if state.isStunned then
		return stunPose(profile, state.clock), false
	elseif phase == "hitstun" and state.hitstunU then
		local dur = profile.clips[profile.hitstun].duration
		return GothicRig.sampleClip(profile, profile.hitstun, clamp01(state.hitstunU) * dur, false), false
	end

	local special = profile.specials[phase]
	if special then
		return sampleSlice(profile, special, state.phaseProgress, state.clock), special.snap == true
	end

	local strikeU = state.strikeU
	if strikeU and strikeU >= 0 and strikeU < 1 then
		local tail = state.lastWindupPhase and profile.strikes[state.lastWindupPhase]
		if tail then
			return sampleSlice(profile, tail, strikeU, state.clock), strikeU < 0.24
		end
		return sampleSlice(profile, { clip = profile.attack, from = profile.impact }, strikeU, state.clock),
			strikeU < 0.24
	end

	local fireElapsed = state.fireElapsed
	if profile.fire and fireElapsed and fireElapsed >= 0 then
		local fireU = fireElapsed / (profile.fireSeconds or GothicRig.FIRE_SECONDS)
		if fireU < 1 then
			-- The first kick snaps so the shot reads as a punch rather than a drift.
			return sampleSlice(profile, profile.fire, fireU, state.clock), fireU < 0.15
		end
	end

	if phase == "windup" then
		return sampleSlice(
			profile,
			{ clip = profile.attack, from = 0, to = profile.impact },
			state.phaseProgress,
			state.clock
		),
			false
	end

	return locomotion(profile, state, profile.sprints[phase] or 1), false
end

-- World position of the gun's barrel tip for a body at `bodyCFrame`, or nil for a rig with no gun.
-- `beam` asks for the rail-beam brace, falling back to the aim pose for guns without one.
function GothicRig.muzzleWorld(profile: Profile?, bodyCFrame: CFrame, beam: boolean?): Vector3?
	if not profile then
		return nil
	end
	local offset = (beam and profile.beamMuzzle) or profile.muzzle
	return if offset then bodyCFrame * offset else nil
end

-- Where a stowed weapon bone is parked, in mesh axes: far enough under the arena floor that
-- the isometric camera can never see it, while every vertex stays rigidly on that one bone.
GothicRig.STOW_OFFSET = CFrame.new(0, -400, 0)

-- Death collapse (`progress` in [0, 1]): returns `(bonePose, fadeAlpha)`; the clip finishes at
-- 78% so the body lies still before it fades.
function GothicRig.deathPose(profile: Profile, progress: number): (BonePose, number)
	local u = clamp01(progress)
	local dur = profile.clips[profile.death].duration
	local pose = GothicRig.sampleClip(profile, profile.death, math.min(u / 0.78, 1) * dur, false)
	local fadeAlpha = if u <= 0.68 then 0 elseif u >= 1 then 1 else clamp01((u - 0.68) / 0.32)
	return pose, fadeAlpha
end

--=============================================================================
-- Self test
--=============================================================================

local function angleBetween(a: CFrame, b: CFrame): number
	local _, angle = a:ToObjectSpace(b):ToAxisAngle()
	return math.abs(angle)
end

local function makeTestState(overrides: { [string]: any }): State
	local s: State = {
		phase = "chase",
		phaseProgress = 0,
		isStunned = false,
		hitstunU = nil,
		strikeU = nil,
		fireElapsed = nil,
		lastWindupPhase = nil,
		clock = 0.4,
		idleTime = 0.4,
		walkCycles = 0.25,
		speedFactor = 1,
	}
	for k, v in pairs(overrides) do
		(s :: any)[k] = v
	end
	return s
end

local function assertPhaseDiffers(
	id: string,
	a: { [string]: any },
	b: { [string]: any },
	bone: string,
	why: string,
	minDeg: number?
)
	local p = PROFILES[id]
	local poseA = GothicRig.resolvePose(p, makeTestState(a))
	local poseB = GothicRig.resolvePose(p, makeTestState(b))
	-- "Gun" is the whole chain down to the right forearm, the gun's real heading: a recoil is
	-- shared between the chest rocking back and the arm, so neither bone alone shows it.
	local function pick(pose: BonePose): CFrame
		if bone == "Gun" then
			return (pose.Root * pose.Spine * pose.Chest * pose.UpperArm_R * pose.Forearm_R).Rotation
		end
		return pose[bone]
	end
	local turned = angleBetween(pick(poseA), pick(poseB))
	assert(turned > math.rad(minDeg or 10), `{id}: {why} (turned {math.floor(math.deg(turned) * 10) / 10} deg)`)
end

local function testAllProfiles()
	for id, profile in pairs(PROFILES) do
		-- Every clip populates every bone at any time.
		for clipName in pairs(profile.clips) do
			local pose = GothicRig.sampleClip(profile, clipName, 0.37, false)
			for _, bone in ipairs(profile.bones) do
				assert(pose[bone], `{id}.{clipName} must populate {bone}`)
			end
		end

		-- The walk cycle swings the legs apart and differs half a cycle later.
		local walkA = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.25 }))
		local walkB = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.75 }))
		assert(angleBetween(walkA.Thigh_L, walkB.Thigh_L) > math.rad(10), `{id}: walk cycle must swing the thighs`)

		-- The windup ends where the strike begins, so the handover never pops.
		local w1 = GothicRig.resolvePose(profile, makeTestState({ phase = "windup", phaseProgress = 1 }))
		local s0 = GothicRig.resolvePose(profile, makeTestState({ phase = "recover", strikeU = 0 }))
		local w0 = GothicRig.resolvePose(profile, makeTestState({ phase = "windup", phaseProgress = 0 }))
		assert(angleBetween(w1.UpperArm_R, s0.UpperArm_R) < math.rad(2), `{id}: windup must hand over to strike`)
		-- Upper arm alone, or the whole arm: the Cazadores lift their gun mostly at the elbow.
		local armTurn = math.max(
			angleBetween(w0.UpperArm_R, w1.UpperArm_R),
			angleBetween(w0.UpperArm_R * w0.Forearm_R, w1.UpperArm_R * w1.Forearm_R)
		)
		assert(armTurn > math.rad(15), `{id}: windup must raise the weapon arm`)

		-- Death drops the body and fades only once it has fallen.
		local _, fadeMid = GothicRig.deathPose(profile, 0.3)
		local dEnd, fadeEnd = GothicRig.deathPose(profile, 1)
		assert(dEnd.Root.Position.Y < -0.8, `{id}: death must collapse to the floor`)
		assert(fadeMid == 0 and fadeEnd == 1, `{id}: death fades only after collapsing`)

		-- Stun differs from the plain hitstun hold.
		local st = GothicRig.resolvePose(profile, makeTestState({ isStunned = true, clock = 1.1 }))
		assert(
			angleBetween(st.Head, GothicRig.sampleClip(profile, profile.hitstun, 4 / FPS, false).Head) > 1e-3,
			`{id}: stun sways`
		)
	end
end

local function testMeleeSpecials()
	-- Each weapon's signature special is wired to its server phase.
	assert(PROFILES.GothicSentinel.specials.phantomStep, "sentinel: Paso Fantasma pose")
	assert(PROFILES.GothicMace.specials.slamWindup and PROFILES.GothicMace.strikes.slamWindup, "mace: slam")
	assert(PROFILES.GothicDual.specials.spin, "dual: spin")
	assert(PROFILES.GothicAxe.specials.axeThrowWindup and PROFILES.GothicAxe.strikes.axeThrowWindup, "axe: throw")

	-- The dual spin really turns the whole body around the vertical axis.
	local dual = PROFILES.GothicDual
	local spinA = GothicRig.resolvePose(dual, makeTestState({ phase = "spin", clock = 0 }))
	local spinB = GothicRig.resolvePose(dual, makeTestState({ phase = "spin", clock = 0.1 }))
	local _, yawA = spinA.Root:ToEulerAnglesYXZ()
	local _, yawB = spinB.Root:ToEulerAnglesYXZ()
	assert(math.abs(yawA - yawB) > math.rad(30), "dual spin must rotate the root quickly")

	-- After the slam windup, the strike plays the slam, not the plain smash.
	local mace = PROFILES.GothicMace
	local slam =
		GothicRig.resolvePose(mace, makeTestState({ phase = "recover", strikeU = 0.5, lastWindupPhase = "slamWindup" }))
	local smash =
		GothicRig.resolvePose(mace, makeTestState({ phase = "recover", strikeU = 0.5, lastWindupPhase = "windup" }))
	assert(angleBetween(slam.UpperArm_R, smash.UpperArm_R) > math.rad(5), "mace slam strike differs from smash")

	-- Only the axe rig stows its weapon, and only while the axe is thrown.
	assert(PROFILES.GothicAxe.stow and PROFILES.GothicAxe.stow.bone == "Axe", "axe stows its axe bone")
	assert(PROFILES.GothicMace.stow == nil, "mace keeps its weapon")
end

local function testNonMeleePhases()
	-- Every server phase of the non-melee kinds has a pose of its own (Config.ENEMY_ATTACKS).
	local chase = { phase = "chase", speedFactor = 0 }
	assertPhaseDiffers(
		"GothicDetonante",
		chase,
		{ phase = "fuse", phaseProgress = 0.9 },
		"UpperArm_R",
		"fuse throws the arms up"
	)
	assertPhaseDiffers(
		"GothicColoso",
		chase,
		{ phase = "lunge", phaseProgress = 0.8 },
		"UpperArm_L",
		"lunge drives the arms forward"
	)
	assertPhaseDiffers(
		"GothicColoso",
		chase,
		{ phase = "holding", clock = 0.2 },
		"Forearm_R",
		"holding crushes in a hug"
	)
	assertPhaseDiffers(
		"GothicColoso",
		chase,
		{ phase = "rushWindup", phaseProgress = 0.6 },
		"Spine",
		"rush windup drops the shoulder"
	)
	assertPhaseDiffers("GothicColoso", chase, { phase = "rush", clock = 0.1 }, "Thigh_L", "rush charges")
	assertPhaseDiffers(
		"GothicArtillero",
		chase,
		{ phase = "areaWindup", phaseProgress = 1 },
		"UpperArm_L",
		"mortar aims skyward"
	)
	assertPhaseDiffers(
		"GothicArtillero",
		{ phase = "areaWindup", phaseProgress = 1 },
		{ phase = "recover", phaseProgress = 0.15 },
		"UpperArm_L",
		"mortar kicks on launch"
	)
	assertPhaseDiffers(
		"GothicVoltaico",
		chase,
		{ phase = "contactWindup", phaseProgress = 1 },
		"UpperArm_L",
		"surge flares the claws"
	)
	assertPhaseDiffers(
		"GothicVoltaico",
		chase,
		{ phase = "contactActive", clock = 0.3 },
		"UpperArm_R",
		"surge stride keeps the arms out"
	)
	for _, id in ipairs({ "GothicRifle", "GothicShotgun", "GothicCannon", "GothicMinigun" }) do
		assertPhaseDiffers(id, chase, { phase = "evade", phaseProgress = 0.35 }, "Thigh_L", "evade tucks the legs")
		-- The minigun buzzes a few degrees per round instead of kicking once.
		local kick = if id == "GothicMinigun" then 5 else 10
		assertPhaseDiffers(
			id,
			chase,
			{ phase = "chase", fireElapsed = 0.06 },
			"Gun",
			"a shot lifts and kicks the gun",
			kick
		)
	end
	assertPhaseDiffers(
		"GothicRifle",
		chase,
		{ phase = "beamCharge", phaseProgress = 0.5 },
		"Thigh_R",
		"rifle braces for the beam"
	)
	assertPhaseDiffers(
		"GothicCannon",
		chase,
		{ phase = "beamCharge", phaseProgress = 0.5 },
		"Thigh_R",
		"cannon braces for the beam"
	)
	assert(PROFILES.GothicShotgun.specials.beamCharge == nil, "only the rifle and cannon charge a beam")
	assert((PROFILES.GothicMinigun.fireSeconds or 0) > GothicRig.FIRE_SECONDS, "the minigun buzz spans its whole burst")
	assert(PROFILES.GothicDual.fire == nil, "melee rigs have no recoil tail")
end

local function testMuzzlesAndUnknownProfile()
	-- Shots leave the gun: in front of the body and up at the shoulder, never from its feet.
	for _, id in ipairs({ "GothicRifle", "GothicShotgun", "GothicCannon", "GothicMinigun" }) do
		local p = PROFILES[id]
		for _, beam in ipairs({ false, true }) do
			local tip = GothicRig.muzzleWorld(p, CFrame.new(10, 2.5, 0), beam)
			assert(tip, `{id}: has a muzzle`)
			assert(tip.Z < -2 and tip.Y > 4 and math.abs(tip.X - 10) < 0.5, `{id}: muzzle sits at the barrel`)
		end
		-- The body's yaw carries the muzzle round with it.
		local turned = GothicRig.muzzleWorld(p, CFrame.Angles(0, math.rad(90), 0), false) :: Vector3
		assert(turned.X < -2, `{id}: muzzle follows the body's facing`)
	end
	assert(PROFILES.GothicRifle.beamMuzzle and PROFILES.GothicCannon.beamMuzzle, "beam guns brace their own muzzle")
	assert(GothicRig.muzzleWorld(PROFILES.GothicDual, CFrame.identity) == nil, "melee rigs have no muzzle")
	assert(GothicRig.muzzleWorld(nil, CFrame.identity) == nil, "a part-built rig has no muzzle")

	-- Unknown rigs resolve to nothing rather than a wrong skeleton.
	assert(GothicRig.profile("Nope") == nil and GothicRig.profile(nil) == nil, "unknown rig ids return nil")
end

function GothicRig.selfTest()
	testAllProfiles()
	testMeleeSpecials()
	testNonMeleePhases()
	testMuzzlesAndUnknownProfile()
end

return GothicRig
