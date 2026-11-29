--[[
	The enemies: spawning them, moving them, letting them act, and taking damage.

	Enemies are anchored parts the server moves every Heartbeat, not Humanoid rigs. A rig per enemy
	brings physics, pathfinding and a network owner the game does not need in a flat room, and
	its cost is paid per enemy — exactly the number a horde game wants to be large. What an enemy
	*decides* is `shared/features/enemies/Brain`, pure and tested; this module only carries it out.

	Who gets hurt is never decided here: `hurt` is CombatService's, passed in, so the dash's
	invulnerability applies to every source of damage without this module knowing it exists.
	See docs/combat.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Brain = require(Shared.features.enemies.Brain)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local Facing = require(Shared.features.enemies.Facing)
local GothicRig = require(Shared.features.enemies.GothicRig)
local Hitbox = require(Shared.features.enemies.Hitbox)
local Melee = require(Shared.features.combat.Melee)
local SpatialGrid = require(Shared.features.enemies.SpatialGrid)
local Tactics = require(Shared.features.enemies.Tactics)
local Waves = require(Shared.features.enemies.Waves)

local EnemyService = {}

type PartVisual = {
	part: BasePart,
	color: Color3,
	material: Enum.Material,
}

export type Enemy = {
	kind: string,
	modelName: string?,
	weapon: string?,
	hasJoints: boolean,
	spec: EnemySpecs.ResolvedEnemySpec,
	model: Model,
	body: BasePart,
	visuals: { PartVisual },
	flashToken: number,
	fill: Frame,
	radius: number,
	health: number,
	state: Brain.State,
	dead: boolean,
	grabTarget: Player?,
	grabProgress: number,
	nextGrabDamageAt: number,
	wanderHeading: Vector3,
	wanderUntil: number,
	orbitSign: number,
	orbitFlipAt: number,
	sectorJitter: number,
	radiusBias: number,
	lungeDirection: Vector3?,
	-- Grabber rush: heading locked at launch, and who it has already run into this rush so a
	-- player standing in its path is hit once, not every frame they overlap.
	rushDirection: Vector3?,
	rushHit: { [Player]: boolean }?,
	-- Tank taunt: the player this enemy must target until `tauntUntil` (server time).
	tauntedBy: Player?,
	tauntUntil: number,
	-- Support shockwave: a short push (velocity until `shoveUntil`) and a slow (its whole step runs
	-- at `slowFactor` of real time until `slowUntil`).
	shoveVelocity: Vector3?,
	shoveUntil: number,
	slowFactor: number,
	slowUntil: number,
	-- Hard stun (Tank war cry, Support shockwave, Heavy slams): enemy cannot move, attack, or fuse.
	stunUntil: number,
	burstLeft: number,
	nextBurstAt: number,
	aimAtTargetUntil: number,
	beamDirection: Vector3?,
	beamLocked: boolean,
	evadeOrigin: Vector3?,
	evadeTarget: Vector3?,
	evadeStartedAt: number,
	evadeDuration: number,
	phantomOrigin: Vector3?,
	phantomTarget: Vector3?,
	phantomStartedAt: number,
	phantomDuration: number,
	phantomStepIndex: number,
	bossConeDir: Vector3?,
	bossLeapOrigin: Vector3?,
	bossLeapTarget: Vector3?,
	bossLeapStartedAt: number,
	bossLeapDuration: number,
	axeInFlight: boolean,
	droppedAxePart: Model?,
	droppedAxePos: Vector3?,
	staggerStacks: number,
	dazeUntil: number,
	hitCount: number,
	knockbackDir: Vector3?,
	knockbackSpeed: number,
	knockbackEndsAt: number,
	contactHitAt: { [Player]: number },
	myDashDir: Vector3?,
	myDashHit: { [Player]: boolean }?,
	mySweepBaseDir: Vector3?,
	mySweepSign: number,
	mySweepStartedAt: number,
	mySweepDuration: number,
	mySweepHitAt: { [Player]: number },
	gonGravityPos: Vector3?,
	gonGravityRing: Part?,
	gonGravityCore: Part?,
	gonGravityNextPullAt: number,
	passive: boolean?,
}

type ShockRing = {
	origin: Vector3,
	startedAt: number,
	duration: number,
	maxRadius: number,
	height: number,
	damage: number,
	hit: { [Player]: boolean },
	part: Part,
}

export type HitInfo = {
	tier: ("light" | "medium" | "heavy")?,
	sourcePos: Vector3?,
}

type HazardZone = {
	position: Vector3,
	radius: number,
	height: number,
	launchedAt: number,
	telegraphDuration: number,
	telegraphEndsAt: number,
	expiresAt: number,
	detonated: boolean,
	impactDamage: number,
	tickDamage: number,
	tickEvery: number,
	nextTickAt: number,
	shellOrigin: Vector3,
	partOuter: Part,
	partInner: Part,
	partShell: Part?,
}

type Projectile = {
	part: BasePart,
	model: Model?,
	position: Vector3,
	velocity: Vector3,
	expiresAt: number,
	damage: number,
	reflected: boolean,
	isTracer: boolean,
	isAxe: boolean?,
	originPos: Vector3?,
	maxDistance: number?,
	spinAngle: number?,
	canParry: boolean,
	shooter: Enemy?,
	-- Height the shot levels out at once it has sunk from a raised muzzle (see `fire`).
	laneY: number?,
	-- Where the shot would have spawned before it left from the muzzle: the first step sweeps the
	-- lane from here to the barrel, so spawning ahead of the body spares nobody standing beside it.
	pointBlankFrom: Vector3?,
}

type TargetEntry = {
	player: Player,
	root: BasePart,
}

type ShockRingSpec = {
	origin: Vector3,
	maxRadius: number,
	duration: number,
	height: number,
	damage: number,
	color: Color3,
	t: number,
}

type ClearActionOpts = {
	clearBoss: boolean?,
	clearRush: boolean?,
	clearPhantom: boolean?,
	clearTelegraph: boolean?,
}

type StepContext = {
	enemy: Enemy,
	list: { TargetEntry },
	grabbedPositions: { Vector3 },
	target: TargetEntry,
	distance: number,
	canAttack: boolean,
	sectorAngle: number,
	dt: number,
	t: number,
	before: Brain.Phase,
	position: Vector3,
	state: Brain.State,
	intent: Brain.Intent,
	phaseSpec: EnemySpecs.ResolvedPhaseSpec,
	attack: EnemySpecs.ResolvedAttack?,
}

-- How far inside the walls an enemy is kept.
local WALL_MARGIN = 3
local FLASH_SECONDS = 0.08
local HIT_COLOR = Color3.new(1, 1, 1)
local PARRIED_SHOT_COLOR = Color3.fromRGB(255, 225, 90)
local DEFAULT_FLAT_DIR = Vector3.new(0, 0, -1)

local CLEAR_NO_TARGET_OPTS: ClearActionOpts = { clearRush = true, clearPhantom = true, clearTelegraph = true }
local CLEAR_STUN_OPTS: ClearActionOpts =
	{ clearRush = true, clearPhantom = true, clearBoss = true, clearTelegraph = false }
local CLEAR_HITSTUN_OPTS: ClearActionOpts = { clearTelegraph = true }

local hurt: (Player, number, { canDodge: boolean?, canBlock: boolean?, canParry: boolean?, heavy: boolean?, origin: Vector3? }?) -> (boolean, string?) =
	nil :: any
local onKill: ((Vector3) -> ())? = nil
local canGrab: ((Player) -> boolean)? = nil
local setGrabbed: ((Player, boolean, number?, number?) -> ())? = nil
local warnGrab: ((Player, number) -> ())? = nil
local warnParry: ((Player, number) -> ())? = nil
local stunPlayer: ((Player, number) -> ())? = nil
-- ClassService's "somebody is still choosing a class": the whole board waits while it is true.
local isPaused: (() -> boolean)? = nil
local folder: Folder = nil :: any
local worldRef: Instance? = nil

local enemies: { Enemy } = {}
local projectiles: { Projectile } = {}
local hazardZones: { HazardZone } = {}
local shockRings: { ShockRing } = {}
local destroyHazardZone: (HazardZone) -> ()
local variantCursor: { [string]: number } = {}
local lastRangedShotAt: { [Player]: number } = {}
local lastAreaLaunchAt: { [Player]: number } = {}
local nextOrbitSign = 1
local grid = SpatialGrid.new(Config.ENEMY_GRID_CELL_SIZE)
local separationScratch: { Enemy } = {}
local neighborPosScratch: { Vector3 } = {}
-- Reused per-step scratch context so `stepEnemy` allocates zero tables per enemy per Heartbeat.
-- Safe because `stepEnemy` is synchronous and non-reentrant; `task.delay` callbacks must never capture it.
local stepCtx: StepContext = {} :: any
local maxEnemyRadius = 0
local debugAiMode: "normal" | "noAttack" | "frozen" = "normal"

local function pickVariant(kind: string, spec: any, requestedWeapon: string?): (string?, string?, any?)
	local variants = spec.variants
	if type(variants) == "table" and #variants > 0 then
		if type(requestedWeapon) == "string" and requestedWeapon ~= "" then
			for _, v in ipairs(variants) do
				if v.weapon == requestedWeapon then
					return v.model, v.weapon, v
				end
			end
		end
		local totalWeight = 0
		local hasWeights = false
		for _, v in ipairs(variants) do
			if type(v.weight) == "number" and v.weight > 0 then
				hasWeights = true
				totalWeight += v.weight
			else
				totalWeight += 1
			end
		end
		if hasWeights and totalWeight > 0 then
			local roll = math.random() * totalWeight
			local acc = 0
			for _, v in ipairs(variants) do
				acc += if type(v.weight) == "number" and v.weight > 0 then v.weight else 1
				if roll <= acc then
					return v.model, v.weapon, v
				end
			end
			local last = variants[#variants]
			return last.model, last.weapon, last
		end
		local idx = variantCursor[kind]
		if not idx then
			idx = math.random(1, #variants)
		else
			idx = (idx % #variants) + 1
		end
		variantCursor[kind] = idx
		local choice = variants[idx]
		return choice.model, choice.weapon, choice
	end
	return spec.model, nil, nil
end

-- Moves an enemy cleanly: rigged Motor6D models only update `Body.CFrame` so the client's
-- 60 FPS `Motor6D.C0` limb animations are never overwritten by server replication.
local function moveEnemy(enemy: Enemy, nextCFrame: CFrame)
	if enemy.hasJoints then
		enemy.body.CFrame = nextCFrame
	else
		enemy.model:PivotTo(nextCFrame)
	end
end

local function activePhaseSpec(enemy: Enemy): EnemySpecs.ResolvedPhaseSpec
	return enemy.spec.phases[enemy.state.bossPhase] or enemy.spec.phases[1]
end

local function syncPhase(enemy: Enemy, t: number)
	local state = enemy.state
	local activeAtk = if state.activeAttackId then activePhaseSpec(enemy).attacksById[state.activeAttackId] else nil
	enemy.model:SetAttribute("Phase", state.phase)
	enemy.model:SetAttribute("PhaseStartedAt", t)
	enemy.model:SetAttribute("PhaseDuration", math.max((state.endsAt or 0) - t, 0))
	enemy.model:SetAttribute("AttackId", state.activeAttackId)
	enemy.model:SetAttribute("AttackPose", EnemySpecs.attackPoseForStage(activeAtk, state.stage))
end

local function resetBrainPreservingPhase(enemy: Enemy, t: number)
	local keepPhase = enemy.state.bossPhase
	local phaseSpec = enemy.spec.phases[keepPhase] or enemy.spec.phases[1]
	enemy.state = Brain.initial(t, phaseSpec, keepPhase)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Resolves the active arena layout's obstacle table dynamically whenever RunService swaps arenas.
local function activeObstacles(): { Waves.Obstacle }
	return Config.getArenaObstacles(worldRef and worldRef:GetAttribute("ArenaModel"))
end

-- Keeps any enemy (or grab hold point) strictly inside the room perimeter and outside every
-- solid arena structure/prop (pillars, bunkers, cryo tanks, crates, consoles, racks, pallets).
local function clampEnemyPos(candidate: Vector3, radius: number): Vector3
	local clamped = Waves.clamp(candidate, Config.ROOM_SIZE, WALL_MARGIN)
	local cleared = Waves.avoidObstacles(clamped, radius, activeObstacles())
	return Waves.clamp(cleared, Config.ROOM_SIZE, WALL_MARGIN)
end

-- Returns `(freeTargets, grabbedPositions)`: non-grabbed living players for enemies to chase,
-- and grabbed player positions so roaming enemies steer clear when no free target exists.
local function targets(): ({ { player: Player, root: BasePart } }, { Vector3 })
	local list = {}
	local grabbed = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") and player:GetAttribute("Downed") ~= true then
			if player:GetAttribute("Grabbed") == true then
				table.insert(grabbed, root.Position)
			else
				table.insert(list, { player = player, root = root })
			end
		end
	end
	return list, grabbed
end

local function randomHeading(): Vector3
	local angle = math.random() * math.pi * 2
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- Strong anti-clumping repulsion via the spatial grid in O(local) rather than O(N^2).
-- Ranged units push farther apart from each other (`AI_RANGED_SPACING`) to form crossfire angles.
local function separationPush(enemy: Enemy, position: Vector3): Vector3
	local isArtilleryOrRanged = enemy.kind == "ranged" or enemy.kind == "area"
	local spacing = if isArtilleryOrRanged then Config.AI_RANGED_SPACING else Config.ENEMY_SPACING
	local neighbors = grid:queryRadius(position.X, position.Z, spacing, separationScratch)
	table.clear(neighborPosScratch)
	for _, other in ipairs(neighbors) do
		if other ~= enemy and not other.dead then
			local otherFar = other.kind == "ranged" or other.kind == "area"
			if not isArtilleryOrRanged or otherFar or (position - other.body.Position).Magnitude < Config.ENEMY_SPACING then
				table.insert(neighborPosScratch, other.body.Position)
			end
		end
	end
	return Tactics.antiClumpPush(position, neighborPosScratch, spacing, enemy.orbitSign, Config.AI_SEPARATION_WEIGHT)
end

local function flatDirTo(from: Vector3, to: Vector3, fallback: Vector3?): Vector3
	local delta = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if delta.Magnitude > 1e-3 then
		return delta.Unit
	end
	return fallback or DEFAULT_FLAT_DIR
end

local function flatDirOrFacing(from: Vector3, to: Vector3, body: BasePart): Vector3
	local look = body.CFrame.LookVector
	local facing = Vector3.new(look.X, 0, look.Z)
	return flatDirTo(from, to, if facing.Magnitude > 1e-3 then facing.Unit else nil)
end

type TurnMode = "travel" | "aim" | "windup"

-- Eased, speed-capped yaw toward `desiredDir` (Facing.turnToward): an uncapped blend spun a
-- Cazador round in a frame or two to shoot. `mode` picks the walking, aiming or windup rates.
local function blendFlatFacing(body: BasePart, desiredDir: Vector3, dt: number, mode: TurnMode): Vector3
	local look = body.CFrame.LookVector
	local current = if Vector3.new(look.X, 0, look.Z).Magnitude > 1e-3 then look else DEFAULT_FLAT_DIR
	if mode == "windup" then
		return Facing.turnToward(current, desiredDir, dt, Config.ENEMY_WINDUP_TURN_RATE, math.rad(Config.ENEMY_WINDUP_MAX_TURN_DEG))
	elseif mode == "aim" then
		return Facing.turnToward(current, desiredDir, dt, Config.ENEMY_AIM_TURN_RATE, math.rad(Config.ENEMY_AIM_MAX_TURN_DEG))
	end
	return Facing.turnToward(current, desiredDir, dt, Config.ENEMY_TURN_RATE, math.rad(Config.ENEMY_MAX_TURN_DEG))
end

local function placeAndTrack(enemy: Enemy, pos: Vector3, lookAtPos: Vector3)
	local nextCFrame = if (lookAtPos - pos).Magnitude > 1e-3 then CFrame.lookAt(pos, lookAtPos) else CFrame.new(pos)
	moveEnemy(enemy, nextCFrame)
	grid:move(enemy, pos.X, pos.Z)
end

local function phantomFinisherPos(enemy: Enemy, position: Vector3, targetRoot: BasePart): Vector3
	local look = targetRoot.CFrame.LookVector
	local backFlat = Vector3.new(-look.X, 0, -look.Z)
	local fallback = if backFlat.Magnitude > 1e-3 then backFlat.Unit else DEFAULT_FLAT_DIR
	local offsetDir = flatDirTo(targetRoot.Position, position, fallback)
	return clampEnemyPos(targetRoot.Position + offsetDir * 4.4, enemy.radius)
end

local function diagonalBackstep(towardUnit: Vector3, orbitSign: number): Vector3
	local back = -towardUnit
	local side = Vector3.new(-back.Z * orbitSign, 0, back.X * orbitSign) * 0.45
	return (back + side).Unit
end

local function healthBar(body: BasePart, height: number): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "Health"
	gui.Size = UDim2.fromScale(4, 0.45)
	gui.StudsOffset = Vector3.new(0, height / 2 + 1.5, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = body

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	back.BorderSizePixel = 0
	back.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 70, 70)
	fill.BorderSizePixel = 0
	fill.Parent = back

	gui.Parent = body
	return fill
end

local function attachSphereMesh(part: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
end

-- A short-lived visual the server owns, so every player sees it. Passing a distinct
-- `verticalRadius` renders a non-uniform oval via SpecialMesh (PartType.Ball clamps to a sphere).
local function burst(position: Vector3, radius: number, color: Color3, verticalRadius: number?)
	local part = Instance.new("Part")
	local heightRadius = verticalRadius or radius
	if math.abs(heightRadius - radius) > 1e-3 then
		part.Shape = Enum.PartType.Block
		attachSphereMesh(part)
	else
		part.Shape = Enum.PartType.Ball
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Transparency = 0.18
	part.Size = Vector3.one * 2
	part.Position = position
	part.Parent = folder
	local targetSize = Vector3.new(radius * 2, heightRadius * 2, radius * 2)
	TweenService:Create(
		part,
		TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = targetSize, Transparency = 1 }
	):Play()
	task.delay(0.35, function()
		part:Destroy()
	end)
end

local function setTelegraph(enemy: Enemy, on: boolean, color: Color3?)
	-- Crisp zero-bloom Highlight outline while telegraphing an attack or ability (never turns the
	-- whole body Neon, which over-blooms under AgX tonemapping). Destroyed immediately when off so
	-- active Highlights stay well under Roblox's 31-instance limit.
	local existing = enemy.model:FindFirstChild("TelegraphHighlight")
	if not on then
		if existing then
			existing:Destroy()
		end
		return
	end
	local tint = color or Color3.fromRGB(255, 190, 85)
	local hl: Highlight
	if existing and existing:IsA("Highlight") then
		hl = existing
	else
		hl = Instance.new("Highlight")
		hl.Name = "TelegraphHighlight"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = 0.72
		hl.OutlineTransparency = 0.08
		hl.Parent = enemy.model
	end
	hl.FillColor = tint
	hl.OutlineColor = tint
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
		syncPhase(enemy, t)
	end
	if setGrabbed then
		setGrabbed(victim, false, 0, Config.GRAB_ESCAPE_PRESSES)
	end
	if playEscapeSfx and enemy.body and enemy.body.Parent then
		Remotes.CombatSfx:FireAllClients("enemyGrabberEscape", enemy.body.Position)
	end
end

local function syncBossHud(enemy: Enemy?)
	if not worldRef then
		return
	end
	if enemy and not enemy.dead and enemy.spec.isBoss == true then
		worldRef:SetAttribute("BossName", enemy.spec.bossTitle or enemy.spec.displayName or "JEFE")
		worldRef:SetAttribute("BossHealth", math.max(enemy.health, 0))
		worldRef:SetAttribute("BossMaxHealth", enemy.spec.health)
		worldRef:SetAttribute("BossPhase", enemy.state.bossPhase)
	else
		worldRef:SetAttribute("BossName", "")
		worldRef:SetAttribute("BossHealth", 0)
		worldRef:SetAttribute("BossMaxHealth", 0)
		worldRef:SetAttribute("BossPhase", 0)
	end
end

local function clearBossEffects(enemy: Enemy)
	enemy.myDashDir = nil
	enemy.myDashHit = nil
	enemy.mySweepBaseDir = nil
	table.clear(enemy.mySweepHitAt)
	enemy.gonGravityPos = nil
	if enemy.gonGravityRing and enemy.gonGravityRing.Parent then
		enemy.gonGravityRing:Destroy()
	end
	enemy.gonGravityRing = nil
	if enemy.gonGravityCore and enemy.gonGravityCore.Parent then
		enemy.gonGravityCore:Destroy()
	end
	enemy.gonGravityCore = nil
	if enemy.model and enemy.model.Parent then
		enemy.model:SetAttribute("MyDashDir", nil)
		enemy.model:SetAttribute("SweepDir", nil)
		enemy.model:SetAttribute("SweepActive", false)
	end
end

local function tryTriggerPhaseShift(enemy: Enemy, t: number): boolean
	local nextPhase = enemy.spec.phases[enemy.state.bossPhase + 1]
	if
		not nextPhase
		or not nextPhase.hpThreshold
		or enemy.state.stage == "bossPhaseShift"
		or enemy.health / math.max(enemy.spec.health, 1) > nextPhase.hpThreshold
	then
		return false
	end
	-- Sequential burst-damage guard for 3+ phase bosses: if a single massive hit would also cross
	-- the *following* phase's threshold, clamp HP just above it so no boss phase is ever skipped.
	local followingPhase = enemy.spec.phases[enemy.state.bossPhase + 2]
	if followingPhase and followingPhase.hpThreshold then
		local floorHp = math.floor(enemy.spec.health * followingPhase.hpThreshold) + 1
		if enemy.health < floorHp then
			enemy.health = floorHp
			enemy.model:SetAttribute("Health", enemy.health)
			enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
		end
	end
	local nextState, shifted = Brain.triggerPhaseShift(enemy.state, nextPhase.phaseIndex, nextPhase.shiftDuration, t)
	if not shifted then
		return false
	end
	clearBossEffects(enemy)
	enemy.state = nextState
	setTelegraph(enemy, true, nextPhase.telegraphColor)
	syncPhase(enemy, t)
	burst(enemy.body.Position, 16, nextPhase.burstColor, 8)
	Remotes.CombatSfx:FireAllClients(nextPhase.sfx, enemy.body.Position)
	return true
end

local function clearActionState(enemy: Enemy, opts: ClearActionOpts?)
	enemy.burstLeft = 0
	enemy.lungeDirection = nil
	enemy.beamDirection = nil
	enemy.beamLocked = false
	if opts and opts.clearRush then
		enemy.rushDirection = nil
		enemy.rushHit = nil
	end
	if opts and opts.clearPhantom then
		enemy.phantomOrigin = nil
		enemy.phantomTarget = nil
		enemy.phantomStepIndex = 0
	end
	if opts and opts.clearBoss then
		enemy.bossConeDir = nil
		enemy.bossLeapOrigin = nil
		enemy.bossLeapTarget = nil
		clearBossEffects(enemy)
		enemy.model:SetAttribute("BossConeDir", nil)
		enemy.model:SetAttribute("BossLeapTarget", nil)
	end
	enemy.model:SetAttribute("BeamDir", nil)
	enemy.model:SetAttribute("BeamLocked", false)
	enemy.model:SetAttribute("ParryTelegraph", false)
	enemy.model:SetAttribute("AlertIcon", false)
	enemy.model:SetAttribute("SlamRadius", nil)
	if opts and opts.clearTelegraph then
		setTelegraph(enemy, false)
	end
end

local function clearDroppedAxe(enemy: Enemy)
	if enemy.droppedAxePart then
		enemy.droppedAxePart:Destroy()
		enemy.droppedAxePart = nil
	end
	enemy.droppedAxePos = nil
	enemy.axeInFlight = false
end

local function cloneBattleAxe(): (Model?, BasePart?)
	local models = ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild("EnemyBattleAxe")
	if not template or not template:IsA("Model") then
		return nil, nil
	end
	local axe = template:Clone()
	local pivot = axe.PrimaryPart or axe:FindFirstChild("Pivot")
	if not pivot or not pivot:IsA("BasePart") then
		axe:Destroy()
		return nil, nil
	end
	axe.PrimaryPart = pivot
	axe.WorldPivot = pivot.CFrame
	for _, desc in ipairs(axe:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	return axe, pivot
end

local function createDroppedAxe(pos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "DroppedEnemyAxe"
	local safeXZ = clampEnemyPos(pos, 1.8)
	local base = Vector3.new(safeXZ.X, 0, safeXZ.Z)

	-- Soft glowing pickup field on the floor so players & the unarmed enemy spot the dropped axe.
	local ring = Instance.new("Part")
	ring.Name = "PickupRing"
	ring.Shape = Enum.PartType.Block
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.ForceField
	ring.Color = Color3.fromRGB(255, 145, 55)
	ring.Transparency = 0.35
	ring.Size = Vector3.new(4.4, 0.22, 4.4)
	ring.CFrame = CFrame.new(base.X, 0.12, base.Z)
	attachSphereMesh(ring)
	ring.Parent = m

	-- Clone the real `.rbxmx` battle-axe embedded blade-first diagonally into the arena floor.
	local axeModel = cloneBattleAxe()
	if axeModel then
		axeModel.Name = "DroppedAxeModel"
		axeModel:PivotTo(CFrame.new(base.X, 1.35, base.Z) * CFrame.Angles(math.rad(-72), math.rad(25), math.rad(16)))
		axeModel.Parent = m
	end

	m.Parent = folder
	return m
end

local function throwAxe(enemy: Enemy, target: BasePart, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local aim = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	if aim.Magnitude < 1e-3 then
		return
	end
	local dir = aim.Unit
	local atk = attack or activePhaseSpec(enemy).attacksById.axeThrow
	local speed = (atk and atk.projectileSpeed) or 54
	local damage = (atk and atk.damage) or 18
	local maxDist = (atk and atk.params.maxDistance) or 40
	local spawnPos = Vector3.new(origin.X + dir.X * 2.2, Config.PROJECTILE_HEIGHT + 0.5, origin.Z + dir.Z * 2.2)

	enemy.axeInFlight = true
	enemy.model:SetAttribute("AxeThrown", true)

	local axeModel, pivot = cloneBattleAxe()
	local part: BasePart
	if axeModel and pivot then
		axeModel.Name = "ThrownAxe"
		axeModel:PivotTo(CFrame.lookAt(spawnPos, spawnPos + dir) * CFrame.Angles(0, 0, math.rad(76)))
		axeModel.Parent = folder
		part = pivot
	else
		local fallback = Instance.new("Part")
		fallback.Name = "ThrownAxe"
		fallback.Anchored = true
		fallback.CanCollide = false
		fallback.CanQuery = false
		fallback.CanTouch = false
		fallback.Material = Enum.Material.Neon
		fallback.Color = Color3.fromRGB(255, 92, 46)
		fallback.Size = Vector3.new(0.4, 1.4, 2.6)
		fallback.CFrame = CFrame.lookAt(spawnPos, spawnPos + dir)
		fallback.Parent = folder
		part = fallback
	end

	table.insert(projectiles, {
		part = part,
		model = axeModel,
		position = spawnPos,
		velocity = dir * speed,
		expiresAt = now() + (maxDist / math.max(speed, 1)) + 0.5,
		damage = damage,
		reflected = false,
		isTracer = false,
		isAxe = true,
		originPos = spawnPos,
		maxDistance = maxDist,
		spinAngle = 0,
		canParry = true,
		shooter = enemy,
	})
	if enemy.hasJoints then
		Remotes.EnemyAnim:FireAllClients("strike", enemy.model, "axe")
	end
	Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", origin)
end

local function kill(enemy: Enemy)
	if enemy.dead then
		return
	end
	enemy.dead = true
	if enemy.spec.isBoss == true then
		syncBossHud(nil)
		-- Clean up lingering boss-owned hazard zones & shock rings immediately on boss defeat (`HS-18`/`HS-20`).
		for _, zone in ipairs(hazardZones) do
			destroyHazardZone(zone)
		end
		table.clear(hazardZones)
		for _, ring in ipairs(shockRings) do
			if ring.part.Parent then
				ring.part:Destroy()
			end
		end
		table.clear(shockRings)
	end
	clearBossEffects(enemy)
	grid:remove(enemy)
	clearDroppedAxe(enemy)
	releaseGrab(enemy, now(), true)
	local position = enemy.body.Position
	if enemy.hasJoints and enemy.modelName then
		Remotes.EnemyAnim:FireAllClients("death", enemy.modelName, enemy.weapon, enemy.body.CFrame)
		burst(position, enemy.radius * 0.6, enemy.spec.color)
	else
		burst(position, enemy.radius, enemy.spec.color)
	end
	enemy.model:Destroy()
	if onKill then
		onKill(position)
	end
end

local function fire(enemy: Enemy, target: BasePart, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local aim = Vector3.new(target.Position.X - origin.X, 0, target.Position.Z - origin.Z)
	if aim.Magnitude < 1e-3 then
		return
	end
	local baseDir = aim.Unit
	-- The pre-aim turn has usually finished by now; whatever is left is forced only down to
	-- ENEMY_FIRE_MAX_AIM_ERROR_DEG (the old full snap read as the body teleporting round), and the
	-- aim hold below finishes the turn through the recoil.
	local heading = Facing.clampError(enemy.body.CFrame.LookVector, baseDir, math.rad(Config.ENEMY_FIRE_MAX_AIM_ERROR_DEG))
	moveEnemy(enemy, CFrame.lookAt(origin, origin + heading))
	enemy.aimAtTargetUntil = now() + Config.ENEMY_FIRE_ANIM_SECONDS + 0.15
	local atk = attack or activePhaseSpec(enemy).attacksById.rangedFire
	local params = if atk then atk.params else {}
	local pelletCount = math.max(params.pelletCount or 1, 1)
	local pelletSpreadDeg = params.pelletSpreadDeg or 0
	local spreadDeg = params.burstSpreadDeg or 0
	local isTracer = params.projectileStyle == "tracer"
	local isShotgun = enemy.weapon == "shotgun"
	local speed = (atk and atk.projectileSpeed) or 45
	local damage = (atk and atk.damage) or 8
	local laneY = Config.PROJECTILE_HEIGHT
	-- Skinned Cazadores fire from the barrel, after the turn above so the muzzle faces the target;
	-- part-built rigs keep the old lane spawn.
	local muzzle = GothicRig.muzzleWorld(GothicRig.profile(enemy.model:GetAttribute("SkinnedRig")), enemy.body.CFrame)
	local spawnPos = muzzle or Vector3.new(origin.X, laneY, origin.Z)
	if muzzle then
		-- Aim from the barrel, not the body centre: a line from the centre leaves the barrel
		-- sideways by however far the body is still off. Only when the target is clearly ahead of the
		-- barrel; for one beside or behind it the point-blank sweep below does the hitting.
		local fromMuzzle = Vector3.new(target.Position.X - muzzle.X, 0, target.Position.Z - muzzle.Z)
		if fromMuzzle.Magnitude > 2 and fromMuzzle.Unit:Dot(baseDir) > 0.8 then
			baseDir = fromMuzzle.Unit
		end
	end
	-- Sink from the muzzle onto the lane by the target, so the shot is hit and jumped exactly where
	-- it was when it spawned on the lane; `stepProjectiles` levels it out there.
	local reach = math.max(
		Vector3.new(target.Position.X - spawnPos.X, 0, target.Position.Z - spawnPos.Z).Magnitude,
		Config.PROJECTILE_MUZZLE_DROP_MIN_REACH
	)
	local sink = Vector3.new(0, (laneY - spawnPos.Y) / reach, 0)
	local canParry = if params.canParry ~= nil then params.canParry else true
	local projectileLife = params.life or 2.5

	for p = 1, pelletCount do
		local dir = baseDir
		if pelletCount > 1 and pelletSpreadDeg > 0 then
			-- Fan out evenly across 4 diverging directions while facing straight ahead.
			local frac = (p - 1) / (pelletCount - 1) - 0.5
			local rad = math.rad(frac * pelletSpreadDeg)
			local cosA, sinA = math.cos(rad), math.sin(rad)
			dir = Vector3.new(baseDir.X * cosA - baseDir.Z * sinA, 0, baseDir.X * sinA + baseDir.Z * cosA).Unit
		elseif spreadDeg > 0 then
			local rad = math.rad((math.random() * 2 - 1) * spreadDeg)
			local cosA, sinA = math.cos(rad), math.sin(rad)
			dir = Vector3.new(baseDir.X * cosA - baseDir.Z * sinA, 0, baseDir.X * sinA + baseDir.Z * cosA).Unit
		end
		-- Horizontal speed stays `speed`; the sink only adds the drop.
		local velocity = (dir + sink) * speed

		local part = Instance.new("Part")
		part.Name = if isTracer then (if isShotgun then "ShotgunTracer" else "Tracer") else "Shot"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Material = Enum.Material.Neon
		if isTracer then
			part.Shape = Enum.PartType.Block
			part.Color = if isShotgun then Color3.fromRGB(115, 235, 255) else Color3.fromRGB(255, 205, 65)
			part.Size = if isShotgun then Vector3.new(0.42, 0.42, 4.4) else Vector3.new(0.36, 0.36, 3.8)
			part.CFrame = CFrame.lookAt(spawnPos, spawnPos + velocity)
			attachSphereMesh(part)
		else
			part.Shape = Enum.PartType.Ball
			part.Color = enemy.spec.color
			part.Size = Vector3.one * 1.5
			part.Position = spawnPos
		end
		part.Parent = folder
		table.insert(projectiles, {
			part = part,
			position = spawnPos,
			velocity = velocity,
			expiresAt = now() + projectileLife,
			damage = damage,
			reflected = false,
			isTracer = isTracer,
			canParry = canParry,
			shooter = enemy,
			laneY = laneY,
			pointBlankFrom = if muzzle then Vector3.new(origin.X, laneY, origin.Z) else nil,
		})
	end

	if enemy.hasJoints then
		Remotes.EnemyAnim:FireAllClients("fire", enemy.model, enemy.weapon)
	end
	Remotes.CombatSfx:FireAllClients("enemyRangedFire", origin)
end

local function explode(enemy: Enemy, list: { { player: Player, root: BasePart } }, attack: EnemySpecs.ResolvedAttack?)
	local origin = enemy.body.Position
	local atk = attack or activePhaseSpec(enemy).attacksById.explode
	local blastRadius = (atk and atk.radius) or 10
	local blastHeight = (atk and atk.height) or blastRadius
	local blastDamage = (atk and atk.damage) or 30

	-- Mark and remove before applying splash damage so the exploder never hits itself.
	enemy.dead = true
	grid:remove(enemy)
	enemy.model:Destroy()

	for _, target in ipairs(list) do
		if Hitbox.inEllipsoid(origin, target.root.Position, blastRadius, blastHeight) then
			hurt(target.player, blastDamage, { canBlock = true, canParry = false, heavy = true })
		end
	end

	local enemyDamage = (atk and atk.enemyDamage) or blastDamage
	if enemyDamage and enemyDamage > 0 then
		-- Query only the spatial grid cells overlapping the blast instead of scanning all enemies.
		local candidates = grid:queryRadius(origin.X, origin.Z, blastRadius + maxEnemyRadius)
		for _, other in ipairs(candidates) do
			if not other.dead then
				local halfHeight = other.spec.size.Y / 2
				if
					Hitbox.inEllipsoid(
						origin,
						other.body.Position,
						blastRadius + other.radius,
						blastHeight + halfHeight
					)
				then
					EnemyService.damage(other, enemyDamage, { tier = "heavy", sourcePos = origin })
				end
			end
		end
	end

	Remotes.EnemyAnim:FireAllClients("explosion", origin, blastRadius, enemy.spec.color)
	Remotes.CombatSfx:FireAllClients("enemyExploderBlast", origin)
end

function destroyHazardZone(zone: HazardZone)
	if zone.partOuter.Parent then
		zone.partOuter:Destroy()
	end
	if zone.partInner.Parent then
		zone.partInner:Destroy()
	end
	if zone.partShell and zone.partShell.Parent then
		zone.partShell:Destroy()
	end
end

local function applyHeavyStunHit(
	player: Player,
	damage: number,
	stunDuration: number,
	blockedStunDuration: number,
	origin: Vector3?
)
	local landed, outcome = hurt(player, damage, {
		canBlock = true,
		canParry = false,
		heavy = true,
		origin = origin,
	})
	if landed and stunPlayer then
		stunPlayer(player, if outcome == "block" then blockedStunDuration else stunDuration)
	end
end

local function applyHeavyEllipsoidHit(
	list: { TargetEntry },
	center: Vector3,
	radius: number,
	height: number,
	damage: number,
	stunDuration: number,
	origin: Vector3?,
	blockedStunDuration: number?
)
	local blockedStun = blockedStunDuration or stunDuration * 0.45
	for _, candidate in ipairs(list) do
		if Hitbox.inEllipsoid(center, candidate.root.Position, radius, height) then
			applyHeavyStunHit(candidate.player, damage, stunDuration, blockedStun, origin)
		end
	end
end

local function applyHeavyArcHit(
	list: { TargetEntry },
	center: Vector3,
	dir: Vector3,
	range: number,
	arc: number,
	damage: number,
	stunDuration: number,
	origin: Vector3?
)
	local blockedStun = stunDuration * 0.45
	for _, candidate in ipairs(list) do
		if Melee.inArc(center, dir, candidate.root.Position, range, arc) then
			applyHeavyStunHit(candidate.player, damage, stunDuration, blockedStun, origin)
		end
	end
end

local function spawnShockRing(spec: ShockRingSpec)
	local dur = math.max(spec.duration, 0.2)
	local part = Instance.new("Part")
	part.Name = "BossShockRing"
	part.Shape = Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.ForceField
	part.Color = spec.color
	part.Transparency = 0.62
	part.Size = Vector3.new(4, 0.32, 4)
	part.CFrame = CFrame.new(spec.origin.X, 0.28, spec.origin.Z)
	attachSphereMesh(part)
	part.Parent = folder
	table.insert(shockRings, {
		origin = Vector3.new(spec.origin.X, 0, spec.origin.Z),
		startedAt = spec.t,
		duration = dur,
		maxRadius = spec.maxRadius,
		height = spec.height,
		damage = spec.damage,
		hit = {},
		part = part,
	})
	Remotes.EnemyAnim:FireAllClients("bossShockRing", spec.origin, spec.maxRadius, dur, spec.color)
	Remotes.CombatSfx:FireAllClients("enemyAreaDetonate", spec.origin)
end

local function stepShockRings(list: { { player: Player, root: BasePart } }, t: number)
	for i = #shockRings, 1, -1 do
		local ring = shockRings[i]
		local u = (t - ring.startedAt) / ring.duration
		if u >= 1 or not ring.part.Parent then
			if ring.part.Parent then
				ring.part:Destroy()
			end
			table.remove(shockRings, i)
		else
			local curRadius = 2 + (ring.maxRadius - 2) * u
			local diam = curRadius * 2
			ring.part.Size = Vector3.new(diam, 0.28, diam)
			ring.part.Transparency = 0.62 + 0.36 * (u * u)
			local innerR = math.max(curRadius - 2.6, 0)
			local outerR = curRadius + 2.6
			for _, candidate in ipairs(list) do
				if not ring.hit[candidate.player] then
					local pos = candidate.root.Position
					local dy = pos.Y - ring.origin.Y
					if dy <= ring.height then
						local dx = pos.X - ring.origin.X
						local dz = pos.Z - ring.origin.Z
						local dist = math.sqrt(dx * dx + dz * dz)
						if dist >= innerR and dist <= outerR then
							ring.hit[candidate.player] = true
							hurt(candidate.player, ring.damage, { canBlock = true, canParry = false, heavy = true, origin = ring.origin })
						end
					end
				end
			end
		end
	end
end

-- Launches an Artillero (`area`) or Boss Gon/OhMyGon arcing mortar round toward `targetPos`, creating a floor warning
-- circle that fills over `areaTelegraph` seconds before detonating into an active hazard pool.
-- Enforces `Tactics.isGrabSafeZone` so a player trapped by a Coloso is never melted unfairly.
local function launchAreaHazard(
	enemy: Enemy,
	targetPos: Vector3,
	grabbedPositions: { Vector3 },
	t: number,
	attack: EnemySpecs.ResolvedAttack?
)
	local atk = attack or activePhaseSpec(enemy).attacksById.areaMortar
	local params = if atk then atk.params else {}
	local radius = (atk and atk.radius) or 11
	local height = (atk and atk.height) or 3.6
	local telegraphDur = params.telegraph or 1.05
	local activeDur = params.duration or 3.5
	local tickEvery = params.tickEvery or 0.5
	local impactDmg = (atk and atk.impactDamage) or 14
	local tickDmg = (atk and atk.tickDamage) or 10

	local rawLand = Vector3.new(targetPos.X, 0, targetPos.Z)
	local clamped = Waves.clamp(rawLand, Config.ROOM_SIZE, math.max(WALL_MARGIN, radius * 0.45))
	local landPos = Vector3.new(clamped.X, 0, clamped.Z)
	if not Tactics.isGrabSafeZone(landPos, radius, grabbedPositions, 2.5) then
		return
	end

	local diam = radius * 2
	local outer = Instance.new("Part")
	outer.Name = "AreaHazardOuter"
	outer.Shape = Enum.PartType.Block
	outer.Anchored = true
	outer.CanCollide = false
	outer.CanQuery = false
	outer.CanTouch = false
	outer.CastShadow = false
	outer.Material = Enum.Material.ForceField
	outer.Color = Color3.fromRGB(255, 165, 45)
	outer.Transparency = 0.56
	outer.Size = Vector3.new(diam, 0.22, diam)
	outer.CFrame = CFrame.new(landPos.X, 0.14, landPos.Z)
	attachSphereMesh(outer)
	outer:SetAttribute("HazardZone", true)
	outer:SetAttribute("HazardRadius", radius)
	outer:SetAttribute("HazardActive", false)
	outer:SetAttribute("HazardFade", 0)
	outer.Parent = folder

	local inner = Instance.new("Part")
	inner.Name = "AreaHazardInner"
	inner.Shape = Enum.PartType.Block
	inner.Anchored = true
	inner.CanCollide = false
	inner.CanQuery = false
	inner.CanTouch = false
	inner.CastShadow = false
	inner.Material = Enum.Material.ForceField
	inner.Color = Color3.fromRGB(165, 255, 70)
	inner.Transparency = 0.48
	inner.Size = Vector3.new(2.0, 0.26, 2.0)
	inner.CFrame = CFrame.new(landPos.X, 0.2, landPos.Z)
	attachSphereMesh(inner)
	inner.Parent = folder

	local shellOrigin = enemy.body.Position + Vector3.new(0, 2.2, 0)
	local shell = Instance.new("Part")
	shell.Name = "AreaMortarShell"
	shell.Shape = Enum.PartType.Ball
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.Neon
	shell.Color = Color3.fromRGB(165, 255, 65)
	shell.Size = Vector3.one * 1.5
	shell.Position = shellOrigin
	local shellTrail = Instance.new("ParticleEmitter")
	shellTrail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 255, 85)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(50, 150, 32)),
	})
	shellTrail.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	shellTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	shellTrail.Lifetime = NumberRange.new(0.25, 0.45)
	shellTrail.Rate = 40
	shellTrail.Speed = NumberRange.new(1, 3)
	shellTrail.SpreadAngle = Vector2.new(35, 35)
	shellTrail.LightEmission = 0.7
	shellTrail.Parent = shell
	shell.Parent = folder

	table.insert(hazardZones, {
		position = landPos,
		radius = radius,
		height = height,
		launchedAt = t,
		telegraphDuration = telegraphDur,
		telegraphEndsAt = t + telegraphDur,
		expiresAt = t + telegraphDur + activeDur,
		detonated = false,
		impactDamage = impactDmg,
		tickDamage = tickDmg,
		tickEvery = tickEvery,
		nextTickAt = t + telegraphDur + tickEvery,
		shellOrigin = shellOrigin,
		partOuter = outer,
		partInner = inner,
		partShell = shell,
	})
	Remotes.CombatSfx:FireAllClients("enemyAreaLaunch", enemy.body.Position)
end

local function stepHazardZones(list: { { player: Player, root: BasePart } }, t: number)
	for i = #hazardZones, 1, -1 do
		local zone = hazardZones[i]
		if t >= zone.expiresAt then
			destroyHazardZone(zone)
			table.remove(hazardZones, i)
		elseif not zone.detonated then
			local u = math.clamp((t - zone.launchedAt) / math.max(zone.telegraphDuration, 0.05), 0, 1)
			local diam = zone.radius * 2
			local fillDiam = math.max(diam * u, 1.8)
			zone.partInner.Size = Vector3.new(fillDiam, 0.26, fillDiam)
			zone.partInner.Transparency = 0.56 - 0.34 * u
			zone.partOuter.Transparency = 0.58 - 0.16 * math.abs(math.sin(t * 20))
			if zone.partShell and zone.partShell.Parent then
				local arcHeight = 22
				local sx = zone.shellOrigin.X + (zone.position.X - zone.shellOrigin.X) * u
				local sz = zone.shellOrigin.Z + (zone.position.Z - zone.shellOrigin.Z) * u
				local sy = zone.shellOrigin.Y * (1 - u) + 0.5 * u + 4 * arcHeight * u * (1 - u)
				zone.partShell.Position = Vector3.new(sx, sy, sz)
			end
			if t >= zone.telegraphEndsAt then
				zone.detonated = true
				if zone.partShell and zone.partShell.Parent then
					zone.partShell:Destroy()
					zone.partShell = nil
				end
				-- Soft organic toxic sludge ellipsoid + translucent ForceField inner slick; client
				-- EnemyAnimator layers smooth swirling currents, undulating rim, bubbles, and mist.
				zone.partOuter.Material = Enum.Material.SmoothPlastic
				zone.partOuter.Color = Color3.fromRGB(34, 96, 26)
				zone.partOuter.Transparency = 0.28
				zone.partOuter:SetAttribute("HazardActive", true)
				zone.partInner.Material = Enum.Material.ForceField
				zone.partInner.Color = Color3.fromRGB(120, 240, 52)
				zone.partInner.Size = Vector3.new(diam * 0.88, 0.26, diam * 0.88)
				zone.partInner.Transparency = 0.56
				Remotes.EnemyAnim:FireAllClients("toxicSplash", zone.position, zone.radius)
				Remotes.CombatSfx:FireAllClients("enemyAreaDetonate", zone.position)
				for _, target in ipairs(list) do
					if Hitbox.inGroundZone(zone.position, target.root.Position, zone.radius, zone.height) then
						hurt(target.player, zone.impactDamage, { canBlock = true, canParry = false, heavy = true, origin = zone.position })
					end
				end
			end
		else
			-- Active bubbling toxic pool: subtle organic breathing on the sludge base + DoT ticks.
			local remain = math.max(zone.expiresAt - t, 0)
			local fade = if remain < 0.5 then 1 - remain / 0.5 else 0
			local pulse = 0.84 + 0.08 * math.sin(t * 7.5)
			local diam = zone.radius * 2
			zone.partInner.Size = Vector3.new(diam * pulse, 0.26, diam * pulse)
			zone.partOuter.Transparency = 0.28 + 0.72 * fade
			zone.partInner.Transparency = 0.56 + 0.44 * fade
			zone.partOuter:SetAttribute("HazardFade", fade)
			if t >= zone.nextTickAt then
				zone.nextTickAt = t + zone.tickEvery
				for _, target in ipairs(list) do
					if Hitbox.inGroundZone(zone.position, target.root.Position, zone.radius, zone.height) then
						hurt(target.player, zone.tickDamage, { canBlock = true, canParry = false, origin = zone.position })
					end
				end
			end
		end
	end
end

-- Checks Voltaico (`contact`) body/surge shock damage against every free player with per-player
-- debounce. Routed through `CombatService.hurt` so Dash i-frames & Block apply cleanly.
local function applyContactDamage(enemy: Enemy, pos: Vector3, list: { { player: Player, root: BasePart } }, t: number)
	local isActive = enemy.state.phase == "contactActive"
	if not isActive and enemy.state.phase ~= "chase" then
		return
	end
	local surgeAtk = activePhaseSpec(enemy).attacksById.contactSurge
	local radius = if isActive
		then ((surgeAtk and surgeAtk.radius) or 5.5)
		else (enemy.spec.passiveContactRadius or 2.9)
	local height = (surgeAtk and surgeAtk.height) or 4.6
	local dmg = if isActive
		then ((surgeAtk and surgeAtk.tickDamage) or 10)
		else (enemy.spec.passiveContactDamage or 5)
	local tickEvery = if isActive
		then ((surgeAtk and surgeAtk.params.tickEvery) or 0.6)
		else (enemy.spec.passiveContactTickEvery or 0.75)

	for _, candidate in ipairs(list) do
		local nextAt = enemy.contactHitAt[candidate.player] or 0
		if t >= nextAt and Hitbox.inEllipsoid(pos, candidate.root.Position, radius, height) then
			local landed = hurt(candidate.player, dmg, { canBlock = true, canParry = false, origin = pos })
			if landed then
				enemy.contactHitAt[candidate.player] = t + tickEvery
				Remotes.CombatSfx:FireAllClients("enemyContactZap", candidate.root.Position)
			end
		end
	end
end

local function stepHeldGrab(enemy: Enemy, t: number)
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
		or victim:GetAttribute("Downed") == true
		or not root
		or not root:IsA("BasePart")
	then
		releaseGrab(enemy, t, false)
		return
	end

	-- Hold the player visibly inside the grabber's front claws.
	local origin = enemy.body.Position
	local forward = enemy.body.CFrame.LookVector
	local holdXZ = clampEnemyPos(origin + forward * Config.GRAB_HOLD_DISTANCE, 1.8)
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
		hurt(victim, dps * Config.GRAB_DAMAGE_TICK_SECONDS, { canBlock = false, canParry = false })
		if humanoid.Health <= 0 or victim:GetAttribute("Downed") == true then
			releaseGrab(enemy, t, false)
		end
	end
end

local NO_TARGET_CANCEL_PHASES: { [string]: boolean } = {
	windup = true,
	spin = true,
	phantomStep = true,
	slamWindup = true,
	axeThrowWindup = true,
	beamCharge = true,
	evade = true,
	lunge = true,
	rushWindup = true,
	rush = true,
	fuse = true,
	areaWindup = true,
	contactWindup = true,
	contactActive = true,
}

local function stepNoTarget(enemy: Enemy, grabbedPositions: { Vector3 }, dt: number, t: number)
	-- Cancel any in-progress windup/spin/beamCharge/evade/lunge/fuse/burst so an ignored
	-- enemy cannot fire a buffered attack or hover mid-air when all players are grabbed.
	enemy.burstLeft = 0
	if NO_TARGET_CANCEL_PHASES[enemy.state.phase] then
		resetBrainPreservingPhase(enemy, t)
		clearActionState(enemy, CLEAR_NO_TARGET_OPTS)
		syncPhase(enemy, t)
	end

	local position = enemy.body.Position
	local baseY = enemy.spec.size.Y / 2
	if math.abs(position.Y - baseY) > 0.05 then
		position = Vector3.new(position.X, baseY, position.Z)
	end

	-- Keep prowling around the room while steering clear of grabbed players instead of
	-- freezing like statues when playing solo (or when every teammate is grabbed).
	if t >= enemy.wanderUntil then
		enemy.wanderHeading = randomHeading()
		enemy.wanderUntil = t + Config.ENEMY_WANDER_INTERVAL * (0.7 + math.random() * 0.6)
	end
	local roamDir =
		Brain.wanderDirection(position, enemy.wanderHeading, grabbedPositions, Config.ENEMY_GRAB_AVOID_RADIUS)
	local push = separationPush(enemy, position)
	local baseSpeed = activePhaseSpec(enemy).speed
	local roamSpeed = baseSpeed * Config.ENEMY_WANDER_SPEED_FACTOR
	local candidate = position + (roamDir * roamSpeed + push * baseSpeed) * dt
	local moved = clampEnemyPos(candidate, enemy.radius)
	if moved.X ~= candidate.X or moved.Z ~= candidate.Z then
		-- Hit a room wall while roaming: steer smoothly back toward the room interior.
		local inward = Vector3.new(-position.X, 0, -position.Z)
		if inward.Magnitude > 1e-3 then
			local tangent = Vector3.new(-inward.Z, 0, inward.X).Unit
			enemy.wanderHeading = (inward.Unit + tangent * (math.random() * 2 - 1) * 0.6).Unit
		else
			enemy.wanderHeading = randomHeading()
		end
		enemy.wanderUntil = t + Config.ENEMY_WANDER_INTERVAL
	end
	placeAndTrack(enemy, moved, Vector3.new(moved.X + roamDir.X, moved.Y, moved.Z + roamDir.Z))
end

local function onPhaseChanged(ctx: StepContext)
	local enemy = ctx.enemy
	local state = ctx.state
	local before = ctx.before
	local phase = state.phase
	local stage = state.stage
	local target = ctx.target
	local position = ctx.position
	local t = ctx.t
	local phaseSpec = ctx.phaseSpec
	local activeAtk = if state.activeAttackId then phaseSpec.attacksById[state.activeAttackId] else nil

	-- Telegraph color, overhead alert icon, parry highlight, and windup/active SFX all come
	-- straight from the active attack's resolved metadata (`Config/EnemyAttacks.luau`).
	local telegraphColor: Color3? = nil
	if stage == "bossPhaseShift" then
		local shiftPhase = enemy.spec.phases[state.pendingBossPhase or (state.bossPhase + 1)]
		telegraphColor = if shiftPhase then shiftPhase.telegraphColor else Color3.fromRGB(255, 42, 62)
	elseif activeAtk then
		if stage == "windup" then
			telegraphColor = activeAtk.windupColor
		elseif stage == "active" then
			telegraphColor = activeAtk.activeColor
		elseif stage == "finisherWindup" then
			telegraphColor = activeAtk.finisherColor
		end
	end
	setTelegraph(enemy, telegraphColor ~= nil, telegraphColor)
	syncPhase(enemy, t)

	if before == "phantomStep" and phase ~= "phantomStep" then
		enemy.phantomStepIndex = 0
		enemy.phantomOrigin = nil
		enemy.phantomTarget = nil
	end

	local parryTelegraph = stage == "finisherWindup"
		and activeAtk ~= nil
		and activeAtk.parryTelegraphInFinisher == true
	local showAlert = activeAtk ~= nil
		and (
			(stage == "windup" and activeAtk.alertInWindup)
			or (stage == "active" and activeAtk.alertInActive)
			or (stage == "finisherWindup" and activeAtk.alertInFinisher)
		)
	enemy.model:SetAttribute("ParryTelegraph", parryTelegraph)
	enemy.model:SetAttribute("AlertIcon", showAlert)
	local slamAtk = phaseSpec.attacksById.slam
	enemy.model:SetAttribute("SlamRadius", if phase == "slamWindup" then ((slamAtk and slamAtk.radius) or 15.5) else nil)

	if phase == "bossConeWindup" then
		local dir = flatDirTo(position, target.root.Position)
		local coneAtk = phaseSpec.attacksById.bossCone
		enemy.bossConeDir = dir
		enemy.model:SetAttribute("BossConeDir", dir)
		enemy.model:SetAttribute("BossConeRange", (coneAtk and coneAtk.radius) or 24)
		enemy.model:SetAttribute("BossConeArc", (coneAtk and coneAtk.arc) or 115)
	elseif before == "bossConeWindup" then
		enemy.model:SetAttribute("BossConeDir", nil)
	end

	if phase == "bossLeapWindup" then
		local rawLand = Vector3.new(target.root.Position.X, enemy.spec.size.Y / 2, target.root.Position.Z)
		local clampedLand = Waves.clamp(rawLand, Config.ROOM_SIZE, WALL_MARGIN + enemy.radius)
		local safeLand = Waves.avoidObstacles(clampedLand, enemy.radius, activeObstacles())
		local leapAtk = phaseSpec.attacksById.bossLeap
		enemy.bossLeapTarget = safeLand
		enemy.model:SetAttribute("BossLeapTarget", Vector3.new(safeLand.X, 0.15, safeLand.Z))
		enemy.model:SetAttribute("BossLeapRadius", (leapAtk and leapAtk.radius) or 18)
	elseif phase ~= "bossLeap" and (before == "bossLeapWindup" or before == "bossLeap") then
		enemy.model:SetAttribute("BossLeapTarget", nil)
	end

	if phase == "myDashWindup" then
		local dir = flatDirTo(position, target.root.Position)
		enemy.myDashDir = dir
		enemy.model:SetAttribute("MyDashDir", dir)
	elseif before == "myDashWindup" and phase ~= "myDash" then
		enemy.model:SetAttribute("MyDashDir", nil)
	end

	if phase == "mySweepWindup" then
		local dir = flatDirTo(position, target.root.Position)
		local sweepAtk = phaseSpec.attacksById.mySweep
		enemy.mySweepBaseDir = dir
		enemy.mySweepSign = if math.random() < 0.5 then 1 else -1
		enemy.model:SetAttribute("SweepDir", dir)
		enemy.model:SetAttribute("SweepRange", (sweepAtk and sweepAtk.radius) or 42)
		enemy.model:SetAttribute("SweepActive", false)
	elseif before == "mySweep" or (before == "mySweepWindup" and phase ~= "mySweep") then
		enemy.model:SetAttribute("SweepDir", nil)
		enemy.model:SetAttribute("SweepActive", false)
	end

	if phase == "gonGravityWindup" then
		local rawG = Vector3.new(target.root.Position.X, 0, target.root.Position.Z)
		local clampedG = Waves.clamp(rawG, Config.ROOM_SIZE, 14)
		enemy.gonGravityPos = Vector3.new(clampedG.X, 0, clampedG.Z)
	end

	if before == "evade" then
		-- Ensure ground elevation snaps cleanly to exact floor height on landing.
		local baseY = enemy.spec.size.Y / 2
		if math.abs(position.Y - baseY) > 0.01 then
			position = Vector3.new(position.X, baseY, position.Z)
			ctx.position = position
		end
	end

	if activeAtk then
		local sfx: string? = if stage == "windup"
			then activeAtk.windupSfx
			elseif stage == "active" then activeAtk.activeSfx
			elseif stage == "finisherWindup" then activeAtk.finisherSfx
			else nil
		if sfx then
			Remotes.CombatSfx:FireAllClients(sfx, position)
		end
		if activeAtk.warnHud == "grab" and stage == "windup" and warnGrab then
			warnGrab(target.player, state.endsAt + activeAtk.activeDuration)
		elseif activeAtk.warnHud == "parry" and stage == "finisherWindup" and warnParry then
			warnParry(target.player, state.endsAt)
		end
	end
end

local function latchGrab(enemy: Enemy, victim: Player, t: number)
	enemy.state = Brain.enterHolding(enemy.state)
	enemy.grabTarget = victim
	enemy.grabProgress = 0
	enemy.nextGrabDamageAt = t + Config.GRAB_DAMAGE_TICK_SECONDS
	enemy.lungeDirection = nil
	enemy.model:SetAttribute("AlertIcon", false)
	setTelegraph(enemy, false)
	syncPhase(enemy, t)
	if setGrabbed then
		setGrabbed(victim, true, 0, Config.GRAB_ESCAPE_PRESSES)
	end
	Remotes.CombatSfx:FireAllClients("enemyGrabberGrab", enemy.body.Position)
end

local function tryGrabCatch(enemy: Enemy, pos: Vector3, list: { TargetEntry }, t: number): boolean
	local grabAtk = activePhaseSpec(enemy).attacksById.grab
	local catchRadius = (grabAtk and grabAtk.radius) or 4.6
	for _, candidate in ipairs(list) do
		local dXZ = Vector3.new(candidate.root.Position.X - pos.X, 0, candidate.root.Position.Z - pos.Z).Magnitude
		if dXZ <= catchRadius and (not canGrab or canGrab(candidate.player)) then
			latchGrab(enemy, candidate.player, t)
			return true
		end
	end
	return false
end

local ACTION_HANDLERS: { [string]: (StepContext) -> boolean? } = {
	strike = function(ctx)
		local enemy = ctx.enemy
		local target = ctx.target
		local position = ctx.position
		local atk = ctx.attack
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", position)
		if enemy.hasJoints then
			Remotes.EnemyAnim:FireAllClients("strike", enemy.model, enemy.weapon)
		end
		if ctx.intent.attackId == "phantomStep" then
			-- Paso Fantasma ambush finisher is unavoidable at hyper-speed: even if the player runs,
			-- jumps, or Dashes, the swordsman stays locked on them and only a timed Parry stops it.
			local baseY = enemy.spec.size.Y / 2
			local snapXZ = phantomFinisherPos(enemy, position, target.root)
			local snapPos = Vector3.new(snapXZ.X, baseY, snapXZ.Z)
			placeAndTrack(enemy, snapPos, Vector3.new(target.root.Position.X, baseY, target.root.Position.Z))
			ctx.position = snapPos

			local strikeDamage = (atk and atk.damage) or 15
			Remotes.EnemyAnim:FireAllClients("phantomSlash", snapPos, flatDirTo(snapPos, target.root.Position))
			local _, outcome = hurt(target.player, strikeDamage, {
				canDodge = false,
				canBlock = false,
				canParry = true,
				heavy = true,
			})
			if outcome == "parry" then
				EnemyService.stun(enemy, Config.PARRY_STUN_SECONDS)
			end
		else
			-- Checked in 3D at the moment of the strike: dashing out or jumping over during the windup
			-- both earn the miss.
			local strikeAtk = atk or ctx.phaseSpec.attacksById.meleeStrike
			local reach = (strikeAtk and (strikeAtk.radius or strikeAtk.maxRange)) or 6
			local strikeRadius = (reach + enemy.radius) * 1.2
			local strikeHeight = (strikeAtk and strikeAtk.height) or enemy.spec.size.Y
			local strikeDamage = (strikeAtk and strikeAtk.damage) or 10
			if Hitbox.inEllipsoid(position, target.root.Position, strikeRadius, strikeHeight) then
				local _, outcome = hurt(target.player, strikeDamage, { canBlock = true, canParry = true })
				if outcome == "parry" then
					-- Parrying a melee strike hard-stuns the attacker in place with dazed visuals.
					EnemyService.stun(enemy, Config.PARRY_STUN_SECONDS)
				end
			end
		end
		return nil
	end,

	slam = function(ctx)
		-- Heavy mace ground slam: seismic shockwave that staggers & stuns grounded players inside
		-- `slamRadius` (jumping over `slamHeight` or Dashing with i-frames cleanly avoids it).
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.slam
		local slamRadius = (atk and atk.radius) or 15.5
		local slamHeight = (atk and atk.height) or 4.2
		local slamDamage = (atk and atk.damage) or 14
		local slamStun = (atk and atk.stunDuration) or 1.6
		Remotes.CombatSfx:FireAllClients("enemyExploderBlast", position)
		Remotes.EnemyAnim:FireAllClients("slamImpact", enemy.model, position, slamRadius)
		applyHeavyEllipsoidHit(ctx.list, position, slamRadius, slamHeight, slamDamage, slamStun, nil)
		return nil
	end,

	spinTick = function(ctx)
		-- Dual-blade tornado spin DPS tick: hits every living free player inside `spinRadius`.
		-- Parrying a tick interrupts the spin and staggers the attacker into `recover`.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.spin
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", position)
		local spinRadius = (atk and atk.radius) or 8.0
		local strikeHeight = (atk and atk.height) or enemy.spec.size.Y
		local tickDamage = (atk and atk.tickDamage) or 6
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inEllipsoid(position, candidate.root.Position, spinRadius, strikeHeight) then
				local _, outcome = hurt(candidate.player, tickDamage, { canBlock = true, canParry = true })
				if outcome == "parry" then
					EnemyService.stun(enemy, Config.PARRY_STUN_SECONDS)
					break
				end
			end
		end
		return nil
	end,

	grab = function(ctx)
		local enemy = ctx.enemy
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.grab
		local reach = (atk and atk.maxRange) or 13
		if ctx.distance <= (reach + enemy.radius) * 1.2 and (not canGrab or canGrab(target.player)) then
			latchGrab(enemy, target.player, ctx.t)
			return true
		end
		return nil
	end,

	grabLunge = function(ctx)
		-- Lock charge heading when the lunge launches so a well-timed lateral Dash dodges it.
		local enemy = ctx.enemy
		enemy.lungeDirection = flatDirOrFacing(ctx.position, ctx.target.root.Position, enemy.body)
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", ctx.position)
		return tryGrabCatch(enemy, ctx.position, ctx.list, ctx.t)
	end,

	grabCheck = function(ctx)
		return tryGrabCatch(ctx.enemy, ctx.position, ctx.list, ctx.t)
	end,

	rushLaunch = function(ctx)
		-- Heading locked here, at the end of the windup, like the grab lunge: the windup is the
		-- warning, and stepping sideways out of the line is the counter.
		local enemy = ctx.enemy
		enemy.rushDirection = flatDirOrFacing(ctx.position, ctx.target.root.Position, enemy.body)
		enemy.rushHit = {}
		Remotes.CombatSfx:FireAllClients("enemyMeleeStrike", ctx.position)
		return nil
	end,

	beamStart = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
		local dir = flatDirTo(ctx.position, ctx.target.root.Position)
		enemy.beamDirection = dir
		enemy.beamLocked = false
		enemy.model:SetAttribute("BeamDir", dir)
		enemy.model:SetAttribute("BeamLocked", false)
		enemy.model:SetAttribute("BeamRange", (atk and (atk.params.range or atk.maxRange)) or 55)
		return nil
	end,

	beamFire = function(ctx)
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
		local dir = enemy.beamDirection or flatDirTo(position, ctx.target.root.Position)
		local beamOrigin = Vector3.new(position.X, 2.4, position.Z)
		local beamRange = (atk and (atk.params.range or atk.maxRange)) or 65
		local beamRadius = (atk and atk.radius) or 2.6
		local beamHeight = (atk and atk.height) or 3.4
		local beamDamage = (atk and atk.damage) or 32

		enemy.beamDirection = nil
		enemy.beamLocked = false
		enemy.model:SetAttribute("BeamDir", nil)
		enemy.model:SetAttribute("BeamLocked", false)
		lastRangedShotAt[ctx.target.player] = ctx.t

		-- The blast is drawn from the barrel (the body faces `dir` through the charge), but hits along
		-- the same band as ever: moving the hit origin out to the muzzle would spare anyone hugging
		-- the Cazador. The client plays the aim key on `beamFire`, hence the aim-pose muzzle.
		local muzzle =
			GothicRig.muzzleWorld(GothicRig.profile(enemy.model:GetAttribute("SkinnedRig")), enemy.body.CFrame)
		local visualOrigin = muzzle or beamOrigin
		local visualRange = math.max(beamRange - (visualOrigin - beamOrigin):Dot(dir), 0)
		Remotes.EnemyAnim:FireAllClients("beamFire", enemy.model, visualOrigin, dir, visualRange)
		Remotes.CombatSfx:FireAllClients("playerHeavyAttack", position)
		for _, candidate in ipairs(ctx.list) do
			if Hitbox.inBeam(beamOrigin, dir, beamRange, candidate.root.Position, beamRadius, beamHeight) then
				hurt(
					candidate.player,
					beamDamage,
					{ canBlock = true, canParry = false, heavy = true, origin = beamOrigin }
				)
			end
		end
		return nil
	end,

	evade = function(ctx)
		-- Fast backstep leap away from a close player. If backed into a wall/corner, pick the
		-- clearest lateral escape path along the room edge so the unit never leaps into a wall.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.evade
		enemy.burstLeft = 0
		local awayUnit = flatDirTo(ctx.target.root.Position, position, Vector3.new(0, 0, 1))
		local side = Vector3.new(-awayUnit.Z * enemy.orbitSign, 0, awayUnit.X * enemy.orbitSign)
		local leapDist = (atk and atk.params.distance) or 20
		local baseY = enemy.spec.size.Y / 2

		local candidates = {
			(awayUnit + side * 0.28).Unit,
			(awayUnit - side * 0.28).Unit,
			(side + awayUnit * 0.2).Unit,
			(-side + awayUnit * 0.2).Unit,
		}
		local bestLanding = clampEnemyPos(position + candidates[1] * leapDist, enemy.radius)
		local bestClearance = Vector3.new(bestLanding.X - position.X, 0, bestLanding.Z - position.Z).Magnitude
		if bestClearance < leapDist * 0.55 then
			for i = 2, #candidates do
				local landing = clampEnemyPos(position + candidates[i] * leapDist, enemy.radius)
				local clearance = Vector3.new(landing.X - position.X, 0, landing.Z - position.Z).Magnitude
				if clearance > bestClearance then
					bestClearance = clearance
					bestLanding = landing
				end
			end
		end

		enemy.evadeOrigin = Vector3.new(position.X, baseY, position.Z)
		enemy.evadeTarget = Vector3.new(bestLanding.X, baseY, bestLanding.Z)
		enemy.evadeStartedAt = ctx.t
		enemy.evadeDuration = (atk and atk.activeDuration) or 0.34
		Remotes.CombatSfx:FireAllClients("playerDash", position)
		return nil
	end,

	phantomStepHop = function(ctx)
		-- Single-sword Paso Fantasma: chain 3+ rapid dashes across sharp angles before
		-- snapping close behind the player for a surprise parry-only slash.
		local enemy = ctx.enemy
		local position = ctx.position
		local target = ctx.target
		local atk = ctx.attack or ctx.phaseSpec.attacksById.phantomStep
		if ctx.before ~= "phantomStep" then
			enemy.phantomStepIndex = 1
		else
			enemy.phantomStepIndex += 1
		end
		local totalSteps = math.max((atk and atk.steps) or 3, 3)
		local rawWaypoint = Tactics.phantomStepWaypoint(
			position,
			target.root.Position,
			target.root.CFrame.LookVector,
			enemy.phantomStepIndex,
			totalSteps,
			enemy.orbitSign
		)
		local clamped = clampEnemyPos(rawWaypoint, enemy.radius)
		local baseY = enemy.spec.size.Y / 2
		enemy.phantomOrigin = Vector3.new(position.X, baseY, position.Z)
		enemy.phantomTarget = Vector3.new(clamped.X, baseY, clamped.Z)
		enemy.phantomStartedAt = ctx.t
		enemy.phantomDuration = (atk and atk.activeDuration) or 0.15
		Remotes.CombatSfx:FireAllClients("playerDash", position)
		return nil
	end,

	axeThrow = function(ctx)
		throwAxe(ctx.enemy, ctx.target.root, ctx.attack)
		return nil
	end,

	fire = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.rangedFire
		local params = if atk then atk.params else {}
		lastRangedShotAt[ctx.target.player] = ctx.t
		local burstCount = params.burstCount or 1
		if burstCount > 1 then
			enemy.burstLeft = burstCount - 1
			enemy.nextBurstAt = ctx.t + (params.burstInterval or 0.18)
		end
		fire(enemy, ctx.target.root, atk)
		return nil
	end,

	bossConeSmash = function(ctx)
		-- Boss Oh: massive frontal cone smash with Titanic Maul.
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossCone
		local dir = enemy.bossConeDir or flatDirTo(position, ctx.target.root.Position)
		local coneRange = (atk and atk.radius) or 24
		local coneArc = (atk and atk.arc) or 115
		local coneDamage = (atk and atk.damage) or 26
		local coneStun = (atk and atk.stunDuration) or 0.9
		enemy.bossConeDir = nil
		Remotes.CombatSfx:FireAllClients("enemyExploderBlast", position)
		Remotes.EnemyAnim:FireAllClients("bossConeSmash", enemy.model, position, dir, coneRange)
		applyHeavyArcHit(ctx.list, position, dir, coneRange, coneArc, coneDamage, coneStun, position)
		return nil
	end,

	bossLeapLaunch = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		enemy.bossLeapOrigin = ctx.position
		enemy.bossLeapStartedAt = ctx.t
		enemy.bossLeapDuration = (atk and atk.activeDuration) or 0.72
		if not enemy.bossLeapTarget then
			local rawLand = Vector3.new(ctx.target.root.Position.X, enemy.spec.size.Y / 2, ctx.target.root.Position.Z)
			enemy.bossLeapTarget = Waves.avoidObstacles(
				Waves.clamp(rawLand, Config.ROOM_SIZE, WALL_MARGIN + enemy.radius),
				enemy.radius,
				activeObstacles()
			)
		end
		Remotes.CombatSfx:FireAllClients("playerDash", ctx.position)
		return nil
	end,

	bossLeapLand = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		local baseY = enemy.spec.size.Y / 2
		local land = enemy.bossLeapTarget or Vector3.new(ctx.position.X, baseY, ctx.position.Z)
		local landPos = Vector3.new(land.X, baseY, land.Z)
		placeAndTrack(enemy, landPos, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
		ctx.position = landPos
		enemy.bossLeapOrigin = nil
		enemy.bossLeapTarget = nil
		enemy.model:SetAttribute("BossLeapTarget", nil)

		local leapRadius = (atk and atk.radius) or 18
		local leapHeight = (atk and atk.height) or 5.0
		local leapDamage = (atk and atk.damage) or 32
		local leapStun = (atk and atk.stunDuration) or 1.2
		Remotes.CombatSfx:FireAllClients("enemyExploderBlast", landPos)
		Remotes.EnemyAnim:FireAllClients("slamImpact", enemy.model, landPos, leapRadius)
		applyHeavyEllipsoidHit(ctx.list, landPos, leapRadius, leapHeight, leapDamage, leapStun, landPos)
		return nil
	end,

	bossNovaFire = function(ctx)
		-- Boss Oh / OhMyGon: fires staggered 360-deg rings of plasma orbs (jumpable, cover-blockable, and parriable!).
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.bossNova
		local params = if atk then atk.params else {}
		local wavesCount = params.waves or 2
		local orbCount = params.orbCount or 10
		local orbSpeed = (atk and atk.projectileSpeed) or 34
		local orbDamage = (atk and atk.damage) or 18
		local function emitRing(angleOffset: number)
			if enemy.dead then
				return
			end
			local ringOrigin = enemy.body.Position
			Remotes.CombatSfx:FireAllClients("enemyRangedFire", ringOrigin)
			for k = 0, orbCount - 1 do
				local angle = angleOffset + (k / orbCount) * math.pi * 2
				local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local part = Instance.new("Part")
				part.Name = "BossNovaOrb"
				part.Anchored = true
				part.CanCollide = false
				part.CanTouch = false
				part.Shape = Enum.PartType.Ball
				part.Size = Vector3.one * 2.15
				part.Color = Color3.fromRGB(255, 115, 45)
				part.Material = Enum.Material.Neon
				local orbPos = Vector3.new(
					ringOrigin.X + dir.X * (enemy.radius + 1.5),
					Config.PROJECTILE_HEIGHT,
					ringOrigin.Z + dir.Z * (enemy.radius + 1.5)
				)
				part.Position = orbPos
				part.Parent = folder
				table.insert(projectiles, {
					part = part,
					position = orbPos,
					velocity = dir * orbSpeed,
					expiresAt = now() + 3.2,
					damage = orbDamage,
					reflected = false,
					isTracer = false,
					canParry = true,
					shooter = enemy,
				})
			end
		end
		emitRing(0)
		for w = 2, wavesCount do
			local offset = (math.pi / orbCount) * (w - 1)
			task.delay(0.35 * (w - 1), function()
				if not enemy.dead and enemy.body.Parent and not (isPaused and isPaused()) then
					emitRing(offset)
				end
			end)
		end
		return nil
	end,

	explode = function(ctx)
		explode(ctx.enemy, ctx.list, ctx.attack)
		return true
	end,

	areaLaunch = function(ctx)
		lastAreaLaunchAt[ctx.target.player] = ctx.t
		launchAreaHazard(ctx.enemy, ctx.target.root.Position, ctx.grabbedPositions, ctx.t, ctx.attack)
		return nil
	end,

	contactSurgeStart = function(ctx)
		Remotes.CombatSfx:FireAllClients("enemyContactZap", ctx.position)
		return nil
	end,

	myDashLaunch = function(ctx)
		local enemy = ctx.enemy
		local dir = flatDirTo(ctx.position, ctx.target.root.Position, enemy.myDashDir)
		enemy.myDashDir = dir
		enemy.myDashHit = {}
		enemy.model:SetAttribute("MyDashDir", dir)
		Remotes.CombatSfx:FireAllClients("playerDash", ctx.position)
		return nil
	end,

	mySweepStart = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.mySweep
		enemy.mySweepStartedAt = ctx.t
		enemy.mySweepDuration = (atk and atk.activeDuration) or 1.15
		table.clear(enemy.mySweepHitAt)
		enemy.model:SetAttribute("SweepActive", true)
		Remotes.CombatSfx:FireAllClients("playerHeavyAttack", ctx.position)
		return nil
	end,

	myBladesFire = function(ctx)
		local enemy = ctx.enemy
		local position = ctx.position
		local atk = ctx.attack or ctx.phaseSpec.attacksById.myBlades
		local params = if atk then atk.params else {}
		local baseDir = flatDirTo(position, ctx.target.root.Position)
		local count = params.count or 4
		local spread = params.spreadDeg or 54
		local speed = (atk and atk.projectileSpeed) or 56
		local dmg = (atk and atk.damage) or 16
		local spawnPos = Vector3.new(position.X, Config.PROJECTILE_HEIGHT + 0.3, position.Z)
		for b = 1, count do
			local frac = if count > 1 then ((b - 1) / (count - 1) - 0.5) else 0
			local rad = math.rad(frac * spread)
			local c, s = math.cos(rad), math.sin(rad)
			local dir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c).Unit
			local blade = Instance.new("Part")
			blade.Name = "BossMyBlade"
			blade.Anchored = true
			blade.CanCollide = false
			blade.CanQuery = false
			blade.CanTouch = false
			blade.Material = Enum.Material.Neon
			blade.Color = if b % 2 == 0 then Color3.fromRGB(70, 242, 255) else Color3.fromRGB(224, 78, 255)
			blade.Size = Vector3.new(2.4, 0.36, 3.8)
			blade.CFrame = CFrame.lookAt(spawnPos, spawnPos + dir)
			attachSphereMesh(blade)
			blade.Parent = folder
			table.insert(projectiles, {
				part = blade,
				position = spawnPos,
				velocity = dir * speed,
				expiresAt = ctx.t + 2.6,
				damage = dmg,
				reflected = false,
				isTracer = true,
				canParry = true,
				shooter = enemy,
			})
		end
		Remotes.CombatSfx:FireAllClients("enemyRangedFire", position)
		return nil
	end,

	gonRainFire = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonRain
		local targetPos = ctx.target.root.Position
		local count = (atk and atk.params.count) or 4
		-- First zone targets player; remaining zones form a tactical ring cutting off escape lanes.
		launchAreaHazard(enemy, targetPos, ctx.grabbedPositions, ctx.t, atk)
		for k = 2, count do
			local angle = ((k - 2) / math.max(count - 1, 1)) * math.pi * 2 + math.random() * 0.5
			local dist = 16 + math.random() * 14
			local spot = targetPos + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
			launchAreaHazard(enemy, spot, ctx.grabbedPositions, ctx.t, atk)
		end
		return nil
	end,

	gonGravityStart = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
		local gPos = enemy.gonGravityPos or Vector3.new(ctx.target.root.Position.X, 0, ctx.target.root.Position.Z)
		enemy.gonGravityPos = gPos
		enemy.gonGravityNextPullAt = ctx.t
		local pullR = (atk and atk.params.pullRadius) or 24
		local coreR = (atk and (atk.params.coreRadius or atk.radius)) or 12
		local ring = Instance.new("Part")
		ring.Name = "GonGravityWell"
		ring.Shape = Enum.PartType.Block
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Material = Enum.Material.ForceField
		ring.Color = Color3.fromRGB(68, 255, 145)
		ring.Transparency = 0.55
		ring.Size = Vector3.new(pullR * 2, 0.32, pullR * 2)
		ring.CFrame = CFrame.new(gPos.X, 0.18, gPos.Z)
		attachSphereMesh(ring)
		ring.Parent = folder
		enemy.gonGravityRing = ring

		local core = Instance.new("Part")
		core.Name = "GonGravityCore"
		core.Shape = Enum.PartType.Block
		core.Anchored = true
		core.CanCollide = false
		core.CanQuery = false
		core.CanTouch = false
		core.CastShadow = false
		core.Material = Enum.Material.ForceField
		core.Color = Color3.fromRGB(230, 255, 95)
		core.Transparency = 0.34
		core.Size = Vector3.new(coreR * 2, 0.38, coreR * 2)
		core.CFrame = CFrame.new(gPos.X, 0.24, gPos.Z)
		attachSphereMesh(core)
		local vortex = Instance.new("ParticleEmitter")
		vortex.Color = ColorSequence.new(Color3.fromRGB(220, 255, 115), Color3.fromRGB(68, 255, 145))
		vortex.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0.1) })
		vortex.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		vortex.Lifetime = NumberRange.new(0.45, 0.85)
		vortex.Speed = NumberRange.new(3, 7)
		vortex.Rate = 28
		vortex.SpreadAngle = Vector2.new(35, 35)
		vortex.LightEmission = 0.85
		vortex.Parent = core
		core.Parent = folder
		enemy.gonGravityCore = core
		return nil
	end,

	gonGravityEnd = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
		local gPos = enemy.gonGravityPos
		clearBossEffects(enemy)
		if gPos then
			local coreR = (atk and (atk.params.coreRadius or atk.radius)) or 12
			local dmg = (atk and atk.damage) or 28
			burst(gPos + Vector3.new(0, 1, 0), coreR, Color3.fromRGB(85, 255, 145), 6)
			Remotes.CombatSfx:FireAllClients("enemyExploderBlast", gPos)
			applyHeavyEllipsoidHit(ctx.list, gPos, coreR, 5.5, dmg, 0.85, gPos, 0.4)
		end
		return nil
	end,

	gonRingsFire = function(ctx)
		local enemy = ctx.enemy
		local atk = ctx.attack or ctx.phaseSpec.attacksById.gonRings
		local params = if atk then atk.params else {}
		local count = params.count or 2
		local maxR = (atk and atk.radius) or 46
		local dur = params.duration or 1.25
		local h = (atk and atk.height) or 3.2
		local dmg = (atk and atk.damage) or 20
		local color = if enemy.kind == "bossOhMyGon" then Color3.fromRGB(255, 85, 72) else Color3.fromRGB(85, 255, 145)
		spawnShockRing({
			origin = ctx.position,
			maxRadius = maxR,
			duration = dur,
			height = h,
			damage = dmg,
			color = color,
			t = ctx.t,
		})
		for k = 2, count do
			task.delay(0.45 * (k - 1), function()
				if not enemy.dead and enemy.body.Parent and not (isPaused and isPaused()) then
					spawnShockRing({
						origin = enemy.body.Position,
						maxRadius = maxR,
						duration = dur,
						height = h,
						damage = dmg,
						color = color,
						t = now(),
					})
				end
			end)
		end
		return nil
	end,

	bossPhaseShiftDone = function(ctx)
		syncBossHud(ctx.enemy)
		return nil
	end,
}

local function stepHitstun(ctx: StepContext)
	-- Hitstun: enemy is reeling from player hits, cannot attack or chase, only slides briefly on
	-- damped micro-knockback with heavily reduced separation so combos stay rock-solid.
	local enemy = ctx.enemy
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(ctx.position.X, baseY, ctx.position.Z)
	local recoil = Vector3.zero
	if enemy.knockbackDir and ctx.t < enemy.knockbackEndsAt then
		local dur = math.max(Config.ENEMY_KNOCKBACK_DURATION, 0.04)
		local remain = math.clamp((enemy.knockbackEndsAt - ctx.t) / dur, 0, 1)
		recoil = enemy.knockbackDir * (enemy.knockbackSpeed * remain)
	end
	local push = separationPush(enemy, standPos) * Config.ENEMY_HITSTUN_SEPARATION_SCALE
	local candidate = standPos + (recoil + push * ctx.phaseSpec.speed) * ctx.dt
	local moved = clampEnemyPos(candidate, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
end

local function stepPhantomStep(ctx: StepContext)
	local enemy = ctx.enemy
	local origin = enemy.phantomOrigin :: Vector3
	local dest = enemy.phantomTarget :: Vector3
	local dur = math.max(enemy.phantomDuration, 0.04)
	local u = math.clamp((ctx.t - enemy.phantomStartedAt) / dur, 0, 1)
	local ease = 1 - (1 - u) * (1 - u)
	local baseY = enemy.spec.size.Y / 2
	local rawDash = Vector3.new(origin.X + (dest.X - origin.X) * ease, baseY, origin.Z + (dest.Z - origin.Z) * ease)
	local dashPos = clampEnemyPos(rawDash, enemy.radius)
	local phantomAtk = ctx.attack or ctx.phaseSpec.attacksById.phantomStep
	local totalSteps = math.max((phantomAtk and phantomAtk.steps) or 3, 3)
	local travel = Vector3.new(dest.X - origin.X, 0, dest.Z - origin.Z)
	local lookTarget: Vector3
	if enemy.phantomStepIndex >= totalSteps and u >= 0.65 then
		lookTarget = Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z)
	elseif travel.Magnitude > 1e-3 then
		lookTarget = dashPos + travel.Unit
	else
		lookTarget = Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z)
	end
	placeAndTrack(enemy, dashPos, lookTarget)
end

local function stepPhantomFinisherLock(ctx: StepContext)
	-- Shadow-step lock during the Paso Fantasma finisher windup: if the player tries to sprint,
	-- jump, or Dash out of range, the hyper-speed swordsman sticks right on them.
	local enemy = ctx.enemy
	local position = ctx.position
	local baseY = enemy.spec.size.Y / 2
	local desiredXZ = phantomFinisherPos(enemy, position, ctx.target.root)
	local alpha = math.clamp(ctx.dt * 24, 0, 1)
	local lockPos = clampEnemyPos(
		Vector3.new(
			position.X + (desiredXZ.X - position.X) * alpha,
			baseY,
			position.Z + (desiredXZ.Z - position.Z) * alpha
		),
		enemy.radius
	)
	placeAndTrack(enemy, lockPos, Vector3.new(ctx.target.root.Position.X, baseY, ctx.target.root.Position.Z))
end

local function stepParabolicArc(
	enemy: Enemy,
	origin: Vector3,
	dest: Vector3,
	startedAt: number,
	duration: number,
	arcHeight: number,
	lookTarget: Vector3,
	motion: "linear" | "easeOutClamped",
	t: number
)
	local u = math.clamp((t - startedAt) / duration, 0, 1)
	local h = if motion == "easeOutClamped" then 1 - (1 - u) * (1 - u) else u
	local baseY = enemy.spec.size.Y / 2
	local rawPos = Vector3.new(
		origin.X + (dest.X - origin.X) * h,
		baseY + 4 * arcHeight * u * (1 - u),
		origin.Z + (dest.Z - origin.Z) * h
	)
	local leapPos = if motion == "easeOutClamped" then clampEnemyPos(rawPos, enemy.radius) else rawPos
	placeAndTrack(enemy, leapPos, Vector3.new(lookTarget.X, leapPos.Y, lookTarget.Z))
end

local function stepBeamCharge(ctx: StepContext)
	-- Track the player until the final `beamLockTime` lock window so players can sidestep,
	-- jump over, or dash out of the locked red rail-beam line.
	local enemy = ctx.enemy
	local position = ctx.position
	local atk = ctx.attack or ctx.phaseSpec.attacksById.beam
	local toward = Vector3.new(ctx.target.root.Position.X - position.X, 0, ctx.target.root.Position.Z - position.Z)
	local lockWindow = (atk and atk.params.lockTime) or 0.4
	if not enemy.beamLocked then
		if ctx.state.endsAt - ctx.t <= lockWindow then
			enemy.beamLocked = true
			enemy.model:SetAttribute("BeamLocked", true)
		elseif toward.Magnitude > 1e-3 then
			enemy.beamDirection = toward.Unit
			enemy.model:SetAttribute("BeamDir", enemy.beamDirection)
		end
	end
	local aimDir = enemy.beamDirection or flatDirTo(position, ctx.target.root.Position)
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(position.X, baseY, position.Z)
	-- Swing into the brace at the aim rate rather than snapping onto `aimDir` on the first frame.
	local heading = blendFlatFacing(enemy.body, aimDir, ctx.dt, "aim")
	moveEnemy(enemy, CFrame.lookAt(standPos, standPos + heading))
end

local function stepMyDash(ctx: StepContext)
	-- Boss My / OhMyGon high-speed photonic dash slash: parriable at crossing!
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.myDash
	local dashDir = enemy.myDashDir or flatDirTo(ctx.position, ctx.target.root.Position)
	local dashSpeed = (atk and atk.speed) or 82
	local moved = clampEnemyPos(ctx.position + dashDir * dashSpeed * ctx.dt, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + dashDir.X, moved.Y, moved.Z + dashDir.Z))
	local hitSet = enemy.myDashHit or {}
	enemy.myDashHit = hitSet
	local hitRadius = (atk and atk.radius) or 5.4
	local dashDamage = (atk and atk.damage) or 20
	for _, candidate in ipairs(ctx.list) do
		if not hitSet[candidate.player] and Hitbox.inEllipsoid(moved, candidate.root.Position, hitRadius, 5.2) then
			hitSet[candidate.player] = true
			local _, outcome = hurt(
				candidate.player,
				dashDamage,
				{ canBlock = true, canParry = true, heavy = true, origin = moved }
			)
			if outcome == "parry" then
				EnemyService.stun(enemy, Config.PARRY_STUN_SECONDS)
				return
			end
		end
	end
