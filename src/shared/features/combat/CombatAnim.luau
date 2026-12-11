--!strict
--[[
	Pure procedural animation poses and blending rules for the player's kit: 3-hit combo attack,
	dash, 360-degree spin, and jump/landing.

	Every pose returns target CFrame transforms keyed by standard R15 joint name (`Root`, `Waist`,
	`RightShoulder`, `RightElbow`, `LeftShoulder`, `LeftElbow`, `RightHip`, `RightKnee`, `LeftHip`,
	`LeftKnee`, `Neck`) plus an envelope weight in [0, 1]. `PlayerAnimator` applies them on
	`RunService.Stepped` over `AnimationConstraint.Transform` / `Motor6D.Transform`.

	Pure so `make test` asserts priority rules, combo variation, spin rotation and jump curves
	without needing Studio. See docs/combat.md.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local CombatAnim = {}

-- Normalized animation time `u` (0..1) where each action's active visual impact/apex completes.
-- Shared by the pose evaluators below and asserted against `Config.ANIMATIONS.*.cancelAt` in
-- `CombatInvariants.selfTest()` so visual follow-through never lags recovery cancel windows.
CombatAnim.IMPACT_PEAK_U = {
	attack = 0.54,
	attackHeavy = 0.55,
	heavyAttack = 0.58,
	spin = 0.58,
	stinger = 0.55,
	overdriveWave = 0.56,
	parry = 0.45,
	dash = 0.30,
	taunt = 0.40,
	bulwark = 0.54,
	healPulse = 0.55,
	protectField = 0.35,
	shockwave = 0.55,
} :: { [string]: number }
local IMPACT_PEAK_U = CombatAnim.IMPACT_PEAK_U

export type Pose = {
	active: boolean,
	weight: number,
	joints: { [string]: CFrame },
}

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function easeOutCubic(t: number): number
	local inv = 1 - clamp01(t)
	return 1 - inv * inv * inv
end

local function easeInOutQuad(t: number): number
	local u = clamp01(t)
	if u < 0.5 then
		return 2 * u * u
	end
	local inv = -2 * u + 2
	return 1 - (inv * inv) / 2
end

local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * clamp01(t)
end

local function envelope(u: number, blendIn: number, blendOut: number): number
	if u <= 0 or u >= 1 then
		return 0
	end
	local w = 1
	if blendIn > 0 and u < blendIn then
		w = math.min(w, easeOutCubic(u / blendIn))
	end
	if blendOut > 0 and u > 1 - blendOut then
		w = math.min(w, easeOutCubic((1 - u) / blendOut))
	end
	return clamp01(w)
end

-- Maps an action name + combo step to its entry in `Config.ANIMATIONS`.
function CombatAnim.specKey(action: string, step: number?): string
	if action == "attack" and (step or 1) >= Config.COMBO_HITS then
		return "attackHeavy"
	end
	return action
end

-- True once the active swing has landed and the animation has entered its cancelable recovery
-- follow-through (`cancelAt <= elapsed < duration`).
function CombatAnim.inRecovery(action: string, step: number?, elapsed: number): boolean
	local key = CombatAnim.specKey(action, step)
	local spec = Config.ANIMATIONS[key]
	if not spec then
		return false
	end
	return elapsed >= spec.cancelAt and elapsed < spec.duration
end

-- Higher priority actions interrupt lower ones; equal priority interrupts itself (e.g. combo
-- chaining attack 1 -> attack 2 -> attack 3). Once the current action enters its recovery state
-- (`currentElapsed >= currentSpec.cancelAt`), ANY combat attack or ability (priority >= 2) can
-- cancel the recovery animation cleanly into the next move.
function CombatAnim.canInterrupt(currentKey: string?, nextKey: string, currentElapsed: number?): boolean
	if not currentKey then
		return true
	end
	local currentSpec = Config.ANIMATIONS[currentKey]
	local nextSpec = Config.ANIMATIONS[nextKey]
	if not nextSpec then
		return false
	end
	if not currentSpec then
		return true
	end
	if currentElapsed ~= nil and currentElapsed >= currentSpec.cancelAt and nextSpec.priority >= 2 then
		return true
	end
	return nextSpec.priority >= currentSpec.priority
end

-- Three-phase DMC swing curve: snappy windup (0..windupEnd), explosive slash to peak follow-through
-- (windupEnd..impactEnd), then a stylish lingering recovery settle (impactEnd..1) that players can
-- watch play out or cancel directly into the next attack or ability.
local function threePhaseSwing(u: number, windupEnd: number, impactEnd: number): (number, number)
	if u < windupEnd then
		local p = easeInOutQuad(u / windupEnd)
		return -p, 0
	elseif u < impactEnd then
		local p = easeOutCubic((u - windupEnd) / math.max(impactEnd - windupEnd, 1e-4))
		return -1 + 2 * p, 0
	end
	local rec = easeInOutQuad((u - impactEnd) / math.max(1 - impactEnd, 1e-4))
	-- Slight settle back from full follow-through extension as the swordsman recovers stance.
	return lerpNumber(1, 0.62, rec), rec
end

local function evaluateAttack(step: number, u: number): { [string]: CFrame }
	if step >= Config.COMBO_HITS then
		-- Step 3 (heavy finisher): coiled overhead windup (0..0.22) -> violent downward cleave
		-- (0.22..0.55) -> grounded follow-through recovery (0.55..1.0, cancelable at cancelAt).
		local windupEnd = 0.22
		local impactEnd = IMPACT_PEAK_U.attackHeavy
		local waistPitch: number
		local waistYaw: number
		local rootDrop: number
		local rShoulderX: number
		local rShoulderZ: number
		local rElbowX: number
		local lShoulderX: number
		local lShoulderZ: number
		if u < windupEnd then
			local p = easeInOutQuad(u / windupEnd)
			waistPitch = lerpNumber(0, 0.30, p)
			waistYaw = lerpNumber(0, -0.28, p)
			rootDrop = lerpNumber(0, 0.14, p)
			rShoulderX = lerpNumber(0.4, 2.52, p)
			rShoulderZ = lerpNumber(0.2, 0.38, p)
			rElbowX = lerpNumber(0.3, 0.55, p)
			lShoulderX = lerpNumber(0.2, 2.02, p)
			lShoulderZ = lerpNumber(-0.15, -0.3, p)
		elseif u < impactEnd then
			local p = easeOutCubic((u - windupEnd) / (impactEnd - windupEnd))
			waistPitch = lerpNumber(0.30, -0.48, p)
			waistYaw = lerpNumber(-0.28, 0.38, p)
			rootDrop = lerpNumber(0.14, -0.26, p)
			-- Ends at 0.45 rather than lower: with the blade held forward, a deeper follow-through
			-- drove the tip into the floor at the bottom of the cleave.
			rShoulderX = lerpNumber(2.52, 0.45, p)
			rShoulderZ = lerpNumber(0.38, -0.28, p)
			rElbowX = lerpNumber(0.55, 0.22, p)
			lShoulderX = lerpNumber(2.02, -0.48, p)
			lShoulderZ = lerpNumber(-0.3, -0.58, p)
		else
			-- Recovery follow-through: holds the heavy cleave low then rises smoothly back to stance.
			local rec = easeInOutQuad((u - impactEnd) / (1 - impactEnd))
			waistPitch = lerpNumber(-0.48, -0.14, rec)
			waistYaw = lerpNumber(0.38, 0.12, rec)
			rootDrop = lerpNumber(-0.26, -0.06, rec)
			rShoulderX = lerpNumber(0.45, 0.58, rec)
			rShoulderZ = lerpNumber(-0.28, 0.08, rec)
			rElbowX = lerpNumber(0.22, 0.42, rec)
			lShoulderX = lerpNumber(-0.48, -0.08, rec)
			lShoulderZ = lerpNumber(-0.58, -0.22, rec)
		end
		return {
			Root = CFrame.new(0, rootDrop, 0) * CFrame.Angles(waistPitch * 0.35, 0, 0),
			Waist = CFrame.Angles(waistPitch, waistYaw, 0),
			Neck = CFrame.Angles(-waistPitch * 0.4, -waistYaw * 0.4, 0),
			RightShoulder = CFrame.Angles(rShoulderX, 0, rShoulderZ),
			RightElbow = CFrame.Angles(rElbowX, 0, 0),
			LeftShoulder = CFrame.Angles(lShoulderX, 0, lShoulderZ),
			LeftElbow = CFrame.Angles(0.45, 0, 0),
		}
	end

	-- Steps 1 and 2 alternate right-to-left and backhand left-to-right horizontal cleaves with a
	-- visible follow-through recovery (`0.54..1.0`) ready to be cancelled into the next hit/skill.
	local dir = if step % 2 == 1 then 1 else -1
	local s, rec = threePhaseSwing(u, 0.18, IMPACT_PEAK_U.attack)
	local sweepT = (s + 1) * 0.5
	local waistYaw = dir * lerpNumber(-0.72, 0.88, sweepT)
	local waistPitch = -0.14 - 0.14 * math.max(s, 0) * (1 - 0.35 * rec)
	local armSweepY = dir * lerpNumber(-0.92, 1.24, sweepT)
	local rShoulderX = 1.18 + 0.26 * math.max(s, 0) - 0.18 * rec
	local rShoulderZ = if dir > 0 then lerpNumber(1.30, -0.48, sweepT) else lerpNumber(-0.48, 1.38, sweepT)
	local lShoulderX = -0.38 * dir * s
	local lShoulderZ = -0.55 - 0.25 * math.abs(s)

	return {
		Waist = CFrame.Angles(waistPitch, waistYaw, -dir * 0.12 * s),
		Neck = CFrame.Angles(-waistPitch * 0.5, -waistYaw * 0.55, 0),
		RightShoulder = CFrame.Angles(rShoulderX, armSweepY, rShoulderZ),
		RightElbow = CFrame.Angles(0.52 + 0.25 * (1 - math.abs(s)), 0, 0),
		LeftShoulder = CFrame.Angles(lShoulderX, -armSweepY * 0.3, lShoulderZ),
		LeftElbow = CFrame.Angles(0.65, 0, 0),
	}
end

local function evaluateDash(u: number): { [string]: CFrame }
	local burst = easeOutCubic(math.min(u / IMPACT_PEAK_U.dash, 1))
	local settle = if u > 0.68 then easeInOutQuad((u - 0.68) / 0.32) else 0
	local power = burst * (1 - 0.45 * settle)
	local lean = -0.58 * power
	return {
		Root = CFrame.new(0, -0.35 * power, 0) * CFrame.Angles(lean, 0, 0),
		Waist = CFrame.Angles(-0.22 * power, 0.28 * power, 0),
		Neck = CFrame.Angles(0.52 * power, -0.22 * power, 0),
		-- Sword arm swept out and back so the blade trails behind the body, level. Pitching the
		-- arm straight back (as the left one does) swings the forward-held blade down through the
		-- floor halfway into the dash; this path stays ~1.8 studs clear at every point of the burst.
		RightShoulder = CFrame.Angles(0.4 * power, 1.4 * power, 1.8 * power),
		RightElbow = CFrame.Angles(2.0 * power, 0, 0),
		LeftShoulder = CFrame.Angles(-0.8 * power, 0, -0.5 * power),
		LeftElbow = CFrame.Angles(0.65 * power, 0, 0),
		RightHip = CFrame.Angles(0.75 * power, 0, 0),
		RightKnee = CFrame.Angles(-0.95 * power, 0, 0),
		LeftHip = CFrame.Angles(-0.85 * power, 0, 0),
		LeftKnee = CFrame.Angles(-0.45 * power, 0, 0),
	}
end

local function evaluateSpin(u: number): { [string]: CFrame }
	-- Full 360-degree tornado rotation across the active phase (0..0.58), then holds the sweeping
	-- deceleration stance through recovery (0.58..1.0) so it can be cancelled cleanly into a combo.
	local peak = IMPACT_PEAK_U.spin
	local spinU = clamp01(u / peak)
	local rec = if u > peak then easeInOutQuad((u - peak) / (1 - peak)) else 0
	local angle = -math.pi * 2 * Config.ANIM_SPIN_TURNS * easeOutCubic(spinU) - 0.28 * rec
	local crouch = lerpNumber(-0.30, -0.10, rec)
	return {
		Root = CFrame.new(0, crouch, 0) * CFrame.Angles(lerpNumber(-0.20, -0.06, rec), angle, 0),
		Waist = CFrame.Angles(lerpNumber(-0.14, -0.04, rec), lerpNumber(-0.38, -0.15, rec), 0),
		Neck = CFrame.Angles(0.18 * (1 - 0.5 * rec), 0.25 * (1 - 0.5 * rec), 0),
		RightShoulder = CFrame.Angles(lerpNumber(0.25, 0.55, rec), 0, lerpNumber(1.48, 0.85, rec)),
		RightElbow = CFrame.Angles(lerpNumber(0.22, 0.45, rec), 0, 0),
		LeftShoulder = CFrame.Angles(-0.2 * (1 - 0.4 * rec), 0, lerpNumber(-1.25, -0.65, rec)),
		LeftElbow = CFrame.Angles(0.55, 0, 0),
		RightHip = CFrame.Angles(0.35 * (1 - 0.5 * rec), 0, 0.12),
		RightKnee = CFrame.Angles(-0.65 * (1 - 0.5 * rec), 0, 0),
		LeftHip = CFrame.Angles(0.2 * (1 - 0.5 * rec), 0, -0.12),
		LeftKnee = CFrame.Angles(-0.55 * (1 - 0.5 * rec), 0, 0),
	}
end

local function evaluateLand(u: number): { [string]: CFrame }
	-- Quick athletic knee-bend squash on touchdown, then spring back up.
	local squash = math.sin(math.pi * clamp01(u))
	return {
		Root = CFrame.new(0, -0.4 * squash, 0) * CFrame.Angles(-0.16 * squash, 0, 0),
		Waist = CFrame.Angles(-0.2 * squash, 0, 0),
		Neck = CFrame.Angles(0.22 * squash, 0, 0),
		RightShoulder = CFrame.Angles(0.25 * squash, 0, 0.45 * squash),
		RightElbow = CFrame.Angles(0.45 * squash, 0, 0),
		LeftShoulder = CFrame.Angles(0.25 * squash, 0, -0.45 * squash),
		LeftElbow = CFrame.Angles(0.45 * squash, 0, 0),
		RightHip = CFrame.Angles(0.65 * squash, 0, 0),
		RightKnee = CFrame.Angles(-1.15 * squash, 0, 0),
		LeftHip = CFrame.Angles(0.65 * squash, 0, 0),
		LeftKnee = CFrame.Angles(-1.15 * squash, 0, 0),
	}
end

local function evaluateParry(u: number): { [string]: CFrame }
	-- Crisp outward deflect sweep with the sword + firm stance.
	local snap = easeOutCubic(math.min(u / IMPACT_PEAK_U.parry, 1))
	return {
		Waist = CFrame.Angles(-0.14 * snap, 0.55 * snap, 0),
		Neck = CFrame.Angles(0.1 * snap, -0.4 * snap, 0),
		RightShoulder = CFrame.Angles(1.45 * snap, 0.65 * snap, 0.85 * snap),
		RightElbow = CFrame.Angles(0.35 * snap, 0, 0),
		LeftShoulder = CFrame.Angles(-0.35 * snap, 0, -0.75 * snap),
		LeftElbow = CFrame.Angles(0.65 * snap, 0, 0),
	}
end

local function evaluateHeavyAttack(u: number): { [string]: CFrame }
	-- Coiled overhead-right windup (0..0.22) erupting into a massive full-body diagonal slam
	-- cleave across the entire front arc (0.22..0.58), followed by dramatic recovery (0.58..1.0).
	local windupEnd = 0.22
	local impactEnd = IMPACT_PEAK_U.heavyAttack
	if u < windupEnd then
		local p = easeInOutQuad(u / windupEnd)
		return {
			Root = CFrame.new(0, lerpNumber(-0.12, 0.16, p), 0)
				* CFrame.Angles(lerpNumber(0.05, 0.34, p), lerpNumber(-0.3, -0.55, p), 0),
			Waist = CFrame.Angles(lerpNumber(0.12, 0.36, p), lerpNumber(-0.45, -0.75, p), 0),
			Neck = CFrame.Angles(-0.18, 0.55, 0),
			RightShoulder = CFrame.Angles(lerpNumber(2.15, 2.75, p), -0.35, lerpNumber(0.45, 0.72, p)),
			RightElbow = CFrame.Angles(0.65, 0, 0),
			LeftShoulder = CFrame.Angles(lerpNumber(1.65, 2.25, p), 0.25, -0.45),
			LeftElbow = CFrame.Angles(0.55, 0, 0),
		}
	elseif u < impactEnd then
		local p = easeOutCubic((u - windupEnd) / (impactEnd - windupEnd))
		return {
			Root = CFrame.new(0, lerpNumber(0.16, -0.42, p), 0)
				* CFrame.Angles(lerpNumber(0.34, -0.42, p), lerpNumber(-0.55, 0.65, p), 0),
			Waist = CFrame.Angles(lerpNumber(0.36, -0.52, p), lerpNumber(-0.75, 0.95, p), lerpNumber(0, -0.18, p)),
			Neck = CFrame.Angles(lerpNumber(-0.18, 0.38, p), lerpNumber(0.55, -0.65, p), 0),
			RightShoulder = CFrame.Angles(
				lerpNumber(2.75, 0.28, p),
				lerpNumber(-0.35, 1.05, p),
				lerpNumber(0.72, -0.65, p)
			),
			RightElbow = CFrame.Angles(lerpNumber(0.65, 0.22, p), 0, 0),
			LeftShoulder = CFrame.Angles(
				lerpNumber(2.25, -0.65, p),
				lerpNumber(0.25, -0.45, p),
				lerpNumber(-0.45, -0.75, p)
			),
			LeftElbow = CFrame.Angles(0.45, 0, 0),
			RightHip = CFrame.Angles(0.45 * p, 0, 0),
			RightKnee = CFrame.Angles(-0.75 * p, 0, 0),
			LeftHip = CFrame.Angles(-0.35 * p, 0, 0),
			LeftKnee = CFrame.Angles(-0.55 * p, 0, 0),
		}
	end
	local rec = easeInOutQuad((u - impactEnd) / (1 - impactEnd))
	return {
		Root = CFrame.new(0, lerpNumber(-0.42, -0.10, rec), 0)
			* CFrame.Angles(lerpNumber(-0.42, -0.10, rec), lerpNumber(0.65, 0.18, rec), 0),
		Waist = CFrame.Angles(
			lerpNumber(-0.52, -0.14, rec),
			lerpNumber(0.95, 0.26, rec),
			lerpNumber(-0.18, -0.04, rec)
		),
		Neck = CFrame.Angles(lerpNumber(0.38, 0.10, rec), lerpNumber(-0.65, -0.18, rec), 0),
		RightShoulder = CFrame.Angles(
			lerpNumber(0.28, 0.68, rec),
			lerpNumber(1.05, 0.25, rec),
			lerpNumber(-0.65, 0.10, rec)
		),
		RightElbow = CFrame.Angles(lerpNumber(0.22, 0.45, rec), 0, 0),
		LeftShoulder = CFrame.Angles(
			lerpNumber(-0.65, -0.12, rec),
			lerpNumber(-0.45, -0.10, rec),
			lerpNumber(-0.75, -0.25, rec)
		),
		LeftElbow = CFrame.Angles(0.45, 0, 0),
		RightHip = CFrame.Angles(lerpNumber(0.45, 0.12, rec), 0, 0),
		RightKnee = CFrame.Angles(lerpNumber(-0.75, -0.22, rec), 0, 0),
		LeftHip = CFrame.Angles(lerpNumber(-0.35, -0.08, rec), 0, 0),
		LeftKnee = CFrame.Angles(lerpNumber(-0.55, -0.15, rec), 0, 0),
	}
end

-- Iconic DMC Stinger pose: explosive forward lance thrust (0..0.55) holding low recovery stance
-- (0.55..1.0) so players can cancel cleanly into combos or abilities.
local function evaluateStinger(u: number): { [string]: CFrame }
	local burst = easeOutCubic(math.min(u / 0.18, 1))
	local peak = IMPACT_PEAK_U.stinger
	local settle = if u > peak then easeInOutQuad((u - peak) / (1 - peak)) else 0
	local thrust = burst * (1 - 0.52 * settle)
	return {
		Root = CFrame.new(0, -0.48 * thrust, 0) * CFrame.Angles(-0.52 * thrust, 0.42 * thrust, 0),
		Waist = CFrame.Angles(-0.26 * thrust, 0.48 * thrust, 0),
		Neck = CFrame.Angles(0.55 * thrust, -0.75 * thrust, 0),
		RightShoulder = CFrame.Angles(1.62 * thrust, -0.22 * thrust, 0.08 * thrust),
		RightElbow = CFrame.Angles(0.08 * thrust, 0, 0),
		LeftShoulder = CFrame.Angles(-1.15 * thrust, 0.25 * thrust, -0.75 * thrust),
		LeftElbow = CFrame.Angles(0.35 * thrust, 0, 0),
		RightHip = CFrame.Angles(1.05 * thrust, 0, 0),
		RightKnee = CFrame.Angles(-1.15 * thrust, 0, 0),
		LeftHip = CFrame.Angles(-1.05 * thrust, 0, 0),
		LeftKnee = CFrame.Angles(-0.28 * thrust, 0, 0),
	}
end

-- DMC Over Drive 3-wave ranged slash cadence: alternating wide crescent arcs (steps 1 & 2)
-- finishing with a devastating two-handed vertical-diagonal energy cleave (step 3), each with a
-- clean follow-through recovery tail.
local function evaluateOverDriveWave(step: number, u: number): { [string]: CFrame }
	if step >= 3 then
		local s = threePhaseSwing(u, 0.20, IMPACT_PEAK_U.overdriveWave)
		local p = (s + 1) * 0.5
		return {
			Root = CFrame.new(0, lerpNumber(0.14, -0.34, p), 0)
				* CFrame.Angles(lerpNumber(0.24, -0.36, p), lerpNumber(-0.42, 0.52, p), 0),
			Waist = CFrame.Angles(lerpNumber(0.28, -0.46, p), lerpNumber(-0.55, 0.85, p), 0),
			Neck = CFrame.Angles(lerpNumber(-0.18, 0.32, p), lerpNumber(0.45, -0.55, p), 0),
			RightShoulder = CFrame.Angles(
				lerpNumber(2.55, 0.32, p),
				lerpNumber(-0.25, 0.85, p),
				lerpNumber(0.55, -0.55, p)
			),
			RightElbow = CFrame.Angles(0.28, 0, 0),
			LeftShoulder = CFrame.Angles(lerpNumber(2.15, -0.45, p), lerpNumber(0.2, -0.35, p), -0.45),
			LeftElbow = CFrame.Angles(0.45, 0, 0),
		}
	end
	local dir = if step % 2 == 1 then 1 else -1
	local s = threePhaseSwing(u, 0.18, IMPACT_PEAK_U.overdriveWave)
	local p = (s + 1) * 0.5
	local waistYaw = dir * lerpNumber(-0.85, 1.05, p)
	local armSweepY = dir * lerpNumber(-1.05, 1.35, p)
	return {
		Root = CFrame.new(0, -0.18, 0) * CFrame.Angles(-0.16, waistYaw * 0.3, 0),
		Waist = CFrame.Angles(-0.22, waistYaw, -dir * 0.16 * s),
		Neck = CFrame.Angles(0.2, -waistYaw * 0.6, 0),
		RightShoulder = CFrame.Angles(
			1.32,
			armSweepY,
			if dir > 0 then lerpNumber(1.35, -0.65, p) else lerpNumber(-0.65, 1.45, p)
		),
		RightElbow = CFrame.Angles(0.3, 0, 0),
		LeftShoulder = CFrame.Angles(-0.45 * dir * s, -armSweepY * 0.35, -0.75),
		LeftElbow = CFrame.Angles(0.55, 0, 0),
	}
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

-- Aerial double-jump acrobatic 360-degree tucked front-flip spin with a subtle corkscrew twist
-- so the rotation reads cleanly from the 45-degree isometric camera.
local function evaluateDoubleJump(u: number): { [string]: CFrame }
	local progress = easeOutCubic(clamp01(u))
	local spinPitch = -math.pi * 2 * progress
	local twist = math.sin(clamp01(u) * math.pi)
	local yawFlair = twist * 0.65
	local rollFlair = twist * 0.28
	return {
		Root = CFrame.new(0, 0.22 * twist, 0) * CFrame.Angles(spinPitch, yawFlair, rollFlair),
		Waist = CFrame.Angles(-0.55 * twist, 0.22 * twist, 0),
		Neck = CFrame.Angles(-0.35 * twist, 0, 0),
		RightShoulder = CFrame.Angles(1.35 * twist, -0.35 * twist, 0.95 * twist),
		RightElbow = CFrame.Angles(1.1 * twist, 0, 0),
		LeftShoulder = CFrame.Angles(1.35 * twist, 0.35 * twist, -0.95 * twist),
		LeftElbow = CFrame.Angles(1.1 * twist, 0, 0),
		RightHip = CFrame.Angles(1.45 * twist, 0, 0.14 * twist),
		RightKnee = CFrame.Angles(-2.15 * twist, 0, 0),
		LeftHip = CFrame.Angles(1.25 * twist, 0, -0.14 * twist),
		LeftKnee = CFrame.Angles(-1.95 * twist, 0, 0),
	}
end

-- Evaluates an active one-shot action (`attack`, `heavyAttack`, `dash`, `doubleJump`, `spin`,
-- `stinger`, `overdriveWave`, `parry`, `taunt`, `bulwark`, `healPulse`, `protectField`,
-- `shockwave`, `land`) at `elapsed` seconds.
function CombatAnim.evaluate(action: string, step: number?, elapsed: number): Pose
	local key = CombatAnim.specKey(action, step)
	local spec = Config.ANIMATIONS[key]
	if not spec or elapsed < 0 or elapsed >= spec.duration then
		return { active = false, weight = 0, joints = {} }
	end

	local u = elapsed / spec.duration
	local weight = envelope(u, spec.blendIn, spec.blendOut)
	local joints: { [string]: CFrame }
	if action == "attack" then
		joints = evaluateAttack(step or 1, u)
	elseif action == "heavyAttack" then
		joints = evaluateHeavyAttack(u)
	elseif action == "dash" then
		joints = evaluateDash(u)
	elseif action == "doubleJump" then
		joints = evaluateDoubleJump(u)
	elseif action == "spin" then
		joints = evaluateSpin(u)
	elseif action == "stinger" then
		joints = evaluateStinger(u)
	elseif action == "overdriveWave" then
		joints = evaluateOverDriveWave(step or 1, u)
	elseif action == "parry" then
		joints = evaluateParry(u)
	elseif action == "taunt" then
		joints = evaluateTaunt(u)
	elseif action == "bulwark" then
		joints = evaluateBulwark(u)
	elseif action == "healPulse" then
		joints = evaluateHealPulse(u)
	elseif action == "protectField" then
		joints = evaluateProtectField(u)
	elseif action == "shockwave" then
		joints = evaluateShockwave(u)
	elseif action == "land" then
		joints = evaluateLand(u)
	else
		return { active = false, weight = 0, joints = {} }
	end

	return {
		active = true,
		weight = weight,
		joints = joints,
	}
end

-- Continuous power-channeling stance while charging the DMC Over Drive ultimate: deep planted
-- stance with blade drawn low-back, coiling intensely as `progress` rises 0..1.
function CombatAnim.overdriveChargePose(progress: number): Pose
	local p = easeOutCubic(clamp01(progress))
	return {
		active = true,
		weight = Config.ANIM_OVERDRIVE_CHARGE_WEIGHT,
		joints = {
			Root = CFrame.new(0, lerpNumber(-0.18, -0.36, p), 0)
				* CFrame.Angles(lerpNumber(-0.08, -0.22, p), lerpNumber(-0.4, -0.82, p), 0),
			Waist = CFrame.Angles(lerpNumber(-0.05, 0.14, p), lerpNumber(-0.45, -0.92, p), 0),
			Neck = CFrame.Angles(lerpNumber(0.08, 0.18, p), lerpNumber(0.65, 1.15, p), 0),
			RightShoulder = CFrame.Angles(
				lerpNumber(0.85, 1.85, p),
				lerpNumber(-0.55, -0.95, p),
				lerpNumber(0.65, 1.05, p)
			),
			RightElbow = CFrame.Angles(lerpNumber(0.65, 0.42, p), 0, 0),
			LeftShoulder = CFrame.Angles(
				lerpNumber(1.15, 1.55, p),
				lerpNumber(0.4, 0.65, p),
				lerpNumber(-0.25, -0.45, p)
			),
			LeftElbow = CFrame.Angles(0.85, 0, 0),
			RightHip = CFrame.Angles(lerpNumber(0.32, 0.58, p), 0, 0.12),
			RightKnee = CFrame.Angles(lerpNumber(-0.55, -0.92, p), 0, 0),
			LeftHip = CFrame.Angles(lerpNumber(-0.28, -0.48, p), 0, -0.12),
			LeftKnee = CFrame.Angles(lerpNumber(-0.35, -0.58, p), 0, 0),
		},
	}
end

-- Continuous power-charge stance while holding Attack toward the heavy attack. Pulls
-- the sword further back over the shoulder as `progress` rises from 0 to 1.
function CombatAnim.chargePose(progress: number): Pose
	local p = easeOutCubic(clamp01(progress))
	return {
		active = true,
		weight = Config.ANIM_CHARGE_WEIGHT,
		joints = {
			Waist = CFrame.Angles(lerpNumber(0.05, 0.24, p), lerpNumber(-0.35, -0.72, p), 0),
			Neck = CFrame.Angles(lerpNumber(-0.04, -0.14, p), lerpNumber(0.28, 0.58, p), 0),
			RightShoulder = CFrame.Angles(
				lerpNumber(1.45, 2.38, p),
				lerpNumber(-0.2, -0.45, p),
				lerpNumber(0.35, 0.65, p)
			),
			RightElbow = CFrame.Angles(lerpNumber(0.75, 0.55, p), 0, 0),
			LeftShoulder = CFrame.Angles(
				lerpNumber(0.95, 1.75, p),
				lerpNumber(0.25, 0.35, p),
				lerpNumber(-0.2, -0.35, p)
			),
			LeftElbow = CFrame.Angles(0.7, 0, 0),
		},
	}
end

-- Continuous staggering/dizzy stun pose while rattled by a mace enemy's ground slam: buckled
-- knees, torso reeling back, head and shoulders swaying uncontrollably side to side.
function CombatAnim.staggerPose(clock: number): Pose
	local sway = math.sin(clock * 11)
	local bob = math.cos(clock * 22)
	return {
		active = true,
		weight = 0.94,
		joints = {
			Root = CFrame.new(0, -0.32 + 0.06 * bob, 0) * CFrame.Angles(0.18 + 0.08 * bob, 0.14 * sway, 0.18 * sway),
			Waist = CFrame.Angles(0.24 + 0.08 * bob, -0.22 * sway, 0.24 * sway),
			Neck = CFrame.Angles(0.28, 0.36 * sway, -0.28 * sway),
			RightShoulder = CFrame.Angles(0.55 + 0.25 * sway, 0.25, 0.85 + 0.2 * sway),
			RightElbow = CFrame.Angles(0.75, 0, 0),
			LeftShoulder = CFrame.Angles(0.55 - 0.25 * sway, -0.25, -0.85 + 0.2 * sway),
			LeftElbow = CFrame.Angles(0.85, 0, 0),
			RightHip = CFrame.Angles(0.45, 0, 0.12),
			RightKnee = CFrame.Angles(-0.85, 0, 0),
			LeftHip = CFrame.Angles(0.35, 0, -0.12),
			LeftKnee = CFrame.Angles(-0.75, 0, 0),
		},
	}
end

-- Continuous guard while the player holds Block: holds the blade level across the chest, braced
-- by the left hand.
function CombatAnim.blockPose(): Pose
	return {
		active = true,
		weight = Config.ANIM_BLOCK_WEIGHT,
		joints = {
			Waist = CFrame.Angles(-0.08, 0.15, 0),
			Neck = CFrame.Angles(0.05, -0.15, 0),
			RightShoulder = CFrame.Angles(-0.3, 0, 1.3),
			RightElbow = CFrame.Angles(1.8, 0, 0),
			LeftShoulder = CFrame.Angles(1.8, -1.4, 0.1),
			LeftElbow = CFrame.Angles(0, 0, 0),
		},
	}
end

-- Continuous airborne pose blended from vertical velocity: athletic tucked leap while rising,
-- braced drop while falling.
function CombatAnim.jumpPose(verticalSpeed: number): Pose
	local rise = Config.ANIM_JUMP_RISE_VELOCITY
	local fall = Config.ANIM_JUMP_FALL_VELOCITY
	-- 1 = rising fast, 0 = falling fast.
	local t = clamp01((verticalSpeed - fall) / math.max(rise - fall, 1e-3))

	local rootPitch = lerpNumber(-0.18, 0.14, t)
	local waistPitch = lerpNumber(-0.14, 0.12, t)
	local rShoulderX = lerpNumber(0.55, 1.35, t)
	local rShoulderZ = lerpNumber(0.85, 0.45, t)
	local lShoulderX = lerpNumber(0.45, 0.95, t)
	local lShoulderZ = lerpNumber(-0.85, -0.45, t)
	-- Right knee tucks high during ascent, legs extend down as the player falls.
	local rHipX = lerpNumber(0.28, 1.05, t)
	local rKneeX = lerpNumber(-0.45, -1.45, t)
	local lHipX = lerpNumber(0.15, -0.32, t)
	local lKneeX = lerpNumber(-0.3, -0.55, t)

	return {
		active = true,
		weight = Config.ANIM_JUMP_WEIGHT,
		joints = {
			Root = CFrame.Angles(rootPitch, 0, 0),
			Waist = CFrame.Angles(waistPitch, 0, 0),
			Neck = CFrame.Angles(-waistPitch * 0.6, 0, 0),
			RightShoulder = CFrame.Angles(rShoulderX, 0, rShoulderZ),
			RightElbow = CFrame.Angles(lerpNumber(0.35, 0.75, t), 0, 0),
			LeftShoulder = CFrame.Angles(lShoulderX, 0, lShoulderZ),
			LeftElbow = CFrame.Angles(lerpNumber(0.35, 0.65, t), 0, 0),
			RightHip = CFrame.Angles(rHipX, 0, 0),
			RightKnee = CFrame.Angles(rKneeX, 0, 0),
			LeftHip = CFrame.Angles(lHipX, 0, 0),
			LeftKnee = CFrame.Angles(lKneeX, 0, 0),
		},
	}
end

-- Continuous collapsed-kneeling pose while a player is `Downed` (waiting for ally revive or during
-- the wipe-revive countdown). Once `Humanoid.Health <= 0`, `PlayerAnimator` stops applying poses
-- so Roblox's full death animation / joint break plays unimpeded.
function CombatAnim.downedPose(clock: number): Pose
	local breath = math.sin(clock * 2.8)
	return {
		active = true,
		weight = 1,
		joints = {
			Root = CFrame.new(0, -1.65 + breath * 0.03, 0.25) * CFrame.Angles(-0.32 + breath * 0.03, 0, 0.08),
			Waist = CFrame.Angles(-0.42 + breath * 0.04, 0, -0.06),
			Neck = CFrame.Angles(-0.48 + breath * 0.03, 0.12, 0),
			RightShoulder = CFrame.Angles(0.65, 0.15, 0.35),
			RightElbow = CFrame.Angles(0.55, 0, 0),
			LeftShoulder = CFrame.Angles(0.75, -0.18, -0.4),
			LeftElbow = CFrame.Angles(0.6, 0, 0),
			RightHip = CFrame.Angles(1.35, 0, 0.14),
			RightKnee = CFrame.Angles(-2.05, 0, 0),
			LeftHip = CFrame.Angles(0.45, 0, -0.14),
			LeftKnee = CFrame.Angles(-1.85, 0, 0),
		},
	}
end

--=============================================================================
-- Self test
--=============================================================================

-- `joints` is typed by its indexer, which claims every key is present, so a plain `~= nil` on one
-- is a type error even though a pose only drives the joints it names. The upcast says so.
local function hasJoint(pose: Pose, joint: string): boolean
	return (pose.joints[joint] :: CFrame?) ~= nil
end

local function testPriorityAndRecovery()
	-- Spec keys & priority ordering: spin > dash > attack > land.
	assert(CombatAnim.specKey("attack", 1) == "attack", "step 1 uses light attack spec")
	assert(CombatAnim.specKey("attack", 3) == "attackHeavy", "step 3 uses heavy attack spec")
	assert(CombatAnim.canInterrupt("attack", "dash"), "dash interrupts an attack")
	assert(CombatAnim.canInterrupt("dash", "spin"), "spin interrupts a dash")
	assert(not CombatAnim.canInterrupt("spin", "attack"), "attack cannot cancel an active spin")
	assert(not CombatAnim.canInterrupt("spin", "attack", 0.2), "attack cannot cancel spin before recovery")
	assert(
		CombatAnim.canInterrupt("spin", "attack", Config.ANIMATIONS.spin.cancelAt),
		"attack cancels spin in recovery"
	)
	assert(
		CombatAnim.canInterrupt("stinger", "attack", Config.ANIMATIONS.stinger.cancelAt + 0.02),
		"attack cancels stinger in recovery"
	)
	assert(
		CombatAnim.canInterrupt("attackHeavy", "spin", Config.ANIMATIONS.attackHeavy.cancelAt),
		"ability cancels combo finisher in recovery"
	)
	assert(
		not CombatAnim.canInterrupt("spin", "land", Config.ANIMATIONS.spin.cancelAt + 0.05),
		"landing squash never cancels a combat recovery"
	)
	assert(CombatAnim.canInterrupt("attack", "attack"), "combo chain interrupts previous swing")
	assert(CombatAnim.canInterrupt("land", "attack"), "attack interrupts landing squash")

	-- Recovery state checks: false during active swing, true during [cancelAt, duration), false after.
	assert(not CombatAnim.inRecovery("attack", 1, 0.1), "active light attack is not in recovery")
	assert(
		CombatAnim.inRecovery("attack", 1, Config.ANIMATIONS.attack.cancelAt + 0.05),
		"light attack past cancelAt is in recovery"
	)
	assert(
		not CombatAnim.inRecovery("attack", 1, Config.ANIMATIONS.attack.duration + 0.01),
		"finished attack is no longer in recovery"
	)
end

local function testCoreActionPoses()
	-- Combo steps 1 and 2 swing in opposite directions; step 3 uses an overhead cleave.
	local a1 = CombatAnim.evaluate("attack", 1, 0.22)
	local a2 = CombatAnim.evaluate("attack", 2, 0.22)
	local a3 = CombatAnim.evaluate("attack", 3, 0.15)
	assert(a1.active and a1.weight > 0.5, "attack step 1 is active mid-swing")
	assert(a2.active and a1.joints.Waist ~= a2.joints.Waist, "combo steps 1 and 2 mirror their swing")
	assert(a3.active and hasJoint(a3, "Root"), "heavy step 3 drives full-body cleave")
	assert(not CombatAnim.evaluate("attack", 1, 1.5).active, "expired attack returns inactive")

	-- Dash leans forward and bends legs.
	local d = CombatAnim.evaluate("dash", nil, 0.1)
	assert(d.active and hasJoint(d, "Root") and hasJoint(d, "RightHip"), "dash drives full-body lean")

	-- Spin completes a full 360-degree turn across its duration.
	local spinMid = CombatAnim.evaluate("spin", nil, Config.ANIMATIONS.spin.duration * 0.25)
	assert(
		spinMid.active and hasJoint(spinMid, "Root") and hasJoint(spinMid, "RightShoulder"),
		"spin rotates root and extends arm"
	)
	local spinEnd = CombatAnim.evaluate("spin", nil, Config.ANIMATIONS.spin.duration + 0.01)
	assert(not spinEnd.active, "spin ends cleanly after duration")

	-- Jump rises with tucked leg, falls with extended legs, double jump executes a tucked 360-deg spin,
	-- and landing squashes root downward.
	local rise = CombatAnim.jumpPose(25)
	local fall = CombatAnim.jumpPose(-25)
	assert(rise.active and fall.active, "jump poses are active")
	assert(rise.joints.RightHip ~= fall.joints.RightHip, "rising and falling jump poses differ")
	local djMid = CombatAnim.evaluate("doubleJump", nil, Config.ANIMATIONS.doubleJump.duration * 0.45)
	assert(
		djMid.active and hasJoint(djMid, "Root") and hasJoint(djMid, "RightKnee"),
		"doubleJump drives 360-deg tucked spin"
	)
	assert(
		not CombatAnim.evaluate("doubleJump", nil, Config.ANIMATIONS.doubleJump.duration + 0.01).active,
		"doubleJump ends cleanly"
	)
	local land = CombatAnim.evaluate("land", nil, Config.ANIMATIONS.land.duration * 0.5)
	assert(land.active and land.joints.Root.Position.Y < -0.1, "landing squashes root downward")
end

local function testDefenseHeavyAndSpecs()
	-- Block, Parry, Stagger, and Heavy Charge/Attack poses.
	local blk = CombatAnim.blockPose()
	assert(
		blk.active and hasJoint(blk, "RightShoulder") and hasJoint(blk, "RightElbow"),
		"block pose holds the sword guard"
	)
	assert(hasJoint(blk, "LeftShoulder"), "block pose brings the left hand up to brace the blade")
	local stgA = CombatAnim.staggerPose(0)
	local stgB = CombatAnim.staggerPose(0.2)
	assert(stgA.active and stgA.joints.Root ~= stgB.joints.Root, "stagger pose sways body while stunned")
	local dwnA = CombatAnim.downedPose(0)
	local dwnB = CombatAnim.downedPose(0.5)
	assert(dwnA.active and dwnA.joints.Root.Position.Y < -1.0, "downed pose drops character low to the ground")
	assert(dwnA.joints.Root ~= dwnB.joints.Root, "downed pose breathes subtly over time")
	local pry = CombatAnim.evaluate("parry", nil, Config.ANIMATIONS.parry.duration * 0.4)
	assert(pry.active and hasJoint(pry, "RightShoulder"), "parry animates deflect sweep")
	local chg0 = CombatAnim.chargePose(0)
	local chg1 = CombatAnim.chargePose(1)
	assert(
		chg0.active and chg1.active and chg0.joints.RightShoulder ~= chg1.joints.RightShoulder,
		"charge pose coils further as progress rises"
	)
	local hvy = CombatAnim.evaluate("heavyAttack", nil, Config.ANIMATIONS.heavyAttack.duration * 0.5)
	assert(
		hvy.active and hasJoint(hvy, "Root") and hasJoint(hvy, "RightShoulder"),
		"heavyAttack drives full-body slam cleave"
	)

	-- Stinger thrust and Over Drive charge/waves.
	local stg = CombatAnim.evaluate("stinger", nil, Config.ANIMATIONS.stinger.duration * 0.35)
	assert(
		stg.active and hasJoint(stg, "Root") and hasJoint(stg, "RightShoulder"),
		"stinger drives forward lance thrust"
	)
	local odChg0 = CombatAnim.overdriveChargePose(0)
	local odChg1 = CombatAnim.overdriveChargePose(1)
	assert(
		odChg0.active and odChg1.active and odChg0.joints.Waist ~= odChg1.joints.Waist,
		"overdrive charge pose coils deeper"
	)
	local odW1 = CombatAnim.evaluate("overdriveWave", 1, Config.ANIMATIONS.overdriveWave.duration * 0.4)
	local odW2 = CombatAnim.evaluate("overdriveWave", 2, Config.ANIMATIONS.overdriveWave.duration * 0.4)
	local odW3 = CombatAnim.evaluate("overdriveWave", 3, Config.ANIMATIONS.overdriveWave.duration * 0.4)
	assert(odW1.active and odW2.active and odW3.active, "all 3 overdrive wave animations are active")
	assert(odW1.joints.Waist ~= odW2.joints.Waist, "overdrive waves 1 and 2 alternate sweep direction")

	-- Every required action spec exists with valid positive duration and recovery cancelAt.
	for _, key in ipairs({
		"attack",
		"attackHeavy",
		"heavyAttack",
		"dash",
		"spin",
		"stinger",
		"overdriveWave",
		"parry",
		"taunt",
		"bulwark",
		"healPulse",
		"protectField",
		"shockwave",
		"land",
	}) do
		local spec = Config.ANIMATIONS[key]
		assert(spec ~= nil and spec.duration > 0, `Config.ANIMATIONS.{key} must exist with positive duration`)
		assert(
			type(spec.cancelAt) == "number" and spec.cancelAt >= 0 and spec.cancelAt <= spec.duration,
			`Config.ANIMATIONS.{key}.cancelAt must lie in [0, duration]`
		)
	end
	for _, key in ipairs({ "taunt", "bulwark", "healPulse", "protectField", "shockwave" }) do
		local pose = CombatAnim.evaluate(key, nil, Config.ANIMATIONS[key].duration * 0.4)
		assert(pose.active and hasJoint(pose, "RightShoulder"), `{key} animates distinct upper-body pose`)
	end
end

function CombatAnim.selfTest()
	testPriorityAndRecovery()
	testCoreActionPoses()
	testDefenseHeavyAndSpecs()
end

return CombatAnim
