--!strict
--[[
	One-shot enemy effects: each is spawned by a server `EnemyAnim` event (or by a telegraph),
	using pooled textured prefabs (`GroundAoE`, `BeamVfx`, `ImpactVfx`) layered with `Vfx`
	primitives (`pillar`, `lightning`, `tether`, `debris`, `ring`, `burst`, `flash`). Ballistic
	sparks and droplets are advanced per frame by `stepBallistics`.

	Every part goes in the corpse folder, outside `World.Enemies`, so target-locking never latches
	onto an effect. See docs/combat.md.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GothicRig = require(Shared.features.enemies.GothicRig)

local Client = script:FindFirstAncestor("Client")
local BeamVfx = require(Client.core.BeamVfx)
local GroundAoE = require(Client.core.GroundAoE)
local ImpactVfx = require(Client.core.ImpactVfx)
local Vfx = require(Client.core.Vfx)

local Types = require(script.Parent.Types)

type Rig = Types.Rig

local EnemyVfx = {}

local QUAD = Enum.EasingStyle.Quad
local QUART = Enum.EasingStyle.Quart
local OUT = Enum.EasingDirection.Out
local IN = Enum.EasingDirection.In

local STEP_GHOST = table.freeze({
	SKIP_TRANSPARENCY = 0.95,
	ALPHA = 0.42,
	DURATION = 0.32,
	LIFETIME = 0.36,
})

local SLAM = table.freeze({
	FLOOR_Y = 0.28,
	CHUNK_COUNT = 10,
	CHUNK_EMBER_COLOR = Color3.fromRGB(255, 165, 55),
	CHUNK_STONE_COLOR = Color3.fromRGB(78, 82, 92),
	CHUNK_START_MIN = 2.0,
	CHUNK_START_SPREAD = 1.5,
	CHUNK_REACH_MIN = 0.55,
	CHUNK_REACH_SPREAD = 0.42,
	CHUNK_PEAK_MIN = 2.4,
	CHUNK_PEAK_SPREAD = 2.2,
	CHUNK_PEAK_SHARE = 0.6,
	CHUNK_SIZE_MIN = 0.65,
	CHUNK_SIZE_SPREAD = 0.65,
	CHUNK_START_Y = 0.4,
	CHUNK_END_Y = 0.25,
	CHUNK_RISE_SECONDS = 0.22,
	CHUNK_RISE_TWEEN = TweenInfo.new(0.22, QUAD, OUT),
	CHUNK_FALL_TWEEN = TweenInfo.new(0.28, QUAD, IN),
	CHUNK_LIFETIME = 0.54,
})

local BALLISTIC_MIN_DURATION = 0.05
local BALLISTIC_FLOOR_Y = 0.22
local BALLISTIC_BOUNCE_XZ = 0.45
local BALLISTIC_BOUNCE_Y = 0.28
local BALLISTIC_STRETCH_MIN_SPEED = 1
local BALLISTIC_STRETCH_SHRINK_XY = 0.4
local BALLISTIC_STRETCH_SHRINK_Z = 0.35
local BALLISTIC_SHRINK = 0.5
local BALLISTIC_ALPHA = 0.08

local getCorpseFolder: () -> Folder = nil :: any
local makeVfxPart: Types.MakeVfxPart = nil :: any
local ballistics: { Types.BallisticChunk } = nil :: any

function EnemyVfx.init(context: Types.Context)
	getCorpseFolder = context.getCorpseFolder
	makeVfxPart = context.makeVfxPart
	ballistics = context.ballistics
end

-- Weapon-tailored Cazador muzzle flash at the barrel tip.
function EnemyVfx.spawnMuzzleFlash(rig: Rig)
	local look = rig.body.CFrame.LookVector
	local flatDir = Vector3.new(look.X, 0, look.Z)
	local dir = if flatDir.Magnitude > 1e-3 then flatDir.Unit else Vector3.new(0, 0, -1)
	local origin = GothicRig.muzzleWorld(rig.gothic, rig.body.CFrame, false)
		or (rig.body.Position + dir * 2.6 + Vector3.new(0, 0.6, 0))
	local weapon = rig.weapon

	if weapon == "shotgun" then
		Vfx.flash({
			position = origin,
			color = Color3.fromRGB(255, 165, 65),
			range = 14,
			brightness = 3.6,
			duration = 0.14,
		})
		Vfx.burst({
			position = origin,
			color = Color3.fromRGB(255, 240, 175),
			fadeTo = Color3.fromRGB(255, 95, 32),
			count = 14,
			speed = NumberRange.new(18, 34),
			lifetime = NumberRange.new(0.12, 0.24),
			size = 0.45,
			spread = 42,
			drag = 5,
			direction = dir,
		})
		Vfx.burst({
			position = origin + dir * 0.6,
			color = Color3.fromRGB(160, 155, 150),
			fadeTo = Color3.fromRGB(65, 65, 70),
			count = 5,
			texture = "smoke",
			speed = NumberRange.new(6, 12),
			lifetime = NumberRange.new(0.25, 0.45),
			size = 1.1,
			spread = 35,
			drag = 4,
			emission = 0,
			direction = dir,
		})
	elseif weapon == "plasma" then
		Vfx.flash({
			position = origin,
			color = Color3.fromRGB(120, 220, 255),
			range = 16,
			brightness = 4.0,
			duration = 0.18,
		})
		Vfx.burst({
			position = origin,
			color = Color3.fromRGB(220, 250, 255),
			fadeTo = Color3.fromRGB(140, 95, 255),
			count = 12,
			speed = NumberRange.new(14, 26),
			lifetime = NumberRange.new(0.14, 0.28),
			size = 0.5,
			spread = 32,
			drag = 4,
			direction = dir,
		})
	elseif weapon == "minigun" then
		Vfx.burst({
			position = origin,
			color = Color3.fromRGB(255, 238, 155),
			fadeTo = Color3.fromRGB(255, 120, 38),
			count = 6,
			speed = NumberRange.new(16, 28),
			lifetime = NumberRange.new(0.08, 0.16),
			size = 0.34,
			spread = 22,
			drag = 5,
			direction = dir,
		})
	else
		Vfx.flash({
			position = origin,
			color = Color3.fromRGB(238, 178, 72),
			range = 12,
			brightness = 2.8,
			duration = 0.12,
		})
		Vfx.burst({
			position = origin,
			color = Color3.fromRGB(255, 240, 195),
			fadeTo = Color3.fromRGB(238, 148, 48),
			count = 9,
			speed = NumberRange.new(16, 28),
			lifetime = NumberRange.new(0.12, 0.22),
			size = 0.38,
			spread = 24,
			drag = 5,
			direction = dir,
		})
	end
end

-- Artillero pressurized mortar launch flare: recoil shock-ring, caustic muzzle flash, steam plume.
function EnemyVfx.spawnAreaLaunch(origin: Vector3, targetPos: Vector3)
	local floorOrigin = Vector3.new(origin.X, 0.3, origin.Z)
	local flat = Vector3.new(targetPos.X - origin.X, 0, targetPos.Z - origin.Z)
	local launchDir = ((if flat.Magnitude > 1e-3 then flat.Unit * 0.45 else Vector3.zero) + Vector3.new(0, 0.9, 0)).Unit

	Vfx.ring({
		position = floorOrigin,
		from = 1.2,
		to = 5.4,
		color = Color3.fromRGB(165, 255, 68),
		duration = 0.28,
		width = 0.55,
	})
	Vfx.flash({
		position = origin + Vector3.new(0, 0.8, 0),
		color = Color3.fromRGB(170, 255, 70),
		range = 20,
		brightness = 4.2,
		duration = 0.24,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 0.6, 0),
		color = Color3.fromRGB(225, 255, 130),
		fadeTo = Color3.fromRGB(95, 225, 45),
		count = 16,
		speed = NumberRange.new(12, 26),
		lifetime = NumberRange.new(0.22, 0.42),
		size = 0.52,
		spread = 36,
		drag = 3,
		gravity = 18,
		direction = launchDir,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 0.9, 0),
		color = Color3.fromRGB(115, 200, 75),
		fadeTo = Color3.fromRGB(36, 78, 32),
		count = 8,
		texture = "smoke",
		speed = NumberRange.new(6, 14),
		lifetime = NumberRange.new(0.4, 0.72),
		size = 1.6,
		spread = 42,
		drag = 4,
		emission = 0.25,
		direction = launchDir,
	})
