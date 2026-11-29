--[[
	The local player's own swing, dash and spin, drawn the instant they press — before the server
	has heard about it. Client-only parts: nobody else sees them, and nothing collides with them.

	Kept apart from CombatInput so the input code reads as decisions and this reads as visuals.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local CombatAudio = require(Shared.features.combat.CombatAudio)
local Classes = require(Shared.features.classes.Classes)

local Client = script:FindFirstAncestor("Client")
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.PlayerAnimator)
local SoundPlayer = require(script.Parent.SoundPlayer)

local Effects = {}

local chargeArcs: { Part }? = nil
local chargeAura: Part? = nil
local chargeOrb: Part? = nil
local chargeConn: RBXScriptConnection? = nil
local chargeSoundStop: (() -> ())? = nil
local activeBolts: { [number]: { model: Model, conn: RBXScriptConnection } } = {}
local lockArcs: { Part }? = nil
local lockCenterGlow: Part? = nil

local function flatUnit(direction: Vector3, fallback: Vector3?): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	return if flat.Magnitude > 1e-3 then flat.Unit else (fallback or Vector3.new(0, 0, -1))
end

local function ghost(size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.25
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Parent = workspace
	return part
end

-- Spawns a smooth tapered ellipsoid part (zero boxy or pointed edges) for silky arcs, trails,
-- shockwave rims, and energy streaks.
local function smoothPart(size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = workspace
	return part
end

type TweenedPartSpec = {
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	shape: Enum.PartType?,
	smooth: boolean?,
	transparency: number?,
	material: Enum.Material?,
	duration: number,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	goal: { [string]: any },
	lifetime: number?,
}

local function spawnTweenedPart(spec: TweenedPartSpec): Part
	local part = if spec.smooth
		then smoothPart(
			spec.size,
			spec.cframe,
			spec.color,
			if spec.transparency ~= nil then spec.transparency else 0.25
		)
		else ghost(spec.size, spec.cframe, spec.color, spec.shape)
	if spec.material then
		part.Material = spec.material
	end
	if not spec.smooth and spec.transparency ~= nil then
		part.Transparency = spec.transparency
	end
	local info =
		TweenInfo.new(spec.duration, spec.style or Enum.EasingStyle.Quad, spec.direction or Enum.EasingDirection.Out)
	TweenService:Create(part, info, spec.goal):Play()
	Debris:AddItem(part, spec.lifetime or (spec.duration + 0.04))
	return part
end

type HollowRingSpec = {
	position: Vector3,
	startRadius: number,
	endRadius: number,
	color: Color3,
	duration: number,
	thickness: number?,
	segCount: number?,
	driftY: number?,
}

-- A smooth expanding floor ring (Vfx.ring: curved Beams). It used to be `segCount` ellipsoids,
-- which read as a jagged polygon from the isometric camera; `segCount` is kept for callers.
local function smoothHollowRing(spec: HollowRingSpec)
	local startR = math.max(spec.startRadius, 0.75)
	Vfx.ring({
		position = spec.position,
		from = startR,
		to = math.max(spec.endRadius, startR + 0.5),
		color = spec.color,
		duration = spec.duration,
		width = (spec.thickness or 0.48) * 1.25,
		rise = spec.driftY,
	})
end

-- Soft, silky impact burst on confirmed hitstop: glowing core flash + translucent ForceField
-- ripple + smooth tapered radial spark streaks (zero flat cylinder discs).
function Effects.hitSpark(position: Vector3, tier: string, armored: boolean?)
	local scale = if tier == "heavy" then 1.55 elseif tier == "medium" then 1.2 else 0.9
	local coreColor = if armored then Color3.fromRGB(255, 225, 110) else Color3.fromRGB(255, 248, 220)
	local ringColor = if armored then Color3.fromRGB(110, 215, 255) else Color3.fromRGB(255, 165, 78)

	spawnTweenedPart({
		size = Vector3.one * (1.15 * scale),
		cframe = CFrame.new(position),
		color = coreColor,
		shape = Enum.PartType.Ball,
		transparency = 0.14,
		duration = 0.15,
		goal = { Size = Vector3.one * (2.8 * scale), Transparency = 1 },
	})

	spawnTweenedPart({
		size = Vector3.one * (1.5 * scale),
		cframe = CFrame.new(position),
		color = ringColor,
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = 0.2,
		duration = 0.2,
		goal = { Size = Vector3.one * (4.6 * scale), Transparency = 1 },
	})

	-- Sparks that fly, slow and drop rather than four rigid streaks, and a flash that lights the
	-- enemy that was struck.
	Vfx.burst({
		position = position,
		color = coreColor,
		fadeTo = ringColor,
		count = if tier == "heavy" then 22 elseif tier == "medium" then 14 else 9,
		speed = NumberRange.new(14 * scale, 30 * scale),
		lifetime = NumberRange.new(0.18, 0.38),
		size = 0.45 * scale,
		gravity = 40,
		drag = 5,
	})
	Vfx.flash({
		position = position,
		color = ringColor,
		range = 10 * scale,
		brightness = if tier == "heavy" then 4 else 2.5,
		duration = 0.18,
	})
end

-- Plays only the local attack pose (used when a lunge starts so the windup plays during the
-- step-in and the attack audio fires at impact).
function Effects.attackWindup(step: number)
	PlayerAnimator.playLocal("attack", step)
end

-- Sleek, translucent curved blade-trail crescent for basic 3-hit melee combos so every swing feels
-- silky and fluid without obstructing the camera.
local function spawnLightSlashArc(root: BasePart, direction: Vector3, step: number)
	local dir = flatUnit(direction)
	local isFinisher = step >= Config.COMBO_HITS
	local arcDeg = if isFinisher then 135 else 102
	local radius = if isFinisher then 5.2 else 4.3
	local roll = if step == 1 then math.rad(22) elseif step == 2 then math.rad(-22) else math.rad(4)
	local outerColor = if isFinisher then Color3.fromRGB(255, 195, 95) else Color3.fromRGB(175, 225, 255)
	local coreColor = if isFinisher then Color3.fromRGB(255, 248, 215) else Color3.fromRGB(240, 250, 255)
	local duration = if isFinisher then 0.2 else 0.16

	local halfSpan = math.rad(arcDeg * 0.5)
	local segCount = 6
	local stepRad = (halfSpan * 2) / math.max(segCount - 1, 1)
	local origin = root.Position + Vector3.new(0, 0.15, 0)
	local baseCf = CFrame.lookAt(origin, origin + dir) * CFrame.Angles(0, 0, roll)

	for i = 1, segCount do
		local frac = (i - 1) / math.max(segCount - 1, 1)
		local theta = -halfSpan + frac * (halfSpan * 2)
		local taper = math.max(math.sin(frac * math.pi), 0.18)
		local r0 = radius * 0.84
		local r1 = radius * 1.12
		local chord0 = r0 * stepRad * 1.48
		local chord1 = r1 * stepRad * 1.48

		local cf0 = baseCf * CFrame.new(math.sin(theta) * r0, 0, -math.cos(theta) * r0) * CFrame.Angles(0, -theta, 0)
		local cf1 = baseCf * CFrame.new(math.sin(theta) * r1, 0, -math.cos(theta) * r1) * CFrame.Angles(0, -theta, 0)
		spawnTweenedPart({
			size = Vector3.new(chord0, 0.16 * taper + 0.05, (if isFinisher then 1.35 else 0.95) * taper),
			cframe = cf0,
			color = if frac > 0.3 and frac < 0.7 then coreColor else outerColor,
			smooth = true,
			transparency = if isFinisher then 0.22 else 0.34,
			duration = duration,
			goal = {
				Size = Vector3.new(chord1, 0.06, 0.24 * taper),
				CFrame = cf1,
				Transparency = 1,
			},
		})
	end
end

function Effects.slash(root: BasePart, direction: Vector3, step: number, animStarted: boolean?)
	-- Local player's own kit plays non-spatially (nil position) so it is always crisp regardless
	-- of camera distance or respawn timing; teammates receive a 3D broadcast from CombatService.
	SoundPlayer.play(CombatAudio.attackCue(step, Config.COMBO_HITS), nil, step)
	if not animStarted then
		PlayerAnimator.playLocal("attack", step)
	end
	if root and root.Parent then
		spawnLightSlashArc(root, direction, step)
	end
end

-- Local Support staff ranged cast feedback (the traveling energy orb itself is drawn from the
-- server's `staffBolt` broadcast so caster and teammates see one exact bolt).
function Effects.staffAttack(root: BasePart, direction: Vector3, step: number)
	SoundPlayer.play(CombatAudio.attackCue(step, Config.COMBO_HITS), nil, step)
	PlayerAnimator.playLocal("attack", step)
	local dir = flatUnit(direction)
	spawnTweenedPart({
		size = Vector3.one * (if step >= Config.COMBO_HITS then 1.9 else 1.25),
		cframe = CFrame.new(root.Position + dir * 2.2 + Vector3.new(0, 0.2, 0)),
		color = if step >= Config.COMBO_HITS then Color3.fromRGB(115, 255, 225) else Color3.fromRGB(90, 240, 175),
		shape = Enum.PartType.Ball,
		transparency = 0.2,
		duration = 0.16,
		goal = { Size = Vector3.one * 0.2, Transparency = 1 },
	})
end

-- Silky 360° whirlwind spin: twin opposing curved golden-amber blade ribbons + smooth hollow
-- floor shock ring + soft ForceField wind dome (zero flat solid pancake cylinder).
function Effects.spin(root: BasePart)
	local radius = Config.SPIN_RADIUS
	local origin = root.Position - Vector3.new(0, 1.8, 0)
	smoothHollowRing({
		position = origin,
		startRadius = 2.2,
		endRadius = radius,
		color = Color3.fromRGB(255, 200, 90),
		duration = 0.36,
		thickness = 0.55,
		segCount = 14,
	})
	-- Embers flung off the blades, flat and outward, so the whirl leaves something in the air.
	Vfx.burst({
		position = root.Position,
		color = Color3.fromRGB(255, 235, 150),
		fadeTo = Color3.fromRGB(255, 120, 40),
		count = 18,
		speed = NumberRange.new(18, 30),
		lifetime = NumberRange.new(0.25, 0.45),
		size = 0.5,
		spread = 70,
		drag = 4,
	})
	Vfx.flash({ position = root.Position, color = Color3.fromRGB(255, 190, 90), range = radius * 1.6, duration = 0.3 })

	spawnTweenedPart({
		size = Vector3.one * 3.2,
		cframe = CFrame.new(root.Position),
		color = Color3.fromRGB(255, 215, 120),
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = 0.32,
		duration = 0.34,
		goal = { Size = Vector3.one * (radius * 1.65), Transparency = 1 },
	})

	local model = Instance.new("Model")
	model.Name = "PlayerSpinRibbons"
	model.Parent = workspace

	local segs: { Part } = {}
	for i = 1, 12 do
		local segIdx = ((i - 1) % 6) + 1
		local color = if segIdx == 1
			then Color3.fromRGB(255, 250, 225)
			elseif segIdx <= 3 then Color3.fromRGB(255, 205, 90)
			else Color3.fromRGB(255, 130, 48)
		local p = smoothPart(Vector3.new(1.2, 0.22, 1.4), CFrame.new(root.Position), color, 0.14)
		p.Parent = model
		table.insert(segs, p)
	end

	local startedAt = os.clock()
	local duration = 0.36
	local segStep = math.rad(22)
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local u = elapsed / duration
		if u >= 1 or not model.Parent or not root.Parent then
			conn:Disconnect()
			model:Destroy()
			return
		end
		local pos = root.Position
		local baseAngle = elapsed * 20
		local curR = radius * (0.45 + 0.55 * (1 - (1 - u) * (1 - u)))
		local fade = if u > 0.55 then (u - 0.55) / 0.45 else 0
		for bladeIdx = 0, 1 do
			local bladeBase = baseAngle + bladeIdx * math.pi
			local tilt = if bladeIdx == 0 then 1 else -1
			for seg = 1, 6 do
				local p = segs[bladeIdx * 6 + seg]
				local a0 = bladeBase - (seg - 1) * segStep
				local a1 = bladeBase - seg * segStep
				local frac = (seg - 1) / 5
				local rSeg = curR * (1 - frac * 0.14)
				local pt0 = Vector3.new(
					pos.X + math.cos(a0) * rSeg,
					pos.Y + math.sin(a0) * 0.35 * tilt,
					pos.Z + math.sin(a0) * rSeg
				)
				local pt1 = Vector3.new(
					pos.X + math.cos(a1) * rSeg,
					pos.Y + math.sin(a1) * 0.35 * tilt,
					pos.Z + math.sin(a1) * rSeg
				)
				local mid = (pt0 + pt1) * 0.5
				local chord = math.max((pt1 - pt0).Magnitude * 1.38, 0.45)
				p.Size = Vector3.new(1.35 * (1 - frac * 0.65), 0.22 * (1 - frac * 0.5), chord)
				p.CFrame = CFrame.lookAt(mid, pt0) * CFrame.Angles(0, 0, math.rad(14 * tilt))
				p.Transparency = math.clamp(0.1 + frac * 0.65 + fade * 0.85, 0, 1)
			end
		end
	end)

	SoundPlayer.play("playerSpin")
	PlayerAnimator.playLocal("spin")
end

-- Client-only DMC-style ground lock-on indicator beneath the currently locked enemy body:
-- 4 smooth curved orbiting bracket arcs + faint ForceField floor sheen (hollow center, no flat
-- solid pancake). Parented directly to `workspace` so target picking never latches onto it.
function Effects.updateLockIndicator(targetBody: BasePart?)
	if not targetBody or not targetBody:IsDescendantOf(workspace) then
		if lockArcs then
			for _, seg in ipairs(lockArcs) do
				if seg.Parent then
					seg:Destroy()
				end
			end
			lockArcs = nil
		end
		if lockCenterGlow then
			lockCenterGlow:Destroy()
			lockCenterGlow = nil
		end
		return
	end

	local arcs: { Part }
	if lockArcs then
		arcs = lockArcs
	else
		arcs = {}
		for i = 1, 8 do
			local isOuter = i <= 4
			local col = if isOuter then Color3.fromRGB(255, 92, 92) else Color3.fromRGB(255, 228, 120)
			local seg = smoothPart(Vector3.new(0.28, 0.14, 1.4), CFrame.identity, col, 0.25)
			seg.Name = `TargetLockArc_{i}`
			table.insert(arcs, seg)
		end
		lockArcs = arcs
	end

	local glow = lockCenterGlow
	if not glow or not glow.Parent then
		local created = smoothPart(Vector3.new(2, 0.08, 2), CFrame.identity, Color3.fromRGB(255, 110, 95), 0.78)
		created.Material = Enum.Material.ForceField
		created.Name = "TargetLockGlow"
		glow = created
		lockCenterGlow = created
	end

	local pos = targetBody.Position
	local baseRadius = math.max(targetBody.Size.X, targetBody.Size.Z) * 0.5
	local t = os.clock()
	local pulse = 0.16 * math.sin(t * 9)
	local outerR = baseRadius + 1.15 + pulse
	local innerR = baseRadius + 0.55 - pulse * 0.5
	local floorY = math.max(pos.Y - targetBody.Size.Y * 0.5 + 0.16, 0.16)

	for i = 1, 4 do
		local outerSeg = arcs[i]
		if outerSeg and outerSeg.Parent then
			local a = t * 2.2 + (i - 1) * (math.pi * 0.5)
			local pt = Vector3.new(pos.X + math.cos(a) * outerR, floorY, pos.Z + math.sin(a) * outerR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			outerSeg.Size = Vector3.new(0.34, 0.16, math.max(outerR * 0.92, 1.6))
			outerSeg.CFrame = CFrame.lookAt(pt, pt + tangent)
			outerSeg.Transparency = 0.24
		end
		local innerSeg = arcs[i + 4]
		if innerSeg and innerSeg.Parent then
			local a = -t * 3.0 + (i - 1) * (math.pi * 0.5) + math.pi * 0.25
			local pt = Vector3.new(pos.X + math.cos(a) * innerR, floorY + 0.04, pos.Z + math.sin(a) * innerR)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			innerSeg.Size = Vector3.new(0.24, 0.12, math.max(innerR * 0.78, 1.15))
			innerSeg.CFrame = CFrame.lookAt(pt, pt + tangent)
			innerSeg.Transparency = 0.18
		end
	end
	if glow and glow.Parent then
		local diam = outerR * 1.95
		glow.Size = Vector3.new(diam, 0.1, diam)
		glow.CFrame = CFrame.new(pos.X, floorY - 0.02, pos.Z)
	end
end

-- Spawns a translucent neon silhouette echo of a character's current pose (clean afterimage wake).
local function spawnCharacterEcho(character: Model, tint: Color3, startTransparency: number, fadeSeconds: number)
	local folder = Instance.new("Model")
	folder.Name = "AbilityEcho"
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" and desc.Transparency < 0.9 then
			local copy = Instance.new("Part")
			if desc:IsA("Part") then
				copy.Shape = desc.Shape
			end
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			copy.CastShadow = false
			copy.Material = Enum.Material.Neon
			copy.Color = tint
			copy.Transparency = startTransparency
			copy.Size = desc.Size
			copy.CFrame = desc.CFrame
			copy.Parent = folder
			TweenService:Create(
				copy,
				TweenInfo.new(fadeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Transparency = 1 }
			):Play()
		end
	end
	folder.Parent = workspace
	Debris:AddItem(folder, fadeSeconds + 0.05)
end

-- Sleek evasive dash VFX: translucent icy-cyan silhouette echoes + tapered wind ribbon Trail
-- (zero rectangular blocks).
function Effects.dash(root: BasePart)
	local character = root.Parent
	local duration = Config.DASH_DURATION

	if character and character:IsA("Model") then
		spawnCharacterEcho(character, Color3.fromRGB(120, 215, 255), 0.5, 0.22)
		task.delay(duration * 0.48, function()
			if character.Parent then
				spawnCharacterEcho(character, Color3.fromRGB(75, 185, 255), 0.6, 0.2)
			end
		end)
	end

	if root.Parent then
		local topAtt = Instance.new("Attachment")
		topAtt.Position = Vector3.new(0, 1.2, 0)
		topAtt.Parent = root

		local botAtt = Instance.new("Attachment")
		botAtt.Position = Vector3.new(0, -1.2, 0)
		botAtt.Parent = root

		local trail = Instance.new("Trail")
		trail.Attachment0 = topAtt
		trail.Attachment1 = botAtt
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(215, 245, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 205, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(65, 145, 255)),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(1, 0.05),
		})
		trail.Lifetime = 0.2
		trail.LightEmission = 1
		trail.Parent = root

		task.delay(duration + 0.02, function()
			if trail.Parent then
				trail.Enabled = false
			end
		end)
		Debris:AddItem(trail, duration + 0.26)
		Debris:AddItem(topAtt, duration + 0.26)
		Debris:AddItem(botAtt, duration + 0.26)
	end

	SoundPlayer.play("playerDash")
	PlayerAnimator.playLocal("dash")
end

-- Soft billowing air-ring + gentle wind-cloud puffs when triggering the Double Jump passive.
function Effects.doubleJump(root: BasePart)
	local origin = root.Position - Vector3.new(0, 2.2, 0)
	smoothHollowRing({
		position = origin,
		startRadius = 1.0,
		endRadius = 3.8,
		color = Color3.fromRGB(145, 232, 255),
		duration = 0.28,
		thickness = 0.36,
		segCount = 12,
		driftY = -0.75,
	})

	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2 + math.random() * 0.35
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		spawnTweenedPart({
			size = Vector3.one * (0.65 + math.random() * 0.3),
			cframe = CFrame.new(origin + dir * 0.9),
			color = if i % 2 == 0 then Color3.fromRGB(230, 250, 255) else Color3.fromRGB(130, 225, 255),
			shape = Enum.PartType.Ball,
			transparency = 0.34,
			duration = 0.26,
			goal = {
				Position = origin + dir * (2.6 + math.random() * 0.8) - Vector3.new(0, 0.9, 0),
				Size = Vector3.one * 1.45,
				Transparency = 1,
			},
		})
	end

	SoundPlayer.play("doubleJump")
end

-- Role-tinted smooth orbiting energy arcs + soft ForceField floor sheen (and arcane orb for
-- Support) while charging Heavy Attack.
function Effects.startCharge(root: BasePart, classId: string?)
	Effects.stopCharge()
	local startedAt = os.clock()
	local duration = math.max(Config.HEAVY_CHARGE_SECONDS - Config.HEAVY_CHARGE_DELAY, 0.1)
	local startColor, endColor = Color3.fromRGB(255, 175, 55), Color3.fromRGB(255, 95, 30)
	if classId == "tank" then
		startColor, endColor = Color3.fromRGB(110, 185, 255), Color3.fromRGB(255, 200, 75)
	elseif classId == "dps" then
		startColor, endColor = Color3.fromRGB(255, 75, 130), Color3.fromRGB(255, 35, 75)
	elseif classId == "support" then
		startColor, endColor = Color3.fromRGB(80, 240, 165), Color3.fromRGB(90, 230, 255)
	end

	local arcs: { Part } = {}
	for i = 1, 6 do
		local seg = smoothPart(Vector3.new(0.32, 0.16, 1.6), CFrame.new(root.Position), startColor, 0.42)
		seg.Name = `ChargeArc_{i}`
		table.insert(arcs, seg)
	end
	chargeArcs = arcs

	local aura =
		smoothPart(Vector3.new(4.2, 0.12, 4.2), CFrame.new(root.Position - Vector3.new(0, 2.45, 0)), startColor, 0.78)
	aura.Material = Enum.Material.ForceField
	aura.Name = "ChargeFloorSheen"
	local motes = Instance.new("ParticleEmitter")
	motes.Color = ColorSequence.new(startColor, endColor)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	motes.Lifetime = NumberRange.new(0.35, 0.6)
	motes.Speed = NumberRange.new(4, 8)
	motes.SpreadAngle = Vector2.new(20, 20)
	motes.Rate = 22
	motes.LightEmission = 0.9
	motes.Parent = aura
	chargeAura = aura

	local orb: Part? = nil
	if classId == "support" then
		local supportOrb = ghost(
			Vector3.one * 0.8,
			CFrame.new(root.Position + Vector3.new(0, 3.2, 0)),
			Color3.fromRGB(130, 255, 225),
			Enum.PartType.Ball
		)
		supportOrb.Transparency = 0.25
		orb = supportOrb
		chargeOrb = supportOrb
	end
	chargeSoundStop = SoundPlayer.play("playerHeavyCharge")

	chargeConn = RunService.RenderStepped:Connect(function()
		if not aura.Parent or not root.Parent then
			Effects.stopCharge()
			return
		end
		local elapsed = os.clock() - startedAt
		local progress = math.clamp(elapsed / duration, 0, 1)
		local pulse = 0.28 * math.sin(elapsed * (7 + progress * 10))
		local radius = 2.3 + progress * 1.9 + pulse
		local tint = startColor:Lerp(endColor, progress)
		local floorPos = root.Position - Vector3.new(0, 2.42, 0)

		aura.Size = Vector3.new(radius * 2, 0.12, radius * 2)
		aura.CFrame = CFrame.new(floorPos)
		aura.Color = tint
		aura.Transparency = 0.84 - progress * 0.24

		for i, seg in ipairs(arcs) do
			if seg.Parent then
				local a = elapsed * (3.6 + progress * 4.2) + (i / 6) * math.pi * 2
				local pt =
					Vector3.new(floorPos.X + math.cos(a) * radius, floorPos.Y + 0.08, floorPos.Z + math.sin(a) * radius)
				local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				seg.Size = Vector3.new(0.28 + progress * 0.16, 0.16 + progress * 0.08, radius * 0.88)
				seg.CFrame = CFrame.lookAt(pt, pt + tangent)
				seg.Color = tint
				seg.Transparency = 0.5 - progress * 0.34
			end
		end
		if orb and orb.Parent then
			local dir = flatUnit(root.CFrame.LookVector)
			local s = 0.8 + progress * 2.0 + math.sin(elapsed * 18) * 0.18
			orb.Size = Vector3.one * s
			orb.Position = root.Position + dir * 2.2 + Vector3.new(0, 1.5 + progress * 0.8, 0)
			orb.Color = startColor:Lerp(Color3.fromRGB(220, 255, 255), progress * 0.6)
			orb.Transparency = 0.35 - progress * 0.25
		end
	end)
end

function Effects.stopCharge()
	if chargeSoundStop then
		chargeSoundStop()
		chargeSoundStop = nil
	end
	if chargeConn then
		chargeConn:Disconnect()
		chargeConn = nil
	end
	if chargeArcs then
		for _, seg in ipairs(chargeArcs) do
			if seg.Parent then
				seg:Destroy()
			end
		end
		chargeArcs = nil
	end
	if chargeAura then
		chargeAura:Destroy()
		chargeAura = nil
	end
	if chargeOrb then
		chargeOrb:Destroy()
		chargeOrb = nil
	end
end

type CrescentArcSpec = {
	origin: Vector3,
	dir: Vector3,
	rollRad: number,
	range: number,
	arcDeg: number,
	outerColor: Color3,
	coreColor: Color3,
	duration: number,
}

-- Helper: curved razor crescent cleave built from smooth tapered ellipsoids (zero boxes).
local function spawnCrescentArc(spec: CrescentArcSpec)
	local arcModel = Instance.new("Model")
	arcModel.Name = "HeavyCleaveArc"
	arcModel.Parent = workspace

	local halfSpan = math.rad(math.min(spec.arcDeg * 0.46, 76))
	local segmentCount = 9
	local startRadius = 3.0
	local endRadius = spec.range * 0.96
	local baseCf = CFrame.lookAt(
		Vector3.new(spec.origin.X, spec.origin.Y - 0.25, spec.origin.Z),
		Vector3.new(spec.origin.X + spec.dir.X, spec.origin.Y - 0.25, spec.origin.Z + spec.dir.Z)
	) * CFrame.Angles(0, 0, spec.rollRad)
	local stepRad = (halfSpan * 2) / math.max(segmentCount - 1, 1)

	type ArcSeg = { outer: Part, core: Part, theta: number, taper: number }
	local segs: { ArcSeg } = {}
	for i = 1, segmentCount do
		local frac = (i - 1) / math.max(segmentCount - 1, 1)
		local theta = -halfSpan + frac * (halfSpan * 2)
		local taper = math.max(math.cos(theta * 1.15), 0.16)

		local outer = smoothPart(Vector3.new(1, 0.36, 1), CFrame.identity, spec.outerColor, 0.16)
		outer.Parent = arcModel
		local core = smoothPart(Vector3.new(1, 0.16, 1), CFrame.identity, spec.coreColor, 0.04)
		core.Parent = arcModel

		table.insert(segs, { outer = outer, core = core, theta = theta, taper = taper })
	end

	local function placeArc(radius: number, fade: number)
		local chord = radius * stepRad * 1.42
		for _, seg in ipairs(segs) do
			local lx = math.sin(seg.theta) * radius
			local lz = -math.cos(seg.theta) * radius
			local segCf = baseCf * CFrame.new(lx, 0, lz) * CFrame.Angles(0, -seg.theta, 0)
			seg.outer.Size = Vector3.new(chord, 0.42 * seg.taper + 0.1, 2.35 * seg.taper)
			seg.outer.CFrame = segCf
			seg.outer.Transparency = 0.16 + 0.84 * fade

			seg.core.Size = Vector3.new(chord * 0.94, 0.18 * seg.taper + 0.06, 1.05 * seg.taper)
			seg.core.CFrame = segCf * CFrame.new(0, 0.02, -0.35 * seg.taper)
			seg.core.Transparency = 0.04 + 0.96 * fade
		end
	end

	placeArc(startRadius, 0)

	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - startedAt) / spec.duration
		if u >= 1 or not arcModel.Parent then
			conn:Disconnect()
			arcModel:Destroy()
			return
		end
		local ease = 1 - (1 - u) * (1 - u)
		local radius = startRadius + (endRadius - startRadius) * ease
		local fade = if u > 0.35 then (u - 0.35) / 0.65 else 0
		placeArc(radius, fade)
	end)
