--!strict
--[[
	The cast poses of the drafted abilities on the shared `UseAbility` remote. `CombatAnim.evaluate`
	hands any action it does not know to `evaluate` here, with the same normalized time `u` (0..1) and
	the same joint names, and blends the result in and out. See docs/combat.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local AbilityPoses = {}

local IMPACT_PEAK_U = Config.ANIM_IMPACT_PEAK_U

local function easeOutCubic(t: number): number
	local inv = 1 - math.clamp(t, 0, 1)
	return 1 - inv * inv * inv
end

local function easeInOutQuad(t: number): number
	local u = math.clamp(t, 0, 1)
	if u < 0.5 then
		return 2 * u * u
	end
	local inv = -2 * u + 2
	return 1 - (inv * inv) / 2
end

local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * math.clamp(t, 0, 1)
end

-- Rugido: primal battle-cry roar — brief crouched inhale coil (`0..0.22`) erupting into an arched
-- chest-out howl with head thrown skyward, subtle vocal tremor, and arms flung wide (`0.22..0.74`),
-- before settling back into a fierce battle stance (`0.74..1.0`).
local function evaluateTaunt(u: number): { [string]: CFrame }
	local inhaleEnd = 0.22
	local roarEnd = 0.74
	if u < inhaleEnd then
		local p = easeInOutQuad(u / inhaleEnd)
		return {
			Root = CFrame.new(0, -0.32 * p, 0) * CFrame.Angles(-0.18 * p, 0, 0),
			Waist = CFrame.Angles(-0.24 * p, 0, 0),
			Neck = CFrame.Angles(-0.18 * p, 0, 0),
			RightShoulder = CFrame.Angles(0.85 * p, 0.35 * p, -0.35 * p),
			RightElbow = CFrame.Angles(1.35 * p, 0, 0),
			LeftShoulder = CFrame.Angles(0.85 * p, -0.35 * p, 0.35 * p),
			LeftElbow = CFrame.Angles(1.35 * p, 0, 0),
			RightHip = CFrame.Angles(0.45 * p, 0, 0.14 * p),
			RightKnee = CFrame.Angles(-0.78 * p, 0, 0),
			LeftHip = CFrame.Angles(0.45 * p, 0, -0.14 * p),
			LeftKnee = CFrame.Angles(-0.78 * p, 0, 0),
		}
	elseif u < roarEnd then
		local p = easeOutCubic(math.min((u - inhaleEnd) / math.max(IMPACT_PEAK_U.taunt - inhaleEnd, 1e-3), 1))
		local tremor = math.sin((u - inhaleEnd) * 58) * 0.06 * p
		return {
			Root = CFrame.new(0, lerpNumber(-0.32, 0.10, p), 0)
				* CFrame.Angles(lerpNumber(-0.18, 0.20, p) + tremor * 0.4, 0, 0),
			Waist = CFrame.Angles(lerpNumber(-0.24, 0.42, p) + tremor, 0, 0),
			Neck = CFrame.Angles(lerpNumber(-0.18, 0.58, p) + tremor * 1.4, 0, 0),
			RightShoulder = CFrame.Angles(
				lerpNumber(0.85, 0.95, p),
				lerpNumber(0.35, -0.78, p),
				lerpNumber(-0.35, 1.85, p) + tremor
			),
			RightElbow = CFrame.Angles(lerpNumber(1.35, 0.62, p), 0, 0),
			LeftShoulder = CFrame.Angles(
				lerpNumber(0.85, 0.95, p),
				lerpNumber(-0.35, 0.78, p),
				lerpNumber(0.35, -1.85, p) - tremor
			),
			LeftElbow = CFrame.Angles(lerpNumber(1.35, 0.62, p), 0, 0),
			RightHip = CFrame.Angles(lerpNumber(0.45, 0.24, p), 0, 0.20),
			RightKnee = CFrame.Angles(lerpNumber(-0.78, -0.44, p), 0, 0),
			LeftHip = CFrame.Angles(lerpNumber(0.45, 0.24, p), 0, -0.20),
			LeftKnee = CFrame.Angles(lerpNumber(-0.78, -0.44, p), 0, 0),
		}
	end
	local rec = easeInOutQuad((u - roarEnd) / (1 - roarEnd))
	return {
		Root = CFrame.new(0, lerpNumber(0.10, -0.06, rec), 0) * CFrame.Angles(lerpNumber(0.20, -0.06, rec), 0, 0),
		Waist = CFrame.Angles(lerpNumber(0.42, -0.08, rec), 0, 0),
		Neck = CFrame.Angles(lerpNumber(0.58, 0.08, rec), 0, 0),
		RightShoulder = CFrame.Angles(
			lerpNumber(0.95, 0.42, rec),
			lerpNumber(-0.78, 0, rec),
			lerpNumber(1.85, 0.35, rec)
		),
		RightElbow = CFrame.Angles(lerpNumber(0.62, 0.45, rec), 0, 0),
		LeftShoulder = CFrame.Angles(
			lerpNumber(0.95, 0.25, rec),
			lerpNumber(0.78, 0, rec),
			lerpNumber(-1.85, -0.35, rec)
		),
		LeftElbow = CFrame.Angles(lerpNumber(0.62, 0.45, rec), 0, 0),
		RightHip = CFrame.Angles(lerpNumber(0.24, 0.08, rec), 0, lerpNumber(0.20, 0.05, rec)),
		RightKnee = CFrame.Angles(lerpNumber(-0.44, -0.14, rec), 0, 0),
		LeftHip = CFrame.Angles(lerpNumber(0.24, 0.08, rec), 0, lerpNumber(-0.20, -0.05, rec)),
		LeftKnee = CFrame.Angles(lerpNumber(-0.44, -0.14, rec), 0, 0),
	}
end

-- Coraza: locks both arms crossed in front of the chest while planting into a deep reactive armor
-- stomp, then snaps elbows outward as the 4 hexagonal plates lock into orbit.
local function evaluateBulwark(u: number): { [string]: CFrame }
	local split = 0.30
	if u < split then
		local p = easeOutCubic(u / split)
		return {
			Root = CFrame.new(0, -0.44 * p, 0) * CFrame.Angles(-0.18 * p, 0, 0),
			Waist = CFrame.Angles(-0.22 * p, 0, 0),
			Neck = CFrame.Angles(0.20 * p, 0, 0),
			RightShoulder = CFrame.Angles(1.45 * p, 0.68 * p, -0.62 * p),
			RightElbow = CFrame.Angles(1.38 * p, 0, 0),
			LeftShoulder = CFrame.Angles(1.45 * p, -0.68 * p, 0.62 * p),
			LeftElbow = CFrame.Angles(1.38 * p, 0, 0),
			RightHip = CFrame.Angles(0.58 * p, 0, 0.18 * p),
			RightKnee = CFrame.Angles(-0.95 * p, 0, 0),
			LeftHip = CFrame.Angles(0.58 * p, 0, -0.18 * p),
			LeftKnee = CFrame.Angles(-0.95 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.bulwark - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(-0.44, -0.14, p), 0) * CFrame.Angles(lerpNumber(-0.18, 0.14, p), 0, 0),
		Waist = CFrame.Angles(lerpNumber(-0.22, 0.18, p), 0, 0),
		Neck = CFrame.Angles(lerpNumber(0.20, -0.12, p), 0, 0),
		RightShoulder = CFrame.Angles(
			lerpNumber(1.45, 0.82, p),
			lerpNumber(0.68, -0.35, p),
			lerpNumber(-0.62, 1.35, p)
		),
		RightElbow = CFrame.Angles(lerpNumber(1.38, 0.55, p), 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(1.45, 0.82, p), lerpNumber(-0.68, 0.35, p), lerpNumber(0.62, -1.35, p)),
		LeftElbow = CFrame.Angles(lerpNumber(1.38, 0.55, p), 0, 0),
		RightHip = CFrame.Angles(lerpNumber(0.58, 0.25, p), 0, 0.14),
		RightKnee = CFrame.Angles(lerpNumber(-0.95, -0.42, p), 0, 0),
		LeftHip = CFrame.Angles(lerpNumber(0.58, 0.25, p), 0, -0.14),
		LeftKnee = CFrame.Angles(lerpNumber(-0.95, -0.42, p), 0, 0),
	}
end

-- Santuario: brief rise then crisp downward plant into the arena floor.
local function evaluateHealPulse(u: number): { [string]: CFrame }
	local split = 0.28
	if u < split then
		local p = easeInOutQuad(u / split)
		return {
			Root = CFrame.new(0, 0.14 * p, 0),
			Waist = CFrame.Angles(0.18 * p, 0, 0),
			RightShoulder = CFrame.Angles(2.05 * p, 0, 0.35 * p),
			RightElbow = CFrame.Angles(0.45 * p, 0, 0),
			LeftShoulder = CFrame.Angles(1.85 * p, 0, -0.35 * p),
			LeftElbow = CFrame.Angles(0.45 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.healPulse - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(0.14, -0.45, p), 0) * CFrame.Angles(-0.28 * p, 0, 0),
		Waist = CFrame.Angles(lerpNumber(0.18, -0.45, p), 0, 0),
		Neck = CFrame.Angles(0.28 * p, 0, 0),
		RightShoulder = CFrame.Angles(lerpNumber(2.05, 0.65, p), 0, lerpNumber(0.35, 0.12, p)),
		RightElbow = CFrame.Angles(0.25, 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(1.85, 0.85, p), 0, lerpNumber(-0.35, -0.45, p)),
		LeftElbow = CFrame.Angles(0.35, 0, 0),
		RightHip = CFrame.Angles(0.55 * p, 0, 0),
		RightKnee = CFrame.Angles(-0.95 * p, 0, 0),
		LeftHip = CFrame.Angles(0.45 * p, 0, 0),
		LeftKnee = CFrame.Angles(-0.85 * p, 0, 0),
	}
end

-- Barrera: sweeps both arms upward and outward to project the squad barrier dome.
local function evaluateProtectField(u: number): { [string]: CFrame }
	local burst = easeOutCubic(math.min(u / IMPACT_PEAK_U.protectField, 1))
	local settle = if u > 0.68 then easeInOutQuad((u - 0.68) / 0.32) else 0
	local p = burst * (1 - 0.35 * settle)
	return {
		Root = CFrame.new(0, 0.12 * p, 0),
		Waist = CFrame.Angles(0.14 * p, 0, 0),
		Neck = CFrame.Angles(-0.10 * p, 0, 0),
		RightShoulder = CFrame.Angles(1.55 * p, -0.25 * p, 0.95 * p),
		RightElbow = CFrame.Angles(0.35 * p, 0, 0),
		LeftShoulder = CFrame.Angles(1.55 * p, 0.25 * p, -0.95 * p),
		LeftElbow = CFrame.Angles(0.35 * p, 0, 0),
	}
end

-- Repulsión: quick crouch coil followed by an explosive radial two-arm shockwave release.
local function evaluateShockwave(u: number): { [string]: CFrame }
	local split = 0.24
	if u < split then
		local p = easeInOutQuad(u / split)
		return {
			Root = CFrame.new(0, -0.42 * p, 0) * CFrame.Angles(-0.22 * p, 0, 0),
			Waist = CFrame.Angles(-0.26 * p, 0, 0),
			RightShoulder = CFrame.Angles(1.25 * p, 0.45 * p, -0.45 * p),
			RightElbow = CFrame.Angles(1.15 * p, 0, 0),
			LeftShoulder = CFrame.Angles(1.25 * p, -0.45 * p, 0.45 * p),
			LeftElbow = CFrame.Angles(1.15 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.shockwave - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(-0.42, 0.16, p), 0) * CFrame.Angles(lerpNumber(-0.22, 0.20, p), 0, 0),
		Waist = CFrame.Angles(lerpNumber(-0.26, 0.24, p), 0, 0),
		Neck = CFrame.Angles(-0.18 * p, 0, 0),
		RightShoulder = CFrame.Angles(
			lerpNumber(1.25, 0.85, p),
			lerpNumber(0.45, -0.55, p),
			lerpNumber(-0.45, 1.55, p)
		),
		RightElbow = CFrame.Angles(lerpNumber(1.15, 0.18, p), 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(1.25, 0.85, p), lerpNumber(-0.45, 0.55, p), lerpNumber(0.45, -1.55, p)),
		LeftElbow = CFrame.Angles(lerpNumber(1.15, 0.18, p), 0, 0),
	}
end

-- Lanza de Luz: cocks the right arm back over the shoulder with the left pointing at the target, then
-- whips it straight ahead, the whole torso behind the throw.
local function evaluateLightLance(u: number): { [string]: CFrame }
	local split = 0.24
	if u < split then
		local p = easeInOutQuad(u / split)
		return {
			Root = CFrame.new(0, 0.06 * p, 0) * CFrame.Angles(0.12 * p, 0, 0),
			Waist = CFrame.Angles(0.24 * p, -0.62 * p, 0),
			Neck = CFrame.Angles(-0.12 * p, 0.50 * p, 0),
			RightShoulder = CFrame.Angles(2.70 * p, 0, 0.40 * p),
			RightElbow = CFrame.Angles(1.05 * p, 0, 0),
			LeftShoulder = CFrame.Angles(1.45 * p, 0.35 * p, -0.15 * p),
			LeftElbow = CFrame.Angles(0.15 * p, 0, 0),
			RightHip = CFrame.Angles(-0.25 * p, 0, 0),
			RightKnee = CFrame.Angles(-0.30 * p, 0, 0),
			LeftHip = CFrame.Angles(0.35 * p, 0, 0),
			LeftKnee = CFrame.Angles(-0.30 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.lightLance - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(0.06, -0.24, p), 0) * CFrame.Angles(lerpNumber(0.12, -0.22, p), 0, 0),
		Waist = CFrame.Angles(lerpNumber(0.24, -0.30, p), lerpNumber(-0.62, 0.58, p), 0),
		Neck = CFrame.Angles(lerpNumber(-0.12, 0.36, p), lerpNumber(0.50, -0.46, p), 0),
		RightShoulder = CFrame.Angles(lerpNumber(2.70, 1.60, p), 0, lerpNumber(0.40, 0.05, p)),
		RightElbow = CFrame.Angles(lerpNumber(1.05, 0.06, p), 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(1.45, -0.60, p), lerpNumber(0.35, 0, p), lerpNumber(-0.15, -0.45, p)),
		LeftElbow = CFrame.Angles(lerpNumber(0.15, 0.55, p), 0, 0),
		RightHip = CFrame.Angles(lerpNumber(-0.25, -0.45, p), 0, 0),
		RightKnee = CFrame.Angles(lerpNumber(-0.30, -0.35, p), 0, 0),
		LeftHip = CFrame.Angles(lerpNumber(0.35, 0.80, p), 0, 0),
		LeftKnee = CFrame.Angles(lerpNumber(-0.30, -0.80, p), 0, 0),
	}
end

-- Sello de Escarcha: both arms go up together, then the caster drops into a deep crouch and drives
-- both palms into the floor. Lower and more symmetrical than Santuario's plant.
local function evaluateFrostSeal(u: number): { [string]: CFrame }
	local split = 0.26
	if u < split then
		local p = easeInOutQuad(u / split)
		return {
			Root = CFrame.new(0, 0.12 * p, 0),
			Waist = CFrame.Angles(0.22 * p, 0, 0),
			Neck = CFrame.Angles(0.12 * p, 0, 0),
			RightShoulder = CFrame.Angles(2.55 * p, 0, 0.18 * p),
			RightElbow = CFrame.Angles(0.35 * p, 0, 0),
			LeftShoulder = CFrame.Angles(2.55 * p, 0, -0.18 * p),
			LeftElbow = CFrame.Angles(0.35 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.frostSeal - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(0.12, -0.85, p), 0) * CFrame.Angles(-0.30 * p, 0, 0),
		Waist = CFrame.Angles(lerpNumber(0.22, -0.65, p), 0, 0),
		Neck = CFrame.Angles(lerpNumber(0.12, 0.45, p), 0, 0),
		RightShoulder = CFrame.Angles(lerpNumber(2.55, 1.05, p), 0, lerpNumber(0.18, 0.12, p)),
		RightElbow = CFrame.Angles(lerpNumber(0.35, 0.05, p), 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(2.55, 1.05, p), 0, lerpNumber(-0.18, -0.12, p)),
		LeftElbow = CFrame.Angles(lerpNumber(0.35, 0.05, p), 0, 0),
		RightHip = CFrame.Angles(1.20 * p, 0, 0.16 * p),
		RightKnee = CFrame.Angles(-2.00 * p, 0, 0),
		LeftHip = CFrame.Angles(1.20 * p, 0, -0.16 * p),
		LeftKnee = CFrame.Angles(-2.00 * p, 0, 0),
	}
end

-- Guadaña de Peste: winds the whole waist to the right, then reaps level across the front to the
-- left with both arms on the swing.
local function evaluatePlagueScythe(u: number): { [string]: CFrame }
	local split = 0.24
	if u < split then
		local p = easeInOutQuad(u / split)
		return {
			Root = CFrame.new(0, -0.16 * p, 0) * CFrame.Angles(-0.06 * p, -0.30 * p, 0),
			Waist = CFrame.Angles(-0.12 * p, -0.95 * p, 0),
			Neck = CFrame.Angles(0.06 * p, 0.80 * p, 0),
			RightShoulder = CFrame.Angles(1.25 * p, -1.00 * p, 1.35 * p),
			RightElbow = CFrame.Angles(0.55 * p, 0, 0),
			LeftShoulder = CFrame.Angles(1.30 * p, -0.70 * p, 0.35 * p),
			LeftElbow = CFrame.Angles(0.60 * p, 0, 0),
			RightHip = CFrame.Angles(0.30 * p, 0, 0.14 * p),
			RightKnee = CFrame.Angles(-0.55 * p, 0, 0),
			LeftHip = CFrame.Angles(0.20 * p, 0, -0.14 * p),
			LeftKnee = CFrame.Angles(-0.40 * p, 0, 0),
		}
	end
	local p = easeOutCubic(math.min((u - split) / math.max(IMPACT_PEAK_U.plagueScythe - split, 1e-3), 1))
	return {
		Root = CFrame.new(0, lerpNumber(-0.16, -0.30, p), 0)
			* CFrame.Angles(lerpNumber(-0.06, -0.14, p), lerpNumber(-0.30, 0.35, p), 0),
		Waist = CFrame.Angles(lerpNumber(-0.12, -0.26, p), lerpNumber(-0.95, 1.10, p), 0),
		Neck = CFrame.Angles(lerpNumber(0.06, 0.20, p), lerpNumber(0.80, -0.90, p), 0),
		RightShoulder = CFrame.Angles(
			lerpNumber(1.25, 1.35, p),
			lerpNumber(-1.00, 1.25, p),
			lerpNumber(1.35, -0.50, p)
		),
		RightElbow = CFrame.Angles(lerpNumber(0.55, 0.20, p), 0, 0),
		LeftShoulder = CFrame.Angles(lerpNumber(1.30, 0.60, p), lerpNumber(-0.70, 0.40, p), lerpNumber(0.35, -1.20, p)),
		LeftElbow = CFrame.Angles(lerpNumber(0.60, 0.45, p), 0, 0),
		RightHip = CFrame.Angles(lerpNumber(0.30, 0.15, p), 0, 0.14),
		RightKnee = CFrame.Angles(lerpNumber(-0.55, -0.45, p), 0, 0),
		LeftHip = CFrame.Angles(lerpNumber(0.20, 0.45, p), 0, -0.14),
		LeftKnee = CFrame.Angles(lerpNumber(-0.40, -0.75, p), 0, 0),
	}
end

local EVALUATORS: { [string]: (number) -> { [string]: CFrame } } = {
	taunt = evaluateTaunt,
	bulwark = evaluateBulwark,
	healPulse = evaluateHealPulse,
	protectField = evaluateProtectField,
	shockwave = evaluateShockwave,
	lightLance = evaluateLightLance,
	frostSeal = evaluateFrostSeal,
	plagueScythe = evaluatePlagueScythe,
}

-- The joints of `action`'s cast pose at normalized time `u`, or nil when it is not an ability's.
function AbilityPoses.evaluate(action: string, u: number): { [string]: CFrame }?
	local evaluator = EVALUATORS[action]
	return if evaluator then evaluator(u) else nil
end

return AbilityPoses
