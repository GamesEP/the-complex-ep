--!strict
--[[
	The Golpe de Gracia (plans/gdd/systems.md "Combate", roadmap CD-07): a charged heavy attack that
	lands on a finishable enemy finishes it, gives the player a short invulnerability, and heals
	them and their nearest standing ally. Which enemies are finishable is the enemies feature's
	answer (`EnemyService.isFinishable`, shared/features/combat/CoupDeGrace); this is what the
	player's side does with it. The heavy cleave still runs for everything else in its arc.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Melee = require(Shared.features.combat.Melee)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatHits = require(script.Parent.CombatHits)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local rootOf = CombatCommon.rootOf
local hitEnemy = CombatHits.hitEnemy
local awardAction = CombatHits.awardAction

local CombatCoup = {}

local ctx: Types.Context = nil :: any

function CombatCoup.init(context: Types.Context)
	ctx = context
end

-- The closest finishable enemy inside the heavy attack's arc, if any.
local function pickTarget(origin: Vector3, facing: Vector3): Enemy?
	local best: Enemy? = nil
	local bestDist = math.huge
	for _, enemy in ipairs(ctx.enemies.list()) do
		if not enemy.dead and enemy.body.Parent then
			local reach = Config.HEAVY_ATTACK_RANGE + enemy.radius
			if
				Melee.inArc(origin, facing, enemy.body.Position, reach, Config.HEAVY_ATTACK_ARC)
				and ctx.enemies.isFinishable(enemy)
			then
				local dist = Melee.distance(origin, enemy.body.Position)
				if dist < bestDist then
					best, bestDist = enemy, dist
				end
			end
		end
	end
	return best
end

local function heal(player: Player)
	if player:GetAttribute(Attr.Player.Downed) == true then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(humanoid.Health + Config.COUP_HEAL, humanoid.MaxHealth)
	end
end

-- The standing teammate nearest `origin`, at any distance: the heal follows the GDD literally.
local function nearestAlly(player: Player, origin: Vector3): Player?
	local best: Player? = nil
	local bestDist = math.huge
	for _, other in ipairs(Players:GetPlayers()) do
		local otherRoot = if other ~= player and other:GetAttribute(Attr.Player.Downed) ~= true
			then rootOf(other)
			else nil
		if otherRoot then
			local dist = (otherRoot.Position - origin).Magnitude
			if dist < bestDist then
				best, bestDist = other, dist
			end
		end
	end
	return best
end

-- Called when a charged heavy attack is released. Returns true when it finished an enemy.
function CombatCoup.tryFinish(player: Player, root: BasePart, facing: Vector3, t: number): boolean
	local target = pickTarget(root.Position, facing)
	if not target then
		return false
	end
	local at = target.body.Position
	-- True lethal damage through the normal hit path so shields/DR/low debug mults never leave a
	-- finishable enemy alive, while kills, drops, and run kill count still fire normally.
	local killed = hitEnemy(player, target, target.health + 1, root.Position, "heavy", true)
	if not killed then
		return false
	end
	local character = player.Character
	if character then
		local current = character:GetAttribute(Attr.Character.InvulnerableUntil)
		local untilAt = t + Config.COUP_INVULN_SECONDS
		if type(current) ~= "number" or current < untilAt then
			character:SetAttribute(Attr.Character.InvulnerableUntil, untilAt)
		end
	end
	Remotes.CombatSfx:FireAllClients("coupDeGrace", at)
	-- Its own look: everyone sees the finisher burst; the finisher's client also gets the shake.
	Remotes.CombatVfx:FireAllClients("coupDeGrace", at)
	Remotes.CombatVfx:FireClient(player, "coupConfirm", at)
	awardAction(player, "coupDeGrace", "coupDeGrace")
	heal(player)
	local ally = nearestAlly(player, root.Position)
	if ally then
		heal(ally)
	end
	return true
end

return CombatCoup