end

local function stepMySweep(ctx: StepContext)
	-- Boss My / OhMyGon continuous sweeping photonic laser across `mySweepArc` (140 deg).
	local enemy = ctx.enemy
	local position = ctx.position
	local t = ctx.t
	local atk = ctx.attack or ctx.phaseSpec.attacksById.mySweep
	local baseDir = enemy.mySweepBaseDir or flatDirTo(position, ctx.target.root.Position)
	local dur = math.max(enemy.mySweepDuration, 0.2)
	local u = math.clamp((t - enemy.mySweepStartedAt) / dur, 0, 1)
	local halfArc = math.rad(((atk and atk.arc) or 140) * 0.5)
	local theta = (-halfArc + u * halfArc * 2) * enemy.mySweepSign
	local c, s = math.cos(theta), math.sin(theta)
	local curDir = Vector3.new(baseDir.X * c - baseDir.Z * s, 0, baseDir.X * s + baseDir.Z * c).Unit
	enemy.model:SetAttribute("SweepDir", curDir)
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(position.X, baseY, position.Z)
	moveEnemy(enemy, CFrame.lookAt(standPos, standPos + curDir))
	local beamOrigin = Vector3.new(standPos.X, 2.4, standPos.Z)
	local range = (atk and atk.radius) or 42
	local height = (atk and atk.height) or 3.5
	local dmg = (atk and atk.damage) or 18
	for _, candidate in ipairs(ctx.list) do
		local nextAt = enemy.mySweepHitAt[candidate.player] or 0
		if t >= nextAt and Hitbox.inBeam(beamOrigin, curDir, range, candidate.root.Position, 2.4, height) then
			enemy.mySweepHitAt[candidate.player] = t + 0.45
			hurt(candidate.player, dmg, { canBlock = true, canParry = false, heavy = true, origin = beamOrigin })
		end
	end
