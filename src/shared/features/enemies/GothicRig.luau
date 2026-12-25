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
	-- Optional runtime dynamics computed by EnemyAnimator for procedural secondary motion.
	turnRate: number?,
	accel: number?,
	hitCount: number?,
	strikeCount: number?,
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
		spec.specials.beamCharge = { clip = "Beam_Charge", from = 0, to = 37 }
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
			colossusStompWindup = { clip = "Stomp_Coloso", from = 0, to = 16 },
		},
		strikes = {
			colossusStompWindup = { clip = "Stomp_Coloso", from = 16, to = 36 },
		},
	}),
	GothicArtillero = makeProfile("GothicArtillero", require(script.Parent.gothic.ArtilleroClips), {
		idle = "Idle_Artillero",
		walk = "Walk_Artillero",
		attack = "Mortar",
		impact = 16,
		hitstun = "Hitstun",
		death = "Death_Artillero",
		-- Plague Alchemist: vial barrage arc (`areaWindup`), brass sprayer (`miasmaSpray*`), and spore smoke (`sporeCloud`).
		specials = {
			areaWindup = { clip = "Mortar", from = 0, to = 16 },
			miasmaSprayWindup = { clip = "Spray_Artillero", from = 0, to = 14 },
			miasmaSprayActive = { clip = "Spray_Artillero", from = 14, to = 32 },
			sporeCloudWindup = { clip = "Mortar", from = 0, to = 16 },
			recover = { clip = "Mortar", from = 16, to = 34 },
		},
		strikes = {
			areaWindup = { clip = "Mortar", from = 16, to = 34 },
			miasmaSprayWindup = { clip = "Spray_Artillero", from = 14, to = 44 },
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
			muzzle = Vector3.new(-0.02, 2.11, -3.77),
		})
	),
	GothicShotgun = makeProfile(
		"GothicShotgun",
		require(script.Parent.gothic.ShotgunClips),
		cazador("Shotgun", require(script.Parent.gothic.ShotgunClips), { muzzle = Vector3.new(0.01, 2.13, -2.94) })
	),
	GothicCannon = makeProfile(
		"GothicCannon",
		require(script.Parent.gothic.CannonClips),
		cazador("Cannon", require(script.Parent.gothic.CannonClips), {
			beam = true,
			muzzle = Vector3.new(2.43, 5.38, -2.49),
			beamMuzzle = Vector3.new(1.89, 6.02, -2.78),
		})
	),
	-- The organ-gun's volley is six rounds 0.11 s apart, so its buzz plays over the whole burst.
	GothicMinigun = makeProfile(
		"GothicMinigun",
		require(script.Parent.gothic.MinigunClips),
		cazador(
			"Minigun",
			require(script.Parent.gothic.MinigunClips),
			{ fireSeconds = 0.7, muzzle = Vector3.new(0, 2.33, -3.40) }
		)
	),
	GothicPreacher = makeProfile("GothicPreacher", require(script.Parent.gothic.PreacherClips), {
		idle = "Idle_Preacher",
		walk = "Walk_Preacher",
		attack = "Channel_Preacher",
		impact = 19,
		hitstun = "Hitstun",
		death = "Death_Preacher",
		specials = {
			preacherChannel = { clip = "Channel_Preacher", from = 0, to = 19 },
			preacherFlashWindup = { clip = "Channel_Preacher", from = 0, to = 19 },
		},
		strikes = {
			preacherChannel = { clip = "Channel_Preacher", from = 19, to = 41 },
			preacherFlashWindup = { clip = "Channel_Preacher", from = 19, to = 41 },
		},
	}),
	GothicGargoyle = makeProfile("GothicGargoyle", require(script.Parent.gothic.GargoyleClips), {
		idle = "Idle_Gargoyle",
		walk = "Walk_Gargoyle",
		attack = "Dive_Gargoyle",
		impact = 8,
		hitstun = "Hitstun",
		death = "Death_Gargoyle",
		specials = {
			gargoyleDiveWindup = { clip = "Dive_Gargoyle", from = 0, to = 8 },
			gargoyleDive = { clip = "Dive_Gargoyle", from = 8, to = 25, snap = true },
		},
		fire = { clip = "Fire_Gargoyle", from = 0, to = 24 },
		fireSeconds = 0.42,
		muzzle = Vector3.new(0, 1.35, -2.35),
	}),
	GothicJailer = makeProfile("GothicJailer", require(script.Parent.gothic.JailerClips), {
		idle = "Idle_Jailer",
		walk = "Walk_Jailer",
		attack = "ChainCast_Jailer",
		impact = 9,
		hitstun = "Hitstun",
		death = "Death_Jailer",
		specials = {
			jailerChainWindup = { clip = "ChainCast_Jailer", from = 0, to = 9 },
		},
		strikes = {
			jailerChainWindup = { clip = "ChainCast_Jailer", from = 9, to = 35 },
		},
	}),
	GothicInquisitor = makeProfile("GothicInquisitor", require(script.Parent.gothic.InquisitorClips), {
		idle = "Idle_Inquisitor",
		walk = "Walk_Inquisitor",
		attack = "ShadowSlash_Inquisitor",
		impact = 5,
		hitstun = "Hitstun",
		death = "Death_Inquisitor",
		specials = {
			inquisitorVanish = { clip = "Vanish_Inquisitor", from = 0, to = 15, snap = true },
			inquisitorBlink = { clip = "Vanish_Inquisitor", from = 7, to = 15, snap = true },
		},
	}),
	GothicHound = makeProfile("GothicHound", require(script.Parent.gothic.HoundClips), {
		idle = "Idle_Hound",
		walk = "Walk_Hound",
		attack = "Bite_Hound",
		impact = 12,
		hitstun = "Hitstun",
		death = "Death_Hound",
	}),
	GothicFrostKnight = makeProfile("GothicFrostKnight", require(script.Parent.gothic.FrostKnightClips), {
		idle = "Idle_FrostKnight",
		walk = "Walk_FrostKnight",
		attack = "Breath_FrostKnight",
		impact = 14,
		hitstun = "Hitstun",
		death = "Death_FrostKnight",
		specials = {
			frostBreathWindup = { clip = "Breath_FrostKnight", from = 0, to = 14 },
			frostBreathActive = { clip = "Breath_FrostKnight", from = 14, to = 32 },
			iceWallWindup = { clip = "WallSlam_FrostKnight", from = 0, to = 16 },
			frostNovaWindup = { clip = "Nova_FrostKnight", from = 0, to = 12 },
		},
		strikes = {
			iceWallWindup = { clip = "WallSlam_FrostKnight", from = 16, to = 38 },
			frostNovaWindup = { clip = "Nova_FrostKnight", from = 12, to = 28 },
		},
	}),
	GothicNecromancer = makeProfile("GothicNecromancer", require(script.Parent.gothic.NecromancerClips), {
		idle = "Idle_Necromancer",
		walk = "Walk_Necromancer",
		attack = "Cast_Necromancer",
		impact = 14,
		hitstun = "Hitstun",
		death = "Death_Necromancer",
		specials = {
			necroSummonWindup = { clip = "Summon_Necromancer", from = 0, to = 18 },
			boneLinkChannel = { clip = "Cast_Necromancer", from = 0, to = 16 },
			spectralStep = { clip = "Cast_Necromancer", from = 14, to = 26, snap = true },
		},
		strikes = {
			necroSummonWindup = { clip = "Summon_Necromancer", from = 18, to = 40 },
		},
	}),
	GothicSkeleton = makeProfile("GothicSkeleton", require(script.Parent.gothic.SkeletonClips), {
		idle = "Idle_Skeleton",
		walk = "Walk_Skeleton",
		attack = "Attack_Skeleton",
		impact = 14,
		hitstun = "Hitstun",
		death = "Death_Skeleton",
	}),
}

