--!strict
--[[
	The server half of elite enemies (plans/gdd/systems.md "Élites"): stamping an affix on a fresh
	enemy, the armour bar and aura it wears, and applying `shared/features/enemies/Elites` when a
	hit or a hard stun lands and when the armour refills. EnemyService calls these at the points it
	already owns (spawn, damage, stun, step); the rules themselves live in the shared module.

	No attribute carries the armour: the bar and the aura are instances on the enemy model and
	replicate on their own, and nothing on the client needs the number.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Elites = require(Shared.features.enemies.Elites)

local Common = require(script.Parent.Common)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

-- Cosmetic: the armour bar sits just above the health bar, in the same BillboardGui.
local ARMOR_BAR_HEIGHT = 0.55
local ARMOR_BAR_GAP = 0.12
local ARMOR_BAR_BACK = Color3.fromRGB(26, 24, 20)
local AURA_FILL_TRANSPARENCY = 0.82
local AURA_OUTLINE_TRANSPARENCY = 0.15
local BREAK_BURST_COLOR = Color3.fromRGB(255, 236, 190)

local Elite = {}

local function setArmor(enemy: Enemy, armor: number)
	enemy.armor = armor
	local fill = enemy.armorFill
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(armor / math.max(enemy.armorMax, 1), 0, 1), 1)
	end
end

-- Hangs the armour bar under the health bar's BillboardGui (built by Spawn), growing the gui
-- upward so the health bar keeps its place.
local function buildArmorBar(enemy: Enemy, color: Color3): Frame?
	local healthBack = enemy.fill.Parent
	if not (healthBack and healthBack:IsA("Frame")) then
		return nil
	end
	local gui = healthBack.Parent
	if not (gui and gui:IsA("BillboardGui")) then
		return nil
	end
	local total = 1 + ARMOR_BAR_GAP + ARMOR_BAR_HEIGHT
	gui.Size = UDim2.fromScale(gui.Size.X.Scale, gui.Size.Y.Scale * total)
	gui.StudsOffset += Vector3.new(0, gui.Size.Y.Scale * (total - 1) / (2 * total), 0)
	healthBack.Size = UDim2.fromScale(1, 1 / total)
	healthBack.Position = UDim2.fromScale(0, (total - 1) / total)

	local back = Instance.new("Frame")
	back.Name = "ArmorBack"
	back.Size = UDim2.fromScale(1, ARMOR_BAR_HEIGHT / total)
	back.BackgroundColor3 = ARMOR_BAR_BACK
	back.BorderSizePixel = 0
	back.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "ArmorFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	return fill
end

local function buildAura(enemy: Enemy, color: Color3)
	local aura = Instance.new("Highlight")
	aura.Name = "EliteAura"
	aura.FillColor = color
	aura.OutlineColor = color
	aura.FillTransparency = AURA_FILL_TRANSPARENCY
	aura.OutlineTransparency = AURA_OUTLINE_TRANSPARENCY
	aura.DepthMode = Enum.HighlightDepthMode.Occluded
	aura.Adornee = enemy.model
	aura.Parent = enemy.model
end

-- Turns a freshly spawned enemy into an elite. Its spec must already carry the affix
-- (`Elites.applyAffix`, done in Spawn before the record is built).
function Elite.stamp(enemy: Enemy, affix: string, t: number)
	local def = Config.ELITE_AFFIXES[affix]
	if not def then
		return
	end
	enemy.elite = affix
	enemy.armorMax = Elites.armorMax(enemy.spec.health, affix)
	enemy.armorLastHitAt = t
	enemy.armorFill = buildArmorBar(enemy, def.color)
	buildAura(enemy, def.color)
	setArmor(enemy, enemy.armorMax)
	Remotes.CombatSfx:FireAllClients("eliteSpawn", enemy.body.Position)
end

local function onBreak(enemy: Enemy, stun: (Enemy, number) -> ())
	Remotes.CombatSfx:FireAllClients("eliteArmorBreak", enemy.body.Position)
	Common.burst(enemy.body.Position, enemy.radius + 2.2, BREAK_BURST_COLOR)
	stun(enemy, Config.ELITE_ARMOR_BREAK_STUN)
end

local function stateOf(enemy: Enemy): Elites.ArmorState
	return { armor = enemy.armor, armorMax = enemy.armorMax, lastHitAt = enemy.armorLastHitAt }
end

-- A damaging hit. Returns true while the armour held it, so the caller skips hitstun. A hit that
-- breaks the armour stuns through `stun` instead (the break is the payoff, not a flinch).
function Elite.absorbHit(
	enemy: Enemy,
	damage: number,
	hitInfo: Types.HitInfo?,
	t: number,
	stun: (Enemy, number) -> ()
): boolean
	if enemy.elite == nil or enemy.armor <= 0 then
		return false
	end
	local tier = if hitInfo and hitInfo.tier then hitInfo.tier else "light"
	local result = Elites.hit(stateOf(enemy), damage, tier, if hitInfo then hitInfo.armorMult else nil)
	enemy.armorLastHitAt = t
	setArmor(enemy, result.armor)
	if result.broke then
		onBreak(enemy, stun)
	end
	return result.held
end

-- A hard stun (parry, Rugido, Repulsión). Returns true when the armour swallowed it and the
-- caller must not stun; a stun that breaks the armour becomes the break stun.
function Elite.absorbStun(enemy: Enemy, t: number, stun: (Enemy, number) -> ()): boolean
	if enemy.elite == nil or enemy.armor <= 0 then
		return false
	end
	local result = Elites.stunHit(stateOf(enemy))
	enemy.armorLastHitAt = t
	setArmor(enemy, result.armor)
	if result.broke then
		onBreak(enemy, stun)
	end
	return true
end

-- Every step: untouched long enough, the armour refills completely.
function Elite.step(enemy: Enemy, t: number)
	if enemy.elite ~= nil and Elites.shouldRegen(stateOf(enemy), t) then
		setArmor(enemy, enemy.armorMax)
	end
end

-- The armour is up: a hit that lands now is "armoured" for the attacker's hitstop and sparks.
function Elite.isArmored(enemy: Enemy): boolean
	return enemy.elite ~= nil and enemy.armor > 0
end

return Elite