end

-- Tank heavy: greatsword seismic ground slam (double hollow shockwaves + ForceField dome +
-- smooth smash pillar + radial seismic streaks).
local function tankHeavyVfx(_root: BasePart, origin: Vector3, dir: Vector3)
	local impact = origin + dir * Config.TANK_HEAVY_OFFSET
	local ground = Vector3.new(impact.X, 0.24, impact.Z)
	local r = Config.TANK_HEAVY_RADIUS

	smoothHollowRing({
		position = ground,
		startRadius = 1.8,
		endRadius = r,
		color = Color3.fromRGB(255, 195, 70),
		duration = 0.38,
		thickness = 0.65,
		segCount = 14,
	})
	smoothHollowRing({
		position = ground + Vector3.new(0, 0.08, 0),
		startRadius = 1.4,
		endRadius = r * 0.72,
		color = Color3.fromRGB(115, 195, 255),
		duration = 0.3,
		thickness = 0.48,
		segCount = 12,
	})

	spawnTweenedPart({
		size = Vector3.one * 3.0,
		cframe = CFrame.new(ground + Vector3.new(0, 0.8, 0)),
		color = Color3.fromRGB(255, 205, 95),
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = 0.24,
		duration = 0.34,
		goal = { Size = Vector3.one * (r * 1.55), Transparency = 1 },
	})

	spawnTweenedPart({
		size = Vector3.new(2.8, 6.2, 2.8),
		cframe = CFrame.new(ground + Vector3.new(0, 2.8, 0)),
		color = Color3.fromRGB(255, 238, 175),
		smooth = true,
		transparency = 0.22,
		duration = 0.28,
		goal = { Size = Vector3.new(0.35, 9.6, 0.35), Transparency = 1 },
	})

	-- Radial smooth seismic sparks flying outward from the greatsword slam point.
	for i = 1, 10 do
		local angle = (i / 10) * math.pi * 2 + math.random() * 0.25
		local outDir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local startP = ground + outDir * 1.8 + Vector3.new(0, 0.45, 0)
		local dest = ground + outDir * (r * 0.88) + Vector3.new(0, 1.8 + math.random() * 1.4, 0)
		spawnTweenedPart({
			size = Vector3.new(0.45, 0.45, 1.4),
			cframe = CFrame.lookAt(startP, dest),
			color = if i % 2 == 0 then Color3.fromRGB(255, 200, 80) else Color3.fromRGB(140, 205, 255),
			smooth = true,
			transparency = 0.15,
			duration = 0.32,
			goal = {
				CFrame = CFrame.lookAt(dest, dest + outDir),
				Size = Vector3.new(0.12, 0.12, 0.4),
				Transparency = 1,
			},
		})
	end
