--!strict
--[[
	How a player's attack reaches an enemy: `hitEnemy` (the upgrade multiplier and crit roll every
	hit goes through), the lingering server-authoritative melee hitboxes and their per-Heartbeat
	step, and the one-shot area sweep the abilities use. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Abilities = require(Shared.features.combat.Abilities)
local Melee = require(Shared.features.combat.Melee)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Overcharge = require(Shared.features.style.Overcharge)

local CombatCommon = require(script.Parent.CombatCommon)
local CombatDebug = require(script.Parent.CombatDebug)
local CombatModifiers = require(script.Parent.CombatModifiers)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type HitTier = Types.HitTier
type ActiveHitbox = Types.ActiveHitbox

-- Cosmetic: the shortest life the debug HitboxVisualizer is told a hitbox has, so a zero-length
-- one still draws for a frame.
local MIN_HITBOX_BROADCAST_SECONDS = 0.04

local now = CombatCommon.now
local rootOf = CombatCommon.rootOf
local isStunned = CombatCommon.isStunned
local emitDebugLog = CombatDebug.emit

local CombatHits = {}

local ctx: Types.Context = nil :: any
local activeHitboxes: { ActiveHitbox } = nil :: any

function CombatHits.init(context: Types.Context)
	ctx = context
	activeHitboxes = context.activeHitboxes
end

-- Cancels any lingering melee hitboxes owned by `player` (e.g. when dash-canceling, blocking,
-- stunned, grabbed, starting a new swing, respawning, or resetting).
function CombatHits.cancelActiveHitboxes(player: Player)
	local removed = false
	for i = #activeHitboxes, 1, -1 do
		if activeHitboxes[i].owner == player then
			table.remove(activeHitboxes, i)
			removed = true
		end
	end
	if removed then
		Remotes.CombatVfx:FireAllClients("hitboxEnd", player)
	end
end

-- A team combo (CD-04): hitting an enemy that another player put in hitstun moments ago.
local function isTeamCombo(player: Player, enemy: Enemy): boolean
	local last = ctx.lastHitBy[enemy]
	local model = enemy.model
	return last ~= nil
		and last.player ~= player
		and now() - last.at <= Config.STYLE_TEAM_COMBO_WINDOW
		and model ~= nil
		and model:GetAttribute(Attr.Enemy.Phase) == "hitstun"
end

-- Reports the style an action earns, once, on its first connect.
local function awardAction(player: Player, styleEvent: string?, move: string?)
	local onStyle = ctx.onStyle
	if onStyle and styleEvent then
		onStyle(player, styleEvent, move)
	end
end
CombatHits.awardAction = awardAction

-- Every hit a player lands goes through here: the upgrade damage multiplier and crit roll.
-- `tier` picks the enemy's hitstun and knockback (see docs/combat.md); a caller that bypasses this
-- skips the upgrades. Returns `(killed, armored)` so the attacker gets hitstop / auto-retarget
-- confirmation.
local function hitEnemy(
	player: Player,
	enemy: Enemy,
	damage: number,
	from: Vector3,
	tier: HitTier?,
	trueDamage: boolean?
): (boolean, boolean)
	local wasAlive = not enemy.dead and enemy.health > 0
	-- Read before the damage: the hit that breaks an elite's armour still lands on armour.
	local eliteArmored = ctx.enemies.isArmored(enemy)
	local armored = (enemy.spec ~= nil and enemy.spec.isBoss == true) or eliteArmored
	local teamCombo = isTeamCombo(player, enemy)
	local critMult = Abilities.critMultiplier(CombatModifiers.upgradeCritChance(player), math.random())
	local finalDamage = damage
		* CombatModifiers.upgradeDamageMult(player)
		* critMult
		* CombatModifiers.debugDamageMult(player)
		* Overcharge.damageMult(
			player:GetAttribute(Attr.Player.OverchargeUntil),
			player:GetAttribute(Attr.Player.OverchargeBonus),
			now()
		)
	if trueDamage == true then
		finalDamage = math.max(finalDamage, damage)
	end
	ctx.currentAttacker = player
	ctx.enemies.damage(enemy, finalDamage, {
		tier = tier or "light",
		sourcePos = from,
		trueDamage = trueDamage,
		armorMult = 1 + PermanentStats.of(player).eliteArmorDamage,
	})
	ctx.currentAttacker = nil
	local killed = wasAlive and (enemy.dead == true or enemy.health <= 0)
	ctx.lastHitBy[enemy] = { player = player, at = now() }
	local onStyle = ctx.onStyle
	if onStyle then
		if eliteArmored and not killed and not ctx.enemies.isArmored(enemy) then
			onStyle(player, "armorBreak")
		end
		if teamCombo then
			onStyle(player, "teamCombo")
		end
	end
	local targetLabel = (enemy.weapon or enemy.kind)
	emitDebugLog(
		"HIT",
		`{targetLabel}: {math.floor(finalDamage + 0.5)} dmg ({tier or "light"}){if killed then " [KILL]" else ""}`,
		"hit",
		player
	)
	return killed, armored
end
CombatHits.hitEnemy = hitEnemy

-- Tells the attacking client that its swing/skill connected so it can trigger tactile hitstop,
-- impact sparks, faster hit-confirm cancelAt, and kill auto-retargeting.
local function notifyHitConfirm(player: Player, tier: HitTier, hitPos: Vector3, anyKilled: boolean, allArmored: boolean)
	Remotes.CombatVfx:FireClient(player, "hitConfirm", tier, hitPos, anyKilled, allArmored)
end

-- Evaluates one Heartbeat tick of a lingering active melee hitbox. Every living enemy entering
-- the hitbox across `[startedAt, endsAt]` is hit at most once per swing (`hitSet`). Returns false
-- when the hitbox has expired or its owner was interrupted.
local function evaluateActiveHitbox(hb: ActiveHitbox, t: number, enemyList: { Enemy }): boolean
	local player = hb.owner
	if
		not player.Parent
		or player:GetAttribute(Attr.Player.Grabbed) == true
		or player:GetAttribute(Attr.Player.Blocking) == true
		or isStunned(player, t)
	then
		Remotes.CombatVfx:FireAllClients("hitboxEnd", player)
		return false
	end
	local root = rootOf(player)
	if not root then
		Remotes.CombatVfx:FireAllClients("hitboxEnd", player)
		return false
	end

	local origin = hb.fixedOrigin or root.Position
	local frameHitAt: Vector3? = nil
	local frameAnyKilled = false
	local frameAllArmored = true
	local frameFirst: Enemy? = nil
	-- Infusions (CD-09) ride on the basic combo only, never on abilities or the heavy.
	local comboStep = if hb.move then tonumber(string.match(hb.move, "^combo(%d)$")) else nil
	for _, enemy in ipairs(enemyList) do
		if
			not enemy.dead
			and not hb.hitSet[enemy]
			and Melee.inHitbox(hb, origin, enemy.body.Position, enemy.radius)
		then
			hb.hitSet[enemy] = true
			frameHitAt = frameHitAt or enemy.body.Position
			local killed, armored = hitEnemy(player, enemy, hb.damage, origin, hb.tier)
			frameFirst = frameFirst or enemy
			local onComboHit = ctx.onComboHit
			if comboStep and onComboHit then
				onComboHit(player, enemy)
			end
			frameAnyKilled = frameAnyKilled or killed
			frameAllArmored = frameAllArmored and armored
			if hb.pushDistance and hb.pushDistance > 0 then
				local away = Melee.flat(enemy.body.Position - origin) or hb.facing
				ctx.enemies.shove(enemy, {
					direction = away,
					distance = hb.pushDistance,
					seconds = Config.HITBOX_PUSH_SECONDS,
				})
			end
			if hb.stunDuration and hb.stunDuration > 0 then
				ctx.enemies.stun(enemy, hb.stunDuration)
			end
		end
	end

	if frameHitAt then
		if not hb.notifiedHit then
			hb.notifiedHit = true
			Remotes.CombatSfx:FireAllClients("playerHit", frameHitAt)
			awardAction(player, hb.styleEvent, hb.move)
			local onComboConnect = ctx.onComboConnect
			if comboStep and onComboConnect and frameFirst then
				onComboConnect(player, comboStep, frameFirst)
			end
		end
		notifyHitConfirm(player, hb.tier, frameHitAt, frameAnyKilled, frameAllArmored)
	end

	return t < hb.endsAt
end

-- Steps every lingering hitbox once; the first thing the combat Heartbeat does. Reads the
-- `activeHitboxes` local, never the context, because this runs every frame.
function CombatHits.stepActiveHitboxes(t: number, enemyList: { Enemy })
	for i = #activeHitboxes, 1, -1 do
		local hb = activeHitboxes[i]
		-- A hit can stun players (the Flagelante's last discharge), which cancels their hitboxes and
		-- moves the rest of the list while we walk it.
		if hb and not evaluateActiveHitbox(hb, t, enemyList) then
			local index = table.find(activeHitboxes, hb)
			if index then
				table.remove(activeHitboxes, index)
			end
		end
	end
end

-- Spawns a lingering server-authoritative active hitbox (arc / radius / corridor), broadcasts
-- its exact shape & duration for the debug HitboxVisualizer (including air whiffs), evaluates
-- frame 0 immediately, and queues it for subsequent Heartbeat ticks until `endsAt`.
function CombatHits.spawnActiveHitbox(spec: Types.HitboxSpec)
	local startedAt = spec.startedAt or now()
	local hb: ActiveHitbox = {
		owner = spec.owner,
		shape = spec.shape,
		facing = spec.facing,
		fixedOrigin = spec.fixedOrigin,
		range = spec.range,
		arc = if spec.arc ~= nil then spec.arc elseif spec.shape == "radius" then 360 else 0,
		halfWidth = spec.halfWidth or 0,
		damage = spec.damage,
		tier = spec.tier,
		startedAt = startedAt,
		endsAt = startedAt + spec.duration,
		hitSet = {},
		notifiedHit = false,
		pushDistance = spec.pushDistance,
		stunDuration = spec.stunDuration,
		styleEvent = spec.styleEvent,
		move = spec.move,
	}
	CombatHits.cancelActiveHitboxes(hb.owner)
	local root = rootOf(hb.owner)
	local visualOrigin = hb.fixedOrigin or (if root then root.Position else Vector3.zero)
	local duration = math.max(hb.endsAt - hb.startedAt, MIN_HITBOX_BROADCAST_SECONDS)
	Remotes.CombatVfx:FireAllClients(
		"hitboxActive",
		hb.owner,
		hb.shape,
		visualOrigin,
		hb.facing,
		hb.range,
		if hb.shape == "corridor" then hb.halfWidth else hb.arc,
		duration,
		hb.fixedOrigin ~= nil
	)
	local onBreakProps = ctx.onBreakProps
	if onBreakProps then
		onBreakProps(hb.owner, visualOrigin, hb)
	end
	if evaluateActiveHitbox(hb, hb.startedAt, ctx.enemies.list()) then
		table.insert(activeHitboxes, hb)
	end
end

export type AreaHitSpec = {
	player: Player,
	origin: Vector3,
	volume: Melee.HitboxVolume,
	damage: number,
	tier: HitTier,
	beforeHit: ((Enemy) -> ())?,
	afterHit: ((Enemy) -> ())?,
	afterSweep: (() -> ())?,
	styleEvent: string?,
	move: string?,
}

-- Sweeps every enemy inside `spec.volume`, applies damage and optional per-enemy hooks, runs
-- `afterSweep` (for ability VFX/SFX that fire before hit-confirm), and emits hit feedback once.
function CombatHits.applyAreaHit(spec: AreaHitSpec)
	local hitAt: Vector3? = nil
	local anyKilled = false
	local allArmored = true
	for _, enemy in ipairs(ctx.enemies.list()) do
		if
			not enemy.dead
			and enemy.body.Parent
			and Melee.inHitbox(spec.volume, spec.origin, enemy.body.Position, enemy.radius)
		then
			hitAt = hitAt or enemy.body.Position
			if spec.beforeHit then
				spec.beforeHit(enemy)
			end
			local killed, armored = hitEnemy(spec.player, enemy, spec.damage, spec.origin, spec.tier)
			anyKilled = anyKilled or killed
			allArmored = allArmored and armored
			if spec.afterHit then
				spec.afterHit(enemy)
			end
		end
	end
	local onBreakProps = ctx.onBreakProps
	if onBreakProps then
		onBreakProps(spec.player, spec.origin, spec.volume)
	end
	if spec.afterSweep then
		spec.afterSweep()
	end
	if hitAt then
		Remotes.CombatSfx:FireAllClients("playerHit", hitAt)
		awardAction(spec.player, spec.styleEvent, spec.move)
		notifyHitConfirm(spec.player, spec.tier, hitAt, anyKilled, allArmored)
	end
end

return CombatHits
