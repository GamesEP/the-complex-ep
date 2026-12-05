--!strict
--[[
	The Sobrecarga burst (plans/gdd/systems.md "Sobrecarga", roadmap CD-08). The meter is the style
	feature's (`StyleService`, injected as `consumeOvercharge`); spending it here starts the burst:
	`OverchargeUntil` on the player, which `CombatHits` (damage), `CombatCommon.refreshWalkSpeed`
	(speed) and `CombatDefense.stun` (no stuns) read through `shared/features/style/Overcharge`,
	and the regen this module ticks. Two or more players bursting within the sync window all get
	the Sincronizada bonus, the earlier one included.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Overcharge = require(Shared.features.style.Overcharge)

local CombatCommon = require(script.Parent.CombatCommon)
local Types = require(script.Parent.Types)

local rootOf = CombatCommon.rootOf
local now = CombatCommon.now

-- Cosmetic: the burst's flash reuses the shockwave ring at this radius.
local BURST_FLASH_RADIUS = 9

local CombatOvercharge = {}

local ctx: Types.Context = nil :: any
-- When each player's latest burst started, for the sync check.
local activatedAt: { [Player]: number } = {}

function CombatOvercharge.init(context: Types.Context)
	ctx = context
end

function CombatOvercharge.forget(player: Player)
	activatedAt[player] = nil
end

function CombatOvercharge.clear(player: Player)
	activatedAt[player] = nil
	player:SetAttribute(Attr.Player.OverchargeUntil, 0)
	player:SetAttribute(Attr.Player.OverchargeBonus, 0)
end

local function isLive(player: Player, t: number): boolean
	return Overcharge.isActive(player:GetAttribute(Attr.Player.OverchargeUntil), t)
end

-- Remote "Overcharge": spend a full meter and start the burst.
function CombatOvercharge.activate(player: Player)
	local t = now()
	local root = rootOf(player)
	if not root or player:GetAttribute(Attr.Player.Grabbed) == true or CombatCommon.isStunned(player, t) then
		return
	end
	local consume = ctx.consumeOvercharge
	if isLive(player, t) or not consume or not consume(player) then
		return
	end
	local untilAt = t + Config.OVERCHARGE_SECONDS
	player:SetAttribute(Attr.Player.OverchargeUntil, untilAt)
	player:SetAttribute(Attr.Player.OverchargeBonus, 0)

	local others: { number } = {}
	local partners: { Player } = {}
	for other, at in pairs(activatedAt) do
		if other ~= player and other.Parent and isLive(other, t) then
			table.insert(others, at)
			table.insert(partners, other)
		end
	end
	activatedAt[player] = t
	if Overcharge.isSynced(t, others) then
		player:SetAttribute(Attr.Player.OverchargeBonus, Config.OVERCHARGE_SYNC_BONUS)
		for i, other in ipairs(partners) do
			if math.abs(t - others[i]) <= Config.OVERCHARGE_SYNC_WINDOW then
				other:SetAttribute(Attr.Player.OverchargeBonus, Config.OVERCHARGE_SYNC_BONUS)
			end
		end
	end

	Remotes.CombatSfx:FireAllClients("abilityOverdriveCharge", root.Position)
	Remotes.CombatVfx:FireAllClients("shockwave", root.Position, BURST_FLASH_RADIUS)
	CombatCommon.refreshWalkSpeed(player)
	task.delay(Config.OVERCHARGE_SECONDS + 0.05, function()
		if player.Parent and not isLive(player, now()) then
			-- Cleared rather than left in the past, so the HUD re-renders when the burst ends.
			player:SetAttribute(Attr.Player.OverchargeUntil, 0)
			player:SetAttribute(Attr.Player.OverchargeBonus, 0)
			CombatCommon.refreshWalkSpeed(player)
		end
	end)
end

-- Per combat tick: a live burst regenerates health.
function CombatOvercharge.step(t: number, dt: number)
	for _, player in ipairs(Players:GetPlayers()) do
		if isLive(player, t) and player:GetAttribute(Attr.Player.Downed) ~= true then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
				humanoid.Health = math.min(humanoid.Health + Config.OVERCHARGE_REGEN * dt, humanoid.MaxHealth)
			end
		end
	end
end

return CombatOvercharge