end

-- DPS heavy: twin crimson-magenta diagonal X-shaped crescent slashes with rapid follow-up echo.
local function dpsHeavyVfx(root: BasePart, origin: Vector3, dir: Vector3)
	local character = root.Parent
	if character and character:IsA("Model") then
		spawnCharacterEcho(character, Color3.fromRGB(255, 55, 105), 0.48, 0.26)
	end
	spawnCrescentArc({
		origin = origin,
		dir = dir,
		rollRad = math.rad(36),
		range = Config.DPS_HEAVY_RANGE,
		arcDeg = Config.DPS_HEAVY_ARC,
		outerColor = Color3.fromRGB(255, 45, 95),
		coreColor = Color3.fromRGB(255, 230, 240),
		duration = 0.24,
	})
	task.delay(Config.DPS_HEAVY_SECOND_DELAY, function()
		local currentOrigin = if root.Parent then root.Position else origin
		spawnCrescentArc({
			origin = currentOrigin,
			dir = dir,
			rollRad = math.rad(-36),
			range = Config.DPS_HEAVY_RANGE * 1.06,
			arcDeg = Config.DPS_HEAVY_ARC,
			outerColor = Color3.fromRGB(235, 55, 215),
			coreColor = Color3.fromRGB(255, 240, 255),
			duration = 0.26,
		})
	end)