end

local function stepGonGravity(ctx: StepContext)
	-- Active Gravity Well gently pulls free players inward toward the core before detonation.
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.gonGravity
	local gPos = enemy.gonGravityPos :: Vector3
	local pullR = (atk and atk.params.pullRadius) or 24
	if ctx.t >= enemy.gonGravityNextPullAt then
		enemy.gonGravityNextPullAt = ctx.t + 0.25
		for _, candidate in ipairs(ctx.list) do
			local toCenter = Vector3.new(gPos.X - candidate.root.Position.X, 0, gPos.Z - candidate.root.Position.Z)
			local dist = toCenter.Magnitude
			if dist > 2.5 and dist <= pullR then
				Remotes.Knockback:FireClient(candidate.player, toCenter.Unit, 22, 0, 0.18)
			end
		end
	end
	local baseY = enemy.spec.size.Y / 2
	local standPos = Vector3.new(ctx.position.X, baseY, ctx.position.Z)
	local look = Vector3.new(gPos.X, baseY, gPos.Z)
	if (look - standPos).Magnitude > 1e-3 then
		moveEnemy(enemy, CFrame.lookAt(standPos, look))
	end
end

local function stepRush(ctx: StepContext)
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.rush
	local params = if atk then atk.params else {}
	local rushDir = enemy.rushDirection or flatDirTo(ctx.position, ctx.target.root.Position)
	local rushSpeed = (atk and atk.speed) or (ctx.phaseSpec.speed * 4)
	local candidatePos = ctx.position + rushDir * rushSpeed * ctx.dt
	local moved = clampEnemyPos(candidatePos, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + rushDir.X, moved.Y, moved.Z + rushDir.Z))
	-- Checked after this frame's step, so a 58 stud/s charge cannot tunnel past a player.
	local hitAlready = enemy.rushHit or {}
	enemy.rushHit = hitAlready
	local hitRadius = (atk and atk.radius) or 5.2
	local hitHeight = (atk and atk.height) or 5
	local rushDamage = (atk and atk.damage) or 12
	local kbSpeed = params.knockbackSpeed or 55
	local kbUp = params.knockbackUp or 28
	local kbSeconds = params.knockbackSeconds or 0.32
	local stunDur = (atk and atk.stunDuration) or 1.3
	for _, candidate in ipairs(ctx.list) do
		if
			not hitAlready[candidate.player]
			and Hitbox.inEllipsoid(moved, candidate.root.Position, hitRadius, hitHeight)
		then
			hitAlready[candidate.player] = true
			local landed, outcome =
				hurt(candidate.player, rushDamage, { canBlock = true, canParry = false, heavy = true })
			if landed then
				-- Flung along the charge, bent away from the grabber's centre line so a
				-- player clipped on the side flies off to that side.
				local away = Vector3.new(candidate.root.Position.X - moved.X, 0, candidate.root.Position.Z - moved.Z)
				local fling = if away.Magnitude > 1e-3 then (rushDir * 0.7 + away.Unit * 0.3) else rushDir
				local share = if outcome == "block" then 0.5 else 1
				Remotes.Knockback:FireClient(
					candidate.player,
					fling.Unit,
					kbSpeed * share,
					kbUp * share,
					kbSeconds
				)
				if stunPlayer then
					stunPlayer(candidate.player, stunDur * (if outcome == "block" then 0.45 else 1))
				end
				Remotes.CombatSfx:FireAllClients("enemyExploderBlast", candidate.root.Position)
			end
		end
	end
	-- A wall ends the charge early, straight into recovery: it must not grind along the wall
	-- for the rest of the rush.
	if moved.X ~= candidatePos.X or moved.Z ~= candidatePos.Z then
		enemy.state = Brain.endRush(enemy.state, (atk and atk.recover) or ctx.phaseSpec.recover or 1.1, ctx.t)
		enemy.rushDirection = nil
		enemy.rushHit = nil
		setTelegraph(enemy, false)
		enemy.model:SetAttribute("AlertIcon", false)
		syncPhase(enemy, ctx.t)
	end
