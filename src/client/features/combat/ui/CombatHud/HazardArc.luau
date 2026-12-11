--!strict
--[[
	Bottom-right Hazard Arc: machined circular actuators for Attack, Dash, Block and the three
	drafted ability slots (docs/abilities.md). Read-only plus click-to-select on PC/console; one-tap
	interactive buttons wrapped around Roblox's jump button on touch. An empty slot has no actuator.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local AbilityStore = require(script.Parent.Parent.Parent.stores.AbilityStore)
local CombatInput = require(script.Parent.Parent.Parent.CombatInput)
local AbilityEmblems = require(script.Parent.Parent.AbilityEmblems)

type AbilitySlotSpec = {
	slot: number,
	name: string,
	defaultKind: string,
	fallbackColor: Color3,
	touchAction: () -> (),
	desktopPos: UDim2,
	touchPos: (number) -> UDim2,
}

-- Touch keeps its own tighter margin so the arc can hug the jump button; the floor on `clear`
-- stops the arc collapsing into the corner when the jump button reports a tiny footprint.
local TOUCH_ARC_MARGIN = 12
-- CD-08: the Sobrecarga touch button sits above slot 3 and exists only while the meter is full.
local OVERCHARGE_COLOR = Color3.fromRGB(90, 190, 255)
local OVERCHARGE_TOUCH_LIFT = 160
local MIN_TOUCH_CLEAR = 90

local ABILITY_SLOT_SPECS: { AbilitySlotSpec } = {
	{
		slot = 1,
		name = "SpinAbility",
		defaultKind = "spin",
		fallbackColor = ui.ABILITY_1,
		touchAction = CombatInput.spin,
		desktopPos = UDim2.new(1, -124, 1, -76),
		touchPos = function(clear: number)
			return UDim2.new(1, -(clear + 26), 1, -74)
		end,
	},
	{
		slot = 2,
		name = "StingerAbility",
		defaultKind = "stinger",
		fallbackColor = ui.BUFF_DAMAGE,
		touchAction = CombatInput.stinger,
		desktopPos = UDim2.new(1, -72, 1, -116),
		touchPos = function(clear: number)
			return UDim2.new(1, -(clear - 30), 1, -(clear + 14))
		end,
	},
	{
		slot = 3,
		name = "OverDriveAbility",
		defaultKind = "overdrive",
		fallbackColor = ui.ABILITY_3,
		touchAction = CombatInput.overDrive,
		desktopPos = UDim2.new(1, -10, 1, -92),
		touchPos = function(clear: number)
			return UDim2.new(1, -10, 1, -(clear + 90))
		end,
	},
}

local function abilityTimer(binding)
	return binding:map(function(secs: number)
		if secs <= 0.05 then
			return ""
		end
		if secs >= 10 then
			return string.format("%.0f", math.ceil(secs))
		end
		return string.format("%.1f", secs)
	end)
end

local function abilityEmblemColor(chargeBinding)
	return chargeBinding:map(function(v: number)
		return if v >= 0.995 then AbilityEmblems.ICON_READY else AbilityEmblems.ICON_COOLDOWN
	end)
end

-- One drafted slot's actuator, or nil for an empty slot. A plain element builder, not a
-- component: it adds no layer to the tree and calls no hook.
local function abilityActuator(spec: AbilitySlotSpec, props: any, touch: boolean, clear: number, skillSize: number): any
	local slot = spec.slot
	local abilityId = props.slotAbility[slot]
	if not abilityId then
		return nil
	end
	local ability = Config.ABILITIES[abilityId]
	local color = if ability and ability.color then ability.color else spec.fallbackColor
	local timer = props.slotTimers[slot]
	local selected = props.activeSlot == slot
	local level = props.slotLevel[slot]
	local keycaps = props.keycaps
	local directKey = if keycaps
			and keycaps.directSlotCast
			and keycaps.slotCastKeys
		then keycaps.slotCastKeys[slot]
		else nil
	local castKey = if keycaps then keycaps.ability else "E"
	local keycap = if directKey
		then (if level >= 2 then `{directKey}·N{level}` else directKey)
		elseif level >= 2 then (if selected then `{slot}·{castKey}·N{level}` else `{slot}·N{level}`)
		else (if selected then `{slot}·{castKey}` else `{slot}`)

	return React.createElement(ui.Actuator, {
		name = spec.name,
		size = skillSize,
		position = if touch then spec.touchPos(clear) else spec.desktopPos,
		ringColor = color,
		fillColor = color,
		fill = timer.charge,
		selected = selected,
		emblem = AbilityEmblems.build(abilityId or spec.defaultKind, skillSize, abilityEmblemColor(timer.charge)),
		subLabel = abilityTimer(timer.remain),
		subTextSize = if touch then 17 else 16,
		subColor = ui.TEXT,
		keycap = keycap,
		hideKeycap = touch,
		interactive = true,
		onPress = if touch
			then spec.touchAction
			else function()
				AbilityStore.select(slot)
			end,
	})
end

local function HazardArc(props: any)
	-- Bottom-right radial arc geometry: on touch devices the 6 actuators wrap cleanly around
	-- Roblox's built-in bottom-right jump button using real-pixel-compensated `Layout.jumpClearance()`
	-- so jump is never obscured at any UIScale; on PC/console they fan tightly in the corner.
	local touch = props.touch
	local arcMargin = if touch then TOUCH_ARC_MARGIN else ui.MARGIN
	local clear = if touch then math.max(props.jumpClear - arcMargin, MIN_TOUCH_CLEAR) else 0
	local atkSize = if touch then 74 else 64
	local moveSize = if touch then 60 else 46
	local skillSize = if touch then 60 else 52

	local atkPos = if touch then UDim2.new(1, 0, 1, -(clear + 6)) else UDim2.new(1, -4, 1, -4)
	local dashPos = if touch then UDim2.new(1, -(clear + 6), 1, -4) else UDim2.new(1, -82, 1, -6)
	local blockPos = if touch then UDim2.new(1, -(clear + 74), 1, -12) else UDim2.new(1, -138, 1, -20)

	local atkKeycap = if props.keycaps then props.keycaps.attack else "LMB"
	local dashKeycap = if props.keycaps then props.keycaps.dash else "SH"
	local blockKeycap = if props.keycaps then props.keycaps.block else "RMB"

	local children: { [string]: any } = {
		Attack = React.createElement(ui.Actuator, {
			name = "Attack",
			size = atkSize,
			position = atkPos,
			ringColor = if props.grabbed then ui.GRAB elseif props.chargingHeavy then ui.HEAVY else ui.STRIKE,
			fillColor = if props.grabbed then ui.GRAB else ui.HEAVY,
			fill = if props.chargingHeavy then props.heavyCharge else nil,
			fillTransparency = 0.55,
			label = if props.grabbed then "SOLTAR" else "ATK",
			subLabel = if props.grabbed
				then `{props.grabProgress}/{props.grabGoal}`
				elseif props.chargingHeavy then "CARGA"
				elseif not touch then string.format(
					"HOLD %.1fs",
					props.heavyChargeSeconds or Config.HEAVY_CHARGE_SECONDS
				)
				else nil,
			subColor = if props.grabbed then ui.GRAB elseif props.chargingHeavy then ui.HEAVY else ui.MUTED,
			keycap = atkKeycap,
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.beginAttack,
			onRelease = CombatInput.endAttack,
		}),
		Dash = React.createElement(ui.Actuator, {
			name = "Dash",
			size = moveSize,
			position = dashPos,
			ringColor = ui.KINETIC,
			fill = props.dashCharge,
			label = "DSH",
			subLabel = props.dashSubLabel,
			keycap = dashKeycap,
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.dash,
		}),
		Block = React.createElement(ui.Actuator, {
			name = "Block",
			size = moveSize,
			position = blockPos,
			ringColor = if props.blocking then ui.HAZARD else ui.GUARD,
			fill = props.blockCharge,
			fillColor = if props.blocking then ui.HAZARD else ui.GUARD,
			fillTransparency = if props.blocking then 0.52 else 0.78,
			label = "BLK",
			subLabel = if props.blocking then "GUARD" else "PARRY",
			subColor = if props.blocking then ui.HAZARD else ui.MUTED,
			keycap = blockKeycap,
			hideKeycap = touch,
			interactive = touch,
			onPress = CombatInput.beginBlock,
			onRelease = CombatInput.endBlock,
		}),
	}

	if touch and props.overchargeReady then
		children.Overcharge = React.createElement(ui.Actuator, {
			name = "Overcharge",
			size = skillSize,
			position = UDim2.new(1, -10, 1, -(clear + OVERCHARGE_TOUCH_LIFT)),
			ringColor = OVERCHARGE_COLOR,
			fill = 1,
			fillColor = OVERCHARGE_COLOR,
			label = "SOB",
			hideKeycap = true,
			interactive = true,
			onPress = CombatInput.overcharge,
		})
	end

	-- 3 switchable active ability actuators driven by the player's drafted run slots.
	for _, spec in ipairs(ABILITY_SLOT_SPECS) do
		local actuator = abilityActuator(spec, props, touch, clear, skillSize)
		if actuator then
			children[spec.name] = actuator
		end
	end

	return React.createElement("Frame", {
		Name = "ActionArc",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -arcMargin, 1, -arcMargin),
		Size = UDim2.fromOffset(if touch then clear + 145 else 220, if touch then clear + 165 else 188),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, children)
end

return HazardArc