end

-- Support heavy: muzzle arcane release flash (the giant flying orb itself comes from `staffBolt` step 4).
local function supportHeavyVfx(_root: BasePart, origin: Vector3, dir: Vector3)
	spawnTweenedPart({
		size = Vector3.one * 3.2,
		cframe = CFrame.new(origin + dir * 2.2 + Vector3.new(0, 0.4, 0)),
		color = Color3.fromRGB(110, 255, 225),
		shape = Enum.PartType.Ball,
		transparency = 0.15,
		duration = 0.24,
		goal = { Size = Vector3.one * 0.4, Transparency = 1 },
	})
end

-- Default heavy: classic curved golden horizontal crescent cleave + hollow ground shock ring.
local function defaultHeavyVfx(_root: BasePart, origin: Vector3, dir: Vector3)
	local groundPos = origin - Vector3.new(0, 2.2, 0)
	smoothHollowRing({
		position = groundPos,
		startRadius = 2.2,
		endRadius = Config.HEAVY_ATTACK_RANGE * 0.84,
		color = Color3.fromRGB(255, 130, 52),
		duration = 0.28,
		thickness = 0.48,
		segCount = 12,
	})

	spawnCrescentArc({
		origin = origin,
		dir = dir,
		rollRad = 0,
		range = Config.HEAVY_ATTACK_RANGE,
		arcDeg = Config.HEAVY_ATTACK_ARC,
		outerColor = Color3.fromRGB(255, 130, 45),
		coreColor = Color3.fromRGB(255, 240, 165),
		duration = 0.26,
	})
end

type HeavyVfxFn = (root: BasePart, origin: Vector3, dir: Vector3) -> ()

local HEAVY_VFX: { [string]: HeavyVfxFn } = {
	tank = tankHeavyVfx,
	dps = dpsHeavyVfx,
	support = supportHeavyVfx,
}

function Effects.heavyAttack(root: BasePart, direction: Vector3, classId: string?, isLocal: boolean?)
	if isLocal ~= false then
		Effects.stopCharge()
	end
	local dir = flatUnit(direction)
	local origin = root.Position

	local runVfx = (if classId then HEAVY_VFX[classId] else nil) or defaultHeavyVfx
	runVfx(root, origin, dir)

	if isLocal ~= false then
		SoundPlayer.play("playerHeavyAttack")
		PlayerAnimator.playLocal("heavyAttack")
	end
end