end

function EnemyVfx.spawnToxicSplash(origin: Vector3, radius: number)
	local base = Vector3.new(origin.X, 0.35, origin.Z)
	-- Ground shockwave, flipbook burst, flat splatter rings, and light spike are fired by the
	-- pooled `VfxGroundAoE` prefab on detonation; add the vertical caustic geyser column + droplets.
	Vfx.pillar({
		position = base,
		radius = math.min(radius * 0.24, 2.8),
		height = math.min(radius * 1.35, 16),
		color = Color3.fromRGB(115, 245, 48),
		coreColor = Color3.fromRGB(235, 255, 155),
		duration = 0.34,
		rings = 2,
	})

	local t = os.clock()
	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local spd = (0.65 + math.random() * 0.8) * radius * 1.45
		local up = 14 + math.random() * 11
		local dropColor = if i % 3 == 0
			then Color3.fromRGB(230, 255, 135)
			elseif i % 2 == 0 then Color3.fromRGB(175, 255, 68)
			else Color3.fromRGB(95, 240, 42)
		local drop = makeVfxPart("ToxicDroplet", dropColor, Enum.Material.Neon, Enum.PartType.Ball, 0.08)
		local sz = 0.48 + math.random() * 0.56
		drop.Size = Vector3.one * sz
		drop.Position = base + Vector3.new(0, 0.6, 0)
		table.insert(ballistics, {
			part = drop,
			velocity = Vector3.new(math.cos(angle) * spd, up, math.sin(angle) * spd),
			gravity = 42,
			startedAt = t,
			duration = 0.45 + math.random() * 0.25,
			baseSize = Vector3.one * sz,
			stretch = false,
		})
	end
