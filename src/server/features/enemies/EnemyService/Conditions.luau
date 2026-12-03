--!strict
--[[
	Timed conditions on an enemy that are not a stun: a movement slow (perfect dodge CD-05, Escarcha
	CD-09) and poison (Peste CD-09), with the per-step poison tick. Poison damage goes through
	`api.damage` with `noStagger`, so it takes health without flinching or wearing armour.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local now = Common.now

local Conditions = {}

local ctx: Types.Context = nil :: any

function Conditions.init(context: Types.Context)
	ctx = context
end

-- Runs an enemy's movement at `factor` of real time until `untilAt`; overlapping slows keep the
-- deeper factor and the later end (perfect dodge, CD-05).
function Conditions.slow(enemy: Enemy, factor: number, untilAt: number)
	if enemy.dead then
		return
	end
	local t = now()
	local active = t < enemy.slowUntil
	enemy.slowFactor = if active then math.min(enemy.slowFactor, factor) else factor
	enemy.slowUntil = math.max(enemy.slowUntil, untilAt)
end

-- Poisons an enemy (CD-09): `dps` until `untilAt`; a stronger or longer poison refreshes it.
function Conditions.poison(enemy: Enemy, dps: number, untilAt: number)
	if enemy.dead or dps <= 0 then
		return
	end
	local t = now()
	local active = t < enemy.poisonUntil
	enemy.poisonDps = if active then math.max(enemy.poisonDps, dps) else dps
	enemy.poisonUntil = math.max(enemy.poisonUntil, untilAt)
	if not active then
		enemy.poisonNextTickAt = t + Config.INFUSION_POISON_TICK
	end
end

function Conditions.isSlowed(enemy: Enemy): boolean
	return not enemy.dead and now() < enemy.slowUntil and enemy.slowFactor < 1
end

-- One poison tick when due. Damage over time takes health only: no stagger, no armour.
function Conditions.stepPoison(enemy: Enemy, t: number)
	if enemy.poisonUntil <= 0 or t < enemy.poisonNextTickAt then
		return
	end
	if t >= enemy.poisonUntil + Config.INFUSION_POISON_TICK then
		enemy.poisonUntil = 0
		return
	end
	enemy.poisonNextTickAt = t + Config.INFUSION_POISON_TICK
	ctx.api.damage(enemy, enemy.poisonDps * Config.INFUSION_POISON_TICK, { noStagger = true })
end

return Conditions
