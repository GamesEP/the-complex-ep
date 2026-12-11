--[[
	Client-side procedural animator for every player's character: 3-hit combo attack, jump/land,
	dash and 360-degree spin.

	Drives `.Transform` on `AnimationConstraint` (modern R15 Avatar Joint Upgrade) and `Motor6D`
	(classic R15/R6) inside `RunService.Stepped`, which runs after Roblox's `Animator` updates
	locomotion and before physics/rendering reads joint transforms. That lets upper-body attacks
	layer cleanly over running/jumping while full-body dashes and spins take over smoothly.
	See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAnim = require(Shared.features.combat.CombatAnim)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local Melee = require(Shared.features.combat.Melee)
local RigLayers = require(Shared.features.combat.RigLayers)

local PlayerAnimator = {}

type JointLike = Motor6D | AnimationConstraint

type RigState = {
	token: number,
	character: Model,
	humanoid: Humanoid,
	root: BasePart?,
	joints: { [string]: JointLike },
	connections: { RBXScriptConnection },
	airborne: boolean,
	anim: RigLayers.RigAnimState,
}

-- Maps classic R6 joint names onto the canonical R15 names CombatAnim outputs.
local JOINT_ALIASES: { [string]: string } = {
	RootJoint = "Root",
	["Right Shoulder"] = "RightShoulder",
	["Left Shoulder"] = "LeftShoulder",
	["Right Hip"] = "RightHip",
	["Left Hip"] = "LeftHip",
}

local rigs: { [Player]: RigState } = {}
local nextToken = 0

local function isJoint(inst: Instance): boolean
	return inst:IsA("AnimationConstraint") or inst:IsA("Motor6D")
end

local function registerJoint(rig: RigState, inst: Instance)
	if not isJoint(inst) then
		return
	end
	local canonical = JOINT_ALIASES[inst.Name] or inst.Name
	rig.joints[canonical] = inst :: JointLike
end

local function isAirState(state: Enum.HumanoidStateType): boolean
	return state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall
end

local function disconnectRig(player: Player, expectedToken: number?)
	local existing = rigs[player]
	if not existing then
		return
	end
	if expectedToken and existing.token ~= expectedToken then
		return
	end
	for _, conn in ipairs(existing.connections) do
		conn:Disconnect()
	end
	rigs[player] = nil
end

local function trigger(rig: RigState, action: string, step: number?)
	RigLayers.trigger(rig.anim, action, step, os.clock())
end

local function attachCharacter(player: Player, character: Model)
	-- Token-gated teardown so an older character's cleanup can never wipe a newly spawned one.
	disconnectRig(player)
	nextToken += 1
	local token = nextToken

	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	-- CharacterAdded fires before Roblox parents the character to workspace, so only check
	-- that a newer respawn has not already replaced it.
	if player.Character ~= character then
		return
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	local rig: RigState = {
		token = token,
		character = character,
		humanoid = humanoid,
		root = if root and root:IsA("BasePart") then root else nil,
		joints = {},
		connections = {},
		airborne = isAirState(humanoid:GetState()),
		anim = RigLayers.newState(),
	}

	for _, desc in ipairs(character:GetDescendants()) do
		registerJoint(rig, desc)
	end

	-- Parts and joints can finish replicating after CharacterAdded fires (CLAUDE.md).
	table.insert(
		rig.connections,
		character.DescendantAdded:Connect(function(desc)
			if desc.Name == "HumanoidRootPart" and desc:IsA("BasePart") then
				rig.root = desc
			else
				registerJoint(rig, desc)
			end
		end)
	)

	-- Jump and landing are driven from the character's replicated Humanoid state (no remote needed).
	table.insert(
		rig.connections,
		humanoid.StateChanged:Connect(function(oldState, newState)
			if isAirState(newState) then
				rig.airborne = true
			elseif
				rig.airborne
				and (newState == Enum.HumanoidStateType.Landed or newState == Enum.HumanoidStateType.Running)
			then
				rig.airborne = false
				if rig.anim.action == "doubleJump" then
					RigLayers.cancel(rig.anim)
				end
				trigger(rig, "land")
			elseif not isAirState(oldState) and not isAirState(newState) then
				rig.airborne = false
			end
		end)
	)

	-- `Destroying` does not fire on clients for server-destroyed characters; watch ancestry instead.
	-- Wait until the character has actually entered workspace before treating `nil` as removal.
	local mounted = character.Parent ~= nil
	table.insert(
		rig.connections,
		character.AncestryChanged:Connect(function(_, parent)
			if parent ~= nil then
				mounted = true
			elseif mounted then
				disconnectRig(player, token)
			end
		end)
	)

	rigs[player] = rig
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(attachCharacter, player, character)
	end)
	player.CharacterRemoving:Connect(function()
		disconnectRig(player)
	end)
	if player.Character then
		task.spawn(attachCharacter, player, player.Character)
	end
end

local function applyPose(rig: RigState, pose: CombatAnim.Pose)
	if not pose.active or pose.weight <= 0 then
		return
	end
	for jointName, target in pairs(pose.joints) do
		local joint = rig.joints[jointName]
		if joint and joint.Parent then
			joint.Transform = joint.Transform:Lerp(target, pose.weight)
		end
	end
end

local layerInputScratch: RigLayers.LayerInput = {
	airborne = false,
	verticalSpeed = 0,
	stunned = false,
	blocking = false,
	overDriveCharging = false,
	overDriveProgress = 0,
	chargingHeavy = false,
	heavyChargeProgress = 0,
}

local function onStepped(_time: number, step: number)
	local now = os.clock()
	local dt = math.clamp(step or 0, 0, 0.05)
	local serverNow = workspace:GetServerTimeNow()
	for player, rig in pairs(rigs) do
		if rig.humanoid.Health <= 0 then
			RigLayers.cancel(rig.anim)
			rig.anim.lastLayer15 = nil
			rig.anim.lastPoseConflict = false
			rig.airborne = false
			continue
		end

		if player:GetAttribute(Attr.Player.Downed) == true then
			RigLayers.cancel(rig.anim)
			rig.anim.lastLayer15 = nil
			rig.anim.lastPoseConflict = false
			rig.airborne = false
			applyPose(rig, CombatAnim.downedPose(now))
			continue
		end

		-- Keep airborne state accurate even if a state transition was missed on spawn.
		local state = rig.humanoid:GetState()
		if isAirState(state) then
			rig.airborne = true
		elseif rig.airborne and state == Enum.HumanoidStateType.Running then
			rig.airborne = false
		end

		local stunnedUntil = player:GetAttribute(Attr.Player.StunnedUntil)
		local overDriveCharging = player:GetAttribute(Attr.Player.OverDriveCharging) == true
		local chargingHeavy = player:GetAttribute(Attr.Player.ChargingHeavy) == true
		local heavyMult = if chargingHeavy
			then CombatModifiers.flooredMultiplier(
				player:GetAttribute(Attr.Player.UpgradeHeavyChargeMult),
				Config.MIN_HEAVY_CHARGE_MULT or 0.45
			)
			else 1

		layerInputScratch.airborne = rig.airborne and rig.root ~= nil
		layerInputScratch.verticalSpeed = if rig.root then rig.root.AssemblyLinearVelocity.Y else 0
		layerInputScratch.stunned = type(stunnedUntil) == "number" and serverNow < stunnedUntil
		layerInputScratch.blocking = player:GetAttribute(Attr.Player.Blocking) == true
		layerInputScratch.overDriveCharging = overDriveCharging
		layerInputScratch.overDriveProgress = if overDriveCharging
			then Melee.chargeProgress(
				player:GetAttribute(Attr.Player.OverDriveChargeStart),
				serverNow,
				Config.OVERDRIVE_CHARGE_SECONDS
			)
			else 0
		layerInputScratch.chargingHeavy = chargingHeavy
		layerInputScratch.heavyChargeProgress = if chargingHeavy
			then Melee.chargeProgress(
				player:GetAttribute(Attr.Player.HeavyChargeStart),
				serverNow,
				Config.HEAVY_CHARGE_SECONDS * heavyMult
			)
			else 0

		local result = RigLayers.step(rig.anim, layerInputScratch, now, dt)
		if result.layer1 then
			applyPose(rig, result.layer1)
		end
		if result.layer15 then
			applyPose(rig, result.layer15)
		end
		if result.layer2 then
			applyPose(rig, result.layer2)
		end
	end
end

-- Called immediately by `Effects` for zero-latency local player feedback.
function PlayerAnimator.playLocal(action: string, step: number?)
	local player = Players.LocalPlayer
	local rig = player and rigs[player]
	if not rig then
		return
	end
	rig.anim.hitstopUntil = 0
	trigger(rig, action, step)
end

-- Holds the local player's active weapon pose frozen for `duration` seconds on confirmed hitstop.
function PlayerAnimator.hitstop(duration: number)
	if duration <= 0 then
		return
	end
	local player = Players.LocalPlayer
	local rig = player and rigs[player]
	if not rig then
		return
	end
	RigLayers.hitstop(rig.anim, duration, os.clock())
end

-- Cancels a lingering recovery follow-through pose immediately on move-cancel so locomotion
-- blends back cleanly without sliding over the tail of the swing animation.
function PlayerAnimator.cancelRecovery()
	local player = Players.LocalPlayer
	local rig = player and rigs[player]
	if not rig then
		return
	end
	RigLayers.cancel(rig.anim)
end

-- Zero-allocation telemetry snapshot for `CombatRecorder` and headless simulation probes.
function PlayerAnimator.writeTelemetry(out: { anim: string, layer15: string, hitstop: boolean, poseConflict: boolean })
	local player = Players.LocalPlayer
	local rig = player and rigs[player]
	if not rig then
		out.anim = "-"
		out.layer15 = "-"
		out.hitstop = false
		out.poseConflict = false
		return
	end
	local anim = rig.anim
	out.anim = if anim.action then (if anim.step then `{anim.action}{anim.step}` else anim.action) else "-"
	out.layer15 = anim.lastLayer15 or "-"
	out.hitstop = anim.action ~= nil and os.clock() < anim.hitstopUntil
	out.poseConflict = anim.lastPoseConflict
end

function PlayerAnimator.start()
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		disconnectRig(player)
	end)

	Remotes.CombatAnim.OnClientEvent:Connect(function(source: Player, action: string, step: number?)
		if
			typeof(source) ~= "Instance"
			or not source:IsA("Player")
			or type(action) ~= "string"
			or source:GetAttribute(Attr.Player.Downed) == true
		then
			return
		end
		local rig = rigs[source]
		if rig then
			trigger(rig, action, step)
		end
	end)

	RunService.Stepped:Connect(onStepped)
end

return PlayerAnimator