end

-- Portador de Pólvora (`exploder`): pooled charred ground cracks + shockwave + 4x4 flipbook +
-- pooled core flash + ballistic shrapnel.
function EnemyVfx.spawnExplosion(origin: Vector3, blastRadius: number, accentColor: Color3?)
	local center = Vector3.new(origin.X, math.max(origin.Y, 1.4), origin.Z)
	local hotColor = accentColor or Color3.fromRGB(255, 118, 36)
	local t = os.clock()

	GroundAoE.playOneShot("exploderBlast", Vector3.new(origin.X, 0, origin.Z), blastRadius, 0.72, 0.65)
	ImpactVfx.play("exploderCore", center)

	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local horizSpeed = (1.6 + math.random() * 1.8) * math.max(blastRadius, 10)
		local upSpeed = 16 + math.random() * 20
		local spark = makeVfxPart(
			"ExploderShrapnel",
			if i % 2 == 0 then Color3.fromRGB(255, 240, 140) else hotColor,
			Enum.Material.Neon,
			nil,
			0.05
		)
		local baseSz = Vector3.new(0.28, 0.28, 1.55)
		spark.Size = baseSz
		spark.Position = center
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(math.cos(angle) * horizSpeed, upSpeed, math.sin(angle) * horizSpeed),
			gravity = 56,
			startedAt = t,
			duration = 0.42 + math.random() * 0.3,
			baseSize = baseSz,
			stretch = true,
		})
	end
end

-- Crimson warp-rift flash & velocity streak emitted on every Paso Fantasma hop.
function EnemyVfx.spawnPhantomHop(fromPos: Vector3, toPos: Vector3)
	local groundFrom = Vector3.new(fromPos.X, 0.28, fromPos.Z)
	Vfx.ring({
		position = groundFrom,
		from = 0.8,
		to = 4.6,
		color = Color3.fromRGB(255, 34, 48),
		duration = 0.22,
		width = 0.55,
	})
	Vfx.flash({
		position = fromPos + Vector3.new(0, 1.2, 0),
		color = Color3.fromRGB(255, 32, 46),
		range = 16,
		brightness = 3.6,
		duration = 0.18,
	})
	Vfx.burst({
		position = fromPos + Vector3.new(0, 1.0, 0),
		color = Color3.fromRGB(255, 225, 215),
		fadeTo = Color3.fromRGB(220, 18, 34),
		count = 12,
		speed = NumberRange.new(12, 24),
		lifetime = NumberRange.new(0.16, 0.3),
		size = 0.42,
		spread = 65,
		drag = 5,
	})
	local delta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	local len = delta.Magnitude
	if len > 1.0 then
		local mid = Vector3.new((fromPos.X + toPos.X) * 0.5, math.max(fromPos.Y, 2.0), (fromPos.Z + toPos.Z) * 0.5)
		local streak = makeVfxPart("PhantomHopStreak", Color3.fromRGB(255, 38, 52), Enum.Material.Neon, nil, 0.12)
		streak.Size = Vector3.new(0.45, 0.45, len)
		streak.CFrame = CFrame.lookAt(mid, Vector3.new(toPos.X, mid.Y, toPos.Z))
		TweenService:Create(streak, TweenInfo.new(0.2, QUAD, OUT), {
			Size = Vector3.new(0.06, 0.06, len * 1.05),
			Color = Color3.fromRGB(130, 8, 20),
			Transparency = 1,
		}):Play()
		Debris:AddItem(streak, 0.24)
	end
end

