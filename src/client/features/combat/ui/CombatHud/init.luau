--!strict
--[[
	The fight's HUD (docs/ui-design-system.md, "HUD zones"; ui-mockups/design/combat-hud.html):
	- Top-left: the player's health, the squad's, the passives, and the timed buffs and debuffs.
	- Top-center: where the run is. Enemy telegraphs are marks over the enemies, never here.
	- Top-right: the style letter and the settings button.
	- Bottom-center: what has to be answered now, over the boss's bar.
	- Bottom-right: the actuators (`HazardArc`).

	Everything it shows is replicated state the server owns — health and cooldowns as attributes
	on the player, the wave as attributes on the World folder — plus client-owned active slot
	selection from `AbilityStore`. Values that move every frame are bindings, never state
	(docs/ui-architecture.md).

	This module is the root component and the mount; each zone is a child module. Every hook the
	HUD calls is called from `CombatHud` below, in a fixed order — the zone modules are hook-free
	apart from the custom hooks the root calls (`Common.useTimerBinding`, `Common.useCooling`,
	`SquadVitals.useSquadVitals`) and the strip of buffs, what gives way to it and the stun, which render
	alone as one starts or ends.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Blessings = require(Shared.features.monetization.Blessings)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local Prompts = require(Shared.features.controls.Prompts)
local StyleRankRule = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local SettingsButton = require(Client.ui.SettingsButton)
local TouchArc = require(Client.ui.TouchArc)
local hooks = require(Client.ui.hooks)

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

local Theme = Kit.Theme

-- The plates of the bottom-center stack, on a wide and on a compact screen.
local URGENT_WIDTH = { wide = 360, compact = 320 }
local BOSS_WIDTH = { wide = 520, compact = 320 }
-- How long the style letter's climb kick lasts.
local STYLE_KICK_SECONDS = 0.35
local SMOKE_BLIND_INDEX: number? = nil
for idx, spec in ipairs(Buffs.SPECS) do
	if spec.attribute == Attr.Player.SmokeBlindUntil then
		SMOKE_BLIND_INDEX = idx
		break
	end
end

-- What a smoke bomb leaves of the screen, under everything else here.
local function smokeVeil(charge: any): any
	return React.createElement("Frame", {
		Name = "SmokeBlindVeil",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.SMOKE,
		BackgroundTransparency = charge:map(function(value: number)
			return 1 - math.clamp(value, 0, 1) * Theme.OPACITY.SMOKE
		end),
		Visible = charge:map(function(value: number)
			return value > 0.01
		end),
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 0,
	})
end

local function CombatHud(props: any): any
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local input = Scaled.useInput()
	local takenActions = hooks.useAtom(props.takenActions)
	local isTouchHidden = hooks.useAtom(Kit.isTouchHidden)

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
	local room = hooks.useAttributes(props.world, ROOM_ATTRIBUTES)
	local squadMates = SquadVitals.useSquadVitals(player)
	local activeSlot = hooks.useAtom(AbilityStore.slot)
	local hasDoubleJump = hooks.useAttribute(player, Attr.Player.HasDoubleJump) == true
	local hasDoubleDash = hooks.useAttribute(player, Attr.Player.HasDoubleDash) == true
	local hasDashBoost = hooks.useAttribute(player, Attr.Player.HasDashBoost) == true
	local hasSwiftDash = hooks.useAttribute(player, Attr.Player.HasSwiftDash) == true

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
	local dashIsCooling = Common.useCooling(dashCharge)
	local dashSeconds, setDashSeconds = React.useBinding("")
	local dashCharges, setDashCharges = React.useBinding("")
	local blockCharge, setBlockCharge = React.useBinding(1)
	local slotTimers = {
		Common.useTimerBinding(1, Common.abilitySeconds),
		Common.useTimerBinding(1, Common.abilitySeconds),
		Common.useTimerBinding(1, Common.abilitySeconds),
	}
	-- Fixed length driven by `Buffs.SPECS` (module-level constant) so adding a buff/debuff chip
	-- never drifts out of sync with the hook count.
	local buffTimers: { Common.TimerBinding } = {}
	for _ = 1, #Buffs.SPECS do
		table.insert(buffTimers, Common.useTimerBinding(0, Common.buffSeconds))
	end
	local heavyCharge, setHeavyCharge = React.useBinding(0)
	local stunRemaining, setStunRemaining = React.useBinding(0)

	local sinks: Clock.Sinks = {
		setDashCharge = setDashCharge,
		setDashSeconds = setDashSeconds,
		setDashCharges = setDashCharges,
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

	local margin = if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	local top = Layout.inset() + margin
	local isPortrait = metrics.compact and metrics.room.X < metrics.room.Y
	local settingsSize = SettingsButton.size(metrics.touch)
	local shownHealth = if downed then 0 else health
	local healthShare = math.clamp(shownHealth / math.max(maxHealth, 1), 0, 1)

	local vitalsWidth = Theme.vitalsWidth(metrics.compact, metrics.room.X)
	local badgeWidth = StyleBadge.width(isPortrait)
	-- Where the platform has no image for a gamepad's button the prompt is its name, longer than what it is on.
	local settingsGap = if input.mode == "gamepad" then Theme.SPACE.XXL + Theme.SPACE.S else Theme.SPACE.S
	local badgeRight = margin + settingsSize + settingsGap
	local form: SectorHeader.Form = if isPortrait then "portrait" elseif metrics.compact then "compact" else "wide"
	local sectorText, sectorTone = SectorHeader.roomLabel(room, form)
	local sectorLeft = margin + vitalsWidth + Theme.SPACE.S

	local jumpClear = if metrics.touch then Layout.jumpClearance() else 0
	-- Held upright, the arc takes the middle of the bottom too: the plates go over it.
	local bottom = if isPortrait and metrics.touch
		then Theme.SPACE.L - TouchArc.rects(Vector2.zero, jumpClear).Slot2.Min.Y
		else margin
	local isArcHidden = metrics.touch and isTouchHidden
	local plateRoom = metrics.room.X - 2 * margin
	local size = if metrics.compact then "compact" else "wide"
	local boss = BossHealthBar.read(room)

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
		SmokeVeil = if smokeBlindTimer then smokeVeil(smokeBlindTimer.charge) else nil,
		Vitals = React.createElement(VitalsPanel, {
			position = UDim2.fromOffset(margin, top),
			width = vitalsWidth,
			maxHeight = metrics.room.Y - Layout.band() - top,
			health = shownHealth,
			maxHealth = maxHealth,
			healthShare = healthShare,
			healthTone = Common.healthColor(healthShare, Theme.VITAL),
			squadMates = squadMates,
			labelLine = Kit.textLine("LABEL", metrics),
			bodyLine = Kit.textLine("BODY", metrics),
			blessings = Blessings.credits(room),
			passives = {
				doubleJump = hasDoubleJump,
				doubleDash = hasDoubleDash,
				dashBoost = hasDashBoost,
				swiftDash = hasSwiftDash,
			},
			buffTimers = buffTimers,
			isSmall = metrics.compact or metrics.touch,
		}),
		Style = if inRun
			then React.createElement(StyleBadge.StyleBadge, {
				rank = styleRank,
				meter = styleMeter,
				squadRank = squadRank,
				kick = styleKick,
				position = UDim2.new(1, -badgeRight, 0, top),
				isPortrait = isPortrait,
				letterLine = Kit.textLine("HERO", metrics),
				squadLine = Kit.textLine("LABEL", metrics),
			})
			else nil,
		Sector = React.createElement(SectorHeader.SectorHeader, {
			top = top,
			text = sectorText,
			tone = sectorTone,
			protocols = SectorHeader.protocolsLabel(room, form),
			slot = if isPortrait
				then {
					left = sectorLeft,
					width = metrics.room.X - sectorLeft - badgeRight - badgeWidth - Theme.SPACE.S,
				}
				else nil,
		}),
		BottomCenter = React.createElement(UrgentOverlays, {
			width = math.min(URGENT_WIDTH[size], plateRoom),
			bottom = bottom,
			downed = downed and room.WipeReviveActive ~= true,
			reviveProgress = reviveProgress,
			chargingHeavy = chargingHeavy,
			heavyCharge = heavyCharge,
			heavyChargeSeconds = heavyChargeSeconds,
			grabbed = grabbed,
			grabProgress = grabProgress,
			grabGoal = grabGoal,
			stunRemaining = stunRemaining,
			boss = if boss
				then React.createElement(BossHealthBar.BossHealthBar, {
					boss = boss,
					width = math.min(BOSS_WIDTH[size], plateRoom),
					isCompact = metrics.compact,
					layoutOrder = 5,
				})
				else nil,
		}),
		-- Put away with Roblox's touch controls, under a dialog that covers both. A readout stays.
		Actuators = if isArcHidden
			then nil
			else React.createElement(HazardArc.HazardArc, {
				isTouch = metrics.touch,
				margin = margin,
				jumpClear = jumpClear,
				grabbed = grabbed,
				grabProgress = grabProgress,
				grabGoal = grabGoal,
				chargingHeavy = chargingHeavy,
				blocking = blocking,
				heavyCharge = heavyCharge,
				dashCharge = dashCharge,
				dashIsCooling = dashIsCooling,
				dashSeconds = dashSeconds,
				dashCharges = dashCharges,
				blockCharge = blockCharge,
				activeSlot = activeSlot,
				slotAbility = slotAbility,
				slotLevel = slotLevel,
				slotTimers = slotTimers,
				input = input,
				taken = takenActions,
			}),
		-- In the corner, with the style plate moved in: any lower on the right is the upgrade cards'.
		Settings = if props.onOpenControls
			then React.createElement(SettingsButton.Button, {
				size = settingsSize,
				anchorPoint = Vector2.xAxis,
				position = UDim2.new(1, -margin, 0, top),
				onActivated = props.onOpenControls,
			})
			else nil,
	})
end

local screen = {}

type Dependencies = {
	onOpenControls: (() -> ())?,
	-- The actions whose inputs something over the HUD answers to first.
	takenActions: () -> { Prompts.Action },
}

function screen.start(deps: Dependencies)
	-- Yields until the server has built the room; the HUD has nothing to show before that.
	local world = workspace:WaitForChild("World")
	-- Roblox's own sits over the settings button and the style plate, and takes their clicks. Who is in
	-- the run is on the squad bars.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	local mounted = UI.mount("CombatHud", function()
		return React.createElement(CombatHud, {
			world = world,
			onOpenControls = deps.onOpenControls,
			takenActions = deps.takenActions,
		})
	end, { layer = "HUD" })
	return mounted
end

return screen
