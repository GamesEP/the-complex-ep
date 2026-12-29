--!strict
--[[
	Expanded specialist & upgraded-enemy server mechanics:
	  - Caballero de la Ventisca (`frostKnight`): Aliento de Glaciar, Muro de Carámbanos,
	    reactive Novas del Relicario, front resistance, and shatterable back reliquary weakpoint.
	  - Nigromante del Osario (`necromancer`): Alzar de las Grietas (`skeleton`), Descarga Necrótica
	    homing bolts, Vínculo de Hueso ally shields, and Paso Espectral teleport + obscuring smoke.
	  - Alquimista de la Peste (`area`): Rociada de Miasma, Niebla de Esporas, and back-flask
	    Reacción en Cadena instant detonation (3-vial corrosive bombardment lives in `Hazards`).
	  - Upgraded Gothic & weapon-variant mechanics: Gargoyle Petrify, Inquisitor Smoke Decoy,
	    Preacher Blinding Flash, Contact Death Arc, Colossus Seismic Stomp, Hound Pack Instinct,
	    Exploder Unstable Fuse, Dual Cross Slash, Axe Unarmed Fury, Shotgun Butt-Stroke, and
	    Minigun Overheat Steam.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local DifficultyScaling = require(Shared.features.enemies.DifficultyScaling)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Tactics = require(Shared.features.enemies.Tactics)

local Common = require(script.Parent.Common)
local Hazards = require(script.Parent.Hazards)
local Projectiles = require(script.Parent.Projectiles)
local SynergyDirector = require(script.Parent.SynergyDirector)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type HitInfo = Types.HitInfo
type StepContext = Types.StepContext
type TargetEntry = Types.TargetEntry

type IceWall = {
	model: Model,
	position: Vector3,
	radius: number,
	expiresAt: number,
}

type SmokeDecoy = {
	model: Model,
	expiresAt: number,
}

type PendingBlast = {
	origin: Vector3,
	radius: number,
	height: number,
	damage: number,
	enemyDamage: number,
	color: Color3,
	detonateAt: number,
}

local ExpandedActions = {}

local board: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any
local grid: typeof(board.grid) = nil :: any

local iceWalls: { IceWall } = {}
local smokeDecoys: { SmokeDecoy } = {}
local pendingBlasts: { PendingBlast } = {}

local flatDirTo = Common.flatDirTo

function ExpandedActions.init(context: Types.Context)
	board = context
	enemies = context.enemies
	grid = context.grid
end

function ExpandedActions.hasPendingBlasts(): boolean
	return #pendingBlasts > 0
end

function ExpandedActions.clear()
	for _, wall in ipairs(iceWalls) do
		if wall.model.Parent then
			wall.model:Destroy()
		end
	end
	table.clear(iceWalls)
	for _, decoy in ipairs(smokeDecoys) do
		if decoy.model.Parent then
			decoy.model:Destroy()
		end
	end
	table.clear(smokeDecoys)
	table.clear(pendingBlasts)
end

--=============================================================================
-- Board props: Ice Walls, Smoke Decoys, Pending Unstable Fuses
--=============================================================================

function ExpandedActions.hitsIceWall(position: Vector3, radius: number): boolean
	for _, wall in ipairs(iceWalls) do
		local dx = position.X - wall.position.X
		local dz = position.Z - wall.position.Z
		local reach = wall.radius + radius
		if dx * dx + dz * dz <= reach * reach then
			return true
		end
	end
	return false
end

function ExpandedActions.spawnSmokeDecoy(position: Vector3, lookAtPos: Vector3, t: number)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild("SmokeDecoy")
	if not template or not template:IsA("Model") then
		return
	end
	local clone = template:Clone()
	local flatLook = Vector3.new(lookAtPos.X, position.Y, lookAtPos.Z)
	local cf = if (flatLook - position).Magnitude > 1e-3
		then CFrame.lookAt(position, flatLook)
		else CFrame.new(position)
	clone:PivotTo(CFrame.new(position.X, 0, position.Z) * cf.Rotation)
	clone.Parent = board.folder
	table.insert(smokeDecoys, {
		model = clone,
		expiresAt = t + Config.INQUISITOR_DECOY_DURATION,
	})
end

local function detonatePendingBlast(blast: PendingBlast, list: { TargetEntry })
	for _, target in ipairs(list) do
		if Hitbox.inEllipsoid(blast.origin, target.root.Position, blast.radius, blast.height) then
			board.hurt(
				target.player,
				blast.damage,
				{ canBlock = true, canParry = false, heavy = true, origin = blast.origin }
			)
		end
	end
	local candidates = grid:queryRadius(blast.origin.X, blast.origin.Z, blast.radius + board.maxEnemyRadius)
	for _, other in ipairs(candidates) do
		if not other.dead then
			local halfH = other.spec.size.Y / 2
			if
				Hitbox.inEllipsoid(blast.origin, other.body.Position, blast.radius + other.radius, blast.height + halfH)
			then
				board.api.damage(other, blast.enemyDamage, { tier = "heavy", sourcePos = blast.origin })
			end
		end
	end
	Remotes.EnemyAnim:FireAllClients("explosion", blast.origin, blast.radius, blast.color)
	Remotes.CombatSfx:FireAllClients("enemyExploderBlast", blast.origin)
end

function ExpandedActions.step(list: { TargetEntry }, t: number)
	for i = #iceWalls, 1, -1 do
		local wall = iceWalls[i]
		if t >= wall.expiresAt then
			Common.burst(wall.position + Vector3.new(0, 3, 0), 3.4, Color3.fromRGB(165, 240, 255))
			if wall.model.Parent then
				wall.model:Destroy()
			end
			table.remove(iceWalls, i)
		end
	end
	for i = #smokeDecoys, 1, -1 do
		local decoy = smokeDecoys[i]
		if t >= decoy.expiresAt then
			if decoy.model.Parent then
				decoy.model:Destroy()
			end
			table.remove(smokeDecoys, i)
		end
	end
	for i = #pendingBlasts, 1, -1 do
		local blast = pendingBlasts[i]
		if t >= blast.detonateAt then
			table.remove(pendingBlasts, i)
			board.attackerKind = "exploder"
			detonatePendingBlast(blast, list)
		end
	end
end

--=============================================================================
-- Minigun Overheat Steam & Per-Enemy Passive Tick
--=============================================================================

function ExpandedActions.triggerMinigunOverheat(enemy: Enemy, t: number)
	local atk = Common.activePhaseSpec(enemy).attacksById.rangedFire
	local dur = (atk and atk.params.overheatDuration) or 1.0
	local rad = (atk and atk.params.overheatRadius) or 5.0
	enemy.overheatUntil = t + dur
	enemy.overheatNextTickAt = t
	enemy.model:SetAttribute(Attr.Enemy.Overheating, true)
	Remotes.EnemyAnim:FireAllClients("minigunSteam", enemy.body.Position, rad, dur)
	Remotes.CombatSfx:FireAllClients("enemyMinigunSteam", enemy.body.Position)
end

-- Returns `(skipStep, speedMultiplier)` for passive timers & pack/weapon bonuses.
function ExpandedActions.stepEnemyPassives(
	enemy: Enemy,
	list: { TargetEntry },
	target: TargetEntry?,
	t: number
): (boolean, number)
	if enemy.smokeCloakUntil > 0 and t >= enemy.smokeCloakUntil then
		enemy.smokeCloakUntil = 0
		enemy.model:SetAttribute(Attr.Enemy.SmokeCloaked, false)
	end

	-- Minigun Sobrecalentamiento hot-steam vent around self for 1 s after a 6-round burst.
	if enemy.overheatUntil > 0 then
		if t >= enemy.overheatUntil then
			enemy.overheatUntil = 0
			enemy.model:SetAttribute(Attr.Enemy.Overheating, false)
		elseif t >= enemy.overheatNextTickAt then
			enemy.overheatNextTickAt = t + 0.45
			local atk = Common.activePhaseSpec(enemy).attacksById.rangedFire
			local rad = (atk and atk.params.overheatRadius) or 5.0
			local dmg = DifficultyScaling.extraDamage(enemy.spec, (atk and atk.params.overheatDamage) or 4)
			local pos = enemy.body.Position
			for _, candidate in ipairs(list) do
				if Hitbox.inEllipsoid(pos, candidate.root.Position, rad + enemy.radius * 0.5, 4.5) then
					board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
				end
			end
		end
	end

	-- Centinela Gárgola: Piel de Piedra / Petrifacción holds grounded for 2 s, then heals 8 HP.
	if enemy.petrifiedUntil > 0 then
		if t < enemy.petrifiedUntil then
			return true, 1
		end
		enemy.petrifiedUntil = 0
		enemy.model:SetAttribute(Attr.Enemy.Petrified, false)
		local healed = math.min(enemy.spec.health, enemy.health + Config.GARGOYLE_PETRIFY_HEAL)
		enemy.health = healed
		enemy.model:SetAttribute(Attr.Enemy.Health, healed)
		enemy.fill.Size = UDim2.fromScale(math.clamp(healed / enemy.spec.health, 0, 1), 1)
		local baseY = Common.enemyBaseY(enemy)
		local p = enemy.body.Position
		Common.moveEnemy(enemy, CFrame.new(p.X, baseY, p.Z) * enemy.body.CFrame.Rotation)
		Common.burst(Vector3.new(p.X, baseY, p.Z), 3.2, Color3.fromRGB(165, 225, 175))
	end

	-- Centinela de Hacha: Furia Desarmada throws rapid unarmed punches while sprinting to its axe.
	if enemy.weapon == "axe" and enemy.state.phase == "axeRetrieve" and target and t >= enemy.unarmedPunchReadyAt then
		local pos = enemy.body.Position
		if Hitbox.inEllipsoid(pos, target.root.Position, Config.AXE_UNARMED_PUNCH_RANGE, 4.2) then
			enemy.unarmedPunchReadyAt = t + Config.AXE_UNARMED_PUNCH_COOLDOWN
			Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", pos)
			if enemy.hasJoints then
				Remotes.EnemyAnim:FireAllClients("strike", enemy.model, "unarmed")
			end
			local _, outcome = board.hurt(
				target.player,
				DifficultyScaling.extraDamage(enemy.spec, Config.AXE_UNARMED_PUNCH_DAMAGE),
				{ canBlock = true, canParry = true, origin = pos }
			)
			if outcome == "parry" then
				Common.stunParried(enemy, target.player)
			end
		end
	end

	-- Sabueso Autómata: Instinto de Manada (+15% move & attack speed per nearby living Hound).
	if enemy.kind == "hound" then
		local pos = enemy.body.Position
		local nearby = grid:queryRadius(pos.X, pos.Z, Config.HOUND_PACK_RADIUS)
		local allies = 0
		for _, other in ipairs(nearby) do
			if other ~= enemy and not other.dead and other.kind == "hound" then
				allies += 1
			end
		end
		return false, Tactics.houndPackBonus(allies, Config.HOUND_PACK_BONUS_PER_ALLY, Config.HOUND_PACK_MAX_STACKS)
	end

	return false, 1
end

-- Contextual gates for situational attacks (`colossusStomp` behind-back, `shotgunButt` evade-on-CD,
-- `frostNova` only when reactive damage threshold wasn't suppressed).
function ExpandedActions.gateAttackAvailability(enemy: Enemy, target: TargetEntry?, t: number)
	if not target or enemy.state.stage ~= "chase" then
		return
	end
	if enemy.kind == "grabber" then
		local stompCd = enemy.state.cooldowns.colossusStomp or 0
		if t >= stompCd then
			local behind =
				Tactics.isBackHit(enemy.body.Position, enemy.body.CFrame.LookVector, target.root.Position, 0.15)
			if not behind then
				enemy.state.cooldowns.colossusStomp = t + 0.12
			end
		end
	elseif enemy.weapon == "shotgun" then
		local evadeCd = enemy.state.cooldowns.evade or 0
		local buttCd = enemy.state.cooldowns.shotgunButt or 0
		-- Culatazo only fires when evade is on cooldown.
		if t >= evadeCd and t >= buttCd then
			enemy.state.cooldowns.shotgunButt = t + 0.12
		end
	end
end

--=============================================================================
-- Weakpoints, Damage Modifiers & Death Reactions
--=============================================================================

-- Runs before HP subtraction in `EnemyService.damage`. Returns `(modifiedAmount, handledEarly)`.
function ExpandedActions.onDamagePre(enemy: Enemy, amount: number, hitInfo: HitInfo?, t: number): (number, boolean)
	-- Nigromante Vínculo de Hueso: floating bone shield absorbs the next heavy hit completely.
	if enemy.boneShieldHp > 0 and amount > 0 then
		local absorbed = math.min(enemy.boneShieldHp, amount)
		enemy.boneShieldHp = 0
		enemy.model:SetAttribute(Attr.Enemy.BoneShield, 0)
		Remotes.CombatSfx:FireAllClients("enemyRelicShieldBreak", enemy.body.Position)
		Common.burst(enemy.body.Position, enemy.radius + 1.8, Color3.fromRGB(224, 214, 188))
		return math.max(0, amount - absorbed), false
	end

	-- Centinela Gárgola Piel de Piedra: -60% damage unless shattered by a heavy strike.
	if enemy.petrifiedUntil > 0 and t < enemy.petrifiedUntil then
		if hitInfo and hitInfo.tier == "heavy" then
			enemy.petrifiedUntil = 0
			enemy.model:SetAttribute(Attr.Enemy.Petrified, false)
			board.api.stun(enemy, 1.4)
			Common.burst(enemy.body.Position, enemy.radius + 2.0, Color3.fromRGB(225, 200, 175))
			return amount, false
		end
		return amount * (1 - Config.GARGOYLE_PETRIFY_DR), false
	end

	local sourcePos = hitInfo and hitInfo.sourcePos
	local isBack = sourcePos ~= nil
		and Tactics.isBackHit(
			enemy.body.Position,
			enemy.body.CFrame.LookVector,
			sourcePos,
			Config.BACK_HIT_DOT_THRESHOLD
		)

	-- Caballero de la Ventisca: front armor resistance (-35%), back crystal reliquary weakpoint!
	if enemy.kind == "frostKnight" then
		if isBack and not enemy.reliquaryBroken then
			enemy.reliquaryBroken = true
			enemy.model:SetAttribute(Attr.Enemy.ReliquaryBroken, true)
			board.api.stun(enemy, Config.FROST_RELIQUARY_STUN)
			Remotes.EnemyAnim:FireAllClients("reliquaryShatter", enemy.body.Position)
			Remotes.CombatSfx:FireAllClients("enemyReliquaryShatter", enemy.body.Position)
			return amount * 1.5, false
		elseif not isBack then
			return amount * (1 - Config.FROST_FRONT_DR), false
		end
	end

	-- Alquimista de la Peste (`area`): direct hit to backpack flasks triggers instant chain-reaction!
	if enemy.kind == "area" and isBack and enemy.passive ~= true and not enemy.chainDetonated then
		enemy.chainDetonated = true
		local origin = enemy.body.Position
		Remotes.EnemyAnim:FireAllClients("alchemistChain", origin, Config.ALCHEMIST_CHAIN_BLAST_RADIUS)
		Remotes.CombatSfx:FireAllClients("enemyAlchemistChain", origin)
		-- Spawn large persistent corrosive pool that damages BOTH players and nearby enemies.
		Hazards.spawnCorrosivePool(
			origin,
			Config.ALCHEMIST_CHAIN_BLAST_RADIUS,
			Config.ALCHEMIST_CHAIN_POOL_DURATION,
			DifficultyScaling.extraDamage(enemy.spec, Config.ALCHEMIST_CHAIN_POOL_TICK_DAMAGE),
			true,
			t
		)
		local candidates =
			grid:queryRadius(origin.X, origin.Z, Config.ALCHEMIST_CHAIN_BLAST_RADIUS + board.maxEnemyRadius)
		for _, other in ipairs(candidates) do
			if other ~= enemy and not other.dead then
				if
					Hitbox.inEllipsoid(
						origin,
						other.body.Position,
						Config.ALCHEMIST_CHAIN_BLAST_RADIUS + other.radius,
						6
					)
				then
					board.api.damage(
						other,
						Config.ALCHEMIST_CHAIN_BLAST_ENEMY_DAMAGE,
						{ tier = "heavy", sourcePos = origin }
					)
				end
			end
		end
		return enemy.health + 100, false
	end

	return amount, false
end

-- Runs after HP subtraction (while enemy is still alive) in `EnemyService.damage`.
function ExpandedActions.onDamagePost(enemy: Enemy, amount: number, hitInfo: HitInfo?, t: number)
	if enemy.dead or enemy.passive == true then
		return
	end

	-- Caballero de la Ventisca: reactive Novas del Relicario when taking heavy consecutive melee hits.
	if enemy.kind == "frostKnight" and not enemy.reliquaryBroken and amount > 0 then
		if t > enemy.frostDamageWindowEndsAt then
			enemy.frostDamageRecent = 0
		end
		enemy.frostDamageRecent += amount
		enemy.frostDamageWindowEndsAt = t + Config.FROST_NOVA_WINDOW
		if
			enemy.frostDamageRecent >= Config.FROST_NOVA_DAMAGE_THRESHOLD
			and t >= enemy.frostNovaReadyAt
			and t >= enemy.stunUntil
			and enemy.state.phase ~= "frostNovaWindup"
		then
			enemy.frostDamageRecent = 0
			local novaAtk = Common.activePhaseSpec(enemy).attacksById.frostNova
			if novaAtk then
				local cds = table.clone(enemy.state.cooldowns)
				cds.frostNova = t + novaAtk.cooldown
				Common.clearActionState(enemy)
				enemy.state = Brain.forceAttackWindup(enemy.state, novaAtk, cds, t)
				Common.syncPhase(enemy, t)
				Common.setTelegraph(enemy, true, novaAtk.windupColor)
				enemy.model:SetAttribute(Attr.Enemy.AlertIcon, novaAtk.alertInWindup == true)
				Remotes.CombatSfx:FireAllClients("enemyFrostNova", enemy.body.Position)
			end
		end
	end

	-- Centinela Gárgola: Piel de Piedra / Petrifacción once below 40% HP.
	if
		enemy.kind == "gargoyle"
		and not enemy.petrifyUsed
		and enemy.health / enemy.spec.health <= Config.GARGOYLE_PETRIFY_HP_RATIO
		and t >= enemy.stunUntil
	then
		enemy.petrifyUsed = true
		enemy.petrifiedUntil = t + Config.GARGOYLE_PETRIFY_DURATION
		enemy.model:SetAttribute(Attr.Enemy.Petrified, true)
		Common.clearActionState(enemy, { clearTelegraph = true })
		Common.resetBrainPreservingPhase(enemy, t)
		Common.syncPhase(enemy, t)
		-- Fold wings and drop down onto the cathedral floor while petrified.
		local p = enemy.body.Position
		Common.moveEnemy(enemy, CFrame.new(p.X, enemy.spec.size.Y * 0.5, p.Z) * enemy.body.CFrame.Rotation)
		Remotes.EnemyAnim:FireAllClients("gargoylePetrify", enemy.model, Config.GARGOYLE_PETRIFY_DURATION)
		Remotes.CombatSfx:FireAllClients("enemyGargoylePetrify", enemy.body.Position)
	end

	-- Inquisidor Sombrío reactive escape also leaves a Smoke Decoy at the old spot.
	local _ = hitInfo
end

function ExpandedActions.onKill(enemy: Enemy, position: Vector3, list: { TargetEntry }, t: number)
	-- Flagelante de Tormenta (`contact`): Descarga Final at 0 HP stuns nearby players & recharges allies.
	if enemy.kind == "contact" then
		local rad = Config.CONTACT_DEATH_ARC_RADIUS
		Remotes.EnemyAnim:FireAllClients("contactDeathArc", position, rad)
		Remotes.CombatSfx:FireAllClients("enemyContactDeathArc", position)
		for _, target in ipairs(list) do
			if Hitbox.inEllipsoid(position, target.root.Position, rad, 4.5) then
				local landed = board.hurt(
					target.player,
					DifficultyScaling.extraDamage(enemy.spec, Config.CONTACT_DEATH_ARC_DAMAGE),
					{ canBlock = true, canParry = false, origin = position }
				)
				if landed and board.stunPlayer then
					board.stunPlayer(target.player, Config.CONTACT_DEATH_ARC_STUN)
				end
			end
		end
		local nearby = grid:queryRadius(position.X, position.Z, Config.CONTACT_DEATH_RECHARGE_RADIUS)
		for _, other in ipairs(nearby) do
			if other ~= enemy and not other.dead and other.kind == "contact" then
				other.state.cooldowns.contactSurge = 0
				Common.burst(other.body.Position, other.radius + 1.5, Color3.fromRGB(60, 235, 255))
			end
		end
	end

	-- Portador de Pólvora (`exploder`): Mecha Inestable drops and detonates 0.6 s after dying normally.
	if enemy.kind == "exploder" and enemy.state.phase ~= "spent" then
		local atk = Common.activePhaseSpec(enemy).attacksById.explode
		table.insert(pendingBlasts, {
			origin = position,
			radius = (atk and atk.radius) or 10,
			height = (atk and atk.height) or 7,
			damage = (atk and atk.damage) or 24,
			enemyDamage = (atk and atk.enemyDamage) or 30,
			color = enemy.spec.color,
			detonateAt = t + Config.EXPLODER_UNSTABLE_FUSE_SECONDS,
		})
		Remotes.EnemyAnim:FireAllClients("unstableFuse", position, Config.EXPLODER_UNSTABLE_FUSE_SECONDS)
		Remotes.CombatSfx:FireAllClients("enemyExploderFuse", position)
	end
end

--=============================================================================
-- Action Handlers (merged into Actions.HANDLERS)
--=============================================================================

local function runFrostBreathCone(ctx: StepContext)
	local enemy = ctx.enemy
	local pos = ctx.position
	local atk = ctx.attack or ctx.phaseSpec.attacksById.frostBreath
	local dir = flatDirTo(pos, ctx.target.root.Position)
	local range = (atk and atk.radius) or 22
	local arc = (atk and atk.arc) or 58
	local dmg = (atk and atk.tickDamage) or 4
	local stacks = (atk and atk.params.frostStacks) or 1
	Remotes.EnemyAnim:FireAllClients("frostBreath", pos, dir, range, arc)
	for _, candidate in ipairs(ctx.list) do
		if board.inArc(pos, dir, candidate.root.Position, range, arc) then
			local landed = board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
			if landed and not enemy.reliquaryBroken and board.applyFrost then
				board.applyFrost(candidate.player, stacks, Config.FROST_STACK_DURATION)
			end
		end
	end
end

local function runMiasmaCone(ctx: StepContext)
	local pos = ctx.position
	local atk = ctx.attack or ctx.phaseSpec.attacksById.miasmaSpray
	local dir = flatDirTo(pos, ctx.target.root.Position)
	local range = (atk and atk.radius) or 18
	local arc = (atk and atk.arc) or 76
	local dmg = (atk and atk.tickDamage) or 3.5
	Remotes.EnemyAnim:FireAllClients("miasmaSpray", pos, dir, range, arc)
	for _, candidate in ipairs(ctx.list) do
		if board.inArc(pos, dir, candidate.root.Position, range, arc) then
			board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
		end
	end
end

ExpandedActions.HANDLERS = {
	frostBreathStart = function(ctx: StepContext): boolean?
		runFrostBreathCone(ctx)
		return nil
	end,
	frostBreathTick = function(ctx: StepContext): boolean?
		runFrostBreathCone(ctx)
		return nil
	end,

	iceWallRaise = function(ctx: StepContext): boolean?
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.iceWall
		local dir = flatDirTo(pos, ctx.target.root.Position)
		local dist = (atk and atk.params.distance) or 10
		local segments = (atk and atk.params.segments) or Config.FROST_ICE_WALL_SEGMENTS
		local dur = (atk and atk.params.duration) or Config.FROST_ICE_WALL_DURATION
		local dmg = (atk and atk.damage) or 8
		local defaultCenter = pos + dir * math.min(dist, math.max(ctx.distance - 2.5, 6))
		local center, wallDir = SynergyDirector.resolveIceWallCombo(ctx.enemy, ctx.target, defaultCenter, dir, ctx.t)
		local right = Vector3.new(-wallDir.Z, 0, wallDir.X)
		local models = ReplicatedStorage:FindFirstChild("Models")
		local template = models and models:FindFirstChild("IceWallSegment")
		local half = (segments - 1) * 0.5
		for s = 0, segments - 1 do
			local offset = (s - half) * Config.FROST_ICE_WALL_SPACING
			local segPos = Arena.clamp(center + right * offset, Config.ROOM_SIZE, 3.5)
			local floorPos = Vector3.new(segPos.X, 0, segPos.Z)
			if template and template:IsA("Model") then
				local clone = template:Clone()
				clone:PivotTo(CFrame.lookAt(floorPos, floorPos + wallDir))
				clone.Parent = board.folder
				table.insert(iceWalls, {
					model = clone,
					position = floorPos,
					radius = 2.4,
					expiresAt = ctx.t + dur,
				})
			end
			for _, candidate in ipairs(ctx.list) do
				if Hitbox.inEllipsoid(floorPos, candidate.root.Position, 3.2, 6.0) then
					board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = floorPos })
				end
			end
		end
		if ctx.enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", ctx.enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("iceWall", center, wallDir, segments)
		Remotes.CombatSfx:FireAllClients("enemyIceWall", center)
		return nil
	end,

	frostNovaBurst = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.frostNova
		local rad = (atk and atk.radius) or 13
		local dmg = (atk and atk.damage) or 9
		local kbSpeed = (atk and atk.params.knockbackSpeed) or 48
		local kbSec = (atk and atk.params.knockbackSeconds) or 0.28
		local kbUp = (atk and atk.params.knockbackUp) or 14
		local iceDur = (atk and atk.params.iceDuration) or Config.FROST_ICE_SLIP_DURATION
		enemy.frostNovaReadyAt = ctx.t + ((atk and atk.cooldown) or 8)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("frostNova", pos, rad, iceDur)
		Remotes.CombatSfx:FireAllClients("enemyFrostNova", pos)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(pos, candidate.root.Position, rad, 4.5) then
				local landed, outcome =
					board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, heavy = true, origin = pos })
				if landed then
					local pushDir = flatDirTo(pos, candidate.root.Position)
					local share = if outcome == "block" then 0.5 else 1
					Remotes.Knockback:FireClient(candidate.player, pushDir, kbSpeed * share, kbUp * share, kbSec)
					if not enemy.reliquaryBroken and board.applyFrost then
						board.applyFrost(candidate.player, 2, Config.FROST_STACK_DURATION)
					end
					if board.applyIceSlip then
						board.applyIceSlip(candidate.player, iceDur)
					end
				end
			end
		end
		return nil
	end,

	necroSummon = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.necroSummon
		local activeOwned = 0
		for _, other in ipairs(enemies) do
			if not other.dead and other.summoner == enemy then
				activeOwned += 1
			end
		end
		local roomCap = math.max(Config.MAX_ACTIVE_ENEMIES - board.api.count(), 0)
		local casterCap = math.max(Config.NECRO_MAX_SUMMONS_PER_CASTER - activeOwned, 0)
		local minCount = (atk and atk.params.minCount) or 2
		local maxCount = (atk and atk.params.maxCount) or 3
		local want = math.random(minCount, maxCount)
		local toSpawn = math.min(want, casterCap, roomCap)
		local spawnRad = (atk and atk.params.spawnRadius) or 9
		local worldRef = board.worldRef
		local diff = if worldRef then worldRef:GetAttribute(Attr.World.Difficulty) :: string? else nil
		local wallPositions = SynergyDirector.resolveNecroSummonCombo(enemy, ctx.target, toSpawn, ctx.t)
		for i = 1, toSpawn do
			local raw: Vector3
			if wallPositions and wallPositions[i] then
				raw = wallPositions[i]
			else
				local angle = (i / math.max(toSpawn, 1)) * math.pi * 2 + math.random() * 0.6
				raw = pos + Vector3.new(math.cos(angle) * spawnRad, 0, math.sin(angle) * spawnRad)
			end
			local safe = Common.clampEnemyPos(raw, 2.0)
			local skel = board.api.spawn("skeleton", Vector3.new(safe.X, 0, safe.Z), diff)
			if skel then
				skel.summoner = enemy
			end
		end
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("necroSummon", pos, spawnRad)
		Remotes.CombatSfx:FireAllClients("enemyNecroSummon", pos)
		return nil
	end,

	necroBoltFire = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.necroBolt
		local dir = flatDirTo(pos, ctx.target.root.Position)
		local speed = (atk and atk.projectileSpeed) or 28
		local dmg = (atk and atk.damage) or 8
		local life = (atk and atk.params.life) or 4.2
		local turnDeg = (atk and atk.params.homingTurnDeg) or 58
		local spawnPos = Vector3.new(pos.X + dir.X * 2.2, Config.PROJECTILE_HEIGHT + 0.5, pos.Z + dir.Z * 2.2)
		Projectiles.spawnHomingOrb(enemy, spawnPos, dir * speed, dmg, life, math.rad(turnDeg), ctx.t)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
		end
		Remotes.CombatSfx:FireAllClients("enemyNecroBolt", pos)
		return nil
	end,

	boneLinkCast = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.boneLink
		local rad = (atk and atk.radius) or 36
		local shieldHp = (atk and atk.params.shieldHp) or Config.NECRO_BONE_SHIELD_ABSORB
		local best: Enemy? = nil
		local bestScore = math.huge
		for _, other in ipairs(enemies) do
			if other ~= enemy and not other.dead and other.kind ~= "skeleton" and other.boneShieldHp <= 0 then
				local d = (other.body.Position - pos).Magnitude
				if d <= rad then
					-- Prefer heavy frontline anchors (Caballero de la Ventisca, Coloso, Carcelero).
					local priority = if other.kind == "frostKnight"
							or other.kind == "grabber"
							or other.kind == "jailer"
						then -25
						else 0
					if d + priority < bestScore then
						bestScore = d + priority
						best = other
					end
				end
			end
		end
		if best then
			best.boneShieldHp = shieldHp
			best.model:SetAttribute(Attr.Enemy.BoneShield, shieldHp)
			if enemy.hasJoints then
				Remotes.EnemyAnim:FireAllClients("strike", enemy.model)
			end
			Remotes.EnemyAnim:FireAllClients("boneLink", enemy.model, best.model)
			Remotes.CombatSfx:FireAllClients("enemyBoneLink", best.body.Position)
		end
		return nil
	end,

	spectralStepBlink = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local origin = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.spectralStep
		local away = flatDirTo(ctx.target.root.Position, origin)
		local dist = (atk and atk.params.distance) or 22
		local smokeDur = (atk and atk.params.smokeDuration) or Config.NECRO_SMOKE_BLIND_DURATION
		local smokeRad = (atk and atk.radius) or 9
		local baseY = Common.enemyBaseY(enemy)
		local destXZ = Common.clampEnemyPos(origin + away * dist, enemy.radius)
		local dest = Vector3.new(destXZ.X, baseY, destXZ.Z)
		Common.placeAndTrack(enemy, dest, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
		ctx.position = dest
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(origin, candidate.root.Position, smokeRad, 5.0) and board.applySmokeBlind then
				board.applySmokeBlind(candidate.player, smokeDur)
			end
		end
		Remotes.EnemyAnim:FireAllClients("spectralStep", origin, dest, smokeRad)
		Remotes.CombatSfx:FireAllClients("enemySpectralStep", origin)
		return nil
	end,

	miasmaSprayStart = function(ctx: StepContext): boolean?
		runMiasmaCone(ctx)
		return nil
	end,
	miasmaSprayTick = function(ctx: StepContext): boolean?
		runMiasmaCone(ctx)
		return nil
	end,

	sporeCloudRelease = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local origin = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.sporeCloud
		local rad = (atk and atk.radius) or 10
		local dur = (atk and atk.params.cloudDuration) or Config.ALCHEMIST_SPORE_CLOAK_DURATION
		enemy.smokeCloakUntil = ctx.t + dur
		enemy.model:SetAttribute(Attr.Enemy.SmokeCloaked, true)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(origin, candidate.root.Position, rad, 5.0) and board.applySmokeBlind then
				board.applySmokeBlind(candidate.player, 1.8)
			end
		end
		-- Reposition laterally to another flank using the evade arc motion.
		local away = flatDirTo(ctx.target.root.Position, origin)
		local side = Vector3.new(-away.Z * enemy.orbitSign, 0, away.X * enemy.orbitSign)
		local flankDir = (away * 0.55 + side * 0.85).Unit
		local leapDist = (atk and atk.params.distance) or 18
		local dest = Common.clampEnemyPos(origin + flankDir * leapDist, enemy.radius)
		enemy.evadeOrigin = origin
		enemy.evadeTarget = Vector3.new(dest.X, Common.enemyBaseY(enemy), dest.Z)
		enemy.evadeStartedAt = ctx.t
		enemy.evadeDuration = (atk and atk.activeDuration) or 0.34
		Remotes.EnemyAnim:FireAllClients("sporeCloud", origin, rad, dur)
		Remotes.CombatSfx:FireAllClients("enemySporeCloud", origin)
		return nil
	end,

	preacherFlash = function(ctx: StepContext): boolean?
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.preacherFlash
		local dir = flatDirTo(pos, ctx.target.root.Position)
		local range = (atk and atk.radius) or 12
		local arc = (atk and atk.arc) or 110
		local dmg = (atk and atk.damage) or 4
		local stunDur = (atk and atk.stunDuration) or 0.7
		if ctx.enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", ctx.enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("preacherFlash", pos, dir, range)
		Remotes.CombatSfx:FireAllClients("enemyPreacherFlash", pos)
		for _, candidate in ipairs(ctx.list) do
			if board.inArc(pos, dir, candidate.root.Position, range, arc) then
				local looking =
					Tactics.isFacingSource(candidate.root.Position, candidate.root.CFrame.LookVector, pos, 0.35)
				if looking then
					local landed =
						board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
					if landed and board.stunPlayer then
						board.stunPlayer(candidate.player, stunDur)
					end
				end
			end
		end
		return nil
	end,

	colossusStomp = function(ctx: StepContext): boolean?
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.colossusStomp
		local rad = (atk and atk.radius) or 10.5
		local dmg = (atk and atk.damage) or 4
		local kbSpeed = (atk and atk.params.knockbackSpeed) or 46
		local kbSec = (atk and atk.params.knockbackSeconds) or 0.28
		local kbUp = (atk and atk.params.knockbackUp) or 16
		if ctx.enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", ctx.enemy.model)
		end
		Remotes.EnemyAnim:FireAllClients("colossusStomp", pos, rad)
		Remotes.CombatSfx:FireAllClients("enemyColossusStomp", pos)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(pos, candidate.root.Position, rad, 4.2) then
				local landed, outcome =
					board.hurt(candidate.player, dmg, { canBlock = true, canParry = false, heavy = true, origin = pos })
				if landed then
					local pushDir = flatDirTo(pos, candidate.root.Position)
					local share = if outcome == "block" then 0.5 else 1
					Remotes.Knockback:FireClient(candidate.player, pushDir, kbSpeed * share, kbUp * share, kbSec)
				end
			end
		end
		return nil
	end,

	dualCrossSlash = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.dualCrossSlash
		local dir = flatDirTo(pos, ctx.target.root.Position)
		local speed = (atk and atk.projectileSpeed) or 46
		local dmg = (atk and atk.damage) or 8
		local maxDist = (atk and atk.params.maxDistance) or 13
		local spawnPos = Vector3.new(pos.X + dir.X * 2.0, Config.PROJECTILE_HEIGHT + 0.3, pos.Z + dir.Z * 2.0)
		Projectiles.spawnCrossSlash(enemy, spawnPos, dir * speed, dmg, maxDist, ctx.t)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model, enemy.weapon)
		end
		Remotes.CombatSfx:FireAllClients("enemyDualCrossSlash", pos)
		return nil
	end,

	shotgunButt = function(ctx: StepContext): boolean?
		local enemy = ctx.enemy
		local pos = ctx.position
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.shotgunButt
		local rad = (atk and atk.radius) or 7.2
		local dmg = (atk and atk.damage) or 6
		local kbSpeed = (atk and atk.params.knockbackSpeed) or 44
		local kbSec = (atk and atk.params.knockbackSeconds) or 0.25
		local kbUp = (atk and atk.params.knockbackUp) or 12
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model, enemy.weapon)
		end
		Remotes.CombatSfx:FireAllClients("enemyShotgunButt", pos)
		if Hitbox.inEllipsoid(pos, target.root.Position, rad, 4.2) then
			local landed, outcome = board.hurt(target.player, dmg, { canBlock = true, canParry = true, origin = pos })
			if outcome == "parry" then
				Common.stunParried(enemy, target.player)
			elseif landed then
				local pushDir = flatDirTo(pos, target.root.Position)
				local share = if outcome == "block" then 0.5 else 1
				Remotes.Knockback:FireClient(target.player, pushDir, kbSpeed * share, kbUp * share, kbSec)
			end
		end
		return nil
	end,
} :: { [string]: (StepContext) -> boolean? }

return ExpandedActions
