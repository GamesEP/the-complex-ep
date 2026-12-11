--!strict
--[[
	Pure procedural player rig layer arbiter shared by `PlayerAnimator` and the headless 60 Hz
	combat simulator. Resolves Layer 1 (airborne), Layer 1.5 (stun, block, Over Drive channel,
	heavy charge), and Layer 2 (one-shot combat/landing action) with hitstop freezing and
	upper-body conflict masking so landing never breaks Guard/Charge and stun clears stale swings.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)
local CombatAnim = require(script.Parent.CombatAnim)

local RigLayers = {}

export type Layer15Kind = "stun" | "block" | "overdriveCharge" | "charge"

export type RigAnimState = {
	action: string?,
	step: number?,
	startedAt: number,
	hitstopUntil: number,
	lastLayer15: Layer15Kind?,
	lastPoseConflict: boolean,
}

export type LayerInput = {
	airborne: boolean,
	verticalSpeed: number,
	stunned: boolean,
	blocking: boolean,
	overDriveCharging: boolean,
	overDriveProgress: number,
	chargingHeavy: boolean,
	heavyChargeProgress: number,
}

export type StepResult = {
	layer1: CombatAnim.Pose?,
	layer15: CombatAnim.Pose?,
	layer15Kind: Layer15Kind?,
	layer2: CombatAnim.Pose?,
	inHitstop: boolean,
	upperBodyConflict: boolean,
}

local UPPER_BODY_JOINTS: { [string]: boolean } = {
	Waist = true,
	Neck = true,
	RightShoulder = true,
	RightElbow = true,
	LeftShoulder = true,
	LeftElbow = true,
}

function RigLayers.newState(): RigAnimState
	return {
		action = nil,
		step = nil,
		startedAt = 0,
		hitstopUntil = 0,
		lastLayer15 = nil,
		lastPoseConflict = false,
	}
end

function RigLayers.trigger(state: RigAnimState, action: string, step: number?, clock: number): boolean
	local currentKey: string? = nil
	local currentElapsed: number? = nil
	if state.action then
		local key = CombatAnim.specKey(state.action, state.step)
		local spec = Config.ANIMATIONS[key]
		local elapsed = clock - state.startedAt
		if spec and elapsed < spec.duration then
			currentKey = key
			currentElapsed = elapsed
		end
	end
	local nextKey = CombatAnim.specKey(action, step)
	if not CombatAnim.canInterrupt(currentKey, nextKey, currentElapsed) then
		return false
	end
	state.action = action
	state.step = step
	state.startedAt = clock
	return true
end

function RigLayers.hitstop(state: RigAnimState, duration: number, clock: number)
	if duration <= 0 or not state.action then
		return
	end
	local target = clock + duration
	if target > state.hitstopUntil then
		state.hitstopUntil = target
	end
end

function RigLayers.cancel(state: RigAnimState)
	state.action = nil
	state.step = nil
	state.hitstopUntil = 0
end

local function maskUpperBody(pose: CombatAnim.Pose): CombatAnim.Pose
	local filtered: { [string]: CFrame } = {}
	for jointName, cf in pairs(pose.joints) do
		if not UPPER_BODY_JOINTS[jointName] then
			filtered[jointName] = cf
		end
	end
	return {
		active = pose.active,
		weight = pose.weight,
		joints = filtered,
	}
end

local function touchesUpperBody(pose: CombatAnim.Pose): boolean
	for jointName in pairs(pose.joints) do
		if UPPER_BODY_JOINTS[jointName] then
			return true
		end
	end
	return false
end

function RigLayers.step(state: RigAnimState, input: LayerInput, clock: number, dt: number): StepResult
	local inHitstop = false
	if state.action and clock < state.hitstopUntil then
		state.startedAt += dt
		inHitstop = true
	end

	local layer1: CombatAnim.Pose? = nil
	if input.airborne then
		layer1 = CombatAnim.jumpPose(input.verticalSpeed)
	end

	local layer15: CombatAnim.Pose? = nil
	local layer15Kind: Layer15Kind? = nil
	if input.stunned then
		-- Stun preempts any in-flight one-shot animation so staggerPose owns the rig cleanly.
		RigLayers.cancel(state)
		inHitstop = false
		layer15 = CombatAnim.staggerPose(clock)
		layer15Kind = "stun"
	elseif input.blocking then
		layer15 = CombatAnim.blockPose()
		layer15Kind = "block"
	elseif input.overDriveCharging then
		layer15 = CombatAnim.overdriveChargePose(input.overDriveProgress)
		layer15Kind = "overdriveCharge"
	elseif input.chargingHeavy then
		layer15 = CombatAnim.chargePose(input.heavyChargeProgress)
		layer15Kind = "charge"
	end

	local layer2: CombatAnim.Pose? = nil
	local conflict = false
	if state.action then
		local key = CombatAnim.specKey(state.action, state.step)
		local spec = Config.ANIMATIONS[key]
		local pose = CombatAnim.evaluate(state.action, state.step, clock - state.startedAt)
		if pose.active then
			if layer15Kind ~= nil and spec and spec.priority <= 1 then
				-- Lower-body landing squash layers cleanly under active Guard / Charge poses.
				layer2 = maskUpperBody(pose)
			else
				layer2 = pose
				if layer15Kind ~= nil and touchesUpperBody(pose) then
					conflict = true
				end
			end
		else
			state.action = nil
			state.step = nil
		end
	end

	state.lastLayer15 = layer15Kind
	state.lastPoseConflict = conflict

	return {
		layer1 = layer1,
		layer15 = layer15,
		layer15Kind = layer15Kind,
		layer2 = layer2,
		inHitstop = inHitstop,
		upperBodyConflict = conflict,
	}
end

--=============================================================================
-- Self test
--=============================================================================

function RigLayers.selfTest()
	local baseInput: LayerInput = {
		airborne = false,
		verticalSpeed = 0,
		stunned = false,
		blocking = false,
		overDriveCharging = false,
		overDriveProgress = 0,
		chargingHeavy = false,
		heavyChargeProgress = 0,
	}

	-- Landing squash while holding Block keeps upper body owned by Block (0 pose conflict).
	local rig = RigLayers.newState()
	assert(RigLayers.trigger(rig, "land", nil, 10.0), "land triggers on idle rig")
	local blkInput = table.clone(baseInput)
	blkInput.blocking = true
	local res = RigLayers.step(rig, blkInput, 10.05, 1 / 60)
	assert(res.layer15Kind == "block", "block active on layer 1.5")
	assert(res.layer2 ~= nil and res.layer2.active, "land lower-body squash still plays")
	assert(not res.upperBodyConflict, "land must not overwrite Block upper-body joints")
	assert((res.layer2.joints.RightShoulder :: CFrame?) == nil, "masked land strips RightShoulder")
	assert((res.layer2.joints.RightKnee :: CFrame?) ~= nil, "masked land keeps RightKnee")

	-- Stun clears any active attack so staggerPose never fights a leftover swing.
	local stunRig = RigLayers.newState()
	assert(RigLayers.trigger(stunRig, "attack", 1, 20.0), "attack triggers")
	local stunInput = table.clone(baseInput)
	stunInput.stunned = true
	local stunRes = RigLayers.step(stunRig, stunInput, 20.05, 1 / 60)
	assert(
		stunRes.layer15Kind == "stun" and stunRes.layer2 == nil and stunRig.action == nil,
		"stun clears active action"
	)
	assert(not stunRes.upperBodyConflict, "stun has zero conflict")

	-- Hitstop freezes elapsed progression cleanly.
	local hitRig = RigLayers.newState()
	assert(RigLayers.trigger(hitRig, "attack", 1, 30.0), "attack triggers")
	RigLayers.hitstop(hitRig, 0.035, 30.05)
	local frozen = RigLayers.step(hitRig, baseInput, 30.06, 1 / 60)
	assert(frozen.inHitstop and math.abs(hitRig.startedAt - (30.0 + 1 / 60)) < 1e-6, "hitstop advances startedAt by dt")
end

return RigLayers
