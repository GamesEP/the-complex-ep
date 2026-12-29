--!strict
--[[
	The types every part of EnemyService shares: the enemy record, the things it puts on the board
	(shots, hazard zones, shock rings), the per-step context, and the context table `init.luau`
	owns and hands to each submodule's `init`. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Brain = require(Shared.features.enemies.Brain)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local SpatialGrid = require(Shared.features.enemies.SpatialGrid)

export type PartVisual = {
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
	-- Rugido (taunt): the player this enemy must target until `tauntUntil` (server time).
	tauntedBy: Player?,
	tauntUntil: number,
	-- Repulsión (shockwave): a short push (velocity until `shoveUntil`) and a slow (its whole step runs
	-- at `slowFactor` of real time until `slowUntil`).
	shoveVelocity: Vector3?,
	shoveUntil: number,
	slowFactor: number,
	slowUntil: number,
	-- The slow of the zone it stands in (Sello de Escarcha), refreshed while it stays.
	zoneSlowFactor: number,
	zoneSlowUntil: number,
	-- Hard stun (Rugido, Repulsión, a parry): enemy cannot move, attack, or fuse.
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
	axeRetrieveStartedAt: number?,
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
	-- Predicador de Reliquias shield & haste buff state:
	shieldHp: number,
	buffedUntil: number,
	hasteFactor: number,
	-- Centinela Gárgola parabolic dive-bomb state:
	diveOrigin: Vector3?,
	diveTarget: Vector3?,
	diveStartedAt: number,
	diveDuration: number,
	-- Inquisidor Sombrío reactive escape vanish cooldown:
	vanishReadyAt: number,
	-- Expanded specialist & upgraded passive state:
	reliquaryBroken: boolean,
	chainDetonated: boolean,
	frostDamageRecent: number,
	frostDamageWindowEndsAt: number,
	-- Apart from the Brain's cooldown, which every flinch pushes back.
	frostNovaReadyAt: number,
	boneShieldHp: number,
	petrifiedUntil: number,
	petrifyUsed: boolean,
	smokeCloakUntil: number,
	overheatUntil: number,
	overheatNextTickAt: number,
	rifleShotCount: number,
	unarmedPunchReadyAt: number,
	summoner: Enemy?,
	passive: boolean?,
	-- Elite affix id, nil for a regular enemy (plans/gdd/systems.md "Élites"). The armour fields
	-- are owned by `Elite.luau`; `armorFill` is the bar above the health bar.
	elite: string?,
	armor: number,
	armorMax: number,
	armorLastHitAt: number,
	armorFill: Frame?,
	-- Last published Golpe de Gracia eligibility (`Finisher.luau`).
	finishable: boolean,
	-- Last published `TargetUserId` (CD-03).
	targetUserId: number,
	-- Poison (CD-09): damage per second, until when, the next tick, and whose it is.
	poisonDps: number,
	poisonUntil: number,
	poisonNextTickAt: number,
	poisonBy: Player?,
}

export type ShockRing = {
	origin: Vector3,
	startedAt: number,
	duration: number,
	maxRadius: number,
	height: number,
	damage: number,
	hit: { [Player]: boolean },
	part: Part,
	attackerKind: string?,
}

export type HitInfo = {
	tier: ("light" | "medium" | "heavy")?,
	sourcePos: Vector3?,
	-- Damage over time (CD-09 poison): takes health, never staggers and never touches armour.
	noStagger: boolean?,
	-- Execution true damage (CD-07 Golpe de Gracia): bypasses shields and directional DR.
	trueDamage: boolean?,
	-- The attacker's bonus against elite armour; health damage ignores it.
	armorMult: number?,
	-- Who damage over time belongs to: it lands long after the hit, when nobody is attacking.
	by: Player?,
}

export type HazardZone = {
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
	armorShred: number?,
	armorShredDuration: number?,
	damagesEnemies: boolean?,
	attackerKind: string?,
	shellOrigin: Vector3,
	partOuter: Part,
	partShell: Part?,
}

export type Projectile = {
	part: BasePart,
	model: Model?,
	position: Vector3,
	velocity: Vector3,
	expiresAt: number,
	damage: number,
	reflected: boolean,
	-- Set by the parry that reflected it: that player's bonus against elite armour.
	armorMult: number?,
	isTracer: boolean,
	isAxe: boolean?,
	isChainHook: boolean?,
	isMarkerBolt: boolean?,
	isCrossSlash: boolean?,
	homingTurnRate: number?,
	chainStun: number?,
	chainPullFraction: number?,
	originPos: Vector3?,
	maxDistance: number?,
	spinAngle: number?,
	canParry: boolean,
	shooter: Enemy?,
	-- Height the shot levels out at once it has sunk from a raised muzzle (see `Projectiles.fire`).
	laneY: number?,
	-- Where the shot would have spawned before it left from the muzzle: the first step sweeps the
	-- lane from here to the barrel, so spawning ahead of the body spares nobody standing beside it.
	pointBlankFrom: Vector3?,
}

export type TargetEntry = {
	player: Player,
	root: BasePart,
}

export type ShockRingSpec = {
	origin: Vector3,
	maxRadius: number,
	duration: number,
	height: number,
	damage: number,
	color: Color3,
	t: number,
	-- The kind it is put down to (`Context.attackerKind`).
	attackerKind: string,
}

export type ClearActionOpts = {
	clearBoss: boolean?,
	clearRush: boolean?,
	clearPhantom: boolean?,
	clearTelegraph: boolean?,
}

export type StepContext = {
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

export type HurtOptions = {
	canDodge: boolean?,
	canBlock: boolean?,
	canParry: boolean?,
	heavy: boolean?,
	origin: Vector3?,
	guardBreakMultiplier: number?,
}

export type HurtFn = (Player, number, HurtOptions?) -> (boolean, string?)

-- The public functions submodules call back into, late-bound through `ctx.api` exactly as the
-- single-file module called `EnemyService.damage` — so a submodule never requires `init`.
export type Api = {
	damage: (Enemy, number, HitInfo?) -> (),
	stun: (Enemy, number) -> (),
	count: () -> number,
	clear: () -> (),
	spawn: (string, Vector3, string?, any) -> Enemy?,
}

-- The state more than one submodule touches, owned by `init.luau`. Tables are created once and
-- only ever cleared, never replaced, so a submodule may cache them as locals in its `init`;
-- the dependencies, `folder`, `worldRef`, `maxEnemyRadius` and `debugAiMode` change and are
-- read through `ctx` at call time.
export type Context = {
	api: Api,
	-- Dependencies handed to `start`.
	hurt: HurtFn,
	-- `by` is only who a poison tick belongs to; a direct hit's attacker is combat's to know.
	onKill: ((position: Vector3, kill: { kind: string, summoned: boolean, isBoss: boolean, by: Player? }) -> ())?,
	-- Health an enemy really lost to a hit, before the kill it may cause is reported.
	onDamaged: ((lost: number, isBoss: boolean, by: Player?) -> ())?,
	canGrab: ((Player) -> boolean)?,
	setGrabbed: ((Player, boolean, number?, number?) -> ())?,
	warnGrab: ((Player, number) -> ())?,
	warnParry: ((Player, number) -> ())?,
	stunPlayer: ((Player, number) -> ())?,
	applyFrost: ((Player, number, number) -> ())?,
	applySlow: ((Player, number, number) -> ())?,
	applyArmorShred: ((Player, number, number) -> ())?,
	applyIceSlip: ((Player, number) -> ())?,
	applySmokeBlind: ((Player, number) -> ())?,
	-- Combat's swing cone (`Melee.inArc`), injected rather than required by path (CLAUDE.md), so a
	-- boss's heavy arc covers exactly what a player's swing of the same shape would.
	inArc: (Vector3, Vector3, Vector3, number, number) -> boolean,
	-- Pure ranged-weapon fire cue selector (`CombatAudio.rangedFireCue`), injected at start.
	rangedFireCue: ((string?, string?) -> string)?,
	-- RunDirector's pause (hub, the pre-run and end-of-run screens, a wipe-revive offer): the whole
	-- board waits while it is true.
	isPaused: (() -> boolean)?,
	-- What the run's protocols change in every enemy that spawns.
	getModifiers: (() -> { moveMult: number })?,
	folder: Folder,
	worldRef: Instance?,
	-- The board.
	enemies: { Enemy },
	projectiles: { Projectile },
	hazardZones: { HazardZone },
	shockRings: { ShockRing },
	lastRangedShotAt: { [Player]: number },
	lastAreaLaunchAt: { [Player]: number },
	grid: SpatialGrid.Grid<Enemy>,
	maxEnemyRadius: number,
	debugAiMode: "normal" | "noAttack" | "frozen",
	-- The kind of the enemy being stepped, or whose shot, zone, ring or blast is. Set by whoever is about
	-- to call `hurt`, so that what it causes can be put down to somebody (`EnemyService.attackerKind`).
	attackerKind: string?,
}

return {}
