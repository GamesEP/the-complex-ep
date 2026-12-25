--!strict
--[[
	The Coloso's grab: catching a player, holding them in its claws while draining health, and
	letting go — on an escape, a stun, its death, or the victim leaving. Whether a player can be
	grabbed and what a grab does to them is CombatService's (`canGrab`, `setGrabbed`), injected
	through `start`. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type TargetEntry = Types.TargetEntry

local Grab = {}

-- The held player's hold point is kept this far clear of walls and props, like a small enemy.
local HOLD_CLEARANCE_RADIUS = 1.8

local ctx: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any

function Grab.init(context: Types.Context)
	ctx = context
	enemies = context.enemies
end

local function releaseGrab(enemy: Enemy, t: number, playEscapeSfx: boolean)
	local victim = enemy.grabTarget
	if not victim then
		return
	end
	enemy.grabTarget = nil
	enemy.grabProgress = 0
	enemy.nextGrabDamageAt = 0
	enemy.lungeDirection = nil
	if not enemy.dead then
		enemy.state = Brain.releaseGrab(enemy.state, enemy.spec.recover or 1.6, t)
		Common.syncPhase(enemy, t)
	end
	local setGrabbed = ctx.setGrabbed
	if setGrabbed then
		setGrabbed(victim, false, 0, Config.GRAB_ESCAPE_PRESSES)
	end
	if playEscapeSfx and enemy.body and enemy.body.Parent then
		Remotes.CombatSfx:FireAllClients("enemyGrabberEscape", enemy.body.Position)
	end
end
Grab.releaseGrab = releaseGrab

-- Whoever holds `player` lets go. For a victim who leaves, goes down or dies: `stepHeldGrab` sees the last
-- two by itself, but not while the run is paused, and going down can pause it.
function Grab.releaseVictim(player: Player)
	for _, enemy in ipairs(enemies) do
		if enemy.grabTarget == player then
			releaseGrab(enemy, Common.now(), false)
		end
	end
end

function Grab.stepHeldGrab(enemy: Enemy, t: number)
	local victim = enemy.grabTarget
	if not victim then
		return
	end
	local character = victim.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not victim.Parent
		or not humanoid
		or humanoid.Health <= 0
		or victim:GetAttribute(Attr.Player.Downed) == true
		or not root
		or not root:IsA("BasePart")
	then
		releaseGrab(enemy, t, false)
		return
	end

	-- Hold the player visibly inside the grabber's front claws.
	local origin = enemy.body.Position
	local forward = enemy.body.CFrame.LookVector
	local holdXZ = Common.clampEnemyPos(origin + forward * Config.GRAB_HOLD_DISTANCE, HOLD_CLEARANCE_RADIUS)
	local holdPos = Vector3.new(holdXZ.X, root.Position.Y, holdXZ.Z)
	local facePos = Vector3.new(origin.X, root.Position.Y, origin.Z)
	if (facePos - holdPos).Magnitude > 1e-3 then
		root.CFrame = CFrame.lookAt(holdPos, facePos)
	else
		root.CFrame = CFrame.new(holdPos)
	end
	root.AssemblyLinearVelocity = Vector3.zero

	-- Continuous drain (8 HP/s in Config.GRAB_DAMAGE_TICK_SECONDS ticks) while held.
	if t >= enemy.nextGrabDamageAt then
		enemy.nextGrabDamageAt = t + Config.GRAB_DAMAGE_TICK_SECONDS
		local dps = enemy.spec.grabDamagePerSecond or 8
		ctx.hurt(
			victim,
			dps * Config.GRAB_DAMAGE_TICK_SECONDS,
			{ canBlock = false, canParry = false, origin = enemy.body.Position }
		)
		if humanoid.Health <= 0 or victim:GetAttribute(Attr.Player.Downed) == true then
			releaseGrab(enemy, t, false)
		end
	end
end

local function latchGrab(enemy: Enemy, victim: Player, t: number)
	enemy.state = Brain.enterHolding(enemy.state)
	enemy.grabTarget = victim
	enemy.grabProgress = 0
	enemy.nextGrabDamageAt = t + Config.GRAB_DAMAGE_TICK_SECONDS
	enemy.lungeDirection = nil
	enemy.model:SetAttribute(Attr.Enemy.AlertIcon, false)
	Common.setTelegraph(enemy, false)
	Common.syncPhase(enemy, t)
	local setGrabbed = ctx.setGrabbed
	if setGrabbed then
		setGrabbed(victim, true, 0, Config.GRAB_ESCAPE_PRESSES)
	end
	Remotes.CombatSfx:FireAllClients("enemyGrabberGrab", enemy.body.Position)
end
Grab.latchGrab = latchGrab

function Grab.tryGrabCatch(enemy: Enemy, pos: Vector3, list: { TargetEntry }, t: number): boolean
	local grabAtk = Common.activePhaseSpec(enemy).attacksById.grab
	local catchRadius = (grabAtk and grabAtk.radius) or 4.6
	local catchHeight = (grabAtk and grabAtk.height) or enemy.spec.size.Y
	local canGrab = ctx.canGrab
	for _, candidate in ipairs(list) do
		if
			Hitbox.inEllipsoid(pos, candidate.root.Position, catchRadius, catchHeight)
			and (not canGrab or canGrab(candidate.player))
		then
			latchGrab(enemy, candidate.player, t)
			return true
		end
	end
	return false
end

-- Remote "GrabEscape": each Attack press by a trapped player advances their escape counter.
function Grab.onEscape(player: Player)
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.grabTarget == player then
			local nextVal, freed = Brain.escapeProgress(enemy.grabProgress, 1, Config.GRAB_ESCAPE_PRESSES)
			enemy.grabProgress = nextVal
			player:SetAttribute(Attr.Player.GrabProgress, nextVal)
			if freed then
				releaseGrab(enemy, Common.now(), true)
			end
			return
		end
	end
end

return Grab