-- Every phase that winds up into a strike, so the animator can remember which one came last.
GothicRig.WINDUP_PHASES = {
	windup = true,
	slamWindup = true,
	axeThrowWindup = true,
	preacherChannel = true,
	preacherFlashWindup = true,
	gargoyleDiveWindup = true,
	jailerChainWindup = true,
	colossusStompWindup = true,
	frostBreathWindup = true,
	iceWallWindup = true,
	frostNovaWindup = true,
	necroSummonWindup = true,
	boneLinkChannel = true,
	miasmaSprayWindup = true,
	sporeCloudWindup = true,
	dualCrossWindup = true,
}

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

-- `out` is written and returned when given (it may be `a` or `b`), so a caller that runs every
-- frame for every enemy allocates no table. Without it the result is a new table.
function GothicRig.blend(profile: Profile, a: BonePose, b: BonePose, alpha: number, out: BonePose?): BonePose
	local t = clamp01(alpha)
	local into: BonePose = out or {}
	local identity = CFrame.identity
	for _, bone in ipairs(profile.bones) do
		into[bone] = (a[bone] or identity):Lerp(b[bone] or identity, t)
	end
	return into
end

function GothicRig.copy(profile: Profile, from: BonePose, into: BonePose): BonePose
	for _, bone in ipairs(profile.bones) do
		into[bone] = from[bone]
	end
	return into
