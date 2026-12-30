--!strict
--[[
	The ability kit: the shared cast gate, the dedicated Spin / Stinger / Over Drive remotes, the
	drafted abilities behind `UseAbility`, and the per-Heartbeat step of what they leave behind
	(Vórtice boomerang daggers, Santuario healing zones and Sello de Escarcha seals). See
	docs/combat.md and docs/abilities.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Arena = require(Shared.core.Arena)
local Abilities = require(Shared.features.combat.Abilities)
local CombatAudio = require(Shared.features.combat.CombatAudio)
local CombatState = require(Shared.features.combat.CombatState)
local DropBuffs = require(Shared.features.combat.DropBuffs)
local Melee = require(Shared.features.combat.Melee)
local PermanentStats = require(Shared.features.progression.PermanentStats)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatHits = require(script.Parent.CombatHits)
local CombatModifiers = require(script.Parent.CombatModifiers)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy

-- The height the Vórtice daggers fly at. Hits are judged on flat distance (`Melee.inRadius`), so
-- this only places the positions the clients draw from.
local BOOMERANG_HEIGHT = 2.4
-- How far inside the room wall the daggers' apex is clamped.
local BOOMERANG_WALL_MARGIN = 2

local now = CombatCommon.now
local rootOf = CombatCommon.rootOf
local heal = CombatCommon.heal
local isStunned = CombatCommon.isStunned
local canPerform = CombatCommon.canPerform
local broadcastOthers = CombatCommon.broadcastOthers
local broadcastAnimOthers = CombatCommon.broadcastAnimOthers
local refreshWalkSpeed = CombatCommon.refreshWalkSpeed
local cancelCharge = CombatCommon.cancelCharge
local cancelOverDrive = CombatCommon.cancelOverDrive
local hitEnemy = CombatHits.hitEnemy
local spawnActiveHitbox = CombatHits.spawnActiveHitbox
local applyAreaHit = CombatHits.applyAreaHit
local awardAction = CombatHits.awardAction
local abilityDamageScale = CombatModifiers.abilityDamageScale

local CombatAbilities = {}

local ctx: Types.Context = nil :: any
local overDriveTokens: { [Player]: number } = nil :: any
local boomerangs: { Types.Boomerang } = nil :: any
local healZones: { Types.HealZone } = nil :: any
local frostSeals: { Types.FrostSeal } = nil :: any

function CombatAbilities.init(context: Types.Context)
	ctx = context
	overDriveTokens = context.overDriveTokens
	boomerangs = context.boomerangs
	healZones = context.healZones
	frostSeals = context.frostSeals
end

type AbilityCast = {
	root: BasePart,
	facing: Vector3,
	t: number,
	level: number,
}

-- Shared ability cast gate: verifies ownership, combat state, living root, aim facing (when `aim`
-- is passed), and cooldown (with `COOLDOWN_SLACK`), then cancels any heavy charge and commits the
-- cooldown. Returns nil on any refusal. Paused and Downed are the contract's (`fighting`,
-- `standing`): every caller is a remote handler, so nothing reaches here without them.
local function tryBeginAbilityCast(
	player: Player,
	abilityId: string,
	readyAttribute: string,
	baseCooldown: number,
	aim: Vector3?
): AbilityCast?
	local level = CombatModifiers.ownedAbilityLevel(player, abilityId)
	if not level then
		return nil
	end
	if not canPerform(player, "ability") then
		return nil
	end
	local root = rootOf(player)
	if not root then
		return nil
	end
	local facing: Vector3? = nil
	if aim ~= nil then
		facing = Melee.flat(aim) or Melee.flat(root.CFrame.LookVector)
		if not facing then
			return nil
		end
	end
	local t = now()
	local readyAt = player:GetAttribute(readyAttribute) or 0
	if t < readyAt - Config.COOLDOWN_SLACK then
		return nil
	end
	cancelCharge(player)
	player:SetAttribute(readyAttribute, t + CombatModifiers.abilityCooldown(player, baseCooldown, level))
	return {
		root = root,
		facing = facing or Melee.flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1),
		t = t,
		level = level,
	}
end

