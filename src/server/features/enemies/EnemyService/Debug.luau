--!strict
--[[
	Admin debug hooks, reached only through DebugService: the AI mode switch, clearing the board,
	setting the boss's health, a passive training dummy, and forcing a special move. See
	docs/debug-tools.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Boss = require(script.Parent.Boss)
local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local Debug = {}

-- The dummy stands a little further in from the walls than an enemy must, clear of props by
-- this radius.
local DUMMY_EXTRA_WALL_MARGIN = 2
local DUMMY_CLEARANCE_RADIUS = 3.5
-- Forcing one named move puts every other move on this long a cooldown, so it is the one used.
local OTHER_MOVES_COOLDOWN = 10

local DEBUG_MOVE_ALIASES: { [string]: string } = {
	cone = "bossCone",
	leap = "bossLeap",
	nova = "bossNova",
}

local ctx: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any

function Debug.init(context: Types.Context)
	ctx = context
	enemies = context.enemies
end

function Debug.setAiMode(mode: "normal" | "noAttack" | "frozen"): (boolean, string?)
	ctx.debugAiMode = mode
	local worldRef = ctx.worldRef
	if worldRef then
		worldRef:SetAttribute(Attr.World.DebugAiMode, ctx.debugAiMode)
	end
	return true, `AI mode -> {mode}`
end

function Debug.killAll(): (boolean, string?)
	local count = ctx.api.count()
	ctx.api.clear()
	local worldRef = ctx.worldRef
	if worldRef then
		worldRef:SetAttribute(Attr.World.EnemiesLeft, 0)
	end
	return true, `Cleared {count} enemies`
end

function Debug.setBossHpPercent(percent: number): (boolean, string?)
	local clamped = math.clamp(percent, 0.01, 1)
	local t = Common.now()
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.spec.isBoss == true then
			enemy.health = math.max(1, math.floor(enemy.spec.health * clamped + 0.5))
			enemy.model:SetAttribute(Attr.Enemy.Health, enemy.health)
			enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
			Boss.tryTriggerPhaseShift(enemy, t)
			Boss.syncBossHud(enemy)
			return true, `Boss HP -> {math.floor(clamped * 100 + 0.5)}% ({enemy.health}/{enemy.spec.health})`
		end
	end
	return false, "no active boss"
end

function Debug.spawnDummy(position: Vector3): (boolean, string?)
	local clamped = Arena.clamp(position, Config.ROOM_SIZE, Common.WALL_MARGIN + DUMMY_EXTRA_WALL_MARGIN)
	local safePos = Arena.avoidObstacles(clamped, DUMMY_CLEARANCE_RADIUS, Common.activeObstacles())
	local dummy = ctx.api.spawn("melee", safePos, "normal", {
		weapon = "sword",
		passive = true,
		maxHealth = Config.DEBUG_DUMMY_HEALTH,
		isDummy = true,
	})
	if not dummy then
		return false, "failed to spawn dummy"
	end
	return true, "Spawned passive training dummy"
end

function Debug.forceSpecial(nearPos: Vector3, moveName: string?): (boolean, string?)
	local targetEnemy: Enemy? = nil
	local bestDist = math.huge
	local wantMove = moveName ~= nil and moveName ~= ""
	local resolvedMoveId = if wantMove and moveName then (DEBUG_MOVE_ALIASES[moveName] or moveName) else nil
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.passive ~= true then
			if wantMove and resolvedMoveId then
				if Common.activePhaseSpec(enemy).attacksById[resolvedMoveId] == nil then
					continue
				end
			end
			local d = (enemy.body.Position - nearPos).Magnitude
			if d < bestDist then
				bestDist = d
				targetEnemy = enemy
			end
		end
	end
	if not targetEnemy then
		return false, if wantMove then `no active enemy with move "{moveName}"` else "no live enemy"
	end

	local t = Common.now()
	local st = targetEnemy.state
	local cds = table.clone(st.cooldowns)
	for _, atk in ipairs(Common.activePhaseSpec(targetEnemy).attacks) do
		cds[atk.id] = if resolvedMoveId and atk.id ~= resolvedMoveId then t + OTHER_MOVES_COOLDOWN else 0
	end
	st.cooldowns = cds

	if st.phase == "recover" or st.phase == "hitstun" then
		st.phase = "chase"
		st.stage = "chase"
		st.activeAttackId = nil
		st.endsAt = 0
		Common.syncPhase(targetEnemy, t)
	end
	local label = targetEnemy.weapon or targetEnemy.kind
	return true, if wantMove then `Queued {label} "{moveName}"` else `Reset specials on {label}`
end

return Debug