-- DMC-style Stinger piercing thrust: leaves crisp character afterimage echoes, a silky tapered
-- ribbon trail, a slim needle-tip glint ahead of the blade, and faint floor skid marks (no boxes).
function Effects.stinger(root: BasePart, direction: Vector3, isLocal: boolean?)
	local dir = flatUnit(direction)
	local duration = Config.STINGER_DURATION
	local character = root.Parent

	-- Attach a clean, tapered ribbon Trail to the lunging character for the duration of the thrust.
	if root.Parent then
		local topAtt = Instance.new("Attachment")
		topAtt.Position = Vector3.new(0, 1.35, 0)
		topAtt.Parent = root

		local botAtt = Instance.new("Attachment")
		botAtt.Position = Vector3.new(0, -1.35, 0)
		botAtt.Parent = root

		local trail = Instance.new("Trail")
		trail.Attachment0 = topAtt
		trail.Attachment1 = botAtt
		trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 190)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 110, 60)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 40, 80)),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.6, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.05),
		})
		trail.Lifetime = 0.28
		trail.LightEmission = 1
		trail.FaceCamera = false
		trail.Parent = root

		task.delay(duration + 0.02, function()
			if trail.Parent then
				trail.Enabled = false
			end
		end)
		Debris:AddItem(trail, duration + 0.36)
		Debris:AddItem(topAtt, duration + 0.36)
		Debris:AddItem(botAtt, duration + 0.36)
	end

	-- Slim tapered energy needle gliding right at the blade tip during the thrust.
	local needle = smoothPart(
		Vector3.new(0.48, 0.48, 5.2),
		CFrame.lookAt(root.Position + dir * 3.0, root.Position + dir * 10),
		Color3.fromRGB(255, 225, 155),
		0.14
	)
	local halo = smoothPart(
		Vector3.new(1.15, 0.85, 6.2),
		CFrame.lookAt(root.Position + dir * 2.6, root.Position + dir * 10),
		Color3.fromRGB(255, 90, 55),
		0.48
	)

	-- Sample clean translucent silhouette echoes + faint floor skid marks along the thrust path.
	local startedAt = os.clock()
	local lastEchoAt = -1
	local echoIndex = 0
	local echoColors = {
		Color3.fromRGB(255, 145, 70),
		Color3.fromRGB(255, 90, 65),
		Color3.fromRGB(255, 60, 105),
	}

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= duration or not root.Parent then
			conn:Disconnect()
			TweenService:Create(
				needle,
				TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.08, 0.08, 7.5), Transparency = 1 }
			):Play()
			TweenService:Create(
				halo,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.2, 0.2, 8.5), Transparency = 1 }
			):Play()
			Debris:AddItem(needle, 0.18)
			Debris:AddItem(halo, 0.2)
			return
		end

		local curPos = root.Position
		local aimDir = flatUnit(root.CFrame.LookVector, dir)
		needle.CFrame = CFrame.lookAt(curPos + aimDir * 3.2, curPos + aimDir * 12)
		halo.CFrame = CFrame.lookAt(curPos + aimDir * 2.8, curPos + aimDir * 12)

		if elapsed - lastEchoAt >= 0.048 then
			lastEchoAt = elapsed
			echoIndex += 1
			local tint = echoColors[((echoIndex - 1) % #echoColors) + 1]
			if character and character:IsA("Model") then
				spawnCharacterEcho(character, tint, 0.52, 0.28)
			end
			-- Faint ground footprint / skid streak left behind the lunge.
			spawnTweenedPart({
				size = Vector3.new(0.85, 0.06, 2.8),
				cframe = CFrame.lookAt(curPos - Vector3.new(0, 2.45, 0), curPos - Vector3.new(0, 2.45, 0) + aimDir),
				color = tint,
				smooth = true,
				transparency = 0.55,
				duration = 0.32,
				goal = { Size = Vector3.new(0.3, 0.04, 3.6), Transparency = 1 },
			})
		end
	end)

	if isLocal ~= false then
		SoundPlayer.play("playerDash")
		SoundPlayer.play("playerAttackHeavy")
		PlayerAnimator.playLocal("stinger")
	end
end

-- DMC-style Over Drive channeling aura: sleek converging counter-rotating curved energy arcs
-- around the swordsman (zero solid neon discs).
function Effects.playOverDriveCharge(root: BasePart, duration: number)
	local startedAt = os.clock()
	local dur = math.max(duration, 0.1)
	local model = Instance.new("Model")
	model.Name = "OverDriveChargeAura"
	model.Parent = workspace

	local outerArcs: { Part } = {}
	local innerArcs: { Part } = {}
	for _ = 1, 4 do
		local o =
			smoothPart(Vector3.new(0.34, 0.18, 2.2), CFrame.new(root.Position), Color3.fromRGB(215, 65, 255), 0.38)
		o.Parent = model
		table.insert(outerArcs, o)
		local n =
			smoothPart(Vector3.new(0.24, 0.14, 1.4), CFrame.new(root.Position), Color3.fromRGB(255, 195, 255), 0.28)
		n.Parent = model
		table.insert(innerArcs, n)
	end

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= dur or not root.Parent or not model.Parent then
			conn:Disconnect()
			model:Destroy()
			return
		end
		local p = math.clamp(elapsed / dur, 0, 1)
		local floorY = root.Position.Y - 2.4
		local outerR = 3.8 - p * 1.6 + math.sin(elapsed * 26) * 0.28
		local innerR = 1.3 + p * 1.8 + math.cos(elapsed * 30) * 0.18
		local outerCol = Color3.fromRGB(255, math.round(65 + p * 85), math.round(245 - p * 165))
		for i = 1, 4 do
			local oa = elapsed * (5.2 + p * 4.5) + (i - 1) * (math.pi * 0.5)
			local opt =
				Vector3.new(root.Position.X + math.cos(oa) * outerR, floorY, root.Position.Z + math.sin(oa) * outerR)
			local otan = Vector3.new(-math.sin(oa), 0, math.cos(oa))
			outerArcs[i].Size = Vector3.new(0.32, 0.18, outerR * 1.05)
			outerArcs[i].CFrame = CFrame.lookAt(opt, opt + otan)
			outerArcs[i].Color = outerCol
			outerArcs[i].Transparency = 0.48 - p * 0.28

			local ia = -elapsed * (6.8 + p * 5.0) + (i - 1) * (math.pi * 0.5) + math.pi * 0.25
			local ipt = Vector3.new(
				root.Position.X + math.cos(ia) * innerR,
				floorY + 0.08,
				root.Position.Z + math.sin(ia) * innerR
			)
			local itan = Vector3.new(-math.sin(ia), 0, math.cos(ia))
			innerArcs[i].Size = Vector3.new(0.24, 0.14, innerR * 0.95)
			innerArcs[i].CFrame = CFrame.lookAt(ipt, ipt + itan)
			innerArcs[i].Transparency = 0.42 - p * 0.24
		end
	end)
end

