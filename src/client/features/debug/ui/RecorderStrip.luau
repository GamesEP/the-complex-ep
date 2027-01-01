--!strict
--[[
	Compact 60 FPS combat phase timeline overlay (`overlays.recorder`).
	Renders the latest 60 sampled frames (1.0 s window) as a dense color-coded bar strip plus
	percentiles and anomaly counters, updating at 10 Hz via `React.useBinding` (`0` 60 FPS renders).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local FrameRingBuffer = require(Shared.features.debug.FrameRingBuffer)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local DevLayout = require(script.Parent.DevLayout)
local DevPrimitives = require(script.Parent.DevPrimitives)

local Theme = Kit.Theme

local VISIBLE_BARS = 60
local REST_HEIGHT = 0.22

local PHASE_COLORS: { [string]: Color3 } = {
	locomotion = Theme.VITAL,
	lunge = Theme.EMBER_CORE,
	startup = Theme.FOCUS,
	active = Theme.EMBER,
	ability = Theme.BUFF_DAMAGE,
	hitstop = Theme.ARCANE_PURPLE,
	recovery = Theme.ABILITY_2,
	charge = Theme.DEV_ACCENT,
	dash = Theme.OVERCHARGE,
	guard = Theme.ALLY,
	parryCounter = Theme.KINETIC,
	stunned = Theme.DANGER,
	knockback = Theme.BLOOD_BRIGHT,
	grabbed = Theme.GRAB,
	downed = Theme.BLOOD,
}
local IDLE_BAR_COLOR = Theme.DEV_CHIP
local ANOMALY_COLOR = Theme.DEV_TEXT

local function Graph(props: { stripRef: any })
	local zIndex = Kit.useLayer()
	local bars: { [string]: any } = {}
	for col = 1, VISIBLE_BARS do
		bars[`B{col}`] = React.createElement("Frame", {
			Size = UDim2.new(1 / VISIBLE_BARS, -Theme.HAIRLINE, REST_HEIGHT, 0),
			Position = UDim2.fromScale((col - 1) / VISIBLE_BARS, 1),
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = IDLE_BAR_COLOR,
			BorderSizePixel = 0,
			ZIndex = zIndex + 1,
		})
	end
	return React.createElement("Frame", {
		Name = "Strip",
		ref = props.stripRef,
		Size = UDim2.new(1, 0, 0, Theme.ICON.CHIP),
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		LayoutOrder = 2,
		ZIndex = zIndex,
	}, bars)
end

-- The key is named only to who has a keyboard in hand.
local function keyed(words: string, key: Enum.KeyCode, isKeyboard: boolean): string
	return if isKeyboard then `{words} [{key.Name}]` else words
end

local function Actions()
	local isKeyboard = Scaled.useInput().mode == "keyboard"
	return React.createElement(DevPrimitives.WrapRow, { name = "Actions", order = 3 }, {
		Freeze = React.createElement(DevPrimitives.ChipButton, {
			text = keyed("Freeze", Config.DEBUG_RECORDER_FREEZE_KEY, isKeyboard),
			order = 1,
			onActivated = function()
				CombatRecorder.toggleFreeze()
			end,
		}),
		Dump = React.createElement(DevPrimitives.ChipButton, {
			text = keyed("Dump", Config.DEBUG_RECORDER_DUMP_KEY, isKeyboard),
			order = 2,
			onActivated = function()
				CombatRecorder.dump(true)
			end,
		}),
		Reset = React.createElement(DevPrimitives.ChipButton, {
			text = "Clear",
			order = 3,
			onActivated = function()
				CombatRecorder.reset()
			end,
		}),
	})
end

local function RecorderStrip()
	local metrics = Scaled.useLayout()
	local liveText, setLiveText = React.useBinding("RECORDER · 0f")
	local timesText, setTimesText = React.useBinding("p50 -- · p95 -- · p99 -- ms")
	local faultsText, setFaultsText = React.useBinding("Leak:0 Vel:0 Pose:0 Reb:0")
	local stripRef = React.useRef(nil :: Frame?)
	local accumRef = React.useRef(0)

	hooks.useSignal(RunService.RenderStepped, function(dt: number)
		accumRef.current += dt
		if accumRef.current < 0.1 then
			return
		end
		accumRef.current = 0

		local buf = CombatRecorder.buffer()
		local sum = CombatRecorder.summarize()
		setLiveText(CombatRecorder.formatLiveLine())
		setTimesText(
			string.format("n=%d · p50 %.1f · p95 %.1f · p99 %.1f ms", sum.count, sum.p50Ms, sum.p95Ms, sum.p99Ms)
		)
		setFaultsText(
			string.format(
				"Leak:%d Vel:%d Pose:%d Reb:%d",
				sum.locomotionLeakFrames,
				sum.velConflictFrames,
				sum.poseConflictFrames,
				sum.reboundSpikeFrames
			)
		)

		local strip = stripRef.current
		if not strip then
			return
		end
		local n = buf.count
		local startOrder = math.max(1, n - VISIBLE_BARS + 1)
		for col = 1, VISIBLE_BARS do
			local bar = strip:FindFirstChild(`B{col}`)
			if bar and bar:IsA("Frame") then
				local order = startOrder + col - 1
				if order <= n then
					local idx = FrameRingBuffer.slotAt(buf, order)
					local anomaly = buf.velCount[idx] > 1 or bit32.band(buf.flags[idx], 6) ~= 0
					bar.BackgroundColor3 = if anomaly
						then ANOMALY_COLOR
						else (PHASE_COLORS[buf.phase[idx]] or IDLE_BAR_COLOR)
					local heightFrac = math.clamp(buf.dtMs[idx] / 25, REST_HEIGHT, 1)
					bar.Size = UDim2.new(1 / VISIBLE_BARS, -Theme.HAIRLINE, heightFrac, 0)
				else
					bar.BackgroundColor3 = IDLE_BAR_COLOR
					bar.Size = UDim2.new(1 / VISIBLE_BARS, -Theme.HAIRLINE, REST_HEIGHT, 0)
				end
			end
		end
	end)

	return React.createElement(DevPrimitives.Panel, {
		name = "CombatRecorderStrip",
		size = UDim2.new(1, 0, 0, DevLayout.recorderHeight(metrics)),
		isOverlay = true,
		layoutOrder = 2,
	}, {
		Top = React.createElement(DevPrimitives.OverlayTop, {
			height = DevLayout.topHeight(metrics, 3, 0),
			actionsWidth = DevLayout.hit(metrics),
			gap = 0,
			actions = {
				RecorderClose = React.createElement(DevPrimitives.CloseButton, {
					name = "RecorderClose",
					order = 2,
					onActivated = function()
						DebugStore.setOverlay("recorder", false)
					end,
				}),
			},
		}, {
			Live = React.createElement(DevPrimitives.Line, {
				name = "Live",
				text = liveText,
				color = Theme.DEV_ACCENT,
				layoutOrder = 1,
			}),
			Times = React.createElement(DevPrimitives.Line, { name = "Times", text = timesText, layoutOrder = 2 }),
			Faults = React.createElement(DevPrimitives.Line, { name = "Faults", text = faultsText, layoutOrder = 3 }),
		}),
		Strip = React.createElement(Graph, { stripRef = stripRef }),
		Actions = React.createElement(Actions),
	})
end

return RecorderStrip