end

local function stepLunge(ctx: StepContext)
	local enemy = ctx.enemy
	local atk = ctx.attack or ctx.phaseSpec.attacksById.grab
	local chargeDir = enemy.lungeDirection or flatDirTo(ctx.position, ctx.target.root.Position)
	local lungeSpeed = (atk and atk.speed) or (ctx.phaseSpec.speed * 3.5)
	local moved = clampEnemyPos(ctx.position + chargeDir * lungeSpeed * ctx.dt, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + chargeDir.X, moved.Y, moved.Z + chargeDir.Z))
	-- Check again after advancing this frame's lunge step so high-speed dashes never tunnel past.
	tryGrabCatch(enemy, moved, ctx.list, ctx.t)
end

local function stepAxeRetrieve(ctx: StepContext)
	-- Unarmed axe enemy sprints straight to its dropped battle-axe on the floor and picks it up.
	local enemy = ctx.enemy
	local axeAtk = ctx.phaseSpec.attacksById.axeThrow
	local axeCooldown = (axeAtk and axeAtk.cooldown) or 6.5
	local axePos = enemy.droppedAxePos
	if not axePos then
		enemy.model:SetAttribute("AxeThrown", false)
		enemy.state = Brain.finishAxeRetrieve(enemy.state, 0.2, axeCooldown, ctx.t)
		syncPhase(enemy, ctx.t)
		return
	end
	local toAxe = Vector3.new(axePos.X - ctx.position.X, 0, axePos.Z - ctx.position.Z)
	local pickupRadius = (axeAtk and axeAtk.params.pickupRadius) or 4.2
	if toAxe.Magnitude <= pickupRadius then
		clearDroppedAxe(enemy)
		enemy.model:SetAttribute("AxeThrown", false)
		enemy.state = Brain.finishAxeRetrieve(enemy.state, 0.45, axeCooldown, ctx.t)
		syncPhase(enemy, ctx.t)
		Remotes.CombatSfx:FireAllClients("playerBlock", ctx.position)
		return
	end
	local retrieveSpeed = ctx.phaseSpec.speed * ((axeAtk and axeAtk.params.retrieveSpeedFactor) or 1.28)
	local moved = clampEnemyPos(ctx.position + toAxe.Unit * retrieveSpeed * ctx.dt, enemy.radius)
	placeAndTrack(enemy, moved, Vector3.new(axePos.X, moved.Y, axePos.Z))