-- Remote "Spin". Everything around the player, once per cooldown.
function CombatAbilities.spin(player: Player)
	local cast = tryBeginAbilityCast(player, "spin", Attr.Player.SpinReadyAt, Config.SPIN_COOLDOWN, nil)
	if not cast then
		return
	end
	broadcastOthers(player, "playerSpin", cast.root.Position)
	broadcastAnimOthers(player, "spin")
	local spinDamage = Config.SPIN_DAMAGE
		* abilityDamageScale(cast.level)
		* DropBuffs.damageMultiplier(
			player:GetAttribute(Attr.Player.DamageBuffUntil),
			cast.t,
			Config.BUFF_DAMAGE_MULTIPLIER
		)
	spawnActiveHitbox({
		owner = player,
		shape = "radius",
		facing = cast.facing,
		range = Config.SPIN_RADIUS,
		arc = 360,
		damage = spinDamage,
		tier = "medium",
		startedAt = cast.t,
		duration = CombatState.activeHitboxDuration("spin"),
		styleEvent = "ability",
		move = "spin",
	})
end

-- Remote "Stinger" (Slot 2): DMC-style piercing forward thrust hitting every enemy in the lunge corridor.
function CombatAbilities.stinger(player: Player, aim: Vector3)
	local cast = tryBeginAbilityCast(player, "stinger", Attr.Player.StingerReadyAt, Config.STINGER_COOLDOWN, aim)
	if not cast then
		return
	end
	broadcastOthers(player, "abilityStinger", cast.root.Position)
	broadcastAnimOthers(player, "stinger")
	Remotes.CombatVfx:FireAllClients("stinger", player, cast.root.Position, cast.facing)

	local damage = Config.STINGER_DAMAGE
		* abilityDamageScale(cast.level)
		* DropBuffs.damageMultiplier(
			player:GetAttribute(Attr.Player.DamageBuffUntil),
			cast.t,
			Config.BUFF_DAMAGE_MULTIPLIER
		)
	local halfWidth = Config.STINGER_WIDTH / 2
	spawnActiveHitbox({
		owner = player,
		shape = "corridor",
		facing = cast.facing,
		fixedOrigin = cast.root.Position,
		range = Config.STINGER_DISTANCE,
		halfWidth = halfWidth,
		damage = damage,
		tier = "heavy",
		startedAt = cast.t,
		duration = CombatState.activeHitboxDuration("stinger"),
		styleEvent = "ability",
		move = "stinger",
	})
end

local function livingEnemyCandidates(): { { target: Enemy, position: Vector3 } }
	local out: { { target: Enemy, position: Vector3 } } = {}
	for _, enemy in ipairs(ctx.enemies.list()) do
		if not enemy.dead and enemy.body.Parent then
			table.insert(out, { target = enemy, position = enemy.body.Position })
		end
	end
	return out
end