-- Crimson-scarlet crescent slash arc + shockwave + spark streaks for Paso Fantasma finisher.
function EnemyVfx.spawnPhantomSlash(origin: Vector3, facing: Vector3)
	local dir = Vector3.new(facing.X, 0, facing.Z)
	if dir.Magnitude < 1e-3 then
		dir = Vector3.new(0, 0, -1)
	else
		dir = dir.Unit
	end
	local baseAngle = math.atan2(dir.Z, dir.X)
	local center = Vector3.new(origin.X, math.max(origin.Y, 2.2), origin.Z)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	local segCount = 10
	local totalArc = math.rad(160)
	local startRadius = 4.5
	local endRadius = 6.9

	Vfx.flash({
		position = center + dir * 2.5,
		color = Color3.fromRGB(255, 36, 48),
		range = 24,
		brightness = 5.0,
		duration = 0.24,
	})
	Vfx.ring({
		position = ground + dir * 1.5,
		from = 1.4,
		to = 7.4,
		color = Color3.fromRGB(255, 32, 46),
		duration = 0.28,
		width = 0.72,
	})

	for i = 1, segCount do
		local frac0 = (i - 1) / segCount
		local frac1 = i / segCount
		local midFrac = (frac0 + frac1) * 0.5
		local a0 = baseAngle - totalArc * 0.5 + frac0 * totalArc
		local a1 = baseAngle - totalArc * 0.5 + frac1 * totalArc

		local taper = math.sin(midFrac * math.pi)
		local yTilt = (midFrac - 0.5) * 1.55
		local p0 = center + Vector3.new(math.cos(a0) * startRadius, yTilt, math.sin(a0) * startRadius)
		local p1 = center + Vector3.new(math.cos(a1) * startRadius, yTilt, math.sin(a1) * startRadius)
		local midStart = (p0 + p1) * 0.5
		local chordStart = (p1 - p0).Magnitude

		local e0 = center + Vector3.new(math.cos(a0) * endRadius, yTilt * 1.3, math.sin(a0) * endRadius)
		local e1 = center + Vector3.new(math.cos(a1) * endRadius, yTilt * 1.3, math.sin(a1) * endRadius)
		local midEnd = (e0 + e1) * 0.5
		local chordEnd = (e1 - e0).Magnitude

		local color = if midFrac > 0.36 and midFrac < 0.68
			then Color3.fromRGB(255, 224, 214)
			else Color3.fromRGB(255, 30, 44)
		local seg = makeVfxPart("PhantomSlashArc", color, Enum.Material.Neon, nil, 0.04)
		seg.Size = Vector3.new(1.75 * math.max(taper, 0.25), 0.26, math.max(chordStart * 1.42, 0.55))
		seg.CFrame = CFrame.lookAt(midStart, p1) * CFrame.Angles(0, 0, math.rad(-16))
		TweenService:Create(seg, TweenInfo.new(0.3, QUART, OUT), {
			Size = Vector3.new(0.32 * math.max(taper, 0.2), 0.1, math.max(chordEnd * 1.42, 0.55)),
			CFrame = CFrame.lookAt(midEnd, e1) * CFrame.Angles(0, 0, math.rad(-16)),
			Color = Color3.fromRGB(145, 8, 22),
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, 0.36)
	end

	local t = os.clock()
	for i = 1, 10 do
		local a = baseAngle + ((i - 5.5) / 5.5) * (totalArc * 0.48)
		local spd = 22 + math.random() * 16
		local spark = makeVfxPart(
			"PhantomSlashSpark",
			if i % 3 == 0 then Color3.fromRGB(255, 232, 185) else Color3.fromRGB(255, 38, 52),
			Enum.Material.Neon,
			nil,
			0.06
		)
		local baseSz = Vector3.new(0.2, 0.2, 1.55)
		spark.Size = baseSz
		spark.Position = center + Vector3.new(math.cos(a) * 3.8, 0.2, math.sin(a) * 3.8)
		table.insert(ballistics, {
			part = spark,
			velocity = Vector3.new(math.cos(a) * spd, 8 + math.random() * 8, math.sin(a) * spd),
			gravity = 38,
			startedAt = t,
			duration = 0.28 + math.random() * 0.16,
			baseSize = baseSz,
			stretch = true,
		})
	end
end

function EnemyVfx.spawnPhantomStepGhost(model: Model, tint: Color3)
	Vfx.silhouette({
		model = model,
		name = "PhantomStepGhost",
		color = tint,
		transparency = STEP_GHOST.ALPHA,
		duration = STEP_GHOST.DURATION,
		parent = getCorpseFolder(),
		skipTransparency = STEP_GHOST.SKIP_TRANSPARENCY,
		lifetime = STEP_GHOST.LIFETIME,
	})
end

local function spawnSlamDebris(origin: Vector3, radius: number)
	local S = SLAM
	local chunkCount = S.CHUNK_COUNT
	for i = 1, chunkCount do
		local angle = (i / chunkCount) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local dirX, dirZ = math.cos(angle), math.sin(angle)
		local rStart = S.CHUNK_START_MIN + math.random() * S.CHUNK_START_SPREAD
		local rEnd = radius * (S.CHUNK_REACH_MIN + math.random() * S.CHUNK_REACH_SPREAD)
		local peakY = S.CHUNK_PEAK_MIN + math.random() * S.CHUNK_PEAK_SPREAD
		local isEmber = i % 3 == 0
		local chunk = makeVfxPart(
			"MaceSlamDebris",
			if isEmber then S.CHUNK_EMBER_COLOR else S.CHUNK_STONE_COLOR,
			if isEmber then Enum.Material.Neon else Enum.Material.Concrete,
			nil,
			0,
			true
		)
		local s = S.CHUNK_SIZE_MIN + math.random() * S.CHUNK_SIZE_SPREAD
		chunk.Size = Vector3.new(s, s * 0.78, s * 1.05)
		local peakR = rEnd * S.CHUNK_PEAK_SHARE
		local startPos = Vector3.new(origin.X + dirX * rStart, S.CHUNK_START_Y, origin.Z + dirZ * rStart)
		local peakPos = Vector3.new(origin.X + dirX * peakR, peakY, origin.Z + dirZ * peakR)
		local endPos = Vector3.new(origin.X + dirX * rEnd, S.CHUNK_END_Y, origin.Z + dirZ * rEnd)
		chunk.CFrame = CFrame.new(startPos) * CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)

		local spinCf = CFrame.Angles(math.random() * 4, math.random() * 4, math.random() * 4)
		TweenService:Create(chunk, S.CHUNK_RISE_TWEEN, { CFrame = CFrame.new(peakPos) * spinCf }):Play()
		task.delay(S.CHUNK_RISE_SECONDS, function()
			if chunk.Parent then
				TweenService
					:Create(
						chunk,
						S.CHUNK_FALL_TWEEN,
						{ CFrame = CFrame.new(endPos) * spinCf * spinCf, Transparency = 1 }
					)
					:Play()
			end
		end)
		Debris:AddItem(chunk, S.CHUNK_LIFETIME)
	end
