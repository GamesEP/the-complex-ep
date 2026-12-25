--!strict
--[[
	Timed conditions on an enemy that are not a stun: a movement slow (perfect dodge CD-05, Escarcha
	CD-09, Sello de Escarcha) and poison (Peste CD-09, Guadaña de Peste), with the per-step poison
	tick. Poison damage goes through `api.damage` with `noStagger`, so it takes health without
	flinching or wearing armour, and in the name of whoever cast it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Abilities = require(Shared.features.combat.Abilities)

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

-- The slow of a zone the enemy is standing in, refreshed while it stays (`Abilities.holdSlow`).
function Conditions.holdSlow(enemy: Enemy, factor: number, untilAt: number)
	if enemy.dead then
		return
	end
	enemy.slowFactor, enemy.slowUntil = Abilities.holdSlow(enemy.slowFactor, enemy.slowUntil, factor, untilAt, now())
end

-- Poisons an enemy (CD-09): `dps` until `untilAt`; a stronger or longer poison refreshes it. The
-- ticks are credited to `by`, the caster of the strongest one running.
function Conditions.poison(enemy: Enemy, dps: number, untilAt: number, by: Player?)
	if enemy.dead or dps <= 0 then
		return
	end
	local t = now()
	local active = t < enemy.poisonUntil
	if Abilities.poisonTakesOver(enemy.poisonDps, enemy.poisonUntil, dps, t) then
		enemy.poisonBy = by
	end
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
		enemy.poisonBy = nil
		return
	end
	enemy.poisonNextTickAt = t + Config.INFUSION_POISON_TICK
	-- Whoever left the game is nobody: a kill credited to them would reach state already forgotten.
	local by = enemy.poisonBy
	ctx.api.damage(enemy, enemy.poisonDps * Config.INFUSION_POISON_TICK, {
		noStagger = true,
		by = if by and by.Parent then by else nil,
	})
end

return Conditions