-- Curved razor-sharp DMC Over Drive crescent energy slash rocketing downrange (composed of
-- smooth tapered ellipsoid arc segments + silky Trail ribbon — zero rectangular blocks).
function Effects.overDriveWave(origin: Vector3, direction: Vector3, waveIndex: number)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	local dir = flat.Unit
	local range = Config.OVERDRIVE_WAVE_RANGE
	local isFinal = waveIndex >= Config.OVERDRIVE_WAVES
	local scale = if isFinal then 1.32 else (0.94 + waveIndex * 0.08)
	-- Wave 1: diagonal right slash, Wave 2: diagonal left slash, Wave 3: towering vertical cleave.
	local roll = if waveIndex == 1 then math.rad(34) elseif waveIndex == 2 then math.rad(-34) else math.rad(6)
	local primaryColor = if isFinal
		then Color3.fromRGB(255, 65, 95)
		elseif waveIndex == 2 then Color3.fromRGB(255, 75, 200)
		else Color3.fromRGB(185, 70, 255)
	local coreColor = if isFinal then Color3.fromRGB(255, 240, 150) else Color3.fromRGB(255, 225, 255)

	local arcRadius = 4.6 * scale
	local halfSpan = math.rad(58)
	local segmentCount = 7
	local travelTime = 0.46

	local waveModel = Instance.new("Model")
	waveModel.Name = "OverDriveCrescent"
	waveModel.Parent = workspace

	-- Invisible anchor carrier for the crescent's silky ribbon Trail from upper tip to lower tip.
	local carrier = Instance.new("Part")
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanQuery = false
	carrier.CanTouch = false
	carrier.CastShadow = false
	carrier.Transparency = 1
	carrier.Size = Vector3.one * 0.2
	carrier.Parent = waveModel

	local topTip = Instance.new("Attachment")
	topTip.Position = Vector3.new(0, math.sin(halfSpan) * arcRadius * 0.92, (1 - math.cos(halfSpan)) * arcRadius)
	topTip.Parent = carrier

	local botTip = Instance.new("Attachment")
	botTip.Position = Vector3.new(0, -math.sin(halfSpan) * arcRadius * 0.92, (1 - math.cos(halfSpan)) * arcRadius)
	botTip.Parent = carrier

	local trail = Instance.new("Trail")
	trail.Attachment0 = topTip
	trail.Attachment1 = botTip
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, coreColor),
		ColorSequenceKeypoint.new(0.35, primaryColor),
		ColorSequenceKeypoint.new(1, primaryColor),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.65, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 0.16
	trail.LightEmission = 1
	trail.Parent = carrier

	-- Build the smooth curved crescent moon slash: 7 overlapping tapered razor ellipsoids (outer
	-- glow + incandescent leading cutting edge), widest at the bow and needle-sharp at both tips.
	type Segment = {
		outer: Part,
		core: Part,
		localCf: CFrame,
	}
	local segments: { Segment } = {}
	local stepRad = (halfSpan * 2) / math.max(segmentCount - 1, 1)
	local segChord = arcRadius * stepRad * 1.48

	for i = 1, segmentCount do
		local frac = (i - 1) / math.max(segmentCount - 1, 1) -- 0..1
		local theta = -halfSpan + frac * (halfSpan * 2)
		-- Smooth bell taper: full depth in the center of the crescent, razor-thin at both tips.
		local taper = math.max(math.cos(theta * 1.35), 0.18)
		local localY = math.sin(theta) * arcRadius
		local localZ = (1 - math.cos(theta)) * arcRadius
		-- Tilt each segment tangent to the curve in the Y-Z plane (leading bow faces -Z).
		local localCf = CFrame.new(0, localY, localZ) * CFrame.Angles(-theta, 0, 0)

		local outer =
			smoothPart(Vector3.new(0.28 * scale, segChord, 2.3 * scale * taper), CFrame.identity, primaryColor, 0.18)
		outer.Parent = waveModel

		local core = smoothPart(
			Vector3.new(0.14 * scale, segChord * 0.94, 1.05 * scale * taper),
			CFrame.identity,
			coreColor,
			0.04
		)
		core.Parent = waveModel

		table.insert(segments, {
			outer = outer,
			core = core,
			localCf = localCf,
		})
	end

	-- Position immediately on frame 0 so the Trail never stretches from world origin.
	local function placeAt(distance: number, fade: number)
		local pos = origin + dir * distance + Vector3.new(0, 0.35, 0)
		local baseCf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, 0, roll)
		carrier.CFrame = baseCf
		for _, seg in ipairs(segments) do
			local worldCf = baseCf * seg.localCf
			seg.outer.CFrame = worldCf
			seg.core.CFrame = worldCf * CFrame.new(0, 0, -0.35 * scale)
			if fade > 0 then
				seg.outer.Transparency = 0.18 + 0.82 * fade
				seg.core.Transparency = 0.04 + 0.96 * fade
			end
		end
	end

	placeAt(3.0, 0)

	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local u = (os.clock() - startedAt) / travelTime
		if u >= 1 or not waveModel.Parent then
			conn:Disconnect()
			trail.Enabled = false
			for _, seg in ipairs(segments) do
				seg.outer.Transparency = 1
				seg.core.Transparency = 1
			end
			Debris:AddItem(waveModel, 0.2)
			return
		end
		-- Explosive initial slash velocity easing smoothly across the arena.
		local ease = 1 - (1 - u) * (1 - u)
		local dist = 3.0 + (range - 3.0) * ease
		local fade = if u > 0.62 then (u - 0.62) / 0.38 else 0
		placeAt(dist, fade)
	end)
end

--=============================================================================
-- Class abilities (plans/gdd/systems.md, "Clases")
--
-- Drawn from the server's CombatVfx broadcast, the caster included, so every player sees the same
-- thing and the caster never sees it twice. The caster's own pose is the one local part.
--=============================================================================

function Effects.classAbilityLocal(abilityId: string)
	if abilityId == "execute" then
		PlayerAnimator.playLocal("attack", Config.COMBO_HITS)
	elseif
		abilityId == "taunt"
		or abilityId == "bulwark"
		or abilityId == "healPulse"
		or abilityId == "protectField"
		or abilityId == "shockwave"
	then
		PlayerAnimator.playLocal(abilityId)
	end
end

local function rootOfPlayer(target: any): BasePart?
	if typeof(target) ~= "Instance" or not target:IsA("Player") then
		return nil
	end
	local character = target.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- A silky hollow expanding ring on the floor plus subtle ForceField pulse: reads area abilities
-- crisply without ever drawing a flat solid neon pancake.
local function floorRing(position: Vector3, radius: number, color: Color3, seconds: number)
	local ground = Vector3.new(position.X, 0.22, position.Z)
	smoothHollowRing({
		position = ground,
		startRadius = math.min(1.4, radius * 0.2),
		endRadius = radius,
		color = color,
		duration = seconds,
		thickness = 0.46,
		segCount = 14,
	})

	spawnTweenedPart({
		size = Vector3.new(2.2, 0.14, 2.2),
		cframe = CFrame.new(ground),
		color = color,
		smooth = true,
		material = Enum.Material.ForceField,
		transparency = 0.62,
		duration = seconds,
		goal = { Size = Vector3.new(radius * 2, 0.1, radius * 2), Transparency = 1 },
		lifetime = seconds + 0.05,
	})
end

type AuraShellSpec = {
	root: BasePart,
	name: string,
	color: Color3,
	transparency: number,
	diameter: number,
	seconds: number,
}

