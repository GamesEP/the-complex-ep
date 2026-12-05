--!strict
--[[
	What an equipped infusion does (plans/gdd/systems.md "Infusiones", roadmap CD-09). The loadout
	and owned Dúos are replicated player attributes written by UpgradeService; the rules that read
	them are shared/features/upgrades/Infusions. Three hooks:

	- `onAttackHit` per enemy a combo swing hits (Escarcha slows, Peste poisons), and
	  `onAttackConnect` once per swing that connects (Tormenta's finisher chain, Reliquia's
	  finisher defence);
	- `onDash` when a Dash starts, around the player;
	- `onParry` on a successful parry, around the player.

	Storm zaps go through `hitEnemy`, which never calls back in here, so effects cannot chain into
	each other beyond what a Dúo says.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Infusions = require(Shared.features.upgrades.Infusions)
local Melee = require(Shared.features.combat.Melee)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatHits = require(script.Parent.CombatHits)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

local now = CombatCommon.now
local rootOf = CombatCommon.rootOf
local hitEnemy = CombatHits.hitEnemy

-- Cosmetic: the chain lightning reuses the shockwave bolt with a tiny ring.
local ZAP_RING_RADIUS = 0.5
-- Diezmo's heal is rate-limited so a wide poison does not become a full heal.
local LEECH_COOLDOWN = 0.5

local CombatInfusions = {}

local ctx: Types.Context = nil :: any
local lastLeechAt: { [Player]: number } = {}

local function loadoutOf(player: Player): Infusions.Loadout
	local out: Infusions.Loadout = {}
	for slot, key in pairs({
		attack = Attr.Player.InfusionAttack,
		dash = Attr.Player.InfusionDash,
		parry = Attr.Player.InfusionParry,
	}) do
		local id = player:GetAttribute(key)
		if type(id) == "string" and id ~= "" then
			out[slot] = id
		end
	end
	return out
end

local function hasDuo(player: Player, loadout: Infusions.Loadout, id: string): boolean
	local owned = player:GetAttribute(Attr.Player.InfusionDuos)
	return Infusions.hasLiveDuo(loadout, if type(owned) == "string" then owned else nil, id)
end

local function enemiesNear(center: Vector3, radius: number): { Enemy }
	local out: { Enemy } = {}
	for _, enemy in ipairs(ctx.enemies.list()) do
		if
			not enemy.dead
			and enemy.body.Parent
			and Melee.inRadius(center, enemy.body.Position, radius + enemy.radius)
		then
			table.insert(out, enemy)
		end
	end
	return out
end

local function nearest(center: Vector3, radius: number, count: number, exclude: Enemy?): { Enemy }
	local list = enemiesNear(center, radius)
	table.sort(list, function(a, b)
		return Melee.distance(center, a.body.Position) < Melee.distance(center, b.body.Position)
	end)
	local out: { Enemy } = {}
	for _, enemy in ipairs(list) do
		if enemy ~= exclude then
			table.insert(out, enemy)
			if #out >= count then
				break
			end
		end
	end
	return out
end

local function heal(player: Player, amount: number)
	if player:GetAttribute(Attr.Player.Downed) == true then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = math.min(humanoid.Health + amount, humanoid.MaxHealth)
	end
end

local function slow(enemy: Enemy, factor: number, seconds: number)
	ctx.enemies.slow(enemy, factor, now() + seconds)
end

local function poison(player: Player, loadout: Infusions.Loadout, enemy: Enemy)
	local dps = Config.INFUSION_POISON_DPS
	if hasDuo(player, loadout, "duo_frost_plague") and ctx.enemies.isSlowed(enemy) then
		dps *= Config.INFUSION_DUO_MULT
	end
	ctx.enemies.poison(enemy, dps, now() + Config.INFUSION_POISON_SECONDS)
	if hasDuo(player, loadout, "duo_plague_relic") then
		local t = now()
		if t - (lastLeechAt[player] or 0) >= LEECH_COOLDOWN then
			lastLeechAt[player] = t
			heal(player, Config.INFUSION_DUO_LEECH_HEAL)
		end
	end
end

local function zap(player: Player, loadout: Infusions.Loadout, from: Vector3, targets: { Enemy }, damage: number)
	if #targets == 0 then
		return
	end
	local positions: { Vector3 } = {}
	for _, enemy in ipairs(targets) do
		local amount = damage
		if hasDuo(player, loadout, "duo_frost_storm") and ctx.enemies.isSlowed(enemy) then
			amount *= Config.INFUSION_DUO_MULT
		end
		table.insert(positions, enemy.body.Position)
		hitEnemy(player, enemy, amount, from, "light")
		if not enemy.dead and hasDuo(player, loadout, "duo_plague_storm") then
			poison(player, loadout, enemy)
		end
	end
	Remotes.CombatVfx:FireAllClients("shockwave", from, ZAP_RING_RADIUS, positions)
end

-- Reliquia's effects carry the two Dúos that ride on them.
local function relicPulse(player: Player, loadout: Infusions.Loadout, center: Vector3)
	if hasDuo(player, loadout, "duo_frost_relic") then
		for _, enemy in ipairs(enemiesNear(center, Config.INFUSION_DUO_RELIC_RADIUS)) do
			slow(enemy, Config.INFUSION_FROST_SLOW, Config.INFUSION_FROST_SLOW_SECONDS)
		end
	end
	if hasDuo(player, loadout, "duo_storm_relic") then
		zap(
			player,
			loadout,
			center,
			nearest(center, Config.INFUSION_STORM_CHAIN_RANGE, 1, nil),
			Config.INFUSION_DUO_ZAP_DAMAGE
		)
	end
end

local function grantDefense(player: Player, seconds: number)
	local untilAt = now() + seconds
	local current = player:GetAttribute(Attr.Player.DefenseBuffUntil)
	if type(current) ~= "number" or current < untilAt then
		player:SetAttribute(Attr.Player.DefenseBuffUntil, untilAt)
	end
end

local function nearestAlly(player: Player, center: Vector3): Player?
	local best: Player? = nil
	local bestDist = math.huge
	for _, other in ipairs(Players:GetPlayers()) do
		local root = if other ~= player and other:GetAttribute(Attr.Player.Downed) ~= true then rootOf(other) else nil
		if root then
			local dist = (root.Position - center).Magnitude
			if dist < bestDist then
				best, bestDist = other, dist
			end
		end
	end
	return best
end

function CombatInfusions.init(context: Types.Context)
	ctx = context
end

function CombatInfusions.forget(player: Player)
	lastLeechAt[player] = nil
end

-- A combo swing hit `enemy`.
function CombatInfusions.onAttackHit(player: Player, enemy: Enemy)
	local loadout = loadoutOf(player)
	local family = Infusions.familyIn(loadout, "attack")
	if enemy.dead or not family then
		return
	end
	if family == "frost" then
		slow(enemy, Config.INFUSION_FROST_SLOW, Config.INFUSION_FROST_SLOW_SECONDS)
	elseif family == "plague" then
		poison(player, loadout, enemy)
	end
end

-- A combo swing connected for the first time; `step` is its place in the combo.
function CombatInfusions.onAttackConnect(player: Player, step: number, first: Enemy)
	if step < Config.COMBO_HITS then
		return
	end
	local loadout = loadoutOf(player)
	local family = Infusions.familyIn(loadout, "attack")
	local center = first.body.Position
	if family == "storm" then
		local targets = nearest(center, Config.INFUSION_STORM_CHAIN_RANGE, Config.INFUSION_STORM_CHAIN_TARGETS, first)
		zap(player, loadout, center, targets, Config.INFUSION_STORM_DAMAGE)
	elseif family == "relic" then
		grantDefense(player, Config.INFUSION_RELIC_DEFENSE_SECONDS)
		relicPulse(player, loadout, center)
	end
end

function CombatInfusions.onDash(player: Player, center: Vector3)
	local loadout = loadoutOf(player)
	local family = Infusions.familyIn(loadout, "dash")
	if not family then
		return
	end
	local around = enemiesNear(center, Config.INFUSION_DASH_RADIUS)
	if family == "frost" then
		for _, enemy in ipairs(around) do
			slow(enemy, Config.INFUSION_FROST_SLOW, Config.INFUSION_FROST_SLOW_SECONDS)
		end
	elseif family == "plague" then
		for _, enemy in ipairs(around) do
			poison(player, loadout, enemy)
		end
	elseif family == "storm" then
		zap(player, loadout, center, around, Config.INFUSION_STORM_DAMAGE)
	elseif family == "relic" then
		grantDefense(nearestAlly(player, center) or player, Config.INFUSION_RELIC_DEFENSE_SECONDS)
		relicPulse(player, loadout, center)
	end
end

function CombatInfusions.onParry(player: Player, center: Vector3)
	local loadout = loadoutOf(player)
	local family = Infusions.familyIn(loadout, "parry")
	if not family then
		return
	end
	if family == "frost" then
		for _, enemy in ipairs(enemiesNear(center, Config.INFUSION_PARRY_RADIUS)) do
			slow(enemy, Config.INFUSION_FROST_PARRY_SLOW, Config.INFUSION_FROST_PARRY_SECONDS)
		end
	elseif family == "plague" then
		for _, enemy in ipairs(enemiesNear(center, Config.INFUSION_PARRY_RADIUS)) do
			poison(player, loadout, enemy)
		end
	elseif family == "storm" then
		local targets = nearest(center, Config.INFUSION_STORM_CHAIN_RANGE, Config.INFUSION_STORM_PARRY_TARGETS, nil)
		zap(player, loadout, center, targets, Config.INFUSION_STORM_PARRY_DAMAGE)
	elseif family == "relic" then
		for _, other in ipairs(Players:GetPlayers()) do
			if other:GetAttribute(Attr.Player.Downed) == true then
				continue
			end
			local root = rootOf(other)
			if root and (root.Position - center).Magnitude <= Config.INFUSION_RELIC_SQUAD_RADIUS then
				heal(other, Config.INFUSION_RELIC_PARRY_HEAL)
			end
		end
		relicPulse(player, loadout, center)
	end
end

return CombatInfusions