end

-- An authored key is shared by every enemy on that clip: hand it out only to a caller that asked
-- for no table of its own, because the procedural layer writes into the pose it is given.
local function keyPose(profile: Profile, key: BonePose, out: BonePose?): BonePose
	return if out then GothicRig.copy(profile, key, out) else key
end

function GothicRig.sampleClip(
	profile: Profile,
	clipName: string,
	timeSeconds: number,
	looped: boolean?,
	linear: boolean?,
	out: BonePose?
): BonePose
	local clip = profile.clips[clipName]
	if not clip then
		return keyPose(profile, GothicRig.neutral(profile), out)
	end
	local t = if looped then timeSeconds % clip.duration else math.clamp(timeSeconds, 0, clip.duration)
	local times = clip.times
	local n = #times
	if t <= times[1] then
		return keyPose(profile, clip.poses[1], out)
	elseif t >= times[n] then
		return keyPose(profile, clip.poses[n], out)
	end
	for i = 1, n - 1 do
		if t <= times[i + 1] then
			local span = times[i + 1] - times[i]
			local alpha = if span > 1e-5 then (t - times[i]) / span else 1
			-- Smoothstep easing eliminates robotic linear pop-stops between authored Blender keys,
			-- while continuous full-spin loops (`linear = true`) keep constant angular velocity.
			if not linear then
				alpha = alpha * alpha * (3 - 2 * alpha)
			end
			return GothicRig.blend(profile, clip.poses[i], clip.poses[i + 1], alpha, out)
		end
	end
	return keyPose(profile, clip.poses[n], out)
end

local function sampleSlice(profile: Profile, slice: Slice, progress: number, clock: number, out: BonePose): BonePose
	if slice.loop then
		return GothicRig.sampleClip(
			profile,
			slice.clip,
			clock * (slice.rate or 1),
			true,
			slice.clip == "Tornado_Spin",
			out
		)
	end
	local from = (slice.from or 0) / FPS
	local to = if slice.to then slice.to / FPS else profile.clips[slice.clip].duration
	return GothicRig.sampleClip(profile, slice.clip, from + clamp01(progress) * (to - from), false, false, out)
end

-- The walk half of an idle/walk mix, read straight back by the blend below it.
local walkScratch: { [Profile]: BonePose } = {}

local function locomotion(profile: Profile, state: State, walkRate: number, out: BonePose): BonePose
	local walkDur = profile.clips[profile.walk].duration
	local walkT = state.walkCycles * walkRate * walkDur
	local s = clamp01(state.speedFactor)
	if walkRate > 1 or s >= 0.98 then
		return GothicRig.sampleClip(profile, profile.walk, walkT, true, false, out)
	end
	local idle = GothicRig.sampleClip(profile, profile.idle, state.idleTime, true, false, out)
	if s <= 0.02 then
		return idle
	end
	-- Smoothstep ease between idle and walk so starts/stops glide without twitching on low speeds.
	local smooth = s * s * (3 - 2 * s)
	local scratch = walkScratch[profile]
	if not scratch then
		scratch = {}
		walkScratch[profile] = scratch
	end
	local walk = GothicRig.sampleClip(profile, profile.walk, walkT, true, false, scratch)
	return GothicRig.blend(profile, idle, walk, smooth, out)