end

-- Pooled layered seismic crater cracks + high-bloom amber shockwave + 4x4 dust flipbook + pillar + debris.
function EnemyVfx.spawnSlamShockwave(origin: Vector3, radius: number)
	local floorPos = Vector3.new(origin.X, SLAM.FLOOR_Y, origin.Z)
	GroundAoE.playOneShot("maceSeismic", Vector3.new(origin.X, 0, origin.Z), radius, 0.72, 0.55)
	Vfx.pillar({
		position = floorPos,
		radius = math.min(radius * 0.26, 3.2),
		height = math.min(radius * 0.85, 15),
		color = Color3.fromRGB(255, 130, 42),
		coreColor = Color3.fromRGB(255, 242, 185),
		duration = 0.30,
		rings = 1,
	})
	spawnSlamDebris(origin, radius)
end

-- Mago de Vitral's charged arcane lance: pooled 3-layer scrolling `VfxBeamLance` + cross-flares + lightning.
function EnemyVfx.spawnBeamBlast(origin: Vector3, direction: Vector3, length: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 or length <= 0 then
		return
	end
	local unit = flat.Unit
	local endPos = origin + unit * length

	BeamVfx.play("arcaneLance", origin, endPos)
	ImpactVfx.play("beamMuzzle", origin + unit * 1.4)
	ImpactVfx.play("hitHeavy", endPos)
	Vfx.lightning({
		from = origin + unit * 2,
		to = endPos,
		color = Color3.fromRGB(245, 148, 52),
		coreColor = Color3.fromRGB(255, 246, 214),
		duration = 0.32,
		segments = 8,
		jitter = 1.15,
		thickness = 0.28,
		branches = 3,
	})
end

-- Boss Oh / OhMyGon directional Titanic Maul cone eruption: 5 molten fissure rays + magma geysers + debris.
function EnemyVfx.spawnConeSmash(origin: Vector3, direction: Vector3, range: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local base = Vector3.new(origin.X, 0.28, origin.Z)
	local halfArc = math.rad(56)

	Vfx.flash({
		position = base + dir * (range * 0.45) + Vector3.new(0, 2, 0),
		color = Color3.fromRGB(255, 110, 35),
		range = range * 2.0,
		brightness = 5.5,
		duration = 0.42,
	})
	Vfx.ring({
		position = base + dir * (range * 0.38),
		from = 2.0,
		to = range * 0.72,
		color = Color3.fromRGB(255, 95, 32),
		duration = 0.38,
		width = 0.95,
	})

	for i = 1, 5 do
		local frac = (i - 1) / 4
		local theta = -halfArc + frac * (halfArc * 2)
		local c, s = math.cos(theta), math.sin(theta)
		local rayDir = Vector3.new(dir.X * c - dir.Z * s, 0, dir.X * s + dir.Z * c)
		local mid = base + rayDir * (range * 0.5)
		local fissure = makeVfxPart(
			"BossConeFissure",
			if i == 3 then Color3.fromRGB(255, 235, 145) else Color3.fromRGB(255, 95, 32),
			Enum.Material.Neon,
			nil,
			0.06
		)
		fissure.Size = Vector3.new(if i == 3 then 1.8 else 1.25, 0.32, range * 0.95)
		fissure.CFrame = CFrame.lookAt(mid, mid + rayDir)
		TweenService:Create(fissure, TweenInfo.new(0.42, QUART, OUT), {
			Size = Vector3.new(0.18, 0.08, range * 1.05),
			Color = Color3.fromRGB(165, 32, 16),
			Transparency = 1,
		}):Play()
		Debris:AddItem(fissure, 0.46)

		if i == 1 or i == 3 or i == 5 then
			local geyserPos = base + rayDir * (range * 0.68)
			task.delay(0.06 * math.abs(i - 3), function()
				Vfx.pillar({
					position = geyserPos,
					radius = 2.2,
					height = 12,
					color = Color3.fromRGB(255, 88, 30),
					coreColor = Color3.fromRGB(255, 235, 155),
					duration = 0.34,
					rings = 1,
				})
			end)
		end
	end

	Vfx.debris({
		origin = base + dir * (range * 0.45),
		count = 14,
		radius = range * 0.25,
		color = Color3.fromRGB(78, 74, 82),
		accentColor = Color3.fromRGB(255, 145, 42),
		speed = 26,
		upSpeed = 24,
		duration = 0.6,
		size = 0.85,
		material = Enum.Material.Concrete,
	})
end

function EnemyVfx.spawnBossNovaBurst(origin: Vector3)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	Vfx.ring({
		position = ground,
		from = 2.0,
		to = 18,
		color = Color3.fromRGB(255, 105, 45),
		duration = 0.36,
		width = 0.9,
	})
	Vfx.ring({
		position = ground + Vector3.new(0, 0.2, 0),
		from = 1.5,
		to = 12,
		color = Color3.fromRGB(220, 75, 255),
		duration = 0.28,
		width = 0.6,
		halo = false,
	})
	Vfx.flash({
		position = origin,
		color = Color3.fromRGB(255, 115, 55),
		range = 34,
		brightness = 5.5,
		duration = 0.36,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 1.2, 0),
		color = Color3.fromRGB(255, 235, 165),
		fadeTo = Color3.fromRGB(220, 65, 255),
		count = 26,
		speed = NumberRange.new(18, 36),
		lifetime = NumberRange.new(0.28, 0.5),
		size = 0.65,
		spread = 85,
		drag = 4,
	})
end

function EnemyVfx.spawnBossPhaseShift(origin: Vector3, accent: Color3?)
	local col = accent or Color3.fromRGB(255, 55, 85)
	local ground = Vector3.new(origin.X, 0.32, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = 5.5,
		height = 42,
		color = col,
		coreColor = Color3.fromRGB(255, 235, 245),
		duration = 0.95,
		rings = 3,
	})
	Vfx.flash({ position = origin + Vector3.new(0, 4, 0), color = col, range = 56, brightness = 7.0, duration = 0.85 })
	for i = 0, 2 do
		task.delay(i * 0.14, function()
			Vfx.ring({
				position = ground + Vector3.new(0, i * 0.4, 0),
				from = 2.5,
				to = 32 + i * 10,
				color = if i % 2 == 0 then col else Color3.fromRGB(195, 75, 255),
				duration = 0.55,
				width = 1.15,
			})
		end)
	end
	for k = 1, 4 do
		local a = (k / 4) * math.pi * 2 + math.random() * 0.4
		Vfx.lightning({
			from = origin + Vector3.new(0, 3.0, 0),
			to = origin + Vector3.new(math.cos(a) * 14, 24 + math.random() * 10, math.sin(a) * 14),
			color = if k % 2 == 0 then Color3.fromRGB(220, 75, 255) else col,
			coreColor = Color3.fromRGB(255, 245, 255),
			duration = 0.65,
			segments = 8,
			jitter = 2.6,
			thickness = 0.48,
			branches = 3,
		})
	end
	Vfx.debris({
		origin = ground,
		count = 18,
		radius = 4.0,
		color = col,
		accentColor = Color3.fromRGB(255, 225, 145),
		speed = 32,
		upSpeed = 28,
		duration = 0.72,
		size = 0.68,
		stretch = true,
	})
