--!strict
--[[
	The fight's HUD under the Hazard Arc design system (docs/ui-design-system.md):
	- Top-left: sharp architectural Vitals plate + active timed drop buff chips with live countdowns.
	- Top-center: Sector Hazard wave/hostiles pill (enemy Grabber / Paso Fantasma telegraphs appear
	  diegetically as overhead `!` triangles rather than invasive text banners).
	- Bottom-center: urgent Heavy Charge, Stun, and Grab Escape progress plates (same zone reserved
	  for future Boss HP bars so nothing collides with top-center UpgradeChoice banners).
	- Bottom-right: machined circular Hazard Arc actuators for Attack, Dash, Block and the 3
	  switchable ability slots the player has drafted (docs/abilities.md) — read-only +
	  click-to-select on PC/console, one-tap interactive touch buttons wrapping Roblox's jump
	  corner on mobile. An empty slot has no actuator.

	Everything it shows is replicated state the server owns — health and cooldowns as attributes
	on the player, the wave as attributes on the World folder — plus client-owned active slot
	selection from `AbilityStore`. Values that move every frame are bindings, never state
	(docs/ui-architecture.md).

	This module is the root component and the mount; each zone is a child module. Every hook the
	HUD calls is called from `CombatHud` below, in a fixed order — the zone modules are hook-free
	apart from the two custom hooks the root calls (`Common.useTimerBinding`,
	`SquadVitals.useSquadVitals`).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Blessings = require(Shared.features.monetization.Blessings)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local StyleRankRule = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local AbilityStore = require(script.Parent.Parent.stores.AbilityStore)

local BossHealthBar = require(script.BossHealthBar)
local Buffs = require(script.Buffs)
local Clock = require(script.Clock)
local Common = require(script.Common)
local HazardArc = require(script.HazardArc)
local SectorHeader = require(script.SectorHeader)
local SquadVitals = require(script.SquadVitals)
local StyleBadge = require(script.StyleBadge)
local UrgentOverlays = require(script.UrgentOverlays)
local VitalsPanel = require(script.VitalsPanel)

local ROOM_ATTRIBUTES = {
	Attr.World.Floor,
	Attr.World.Room,
	Attr.World.RoomCount,
	Attr.World.RoomName,
	Attr.World.RunState,
	Attr.World.DoorOpen,
	Attr.World.Wave,
	Attr.World.WaveCount,
	Attr.World.EnemiesLeft,
	Attr.World.RoomState,
	Attr.World.Difficulty,
	Attr.World.Protocols,
	Attr.World.ProtocolBonus,
	Attr.World.WeeklyTrial,
	Attr.World.BossName,
	Attr.World.BossHealth,
	Attr.World.BossMaxHealth,
	Attr.World.BossPhase,
	Attr.World.WipeReviveActive,
	Attr.World.BlessingCombat,
	Attr.World.BlessingCombatBy,
	Attr.World.BlessingFortune,
	Attr.World.BlessingFortuneBy,
}

-- How far the urgent plates lift to sit above the boss bar when one is showing.
local BOSS_BAR_CLEARANCE = 62
-- How long the style letter's climb kick lasts.
local STYLE_KICK_SECONDS = 0.35
local SMOKE_BLIND_COLOR = Color3.fromRGB(28, 12, 42)
local SMOKE_BLIND_INDEX: number? = nil
for idx, spec in ipairs(Buffs.SPECS) do
	if spec.attribute == Attr.Player.SmokeBlindUntil then
		SMOKE_BLIND_INDEX = idx
		break
	end
end

local function CombatHud(props: any): any
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()

	local health = hooks.useAttribute(player, Attr.Player.Health) or 0
	local maxHealth = hooks.useAttribute(player, Attr.Player.MaxHealth) or Config.PLAYER_MAX_HEALTH
	local blocking = hooks.useAttribute(player, Attr.Player.Blocking) == true
	local chargingHeavy = hooks.useAttribute(player, Attr.Player.ChargingHeavy) == true
	local rawHeavyChargeMult = hooks.useAttribute(player, Attr.Player.UpgradeHeavyChargeMult)
	local heavyChargeSeconds = Config.HEAVY_CHARGE_SECONDS
		* CombatModifiers.flooredMultiplier(rawHeavyChargeMult, Config.MIN_HEAVY_CHARGE_MULT or 0.45)
	local grabbed = hooks.useAttribute(player, Attr.Player.Grabbed) == true
	local grabProgress = hooks.useAttribute(player, Attr.Player.GrabProgress) or 0
	local grabGoal = hooks.useAttribute(player, Attr.Player.GrabGoal) or Config.GRAB_ESCAPE_PRESSES
	local downed = hooks.useAttribute(player, Attr.Player.Downed) == true
	local reviveProgress = hooks.useAttribute(player, Attr.Player.ReviveProgress) or 0
	local styleRank = hooks.useAttribute(player, Attr.Player.StyleRank) or 1
	local styleMeter = hooks.useAttribute(player, Attr.Player.StyleMeter) or 0
	local hasOvercharge = hooks.useAttribute(player, Attr.Player.HasOvercharge) == true
	local overchargeMeter = hooks.useAttribute(player, Attr.Player.OverchargeMeter) or 0
	local overchargeUntil = hooks.useAttribute(player, Attr.Player.OverchargeUntil) or 0
	local room = hooks.useAttributes(props.world, ROOM_ATTRIBUTES)
	local squadMates = SquadVitals.useSquadVitals(player)
	local activeSlot = hooks.useAtom(AbilityStore.slot)
	local hasDoubleJump = hooks.useAttribute(player, Attr.Player.HasDoubleJump) == true
	local hasDoubleDash = hooks.useAttribute(player, Attr.Player.HasDoubleDash) == true
	local hasDashBoost = hooks.useAttribute(player, Attr.Player.HasDashBoost) == true
	local hasSwiftDash = hooks.useAttribute(player, Attr.Player.HasSwiftDash) == true
	local rawControlScheme = hooks.useAttribute(player, Attr.Player.ControlScheme)
	local controlScheme: ControlSchemes.SchemeId = if ControlSchemes.isValidScheme(rawControlScheme)
		then rawControlScheme :: ControlSchemes.SchemeId
		else ControlSchemes.defaults().scheme
	local keycaps = ControlSchemes.keycaps(controlScheme)
	local schemeDef = ControlSchemes.DEFS[controlScheme]

	-- Active ability slots and levels come from drafted run upgrades (`AbilitySlot1..3`).
	local rawSlot1 = hooks.useAttribute(player, Attr.Player.AbilitySlot1)
	local rawSlot2 = hooks.useAttribute(player, Attr.Player.AbilitySlot2)
	local rawSlot3 = hooks.useAttribute(player, Attr.Player.AbilitySlot3)
	local rawLv1 = hooks.useAttribute(player, Attr.Player.AbilityLevel1)
	local rawLv2 = hooks.useAttribute(player, Attr.Player.AbilityLevel2)
	local rawLv3 = hooks.useAttribute(player, Attr.Player.AbilityLevel3)
	local slotAbility = {
		if type(rawSlot1) == "string" and rawSlot1 ~= "" then rawSlot1 else nil,
		if type(rawSlot2) == "string" and rawSlot2 ~= "" then rawSlot2 else nil,
		if type(rawSlot3) == "string" and rawSlot3 ~= "" then rawSlot3 else nil,
	}
	local slotLevel = {
		if type(rawLv1) == "number" then math.floor(rawLv1) else 0,
		if type(rawLv2) == "number" then math.floor(rawLv2) else 0,
		if type(rawLv3) == "number" then math.floor(rawLv3) else 0,
	}

	-- Per frame, so bindings: React writes progress fills and countdown strings without
	-- re-rendering the screen (docs/ui-architecture.md). Every call is fixed and unconditional.
	local dashCharge, setDashCharge = React.useBinding(1)
	local dashSubLabel, setDashSubLabel = React.useBinding("RDY")
	local blockCharge, setBlockCharge = React.useBinding(1)
	local slotTimers = {
		Common.useTimerBinding(1),
		Common.useTimerBinding(1),
		Common.useTimerBinding(1),
	}
	-- Fixed length driven by `Buffs.SPECS` (module-level constant) so adding a buff/debuff chip
	-- never drifts out of sync with the hook count.
	local buffTimers: { Common.TimerBinding } = {}
	for _ = 1, #Buffs.SPECS do
		table.insert(buffTimers, Common.useTimerBinding(0))
	end
	local heavyCharge, setHeavyCharge = React.useBinding(0)
	local stunRemaining, setStunRemaining = React.useBinding(0)

	local sinks: Clock.Sinks = {
		setDashCharge = setDashCharge,
		setDashSubLabel = setDashSubLabel,
		setBlockCharge = setBlockCharge,
		slotTimers = slotTimers,
		buffTimers = buffTimers,
		setHeavyCharge = setHeavyCharge,
		setStunRemaining = setStunRemaining,
	}
	-- The style letter kicks when it climbs: a binding, so the kick never re-renders the screen.
	local styleKick, setStyleKick = React.useBinding(0)
	local styleKickAt = React.useRef(-math.huge)
	local lastStyleRank = React.useRef(1)
	React.useEffect(function()
		if type(styleRank) == "number" and styleRank > (lastStyleRank.current or 1) then
			styleKickAt.current = os.clock()
		end
		lastStyleRank.current = styleRank
	end, { styleRank })
	hooks.useSignal(RunService.Heartbeat, function()
		Clock.tick(player, sinks)
		local since = os.clock() - (styleKickAt.current or -math.huge)
		setStyleKick(if since < STYLE_KICK_SECONDS then 1 - since / STYLE_KICK_SECONDS else 0)
	end)

	local topOffset = ui.MARGIN + Layout.inset()
	local displayHealth = if downed then 0 else health
	local hpRatio = math.clamp(displayHealth / math.max(maxHealth, 1), 0, 1)
	local hpTone = Common.healthColor(hpRatio)
	local sectorText, sectorAccent = SectorHeader.roomLabel(room, metrics.compact)

	local vitalsWidth = ui.vitalsWidth(metrics.compact, metrics.room.X)
	local urgentWidth = math.min(if metrics.touch then 250 else 340, metrics.room.X - 2 * ui.MARGIN)
	local urgentBottom = if metrics.touch then -(ui.MARGIN + 12) else -(ui.MARGIN + 10)

	local boss = BossHealthBar.read(room)
	local bossWidth =
		math.min(if metrics.compact then (if metrics.touch then 240 else 280) else 440, metrics.room.X - 2 * ui.MARGIN)
	local urgentOffset = if boss then urgentBottom - BOSS_BAR_CLEARANCE else urgentBottom
	local jumpClear = if metrics.touch then Layout.jumpClearance() else 0

	local smokeBlindTimer = if SMOKE_BLIND_INDEX then buffTimers[SMOKE_BLIND_INDEX] else nil
	-- The style plate only means something while a run is being fought.
	local inRun = room.RunState == "fighting" or room.RunState == "transition"
	local squadRank: number? = nil
	if #squadMates > 0 then
		local ranks = { styleRank }
		for _, mate in ipairs(squadMates) do
			table.insert(ranks, mate.styleRank)
		end
		squadRank = StyleRankRule.squad(ranks)
	end

	return React.createElement(Scaled.Frame, nil, {
		SmokeVeil = if smokeBlindTimer
			then React.createElement("Frame", {
				Name = "SmokeBlindVeil",
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = SMOKE_BLIND_COLOR,
				BackgroundTransparency = smokeBlindTimer.charge:map(function(v: number)
					return 1 - math.clamp(v, 0, 1) * 0.62
				end),
				Visible = smokeBlindTimer.charge:map(function(v: number)
					return v > 0.01
				end),
				BorderSizePixel = 0,
				Active = false,
				ZIndex = 0,
			})
			else nil,
		Vitals = React.createElement(VitalsPanel, {
			topOffset = topOffset,
			width = vitalsWidth,
			displayHealth = displayHealth,
			maxHealth = maxHealth,
			hpRatio = hpRatio,
			hpTone = hpTone,
			squadMates = squadMates,
			blessings = Blessings.credits(room),
			hasDoubleJump = hasDoubleJump,
			hasDoubleDash = hasDoubleDash,
			hasDashBoost = hasDashBoost,
			hasSwiftDash = hasSwiftDash,
			buffTimers = buffTimers,
		}),
		Style = if inRun
			then React.createElement(StyleBadge, {
				rank = styleRank,
				meter = styleMeter,
				squadRank = squadRank,
				overcharge = if hasOvercharge then overchargeMeter else nil,
				-- The server clears `OverchargeUntil` when the burst ends, so this re-renders then.
				overchargeActive = hasOvercharge and overchargeUntil > 0,
				overchargeKey = keycaps.overcharge,
				kick = styleKick,
				topOffset = topOffset,
				compact = metrics.compact,
			})
			else nil,
		Sector = React.createElement(SectorHeader.SectorHeader, {
			topOffset = topOffset,
			compact = metrics.compact,
			text = sectorText,
			protocols = SectorHeader.protocolsLabel(room, metrics.compact),
			accent = sectorAccent,
		}),
		BossBar = if boss
			then React.createElement(BossHealthBar.BossHealthBar, {
				name = boss.name,
				health = boss.health,
				maxHealth = boss.maxHealth,
				phase = boss.phase,
				compact = metrics.compact,
				width = bossWidth,
				bottomOffset = urgentBottom,
			})
			else nil,
		Urgent = React.createElement(UrgentOverlays, {
			width = urgentWidth,
			bottomOffset = urgentOffset,
			compact = metrics.compact,
			downed = downed and room.WipeReviveActive ~= true,
			reviveProgress = reviveProgress,
			chargingHeavy = chargingHeavy,
			heavyCharge = heavyCharge,
			heavyChargeSeconds = heavyChargeSeconds,
			grabbed = grabbed,
			grabProgress = grabProgress,
			grabGoal = grabGoal,
			stunRemaining = stunRemaining,
		}),
		ActionArc = React.createElement(HazardArc, {
			touch = metrics.touch,
			jumpClear = jumpClear,
			grabbed = grabbed,
			grabProgress = grabProgress,
			grabGoal = grabGoal,
			chargingHeavy = chargingHeavy,
			blocking = blocking,
			heavyCharge = heavyCharge,
			heavyChargeSeconds = heavyChargeSeconds,
			dashCharge = dashCharge,
			dashSubLabel = dashSubLabel,
			blockCharge = blockCharge,
			activeSlot = activeSlot,
			slotAbility = slotAbility,
			slotLevel = slotLevel,
			slotTimers = slotTimers,
			keycaps = keycaps,
			overchargeReady = hasOvercharge and overchargeMeter >= 1 and overchargeUntil <= 0,
		}),
		ControlsChip = if not metrics.touch and props.onOpenControls
			then React.createElement("TextButton", {
				Name = "ControlsShortcut",
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, ui.MARGIN, 1, -ui.MARGIN),
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = ui.OBSIDIAN,
				BackgroundTransparency = 0.12,
				BorderSizePixel = 0,
				Font = ui.MONO_FONT,
				TextSize = 11,
				TextColor3 = ui.GOLD_OLD,
				Text = `CONTROLES [{keycaps.controlsMenu}]  ·  {schemeDef.shortLabel}`,
				[React.Event.Activated] = props.onOpenControls,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
				Pad = React.createElement(ui.Pad, { left = 9, right = 9 }),
			})
			else nil,
	})
end

local screen = {}

function screen.start(deps: { onOpenControls: (() -> ())? }?)
	-- Yields until the server has built the room; the HUD has nothing to show before that.
	local world = workspace:WaitForChild("World")
	local onOpenControls = if deps then deps.onOpenControls else nil
	local mounted = UI.mount("CombatHud", function()
		return React.createElement(CombatHud, { world = world, onOpenControls = onOpenControls })
	end)
	return mounted
end

return screen
