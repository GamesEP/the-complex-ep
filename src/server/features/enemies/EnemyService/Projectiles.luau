--!strict
--[[
	Everything enemies shoot: the ranged weapons' shots and tracers, a boss's orbs and blades, and
	the thrown axe in flight. One list, stepped once per Heartbeat: a shot moves, stops at a wall or
	prop, hits a player in 3D, or — parried — turns around and hits enemies instead. See
	docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.core.Arena)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Abilities = require(Shared.features.combat.Abilities)
local Brain = require(Shared.features.enemies.Brain)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local Facing = require(Shared.features.enemies.Facing)
local GothicRig = require(Shared.features.enemies.GothicRig)
local Hitbox = require(Shared.features.enemies.Hitbox)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Axe = require(script.Parent.Axe)
local Common = require(script.Parent.Common)
local SynergyDirector = require(script.Parent.SynergyDirector)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type Projectile = Types.Projectile
type TargetEntry = Types.TargetEntry

local Projectiles = {}

local PARRIED_SHOT_COLOR = Color3.fromRGB(255, 225, 90)
local PARRIED_TRACER_SIZE = Vector3.new(0.45, 0.45, 4.4)
local PARRIED_BALL_SIZE = Vector3.one * 2.1
-- A parried shot restarts this far along its new heading, clear of the player who parried it.
local PARRY_EXIT_OFFSET = 2
-- Radians per second the thrown axe spins in its tilted blade plane.
local AXE_SPIN_RATE = 22
-- A missed axe lands on the floor this far clear of walls and props.
local DROPPED_AXE_CLEARANCE = 1.8
local AXE_BLADE_TILT = math.rad(Axe.BLADE_TILT_DEGREES)
-- Aim hold past the fire animation so the body finishes turning through the recoil.
local FIRE_AIM_HOLD_MARGIN = 0.15
-- Barrel re-aim only kicks in when the target is clearly ahead of the muzzle.
local MUZZLE_AIM_MIN_DIST = 2
local MUZZLE_AIM_MIN_DOT = 0.8
local POINT_BLANK_STEP_FACTOR = 0.5
local FIRE_MAX_AIM_ERROR_RAD = math.rad(Config.ENEMY_FIRE_MAX_AIM_ERROR_DEG)
local PROJECTILE_MODEL_BY_STYLE: { [string]: string } = {
	bolt = "ProjectileCrossbowBolt",
	shard = "ProjectileArcaneShard",
	buckshot = "ProjectileBlunderbussDart",
	emberSlug = "ProjectileOrganSlug",
}

local ctx: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any
local projectiles: { Projectile } = nil :: any
local grid: typeof(ctx.grid) = nil :: any

function Projectiles.init(context: Types.Context)
	ctx = context
	enemies = context.enemies
	projectiles = context.projectiles
	grid = context.grid
end

local function cloneProjectileModel(modelName: string): (Model?, BasePart?)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if not template or not template:IsA("Model") then
		return nil, nil
	end
	local clone = template:Clone()
	local pivot = clone.PrimaryPart or clone:FindFirstChild("Pivot")
	if not pivot or not pivot:IsA("BasePart") then
		clone:Destroy()
		return nil, nil
	end
	clone.PrimaryPart = pivot
	clone.WorldPivot = pivot.CFrame
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	return clone, pivot
end
Projectiles.cloneProjectileModel = cloneProjectileModel

-- Skinned Cazadores fire from the barrel, after the turn in `Projectiles.fire` so the muzzle faces
-- the target; part-built rigs keep the old lane spawn. Returns `(spawnPos, aimDir, sink, muzzle)`.
local function resolveMuzzleLaunch(
	enemy: Enemy,
	origin: Vector3,
	targetPos: Vector3,
	baseDir: Vector3,
	laneY: number
): (Vector3, Vector3, Vector3, Vector3?)
	local muzzle =
		GothicRig.muzzleWorld(GothicRig.profile(enemy.model:GetAttribute(Attr.Enemy.SkinnedRig)), enemy.body.CFrame)
	local spawnPos = muzzle or Vector3.new(origin.X, laneY, origin.Z)
	if muzzle then
		-- Aim from the barrel, not the body centre: a line from the centre leaves the barrel
		-- sideways by however far the body is still off. Only when the target is clearly ahead of the
		-- barrel; for one beside or behind it the point-blank sweep below does the hitting.
		local fromMuzzle = Vector3.new(targetPos.X - muzzle.X, 0, targetPos.Z - muzzle.Z)
		if fromMuzzle.Magnitude > MUZZLE_AIM_MIN_DIST and fromMuzzle.Unit:Dot(baseDir) > MUZZLE_AIM_MIN_DOT then
			baseDir = fromMuzzle.Unit
		end
	end
	-- Sink from the muzzle onto the lane by the target, so the shot is hit and jumped exactly where
	-- it was when it spawned on the lane; `Projectiles.step` levels it out there.
	local reach = math.max(
		Vector3.new(targetPos.X - spawnPos.X, 0, targetPos.Z - spawnPos.Z).Magnitude,
		Config.PROJECTILE_MUZZLE_DROP_MIN_REACH
	)
	local sink = Vector3.new(0, (laneY - spawnPos.Y) / reach, 0)
	return spawnPos, baseDir, sink, muzzle
end

-- Fires a ranged weapon: one shot, an even shotgun fan of pellets, or a randomly spread burst
-- round, as the attack's params say.
function Projectiles.fire(enemy: Enemy, target: BasePart, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local aim = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	if aim.Magnitude < 1e-3 then
		return
	end
	local baseDir = aim.Unit
	-- The pre-aim turn has usually finished by now; whatever is left is forced only down to
	-- ENEMY_FIRE_MAX_AIM_ERROR_DEG (the old full snap read as the body teleporting round), and the
	-- aim hold below finishes the turn through the recoil.
	local heading = Facing.clampError(enemy.body.CFrame.LookVector, baseDir, FIRE_MAX_AIM_ERROR_RAD)
	Common.moveEnemy(enemy, CFrame.lookAt(origin, origin + heading))
	enemy.aimAtTargetUntil = Common.now() + Config.ENEMY_FIRE_ANIM_SECONDS + FIRE_AIM_HOLD_MARGIN
	local atk = attack or Common.activePhaseSpec(enemy).attacksById.rangedFire
	local params: { [string]: any } = if atk then atk.params else {}
	local pelletCount = math.max(params.pelletCount or 1, 1)
	local pelletSpreadDeg = params.pelletSpreadDeg or 0
	local spreadDeg = params.burstSpreadDeg or 0
	local projectileStyle = params.projectileStyle
	local modelName = if type(projectileStyle) == "string" then PROJECTILE_MODEL_BY_STYLE[projectileStyle] else nil
	local isTracer = projectileStyle == "tracer" or modelName ~= nil
	local isShotgun = enemy.weapon == "shotgun"
	local speed = (atk and atk.projectileSpeed) or 45
	local damage = (atk and atk.damage) or 8
	local laneY = Config.PROJECTILE_HEIGHT
	local spawnPos, launchDir, sink, muzzle = resolveMuzzleLaunch(enemy, origin, target.Position, baseDir, laneY)
	local canParry = if params.canParry ~= nil then params.canParry else true
	local projectileLife = params.life or 2.5
	local folder = ctx.folder
	local markerEvery = params.markerEvery
	local isMarkerBolt = false
	if type(markerEvery) == "number" and markerEvery > 0 then
		enemy.rifleShotCount += 1
		if enemy.rifleShotCount % markerEvery == 0 then
			isMarkerBolt = true
		end
	end

	for p = 1, pelletCount do
		local dir = launchDir
		if pelletCount > 1 and pelletSpreadDeg > 0 then
			-- Fan out evenly across 4 diverging directions while facing straight ahead.
			local frac = (p - 1) / (pelletCount - 1) - 0.5
			local rad = math.rad(frac * pelletSpreadDeg)
			local cosA, sinA = math.cos(rad), math.sin(rad)
			dir = Vector3.new(launchDir.X * cosA - launchDir.Z * sinA, 0, launchDir.X * sinA + launchDir.Z * cosA).Unit
		elseif spreadDeg > 0 then
			local rad = math.rad((math.random() * 2 - 1) * spreadDeg)
			local cosA, sinA = math.cos(rad), math.sin(rad)
			dir = Vector3.new(launchDir.X * cosA - launchDir.Z * sinA, 0, launchDir.X * sinA + launchDir.Z * cosA).Unit
		end
		-- Horizontal speed stays `speed`; the sink only adds the drop.
		local velocity = (dir + sink) * speed

		local projModel: Model? = nil
		local part: BasePart
		if modelName then
			local cloned, pivot = cloneProjectileModel(modelName)
			if cloned and pivot then
				if isMarkerBolt then
					for _, desc in ipairs(cloned:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Color = Color3.fromRGB(64, 182, 255)
						end
					end
				end
				cloned:PivotTo(CFrame.lookAt(spawnPos, spawnPos + velocity))
				cloned.Parent = folder
				projModel = cloned
				part = pivot
			end
		end
		if not projModel then
			local fallback = Instance.new("Part")
			fallback.Name = if isTracer then (if isShotgun then "ShotgunTracer" else "Tracer") else "Shot"
			fallback.Anchored = true
			fallback.CanCollide = false
			fallback.CanQuery = false
			fallback.CanTouch = false
			fallback.Material = Enum.Material.Neon
			if isTracer then
				fallback.Shape = Enum.PartType.Block
				fallback.Color = if isShotgun then Color3.fromRGB(115, 235, 255) else Color3.fromRGB(255, 205, 65)
				fallback.Size = if isShotgun then Vector3.new(0.42, 0.42, 4.4) else Vector3.new(0.36, 0.36, 3.8)
				fallback.CFrame = CFrame.lookAt(spawnPos, spawnPos + velocity)
				Common.attachSphereMesh(fallback)
			else
				fallback.Shape = Enum.PartType.Ball
				fallback.Color = enemy.spec.color
				fallback.Size = Vector3.one * 1.5
				fallback.Position = spawnPos
			end
			fallback.Parent = folder
			part = fallback
		end
		local shot: Projectile = {
			part = part,
			model = projModel,
			position = spawnPos,
			velocity = velocity,
			expiresAt = Common.now() + projectileLife,
			damage = damage,
			reflected = false,
			isTracer = isTracer,
			isMarkerBolt = isMarkerBolt,
			spinAngle = if projectileStyle == "shard" then 0 else nil,
			canParry = canParry,
			shooter = enemy,
			laneY = laneY,
			pointBlankFrom = if muzzle then Vector3.new(origin.X, laneY, origin.Z) else nil,
		}
		table.insert(projectiles, shot)
	end

	if enemy.hasJoints then
		Remotes.EnemyAnim:FireAllClients("fire", enemy.model, enemy.weapon)
	end
	local fireCue = if ctx.rangedFireCue then ctx.rangedFireCue(enemy.kind, enemy.weapon) else "enemyRangedFire"
	Remotes.CombatSfx:FireAllClients(fireCue, origin)
end

-- Nigromante del Osario: slow green/violet homing necrotic orb.
function Projectiles.spawnHomingOrb(
	enemy: Enemy,
	spawnPos: Vector3,
	velocity: Vector3,
	damage: number,
	life: number,
	homingTurnRate: number,
	t: number
)
	local part = Instance.new("Part")
	part.Name = "NecroBolt"
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(110, 255, 145)
	part.Size = Vector3.one * 1.9
	part.Position = spawnPos
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(156, 86, 255)
	light.Range = 14
	light.Brightness = 2.0
	light.Shadows = false
	light.Parent = part
	part.Parent = ctx.folder
	table.insert(projectiles, {
		part = part :: BasePart,
		model = nil,
		position = spawnPos,
		velocity = velocity,
		expiresAt = t + life,
		damage = damage,
		reflected = false,
		isTracer = false,
		homingTurnRate = homingTurnRate,
		canParry = true,
		shooter = enemy,
	})
end

-- Centinela de Doble Hoja: short-range X air-slash projectile fired if target flees.
function Projectiles.spawnCrossSlash(
	enemy: Enemy,
	spawnPos: Vector3,
	velocity: Vector3,
	damage: number,
	maxDistance: number,
	t: number
)
	local projModel, pivot = cloneProjectileModel("ProjectileCrossSlash")
	local part: BasePart
	if projModel and pivot then
		projModel.Name = "DualCrossSlash"
		projModel:PivotTo(CFrame.lookAt(spawnPos, spawnPos + velocity))
		projModel.Parent = ctx.folder
		part = pivot
	else
		local fallback = Instance.new("Part")
		fallback.Name = "DualCrossSlash"
		fallback.Shape = Enum.PartType.Block
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanQuery = false
		fallback.CanTouch = false
		fallback.Material = Enum.Material.Neon
		fallback.Color = Color3.fromRGB(255, 58, 114)
		fallback.Size = Vector3.new(2.8, 0.25, 0.9)
		fallback.CFrame = CFrame.lookAt(spawnPos, spawnPos + velocity)
		fallback.Parent = ctx.folder
		part = fallback
	end
	local speed = math.max(velocity.Magnitude, 1)
	table.insert(projectiles, {
		part = part,
		model = projModel,
		position = spawnPos,
		velocity = velocity,
		expiresAt = t + maxDistance / speed + 0.1,
		damage = damage,
		reflected = false,
		isTracer = true,
		isCrossSlash = true,
		originPos = spawnPos,
		maxDistance = maxDistance,
		canParry = true,
		shooter = enemy,
	})
end

local function reflectDirection(origin: Vector3, currentVelocity: Vector3, shooter: Enemy?): Vector3
	if shooter and not shooter.dead and shooter.body and shooter.body.Parent then
		local toShooter = Vector3.new(shooter.body.Position.X - origin.X, 0, shooter.body.Position.Z - origin.Z)
		if toShooter.Magnitude > 1e-3 then
			return toShooter.Unit
		end
	end
	local bestDir: Vector3? = nil
	local bestDist = math.huge
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.body and enemy.body.Parent then
			local delta = Vector3.new(enemy.body.Position.X - origin.X, 0, enemy.body.Position.Z - origin.Z)
			local dist = delta.Magnitude
			if dist > 1e-3 and dist < bestDist then
				bestDist = dist
				bestDir = delta.Unit
			end
		end
	end
	if bestDir then
		return bestDir
	end
	return if currentVelocity.Magnitude > 1e-3 then -currentVelocity.Unit else Vector3.new(0, 0, -1)
end

local function applyProjectileParry(shot: Projectile, player: Player, position: Vector3, t: number): Vector3
	-- Deflect the shot back toward the shooter (or nearest enemy) at boosted speed.
	local dir = reflectDirection(position, shot.velocity, shot.shooter)
	local speed = shot.velocity.Magnitude * Config.PARRY_PROJECTILE_SPEED_MULTIPLIER
	shot.reflected = true
	shot.velocity = dir * speed
	local stats = PermanentStats.of(player)
	shot.damage = Config.PARRY_PROJECTILE_DAMAGE * (1 + stats.parryProjectileDamage)
	shot.armorMult = 1 + stats.eliteArmorDamage
	shot.expiresAt = t + Config.PARRY_PROJECTILE_LIFE
	if shot.model then
		for _, desc in ipairs(shot.model:GetDescendants()) do
			if
				desc:IsA("BasePart")
				and (desc.Material == Enum.Material.Neon or desc.Material == Enum.Material.ForceField)
			then
				desc.Color = PARRIED_SHOT_COLOR
			elseif desc:IsA("Trail") then
				desc.Color = ColorSequence.new(PARRIED_SHOT_COLOR)
			elseif desc:IsA("PointLight") then
				desc.Color = PARRIED_SHOT_COLOR
			end
		end
	else
		shot.part.Color = PARRIED_SHOT_COLOR
		if shot.isTracer then
			shot.part.Size = PARRIED_TRACER_SIZE
		elseif not shot.isAxe then
			shot.part.Size = PARRIED_BALL_SIZE
		end
	end
	return position + dir * PARRY_EXIT_OFFSET
end

local function finishProjectile(shot: Projectile, prevPos: Vector3, axeMissed: boolean, t: number)
	if shot.isAxe and shot.shooter and not shot.shooter.dead then
		local thrower = shot.shooter
		thrower.axeInFlight = false
		if axeMissed then
			-- Thrown axe missed the player: embed it on the floor so the enemy must run
			-- over and retrieve it before fighting with it again.
			Axe.clearDroppedAxe(thrower)
			local landPos = Common.clampEnemyPos(prevPos, DROPPED_AXE_CLEARANCE)
			local droppedPos = Vector3.new(landPos.X, 0, landPos.Z)
			thrower.droppedAxePos = droppedPos
			thrower.droppedAxePart = Axe.createDroppedAxe(droppedPos)
			thrower.axeRetrieveStartedAt = t
			thrower.model:SetAttribute(Attr.Enemy.AxeThrown, true)
			if t >= thrower.stunUntil and thrower.state.stage ~= "hitstun" then
				thrower.state = Brain.enterAxeRetrieve(thrower.state)
				Common.setTelegraph(thrower, false)
				Common.syncPhase(thrower, t)
			end
			Remotes.CombatSfx:FireAllClients("enemyAxeEmbed", landPos)
		else
			-- Axe struck a player (or finished a parry bounce): returns cleanly to hand.
			thrower.model:SetAttribute(Attr.Enemy.AxeThrown, false)
		end
	end
	if shot.model then
		shot.model:Destroy()
	else
		shot.part:Destroy()
	end
end

local function updateProjectileVisual(shot: Projectile, position: Vector3, dt: number)
	shot.position = position
	if shot.isAxe then
		local spinAngle = (shot.spinAngle or 0) + dt * AXE_SPIN_RATE
		shot.spinAngle = spinAngle
		local baseCf = if shot.velocity.Magnitude > 1e-3
			then CFrame.lookAt(position, position + shot.velocity)
			else CFrame.new(position)
		-- Spin the battle-axe flat-tilted in its blade plane so the full crescent silhouette
		-- and glowing plasma edge read clearly from the isometric camera.
		local spinCf = baseCf * CFrame.Angles(0, 0, AXE_BLADE_TILT) * CFrame.Angles(spinAngle, 0, 0)
		if shot.model then
			shot.model:PivotTo(spinCf)
		else
			shot.part.CFrame = spinCf
		end
	elseif shot.model then
		local cf = if shot.velocity.Magnitude > 1e-3
			then CFrame.lookAt(position, position + shot.velocity)
			else CFrame.new(position)
		if shot.spinAngle ~= nil then
			local nextSpin = shot.spinAngle + dt * 10
			shot.spinAngle = nextSpin
			cf *= CFrame.Angles(0, 0, nextSpin)
		end
		shot.model:PivotTo(cf)
	elseif shot.isTracer and shot.velocity.Magnitude > 1e-3 then
		shot.part.CFrame = CFrame.lookAt(position, position + shot.velocity)
	else
		shot.part.Position = position
	end
end

local function hitReflectedProjectile(shot: Projectile, position: Vector3): boolean
	local candidates = grid:queryRadius(position.X, position.Z, Config.PROJECTILE_HIT_RADIUS + ctx.maxEnemyRadius)
	for _, enemy in ipairs(candidates) do
		if not enemy.dead and enemy.body and enemy.body.Parent then
			local dx = enemy.body.Position.X - position.X
			local dz = enemy.body.Position.Z - position.Z
			local hitRange = Config.PROJECTILE_HIT_RADIUS + enemy.radius
			if dx * dx + dz * dz <= hitRange * hitRange then
				ctx.api.damage(
					enemy,
					shot.damage,
					{ tier = "medium", sourcePos = position, armorMult = shot.armorMult }
				)
				Remotes.CombatSfx:FireAllClients("playerHit", enemy.body.Position)
				return true
			end
		end
	end
	return false
end

local function hitPlayerProjectile(
	shot: Projectile,
	position: Vector3,
	list: { TargetEntry },
	t: number
): (boolean, Vector3)
	for _, target in ipairs(list) do
		local barrierUp = Abilities.isBarrierActive(
			target.player:GetAttribute(Attr.Player.ProtectBuffUntil),
			target.player:GetAttribute(Attr.Player.ProtectShieldHP),
			t
		)
		local hitRadius = if barrierUp
			then math.max(Config.PROJECTILE_HIT_RADIUS, Config.PROTECT_BARRIER_RADIUS)
			else Config.PROJECTILE_HIT_RADIUS
		local hitHeight = if barrierUp
			then math.max(Config.PROJECTILE_HIT_HEIGHT, Config.PROTECT_BARRIER_RADIUS)
			else Config.PROJECTILE_HIT_HEIGHT
		-- Checked in 3D (X/Z + Y): a dashing or jumping player is not hit, and the shot
		-- carries on past them; an active Barrera intercepts shots right on its outer dome.
		if Hitbox.inEllipsoid(position, target.root.Position, hitRadius, hitHeight) then
			ctx.attackerKind = if shot.shooter then shot.shooter.kind else nil
			local landed, outcome =
				ctx.hurt(target.player, shot.damage, { canBlock = true, canParry = shot.canParry, origin = position })
			if outcome == "parry" then
				return false, applyProjectileParry(shot, target.player, position, t)
			elseif landed then
				if shot.isChainHook and not barrierUp then
					local stunDur = (shot.chainStun or 0.65) * (if outcome == "block" then 0.45 else 1)
					local stunPlayer = ctx.stunPlayer
					if stunPlayer and stunDur > 0 then
						stunPlayer(target.player, stunDur)
					end
					-- Drag the hooked player toward the Jailer (or toward a coordinated Exploder/Colossus
					-- under "El Gancho Suicida" / "La Pinza") using the wall-safe Knockback path.
					-- If the Jailer died while the hook was in flight, skip the pull rather than
					-- yanking the player toward world origin.
					local synergyAnchor = SynergyDirector.onJailerHookHit(shot.shooter, target, t)
					local anchorPos: Vector3? = synergyAnchor
						or if shot.shooter
								and not shot.shooter.dead
								and shot.shooter.body.Parent
							then shot.shooter.body.Position
							else nil
					if anchorPos then
						local toAnchor =
							Vector3.new(anchorPos.X - target.root.Position.X, 0, anchorPos.Z - target.root.Position.Z)
						local dist = toAnchor.Magnitude
						if dist > 4.5 then
							local pullShare = if outcome == "block" then 0.4 else (shot.chainPullFraction or 0.72)
							local pullDist = math.min((dist - 4.0) * pullShare, 24)
							local pullSeconds = 0.34
							Remotes.Knockback:FireClient(
								target.player,
								toAnchor.Unit,
								pullDist / pullSeconds,
								0,
								pullSeconds
							)
						end
						Remotes.EnemyAnim:FireAllClients(
							"jailerChain",
							if shot.shooter and shot.shooter.model.Parent then shot.shooter.model else nil,
							anchorPos,
							target.root.Position
						)
					end
					Remotes.CombatSfx:FireAllClients("enemyJailerHook", target.root.Position)
					-- Carcelero de Cadenas: Grillete de Lastre applies 2.5 s -25% move slow on hit.
					if ctx.applySlow then
						ctx.applySlow(target.player, Config.JAILER_SHACKLE_SLOW, Config.JAILER_SHACKLE_DURATION)
					end
				end
				-- Cazador de Brujas: Virote Marcador applies -15% defense for 4 s on every 3rd shot.
				if shot.isMarkerBolt and not barrierUp and ctx.applyArmorShred then
					ctx.applyArmorShred(target.player, Config.RIFLE_MARKER_ARMOR_SHRED, Config.RIFLE_MARKER_DURATION)
				end
				return true, position
			end
		end
	end
	return false, position
end

-- Sweeps the stretch between the body and the barrel once along the lane exactly as a shot
-- spawned at the body would have crossed it: a player pressed against the Cazador's flank is hit
-- as before, and cover in between still stops it.
local function sweepPointBlank(
	shot: Projectile,
	pointBlank: Vector3,
	position: Vector3,
	list: { TargetEntry },
	t: number
): (boolean, Vector3)
	shot.pointBlankFrom = nil
	local span = Vector3.new(position.X - pointBlank.X, 0, position.Z - pointBlank.Z)
	local samples = math.max(math.ceil(span.Magnitude / (Config.PROJECTILE_HIT_RADIUS * POINT_BLANK_STEP_FACTOR)), 1)
	local obstacleRadius = Config.PROJECTILE_HIT_RADIUS * Config.PROJECTILE_OBSTACLE_RADIUS_FACTOR
	local obstacles = Common.activeObstacles()
	for s = 0, samples - 1 do
		local probe = pointBlank + span * (s / samples)
		if Arena.hitsObstacle(probe, obstacleRadius, obstacles) then
			break
		end
		local hit, at = hitPlayerProjectile(shot, probe, list, t)
		if hit or shot.reflected then
			return hit, at
		end
	end
	return false, position
end

local function steerHoming(shot: Projectile, list: { TargetEntry }, dt: number)
	local turnRate = shot.homingTurnRate
	if not turnRate or turnRate <= 0 or shot.reflected or #list == 0 then
		return
	end
	local speed = Vector3.new(shot.velocity.X, 0, shot.velocity.Z).Magnitude
	if speed < 1e-3 then
		return
	end
	local bestTarget: BasePart? = nil
	local bestDist = math.huge
	for _, entry in ipairs(list) do
		local d = (entry.root.Position - shot.position).Magnitude
		if d < bestDist then
			bestDist = d
			bestTarget = entry.root
		end
	end
	if not bestTarget then
		return
	end
	local desired = Vector3.new(bestTarget.Position.X - shot.position.X, 0, bestTarget.Position.Z - shot.position.Z)
	if desired.Magnitude < 1e-3 then
		return
	end
	local curDir = Vector3.new(shot.velocity.X, 0, shot.velocity.Z).Unit
	local wantDir = desired.Unit
	local dot = math.clamp(curDir:Dot(wantDir), -1, 1)
	local angle = math.acos(dot)
	local maxStep = turnRate * dt
	if angle > 1e-3 then
		local crossY = curDir.X * wantDir.Z - curDir.Z * wantDir.X
		local step = math.min(angle, maxStep) * (if crossY >= 0 then 1 else -1)
		local c, s = math.cos(step), math.sin(step)
		local nextDir = Vector3.new(curDir.X * c - curDir.Z * s, 0, curDir.X * s + curDir.Z * c).Unit
		shot.velocity = Vector3.new(nextDir.X * speed, shot.velocity.Y, nextDir.Z * speed)
	end
end

function Projectiles.step(
	list: { TargetEntry },
	dt: number,
	t: number,
	isBlockedByWall: ((Vector3, number) -> boolean)?
)
	for i = #projectiles, 1, -1 do
		local shot = projectiles[i]
		steerHoming(shot, list, dt)
		local prevPos = shot.position
		local position = prevPos + shot.velocity * dt
		local laneY = shot.laneY
		if laneY and shot.velocity.Y < 0 and position.Y <= laneY then
			-- Sunk from the muzzle onto the lane: fly level from here, or it dives into the floor.
			position = Vector3.new(position.X, laneY, position.Z)
			shot.velocity = Vector3.new(shot.velocity.X, 0, shot.velocity.Z)
		end
		local done = t >= shot.expiresAt
		local axeMissed = false

		local pointBlank = shot.pointBlankFrom
		if pointBlank and not done then
			done, position = sweepPointBlank(shot, pointBlank, position, list, t)
		end

		if
			not done
			and (shot.isAxe or shot.isChainHook or shot.isCrossSlash)
			and not shot.reflected
			and shot.originPos
			and shot.maxDistance
		then
			local traveled = Vector3.new(position.X - shot.originPos.X, 0, position.Z - shot.originPos.Z).Magnitude
			if traveled >= shot.maxDistance then
				done = true
				axeMissed = shot.isAxe == true
			end
		end
		if not done then
			local inside = Arena.clamp(position, Config.ROOM_SIZE, 0)
			local obsRadius = Config.PROJECTILE_HIT_RADIUS * Config.PROJECTILE_OBSTACLE_RADIUS_FACTOR
			if
				inside.X ~= position.X
				or inside.Z ~= position.Z
				or Arena.hitsObstacle(position, obsRadius, Common.activeObstacles())
				or (isBlockedByWall ~= nil and isBlockedByWall(position, obsRadius))
			then
				done = true
				axeMissed = shot.isAxe == true and not shot.reflected
			end
		end
		local hitTarget = false
		if not done then
			if shot.reflected then
				done = hitReflectedProjectile(shot, position)
			else
				done, position = hitPlayerProjectile(shot, position, list, t)
				hitTarget = done
			end
		end

		if done then
			if shot.isChainHook and not shot.reflected and not hitTarget then
				SynergyDirector.onJailerHookMiss(shot.shooter, list, t)
			end
			finishProjectile(shot, prevPos, axeMissed, t)
			table.remove(projectiles, i)
		else
			updateProjectileVisual(shot, position, dt)
		end
	end
end

-- Every shot off the board, with no hit and no axe drop: the room resetting.
function Projectiles.clear()
	for _, shot in ipairs(projectiles) do
		if shot.model then
			shot.model:Destroy()
		else
			shot.part:Destroy()
		end
	end
	table.clear(projectiles)
end

return Projectiles
