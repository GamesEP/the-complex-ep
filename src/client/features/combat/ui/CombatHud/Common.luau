--!strict
--[[
	What more than one CombatHud zone uses: cooldown maths over replicated ready-at times, the
	health palette, what a binding of a charge says, and the charge/remaining pair a countdown is
	drawn from.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage:WaitForChild("Shared").core.Text)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

export type TimerBinding = {
	charge: any,
	setCharge: (number) -> (),
	remain: any,
	setRemain: (number) -> (),
	-- Read from the two above, and made once with them: a binding made by a render is a new prop, and
	-- would render again everything it is given to.
	isFilling: any,
	isCounting: any,
	words: any,
}

-- A charge this full is ready.
local READY = 0.995
-- A countdown this short is over.
local OVER = 0.05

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

-- `rest` is the colour of whoever it is while there is no danger.
function Common.healthColor(ratio: number, rest: Color3): Color3
	if ratio <= 0.25 then
		return Theme.DANGER
	end
	if ratio <= 0.5 then
		return Theme.FOCUS
	end
	return rest
end

-- Whether a cooldown's charge is still filling.
function Common.coolingOf(binding: any): any
	return binding:map(function(value: number)
		return value < READY
	end)
end

-- The same as `coolingOf`, for a render to call.
function Common.useCooling(binding: any): any
	return React.useMemo(function()
		return Common.coolingOf(binding)
	end, { binding })
end

-- Three hooks: call it a fixed number of times, never from a loop whose length can change between
-- renders. `format` says the seconds, and is always the same function.
function Common.useTimerBinding(initialCharge: number, format: (number) -> string): TimerBinding
	local chargeValue, setCharge = React.useBinding(initialCharge)
	local remain, setRemain = React.useBinding(0)
	return React.useMemo(function(): TimerBinding
		return {
			charge = chargeValue,
			setCharge = setCharge,
			remain = remain,
			setRemain = setRemain,
			isFilling = Common.coolingOf(chargeValue),
			isCounting = remain:map(function(seconds: number)
				return seconds > OVER
			end),
			words = remain:map(format),
		}
	end, { chargeValue, remain })
end

-- The seconds over an actuator: none when it is over, and no decimals where there is no room for them.
function Common.abilitySeconds(value: number): string
	if value <= OVER then
		return ""
	elseif value >= 10 then
		return string.format("%.0f", math.ceil(value))
	end
	return Text.number(value, 1)
end

function Common.buffSeconds(value: number): string
	return Text.number(value, 1)
end

return Common
