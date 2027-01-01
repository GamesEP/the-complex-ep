--!strict
--[[
	Putting an enemy on the board: choosing its weapon variant, resolving its spec once
	(`EnemySpecs.resolve`), cloning its `.rbxmx` model (or a plain part when it has none), and the
	fresh enemy record every other submodule steps. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local BarColors = require(Shared.core.BarColors)
local Config = require(Shared.core.Config)
local Brain = require(Shared.features.enemies.Brain)
local DifficultyScaling = require(Shared.features.enemies.DifficultyScaling)
local Elites = require(Shared.features.enemies.Elites)
local EnemySpecs = require(Shared.features.enemies.EnemySpecs)
local Boss = require(script.Parent.Boss)
local Common = require(script.Parent.Common)
local Elite = require(script.Parent.Elite)
local Types = require(script.Parent.Types)

type Enemy = Types.Enemy
type PartVisual = Types.PartVisual

export type SpawnOptions = {
	weapon: string?,
	passive: boolean?,
	maxHealth: number?,
	isDummy: boolean?,
	partySize: number?,
	-- Elite affix id (`Config.ELITE_AFFIXES`); WaveDirector decides which spawns get one.
	elite: string?,
}

local Spawn = {}

local SECTOR_JITTER_SPAN = Config.AI_SECTOR_JITTER_SPAN
local RADIUS_BIAS_SPAN = Config.AI_RADIUS_BIAS_SPAN
-- A boss sweep's duration before its first `mySweepStart` sets the real one.
local DEFAULT_SWEEP_DURATION = 1.15

local ctx: Types.Context = nil :: any
local enemies: { Enemy } = nil :: any
local grid: typeof(ctx.grid) = nil :: any
-- Round-robin cursor per kind for unweighted variants, and the orbit side the next spawn takes:
-- alternating, so a wave splits between both flanks. Neither is reset between runs.
local variantCursor: { [string]: number } = {}
local nextOrbitSign = 1

function Spawn.init(context: Types.Context)
	ctx = context
	enemies = context.enemies
	grid = context.grid
end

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

-- The client's `EnemyMarkers` outlines it.
local function healthBar(body: BasePart, height: number): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "Health"
	gui.Size = UDim2.fromScale(4, 0.45)
	gui.StudsOffset = Vector3.new(0, height / 2 + 1.5, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = body

	local back = Instance.new("Frame")
	back.Name = "HealthBack"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = BarColors.TRACK
	back.BorderSizePixel = 0
	back.Parent = gui

	local fill = Instance.new("Frame")
	fill.Name = "HealthFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = BarColors.ENEMY
	fill.BorderSizePixel = 0
	fill.Parent = back

	gui.Parent = body
	return fill
end

-- Clones the kind's rigged `.rbxmx` model and stands it at `position`.
local function buildFromTemplate(
	template: Model,
	modelName: string?,
	kind: string,
	weapon: string?,
	spec: any,
	effectiveSpec: EnemySpecs.ResolvedEnemySpec,
	position: Vector3
): (Model, BasePart, boolean)
	local hasJoints = false
	local model = template:Clone()
	local foundBody = model.PrimaryPart or model:FindFirstChild("Body")
	assert(foundBody and foundBody:IsA("BasePart"), `enemy model {modelName} must carry a Body BasePart`)
	local body = foundBody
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
	model:SetAttribute(Attr.Enemy.Kind, kind)
	if weapon then
		model:SetAttribute(Attr.Enemy.Weapon, weapon)
	end
	if kind == "contact" then
		local contactAtk = EnemySpecs.findAttack(effectiveSpec, "contactSurge")
		model:SetAttribute(Attr.Enemy.ContactRadius, (contactAtk and contactAtk.radius) or 5.5)
	end
	local spawnCFrame = CFrame.new(position.X, spec.size.Y / 2 + (spec.hoverHeight or 0), position.Z)
	if hasJoints then
		body.CFrame = spawnCFrame
	else
		model:PivotTo(spawnCFrame)
	end
	return model, body, hasJoints
end

-- A kind with no model: one plain part in its spec's size and colour.
local function buildPlain(kind: string, spec: any, position: Vector3): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = kind
	model:SetAttribute(Attr.Enemy.Kind, kind)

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
	part.Position = Vector3.new(position.X, spec.size.Y / 2 + (spec.hoverHeight or 0), position.Z)
	part.Parent = model
	model.PrimaryPart = part
	model.WorldPivot = part.CFrame
	return model, part
end

local function newEnemy(
	kind: string,
	modelName: string?,
	weapon: string?,
	hasJoints: boolean,
	effectiveSpec: EnemySpecs.ResolvedEnemySpec,
	model: Model,
	body: BasePart,
	visuals: { PartVisual },
	orbitSign: number,
	spawnNow: number,
	options: SpawnOptions?
): Enemy
	return {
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
		wanderHeading = Common.randomHeading(),
		wanderUntil = spawnNow + Config.ENEMY_WANDER_INTERVAL * math.random(),
		orbitSign = orbitSign,
		orbitFlipAt = spawnNow
			+ Config.AI_SHIFT_MIN_SECONDS
			+ math.random() * (Config.AI_SHIFT_MAX_SECONDS - Config.AI_SHIFT_MIN_SECONDS),
		sectorJitter = math.random() * SECTOR_JITTER_SPAN - SECTOR_JITTER_SPAN / 2,
		radiusBias = math.random() * RADIUS_BIAS_SPAN - RADIUS_BIAS_SPAN / 2,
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
		axeRetrieveStartedAt = nil,
		rushDirection = nil,
		rushHit = nil,
		tauntedBy = nil,
		tauntUntil = 0,
		shoveVelocity = nil,
		shoveUntil = 0,
		slowFactor = 1,
		slowUntil = 0,
		zoneSlowFactor = 1,
		zoneSlowUntil = 0,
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
		mySweepDuration = DEFAULT_SWEEP_DURATION,
		mySweepHitAt = {},
		gonGravityPos = nil,
		gonGravityRing = nil,
		gonGravityCore = nil,
		gonGravityNextPullAt = 0,
		shieldHp = 0,
		buffedUntil = 0,
		hasteFactor = 1,
		diveOrigin = nil,
		diveTarget = nil,
		diveStartedAt = 0,
		diveDuration = 0,
		vanishReadyAt = 0,
		reliquaryBroken = false,
		chainDetonated = false,
		frostDamageRecent = 0,
		frostDamageWindowEndsAt = 0,
		frostNovaReadyAt = 0,
		boneShieldHp = 0,
		petrifiedUntil = 0,
		petrifyUsed = false,
		smokeCloakUntil = 0,
		overheatUntil = 0,
		overheatNextTickAt = 0,
		rifleShotCount = 0,
		unarmedPunchReadyAt = 0,
		summoner = nil,
		passive = options ~= nil and options.passive == true,
		elite = nil,
		armor = 0,
		armorMax = 0,
		armorLastHitAt = 0,
		armorFill = nil,
		finishable = false,
		targetUserId = 0,
		poisonDps = 0,
		poisonUntil = 0,
		poisonNextTickAt = 0,
		poisonBy = nil,
	}
end

function Spawn.spawn(
	kind: string,
	position: Vector3,
	diffId: string?,
	optionsOrPartySize: (SpawnOptions | number)?
): Enemy?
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
	local eliteAffix = options and options.elite
	if eliteAffix and Config.ELITE_AFFIXES[eliteAffix] and Elites.isEligible(kind) then
		effectiveSpec = Elites.applyAffix(effectiveSpec, eliteAffix) :: EnemySpecs.ResolvedEnemySpec
	else
		eliteAffix = nil
	end
	-- Here and not in the caller, so summoned enemies walk faster too.
	local getModifiers = ctx.getModifiers
	if getModifiers then
		effectiveSpec = DifficultyScaling.scaleMovement(effectiveSpec, getModifiers().moveMult) :: any
	end
	local hasJoints = false
	local models = modelName and ReplicatedStorage:FindFirstChild("Models")
	local template = models and models:FindFirstChild(modelName)
	if template and template:IsA("Model") then
		model, body, hasJoints = buildFromTemplate(template, modelName, kind, weapon, spec, effectiveSpec, position)
	else
		modelName = nil
		model, body = buildPlain(kind, spec, position)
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

	local spawnNow = Common.now()
	local enemy =
		newEnemy(kind, modelName, weapon, hasJoints, effectiveSpec, model, body, visuals, orbitSign, spawnNow, options)
	model:SetAttribute(Attr.Enemy.Health, effectiveSpec.health)
	model:SetAttribute(Attr.Enemy.MaxHealth, effectiveSpec.health)
	model:SetAttribute(Attr.Enemy.DazeStacks, 0)
	if options and options.isDummy then
		model:SetAttribute(Attr.Enemy.DebugDummy, true)
	end
	Common.syncPhase(enemy, spawnNow)
	model.Parent = ctx.folder
	table.insert(enemies, enemy)
	if eliteAffix then
		Elite.stamp(enemy, eliteAffix, spawnNow)
	end
	local worldRef = ctx.worldRef
	if worldRef then
		worldRef:SetAttribute(Attr.World.EnemiesLeft, ctx.api.count())
	end
	grid:insert(enemy, body.Position.X, body.Position.Z)
	if enemy.radius > ctx.maxEnemyRadius then
		ctx.maxEnemyRadius = enemy.radius
	end
	if effectiveSpec.isBoss == true then
		Boss.syncBossHud(enemy)
	end
	return enemy
end

return Spawn
