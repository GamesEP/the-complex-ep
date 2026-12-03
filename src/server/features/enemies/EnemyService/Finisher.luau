--!strict
--[[
	Which enemies can take a Golpe de Gracia right now (plans/gdd/systems.md "Combate", roadmap
	CD-07). Applies `shared/features/combat/CoupDeGrace` to the enemy's live state each step and
	publishes the answer as `Attr.Enemy.Finishable` for the client's glow; CombatService asks
	`EnemyService.isFinishable` when a heavy attack lands, which re-reads the live state.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local CoupDeGrace = require(Shared.features.combat.CoupDeGrace)

local Elite = require(script.Parent.Elite)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local Finisher = {}

function Finisher.isFinishable(enemy: Enemy, t: number): boolean
	if enemy.dead then
		return false
	end
	return CoupDeGrace.isFinishable({
		isBoss = enemy.spec.isBoss == true,
		health = enemy.health,
		maxHealth = enemy.spec.health,
		-- Stacks outlive their daze on the record; only live ones count.
		dazeStacks = if t < enemy.dazeUntil then enemy.staggerStacks else 0,
		armored = Elite.isArmored(enemy),
	})
end

-- Writes the attribute only when the answer changes.
function Finisher.step(enemy: Enemy, t: number)
	local finishable = Finisher.isFinishable(enemy, t)
	if finishable ~= enemy.finishable then
		enemy.finishable = finishable
		enemy.model:SetAttribute(Attr.Enemy.Finishable, finishable)
	end
end

return Finisher