end

local function resolveSteeringDirection(ctx: StepContext): (Vector3, number)
	local enemy = ctx.enemy
	local position = ctx.position
	local targetPos = ctx.target.root.Position
	local move = ctx.intent.move
	local toward = Vector3.new(targetPos.X - position.X, 0, targetPos.Z - position.Z)

	if move == "spin" then
		-- Dual-blade spin slowly tracks the player while whirling so players must Dash or Parry.
		local spinAtk = ctx.phaseSpec.attacksById.spin
		local dir = if toward.Magnitude > 1e-3 then toward.Unit else Vector3.zero
		return dir, (spinAtk and spinAtk.params.moveFactor) or 0.65
	elseif move == "contactSurge" then
		-- Voltaico electrified surge: high-tempo spiral pursuit sweeping into contact radius.
		local surgeAtk = ctx.phaseSpec.attacksById.contactSurge
		return Tactics.spiralApproach(position, targetPos, enemy.orbitSign, 0.58),
			(surgeAtk and surgeAtk.params.speedFactor) or 1.18
	elseif move == "flank" then
		-- Melee units without an attack token peel off to their own angular sector around the
		-- player so waiting enemies surround from every side instead of clumping together.
		return Tactics.steerToSector(
			position,
			targetPos,
			ctx.sectorAngle,
			Config.AI_FLANK_RADIUS + enemy.radiusBias,
			Config.AI_FLANK_BAND,
			enemy.orbitSign,
			0.55
		),
			Config.AI_FLANK_SPEED_FACTOR
	elseif move == "toward" then
		if enemy.kind == "melee" then
			-- Active attackers curve in along their assigned sector for pincer pressure.
			return Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, Config.AI_ATTACKER_PINCER_WEIGHT), 1
		elseif enemy.kind == "exploder" then
			local intercept = Tactics.interceptPoint(
				position,
				targetPos,
				ctx.target.root.AssemblyLinearVelocity,
				Config.AI_EXPLODER_LEAD_SECONDS
			)
			return Tactics.pincerApproach(position, intercept, ctx.sectorAngle, Config.AI_EXPLODER_CURVE_WEIGHT), 1
		elseif enemy.kind == "grabber" then
			local ambush = Tactics.grabberApproach(
				position,
				targetPos,
				ctx.target.root.CFrame.LookVector,
				enemy.orbitSign,
				Config.AI_GRABBER_FLANK_WEIGHT
			)
			local pincer = Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, 0.5)
			local blend = Vector3.new(ambush.X + pincer.X, 0, ambush.Z + pincer.Z)
			return if blend.Magnitude > 1e-3 then blend.Unit else ambush, 1
		elseif enemy.kind == "ranged" or enemy.kind == "area" then
			return Tactics.steerToSector(
				position,
				targetPos,
				ctx.sectorAngle,
				(enemy.spec.locomotion.keepAway or 28) + enemy.radiusBias,
				3.5,
				enemy.orbitSign,
				0.35
			),
				1
		elseif enemy.kind == "contact" then
			return Tactics.pincerApproach(position, targetPos, ctx.sectorAngle, 0.6), 1
		elseif toward.Magnitude > 1e-3 then
			return toward.Unit, 1
		end
	elseif move == "away" and toward.Magnitude > 1e-3 then
		-- Retreat diagonally toward own angular sector so backing ranged enemies split apart.
		return diagonalBackstep(toward.Unit, enemy.orbitSign), 1
	elseif move == "hold" then
		if
			enemy.kind == "melee"
			and enemy.state.phase == "recover"
			and ctx.distance < Config.AI_FLANK_RADIUS * 0.75
			and toward.Magnitude > 1e-3
		then
			-- Diagonal tactical backstep after striking to open room for a flanker rotating in.
			return diagonalBackstep(toward.Unit, enemy.orbitSign), Config.AI_RECOVER_BACKSTEP_FACTOR
		elseif enemy.kind == "ranged" or (enemy.kind == "area" and enemy.state.phase == "chase") then
			-- Ranged and artillery units spread across opposite firing sectors around the player.
			return Tactics.steerToSector(
				position,
				targetPos,
				ctx.sectorAngle,
				(enemy.spec.locomotion.keepAway or 28) + enemy.radiusBias,
				4,
				enemy.orbitSign,
				0.48
			),
				Config.AI_RANGED_STRAFE_FACTOR
		end
	end

	return Vector3.zero, 1
