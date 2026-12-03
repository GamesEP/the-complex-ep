--!strict
--[[
	Pure rule for the Golpe de Gracia (plans/gdd/systems.md "Combate", roadmap CD-07): whether an
	enemy can be finished right now. The server decides with it and publishes the answer as the
	enemy's `Finishable` attribute, which is all the client draws the glow from.
]]

local Config = require(script.Parent.Parent.Parent.core.Config)

local CoupDeGrace = {}

export type Target = {
	isBoss: boolean,
	health: number,
	maxHealth: number,
	-- Daze stacks that are still live (expired stacks count as zero).
	dazeStacks: number,
	-- An elite's armour is still up.
	armored: boolean,
}

function CoupDeGrace.isFinishable(target: Target): boolean
	if target.isBoss or target.armored or target.health <= 0 or target.maxHealth <= 0 then
		return false
	end
	return target.dazeStacks >= Config.COUP_DAZE_STACKS
		or target.health / target.maxHealth <= Config.COUP_HEALTH_FRACTION
end

function CoupDeGrace.selfTest()
	local base: Target = { isBoss = false, health = 30, maxHealth = 30, dazeStacks = 0, armored = false }
	assert(not CoupDeGrace.isFinishable(base), "a fresh enemy cannot be finished")
	local dazed = table.clone(base)
	dazed.dazeStacks = Config.COUP_DAZE_STACKS
	assert(CoupDeGrace.isFinishable(dazed), "a fully dazed enemy can")
	local low = table.clone(base)
	low.health = 30 * Config.COUP_HEALTH_FRACTION
	assert(CoupDeGrace.isFinishable(low), "an enemy at the health threshold can")
	local boss = table.clone(low)
	boss.isBoss = true
	assert(not CoupDeGrace.isFinishable(boss), "a boss never can")
	local armored = table.clone(dazed)
	armored.armored = true
	assert(not CoupDeGrace.isFinishable(armored), "an armoured elite cannot until the armour breaks")
	local dead = table.clone(low)
	dead.health = 0
	assert(not CoupDeGrace.isFinishable(dead), "a dead enemy cannot")
end

return CoupDeGrace
