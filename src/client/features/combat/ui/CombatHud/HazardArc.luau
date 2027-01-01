--!strict
--[[
	Bottom-right: the actuators for Attack, Dash, Block and the three drafted ability slots
	(docs/abilities.md), fanned in the corner with a pointer and wrapped round Roblox's jump button on
	touch. Only there are the first three pressed; a slot is clicked to select it, or cast by a finger.
	An empty slot has no actuator.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)
local TouchArc = require(Client.ui.TouchArc)

local AbilityStore = require(script.Parent.Parent.Parent.stores.AbilityStore)
local CombatInput = require(script.Parent.Parent.Parent.CombatInput)
local Common = require(script.Parent.Common)

local Theme = Kit.Theme

-- How far the right and the bottom edge of each one are from the corner.
type Place = { right: number, bottom: number }
type Places = { attack: Place, dash: Place, block: Place, slots: { Place } }

type Slot = { name: string, cast: () -> (), select: () -> () }

local function slotOf(index: number, name: string, cast: () -> ()): Slot
	return {
		name = name,
		cast = cast,
		select = function()
			AbilityStore.select(index)
		end,
	}
end

-- One handler per slot, whatever renders: the kit compares them by identity.
local SLOTS: { Slot } = {
	slotOf(1, "SpinAbility", CombatInput.spin),
	slotOf(2, "StingerAbility", CombatInput.stinger),
	slotOf(3, "OverDriveAbility", CombatInput.overDrive),
}

-- From the corner the margins leave.
local POINTER: Places = {
	attack = { right = 0, bottom = 0 },
	dash = { right = 72, bottom = 0 },
	block = { right = 128, bottom = 4 },
	slots = {
		{ right = 122, bottom = 62 },
		{ right = 64, bottom = 64 },
		{ right = 4, bottom = 76 },
	},
}

-- Layers: over the dash's ring and its emblem.
local OVER_ACTUATORS = 12

local HazardArc = {}

-- The touch ones are where `TouchArc` says, for what opens over them to keep off them.
local function touchPlaces(jumpClear: number): Places
	-- In a room of no size the corner is the origin.
	local rects = TouchArc.rects(Vector2.zero, jumpClear)
	local function place(name: string): Place
		local corner = rects[name].Max
		return { right = -corner.X, bottom = -corner.Y }
	end
	return {
		attack = place("Attack"),
		dash = place("Dash"),
		block = place("Block"),
		slots = { place("Slot1"), place("Slot2"), place("Slot3") },
	}
end

export type Props = {
	isTouch: boolean,
	margin: number,
	-- `Layout.jumpClearance()`.
	jumpClear: number,
	grabbed: boolean,
	grabProgress: number,
	grabGoal: number,
	chargingHeavy: boolean,
	blocking: boolean,
	-- Bindings: 0..1, and text for the dash's.
	heavyCharge: any,
	dashCharge: any,
	dashIsCooling: any,
	dashSeconds: any,
	dashCharges: any,
	blockCharge: any,
	activeSlot: number,
	slotAbility: { [number]: string? },
	slotLevel: { number },
	slotTimers: { Common.TimerBinding },
	input: any,
	-- The actions whose inputs something over the HUD answers to first.
	taken: { Prompts.Action },
}

type At = (place: Place) -> UDim2

local CORNER = Vector2.new(1, 1)

-- Plain element builders, not components: they add no layer to the tree and call no hook.
local function attack(props: Props, place: Place, at: At): any
	local isTouch = props.isTouch
	local tone, charge = Theme.DANGER, 1 :: any
	if props.grabbed then
		tone, charge = Theme.GRAB, props.grabProgress / math.max(props.grabGoal, 1)
	elseif props.chargingHeavy then
		tone, charge = Theme.EMBER, props.heavyCharge
	end
	return React.createElement(Kit.Actuator, {
		name = "Attack",
		anchorPoint = CORNER,
		position = at(place),
		icon = "attack",
		tone = tone,
		isMain = true,
		charge = charge,
		action = "attack",
		onPress = if isTouch then CombatInput.beginAttack else nil,
		onRelease = if isTouch then CombatInput.endAttack else nil,
	})
end

local function dash(props: Props, place: Place, at: At): any
	local mode, scheme = props.input.mode, props.input.scheme
	return React.createElement(Kit.Actuator, {
		name = "Dash",
		anchorPoint = CORNER,
		position = at(place),
		icon = "dash",
		tone = Theme.KINETIC,
		charge = props.dashCharge,
		isCooling = props.dashIsCooling,
		seconds = props.dashSeconds,
		prompt = Prompts.unless(Prompts.prompt("dash", mode, scheme), props.taken, mode, scheme),
		onPress = if props.isTouch then CombatInput.dash else nil,
	})
end

-- How many dashes there are: on the top of its ring, or just inside it on touch, where the first slot is
-- right over it.
local function dashCharges(props: Props, place: Place, at: At): any
	local isTouch = props.isTouch
	local size = Kit.actuatorSize(false, isTouch)
	local top = place.bottom + size - if isTouch then Theme.SPACE.XXS else 0
	return React.createElement(Kit.Text, {
		name = "DashCharges",
		role = "DATA",
		text = props.dashCharges,
		isOutlined = true,
		isFitted = true,
		alignment = Enum.TextXAlignment.Center,
		anchorPoint = Vector2.new(0.5, if isTouch then 0 else 0.5),
		position = at({ right = place.right + size / 2, bottom = top }),
	})
end

local function block(props: Props, place: Place, at: At): any
	local isTouch = props.isTouch
	return React.createElement(Kit.Actuator, {
		name = "Block",
		anchorPoint = CORNER,
		position = at(place),
		icon = "block",
		tone = Theme.GUARD,
		-- Never dimmed: it has no seconds to read over it.
		charge = props.blockCharge,
		isHeld = props.blocking,
		action = "block",
		onPress = if isTouch then CombatInput.beginBlock else nil,
		onRelease = if isTouch then CombatInput.endBlock else nil,
	})
end

local function ability(props: Props, slot: number, place: Place, at: At): any
	local id = props.slotAbility[slot]
	if not id then
		return nil
	end
	local mode, scheme = props.input.mode, props.input.scheme
	local def = Config.ABILITIES[id]
	local timer = props.slotTimers[slot]
	local level = props.slotLevel[slot]
	return React.createElement(Kit.Actuator, {
		name = SLOTS[slot].name,
		anchorPoint = CORNER,
		position = at(place),
		icon = id,
		tone = if def then def.color else Theme.FOCUS,
		charge = timer.charge,
		-- Dimmed under its seconds. One charged by a meter has none while it fills, and its level has to
		-- read; it has them while its burst runs.
		isCooling = if def and def.meterAttribute then timer.isCounting else timer.isFilling,
		seconds = timer.words,
		-- Only a gamepad casts "the selected one": a keyboard and a touch screen cast each slot outright.
		isSelected = mode == "gamepad" and props.activeSlot == slot,
		-- A phone's actuators have no room for it.
		pips = if level >= 2 and not props.isTouch then { count = level, total = Config.ABILITY_MAX_LEVEL } else nil,
		prompt = Prompts.unless(Prompts.slot(slot, props.activeSlot, mode, scheme), props.taken, mode, scheme),
		onPress = if props.isTouch then SLOTS[slot].cast else SLOTS[slot].select,
	})
end

function HazardArc.HazardArc(props: Props)
	local places = if props.isTouch then touchPlaces(props.jumpClear) else POINTER
	local margin = if props.isTouch then 0 else props.margin
	local function at(place: Place): UDim2
		return UDim2.new(1, -(margin + place.right), 1, -(margin + place.bottom))
	end
	local children: { [string]: any } = {
		Attack = attack(props, places.attack, at),
		Dash = dash(props, places.dash, at),
		DashCharges = React.createElement(Kit.Raise, { above = OVER_ACTUATORS }, {
			Words = dashCharges(props, places.dash, at),
		}),
		Block = block(props, places.block, at),
	}
	for slot, place in places.slots do
		children[SLOTS[slot].name] = ability(props, slot, place, at)
	end
	return React.createElement(React.Fragment, nil, children)
end

return HazardArc
