--!strict
--[[
	Compact live performance & combat-state telemetry strip (top-right).

	Uses `React.useBinding` updated from `RenderStepped` (throttled to ~10 Hz) so 60 FPS frame
	metrics never trigger React reconciler re-renders (CLAUDE.md).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local DevPrimitives = require(script.Parent.DevPrimitives)

local function formatPerfLine(world: Instance, emaDt: number): string
	local fps = if emaDt > 1e-4 then 1 / emaDt else 0
	local sum = CombatRecorder.summarize()
	local enemiesFolder = world:FindFirstChild("Enemies")
	local enemyCount = if enemiesFolder
		then #enemiesFolder:GetChildren()
		else (tonumber(world:GetAttribute(Attr.World.EnemiesLeft)) or 0)
	if sum.count > 0 then
		return string.format(
			"FPS %3d · p95 %4.1f · p99 %4.1f ms · Enem %d/%d",
			math.floor(fps + 0.5),
			sum.p95Ms,
			sum.p99Ms,
			enemyCount,
			Config.DEBUG_MAX_SPAWN_COUNT
		)
	end
	local ms = emaDt * 1000
	local dropsFolder = world:FindFirstChild("Drops")
	local dropCount = if dropsFolder then #dropsFolder:GetChildren() else 0
	return string.format(
		"FPS %3d · %4.1f ms · Enem %d/%d · Drops %d",
		math.floor(fps + 0.5),
		ms,
		enemyCount,
		Config.DEBUG_MAX_SPAWN_COUNT,
		dropCount
	)
end

local function formatWorldLine(world: Instance): string
	local floor = tonumber(world:GetAttribute(Attr.World.Floor)) or 1
	local room = tonumber(world:GetAttribute(Attr.World.Room)) or 1
	local roomCount = tonumber(world:GetAttribute(Attr.World.RoomCount)) or 5
	local wave = tonumber(world:GetAttribute(Attr.World.Wave)) or 1
	local runState = tostring(world:GetAttribute(Attr.World.RunState) or "?")
	local diff = tostring(world:GetAttribute(Attr.World.Difficulty) or "normal")
	return string.format("F%d R%d/%d W%d · %s · %s", floor, room, roomCount, wave, runState:upper(), diff:upper())
end

local function formatPlayerLine(player: Player): string
	local hp = math.floor(tonumber(player:GetAttribute(Attr.Player.Health)) or 0)
	local maxHp = math.floor(tonumber(player:GetAttribute(Attr.Player.MaxHealth)) or Config.PLAYER_MAX_HEALTH)
	local upgDmg = (tonumber(player:GetAttribute(Attr.Player.UpgradeDamageMult)) or 1)
		* (tonumber(player:GetAttribute(Attr.Player.DebugDamageMult)) or 1)
	local upgSpd = tonumber(player:GetAttribute(Attr.Player.UpgradeSpeedMult)) or 1
	local upgCdr = tonumber(player:GetAttribute(Attr.Player.UpgradeCooldownMult)) or 1
	local dashCharges = tonumber(player:GetAttribute(Attr.Player.DashCharges)) or 1
	return string.format(
		"HP %d/%d · Dmg %.2fx · Spd %.2fx · CDR %.2fx · Dash %d",
		hp,
		maxHp,
		upgDmg,
		upgSpd,
		upgCdr,
		dashCharges
	)
end

local function formatFlagsLine(world: Instance, player: Player): string
	local t = workspace:GetServerTimeNow()
	local char = player.Character
	local invulnUntil = if char then char:GetAttribute(Attr.Character.InvulnerableUntil) else nil
	local reviveUntil = if char then char:GetAttribute(Attr.Character.ReviveImmuneUntil) else nil
	local parryUntil = player:GetAttribute(Attr.Player.ParryUntil)
	local tags = {}
	if type(invulnUntil) == "number" and t < invulnUntil then
		table.insert(tags, "IFRAMES")
	end
	if type(reviveUntil) == "number" and t < reviveUntil then
		table.insert(tags, "REVIVE")
	end
	if type(parryUntil) == "number" and t < parryUntil then
		table.insert(tags, "PARRY")
	end
	if player:GetAttribute(Attr.Player.Blocking) == true then
		table.insert(tags, "BLOCK")
	end
	if player:GetAttribute(Attr.Player.DebugGodMode) == true then
		table.insert(tags, "GOD")
	end
	if player:GetAttribute(Attr.Player.DebugNoCooldowns) == true then
		table.insert(tags, "NOCD")
	end
	if world:GetAttribute(Attr.World.DebugSandbox) == true then
		table.insert(tags, "SANDBOX")
	end
	local aiMode = world:GetAttribute(Attr.World.DebugAiMode)
	if aiMode and aiMode ~= "normal" then
		table.insert(tags, `AI:{tostring(aiMode):upper()}`)
	end
	return if #tags > 0 then table.concat(tags, " · ") else "ESTÁNDAR"
end

local function metricRow(text: any, font: Enum.Font, textSize: number, color: Color3, order: number)
	return React.createElement("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundTransparency = 1,
		Font = font,
		TextSize = textSize,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		LayoutOrder = order,
	})
end

local function DebugMetrics(props: { world: Instance, player: Player })
	local metrics = Scaled.useLayout()
	local perfText, setPerfText = React.useBinding("FPS -- · -- ms")
	local worldText, setWorldText = React.useBinding("F1 R1/5 W1")
	local playerText, setPlayerText = React.useBinding("HP --/--")
	local combatText, setCombatText = React.useBinding("LOCOMOTION")
	local flagsText, setFlagsText = React.useBinding("")

	local emaDtRef = React.useRef(1 / 60)
	local accumRef = React.useRef(0)

	hooks.useSignal(RunService.RenderStepped, function(dt: number)
		emaDtRef.current = emaDtRef.current * 0.9 + dt * 0.1
		accumRef.current += dt
		if accumRef.current < 0.1 then
			return
		end
		accumRef.current = 0

		setPerfText(formatPerfLine(props.world, emaDtRef.current))
		setWorldText(formatWorldLine(props.world))
		setPlayerText(formatPlayerLine(props.player))
		setCombatText(CombatRecorder.formatLiveLine())
		setFlagsText(formatFlagsLine(props.world, props.player))
	end)

	return React.createElement(ui.Panel, {
		name = "DebugMetricsBar",
		width = math.min(340, metrics.room.X - 2 * ui.MARGIN),
		padding = 8,
		transparency = 0.12,
		accentColor = ui.VITAL,
		accent = "left",
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.fromOffset(metrics.room.X - ui.MARGIN, Layout.inset() + 12),
	}, {
		Layout = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Perf = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			LayoutOrder = 1,
		}, {
			Label = React.createElement("TextLabel", {
				Size = UDim2.new(1, -26, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 11,
				TextColor3 = ui.VITAL,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = perfText,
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
						DebugStore.setOverlay("metrics", false)
					end,
				}),
			}),
		}),
		World = metricRow(worldText, ui.MONO_FONT, 11, ui.TEXT, 2),
		Player = metricRow(playerText, ui.MONO_FONT, 11, ui.KINETIC, 3),
		Combat = metricRow(combatText, ui.MONO_FONT, 10, ui.KINETIC, 4),
		Flags = metricRow(flagsText, ui.DISPLAY_FONT, 10, ui.HAZARD, 5),
	})
end

return DebugMetrics
