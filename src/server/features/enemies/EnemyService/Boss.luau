--!strict
--[[
	The boss bar and the multi-phase boss transition. The boss's own moves are in `BossActions`;
	clearing their lingering effects is `Common.clearBossEffects`, since an interrupt on any enemy
	runs it. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local Boss = {}

-- The burst a phase shift erupts in: horizontal and vertical radius of the oval.
local SHIFT_BURST_RADIUS = 16
local SHIFT_BURST_HEIGHT = 8

local ctx: Types.Context = nil :: any

function Boss.init(context: Types.Context)
	ctx = context
end

-- Mirrors the one live boss onto the world's attributes for `BossBar`, or blanks them.
function Boss.syncBossHud(enemy: Enemy?)
	local worldRef = ctx.worldRef
	if not worldRef then
		return
	end
	if enemy and not enemy.dead and enemy.spec.isBoss == true then
		worldRef:SetAttribute(Attr.World.BossName, enemy.spec.kind)
		worldRef:SetAttribute(Attr.World.BossHealth, math.max(enemy.health, 0))
		worldRef:SetAttribute(Attr.World.BossMaxHealth, enemy.spec.health)
		worldRef:SetAttribute(Attr.World.BossPhase, enemy.state.bossPhase)
	else
		worldRef:SetAttribute(Attr.World.BossName, "")
		worldRef:SetAttribute(Attr.World.BossHealth, 0)
		worldRef:SetAttribute(Attr.World.BossMaxHealth, 0)
		worldRef:SetAttribute(Attr.World.BossPhase, 0)
	end
end

function Boss.tryTriggerPhaseShift(enemy: Enemy, t: number): boolean
	local nextPhase = enemy.spec.phases[enemy.state.bossPhase + 1]
	if
		not nextPhase
		or not nextPhase.hpThreshold
		or enemy.state.stage == "bossPhaseShift"
		or enemy.health / math.max(enemy.spec.health, 1) > nextPhase.hpThreshold
	then
		return false
	end
	-- Sequential burst-damage guard: a single massive hit must never kill a boss through an
	-- untriggered phase shift or skip straight over an intermediate phase threshold.
	local followingPhase = enemy.spec.phases[enemy.state.bossPhase + 2]
	local floorHp = if followingPhase and followingPhase.hpThreshold
		then math.floor(enemy.spec.health * followingPhase.hpThreshold) + 1
		else 1
	if enemy.health < floorHp then
		enemy.health = floorHp
		enemy.model:SetAttribute(Attr.Enemy.Health, enemy.health)
		enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
	end
	local nextState, shifted = Brain.triggerPhaseShift(enemy.state, nextPhase.phaseIndex, nextPhase.shiftDuration, t)
	if not shifted then
		return false
	end
	Common.clearActionState(enemy, { clearRush = true, clearPhantom = true, clearBoss = true })
	Common.settleOnGround(enemy)
	enemy.state = nextState
	Common.setTelegraph(enemy, true, nextPhase.telegraphColor)
	Common.syncPhase(enemy, t)
	Common.burst(enemy.body.Position, SHIFT_BURST_RADIUS, nextPhase.burstColor, SHIFT_BURST_HEIGHT)
	Remotes.EnemyAnim:FireAllClients("bossPhaseShift", enemy.body.Position, nextPhase.phaseIndex, nextPhase.burstColor)
	Remotes.CombatSfx:FireAllClients(nextPhase.sfx, enemy.body.Position)
	return true
end

return Boss