end

function EnemyVfx.spawnMyBladesFlare(origin: Vector3, direction: Vector3)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	Vfx.flash({
		position = origin + dir * 2,
		color = Color3.fromRGB(184, 78, 255),
		range = 20,
		brightness = 4.2,
		duration = 0.22,
	})
	Vfx.burst({
		position = origin + dir * 2.2,
		color = Color3.fromRGB(224, 218, 255),
		fadeTo = Color3.fromRGB(184, 78, 255),
		count = 20,
		speed = NumberRange.new(20, 40),
		lifetime = NumberRange.new(0.2, 0.38),
		size = 0.55,
		spread = 48,
		drag = 4,
		direction = dir,
	})
end

function EnemyVfx.spawnGonGravityBurst(origin: Vector3, radius: number)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = radius * 0.35,
		height = 22,
		color = Color3.fromRGB(68, 255, 145),
		coreColor = Color3.fromRGB(230, 255, 135),
		duration = 0.42,
		rings = 2,
	})
	Vfx.ring({
		position = ground,
		from = 1.8,
		to = radius * 1.15,
		color = Color3.fromRGB(85, 255, 145),
		duration = 0.38,
		width = 0.95,
	})
	Vfx.flash({
		position = ground + Vector3.new(0, 2, 0),
		color = Color3.fromRGB(85, 255, 145),
		range = radius * 2.2,
		brightness = 5.0,
		duration = 0.4,
	})
	Vfx.debris({
		origin = ground,
		count = 12,
		radius = radius * 0.3,
		color = Color3.fromRGB(115, 255, 95),
		accentColor = Color3.fromRGB(230, 255, 135),
		speed = 22,
		upSpeed = 20,
		duration = 0.52,
		size = 0.58,
	})