end

-- Helper to multiply an additive delta rotation/translation onto an existing bone pose safely.
local function addBoneRot(
	pose: BonePose,
	bone: string,
	pitchDeg: number,
	yawDeg: number,
	rollDeg: number,
	posOffset: Vector3?
)
	local cur = pose[bone]
	if not cur then
		return
	end
	-- Turns the bone in place: the rotation is applied in mesh axes, the position is kept.
	local position = cur.Position
	local turned = CFrame.Angles(math.rad(-pitchDeg), math.rad(yawDeg), math.rad(rollDeg)) * (cur - position)
	pose[bone] = turned + (if posOffset then position + posOffset else position)
end

local function addCloakRot(pose: BonePose, rx: number, ry: number, rz: number)
	if rawget(pose, "Cloak_Tail") ~= nil then
		addBoneRot(pose, "Cloak_Tail", rx, ry, rz)
	end
	if rawget(pose, "Cloak") ~= nil then
		addBoneRot(pose, "Cloak", rx, ry, rz)
	end
end

-- Buckled-knee dazed stagger while hard-stunned (parry, Rugido, Descarga): drops hips with
-- asymmetric knee wobble, slumps shoulders/arms, and rolls the head in a heavy dizzy loop.
local function stunPose(profile: Profile, clock: number, out: BonePose): BonePose
	local sway = math.sin(clock * 4.6)
	local wobble = math.cos(clock * 6.8)
	local tremor = math.sin(clock * 15) * 0.5
	local base = GothicRig.sampleClip(profile, profile.hitstun, 4 / FPS, false, false, out)
	local isQuadruped = rawget(base, "FrontLeg_L") ~= nil
	addBoneRot(
		base,
		"Root",
		if isQuadruped then 1 + wobble * 2 else 4 + wobble * 3,
		sway * 7,
		sway * 5,
		Vector3.new(sway * 0.14, (if isQuadruped then -0.04 else -0.22) - math.abs(wobble) * 0.05, 0)
	)
	addBoneRot(base, "Spine", (if isQuadruped then 2 else 10) + wobble * 4, sway * 12, sway * 8)
	addBoneRot(base, "Chest", (if isQuadruped then 0 else 8) - wobble * 3, sway * 10, sway * 6)
	addBoneRot(base, "Head", (if isQuadruped then 6 else 18) + wobble * 8, -sway * 22, sway * 14 + tremor * 3)
	addBoneRot(base, "UpperArm_L", -12 + wobble * 8, 0, -14 - sway * 6)
	addBoneRot(base, "UpperArm_R", -14 - wobble * 8, 0, 14 - sway * 6)
	addBoneRot(base, "Thigh_L", -12 - sway * 5, 0, -4)
	addBoneRot(base, "Shin_L", 20 + sway * 6, 0, 0)
	addBoneRot(base, "Thigh_R", -12 + sway * 5, 0, 4)
	addBoneRot(base, "Shin_R", 20 - sway * 6, 0, 0)
	addCloakRot(base, 14 + math.abs(sway) * 8, -sway * 10, sway * 8)
	return base
end

local WINDUP_TENSION_PHASES: { [string]: boolean } = {
	windup = true,
	slamWindup = true,
	axeThrowWindup = true,
	beamCharge = true,
	fuse = true,
	rushWindup = true,
	areaWindup = true,
	contactWindup = true,
	preacherChannel = true,
	preacherFlashWindup = true,
	gargoyleDiveWindup = true,
	jailerChainWindup = true,
	colossusStompWindup = true,
	frostBreathWindup = true,
	iceWallWindup = true,
	frostNovaWindup = true,
	necroSummonWindup = true,
	boneLinkChannel = true,
	miasmaSprayWindup = true,
	sporeCloudWindup = true,
	dualCrossWindup = true,
}

