--!strict
--[[
	One-shot enemy effects spawned by server `EnemyAnim` events (or by a telegraph), using pooled
	textured prefabs (`GroundAoE`, `BeamVfx`, `ImpactVfx`) layered with `Vfx` primitives. Boss
	one-shots live in `EnemyBossVfx`; expanded specialist mechanics live in `EnemyExpandedVfx`.
	Ballistic sparks and droplets are advanced per frame by `stepBallistics`.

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
	PILLAR_COLOR = Color3.fromRGB(255, 130, 42),
	PILLAR_CORE = Color3.fromRGB(255, 242, 185),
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

local SHOTGUN_FLASH = Color3.fromRGB(255, 165, 65)
local SHOTGUN_CORE = Color3.fromRGB(255, 240, 175)
local SHOTGUN_END = Color3.fromRGB(255, 95, 32)
local SHOTGUN_SMOKE = Color3.fromRGB(160, 155, 150)
local SHOTGUN_SMOKE_END = Color3.fromRGB(65, 65, 70)
local PLASMA_FLASH = Color3.fromRGB(120, 220, 255)
local PLASMA_CORE = Color3.fromRGB(220, 250, 255)
local PLASMA_END = Color3.fromRGB(140, 95, 255)
local MINIGUN_CORE = Color3.fromRGB(255, 238, 155)
local MINIGUN_END = Color3.fromRGB(255, 120, 38)
local RIFLE_FLASH = Color3.fromRGB(238, 178, 72)
local RIFLE_CORE = Color3.fromRGB(255, 240, 195)
local RIFLE_END = Color3.fromRGB(238, 148, 48)

local TOXIC_RING_COLOR = Color3.fromRGB(165, 255, 68)
local TOXIC_FLASH_COLOR = Color3.fromRGB(170, 255, 70)
local TOXIC_CORE_COLOR = Color3.fromRGB(225, 255, 130)
local TOXIC_MID_COLOR = Color3.fromRGB(95, 225, 45)
local TOXIC_SMOKE_START = Color3.fromRGB(115, 200, 75)
local TOXIC_SMOKE_END = Color3.fromRGB(36, 78, 32)
local TOXIC_PILLAR_COLOR = Color3.fromRGB(115, 245, 48)
local TOXIC_PILLAR_CORE = Color3.fromRGB(235, 255, 155)
local TOXIC_DROP_LIGHT = Color3.fromRGB(230, 255, 135)
local TOXIC_DROP_MID = Color3.fromRGB(175, 255, 68)
local TOXIC_DROP_DARK = Color3.fromRGB(95, 240, 42)

local EXPLODER_HOT_DEFAULT = Color3.fromRGB(255, 118, 36)
local EXPLODER_SPARK_CORE = Color3.fromRGB(255, 240, 140)

local PHANTOM_CRIMSON = Color3.fromRGB(255, 34, 48)
local PHANTOM_FLASH = Color3.fromRGB(255, 32, 46)
local PHANTOM_CORE = Color3.fromRGB(255, 225, 215)
local PHANTOM_END = Color3.fromRGB(220, 18, 34)
local PHANTOM_STREAK = Color3.fromRGB(255, 38, 52)
local PHANTOM_STREAK_END = Color3.fromRGB(130, 8, 20)
local PHANTOM_SLASH_CORE = Color3.fromRGB(255, 224, 214)
local PHANTOM_SLASH_EDGE = Color3.fromRGB(255, 30, 44)
local PHANTOM_SLASH_END = Color3.fromRGB(145, 8, 22)
local PHANTOM_SPARK_GOLD = Color3.fromRGB(255, 232, 185)

local BEAM_LIGHTNING_COLOR = Color3.fromRGB(245, 148, 52)
local BEAM_LIGHTNING_CORE = Color3.fromRGB(255, 246, 214)

local CONTACT_CYAN = Color3.fromRGB(68, 238, 255)
local CONTACT_RING = Color3.fromRGB(75, 245, 255)
local CONTACT_GOLD = Color3.fromRGB(255, 240, 125)
local CONTACT_CORE = Color3.fromRGB(240, 252, 255)
local CONTACT_FLASH = Color3.fromRGB(85, 245, 255)
local CONTACT_BURST_END = Color3.fromRGB(58, 218, 255)
local CONTACT_BOLT_GOLD = Color3.fromRGB(255, 238, 118)
local CONTACT_BOLT_CYAN = Color3.fromRGB(70, 242, 255)
local CONTACT_BOLT_CORE = Color3.fromRGB(245, 255, 255)
local CONTACT_ZAP_COLOR = Color3.fromRGB(72, 242, 255)
local CONTACT_ZAP_FLASH = Color3.fromRGB(90, 245, 255)
local CONTACT_ZAP_END = Color3.fromRGB(65, 228, 255)

local PREACHER_GOLD = Color3.fromRGB(255, 212, 92)
local PREACHER_CORE = Color3.fromRGB(255, 250, 225)
local PREACHER_RING = Color3.fromRGB(255, 222, 112)
local PREACHER_BURST = Color3.fromRGB(255, 232, 145)
local PREACHER_BURST_END = Color3.fromRGB(220, 162, 48)
local GARGOYLE_STONE = Color3.fromRGB(84, 78, 82)
local GARGOYLE_CRIMSON = Color3.fromRGB(235, 58, 64)
local JAILER_CHAIN_COLOR = Color3.fromRGB(255, 108, 32)
local JAILER_CHAIN_CORE = Color3.fromRGB(255, 228, 148)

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
	local dir = Vfx.flatUnit(rig.body.CFrame.LookVector)
	local origin = GothicRig.muzzleWorld(rig.gothic, rig.body.CFrame, false)
		or (rig.body.Position + dir * 2.6 + Vector3.new(0, 0.6, 0))
	local weapon = rig.weapon

	if weapon == "shotgun" then
		Vfx.flash({ position = origin, color = SHOTGUN_FLASH, range = 14, brightness = 3.6, duration = 0.14 })
		Vfx.burst({
			position = origin,
			color = SHOTGUN_CORE,
			fadeTo = SHOTGUN_END,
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
			color = SHOTGUN_SMOKE,
			fadeTo = SHOTGUN_SMOKE_END,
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
		Vfx.flash({ position = origin, color = PLASMA_FLASH, range = 16, brightness = 4.0, duration = 0.18 })
		Vfx.burst({
			position = origin,
			color = PLASMA_CORE,
			fadeTo = PLASMA_END,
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
			color = MINIGUN_CORE,
			fadeTo = MINIGUN_END,
			count = 6,
			speed = NumberRange.new(16, 28),
			lifetime = NumberRange.new(0.08, 0.16),
			size = 0.34,
			spread = 22,
			drag = 5,
			direction = dir,
		})
	else
		Vfx.flash({ position = origin, color = RIFLE_FLASH, range = 12, brightness = 2.8, duration = 0.12 })
		Vfx.burst({
			position = origin,
			color = RIFLE_CORE,
			fadeTo = RIFLE_END,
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

	Vfx.ring({ position = floorOrigin, from = 1.2, to = 5.4, color = TOXIC_RING_COLOR, duration = 0.28, width = 0.55 })
	Vfx.flash({
		position = origin + Vector3.new(0, 0.8, 0),
		color = TOXIC_FLASH_COLOR,
		range = 20,
		brightness = 4.2,
		duration = 0.24,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 0.6, 0),
		color = TOXIC_CORE_COLOR,
		fadeTo = TOXIC_MID_COLOR,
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
		color = TOXIC_SMOKE_START,
		fadeTo = TOXIC_SMOKE_END,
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
	Vfx.pillar({
		position = base,
		radius = math.min(radius * 0.24, 2.8),
		height = math.min(radius * 1.35, 16),
		color = TOXIC_PILLAR_COLOR,
		coreColor = TOXIC_PILLAR_CORE,
		duration = 0.34,
		rings = 2,
	})

	local t = os.clock()
	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + (math.random() - 0.5) * 0.35
		local spd = (0.65 + math.random() * 0.8) * radius * 1.45
		local up = 14 + math.random() * 11
		local dropColor = if i % 3 == 0 then TOXIC_DROP_LIGHT elseif i % 2 == 0 then TOXIC_DROP_MID else TOXIC_DROP_DARK
		local drop = makeVfxPart({
			name = "ToxicDroplet",
			color = dropColor,
			material = Enum.Material.Neon,
			shape = Enum.PartType.Ball,
			transparency = 0.08,
		})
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

-- Portador de Pólvora (`exploder`): fiery core blast + smoke burst + shock ring + ballistic
-- shrapnel (no ground symbol left on the floor).
function EnemyVfx.spawnExplosion(origin: Vector3, blastRadius: number, accentColor: Color3?)
	local center = Vector3.new(origin.X, math.max(origin.Y, 1.4), origin.Z)
	local hotColor = accentColor or EXPLODER_HOT_DEFAULT
	local t = os.clock()

	ImpactVfx.play("exploderCore", center)
	Vfx.ring({
		position = Vector3.new(origin.X, 0.35, origin.Z),
		from = 1.4,
		to = math.max(blastRadius, 8),
		color = hotColor,
		duration = 0.34,
		width = 0.85,
	})
	Vfx.burst({
		position = center,
		color = EXPLODER_SPARK_CORE,
		fadeTo = Color3.fromRGB(48, 38, 36),
		count = 20,
		speed = NumberRange.new(10, 24),
		lifetime = NumberRange.new(0.32, 0.62),
		size = 2.4,
		texture = "smoke",
		drag = 3.2,
	})
	Vfx.flash({
		position = center + Vector3.new(0, 1.2, 0),
		color = hotColor,
		range = math.max(blastRadius, 10) * 2.2,
		brightness = 5.4,
		duration = 0.28,
	})

	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + (math.random() - 0.5) * 0.45
		local horizSpeed = (1.6 + math.random() * 1.8) * math.max(blastRadius, 10)
		local upSpeed = 16 + math.random() * 20
		local spark = makeVfxPart({
			name = "ExploderShrapnel",
			color = if i % 2 == 0 then EXPLODER_SPARK_CORE else hotColor,
			material = Enum.Material.Neon,
			transparency = 0.05,
		})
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
	Vfx.ring({
		position = Vector3.new(fromPos.X, 0.28, fromPos.Z),
		from = 0.8,
		to = 4.6,
		color = PHANTOM_CRIMSON,
		duration = 0.22,
		width = 0.55,
	})
	Vfx.flash({
		position = fromPos + Vector3.new(0, 1.2, 0),
		color = PHANTOM_FLASH,
		range = 16,
		brightness = 3.6,
		duration = 0.18,
	})
	Vfx.burst({
		position = fromPos + Vector3.new(0, 1.0, 0),
		color = PHANTOM_CORE,
		fadeTo = PHANTOM_END,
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
		local streak = makeVfxPart({
			name = "PhantomHopStreak",
			color = PHANTOM_STREAK,
			material = Enum.Material.Neon,
			transparency = 0.12,
		})
		streak.Size = Vector3.new(0.45, 0.45, len)
		streak.CFrame = CFrame.lookAt(mid, Vector3.new(toPos.X, mid.Y, toPos.Z))
		TweenService:Create(streak, TweenInfo.new(0.2, QUAD, OUT), {
			Size = Vector3.new(0.06, 0.06, len * 1.05),
			Color = PHANTOM_STREAK_END,
			Transparency = 1,
		}):Play()
		Debris:AddItem(streak, 0.24)
	end
end

-- Crimson-scarlet crescent slash arc + shockwave + spark streaks for Paso Fantasma finisher.
function EnemyVfx.spawnPhantomSlash(origin: Vector3, facing: Vector3)
	local dir = Vfx.flatUnit(facing)
	local baseAngle = math.atan2(dir.Z, dir.X)
	local center = Vector3.new(origin.X, math.max(origin.Y, 2.2), origin.Z)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	local segCount = 10
	local totalArc = math.rad(160)
	local startRadius = 4.5
	local endRadius = 6.9

	Vfx.flash({
		position = center + dir * 2.5,
		color = PHANTOM_CRIMSON,
		range = 24,
		brightness = 5.0,
		duration = 0.24,
	})
	Vfx.ring({
		position = ground + dir * 1.5,
		from = 1.4,
		to = 7.4,
		color = PHANTOM_FLASH,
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
		local e0 = center + Vector3.new(math.cos(a0) * endRadius, yTilt * 1.3, math.sin(a0) * endRadius)
		local e1 = center + Vector3.new(math.cos(a1) * endRadius, yTilt * 1.3, math.sin(a1) * endRadius)

		local seg = makeVfxPart({
			name = "PhantomSlashArc",
			color = if midFrac > 0.36 and midFrac < 0.68 then PHANTOM_SLASH_CORE else PHANTOM_SLASH_EDGE,
			material = Enum.Material.Neon,
			transparency = 0.04,
		})
		seg.Size = Vector3.new(1.75 * math.max(taper, 0.25), 0.26, math.max((p1 - p0).Magnitude * 1.42, 0.55))
		seg.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1) * CFrame.Angles(0, 0, math.rad(-16))
		TweenService:Create(seg, TweenInfo.new(0.3, QUART, OUT), {
			Size = Vector3.new(0.32 * math.max(taper, 0.2), 0.1, math.max((e1 - e0).Magnitude * 1.42, 0.55)),
			CFrame = CFrame.lookAt((e0 + e1) * 0.5, e1) * CFrame.Angles(0, 0, math.rad(-16)),
			Color = PHANTOM_SLASH_END,
			Transparency = 1,
		}):Play()
		Debris:AddItem(seg, 0.36)
	end

	local t = os.clock()
	for i = 1, 10 do
		local a = baseAngle + ((i - 5.5) / 5.5) * (totalArc * 0.48)
		local spd = 22 + math.random() * 16
		local spark = makeVfxPart({
			name = "PhantomSlashSpark",
			color = if i % 3 == 0 then PHANTOM_SPARK_GOLD else PHANTOM_STREAK,
			material = Enum.Material.Neon,
			transparency = 0.06,
		})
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
		local chunk = makeVfxPart({
			name = "MaceSlamDebris",
			color = if isEmber then S.CHUNK_EMBER_COLOR else S.CHUNK_STONE_COLOR,
			material = if isEmber then Enum.Material.Neon else Enum.Material.Concrete,
			transparency = 0,
			smooth = true,
		})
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
	GroundAoE.playOneShot({
		preset = "maceSeismic",
		center = Vector3.new(origin.X, 0, origin.Z),
		radius = radius,
		activeSeconds = 0.72,
		fadeSeconds = 0.55,
	})
	Vfx.pillar({
		position = floorPos,
		radius = math.min(radius * 0.26, 3.2),
		height = math.min(radius * 0.85, 15),
		color = SLAM.PILLAR_COLOR,
		coreColor = SLAM.PILLAR_CORE,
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
		color = BEAM_LIGHTNING_COLOR,
		coreColor = BEAM_LIGHTNING_CORE,
		duration = 0.32,
		segments = 8,
		jitter = 1.15,
		thickness = 0.28,
		branches = 3,
	})
end

function EnemyVfx.spawnContactSurgeBurst(origin: Vector3, radius: number)
	local ground = Vector3.new(origin.X, 0.3, origin.Z)
	Vfx.pillar({
		position = ground,
		radius = math.min(radius * 0.32, 2.2),
		height = 18,
		color = CONTACT_CYAN,
		coreColor = CONTACT_CORE,
		duration = 0.32,
		rings = 2,
	})
	Vfx.ring({ position = ground, from = 1.0, to = radius * 1.35, color = CONTACT_RING, duration = 0.32, width = 0.8 })
	task.delay(0.06, function()
		Vfx.ring({
			position = ground + Vector3.new(0, 0.14, 0),
			from = 0.8,
			to = radius * 0.92,
			color = CONTACT_GOLD,
			duration = 0.24,
			width = 0.45,
			halo = false,
		})
	end)
	Vfx.flash({
		position = origin + Vector3.new(0, 1.8, 0),
		color = CONTACT_FLASH,
		range = radius * 3.0,
		brightness = 5.4,
		duration = 0.3,
	})
	Vfx.burst({
		position = origin + Vector3.new(0, 1.2, 0),
		color = CONTACT_CORE,
		fadeTo = CONTACT_BURST_END,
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
			color = if k % 3 == 0 then CONTACT_BOLT_GOLD else CONTACT_BOLT_CYAN,
			coreColor = CONTACT_BOLT_CORE,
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
		color = CONTACT_ZAP_COLOR,
		coreColor = CONTACT_BOLT_CORE,
		duration = 0.24,
		segments = 6,
		jitter = 1.25,
		thickness = 0.34,
		branches = 2,
	})
	Vfx.flash({ position = endP, color = CONTACT_ZAP_FLASH, range = 14, brightness = 3.8, duration = 0.18 })
	Vfx.burst({
		position = endP,
		color = CONTACT_CORE,
		fadeTo = CONTACT_ZAP_END,
		count = 14,
		speed = NumberRange.new(10, 22),
		lifetime = NumberRange.new(0.16, 0.3),
		size = 0.42,
		drag = 5,
	})
end

-- Predicador de Reliquias sacred sanctum seal + scrolling radiant blessing tethers to allies.
function EnemyVfx.spawnPreacherBuff(originPos: Vector3, allyPositions: { any })
	GroundAoE.playOneShot({
		preset = "preacherSanctum",
		center = Vector3.new(originPos.X, 0, originPos.Z),
		radius = 11.5,
		activeSeconds = 1.1,
		fadeSeconds = 0.75,
	})
	for _, allyPos in ipairs(allyPositions) do
		if typeof(allyPos) == "Vector3" then
			Vfx.tether({
				from = originPos,
				to = allyPos + Vector3.new(0, 1.8, 0),
				color = PREACHER_GOLD,
				coreColor = PREACHER_CORE,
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
				color = PREACHER_RING,
				duration = 0.36,
				width = 0.42,
			})
			Vfx.burst({
				position = allyPos + Vector3.new(0, 1.5, 0),
				color = PREACHER_BURST,
				fadeTo = PREACHER_BURST_END,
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
	GroundAoE.playOneShot({
		preset = "gargoyleDive",
		center = Vector3.new(origin.X, 0, origin.Z),
		radius = radius,
		activeSeconds = 0.55,
		fadeSeconds = 0.45,
	})
	Vfx.debris({
		origin = Vector3.new(origin.X, 0.5, origin.Z),
		count = 8,
		radius = radius * 0.4,
		color = GARGOYLE_STONE,
		accentColor = GARGOYLE_CRIMSON,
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
		color = JAILER_CHAIN_COLOR,
		coreColor = JAILER_CHAIN_CORE,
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
	GroundAoE.playOneShot({
		preset = "inquisitorShadow",
		center = Vector3.new(origin.X, 0, origin.Z),
		radius = 5.8,
		activeSeconds = 0.85,
		fadeSeconds = 0.65,
	})
	ImpactVfx.play("shadowPoof", origin + Vector3.new(0, 1.2, 0))
end

-- Refilled each frame: one `BulkMoveTo` costs less than half of a `CFrame` write per chunk.
local movedParts: { BasePart } = {}
local movedCFrames: { CFrame } = {}

-- Advance ballistic explosion shrapnel & toxic acid droplets with real gravity.
function EnemyVfx.stepBallistics(dt: number, clock: number)
	table.clear(movedParts)
	table.clear(movedCFrames)
	for i = #ballistics, 1, -1 do
		local c = ballistics[i]
		local u = (clock - c.startedAt) / math.max(c.duration, BALLISTIC_MIN_DURATION)
		if u >= 1 or not c.part.Parent then
			if c.part.Parent then
				c.part:Destroy()
			end
			table.remove(ballistics, i)
		else
			local cframe = c.cframe or c.part.CFrame
			local vel = c.velocity + Vector3.new(0, -c.gravity * dt, 0)
			local nextPos = cframe.Position + vel * dt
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
				cframe = CFrame.lookAt(nextPos, nextPos + vel)
				c.part.Size = Vector3.new(
					c.baseSize.X * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Y * (1 - u * BALLISTIC_STRETCH_SHRINK_XY),
					c.baseSize.Z * (1 - u * BALLISTIC_STRETCH_SHRINK_Z)
				)
			else
				cframe = cframe.Rotation + nextPos
				c.part.Size = c.baseSize * (1 - u * BALLISTIC_SHRINK)
			end
			c.part.Transparency = BALLISTIC_ALPHA + (1 - BALLISTIC_ALPHA) * (u * u)
			c.cframe = cframe
			table.insert(movedParts, c.part)
			table.insert(movedCFrames, cframe)
		end
	end
	if #movedParts > 0 then
		workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return EnemyVfx