end

function EnemyVfx.spawnContactSurgeBurst(origin: Vector3, radius: number)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = math.min(radius * 0.32, 2.2),
		height = 18,
		color = Color3.fromRGB(68, 238, 255),
		coreColor = Color3.fromRGB(240, 252, 255),
		duration = 0.32,
		rings = 2,
	})
	Vfx.ring({
		position = ground,
		from = 1.0,
		to = radius * 1.35,
		color = Color3.fromRGB(75, 245, 255),
		duration = 0.32,
		width = 0.8,
	})
	task.delay(0.06, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.14, 0),
			from = 0.8,
			to = radius * 0.92,
			color = Color3.fromRGB(255, 240, 125),
			duration = 0.24,
			width = 0.45,
			halo = false,
		})
	end)
	Vfx.flash({
		position = origin + Vector3.new(0, 1.8, 0),
		color = Color3.fromRGB(85, 245, 255),
		range = radius * 3.0,
		brightness = 5.4,
		duration = 0.3,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 1.2, 0),
		color = Color3.fromRGB(235, 252, 255),
		fadeTo = Color3.fromRGB(58, 218, 255),
		count = 24,
		speed = NumberRange.new(12, 26),
		lifetime = NumberRange.new(0.2, 0.38),
		size = 0.48,
		spread = 85,
		drag = 4,
	})
	for k = 1, 6 do
		local a = (k / 6) * math.pi * 2 + math.random() * 0.35
		Vfx.lightning({
			from = origin + Vector3.new(0, 1.8, 0),
			to = ground + Vector3.new(math.cos(a) * radius * 1.28, 0.35, math.sin(a) * radius * 1.28),
			color = if k % 3 == 0 then Color3.fromRGB(255, 238, 118) else Color3.fromRGB(70, 242, 255),
			coreColor = Color3.fromRGB(245, 255, 255),
			duration = 0.28,
			segments = 6,
			jitter = 1.35,
			thickness = 0.32,
			branches = 2,
		})
	end
end

function EnemyVfx.spawnContactZap(fromPos: Vector3, toPos: Vector3)
	local startP = fromPos + Vector3.new(0, 1.4, 0)
	local endP = toPos + Vector3.new(0, 1.1, 0)
	Vfx.lightning({
		from = startP,
		to = endP,
		color = Color3.fromRGB(72, 242, 255),
		coreColor = Color3.fromRGB(245, 255, 255),
		duration = 0.24,
		segments = 6,
		jitter = 1.25,
		thickness = 0.34,
		branches = 2,
	})
	Vfx.flash({ position = endP, color = Color3.fromRGB(90, 245, 255), range = 14, brightness = 3.8, duration = 0.18 })
	Vfx.burst({
		position = endP,
		color = Color3.fromRGB(240, 252, 255),
		fadeTo = Color3.fromRGB(65, 228, 255),
		count = 14,
		speed = NumberRange.new(10, 22),
		lifetime = NumberRange.new(0.16, 0.3),
		size = 0.42,
		drag = 5,
	})
end

function EnemyVfx.spawnBossShockRing(origin: Vector3, radius: number, duration: number, color: Color3?)
	local col = color or Color3.fromRGB(85, 255, 145)
	Vfx.ring({
		position = Vector3.new(origin.X, math.max(origin.Y, 0.28), origin.Z),
		from = 2.0,
		to = math.max(radius, 3.0),
		color = col,
		duration = duration,
		width = 0.9 * 1.3,
	})
	Vfx.ring({
		position = Vector3.new(origin.X, 0.36, origin.Z),
		from = 1.6,
		to = radius * 0.72,
		color = Color3.fromRGB(245, 255, 240),
		duration = duration * 0.8,
		width = 0.45,
		halo = false,
	})
	Vfx.flash({ position = origin + Vector3.new(0, 1.5, 0), color = col, range = 28, brightness = 4.2, duration = 0.35 })
end

