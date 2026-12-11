--!strict
--[[
	60 FPS client-side combat telemetry recorder backed by `shared/features/debug/FrameRingBuffer`.
	Records zero allocations per frame when active (only while `metrics` or `recorder` overlay or
	Studio probe capture is enabled), binds F7 (freeze) and F8 (JSON dump to `Attr.Player.DebugFrameDump`,
	Output, and `AdminCommand("dumpCombatTrace")`), and feeds `DebugMetrics` / `RecorderStrip` at 10 Hz.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)
local Remotes = require(Shared.core.Net.Remotes)
local FrameRingBuffer = require(Shared.features.debug.FrameRingBuffer)

local DebugStore = require(script.Parent.stores.DebugStore)

export type CombatTelemetryOut = {
	phase: string,
	comboStep: number,
	velMask: number,
	buffered: string,
	hasActiveAction: boolean,
}

export type AnimTelemetryOut = {
	anim: string,
	layer15: string,
	hitstop: boolean,
	poseConflict: boolean,
}

export type Dependencies = {
	writeCombatTelemetry: ((CombatTelemetryOut) -> ())?,
	writeAnimTelemetry: ((AnimTelemetryOut) -> ())?,
}

local CombatRecorder = {}

local ring = FrameRingBuffer.new(Config.DEBUG_RECORDER_CAPACITY)
local started = false
local forceRecording = false
local deps: Dependencies = {}

local combatScratch: CombatTelemetryOut = {
	phase = "locomotion",
	comboStep = 0,
	velMask = 0,
	buffered = "-",
	hasActiveAction = false,
}

local animScratch: AnimTelemetryOut = {
	anim = "-",
	layer15 = "-",
	hitstop = false,
	poseConflict = false,
}

local sampleScratch: FrameRingBuffer.SampleInput = {
	dt = 1 / 60,
	phase = "locomotion",
	anim = "-",
	layer15 = "-",
	walkSpeed = 0,
	autoRotate = true,
	velMask = 0,
	velCount = 0,
	speedXZ = 0,
	velY = 0,
	buffered = "-",
	hitstop = false,
	poseConflict = false,
}

local summaryScratch: FrameRingBuffer.Summary = {
	count = 0,
	p50Ms = 0,
	p95Ms = 0,
	p99Ms = 0,
	maxMs = 0,
	velConflictFrames = 0,
	poseConflictFrames = 0,
	locomotionLeakFrames = 0,
	reboundSpikeFrames = 0,
}

local function canUse(player: Player): boolean
	return Environment.isStudio() or player:GetAttribute(Attr.Player.IsAdmin) == true
end

local function isRecordingActive(): boolean
	if forceRecording then
		return true
	end
	local overlays = DebugStore.overlays()
	return overlays.metrics or overlays.recorder
end

local function countLinearVelocities(root: BasePart): number
	local n = 0
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("LinearVelocity") and child.Enabled then
			n += 1
		end
	end
	return n
end

local function sampleFrame(dt: number)
	if ring.frozen or not isRecordingActive() then
		return
	end
	local player = Players.LocalPlayer
	if not player then
		return
	end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")

	if deps.writeCombatTelemetry then
		deps.writeCombatTelemetry(combatScratch)
	else
		combatScratch.phase = "locomotion"
		combatScratch.velMask = 0
		combatScratch.buffered = "-"
	end
	if deps.writeAnimTelemetry then
		deps.writeAnimTelemetry(animScratch)
	else
		animScratch.anim = "-"
		animScratch.layer15 = "-"
		animScratch.hitstop = false
		animScratch.poseConflict = false
	end

	sampleScratch.dt = dt
	sampleScratch.phase = combatScratch.phase
	sampleScratch.anim = animScratch.anim
	sampleScratch.layer15 = animScratch.layer15
	sampleScratch.walkSpeed = if humanoid then humanoid.WalkSpeed else 0
	sampleScratch.autoRotate = if humanoid then humanoid.AutoRotate else false
	sampleScratch.velMask = combatScratch.velMask
	sampleScratch.buffered = combatScratch.buffered
	sampleScratch.hitstop = animScratch.hitstop
	sampleScratch.poseConflict = animScratch.poseConflict
	if root and root:IsA("BasePart") then
		local v = root.AssemblyLinearVelocity
		sampleScratch.velCount = countLinearVelocities(root)
		sampleScratch.speedXZ = math.sqrt(v.X * v.X + v.Z * v.Z)
		sampleScratch.velY = v.Y
	else
		sampleScratch.velCount = 0
		sampleScratch.speedXZ = 0
		sampleScratch.velY = 0
	end

	FrameRingBuffer.push(ring, sampleScratch)
end

function CombatRecorder.buffer(): FrameRingBuffer.RingBuffer
	return ring
end

function CombatRecorder.summarize(): FrameRingBuffer.Summary
	return FrameRingBuffer.summarize(ring, summaryScratch)
end

function CombatRecorder.isFrozen(): boolean
	return ring.frozen
end

function CombatRecorder.toggleFreeze(): boolean
	ring.frozen = not ring.frozen
	return ring.frozen
end

function CombatRecorder.setForceRecording(enabled: boolean)
	forceRecording = enabled == true
end

function CombatRecorder.reset()
	FrameRingBuffer.reset(ring)
end

function CombatRecorder.formatLiveLine(): string
	local sum = FrameRingBuffer.summarize(ring, summaryScratch)
	if ring.count == 0 then
		return "REC · waiting for frames..."
	end
	local idx = ring.head
	local velTag = if ring.velCount[idx] > 0 then `V{ring.velCount[idx]}` else "V0"
	local bufTag = if ring.buffered[idx] ~= "-" then ` buf:{ring.buffered[idx]}` else ""
	local freezeTag = if ring.frozen then " [FROZEN]" else ""
	return string.format(
		"%s · %s · Spd %.0f · %s · Leak:%d%s%s",
		string.upper(ring.phase[idx]),
		ring.anim[idx],
		ring.walkSpeed[idx],
		velTag,
		sum.locomotionLeakFrames,
		bufTag,
		freezeTag
	)
end

function CombatRecorder.dump(sendToServer: boolean?): string
	local json = FrameRingBuffer.encodeJson(ring)
	local player = Players.LocalPlayer
	if player then
		player:SetAttribute(Attr.Player.DebugFrameDump, json)
	end
	local sum = FrameRingBuffer.summarize(ring, summaryScratch)
	print(
		string.format(
			"[CombatRecorder] dump n=%d p50=%.1f p95=%.1f p99=%.1f max=%.1fms leaks=%d vel=%d pose=%d rebound=%d",
			sum.count,
			sum.p50Ms,
			sum.p95Ms,
			sum.p99Ms,
			sum.maxMs,
			sum.locomotionLeakFrames,
			sum.velConflictFrames,
			sum.poseConflictFrames,
			sum.reboundSpikeFrames
		)
	)
	if sendToServer ~= false then
		Remotes.AdminCommand:FireServer("dumpCombatTrace", {
			count = sum.count,
			p50Ms = sum.p50Ms,
			p95Ms = sum.p95Ms,
			p99Ms = sum.p99Ms,
			maxMs = sum.maxMs,
			velConflictFrames = sum.velConflictFrames,
			poseConflictFrames = sum.poseConflictFrames,
			locomotionLeakFrames = sum.locomotionLeakFrames,
			reboundSpikeFrames = sum.reboundSpikeFrames,
		})
	end
	return json
end

function CombatRecorder.start(dependencies: Dependencies?)
	if dependencies then
		deps = dependencies
	end
	if started then
		return
	end
	started = true

	local localPlayer = Players.LocalPlayer
	RunService.RenderStepped:Connect(sampleFrame)

	ContextActionService:BindAction("CombatRecorderFreeze", function(_name, state)
		if state == Enum.UserInputState.Begin and localPlayer and canUse(localPlayer) then
			CombatRecorder.toggleFreeze()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Config.DEBUG_RECORDER_FREEZE_KEY)

	ContextActionService:BindAction("CombatRecorderDump", function(_name, state)
		if state == Enum.UserInputState.Begin and localPlayer and canUse(localPlayer) then
			CombatRecorder.dump(true)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Config.DEBUG_RECORDER_DUMP_KEY)
end

return CombatRecorder