end

local function stepMovement(ctx: StepContext)
	local enemy = ctx.enemy
	local intent = ctx.intent
	local t = ctx.t

	if enemy.state.phase == "hitstun" then
		stepHitstun(ctx)
		return
	end

	local speedScale = 1
	-- Progressive post-hitstun daze slowdown: consecutive combo hits leave the target sluggish
	-- even after hitstun expires, decaying once the daze window clears.
	if t < enemy.dazeUntil then
		speedScale *= Brain.dazeSpeedFactor(enemy.staggerStacks, Config.ENEMY_DAZE_SPEED_FACTORS)
	elseif enemy.staggerStacks > 0 then
		enemy.staggerStacks = 0
	end

	if intent.move == "phantomStep" and enemy.phantomOrigin and enemy.phantomTarget then
		stepPhantomStep(ctx)
		return
	elseif enemy.state.stage == "finisherWindup" and enemy.state.activeAttackId == "phantomStep" then
		stepPhantomFinisherLock(ctx)
		return
	elseif intent.move == "bossLeap" and enemy.bossLeapOrigin and enemy.bossLeapTarget then
		-- Parabolic meteor leap arc across the arena straight onto the locked red target circle.
		local leapAtk = ctx.attack or ctx.phaseSpec.attacksById.bossLeap
		stepParabolicArc(
			enemy,
			enemy.bossLeapOrigin,
			enemy.bossLeapTarget,
			enemy.bossLeapStartedAt,
			math.max(enemy.bossLeapDuration, 0.1),
			(leapAtk and leapAtk.params.arcHeight) or 16,
			enemy.bossLeapTarget,
			"linear",
			t
		)
		return
	elseif intent.move == "evade" and enemy.evadeOrigin and enemy.evadeTarget then
		-- Parabolic backstep leap: fast horizontal ease-out + real aerial jump arc, facing the player.
		local evadeAtk = ctx.attack or ctx.phaseSpec.attacksById.evade
		stepParabolicArc(
			enemy,
			enemy.evadeOrigin,
			enemy.evadeTarget,
			enemy.evadeStartedAt,
			math.max(enemy.evadeDuration, 0.05),
			(evadeAtk and evadeAtk.params.arcHeight) or 5.5,
			ctx.target.root.Position,
			"easeOutClamped",
			t
		)
		return
	elseif enemy.state.phase == "beamCharge" then
		stepBeamCharge(ctx)
		return
	elseif intent.move == "myDash" then
		stepMyDash(ctx)
		return
	elseif intent.move == "mySweep" then
		stepMySweep(ctx)
		return
	elseif enemy.state.phase == "gonGravity" and enemy.gonGravityPos then
		stepGonGravity(ctx)
		return
	elseif enemy.state.phase == "bossPhaseShift" then
		return
	elseif intent.move == "rush" then
		stepRush(ctx)
		return
	elseif intent.move == "lunge" then
		stepLunge(ctx)
		return
	elseif intent.move == "axeRetrieve" then
		stepAxeRetrieve(ctx)
		return
	end

	local direction, moveScale = resolveSteeringDirection(ctx)
	speedScale *= moveScale
	local rangedAboutToFire = false
	if enemy.kind == "ranged" then
		local keepAway = enemy.spec.locomotion.keepAway or 28
		local fireReadyAt = ctx.state.cooldowns.rangedFire or 0
		rangedAboutToFire = ctx.distance <= keepAway * Brain.FIRE_REACH
			and (fireReadyAt - t) <= Config.AI_RANGED_PREAIM_SECONDS
		if rangedAboutToFire then
			-- Plant the feet to aim: it faces the target from here on, and at full strafe speed it
			-- slid sideways with the walk cycle striding forward.
			speedScale *= Config.AI_RANGED_PREAIM_SPEED_FACTOR
		end
	end
	-- Separation via the spatial grid, so a wave spreads into a crowd in O(local) rather than O(N^2).
	local push = separationPush(enemy, ctx.position)
	local baseSpeed = ctx.phaseSpec.speed
	local candidate = ctx.position + (direction * (baseSpeed * speedScale) + push * baseSpeed) * ctx.dt
	local moved = clampEnemyPos(candidate, enemy.radius)
	if
		(moved.X ~= candidate.X or moved.Z ~= candidate.Z)
		and (intent.move == "flank" or enemy.kind == "ranged" or enemy.kind == "area" or enemy.kind == "contact")
	then
		enemy.orbitSign = -enemy.orbitSign
		enemy.orbitFlipAt = t + 3.5 + math.random() * 2.5
	end
	local moveDelta = Vector3.new(moved.X - ctx.position.X, 0, moved.Z - ctx.position.Z)
	local moveSpeed = if ctx.dt > 1e-4 then moveDelta.Magnitude / ctx.dt else 0
	local isWindingUp = ctx.state.stage == "windup" or ctx.state.stage == "finisherWindup"
	local isAimingAtTarget = isWindingUp
		or ctx.intent.action ~= nil
		or enemy.burstLeft > 0
		or t < enemy.aimAtTargetUntil
		or rangedAboutToFire
	-- Face the actual direction of travel while walking/flanking/circling/retreating so leg stride
	-- animations (especially the skinned Gothic Sentinel) never moonwalk sideways; turn quicker
	-- toward the player while winding up, pre-aiming/firing ranged shots, or standing still.
	local wantsTravelFacing = not isAimingAtTarget
		and ((direction.Magnitude > 1e-3 and moveSpeed >= 1.2) or moveSpeed >= 3.5)
	local desiredDir = if wantsTravelFacing
		then moveDelta.Unit
		else flatDirOrFacing(moved, ctx.target.root.Position, enemy.body)
	local turnMode: TurnMode = if isWindingUp then "windup" elseif isAimingAtTarget then "aim" else "travel"
	local facing = blendFlatFacing(enemy.body, desiredDir, ctx.dt, turnMode)
	placeAndTrack(enemy, moved, Vector3.new(moved.X + facing.X, moved.Y, moved.Z + facing.Z))
	if enemy.kind == "contact" then
		applyContactDamage(enemy, moved, ctx.list, t)
	end
end