-- Welds a translucent ForceField sphere around a player's root that fades out cleanly at expiry.
local function spawnAuraShell(spec: AuraShellSpec)
	local shell = Instance.new("Part")
	shell.Name = spec.name
	shell.Shape = Enum.PartType.Ball
	shell.Anchored = false
	shell.Massless = true
	shell.CanCollide = false
	shell.CanQuery = false
	shell.CanTouch = false
	shell.CastShadow = false
	shell.Material = Enum.Material.ForceField
	shell.Color = spec.color
	shell.Transparency = spec.transparency
	shell.Size = Vector3.one * spec.diameter
	shell.CFrame = spec.root.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = spec.root
	weld.Part1 = shell
	weld.Parent = shell
	shell.Parent = spec.root.Parent
	task.delay(math.max(spec.seconds - 0.35, 0), function()
		if shell.Parent then
			TweenService:Create(shell, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		end
	end)
	Debris:AddItem(shell, spec.seconds)
end

-- Tank War Cry: triple expanding golden-amber & crimson sonic roar rings + rising shock halo.
local function tauntVfx(target: any, radius: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	local origin = root.Position
	floorRing(origin, radius, Color3.fromRGB(255, 175, 55), 0.45)
	task.delay(0.09, function()
		floorRing(origin, radius * 0.88, Color3.fromRGB(255, 85, 65), 0.42)
	end)
	task.delay(0.18, function()
		floorRing(origin, radius * 0.65, Color3.fromRGB(255, 235, 130), 0.38)
	end)
	-- The roar's breath: hot embers thrown up and out, and the floor lit orange for a beat.
	Vfx.burst({
		position = origin + Vector3.new(0, 1, 0),
		color = Color3.fromRGB(255, 220, 120),
		fadeTo = Color3.fromRGB(255, 70, 40),
		count = 26,
		speed = NumberRange.new(16, 32),
		lifetime = NumberRange.new(0.35, 0.6),
		size = 0.6,
		spread = 80,
		gravity = 18,
		drag = 3,
	})
	Vfx.flash({ position = origin, color = Color3.fromRGB(255, 140, 50), range = radius * 1.8, brightness = 4, duration = 0.4 })
	spawnTweenedPart({
		size = Vector3.one * 3.5,
		cframe = CFrame.new(origin),
		color = Color3.fromRGB(255, 200, 80),
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = 0.25,
		duration = 0.38,
		goal = { Size = Vector3.one * (radius * 1.4), Transparency = 1 },
	})
end

-- Tank Muralla (-75% all incoming damage): sleek pulsing armored ForceField shell hugging the Tank.
local function bulwarkVfx(target: any, seconds: number)
	local root = rootOfPlayer(target)
	if not root then
		return
	end
	floorRing(root.Position, 7.5, Color3.fromRGB(115, 190, 255), 0.36)
	-- Plates locking on: steel-blue shards drawn up around the body.
	Vfx.burst({
		position = root.Position - Vector3.new(0, 1.5, 0),
		color = Color3.fromRGB(215, 240, 255),
		fadeTo = Color3.fromRGB(70, 150, 255),
		count = 16,
		speed = NumberRange.new(6, 12),
		lifetime = NumberRange.new(0.4, 0.7),
		size = 0.55,
		spread = 35,
		gravity = -6,
		drag = 2,
	})
	Vfx.flash({ position = root.Position, color = Color3.fromRGB(110, 185, 255), range = 14, duration = 0.35 })
	spawnAuraShell({
		root = root,
		name = "BulwarkAura",
		color = Color3.fromRGB(125, 200, 255),
		transparency = 0.18,
		diameter = 7.2,
		seconds = seconds,
	})
end

-- Damage Boomerang Daggers: twin spinning glowing blades flying out and curving back to the caster.
local function boomerangVfx(caster: any, startPos: Vector3, apexPos: Vector3)
	local model = Instance.new("Model")
	model.Name = "BoomerangDaggers"
	model.Parent = workspace

	local hub = Instance.new("Part")
	hub.Anchored = true
	hub.CanCollide = false
	hub.CanQuery = false
	hub.CanTouch = false
	hub.CastShadow = false
	hub.Transparency = 1
	hub.Size = Vector3.one * 0.2
	hub.CFrame = CFrame.new(startPos)
	hub.Parent = model

	local bladeA = smoothPart(Vector3.new(0.38, 0.2, 4.4), CFrame.new(startPos), Color3.fromRGB(255, 65, 110), 0.08)
	bladeA.Parent = model
	local bladeB = smoothPart(Vector3.new(4.4, 0.2, 0.38), CFrame.new(startPos), Color3.fromRGB(255, 195, 225), 0.08)
	bladeB.Parent = model
	local arcA = smoothPart(Vector3.new(0.36, 0.16, 3.2), CFrame.new(startPos), Color3.fromRGB(255, 75, 130), 0.26)
	arcA.Parent = model
	local arcB = smoothPart(Vector3.new(0.36, 0.16, 3.2), CFrame.new(startPos), Color3.fromRGB(255, 175, 220), 0.26)
	arcB.Parent = model

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(-1.8, 0, 0)
	att0.Parent = hub
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(1.8, 0, 0)
	att1.Parent = hub
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 235)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 55, 110)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 30, 145)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = 0.22
	trail.LightEmission = 1
	trail.Parent = hub
	-- The blades light what they pass over, and shed sparks along the flight.
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 70, 130)
	glow.Range = 12
	glow.Brightness = 2.5
	glow.Shadows = false
	glow.Parent = hub
	local shed = Instance.new("ParticleEmitter")
	shed.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	shed.Color = ColorSequence.new(Color3.fromRGB(255, 215, 235), Color3.fromRGB(255, 50, 120))
	shed.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	shed.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	shed.Lifetime = NumberRange.new(0.2, 0.35)
	shed.Rate = 70
	shed.Speed = NumberRange.new(1, 4)
	shed.SpreadAngle = Vector2.new(180, 180)
	shed.LightEmission = 1
	shed.LightInfluence = 0
	shed.Parent = att0
	local shed2 = shed:Clone()
	shed2.Parent = att1
	Vfx.burst({
		position = startPos,
		color = Color3.fromRGB(255, 220, 240),
		fadeTo = Color3.fromRGB(255, 60, 130),
		count = 12,
		speed = NumberRange.new(10, 20),
		size = 0.45,
	})

	local startedAt = os.clock()
	local outSec = Config.BOOMERANG_OUT_SECONDS
	local retSec = Config.BOOMERANG_RETURN_SECONDS
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		local progress = if elapsed <= outSec
			then elapsed / math.max(outSec, 0.05)
			else 1 + (elapsed - outSec) / math.max(retSec, 0.05)
		if progress >= 2 or not model.Parent then
			conn:Disconnect()
			trail.Enabled = false
			shed.Enabled = false
			shed2.Enabled = false
			glow.Enabled = false
			bladeA.Transparency = 1
			bladeB.Transparency = 1
			arcA.Transparency = 1
			arcB.Transparency = 1
			Debris:AddItem(model, 0.24)
			return
		end
		local casterRoot = rootOfPlayer(caster)
		local livePos = if casterRoot then Vector3.new(casterRoot.Position.X, 2.4, casterRoot.Position.Z) else startPos
		local pos = Classes.boomerangPosition(startPos, apexPos, livePos, progress)
		local spinAngle = elapsed * 26
		local spinCf = CFrame.new(pos) * CFrame.Angles(0, spinAngle, 0)
		hub.CFrame = spinCf
		bladeA.CFrame = spinCf
		bladeB.CFrame = spinCf
		arcA.CFrame = spinCf * CFrame.new(2.35, 0, 0)
		arcB.CFrame = spinCf * CFrame.new(-2.35, 0, 0)
	end)
end

type ActiveHealZone = {
	model: Model,
	conn: RBXScriptConnection,
}
local activeHealZones: { ActiveHealZone } = {}

local function clearHealZones()
	for _, zone in ipairs(activeHealZones) do
		zone.conn:Disconnect()
		if zone.model.Parent then
			zone.model:Destroy()
		end
	end
	table.clear(activeHealZones)
end

-- Support persistent 10 s Healing Zone: soft ForceField emerald floor veil + smooth orbiting
-- curved perimeter arcs + gently rising healing motes (zero flat solid neon pancake).
local function healZoneVfx(position: Vector3, radius: number, seconds: number)
	floorRing(position, radius, Color3.fromRGB(85, 245, 145), 0.45)

	local model = Instance.new("Model")
	model.Name = "SupportHealZone"
	model.Parent = workspace

	local veil = smoothPart(
		Vector3.new(radius * 2, 0.14, radius * 2),
		CFrame.new(position.X, 0.14, position.Z),
		Color3.fromRGB(70, 235, 135),
		0.76
	)
	veil.Material = Enum.Material.ForceField
	veil.Parent = model

	local arcCount = 12
	local rimArcs: { Part } = {}
	for i = 1, arcCount do
		local col = if i % 2 == 0 then Color3.fromRGB(155, 255, 195) else Color3.fromRGB(80, 245, 145)
		local seg = smoothPart(Vector3.new(0.38, 0.18, 2.2), CFrame.new(position.X, 0.22, position.Z), col, 0.28)
		seg.Parent = model
		table.insert(rimArcs, seg)
	end

	local startedAt = os.clock()
	local lastParticleAt = -1
	local entry: ActiveHealZone
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= seconds or not model.Parent then
			conn:Disconnect()
			local idx = table.find(activeHealZones, entry)
			if idx then
				table.remove(activeHealZones, idx)
			end
			for _, p in ipairs(model:GetChildren()) do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				end
			end
			Debris:AddItem(model, 0.4)
			return
		end
		local pulse = 0.5 + 0.5 * math.sin(elapsed * 5.2)
		veil.Transparency = 0.72 + 0.12 * pulse
		local rimLen = (2 * math.pi * radius) / arcCount * 1.18
		for i, seg in ipairs(rimArcs) do
			local a = elapsed * 0.65 + (i / arcCount) * math.pi * 2
			local rWobble = radius + math.sin(elapsed * 4.2 + i) * 0.18
			local pt = Vector3.new(
				position.X + math.cos(a) * rWobble,
				0.22 + math.sin(elapsed * 3 + i) * 0.05,
				position.Z + math.sin(a) * rWobble
			)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			seg.Size = Vector3.new(0.38, 0.18, rimLen)
			seg.CFrame = CFrame.lookAt(pt, pt + tangent)
			seg.Transparency = 0.24 + 0.16 * math.sin(elapsed * 5 + i)
		end

		if elapsed - lastParticleAt >= 0.22 then
			lastParticleAt = elapsed
			local angle = math.random() * math.pi * 2
			local dist = math.sqrt(math.random()) * (radius * 0.85)
			local startP = Vector3.new(position.X + math.cos(angle) * dist, 0.5, position.Z + math.sin(angle) * dist)
			-- Soft glowing motes drifting up rather than solid neon balls sliding on a tween.
			Vfx.burst({
				position = startP,
				color = Color3.fromRGB(190, 255, 210),
				fadeTo = Color3.fromRGB(60, 235, 130),
				count = 2,
				texture = "glow",
				speed = NumberRange.new(3, 5),
				lifetime = NumberRange.new(0.8, 1.1),
				size = 0.7,
				spread = 12,
				gravity = -1.5,
				drag = 0.5,
			})
		end
	end)
	entry = { model = model, conn = conn }
	table.insert(activeHealZones, entry)
end

-- Support Squad Shield: expanding cyan aura + protective ForceField bubble on EVERY living player.
local function protectBuffVfx(seconds: number)
	for _, targetPlayer in ipairs(Players:GetPlayers()) do
		local root = rootOfPlayer(targetPlayer)
		if root then
			floorRing(root.Position, 8, Color3.fromRGB(90, 215, 255), 0.42)
			Vfx.burst({
				position = root.Position,
				color = Color3.fromRGB(220, 250, 255),
				fadeTo = Color3.fromRGB(70, 200, 255),
				count = 12,
				speed = NumberRange.new(5, 10),
				lifetime = NumberRange.new(0.4, 0.7),
				size = 0.45,
				gravity = -4,
			})
			spawnAuraShell({
				root = root,
				name = "SquadProtectAura",
				color = Color3.fromRGB(90, 215, 255),
				transparency = 0.38,
				diameter = 6.8,
				seconds = seconds,
			})
		end
	end
