--!strict
--[[
	The Esquiva perfecta (plans/gdd/systems.md "Combate", roadmap CD-05). `CombatDefense.hurt`
	calls `onDodged` when the Dash's i-frames swallow a hit; the rule that decides whether it was
	perfect is `shared/features/combat/Defense.isPerfectDodge`. A perfect one slows the dodged
	attacker and the enemies near it (movement), refunds the Dash, and earns style. Never a global
	slow: in co-op the other players' fights keep their speed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Defense = require(Shared.features.combat.Defense)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Melee = require(Shared.features.combat.Melee)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatModifiers = require(script.Parent.CombatModifiers)
local Types = require(script.Parent.Types)

local rootOf = CombatCommon.rootOf

local CombatDodge = {}

local ctx: Types.Context = nil :: any

function CombatDodge.init(context: Types.Context)
	ctx = context
end

-- A Dash started at `t`: the window opens again for this Dash.
function CombatDodge.onDash(player: Player, t: number)
	ctx.dashStartedAt[player] = t
	ctx.perfectDodged[player] = false
end

function CombatDodge.forget(player: Player)
	ctx.dashStartedAt[player] = nil
	ctx.perfectDodged[player] = nil
end

local function refundDash(player: Player, t: number)
	local maxCharges = DropBuffs.maxDashCharges(
		player:GetAttribute(Attr.Player.SpeedBuffUntil),
		t,
		CombatModifiers.hasDoubleDash(player)
	)
	ctx.dashStates[player] = { charges = maxCharges, rechargeAt = 0 }
	player:SetAttribute(Attr.Player.DashCharges, maxCharges)
	player:SetAttribute(Attr.Player.DashReadyAt, 0)
end

-- A hit the Dash's i-frames swallowed at `t`. `origin` is where the attack came from, when the
-- attack said; otherwise the slow centres on the player.
function CombatDodge.onDodged(player: Player, t: number, origin: Vector3?)
	local stats = PermanentStats.of(player)
	local alreadyAwarded = ctx.perfectDodged[player] == true
	if not Defense.isPerfectDodge(ctx.dashStartedAt[player], t, alreadyAwarded, stats.perfectDodgeWindow) then
		return
	end
	ctx.perfectDodged[player] = true
	local root = rootOf(player)
	local center = origin or (if root then root.Position else nil)
	if center then
		local slowUntil = t + Config.PERFECT_DODGE_SLOW_SECONDS + stats.perfectDodgeSlowSeconds
		for _, enemy in ipairs(ctx.enemies.list()) do
			if
				not enemy.dead
				and Melee.inRadius(center, enemy.body.Position, Config.PERFECT_DODGE_RADIUS + enemy.radius)
			then
				ctx.enemies.slow(enemy, Config.PERFECT_DODGE_SLOW, slowUntil)
			end
		end
	end
	refundDash(player, t)
	local at = if root then root.Position else center
	if at then
		Remotes.CombatSfx:FireAllClients("perfectDodge", at)
	end
	-- The dodging client refunds its own predicted Dash charges and draws the flash.
	Remotes.CombatVfx:FireClient(player, "perfectDodge", at)
	local onStyle = ctx.onStyle
	if onStyle then
		onStyle(player, "perfectDodge")
	end
end

return CombatDodge