-- Predicador de Reliquias sacred sanctum seal + scrolling radiant blessing tethers to allies.
function EnemyVfx.spawnPreacherBuff(originPos: Vector3, allyPositions: { any })
	GroundAoE.playOneShot("preacherSanctum", Vector3.new(originPos.X, 0, originPos.Z), 11.5, 0.65, 0.55)
	for _, allyPos in ipairs(allyPositions) do
		if typeof(allyPos) == "Vector3" then
			Vfx.tether({
				from = originPos,
				to = allyPos + Vector3.new(0, 1.8, 0),
				color = Color3.fromRGB(255, 212, 92),
				coreColor = Color3.fromRGB(255, 250, 225),
				duration = 0.65,
				width = 0.85,
				curve = 2.6,
				textureKey = "beamEnergy",
				textureSpeed = 4.5,
				textureLength = 6.0,
			})
			Vfx.ring({
				position = Vector3.new(allyPos.X, 0.3, allyPos.Z),
				from = 1.0,
				to = 5.6,
				color = Color3.fromRGB(255, 222, 112),
				duration = 0.36,
				width = 0.42,
			})
			Vfx.burst({
				position = allyPos + Vector3.new(0, 1.5, 0),
				color = Color3.fromRGB(255, 232, 145),
				fadeTo = Color3.fromRGB(220, 162, 48),
				count = 10,
				speed = NumberRange.new(5, 13),
				lifetime = NumberRange.new(0.28, 0.55),
				size = 0.55,
				drag = 4,
			})
		end
	end
end

-- Gárgola de Campanario crimson stone dive-bomb crater + obsidian shards.
function EnemyVfx.spawnGargoyleDive(origin: Vector3, radius: number)
	GroundAoE.playOneShot("gargoyleDive", Vector3.new(origin.X, 0, origin.Z), radius, 0.55, 0.45)
	Vfx.debris({
		origin = Vector3.new(origin.X, 0.5, origin.Z),
		count = 8,
		radius = radius * 0.4,
		color = Color3.fromRGB(84, 78, 82),
		accentColor = Color3.fromRGB(235, 58, 64),
		speed = 20,
		upSpeed = 16,
		duration = 0.52,
		size = 0.62,
	})
end

-- Carcelero de Cadenas scrolling forged-iron chain tether + fiery snap flare.
function EnemyVfx.spawnJailerChain(fromPos: Vector3, toPos: Vector3)
	Vfx.tether({
		from = fromPos + Vector3.new(0, 1.4, 0),
		to = toPos + Vector3.new(0, 1.4, 0),
		color = Color3.fromRGB(255, 108, 32),
		coreColor = Color3.fromRGB(255, 228, 148),
		duration = 0.45,
		width = 1.05,
		curve = 1.4,
		textureKey = "chainLinks",
		textureSpeed = 3.8,
		textureLength = 3.2,
	})
	ImpactVfx.play("chainSnap", toPos + Vector3.new(0, 1.4, 0))
end

-- Inquisidor de Sombra dark veil shadow-step seal + crimson poof.
function EnemyVfx.spawnShadowVanish(origin: Vector3)
	GroundAoE.playOneShot("inquisitorShadow", Vector3.new(origin.X, 0, origin.Z), 5.8, 0.35, 0.45)
	ImpactVfx.play("shadowPoof", origin + Vector3.new(0, 1.2, 0))
end

-- Advance ballistic explosion shrapnel & toxic acid droplets with real gravity.
function EnemyVfx.stepBallistics(dt: number, clock: number)
	for i = #ballistics, 1, -1 do
		local c = ballistics[i]
		local u = (clock - c.startedAt) / math.max(c.duration, BALLISTIC_MIN_DURATION)
		if u >= 1 or not c.part.Parent then
			if c.part.Parent then
				c.part:Destroy()
			end
			table.remove(ballistics, i)
		else
			local vel = c.velocity + Vector3.new(0, -c.gravity * dt, 0)
			local nextPos = c.part.Position + vel * dt
			if nextPos.Y < BALLISTIC_FLOOR_Y then
				nextPos = Vector3.new(nextPos.X, BALLISTIC_FLOOR_Y, nextPos.Z)
				vel = Vector3.new(
					vel.X * BALLISTIC_BOUNCE_XZ,
					math.abs(vel.Y) * BALLISTIC_BOUNCE_Y,
					vel.Z * BALLISTIC_BOUNCE_XZ
				)
			end
			c.velocity = vel
			if c.stretch and vel.Magnitude > BALLISTIC_STRETCH_MIN_SPEED then
				c.part.CFrame = CFrame.lookAt(nextPos, nextPos + vel)
				c.part.Size = Vector3.new(
					c.baseSize.X * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Y * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Z * (1 - u * BALLISTIC_STRETCH_SHRINK_Z)
				)
			else
				c.part.Position = nextPos
				c.part.Size = c.baseSize * (1 - u * BALLISTIC_SHRINK)
			end
			c.part.Transparency = BALLISTIC_ALPHA + 0.92 * (u * u)
		end
	end
end

return EnemyVfx