end

-- Support Shockwave (stun + push): twin violet-white shock rings + expanding translucent dome.
local function shockwaveVfx(position: Vector3, radius: number)
	floorRing(position, radius, Color3.fromRGB(205, 170, 255), 0.34)
	task.delay(0.08, function()
		floorRing(position, radius * 0.85, Color3.fromRGB(240, 240, 255), 0.32)
	end)
	-- The push itself: a flat ring of motes blown outward along the floor.
	Vfx.burst({
		position = Vector3.new(position.X, 1, position.Z),
		color = Color3.fromRGB(245, 235, 255),
		fadeTo = Color3.fromRGB(165, 110, 255),
		count = 30,
		speed = NumberRange.new(radius * 2.2, radius * 3.4),
		lifetime = NumberRange.new(0.25, 0.4),
		size = 0.5,
		spread = 90,
		drag = 6,
	})
	Vfx.flash({ position = position, color = Color3.fromRGB(190, 150, 255), range = radius * 1.8, brightness = 3.5, duration = 0.3 })
	spawnTweenedPart({
		size = Vector3.one * 4,
		cframe = CFrame.new(position.X, 1.5, position.Z),
		color = Color3.fromRGB(190, 160, 255),
		shape = Enum.PartType.Ball,
		material = Enum.Material.ForceField,
		transparency = 0.2,
		duration = 0.36,
		goal = { Size = Vector3.one * (radius * 2), Transparency = 1 },
	})
end

-- Support ranged staff energy bolt (steps 1..3) and Heavy Arcane Orb (step 4).
local function spawnStaffBoltVfx(boltId: number, origin: Vector3, direction: Vector3, step: number)
	local dir = flatUnit(direction)
	local isHeavy = step >= 4
	local isFinisher = step == Config.COMBO_HITS
	local speed = if isHeavy then Config.SUPPORT_HEAVY_SPEED else Config.STAFF_BOLT_SPEED
	local range = if isHeavy then Config.SUPPORT_HEAVY_RANGE else Config.STAFF_BOLT_RANGE
	local maxLife = math.max(range / math.max(speed, 1), 0.15) + 0.08
	local outerSize = if isHeavy then 3.2 elseif isFinisher then 1.85 else 1.25
	local outerColor = if isHeavy
		then Color3.fromRGB(80, 235, 255)
		elseif isFinisher then Color3.fromRGB(95, 255, 220)
		else Color3.fromRGB(85, 240, 165)

	local model = Instance.new("Model")
	model.Name = if isHeavy then "SupportArcaneOrb" else "SupportStaffBolt"
	model.Parent = workspace

	local orb = ghost(Vector3.one * outerSize, CFrame.new(origin), outerColor, Enum.PartType.Ball)
	orb.Transparency = 0.18
	orb.Parent = model

	local core =
		ghost(Vector3.one * (outerSize * 0.55), CFrame.new(origin), Color3.fromRGB(235, 255, 255), Enum.PartType.Ball)
	core.Transparency = 0.02
	core.Parent = model

	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, outerSize * 0.35, 0)
	att0.Parent = orb
	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(0, -outerSize * 0.35, 0)
	att1.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(235, 255, 255)),
		ColorSequenceKeypoint.new(0.4, outerColor),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(50, 185, 255)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = if isHeavy then 0.28 else 0.16
	trail.LightEmission = 1
	trail.Parent = orb

	local startedAt = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= maxLife or not model.Parent then
			conn:Disconnect()
			activeBolts[boltId] = nil
			if model.Parent then
				model:Destroy()
			end
			return
		end
		local pos = origin + dir * (speed * elapsed)
		orb.Position = pos
		core.Position = pos
		if isHeavy then
			local pulse = outerSize + math.sin(elapsed * 22) * 0.28
			orb.Size = Vector3.one * pulse
		end
	end)
	activeBolts[boltId] = { model = model, conn = conn }
end

local function boltImpactVfx(boltId: number, position: Vector3, boltKind: string, splashRadius: number)
	local active = activeBolts[boltId]
	if active then
		active.conn:Disconnect()
		activeBolts[boltId] = nil
		if active.model.Parent then
			active.model:Destroy()
		end
	end
	if boltKind == "cancel" then
		return
	end
	if boltKind == "supportHeavy" then
		local r = if splashRadius > 0 then splashRadius else Config.SUPPORT_HEAVY_BLAST_RADIUS
		floorRing(position, r, Color3.fromRGB(85, 235, 255), 0.38)
		floorRing(position, r * 0.72, Color3.fromRGB(120, 255, 195), 0.3)
		spawnTweenedPart({
			size = Vector3.one * 3.5,
			cframe = CFrame.new(position),
			color = Color3.fromRGB(100, 245, 255),
			shape = Enum.PartType.Ball,
			material = Enum.Material.ForceField,
			transparency = 0.15,
			duration = 0.36,
			goal = { Size = Vector3.one * (r * 2), Transparency = 1 },
		})
	elseif boltKind == "staffFinisher" then
		local r = if splashRadius > 0 then splashRadius else Config.STAFF_BOLT_FINISHER_SPLASH
		floorRing(position, r, Color3.fromRGB(95, 255, 215), 0.26)
		spawnTweenedPart({
			size = Vector3.one * 2.2,
			cframe = CFrame.new(position),
			color = Color3.fromRGB(130, 255, 225),
			shape = Enum.PartType.Ball,
			duration = 0.22,
			goal = { Size = Vector3.one * (r * 1.4), Transparency = 1 },
			lifetime = 0.25,
		})
	else
		spawnTweenedPart({
			size = Vector3.one * 1.4,
			cframe = CFrame.new(position),
			color = Color3.fromRGB(115, 255, 185),
			shape = Enum.PartType.Ball,
			duration = 0.18,
			goal = { Size = Vector3.one * 3.4, Transparency = 1 },
			lifetime = 0.2,
		})
	end
end

Remotes.CombatVfx.OnClientEvent:Connect(function(kind: string, arg1: any, arg2: any, arg3: any, arg4: any)
	if kind == "stinger" then
		-- Local player already predicted their own Stinger trail & echoes immediately on input.
		if typeof(arg1) == "Instance" and arg1 == Players.LocalPlayer then
			return
		end
		if typeof(arg3) == "Vector3" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.stinger(root, arg3, false)
			end
		end
	elseif kind == "heavyAttack" then
		if typeof(arg1) == "Instance" and arg1 == Players.LocalPlayer then
			return
		end
		if typeof(arg3) == "Vector3" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.heavyAttack(root, arg3, if type(arg4) == "string" then arg4 else nil, false)
			end
		end
	elseif kind == "overdriveCharge" then
		if type(arg2) == "number" then
			local root = rootOfPlayer(arg1)
			if root then
				Effects.playOverDriveCharge(root, arg2)
			end
		end
	elseif kind == "overdriveWave" then
		if typeof(arg1) == "Vector3" and typeof(arg2) == "Vector3" and type(arg3) == "number" then
			Effects.overDriveWave(arg1, arg2, arg3)
		end
	elseif kind == "staffBolt" then
		if
			type(arg1) == "number"
			and typeof(arg2) == "Vector3"
			and typeof(arg3) == "Vector3"
			and type(arg4) == "number"
		then
			spawnStaffBoltVfx(arg1, arg2, arg3, arg4)
		end
	elseif kind == "boltImpact" then
		if
			type(arg1) == "number"
			and typeof(arg2) == "Vector3"
			and type(arg3) == "string"
			and type(arg4) == "number"
		then
			boltImpactVfx(arg1, arg2, arg3, arg4)
		end
	elseif kind == "taunt" then
		if type(arg2) == "number" then
			tauntVfx(arg1, arg2)
		end
	elseif kind == "bulwark" then
		if type(arg2) == "number" then
			bulwarkVfx(arg1, arg2)
		end
	elseif kind == "boomerang" then
		if typeof(arg2) == "Vector3" and typeof(arg3) == "Vector3" then
			boomerangVfx(arg1, arg2, arg3)
		end
	elseif kind == "healZone" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" and type(arg3) == "number" then
			healZoneVfx(arg1, arg2, arg3)
		end
	elseif kind == "protectBuff" then
		if type(arg1) == "number" then
			protectBuffVfx(arg1)
		end
	elseif kind == "shockwave" then
		if typeof(arg1) == "Vector3" and type(arg2) == "number" then
			shockwaveVfx(arg1, arg2)
		end
	elseif kind == "clearZones" then
		clearHealZones()
	end
end)

return Effects
