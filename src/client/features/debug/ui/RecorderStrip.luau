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
local FrameRingBuffer = require(Shared.features.debug.FrameRingBuffer)

local Client = script:FindFirstAncestor("Client")
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local DevPrimitives = require(script.Parent.DevPrimitives)

local VISIBLE_BARS = 60

local PHASE_COLORS: { [string]: Color3 } = {
	locomotion = Color3.fromRGB(70, 185, 125),
	lunge = Color3.fromRGB(245, 158, 11),
	startup = Color3.fromRGB(250, 204, 21),
	active = Color3.fromRGB(249, 115, 22),
	ability = Color3.fromRGB(234, 88, 12),
	hitstop = Color3.fromRGB(168, 85, 247),
	recovery = Color3.fromRGB(45, 212, 191),
	charge = Color3.fromRGB(132, 204, 22),
	dash = Color3.fromRGB(56, 189, 248),
	guard = Color3.fromRGB(96, 165, 250),
	parryCounter = Color3.fromRGB(125, 211, 252),
	stunned = Color3.fromRGB(239, 68, 68),
	knockback = Color3.fromRGB(220, 38, 38),
	grabbed = Color3.fromRGB(185, 28, 28),
	downed = Color3.fromRGB(127, 29, 29),
}
local IDLE_BAR_COLOR = Color3.fromRGB(36, 40, 48)
local ANOMALY_COLOR = Color3.fromRGB(255, 46, 76)

local function RecorderStrip(props: { topY: number })
	local metrics = Scaled.useLayout()
	local headerText, setHeaderText = React.useBinding("RECORDER · 0f")
	local statsText, setStatsText = React.useBinding("p50 -- · p95 -- · p99 -- ms · Leaks 0 · Vel 0 · Pose 0")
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
		setHeaderText(CombatRecorder.formatLiveLine())
		setStatsText(
			string.format(
				"n=%d · p50 %.1f · p95 %.1f · p99 %.1f ms · Leak:%d Vel:%d Pose:%d Reb:%d",
				sum.count,
				sum.p50Ms,
				sum.p95Ms,
				sum.p99Ms,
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
					local heightFrac = math.clamp(buf.dtMs[idx] / 25, 0.22, 1)
					bar.Size = UDim2.new(1 / VISIBLE_BARS, -1, heightFrac, 0)
				else
					bar.BackgroundColor3 = IDLE_BAR_COLOR
					bar.Size = UDim2.new(1 / VISIBLE_BARS, -1, 0.22, 0)
				end
			end
		end
	end)

	local bars: { [string]: any } = {}
	for col = 1, VISIBLE_BARS do
		bars[`B{col}`] = React.createElement("Frame", {
			Size = UDim2.new(1 / VISIBLE_BARS, -1, 0.22, 0),
			Position = UDim2.new((col - 1) / VISIBLE_BARS, 0, 1, 0),
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = IDLE_BAR_COLOR,
			BorderSizePixel = 0,
		})
	end

	local panelWidth = math.min(340, metrics.room.X - 2 * ui.MARGIN)
	return React.createElement(ui.Panel, {
		name = "CombatRecorderStrip",
		width = panelWidth,
		padding = 8,
		transparency = 0.12,
		accentColor = ui.KINETIC,
		accent = "left",
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.fromOffset(metrics.room.X - ui.MARGIN, props.topY or (Layout.inset() + 108)),
	}, {
		Layout = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("TextLabel", {
				Size = UDim2.new(1, -26, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 11,
				TextColor3 = ui.KINETIC,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = headerText,
			}),
			CloseWrap = React.createElement("Frame", {
				Size = UDim2.fromOffset(22, 20),
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
			}, {
				CloseBtn = React.createElement(DevPrimitives.ChipButton, {
					text = "×",
					width = 22,
					height = 20,
					padX = 0,
					accent = ui.STRIKE,
					onActivated = function()
						DebugStore.setOverlay("recorder", false)
					end,
				}),
			}),
		}),
		Strip = React.createElement("Frame", {
			ref = stripRef,
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = Color3.fromRGB(16, 18, 24),
			BorderSizePixel = 0,
			LayoutOrder = 2,
		}, bars),
		Stats = React.createElement("TextLabel", {
			Size = UDim2.new(1, 0, 0, 13),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 10,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = statsText,
			LayoutOrder = 3,
		}),
		Actions = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			LayoutOrder = 4,
		}, {
			Layout = React.createElement("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 4),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Freeze = React.createElement(DevPrimitives.ChipButton, {
				text = "Freeze [F7]",
				accent = ui.KINETIC,
				height = 20,
				textSize = 10,
				order = 1,
				onActivated = function()
					CombatRecorder.toggleFreeze()
				end,
			}),
			Dump = React.createElement(DevPrimitives.ChipButton, {
				text = "Dump [F8]",
				accent = ui.VITAL,
				height = 20,
				textSize = 10,
				order = 2,
				onActivated = function()
					CombatRecorder.dump(true)
				end,
			}),
			Reset = React.createElement(DevPrimitives.ChipButton, {
				text = "Clear",
				accent = ui.HAZARD,
				height = 20,
				textSize = 10,
				order = 3,
				onActivated = function()
					CombatRecorder.reset()
				end,
			}),
		}),
	})
end

return RecorderStrip