-- Procedural secondary-motion layer applied on top of baked clips: turn banking, velocity pitch,
-- cloak billow & whip, escalating windup micro-tremor, alternating directional hitstun flinch,
-- strike flourish variation, and living idle breathing/head-scan. Writes into `out`, which must
-- never be an authored key.
local function applyDynamics(out: BonePose, state: State): BonePose
	local phase = state.phase or ""
	if state.isStunned or phase == "spin" then
		return out
	end
	local clock = state.clock
	local speed = clamp01(state.speedFactor)
	local turn = math.clamp(state.turnRate or 0, -5, 5)
	local accel = math.clamp(state.accel or 0, -1, 1)

	-- 1. Directional alternating hitstun reel (whips upper body left/right across combo hits).
	if phase == "hitstun" and state.hitstunU then
		local u = clamp01(state.hitstunU)
		local dir = if (state.hitCount or 1) % 2 == 1 then 1 else -1
		local snap = math.sin(math.min(u * 2.2, 1) * math.pi * 0.5) * (1 - u * 0.65)
		local shiver = math.sin(u * math.pi * 7) * 5 * (1 - u)
		addBoneRot(out, "Spine", -8 * snap, dir * 18 * snap + shiver, dir * 8 * snap)
		addBoneRot(out, "Chest", -10 * snap, dir * 22 * snap, dir * 10 * snap)
		addBoneRot(out, "Head", -12 * snap, -dir * 20 * snap, -dir * 12 * snap)
		addBoneRot(out, "UpperArm_L", -10 * snap, dir * 12 * snap, -14 * snap)
		addBoneRot(out, "UpperArm_R", -10 * snap, -dir * 12 * snap, 14 * snap)
		addCloakRot(out, 26 * snap, -dir * 22 * snap, dir * 14 * snap)
		return out
	end

	-- 2. Turn banking, head anticipation lead, acceleration pitch, and dynamic cloak physics.
	local isQuadruped = rawget(out, "FrontLeg_L") ~= nil
	if math.abs(turn) > 0.05 or speed > 0.08 or math.abs(accel) > 0.05 then
		local bank = math.clamp(turn * 3.8, -14, 14)
		local headLead = math.clamp(turn * 6.5, -24, 24)
		-- Quadrupeds carry a horizontal spine, so pitching Spine/Chest forward dips the front legs
		-- toward the floor; keep quadruped pitch lean minimal while preserving turn banking.
		local pitchLean = accel * (if isQuadruped then 1.5 else 7.5)
		addBoneRot(out, "Spine", pitchLean * 0.6, -bank * 0.35, bank * 0.65)
		addBoneRot(out, "Chest", pitchLean * 0.4, -bank * 0.45, bank * 0.5)
		addBoneRot(out, "Head", -pitchLean * 0.4, headLead, -bank * 0.4)
		local cloakBillow = speed * 14 + math.sin(clock * 9.5) * (2.5 + speed * 5.5) + math.max(accel, 0) * 10
		addCloakRot(out, cloakBillow, -bank * 1.4, -bank * 0.9)
	end

	-- 3. Escalating windup charge tension & micro-tremor peaking before release (`sin(p * pi)` so
	-- `p = 1` lands smoothly onto the exact authored strike handover with zero pop).
	if WINDUP_TENSION_PHASES[phase] then
		local p = clamp01(state.phaseProgress)
		local env = math.sin(p * math.pi)
		if env > 1e-3 then
			local vib = math.sin(clock * (32 + p * 26)) * (2.4 + p * 4.2) * env
			local coil = env * 6.0
			addBoneRot(out, "Spine", -coil * 0.4, vib * 0.45, vib * 0.3)
			addBoneRot(out, "Chest", -coil * 0.6, vib * 0.75, vib * 0.4)
			addBoneRot(out, "Head", coil * 0.5, -vib * 0.6, 0)
			addBoneRot(out, "UpperArm_R", -coil * 0.45 + vib * 0.45, 0, -vib * 0.35)
			addCloakRot(out, 14 * env + math.abs(vib) * 1.4, vib * 0.9, 0)
		end
	end

	-- 4. Subtle alternating strike flourish + weapon whip follow-through so swings feel organic.
	local strikeU = state.strikeU
	if strikeU and strikeU >= 0 and strikeU < 1 then
		local alt = if (state.strikeCount or 1) % 2 == 1 then 1 else -1
		local whip = math.sin(clamp01(strikeU) * math.pi)
		addBoneRot(out, "Chest", 4 * whip, alt * 10 * whip, alt * 4 * whip)
		addBoneRot(out, "UpperArm_R", 5 * whip, alt * 8 * whip, alt * 5 * whip)
		addCloakRot(out, 22 * whip, -alt * 18 * whip, alt * 10 * whip)
	end

	-- 5. Organic living idle breathing & subtle scanning when nearly stationary.
	if speed < 0.25 and not WINDUP_TENSION_PHASES[phase] and not (strikeU and strikeU >= 0 and strikeU < 1) then
		local idleWeight = 1 - speed / 0.25
		local breath = math.sin(state.idleTime * 2.4) * idleWeight
		local scan = math.sin(state.idleTime * 0.85) * idleWeight
		addBoneRot(out, "Chest", breath * 2.8, scan * 3.5, 0, Vector3.new(0, breath * 0.03, 0))
		addBoneRot(out, "Head", -breath * 2.2, scan * 11, scan * 3)
		addCloakRot(out, 5 * idleWeight + math.sin(state.idleTime * 1.9) * 4 * idleWeight, scan * 4, 0)
	end

	return out
