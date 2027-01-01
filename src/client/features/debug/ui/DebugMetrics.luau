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
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local CombatRecorder = require(script.Parent.Parent.CombatRecorder)
local DevLayout = require(script.Parent.DevLayout)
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

local function formatHealthLine(player: Player): string
	local hp = math.floor(tonumber(player:GetAttribute(Attr.Player.Health)) or 0)
	local maxHp = math.floor(tonumber(player:GetAttribute(Attr.Player.MaxHealth)) or Config.PLAYER_MAX_HEALTH)
	local dashCharges = tonumber(player:GetAttribute(Attr.Player.DashCharges)) or 1
	return string.format("HP %d/%d · Dash %d", hp, maxHp, dashCharges)
end

local function formatStatsLine(player: Player): string
	local upgDmg = (tonumber(player:GetAttribute(Attr.Player.UpgradeDamageMult)) or 1)
		* (tonumber(player:GetAttribute(Attr.Player.DebugDamageMult)) or 1)
	local upgSpd = tonumber(player:GetAttribute(Attr.Player.UpgradeSpeedMult)) or 1
	local upgCdr = tonumber(player:GetAttribute(Attr.Player.UpgradeCooldownMult)) or 1
	return string.format("Dmg %.2fx · Spd %.2fx · CDR %.2fx", upgDmg, upgSpd, upgCdr)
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

local GAP = Kit.Theme.SPACE.XXS

local function DebugMetrics(props: { world: Instance, player: Player })
	local metrics = Scaled.useLayout()
	local perfText, setPerfText = React.useBinding("FPS -- · -- ms")
	local worldText, setWorldText = React.useBinding("F1 R1/5 W1")
	local healthText, setHealthText = React.useBinding("HP --/--")
	local statsText, setStatsText = React.useBinding("")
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
		setHealthText(formatHealthLine(props.player))
		setStatsText(formatStatsLine(props.player))
		setCombatText(CombatRecorder.formatLiveLine())
		setFlagsText(formatFlagsLine(props.world, props.player))
	end)

	local function line(name: string, text: any, order: number, isLit: boolean?): any
		return React.createElement(DevPrimitives.Line, {
			name = name,
			text = text,
			color = if isLit then Kit.Theme.DEV_ACCENT else nil,
			layoutOrder = order,
		})
	end
	return React.createElement(DevPrimitives.Panel, {
		name = "DebugMetricsBar",
		size = UDim2.new(1, 0, 0, DevLayout.metricsHeight(metrics)),
		isOverlay = true,
		layoutOrder = 1,
	}, {
		Top = React.createElement(DevPrimitives.OverlayTop, {
			height = DevLayout.topHeight(metrics, 6, GAP),
			actionsWidth = DevLayout.hit(metrics),
			gap = GAP,
			actions = {
				MetricsClose = React.createElement(DevPrimitives.CloseButton, {
					name = "MetricsClose",
					order = 2,
					onActivated = function()
						DebugStore.setOverlay("metrics", false)
					end,
				}),
			},
		}, {
			Perf = line("Perf", perfText, 1, true),
			World = line("World", worldText, 2),
			Health = line("Health", healthText, 3),
			Stats = line("Stats", statsText, 4),
			Combat = line("Combat", combatText, 5),
			Flags = line("Flags", flagsText, 6, true),
		}),
	})
end

return DebugMetrics