local function stepEnemy(
	enemy: Enemy,
	list: { TargetEntry },
	grabbedPositions: { Vector3 },
	target: TargetEntry?,
	distance: number,
	canAttack: boolean,
	sectorAngle: number,
	dt: number,
	t: number
)
	if enemy.grabTarget then
		stepHeldGrab(enemy, t)
		return
	end

	if not target then
		stepNoTarget(enemy, grabbedPositions, dt, t)
		return
	end

	-- Periodically shift flank direction, sector jitter, and standoff radius unpredictably so
	-- enemies resist being herded into predictable circles.
	if t >= enemy.orbitFlipAt then
		if math.random() < 0.7 then
			enemy.orbitSign = -enemy.orbitSign
		end
		enemy.sectorJitter = math.random() * 0.6 - 0.3
		enemy.radiusBias = math.random() * 5 - 2.5
		enemy.orbitFlipAt = t
			+ Config.AI_SHIFT_MIN_SECONDS
			+ math.random() * (Config.AI_SHIFT_MAX_SECONDS - Config.AI_SHIFT_MIN_SECONDS)
	end

	if enemy.kind == "melee" then
		enemy.model:SetAttribute("Role", if canAttack then "attacker" else "flanker")
	end

	local before = enemy.state.phase
	local state, intent = Brain.step(enemy.spec, enemy.state, distance, t, canAttack)
	enemy.state = state
	local phaseSpec = activePhaseSpec(enemy)
	local atkId = intent.attackId or state.activeAttackId

	stepCtx.enemy = enemy
	stepCtx.list = list
	stepCtx.grabbedPositions = grabbedPositions
	stepCtx.target = target
	stepCtx.distance = distance
	stepCtx.canAttack = canAttack
	stepCtx.sectorAngle = sectorAngle
	stepCtx.dt = dt
	stepCtx.t = t
	stepCtx.before = before
	stepCtx.position = enemy.body.Position
	stepCtx.state = state
	stepCtx.intent = intent
	stepCtx.phaseSpec = phaseSpec
	stepCtx.attack = if atkId then phaseSpec.attacksById[atkId] else nil

	if state.phase ~= before then
		onPhaseChanged(stepCtx)
	end

	if intent.action then
		local handler = ACTION_HANDLERS[intent.action]
		if handler and handler(stepCtx) then
			return
		end
	end

	-- Continue any in-progress multi-shot burst (double-shot shotgun/plasma or 6-round minigun).
	if enemy.burstLeft > 0 and t >= enemy.nextBurstAt then
		enemy.burstLeft -= 1
		local fireAtk = phaseSpec.attacksById.rangedFire
		enemy.nextBurstAt = t + ((fireAtk and fireAtk.params.burstInterval) or 0.18)
		fire(enemy, target.root, fireAtk)
	end

	stepMovement(stepCtx)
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

local function applyProjectileParry(shot: Projectile, position: Vector3, t: number): Vector3
	-- Deflect the shot back toward the shooter (or nearest enemy) at boosted speed.
	local dir = reflectDirection(position, shot.velocity, shot.shooter)
	local speed = shot.velocity.Magnitude * Config.PARRY_PROJECTILE_SPEED_MULTIPLIER
	shot.reflected = true
	shot.velocity = dir * speed
	shot.damage = Config.PARRY_PROJECTILE_DAMAGE
	shot.expiresAt = t + Config.PARRY_PROJECTILE_LIFE
	if shot.model then
		for _, desc in ipairs(shot.model:GetDescendants()) do
			if desc:IsA("BasePart") and desc.Material == Enum.Material.Neon then
				desc.Color = PARRIED_SHOT_COLOR
			end
		end
	else
		shot.part.Color = PARRIED_SHOT_COLOR
		if shot.isTracer then
			shot.part.Size = Vector3.new(0.45, 0.45, 4.4)
		elseif not shot.isAxe then
			shot.part.Size = Vector3.one * 2.1
		end
	end
	return position + dir * 2
end

local function finishProjectile(shot: Projectile, prevPos: Vector3, axeMissed: boolean, t: number)
	if shot.isAxe and shot.shooter and not shot.shooter.dead then
		local thrower = shot.shooter
		thrower.axeInFlight = false
		if axeMissed then
			-- Thrown axe missed the player: embed it on the floor so the enemy must run
			-- over and retrieve it before fighting with it again.
			clearDroppedAxe(thrower)
			local landPos = clampEnemyPos(prevPos, 1.8)
			thrower.droppedAxePos = Vector3.new(landPos.X, 0, landPos.Z)
			thrower.droppedAxePart = createDroppedAxe(thrower.droppedAxePos)
			thrower.model:SetAttribute("AxeThrown", true)
			thrower.state = Brain.enterAxeRetrieve(thrower.state)
			setTelegraph(thrower, false)
			syncPhase(thrower, t)
			Remotes.CombatSfx:FireAllClients("playerBlock", landPos)
		else
			-- Axe struck a player (or finished a parry bounce): returns cleanly to hand.
			thrower.model:SetAttribute("AxeThrown", false)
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
		local spinAngle = (shot.spinAngle or 0) + dt * 22
		shot.spinAngle = spinAngle
		local baseCf = if shot.velocity.Magnitude > 1e-3
			then CFrame.lookAt(position, position + shot.velocity)
			else CFrame.new(position)
		-- Spin the battle-axe flat-tilted in its blade plane so the full crescent silhouette
		-- and glowing plasma edge read clearly from the isometric camera.
		local spinCf = baseCf * CFrame.Angles(0, 0, math.rad(76)) * CFrame.Angles(spinAngle, 0, 0)
		if shot.model then
			shot.model:PivotTo(spinCf)
		else
			shot.part.CFrame = spinCf
		end
	elseif shot.isTracer and shot.velocity.Magnitude > 1e-3 then
		shot.part.CFrame = CFrame.lookAt(position, position + shot.velocity)
	else
		shot.part.Position = position
	end
end

local function hitReflectedProjectile(shot: Projectile, position: Vector3): boolean
	local candidates = grid:queryRadius(position.X, position.Z, Config.PROJECTILE_HIT_RADIUS + maxEnemyRadius)
	for _, enemy in ipairs(candidates) do
		if not enemy.dead and enemy.body and enemy.body.Parent then
			local dx = enemy.body.Position.X - position.X
			local dz = enemy.body.Position.Z - position.Z
			local hitRange = Config.PROJECTILE_HIT_RADIUS + enemy.radius
			if dx * dx + dz * dz <= hitRange * hitRange then
				EnemyService.damage(enemy, shot.damage, { tier = "medium", sourcePos = position })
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
		-- Checked in 3D (X/Z + Y): a dashing or jumping player is not hit, and the shot
		-- carries on past them.
		if
			Hitbox.inEllipsoid(
				position,
				target.root.Position,
				Config.PROJECTILE_HIT_RADIUS,
				Config.PROJECTILE_HIT_HEIGHT
			)
		then
			local landed, outcome =
				hurt(target.player, shot.damage, { canBlock = true, canParry = shot.canParry, origin = position })
			if outcome == "parry" then
				return false, applyProjectileParry(shot, position, t)
			elseif landed then
				return true, position
			end
		end
	end
	return false, position
end

local function stepProjectiles(list: { TargetEntry }, dt: number, t: number)
	for i = #projectiles, 1, -1 do
		local shot = projectiles[i]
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
			-- The stretch between the body and the barrel, swept once along the lane exactly as a
			-- shot spawned at the body would have crossed it: a player pressed against the
			-- Cazador's flank is hit as before, and cover in between still stops it.
			shot.pointBlankFrom = nil
			local span = Vector3.new(position.X - pointBlank.X, 0, position.Z - pointBlank.Z)
			local samples = math.max(math.ceil(span.Magnitude / (Config.PROJECTILE_HIT_RADIUS * 0.5)), 1)
			for s = 0, samples - 1 do
				local probe = pointBlank + span * (s / samples)
				if Waves.hitsObstacle(probe, Config.PROJECTILE_HIT_RADIUS * 0.45, activeObstacles()) then
					break
				end
				local hit, at = hitPlayerProjectile(shot, probe, list, t)
				if hit or shot.reflected then
					done = hit
					position = at
					break
				end
			end
		end

		if not done and shot.isAxe and not shot.reflected and shot.originPos and shot.maxDistance then
			local traveled = Vector3.new(position.X - shot.originPos.X, 0, position.Z - shot.originPos.Z).Magnitude
			if traveled >= shot.maxDistance then
				done = true
				axeMissed = true
			end
		end
		if not done then
			local inside = Waves.clamp(position, Config.ROOM_SIZE, 0)
			if
				inside.X ~= position.X
				or inside.Z ~= position.Z
				or Waves.hitsObstacle(position, Config.PROJECTILE_HIT_RADIUS * 0.45, activeObstacles())
			then
				done = true
				axeMissed = shot.isAxe == true and not shot.reflected
			end
		end
		if not done then
			if shot.reflected then
				done = hitReflectedProjectile(shot, position)
			else
				done, position = hitPlayerProjectile(shot, position, list, t)
			end
		end

		if done then
			finishProjectile(shot, prevPos, axeMissed, t)
			table.remove(projectiles, i)
		else
			updateProjectileVisual(shot, position, dt)
		end
	end
end

local function step(dt: number)
	-- Frozen while anybody is choosing a class: no movement, no attacks, no projectiles, no grab
	-- drain. Everything is on timers in server time, so nothing fires late when it resumes beyond
	-- what was already due.
	if isPaused and isPaused() then
		return
	end
	local t = now()
	local list, grabbedPositions = targets()

	-- Pass 1: squad-level target assignment (with co-op crowd spreading) and melee attack-token
	-- budgeting so at most `Config.AI_MAX_MELEE_ATTACKERS` melee enemies commit per player while
	-- extras flank and rotate in cleanly.
	local targetInfos: { Tactics.TargetInfo } = {}
	local targetByPlayer: { [Player]: { player: Player, root: BasePart } } = {}
	for _, entry in ipairs(list) do
		table.insert(targetInfos, { key = entry.player, position = entry.root.Position })
		targetByPlayer[entry.player] = entry
	end

	local assignedCounts: { [Player]: number } = {}
	local assignedTarget: { [Enemy]: { player: Player, root: BasePart } } = {}
	local assignedDistance: { [Enemy]: number } = {}
	local meleeCandidates: { Tactics.MeleeCandidate } = {}
	local closeSectorEntries: { Tactics.SectorEntry } = {}
	local rangedSectorEntries: { Tactics.SectorEntry } = {}

	if #targetInfos > 0 then
		for _, enemy in ipairs(enemies) do
			if not enemy.dead and not enemy.grabTarget then
				local chosen, dist = Tactics.chooseTarget(
					enemy.body.Position,
					targetInfos,
					assignedCounts,
					Config.AI_COOP_CROWD_PENALTY
				)
				-- A taunting tank overrides the choice while the taunt lasts and the tank is a target.
				local taunter = enemy.tauntedBy
				if taunter and t < enemy.tauntUntil and targetByPlayer[taunter] then
					local taunterRoot = targetByPlayer[taunter].root
					chosen = { key = taunter, position = taunterRoot.Position }
					dist = Vector3.new(
						taunterRoot.Position.X - enemy.body.Position.X,
						0,
						taunterRoot.Position.Z - enemy.body.Position.Z
					).Magnitude
				end
				if chosen then
					local playerKey = chosen.key :: Player
					assignedCounts[playerKey] = (assignedCounts[playerKey] or 0) + 1
					assignedTarget[enemy] = targetByPlayer[playerKey]
					assignedDistance[enemy] = dist
					local sectorEntry: Tactics.SectorEntry = {
						id = enemy,
						targetKey = playerKey,
						position = enemy.body.Position,
						targetPosition = chosen.position,
						jitter = enemy.sectorJitter,
					}
					if enemy.kind == "ranged" or enemy.kind == "area" then
						table.insert(rangedSectorEntries, sectorEntry)
					else
						table.insert(closeSectorEntries, sectorEntry)
					end
					if enemy.kind == "melee" then
						table.insert(meleeCandidates, {
							id = enemy,
							targetKey = playerKey,
							distance = dist,
							phase = enemy.state.phase,
						})
					end
				end
			end
		end
	end

	local meleeTokens = Tactics.assignMeleeTokens(meleeCandidates, Config.AI_MAX_MELEE_ATTACKERS)
	local drift = math.sin(t * 0.32) * 0.45
	local closeSectors = Tactics.assignSectors(closeSectorEntries, drift)
	local rangedSectors = Tactics.assignSectors(rangedSectorEntries, -drift * 0.7)

	-- Pass 2: execute each enemy's Brain + tactical movement.
	for _, enemy in ipairs(enemies) do
		if not enemy.dead then
			if debugAiMode == "frozen" then
				continue
			end
			if enemy.passive == true then
				-- Passive training dummies stay anchored in place, recovering cleanly from hitstun.
				if enemy.state.phase == "hitstun" and t >= enemy.state.endsAt then
					resetBrainPreservingPhase(enemy, t)
					enemy.staggerStacks = 0
					enemy.model:SetAttribute("DazeStacks", 0)
					syncPhase(enemy, t)
				end
				continue
			end
			local target = assignedTarget[enemy]
			local dist = assignedDistance[enemy] or math.huge
			local canAttack = true
			local sectorAngle = 0
			if target then
				if enemy.kind == "melee" then
					canAttack = meleeTokens[enemy] == true
					sectorAngle = closeSectors[enemy] or 0
				elseif enemy.kind == "ranged" then
					canAttack = Tactics.canFireStaggered(lastRangedShotAt[target.player], t, Config.AI_RANGED_STAGGER_SECONDS)
					sectorAngle = rangedSectors[enemy] or 0
				elseif enemy.kind == "area" then
					canAttack = Tactics.canFireStaggered(lastAreaLaunchAt[target.player], t, 1.35)
					sectorAngle = rangedSectors[enemy] or 0
				else
					sectorAngle = closeSectors[enemy] or 0
				end
			end
			if debugAiMode == "noAttack" then
				canAttack = false
				if enemy.state.phase == "chase" then
					enemy.state = Brain.delayCooldowns(enemy.state, t + 1)
					if
						enemy.kind == "exploder"
						or enemy.kind == "grabber"
						or enemy.kind == "area"
						or enemy.kind == "contact"
						or enemy.spec.isBoss == true
					then
						dist = math.max(dist, 999)
					end
				end
			end
			if enemy.shoveVelocity and t < enemy.shoveUntil then
				local here = enemy.body.Position
				local pushed = clampEnemyPos(here + enemy.shoveVelocity * dt, enemy.radius)
				moveEnemy(enemy, CFrame.new(pushed) * enemy.body.CFrame.Rotation)
				grid:move(enemy, pushed.X, pushed.Z)
			end
			if t < enemy.stunUntil then
				continue
			elseif enemy.model:GetAttribute("Phase") == "stunned" then
				setTelegraph(enemy, false)
				if enemy.droppedAxePos then
					enemy.state = Brain.enterAxeRetrieve(enemy.state)
				end
				syncPhase(enemy, t)
			end
			local enemyDt = if t < enemy.slowUntil then dt * enemy.slowFactor else dt
			stepEnemy(enemy, list, grabbedPositions, target, dist, canAttack, sectorAngle, enemyDt, t)
		end
	end
	for i = #enemies, 1, -1 do
		if enemies[i].dead then
			table.remove(enemies, i)
		end
	end
	stepProjectiles(list, dt, t)
	stepHazardZones(list, t)
	stepShockRings(list, t)
	table.clear(stepCtx)
end

function EnemyService.start(dependencies: {
	hurt: (Player, number, { canDodge: boolean?, canBlock: boolean?, canParry: boolean?, heavy: boolean?, origin: Vector3? }?) -> (boolean, string?),
	world: Instance,
	onKill: ((Vector3) -> ())?,
	canGrab: ((Player) -> boolean)?,
	setGrabbed: ((Player, boolean, number?, number?) -> ())?,
	warnGrab: ((Player, number) -> ())?,
	warnParry: ((Player, number) -> ())?,
	stun: ((Player, number) -> ())?,
	isPaused: (() -> boolean)?,
})
	hurt = dependencies.hurt
	onKill = dependencies.onKill
	canGrab = dependencies.canGrab
	setGrabbed = dependencies.setGrabbed
	warnGrab = dependencies.warnGrab
	warnParry = dependencies.warnParry
	stunPlayer = dependencies.stun
	isPaused = dependencies.isPaused
	worldRef = dependencies.world
	folder = Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = dependencies.world
	worldRef:SetAttribute("DebugAiMode", debugAiMode)
	syncBossHud(nil)
	RunService.Heartbeat:Connect(step)
end

-- Remote "GrabEscape": each Attack press by a trapped player advances their escape counter.
function EnemyService.onGrabEscape(player: Player)
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.grabTarget == player then
			local nextVal, freed = Brain.escapeProgress(enemy.grabProgress, 1, Config.GRAB_ESCAPE_PRESSES)
			enemy.grabProgress = nextVal
			player:SetAttribute("GrabProgress", nextVal)
			if freed then
				releaseGrab(enemy, now(), true)
			end
			return
		end
	end
end

function EnemyService.forget(player: Player)
	lastRangedShotAt[player] = nil
	lastAreaLaunchAt[player] = nil
	for _, enemy in ipairs(enemies) do
		enemy.contactHitAt[player] = nil
		enemy.mySweepHitAt[player] = nil
		if enemy.myDashHit then
			enemy.myDashHit[player] = nil
		end
		if enemy.grabTarget == player then
			releaseGrab(enemy, now(), false)
		end
	end
	for _, ring in ipairs(shockRings) do
		ring.hit[player] = nil
	end
end

export type SpawnOptions = {
	weapon: string?,
	passive: boolean?,
	maxHealth: number?,
	isDummy: boolean?,
	partySize: number?,
}