-- The Over Drive precision cuts, run once the channel completes. Slashes each of the 3 nearest
-- enemies locked on cast (dynamically retargeting if one already died), re-checking the token
-- between slashes so a grab, stun, death or reset stops the rest.
local function releaseOverDrive(
	player: Player,
	myToken: number,
	initialFacing: Vector3,
	lvlScale: number,
	chosenTargets: { Enemy }
)
	local waveCount = Config.OVERDRIVE_WAVES
	local splashRadius = Config.OVERDRIVE_SLASH_SPLASH_RADIUS
	local awardedStyle = false
	for wave = 1, waveCount do
		if
			overDriveTokens[player] ~= myToken
			or CombatCommon.paused()
			or player:GetAttribute(Attr.Player.Downed) == true
			or player:GetAttribute(Attr.Player.Grabbed) == true
			or isStunned(player)
		then
			return
		end
		local waveRoot = rootOf(player)
		if not waveRoot then
			return
		end
		local baseDmg = Config.OVERDRIVE_WAVE_DAMAGE[wave]
			or Config.OVERDRIVE_WAVE_DAMAGE[#Config.OVERDRIVE_WAVE_DAMAGE]
			or 45
		local waveDmg = baseDmg
			* lvlScale
			* DropBuffs.damageMultiplier(
				player:GetAttribute(Attr.Player.DamageBuffUntil),
				now(),
				Config.BUFF_DAMAGE_MULTIPLIER
			)

		local target: Enemy? = chosenTargets[wave]
		if not target or target.dead or not target.body.Parent then
			local fallback =
				Abilities.pickNearestTargets(waveRoot.Position, livingEnemyCandidates(), 1, Config.OVERDRIVE_WAVE_RANGE)
			target = fallback[1]
		end

		local slashPos: Vector3
		if target and not target.dead and target.body.Parent then
			slashPos = target.body.Position
			local hitSet: { [Enemy]: boolean } = { [target] = true }
			if not awardedStyle then
				awardedStyle = true
				awardAction(player, "ability", "overdrive")
			end
			hitEnemy(player, target, waveDmg, waveRoot.Position, "heavy")
			for _, other in ipairs(ctx.enemies.list()) do
				if
					not other.dead
					and not hitSet[other]
					and other.body.Parent
					and Melee.inRadius(slashPos, other.body.Position, splashRadius + other.radius)
				then
					hitSet[other] = true
					hitEnemy(player, other, waveDmg, waveRoot.Position, "heavy")
				end
			end
		else
			local waveFacing = Melee.flat(waveRoot.CFrame.LookVector) or initialFacing
			slashPos = waveRoot.Position + waveFacing * 14
		end

		Remotes.CombatAnim:FireAllClients(player, "overdriveWave", wave)
		Remotes.CombatSfx:FireAllClients("abilityOverdriveSlash", slashPos, wave)
		Remotes.CombatVfx:FireAllClients("overdriveWave", waveRoot.Position, slashPos, wave)

		if wave < waveCount then
			task.wait(Config.OVERDRIVE_WAVE_INTERVAL)
		end
	end
end

-- Remote "OverDrive" (Slot 3, Ultimate): channels briefly while locking onto the 3 closest living
-- enemies in range, then unleashes 3 precision dimensional cuts across them.
function CombatAbilities.overDrive(player: Player, aim: Vector3)
	local cast = tryBeginAbilityCast(player, "overdrive", Attr.Player.OverDriveReadyAt, Config.OVERDRIVE_COOLDOWN, aim)
	if not cast then
		return
	end
	local initialFacing = cast.facing
	local chosenTargets = Abilities.pickNearestTargets(
		cast.root.Position,
		livingEnemyCandidates(),
		Config.OVERDRIVE_WAVES,
		Config.OVERDRIVE_WAVE_RANGE
	)
	local markedPositions: { Vector3 } = {}
	local seenMarked: { [Enemy]: boolean } = {}
	for _, enemy in ipairs(chosenTargets) do
		if not seenMarked[enemy] and enemy.body.Parent then
			seenMarked[enemy] = true
			table.insert(markedPositions, enemy.body.Position)
		end
	end

	overDriveTokens[player] = (overDriveTokens[player] or 0) + 1
	local myToken = overDriveTokens[player]
	local lvlScale = abilityDamageScale(cast.level)
	player:SetAttribute(Attr.Player.OverDriveCharging, true)
	player:SetAttribute(Attr.Player.OverDriveChargeStart, cast.t)
	refreshWalkSpeed(player)
	Remotes.CombatSfx:FireAllClients("abilityOverdriveCharge", cast.root.Position)
	Remotes.CombatVfx:FireAllClients("overdriveCharge", player, Config.OVERDRIVE_CHARGE_SECONDS, markedPositions)

	task.spawn(function()
		task.wait(Config.OVERDRIVE_CHARGE_SECONDS)
		if overDriveTokens[player] ~= myToken then
			return
		end
		if
			player:GetAttribute(Attr.Player.Grabbed) == true
			or isStunned(player)
			or CombatCommon.paused()
			or not rootOf(player)
		then
			cancelOverDrive(player)
			return
		end
		player:SetAttribute(Attr.Player.OverDriveCharging, false)
		player:SetAttribute(Attr.Player.OverDriveChargeStart, 0)
		refreshWalkSpeed(player)

		releaseOverDrive(player, myToken, initialFacing, lvlScale, chosenTargets)
	end)
end

--=============================================================================
-- Drafted abilities that share the `UseAbility` remote (docs/abilities.md)
--=============================================================================

-- Every living player within `radius` of `position`, the caster included.
local function playersNear(position: Vector3, radius: number): { Player }
	local found: { Player } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other:GetAttribute(Attr.Player.Downed) == true then
			continue
		end
		local root = rootOf(other)
		if root and Melee.inRadius(position, root.Position, radius) then
			table.insert(found, other)
		end
	end
	return found
end

local function buffed(player: Player, base: number, t: number): number
	return base
		* DropBuffs.damageMultiplier(player:GetAttribute(Attr.Player.DamageBuffUntil), t, Config.BUFF_DAMAGE_MULTIPLIER)
end

-- How long what `player` casts at `level` lasts, their skill tree included.
local function abilityDuration(player: Player, base: number, level: number): number
	local levelled = base * (1 + (level - 1) * Config.ABILITY_DURATION_LEVEL_STEP)
	return levelled * (1 + PermanentStats.of(player).abilityDuration)
end

-- Plays a shared ability's cast cue for observing clients only: the caster already predicted the
-- exact same `CombatAudio.abilityCastCue(abilityId)` immediately on input (`Effects/AbilityVfx`).
local function broadcastAbilityCastSfx(player: Player, abilityId: string, position: Vector3)
	local cue = CombatAudio.abilityCastCue(abilityId)
	if cue then
		broadcastOthers(player, cue, position)
	end
end

-- Slows every enemy standing on `seal` until shortly after its next refresh. Returns whether any was.
local function slowOnSeal(seal: Types.FrostSeal, t: number, enemyList: { Enemy }): boolean
	local caught = false
	for _, enemy in ipairs(enemyList) do
		if
			not enemy.dead
			and enemy.body.Parent
			and Melee.inRadius(seal.position, enemy.body.Position, seal.radius + enemy.radius)
		then
			caught = true
			ctx.enemies.holdSlow(enemy, Config.FROST_SEAL_SLOW, t + Config.FROST_SEAL_LINGER_SECONDS)
		end
	end
	return caught
end

-- Each handler runs once the shared checks (ability owned, not grabbed/stunned/blocking, off
-- cooldown) have passed and the cooldown has started. `level` (1..3) scales damage/heal/duration.
local ABILITY_HANDLERS: { [string]: (Player, BasePart, Vector3, number, number) -> () } = {
	-- Rugido: primal war cry that stuns every enemy in radius (canceling windups/grabs) and grants
	-- the caster a +50% damage buff (`DamageBuffUntil`, scaled by ability level).
	taunt = function(player, root, facing, t, level)
		local buffUntil = t + abilityDuration(player, Config.TAUNT_DAMAGE_BUFF_DURATION, level)
		local currentBuff = player:GetAttribute(Attr.Player.DamageBuffUntil)
		if type(currentBuff) ~= "number" or buffUntil > currentBuff then
			player:SetAttribute(Attr.Player.DamageBuffUntil, buffUntil)
		end
		local shockDamage = buffed(player, Config.TAUNT_DAMAGE * abilityDamageScale(level), t)
		applyAreaHit({
			player = player,
			origin = root.Position,
			volume = {
				shape = "radius",
				facing = facing,
				range = Config.TAUNT_RADIUS,
			},
			damage = shockDamage,
			tier = "medium",
			styleEvent = "ability",
			move = "taunt",
			beforeHit = function(enemy)
				ctx.enemies.stun(enemy, Config.TAUNT_STUN_DURATION)
			end,
			afterSweep = function()
				broadcastAnimOthers(player, "taunt")
				broadcastAbilityCastSfx(player, "taunt", root.Position)
				Remotes.CombatVfx:FireAllClients("taunt", player, Config.TAUNT_RADIUS)
			end,
		})
	end,

	-- Coraza: personal armored self-buff cutting ALL incoming damage by 50% (see `buffReduction`).
	bulwark = function(player, root, _facing, t, level)
		local duration = abilityDuration(player, Config.BULWARK_DURATION, level)
		player:SetAttribute(Attr.Player.BulwarkUntil, t + duration)
		broadcastAnimOthers(player, "bulwark")
		broadcastAbilityCastSfx(player, "bulwark", root.Position)
		Remotes.CombatVfx:FireAllClients("bulwark", player, duration)
	end,

	-- Vórtice: throws twin spinning boomerang daggers forward that pierce enemies and curve back to the caster.
	execute = function(player, root, facing, t, level)
		local scale = abilityDamageScale(level)
		local startPos = Vector3.new(root.Position.X, BOOMERANG_HEIGHT, root.Position.Z)
		local clamped = Arena.clamp(startPos + facing * Config.BOOMERANG_RANGE, Config.ROOM_SIZE, BOOMERANG_WALL_MARGIN)
		local apexPos = Vector3.new(clamped.X, BOOMERANG_HEIGHT, clamped.Z)
		table.insert(boomerangs, {
			owner = player,
			startPos = startPos,
			apexPos = apexPos,
			startedAt = t,
			outSeconds = Config.BOOMERANG_OUT_SECONDS,
			returnSeconds = Config.BOOMERANG_RETURN_SECONDS,
			outDamage = buffed(player, Config.BOOMERANG_OUT_DAMAGE * scale, t),
			returnDamage = buffed(player, Config.BOOMERANG_RETURN_DAMAGE * scale, t),
			hitOut = {},
			hitBack = {},
		})
		broadcastAbilityCastSfx(player, "execute", root.Position)
		broadcastAnimOthers(player, "attack", Config.COMBO_HITS)
		Remotes.CombatVfx:FireAllClients("boomerang", player, startPos, apexPos)
	end,

	-- Santuario: drops a persistent 10 s healing zone on the floor that steadily heals every player passing through.
	healPulse = function(player, root, _facing, t, level)
		local scale = abilityDamageScale(level)
		-- Levels make Santuario heal more, not last longer, so its duration is always level 1's.
		local duration = abilityDuration(player, Config.HEAL_ZONE_DURATION, 1)
		local floorPoint = Vector3.new(root.Position.X, 0, root.Position.Z)
		for _, other in ipairs(playersNear(floorPoint, Config.HEAL_ZONE_RADIUS)) do
			heal(other, Config.HEAL_ZONE_INITIAL_BURST * scale, player)
		end
		table.insert(healZones, {
			owner = player,
			position = floorPoint,
			radius = Config.HEAL_ZONE_RADIUS,
			untilAt = t + duration,
			nextTickAt = t + Config.HEAL_ZONE_TICK_SECONDS,
			healScale = scale,
		})
		broadcastAnimOthers(player, "healPulse")
		broadcastAbilityCastSfx(player, "healPulse", root.Position)
		Remotes.CombatVfx:FireAllClients("healZone", floorPoint, Config.HEAL_ZONE_RADIUS, duration)
	end,

	-- Barrera: wraps every living player in a 100%-absorbing stained-glass barrier with its own
	-- HP pool (scaled by ability level) that blocks enemies outside `PROTECT_BARRIER_RADIUS`.
	protectField = function(player, root, _facing, t, level)
		local duration = abilityDuration(player, Config.PROTECT_BUFF_DURATION, level)
		local untilAt = t + duration
		local maxShield = math.round(Config.PROTECT_BARRIER_HP * abilityDamageScale(level))
		for _, other in ipairs(Players:GetPlayers()) do
			if other:GetAttribute(Attr.Player.Downed) ~= true and rootOf(other) then
				local current = other:GetAttribute(Attr.Player.ProtectBuffUntil)
				local stillActive = type(current) == "number" and t < current
				if not stillActive or untilAt > current then
					other:SetAttribute(Attr.Player.ProtectBuffUntil, untilAt)
				end
				local curMax = if stillActive then other:GetAttribute(Attr.Player.ProtectShieldMaxHP) else 0
				local curHp = if stillActive then other:GetAttribute(Attr.Player.ProtectShieldHP) else 0
				local nextMax = if type(curMax) == "number" and curMax > maxShield then curMax else maxShield
				local nextHp = if type(curHp) == "number" and curHp > maxShield then curHp else maxShield
				other:SetAttribute(Attr.Player.ProtectShieldMaxHP, nextMax)
				other:SetAttribute(Attr.Player.ProtectShieldHP, nextHp)
			end
		end
		broadcastAnimOthers(player, "protectField")
		broadcastAbilityCastSfx(player, "protectField", root.Position)
		Remotes.CombatVfx:FireAllClients("protectBuff", duration, player)
	end,

	-- Repulsión: expanding shockwave that damages, shoves away, and hard-stuns every enemy around the caster.
	shockwave = function(player, root, facing, t, level)
		local damage = buffed(player, Config.SHOCKWAVE_DAMAGE * abilityDamageScale(level), t)
		applyAreaHit({
			player = player,
			origin = root.Position,
			volume = {
				shape = "radius",
				facing = facing,
				range = Config.SHOCKWAVE_RADIUS,
			},
			damage = damage,
			tier = "heavy",
			styleEvent = "ability",
			move = "shockwave",
			afterHit = function(enemy)
				local away = Melee.flat(enemy.body.Position - root.Position) or Melee.flat(root.CFrame.LookVector)
				if away then
					ctx.enemies.shove(enemy, {
						direction = away,
						distance = Config.SHOCKWAVE_PUSH_DISTANCE,
						seconds = Config.SHOCKWAVE_PUSH_SECONDS,
						slowFactor = Config.SHOCKWAVE_SLOW_FACTOR,
						slowUntil = t + Config.SHOCKWAVE_SLOW_SECONDS,
					})
				end
				ctx.enemies.stun(enemy, Config.SHOCKWAVE_STUN_DURATION)
			end,
			afterSweep = function()
				broadcastAnimOthers(player, "shockwave")
				broadcastAbilityCastSfx(player, "shockwave", root.Position)
				Remotes.CombatVfx:FireAllClients("shockwave", root.Position, Config.SHOCKWAVE_RADIUS)
			end,
		})
	end,

	-- Lanza de Luz: a lance thrown straight ahead that pierces every enemy in its line.
	lightLance = function(player, root, facing, t, level)
		local origin = root.Position
		applyAreaHit({
			player = player,
			origin = origin,
			volume = {
				shape = "corridor",
				facing = facing,
				range = Config.LIGHT_LANCE_RANGE,
				halfWidth = Config.LIGHT_LANCE_WIDTH / 2,
			},
			damage = buffed(player, Config.LIGHT_LANCE_DAMAGE * abilityDamageScale(level), t),
			tier = "heavy",
			styleEvent = "ability",
			move = "lightLance",
			afterSweep = function()
				broadcastAnimOthers(player, "lightLance")
				broadcastAbilityCastSfx(player, "lightLance", origin)
				Remotes.CombatVfx:FireAllClients("lightLance", player, origin, facing, Config.LIGHT_LANCE_RANGE)
			end,
		})
	end,

	-- Sello de Escarcha: a zone at the caster's feet that slows every enemy standing on it. It does
	-- no damage, so levels make it last longer.
	frostSeal = function(player, root, _facing, t, level)
		local duration = abilityDuration(player, Config.FROST_SEAL_DURATION, level)
		local seal: Types.FrostSeal = {
			position = Vector3.new(root.Position.X, 0, root.Position.Z),
			radius = Config.FROST_SEAL_RADIUS,
			untilAt = t + duration,
			nextTickAt = t + Config.FROST_SEAL_TICK_SECONDS,
		}
		table.insert(frostSeals, seal)
		if slowOnSeal(seal, t, ctx.enemies.list()) then
			awardAction(player, "ability", "frostSeal")
		end
		broadcastAnimOthers(player, "frostSeal")
		broadcastAbilityCastSfx(player, "frostSeal", root.Position)
		Remotes.CombatVfx:FireAllClients("frostSeal", seal.position, seal.radius, duration)
	end,

	-- Guadaña de Peste: a wide cut in front that poisons whoever it hits, in the caster's name.
	plagueScythe = function(player, root, facing, t, level)
		local origin = root.Position
		local scale = abilityDamageScale(level)
		applyAreaHit({
			player = player,
			origin = origin,
			volume = {
				shape = "arc",
				facing = facing,
				range = Config.PLAGUE_SCYTHE_RANGE,
				arc = Config.PLAGUE_SCYTHE_ARC,
			},
			damage = buffed(player, Config.PLAGUE_SCYTHE_DAMAGE * scale, t),
			tier = "medium",
			styleEvent = "ability",
			move = "plagueScythe",
			afterHit = function(enemy)
				local untilAt = t + Config.PLAGUE_SCYTHE_POISON_SECONDS
				ctx.enemies.poison(enemy, Config.PLAGUE_SCYTHE_POISON_DPS * scale, untilAt, player)
			end,
			afterSweep = function()
				broadcastAnimOthers(player, "plagueScythe")
				broadcastAbilityCastSfx(player, "plagueScythe", origin)
				Remotes.CombatVfx:FireAllClients("plagueScythe", player, origin, facing, Config.PLAGUE_SCYTHE_RANGE)
			end,
		})
	end,
}

-- Remote "UseAbility": every drafted ability outside the legacy dedicated spin/stinger/overdrive
-- remotes. The contract checked the shapes; this verifies slot ownership
-- and cooldown, applies level & haste scaling, then runs the handler.
function CombatAbilities.useAbility(player: Player, abilityId: string, aim: Vector3)
	local handler = ABILITY_HANDLERS[abilityId]
	local ability = Config.ABILITIES[abilityId]
	local readyAttribute = if ability then ability.readyAttribute else nil
	if not handler or not ability or not readyAttribute then
		return
	end
	local cast = tryBeginAbilityCast(player, abilityId, readyAttribute, ability.cooldown, aim)
	if not cast then
		return
	end
	handler(player, cast.root, cast.facing, cast.t, cast.level)
end

--=============================================================================
-- Per-Heartbeat steps, called from the combat tick after the melee hitboxes. They read the
-- `boomerangs` / `healZones` / `frostSeals` locals, never the context, because they run every frame.
--=============================================================================

-- Vórtice boomerang daggers (outbound slice + live-homing return slice).
function CombatAbilities.stepBoomerangs(t: number, enemyList: { Enemy })
	for i = #boomerangs, 1, -1 do
		local b = boomerangs[i]
		local elapsed = t - b.startedAt
		local progress: number
		local returning = false
		if elapsed <= b.outSeconds then
			progress = elapsed / math.max(b.outSeconds, 0.05)
		else
			returning = true
			progress = 1 + (elapsed - b.outSeconds) / math.max(b.returnSeconds, 0.05)
		end
		if progress >= 2 or not b.owner.Parent then
			table.remove(boomerangs, i)
			continue
		end
		local casterRoot = rootOf(b.owner)
		local casterPos = if casterRoot
			then Vector3.new(casterRoot.Position.X, BOOMERANG_HEIGHT, casterRoot.Position.Z)
			else b.startPos
		local pos = Abilities.boomerangPosition(b.startPos, b.apexPos, casterPos, progress)
		local hitSet = if returning then b.hitBack else b.hitOut
		local baseDmg = if returning then b.returnDamage else b.outDamage
		for _, enemy in ipairs(enemyList) do
			if
				not enemy.dead
				and not hitSet[enemy]
				and Melee.inRadius(pos, enemy.body.Position, Config.BOOMERANG_HIT_RADIUS + enemy.radius)
			then
				if next(b.hitOut) == nil and next(b.hitBack) == nil then
					awardAction(b.owner, "ability", "execute")
				end
				hitSet[enemy] = true
				local spec = enemy.spec or {}
				hitEnemy(b.owner, enemy, Abilities.executeDamage(baseDmg, enemy.health, spec.health or 1), pos)
				Remotes.CombatSfx:FireAllClients("playerHit", enemy.body.Position)
			end
		end
	end
end

-- Persistent 10 s Santuario healing zones.
function CombatAbilities.stepHealZones(t: number)
	for i = #healZones, 1, -1 do
		local zone = healZones[i]
		if t >= zone.untilAt then
			table.remove(healZones, i)
		elseif t >= zone.nextTickAt then
			zone.nextTickAt += Config.HEAL_ZONE_TICK_SECONDS
			local healTick = Config.HEAL_ZONE_HEAL_PER_SECOND * Config.HEAL_ZONE_TICK_SECONDS * (zone.healScale or 1)
			for _, other in ipairs(playersNear(zone.position, zone.radius)) do
				heal(other, healTick, zone.owner)
			end
		end
	end
end

-- Sello de Escarcha seals. The next refresh counts from this one, not from the last one due: after a
-- pause there is nothing to catch up on.
function CombatAbilities.stepFrostSeals(t: number, enemyList: { Enemy })
	for i = #frostSeals, 1, -1 do
		local seal = frostSeals[i]
		if t >= seal.untilAt then
			table.remove(frostSeals, i)
		elseif t >= seal.nextTickAt then
			seal.nextTickAt = t + Config.FROST_SEAL_TICK_SECONDS
			slowOnSeal(seal, t, enemyList)
		end
	end
end

return CombatAbilities
