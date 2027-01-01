--!strict
--[[
	The CombatHud's per-frame sample: reads the player's replicated ready-at / until times and
	writes cooldown fills, countdowns, heavy charge and stun into the root's bindings. It is the
	body of the root's Heartbeat handler, not a hook — it sets bindings and never state, so the
	screen does not re-render per frame (docs/ui-architecture.md). `BuffStore` is what it
	writes besides, and that changes only as a buff or a stun starts or ends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local CombatModifiers = require(Shared.features.combat.CombatModifiers)
local CombatState = require(Shared.features.combat.CombatState)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Melee = require(Shared.features.combat.Melee)
local Abilities = require(Shared.features.combat.Abilities)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local BuffStore = require(script.Parent.Parent.Parent.stores.BuffStore)

local Buffs = require(script.Parent.Buffs)
local Common = require(script.Parent.Common)

-- The binding setters the root owns; built once per render and read on every Heartbeat.
export type Sinks = {
	setDashCharge: (number) -> (),
	setDashSeconds: (string) -> (),
	setDashCharges: (string) -> (),
	setBlockCharge: (number) -> (),
	slotTimers: { Common.TimerBinding },
	buffTimers: { Common.TimerBinding },
	setHeavyCharge: (number) -> (),
	setStunRemaining: (number) -> (),
}

local Clock = {}

-- A slot's fill (0..1, 1 = ready) and the seconds to show on it. For an ability charged by a meter
-- the fill is the meter, and while its burst runs the tile stays lit and counts the burst down.
local function slotTimer(
	player: Player,
	slot: number,
	cdMult: number,
	treeReduction: number,
	now: number
): (number, number)
	local abilityId = player:GetAttribute(Attr.abilitySlot(slot))
	local ability = if type(abilityId) == "string" and abilityId ~= "" then Config.ABILITIES[abilityId] else nil
	if not ability then
		return 1, 0
	end
	if ability.meterAttribute then
		local burst = Common.remainingSeconds(player:GetAttribute(Attr.Player.OverchargeUntil), now)
		local meter = player:GetAttribute(ability.meterAttribute)
		return if burst > 0 then 1 elseif type(meter) == "number" then math.clamp(meter, 0, 1) else 0, burst
	end
	local lv = CombatModifiers.abilityLevel(player:GetAttribute(Attr.abilityLevel(slot)))
	local _, lvCdMult = Abilities.levelMultipliers(lv)
	local readyAt = if ability.readyAttribute then player:GetAttribute(ability.readyAttribute) else nil
	local cooldown =
		CombatModifiers.abilityCooldown(ability.cooldown, lvCdMult, cdMult, treeReduction, Config.ABILITY_MIN_COOLDOWN)
	return Common.charge(readyAt, cooldown, now), Common.remainingSeconds(readyAt, now)
end

function Clock.tick(player: Player, sinks: Sinks)
	local charge = Common.charge
	local remainingSeconds = Common.remainingSeconds

	local now = workspace:GetServerTimeNow()
	local dashReadyAt = player:GetAttribute(Attr.Player.DashReadyAt)
	local blockReadyAt = player:GetAttribute(Attr.Player.BlockReadyAt)
	local stats = PermanentStats.of(player)
	local cdMult = CombatModifiers.flooredMultiplier(
		player:GetAttribute(Attr.Player.UpgradeCooldownMult),
		Config.MIN_COOLDOWN_MULTIPLIER
	)

	local speedBuffUntil = player:GetAttribute(Attr.Player.SpeedBuffUntil)
	local dashChargesAttr = player:GetAttribute(Attr.Player.DashCharges)
	local doubleDash = player:GetAttribute(Attr.Player.HasDoubleDash) == true
	local swiftMult = if player:GetAttribute(Attr.Player.HasSwiftDash) == true
		then (Config.SWIFT_DASH_COOLDOWN_MULT or 0.75)
		else 1
	local maxDash = DropBuffs.maxDashCharges(speedBuffUntil, now, doubleDash)
	local dashCooldown = CombatModifiers.dashCooldown(Config.DASH_COOLDOWN, cdMult, swiftMult, Config.DASH_MIN_COOLDOWN)
	local dashSecs = remainingSeconds(dashReadyAt, now)
	local availableDash = if dashSecs <= 0.05
		then maxDash
		elseif type(dashChargesAttr) == "number" then math.clamp(dashChargesAttr, 0, maxDash)
		else 0
	if availableDash > 0 then
		sinks.setDashCharge(1)
		sinks.setDashCharges(if maxDash >= 2 then `x{availableDash}` else "")
		sinks.setDashSeconds("")
	else
		sinks.setDashCharge(charge(dashReadyAt, dashCooldown, now))
		sinks.setDashCharges("")
		sinks.setDashSeconds(Text.number(dashSecs, 1))
	end
	sinks.setBlockCharge(
		charge(blockReadyAt, CombatState.blockCooldown(Config.BLOCK_COOLDOWN, stats.blockCooldown), now)
	)

	for slot = 1, 3 do
		local fill, seconds = slotTimer(player, slot, cdMult, stats.abilityCooldown, now)
		sinks.slotTimers[slot].setCharge(fill)
		sinks.slotTimers[slot].setRemain(seconds)
	end

	local running = 0
	for index, spec in ipairs(Buffs.SPECS) do
		local untilTime = player:GetAttribute(spec.attribute)
		local duration = if spec.fromDrop then spec.duration * (1 + stats.buffDuration) else spec.duration
		local left = DropBuffs.buffRemaining(untilTime, duration, now)
		if left > 0 then
			running = BuffStore.with(running, index)
		end
		sinks.buffTimers[index].setCharge(left)
		sinks.buffTimers[index].setRemain(remainingSeconds(untilTime, now))
	end
	BuffStore.set(running)

	if player:GetAttribute(Attr.Player.ChargingHeavy) == true then
		local heavyMult = CombatModifiers.flooredMultiplier(
			player:GetAttribute(Attr.Player.UpgradeHeavyChargeMult),
			Config.MIN_HEAVY_CHARGE_MULT or 0.45
		)
		local chargeSeconds = Config.HEAVY_CHARGE_SECONDS * heavyMult
		sinks.setHeavyCharge(
			Melee.chargeProgress(player:GetAttribute(Attr.Player.HeavyChargeStart), now, chargeSeconds)
		)
	else
		sinks.setHeavyCharge(0)
	end

	local stunnedUntil = player:GetAttribute(Attr.Player.StunnedUntil)
	local stun = if player:GetAttribute(Attr.Player.Downed) ~= true
			and player:GetAttribute(Attr.Player.Grabbed) ~= true
		then Common.remainingSeconds(stunnedUntil, now)
		else 0
	BuffStore.setStunned(stun > 0)
	sinks.setStunRemaining(stun)
end

return Clock