end

-- Returns the target pose for this frame and whether it should snap rather than blend in (fast
-- dashes and the spin, which would otherwise smear across the blend). The pose is written into
-- `scratch` when given; it is only good until the caller's next use of that table. Keep one per
-- profile: a bone left over from another skeleton picks the wrong stun and cloak motion.
function GothicRig.resolvePose(profile: Profile, state: State, scratch: BonePose?): (BonePose, boolean)
	local out: BonePose = scratch or {}
	local phase = state.phase or ""
	if state.isStunned then
		return stunPose(profile, state.clock, out), false
	elseif phase == "hitstun" and state.hitstunU then
		local dur = profile.clips[profile.hitstun].duration
		local pose = GothicRig.sampleClip(profile, profile.hitstun, clamp01(state.hitstunU) * dur, false, false, out)
		return applyDynamics(pose, state), false
	end

	local special = profile.specials[phase]
	if special then
		local pose = sampleSlice(profile, special, state.phaseProgress, state.clock, out)
		return applyDynamics(pose, state), special.snap == true
	end

	local strikeU = state.strikeU
	if strikeU and strikeU >= 0 and strikeU < 1 then
		local tail = state.lastWindupPhase and profile.strikes[state.lastWindupPhase]
		if tail then
			local pose = sampleSlice(profile, tail, strikeU, state.clock, out)
			return applyDynamics(pose, state), false
		end
		local pose = sampleSlice(profile, { clip = profile.attack, from = profile.impact }, strikeU, state.clock, out)
		return applyDynamics(pose, state), false
	end

	local fireElapsed = state.fireElapsed
	if profile.fire and fireElapsed and fireElapsed >= 0 then
		local fireU = fireElapsed / (profile.fireSeconds or GothicRig.FIRE_SECONDS)
		if fireU < 1 then
			-- The first kick snaps so the shot reads as a punch rather than a drift.
			local pose = sampleSlice(profile, profile.fire, fireU, state.clock, out)
			return applyDynamics(pose, state), fireU < 0.15
		end
	end

	if phase == "windup" then
		local pose = sampleSlice(
			profile,
			{ clip = profile.attack, from = 0, to = profile.impact },
			state.phaseProgress,
			state.clock,
			out
		)
		return applyDynamics(pose, state), false
	end

	local pose = locomotion(profile, state, profile.sprints[phase] or 1, out)
	return applyDynamics(pose, state), false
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

		-- The walk cycle swings the locomotion limbs (wings for flying gargoyle, front legs for
		-- quadruped hound, thighs for bipeds) and differs across half a cycle (either sin or cos phase).
		local walk0 = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.0 }))
		local walkH = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.5 }))
		local walkA = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.25 }))
		local walkB = GothicRig.resolvePose(profile, makeTestState({ walkCycles = 0.75 }))
		local strideBone = if walkA.Wing_L then "Wing_L" elseif walkA.FrontLeg_L then "FrontLeg_L" else "Thigh_L"
		local swing = math.max(
			angleBetween(walk0[strideBone], walkH[strideBone]),
			angleBetween(walkA[strideBone], walkB[strideBone])
		)
		if id == "GothicCannon" then
			-- Mago de Vitral floats gracefully instead of stepping on the floor.
			assert(walk0.Root.Position.Y > 0.8, `{id}: floating mage must hover above floor`)
			assert(swing > math.rad(4), `{id}: floating glide must sway {strideBone}`)
		else
			assert(swing > math.rad(10), `{id}: walk cycle must swing {strideBone}`)
		end

		-- The windup ends where the strike begins, so the handover never pops.
		local w1 = GothicRig.resolvePose(profile, makeTestState({ phase = "windup", phaseProgress = 1 }))
		local s0 = GothicRig.resolvePose(profile, makeTestState({ phase = "recover", strikeU = 0 }))
		local w0 = GothicRig.resolvePose(profile, makeTestState({ phase = "windup", phaseProgress = 0 }))
		local attackBone = if w1.UpperArm_R then "UpperArm_R" else "FrontLeg_L"
		assert(angleBetween(w1[attackBone], s0[attackBone]) < math.rad(2), `{id}: windup must hand over to strike`)
		-- Upper arm alone, or the whole arm: the Cazadores lift their gun mostly at the elbow.
		local armTurn = if w0.UpperArm_R
			then math.max(
				angleBetween(w0.UpperArm_R, w1.UpperArm_R),
				angleBetween(w0.UpperArm_R * w0.Forearm_R, w1.UpperArm_R * w1.Forearm_R)
			)
			else angleBetween(w0.FrontLeg_L, w1.FrontLeg_L)
		assert(armTurn > math.rad(15), `{id}: windup must raise the attack limb`)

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
		"GothicColoso",
		chase,
		{ phase = "colossusStompWindup", phaseProgress = 1 },
		"Thigh_R",
		"colossus stomp rears leg high"
	)
	assertPhaseDiffers(
		"GothicFrostKnight",
		chase,
		{ phase = "iceWallWindup", phaseProgress = 1 },
		"UpperArm_R",
		"frost knight hoists mortar overhead"
	)
	assertPhaseDiffers(
		"GothicFrostKnight",
		chase,
		{ phase = "frostNovaWindup", phaseProgress = 1 },
		"Spine",
		"frost knight hunches to charge nova"
	)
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
	assertPhaseDiffers(
		"GothicPreacher",
		chase,
		{ phase = "preacherChannel", phaseProgress = 1 },
		"UpperArm_L",
		"preacher raises the censer staff"
	)
	assertPhaseDiffers(
		"GothicPreacher",
		chase,
		{ phase = "preacherFlashWindup", phaseProgress = 1 },
		"UpperArm_R",
		"preacher raises blessing hand for flash"
	)
	assertPhaseDiffers(
		"GothicNecromancer",
		chase,
		{ phase = "necroSummonWindup", phaseProgress = 1 },
		"UpperArm_L",
		"necromancer hoists skull staff to summon"
	)
	assertPhaseDiffers(
		"GothicGargoyle",
		chase,
		{ phase = "gargoyleDiveWindup", phaseProgress = 1 },
		"Wing_L",
		"gargoyle draws wings back for dive"
	)
	assertPhaseDiffers(
		"GothicGargoyle",
		chase,
		{ phase = "gargoyleDive", phaseProgress = 0.5 },
		"UpperArm_R",
		"gargoyle slashes forward in dive"
	)
	assertPhaseDiffers(
		"GothicJailer",
		chase,
		{ phase = "jailerChainWindup", phaseProgress = 1 },
		"UpperArm_R",
		"jailer coils chain hook"
	)
	assertPhaseDiffers(
		"GothicInquisitor",
		chase,
		{ phase = "inquisitorVanish", phaseProgress = 0.6 },
		"UpperArm_L",
		"inquisitor crouches into smoke"
	)
	assertPhaseDiffers(
		"GothicHound",
		chase,
		{ phase = "windup", phaseProgress = 1 },
		"FrontLeg_L",
		"hound lunges for bite"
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
		"GothicCannon",
		chase,
		{ phase = "beamCharge", phaseProgress = 0.5 },
		"Thigh_R",
		"cannon braces for the beam"
	)
	assert(PROFILES.GothicRifle.specials.beamCharge == nil, "crossbowman does not charge a beam")
	assert(PROFILES.GothicShotgun.specials.beamCharge == nil, "only the cannon charges a beam")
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
			local maxLat = if id == "GothicCannon" then 3.0 else 0.5
			assert(tip.Z < -2 and tip.Y > 4 and math.abs(tip.X - 10) < maxLat, `{id}: muzzle sits at the barrel`)
		end
		-- The body's yaw carries the muzzle round with it.
		local turned = GothicRig.muzzleWorld(p, CFrame.Angles(0, math.rad(90), 0), false) :: Vector3
		assert(turned.X < -2, `{id}: muzzle follows the body's facing`)
	end
	assert(
		PROFILES.GothicCannon.beamMuzzle and not PROFILES.GothicRifle.beamMuzzle,
		"only the cannon braces a beam muzzle"
	)
	assert(GothicRig.muzzleWorld(PROFILES.GothicDual, CFrame.identity) == nil, "melee rigs have no muzzle")
	assert(GothicRig.muzzleWorld(nil, CFrame.identity) == nil, "a part-built rig has no muzzle")

	-- Dynamic secondary motion: turn banking tilts the spine, alternating hitCount flips hitstun.
	local sent = PROFILES.GothicSentinel
	local straight = GothicRig.resolvePose(sent, makeTestState({ speedFactor = 1, turnRate = 0 }))
	local turning = GothicRig.resolvePose(sent, makeTestState({ speedFactor = 1, turnRate = 3.0 }))
	assert(angleBetween(straight.Spine, turning.Spine) > math.rad(4), "turn banking tilts spine")
	local hitOdd = GothicRig.resolvePose(sent, makeTestState({ phase = "hitstun", hitstunU = 0.25, hitCount = 1 }))
	local hitEven = GothicRig.resolvePose(sent, makeTestState({ phase = "hitstun", hitstunU = 0.25, hitCount = 2 }))
	assert(angleBetween(hitOdd.Chest, hitEven.Chest) > math.rad(15), "alternating hits flip hitstun twist")

	-- Unknown rigs resolve to nothing rather than a wrong skeleton.
	assert(GothicRig.profile("Nope") == nil and GothicRig.profile(nil) == nil, "unknown rig ids return nil")
