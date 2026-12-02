--!strict
--[[
	What more than one CombatHud zone uses: cooldown maths over replicated ready-at times, the
	health palette, the binding maps that turn a 0..1 binding into a fill or a visibility, and the
	charge/remaining binding pair a countdown is drawn from.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

export type TimerBinding = {
	charge: any,
	setCharge: (number) -> (),
	remain: any,
	setRemain: (number) -> (),
}

local Common = {}

-- 0 just used, 1 ready, from a ready-at time in server seconds and the cooldown's length.
function Common.charge(readyAt: any, cooldown: number, now: number): number
	if type(readyAt) ~= "number" or cooldown <= 0 then
		return 1
	end
	return math.clamp(1 - (readyAt - now) / cooldown, 0, 1)
end

function Common.remainingSeconds(readyAt: any, now: number): number
	if type(readyAt) ~= "number" then
		return 0
	end
	return math.max(readyAt - now, 0)
end

function Common.healthColor(ratio: number): Color3
	if ratio <= 0.25 then
		return ui.STRIKE
	end
	if ratio <= 0.5 then
		return ui.HAZARD
	end
	return ui.VITAL
end

function Common.fillOf(binding: any): any
	return binding:map(function(value: number)
		return UDim2.fromScale(math.clamp(value, 0, 1), 1)
	end)
end

function Common.activeOf(binding: any): any
	return binding:map(function(value: number)
		return value > 0
	end)
end

-- Two bindings, so it is two hooks: call it a fixed number of times, never from a loop whose
-- length can change between renders.
function Common.useTimerBinding(initialCharge: number): TimerBinding
	local chargeValue, setCharge = React.useBinding(initialCharge)
	local remain, setRemain = React.useBinding(0)
	return {
		charge = chargeValue,
		setCharge = setCharge,
		remain = remain,
		setRemain = setRemain,
	}
end

return Common