function EnemyService.spawn(kind: string, position: Vector3, diffId: string?, optionsOrPartySize: (SpawnOptions | number)?): Enemy?
	local options: SpawnOptions? = if type(optionsOrPartySize) == "table" then optionsOrPartySize else nil
	local partySize: number? = if type(optionsOrPartySize) == "number"
		then optionsOrPartySize
		elseif options then options.partySize
		else nil
	local spec = Config.ENEMY_KINDS[kind]
	if not spec then
		warn(`no enemy kind "{kind}" in Config.ENEMY_KINDS`)
		return nil
	end

	local model: Model
	local body: BasePart
	local modelName, weapon, variantSpec = pickVariant(kind, spec, options and options.weapon)
	-- Resolve attack templates, weapon variant overrides, multi-phase deltas, and difficulty/co-op
	-- multipliers once at spawn time (`EnemySpecs.resolve`).
	local effectiveSpec = EnemySpecs.resolve(kind, variantSpec, diffId, partySize)
	if options and type(options.maxHealth) == "number" and options.maxHealth > 0 then
		effectiveSpec = table.clone(effectiveSpec)
		effectiveSpec.health = options.maxHealth
	end
	local hasJoints = false
	local models = modelName and ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if template and template:IsA("Model") then
		model = template:Clone()
		local foundBody = model.PrimaryPart or model:FindFirstChild("Body")
		assert(foundBody and foundBody:IsA("BasePart"), `enemy model {modelName} must carry a Body BasePart`)
		body = foundBody
		-- Re-stamp PrimaryPart/WorldPivot and self-heal Motor6D Refs in case Rojo 7 live-sync
		-- dropped Instance Refs on `.rbxmx` imports.
		model.PrimaryPart = body
		model.WorldPivot = body.CFrame
		for _, child in ipairs(body:GetChildren()) do
			if child:IsA("Motor6D") then
				hasJoints = true
				if not child.Part0 then
					child.Part0 = body
				end
				if not child.Part1 and child.Name:sub(1, 6) == "Joint_" then
					local part = model:FindFirstChild(child.Name:sub(7))
					if part and part:IsA("BasePart") then
						child.Part1 = part
					end
				end
			end
		end
		model.Name = kind
		model:SetAttribute("Kind", kind)
		if weapon then
			model:SetAttribute("Weapon", weapon)
		end
		if kind == "contact" then
			local contactAtk = EnemySpecs.findAttack(effectiveSpec, "contactSurge")
			model:SetAttribute("ContactRadius", (contactAtk and contactAtk.radius) or 5.5)
		end
		local spawnCFrame = CFrame.new(position.X, spec.size.Y / 2, position.Z)
		if hasJoints then
			body.CFrame = spawnCFrame
		else
			model:PivotTo(spawnCFrame)
		end
	else
		modelName = nil
		model = Instance.new("Model")
		model.Name = kind
		model:SetAttribute("Kind", kind)

		local part = Instance.new("Part")
		part.Name = "Body"
		part.Anchored = true
		-- Players pass through enemies rather than being shoved by a part the server teleports
		-- every frame. Hits are judged by distance, so nothing needs the collision.
		part.CanCollide = false
		part.CanTouch = false
		part.Size = spec.size
		part.Color = spec.color
		part.Material = Enum.Material.SmoothPlastic
		if kind == "exploder" then
			part.Shape = Enum.PartType.Ball
		end
		part.Position = Vector3.new(position.X, spec.size.Y / 2, position.Z)
		part.Parent = model
		model.PrimaryPart = part
		model.WorldPivot = part.CFrame
		body = part
	end

	local visuals: { PartVisual } = {}
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(visuals, {
				part = desc,
				color = desc.Color,
				material = desc.Material,
			})
		end
	end

	local orbitSign = nextOrbitSign
	nextOrbitSign = -nextOrbitSign

	local spawnNow = now()
	local enemy: Enemy = {
		kind = kind,
		modelName = modelName,
		weapon = weapon,
		hasJoints = hasJoints,
		spec = effectiveSpec,
		model = model,
		body = body,
		visuals = visuals,
		flashToken = 0,
		fill = healthBar(body, effectiveSpec.size.Y),
		radius = math.max(effectiveSpec.size.X, effectiveSpec.size.Z) / 2,
		health = effectiveSpec.health,
		state = Brain.initial(spawnNow, effectiveSpec.phases[1]),
		dead = false,
		grabTarget = nil,
		grabProgress = 0,
		nextGrabDamageAt = 0,
		wanderHeading = randomHeading(),
		wanderUntil = spawnNow + Config.ENEMY_WANDER_INTERVAL * math.random(),
		orbitSign = orbitSign,
		orbitFlipAt = spawnNow + Config.AI_SHIFT_MIN_SECONDS + math.random() * (Config.AI_SHIFT_MAX_SECONDS - Config.AI_SHIFT_MIN_SECONDS),
		sectorJitter = math.random() * 0.6 - 0.3,
		radiusBias = math.random() * 5 - 2.5,
		lungeDirection = nil,
		burstLeft = 0,
		nextBurstAt = 0,
		aimAtTargetUntil = 0,
		beamDirection = nil,
		beamLocked = false,
		evadeOrigin = nil,
		evadeTarget = nil,
		evadeStartedAt = 0,
		evadeDuration = 0,
		phantomOrigin = nil,
		phantomTarget = nil,
		phantomStartedAt = 0,
		phantomDuration = 0,
		phantomStepIndex = 0,
		bossConeDir = nil,
		bossLeapOrigin = nil,
		bossLeapTarget = nil,
		bossLeapStartedAt = 0,
		bossLeapDuration = 0,
		axeInFlight = false,
		droppedAxePart = nil,
		droppedAxePos = nil,
		rushDirection = nil,
		rushHit = nil,
		tauntedBy = nil,
		tauntUntil = 0,
		shoveVelocity = nil,
		shoveUntil = 0,
		slowFactor = 1,
		slowUntil = 0,
		stunUntil = 0,
		staggerStacks = 0,
		dazeUntil = 0,
		hitCount = 0,
		knockbackDir = nil,
		knockbackSpeed = 0,
		knockbackEndsAt = 0,
		contactHitAt = {},
		myDashDir = nil,
		myDashHit = nil,
		mySweepBaseDir = nil,
		mySweepSign = 1,
		mySweepStartedAt = 0,
		mySweepDuration = 1.15,
		mySweepHitAt = {},
		gonGravityPos = nil,
		gonGravityRing = nil,
		gonGravityCore = nil,
		gonGravityNextPullAt = 0,
		passive = options ~= nil and options.passive == true,
	}
	model:SetAttribute("Health", effectiveSpec.health)
	model:SetAttribute("MaxHealth", effectiveSpec.health)
	model:SetAttribute("DazeStacks", 0)
	if options and options.isDummy then
		model:SetAttribute("DebugDummy", true)
	end
	syncPhase(enemy, spawnNow)
	model.Parent = folder
	table.insert(enemies, enemy)
	if worldRef then
		worldRef:SetAttribute("EnemiesLeft", EnemyService.count())
	end
	grid:insert(enemy, body.Position.X, body.Position.Z)
	if enemy.radius > maxEnemyRadius then
		maxEnemyRadius = enemy.radius
	end
	if effectiveSpec.isBoss == true then
		syncBossHud(enemy)
	end
	return enemy
end

-- Tank taunt: this enemy targets `player` until `untilAt` (server time).
function EnemyService.taunt(enemy: Enemy, player: Player, untilAt: number)
	if not enemy.dead then
		enemy.tauntedBy = player
		enemy.tauntUntil = untilAt
	end
end

export type ShoveSpec = {
	direction: Vector3,
	distance: number,
	seconds: number,
	slowFactor: number?,
	slowUntil: number?,
}

-- Support shockwave: push `distance` studs along `direction` over `seconds`, then run at
-- `slowFactor` of real time until `slowUntil`.
function EnemyService.shove(enemy: Enemy, spec: ShoveSpec)
	if enemy.dead or spec.seconds <= 0 then
		return
	end
	local t = now()
	enemy.shoveVelocity = spec.direction * (spec.distance / spec.seconds)
	enemy.shoveUntil = t + spec.seconds
	enemy.slowFactor = spec.slowFactor or 1
	enemy.slowUntil = spec.slowUntil or 0
end

-- Hard-stuns an enemy for `duration` seconds: interrupts windups, abilities, beams, fuses, and
-- even active grabs (freeing a held teammate), and flags `StunnedUntil` for visuals and DPS passive.
function EnemyService.stun(enemy: Enemy, duration: number)
	if enemy.dead or duration <= 0 then
		return
	end
	if enemy.spec.isBoss == true then
		duration *= 0.5
	end
	local t = now()
	if enemy.grabTarget then
		releaseGrab(enemy, t, true)
	end
	clearActionState(enemy, CLEAR_STUN_OPTS)
	resetBrainPreservingPhase(enemy, t)
	local baseY = enemy.spec.size.Y / 2
	local pos = enemy.body.Position
	if math.abs(pos.Y - baseY) > 0.05 then
		local snapped = Vector3.new(pos.X, baseY, pos.Z)
		moveEnemy(enemy, CFrame.new(snapped) * enemy.body.CFrame.Rotation)
		grid:move(enemy, snapped.X, snapped.Z)
	end
	local untilAt = math.max(enemy.stunUntil, t + duration)
	enemy.stunUntil = untilAt
	enemy.model:SetAttribute("StunnedUntil", untilAt)
	enemy.model:SetAttribute("Phase", "stunned")
	enemy.model:SetAttribute("PhaseStartedAt", t)
	enemy.model:SetAttribute("PhaseDuration", untilAt - t)
	enemy.model:SetAttribute("AttackId", nil)
	enemy.model:SetAttribute("AttackPose", nil)
	setTelegraph(enemy, true, Color3.fromRGB(255, 225, 75))
end

function EnemyService.list(): { Enemy }
	return enemies
end

function EnemyService.count(): number
	local living = 0
	for _, enemy in ipairs(enemies) do
		if not enemy.dead then
			living += 1
		end
	end
	return living
end

function EnemyService.damage(enemy: Enemy, amount: number, hitInfo: HitInfo?)
	if enemy.dead or enemy.state.phase == "bossPhaseShift" then
		return
	end
	enemy.health -= amount
	if enemy.model:GetAttribute("DebugDummy") == true and enemy.health <= 100 then
		enemy.health = enemy.spec.health
	end
	enemy.model:SetAttribute("Health", math.max(enemy.health, 0))
	enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
	if enemy.spec.isBoss == true then
		syncBossHud(enemy)
	end
	if enemy.health <= 0 then
		kill(enemy)
		return
	end
	local t = now()
	-- Multi-phase boss transition (invulnerable shift beat when HP crosses the next phase threshold).
	if tryTriggerPhaseShift(enemy, t) then
		syncBossHud(enemy)
	end
	-- Teammates attacking a grabber contribute toward breaking the trapped player free even if
	-- the trapped player is not pressing the escape button (plans/gdd/content.md).
	if enemy.grabTarget then
		local nextVal, freed =
			Brain.escapeProgress(enemy.grabProgress, Config.GRAB_ALLY_HIT_PROGRESS, Config.GRAB_ESCAPE_PRESSES)
		enemy.grabProgress = nextVal
		enemy.grabTarget:SetAttribute("GrabProgress", nextVal)
		if freed then
			releaseGrab(enemy, t, true)
		end
	elseif t >= enemy.stunUntil and enemy.spec.isBoss ~= true then
		-- Skipped while hard-stunned: the stun already holds the enemy, and writing `hitstun` over
		-- its "stunned" Phase would keep the stun's exit (telegraph off, axe retrieve) from running.
		-- Bosses have super armour against flinches, or any combo would chain-lock the only boss.
		-- Apply DMC-style hitstun & progressive suppression so every hit disrupts enemy actions
		-- and slows movement while nudging them slightly back inside melee sweet-spot range.
		local tier = if hitInfo and hitInfo.tier then hitInfo.tier else "light"
		local baseStun = if tier == "heavy"
			then Config.ENEMY_HITSTUN_HEAVY
			elseif tier == "medium" then Config.ENEMY_HITSTUN_MEDIUM
			else Config.ENEMY_HITSTUN_LIGHT
		local knockbackDist = if tier == "heavy"
			then Config.ENEMY_KNOCKBACK_HEAVY
			elseif tier == "medium" then Config.ENEMY_KNOCKBACK_MEDIUM
			else Config.ENEMY_KNOCKBACK_LIGHT

		local currentStacks = if t < enemy.dazeUntil or enemy.state.phase == "hitstun" then enemy.staggerStacks else 0
		local nextStacks = math.min(currentStacks + 1, Config.ENEMY_HITSTUN_MAX_STACKS)
		local stunDuration = baseStun + (nextStacks - 1) * Config.ENEMY_HITSTUN_STACK_BONUS
		local nextState, stunned = Brain.applyHitstun(enemy.spec, enemy.state, stunDuration, t, Config.ENEMY_HIT_ACTION_DELAY)
		if stunned then
			enemy.staggerStacks = nextStacks
			enemy.hitCount += 1
			enemy.state = nextState
			enemy.dazeUntil = math.max(enemy.dazeUntil, nextState.endsAt + Config.ENEMY_DAZE_SECONDS)
			if nextState.phase == "hitstun" then
				clearActionState(enemy, CLEAR_HITSTUN_OPTS)
			end
			enemy.model:SetAttribute("HitCount", enemy.hitCount)
			enemy.model:SetAttribute("DazeStacks", enemy.staggerStacks)
			syncPhase(enemy, t)

			if hitInfo and hitInfo.sourcePos and knockbackDist > 0 then
				local away = Vector3.new(
					enemy.body.Position.X - hitInfo.sourcePos.X,
					0,
					enemy.body.Position.Z - hitInfo.sourcePos.Z
				)
				if away.Magnitude > 1e-3 then
					enemy.knockbackDir = away.Unit
					enemy.knockbackSpeed = knockbackDist / math.max(Config.ENEMY_KNOCKBACK_DURATION, 0.04)
					enemy.knockbackEndsAt = t + Config.ENEMY_KNOCKBACK_DURATION
				end
			end
		end
	end
	-- A flash on every hit: the feedback that a swing connected, which a hack&slash lives on.
	-- Token-gated so rapid combo hits always restore every part's authored color cleanly.
	enemy.flashToken += 1
	local token = enemy.flashToken
	for _, entry in ipairs(enemy.visuals) do
		entry.part.Color = HIT_COLOR
	end
	task.delay(FLASH_SECONDS, function()
		if not enemy.dead and enemy.flashToken == token then
			for _, entry in ipairs(enemy.visuals) do
				entry.part.Color = entry.color
			end
		end
	end)
end

-- Everything off the board at once: the room resetting after everybody died.
function EnemyService.clear()
	local t = now()
	for _, enemy in ipairs(enemies) do
		enemy.dead = true
		clearDroppedAxe(enemy)
		clearBossEffects(enemy)
		releaseGrab(enemy, t, false)
		enemy.model:Destroy()
	end
	table.clear(enemies)
	table.clear(lastRangedShotAt)
	table.clear(lastAreaLaunchAt)
	table.clear(stepCtx)
	grid:clear()
	maxEnemyRadius = 0
	for _, zone in ipairs(hazardZones) do
		destroyHazardZone(zone)
	end
	table.clear(hazardZones)
	for _, ring in ipairs(shockRings) do
		if ring.part.Parent then
			ring.part:Destroy()
		end
	end
	table.clear(shockRings)
	for _, shot in ipairs(projectiles) do
		if shot.model then
			shot.model:Destroy()
		else
			shot.part:Destroy()
		end
	end
	table.clear(projectiles)
	syncBossHud(nil)
end

--=============================================================================
-- Admin debug hooks (called only through DebugService)
--=============================================================================

function EnemyService.debugSetAiMode(mode: "normal" | "noAttack" | "frozen"): (boolean, string?)
	debugAiMode = mode
	if worldRef then
		worldRef:SetAttribute("DebugAiMode", debugAiMode)
	end
	return true, `AI mode -> {mode}`
end

function EnemyService.debugKillAll(): (boolean, string?)
	local count = EnemyService.count()
	EnemyService.clear()
	if worldRef then
		worldRef:SetAttribute("EnemiesLeft", 0)
	end
	return true, `Cleared {count} enemies`
end

function EnemyService.debugSetBossHpPercent(percent: number): (boolean, string?)
	local clamped = math.clamp(percent, 0.01, 1)
	local t = now()
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.spec.isBoss == true then
			enemy.health = math.max(1, math.floor(enemy.spec.health * clamped + 0.5))
			enemy.model:SetAttribute("Health", enemy.health)
			enemy.fill.Size = UDim2.fromScale(math.clamp(enemy.health / enemy.spec.health, 0, 1), 1)
			tryTriggerPhaseShift(enemy, t)
			syncBossHud(enemy)
			return true, `Boss HP -> {math.floor(clamped * 100 + 0.5)}% ({enemy.health}/{enemy.spec.health})`
		end
	end
	return false, "no active boss"
end

function EnemyService.debugSpawnDummy(position: Vector3): (boolean, string?)
	local clamped = Waves.clamp(position, Config.ROOM_SIZE, WALL_MARGIN + 2)
	local safePos = Waves.avoidObstacles(clamped, 3.5, activeObstacles())
	local dummy = EnemyService.spawn("melee", safePos, "normal", {
		weapon = "sword",
		passive = true,
		maxHealth = Config.DEBUG_DUMMY_HEALTH,
		isDummy = true,
	})
	if not dummy then
		return false, "failed to spawn dummy"
	end
	return true, "Spawned passive training dummy"
end

local DEBUG_MOVE_ALIASES: { [string]: string } = {
	cone = "bossCone",
	leap = "bossLeap",
	nova = "bossNova",
}

function EnemyService.debugForceSpecial(nearPos: Vector3, moveName: string?): (boolean, string?)
	local targetEnemy: Enemy? = nil
	local bestDist = math.huge
	local wantMove = moveName ~= nil and moveName ~= ""
	local resolvedMoveId = if wantMove and moveName then (DEBUG_MOVE_ALIASES[moveName] or moveName) else nil
	for _, enemy in ipairs(enemies) do
		if not enemy.dead and enemy.passive ~= true then
			if wantMove and resolvedMoveId then
				if activePhaseSpec(enemy).attacksById[resolvedMoveId] == nil then
					continue
				end
			end
			local d = (enemy.body.Position - nearPos).Magnitude
			if d < bestDist then
				bestDist = d
				targetEnemy = enemy
			end
		end
	end
	if not targetEnemy then
		return false, if wantMove then `no active enemy with move "{moveName}"` else "no live enemy"
	end

	local t = now()
	local st = targetEnemy.state
	local cds = table.clone(st.cooldowns)
	for _, atk in ipairs(activePhaseSpec(targetEnemy).attacks) do
		cds[atk.id] = if resolvedMoveId and atk.id ~= resolvedMoveId then t + 10 else 0
	end
	st.cooldowns = cds

	if st.phase == "recover" or st.phase == "hitstun" then
		st.phase = "chase"
		st.stage = "chase"
		st.activeAttackId = nil
		st.endsAt = 0
		syncPhase(targetEnemy, t)
	end
	local label = targetEnemy.weapon or targetEnemy.kind
	return true, if wantMove then `Queued {label} "{moveName}"` else `Reset specials on {label}`
end

return EnemyService