end

-- The animator reuses one table per frame, so a stale bone or a write into an authored key would
-- show up as one enemy wearing another's pose.
local function testScratchPoses()
	local states: { { [string]: any } } = {
		{ speedFactor = 0 },
		{ speedFactor = 0.5, turnRate = 2, accel = 0.5 },
		{ speedFactor = 1, walkCycles = 0 },
		{ phase = "hitstun", hitstunU = 0.3, hitCount = 1 },
		{ phase = "windup", phaseProgress = 1 },
		{ phase = "recover", strikeU = 0, lastWindupPhase = "windup" },
		{ isStunned = true },
	}
	for id, profile in pairs(PROFILES) do
		local scratch: BonePose = {}
		local firstKey = table.clone(profile.clips[profile.idle].poses[1])
		for index, overrides in ipairs(states) do
			local fresh = GothicRig.resolvePose(profile, makeTestState(overrides))
			local reused = GothicRig.resolvePose(profile, makeTestState(overrides), scratch)
			assert(reused == scratch, `{id}: state {index} must write into the scratch pose`)
			for _, bone in ipairs(profile.bones) do
				assert(reused[bone] == fresh[bone], `{id}: state {index} differs on {bone} when reusing a table`)
			end
		end
		for _, bone in ipairs(profile.bones) do
			assert(profile.clips[profile.idle].poses[1][bone] == firstKey[bone], `{id}: authored key changed`)
		end
	end
end

function GothicRig.selfTest()
	testScratchPoses()
	testAllProfiles()
	testMeleeSpecials()
	testNonMeleePhases()
	testMuzzlesAndUnknownProfile()
end

return GothicRig
