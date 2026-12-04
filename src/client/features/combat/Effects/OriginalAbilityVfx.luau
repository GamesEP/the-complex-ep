--!strict
--[[
	The three original abilities, which keep their own remotes (docs/abilities.md): Torbellino
	(pooled spiral cyclone via `SlashVfx.playFollow`), Estocada (stinger thrust with Mach rings
	and echoes) and Corte Final (overdrive channelled aura and crescent waves).
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local ImpactVfx = require(Client.core.ImpactVfx)
local SlashVfx = require(Client.core.SlashVfx)
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)
local Common = require(script.Parent.Common)

local OriginalAbilityVfx = {}

-- Torbellino (`spin`).
local SPIN_FLOOR_Y = 0.26
local SPIN_RING_COLOR = Color3.fromRGB(255, 195, 65)
local SPIN_DEBRIS_COLOR = Color3.fromRGB(255, 185, 65)
local SPIN_DEBRIS_ACCENT = Color3.fromRGB(255, 248, 200)

-- Stinger: a ribbon trail on the root, a needle glint ahead of the blade, echoes and Mach rings.
local STINGER_TRAIL_HALF_HEIGHT = 1.35
local STINGER_TRAIL_HEAD = Color3.fromRGB(255, 235, 190)
local STINGER_TRAIL_MID = Color3.fromRGB(255, 110, 60)
local STINGER_TRAIL_TAIL = Color3.fromRGB(220, 40, 80)
local STINGER_TRAIL_TRANSPARENCY = 0.25
local STINGER_TRAIL_MID_TRANSPARENCY = 0.68
local STINGER_TRAIL_WIDTH_TAIL = 0.05
local STINGER_TRAIL_LIFETIME = 0.28
local STINGER_TRAIL_STOP_GRACE = 0.02
local STINGER_TRAIL_DEBRIS_GRACE = 0.36
local STINGER_FLASH_COLOR = Color3.fromRGB(255, 115, 55)
local STINGER_BURST_CORE = Color3.fromRGB(255, 240, 185)
local STINGER_BURST_END = Color3.fromRGB(255, 60, 40)
local STINGER_END_BURST_CORE = Color3.fromRGB(255, 240, 175)
local STINGER_END_BURST_END = Color3.fromRGB(255, 65, 45)
local STINGER_MACH_COLOR = Color3.fromRGB(255, 210, 125)
local STINGER_FLOOR_Y = 0.28
local STINGER_NEEDLE_SIZE = Vector3.new(0.54, 0.54, 6.2)
local STINGER_NEEDLE_COLOR = Color3.fromRGB(255, 240, 185)
local STINGER_NEEDLE_TRANSPARENCY = 0.08
local STINGER_HALO_SIZE = Vector3.new(1.45, 1.05, 7.2)
local STINGER_HALO_COLOR = Color3.fromRGB(255, 85, 48)
local STINGER_HALO_TRANSPARENCY = 0.42
local STINGER_NEEDLE_SPAWN_LEAD = 3.2
local STINGER_HALO_SPAWN_LEAD = 2.8
local STINGER_SPAWN_AIM = 12
local STINGER_NEEDLE_LEAD = 3.4
local STINGER_HALO_LEAD = 2.9
local STINGER_AIM = 12
local STINGER_NEEDLE_FADE_SECONDS = 0.14
local STINGER_NEEDLE_END_SIZE = Vector3.new(0.08, 0.08, 8.5)
local STINGER_NEEDLE_DEBRIS = 0.18
local STINGER_HALO_FADE_SECONDS = 0.16
local STINGER_HALO_END_SIZE = Vector3.new(0.25, 0.25, 9.5)
local STINGER_HALO_DEBRIS = 0.2
local STINGER_ECHO_COLORS = {
	Color3.fromRGB(255, 145, 70),
	Color3.fromRGB(255, 85, 58),
	Color3.fromRGB(255, 50, 95),
}
local STINGER_ECHO_INTERVAL = 0.048
local STINGER_ECHO_TRANSPARENCY = 0.48
local STINGER_ECHO_FADE = 0.28
local STINGER_SKID_DROP = 2.45
local STINGER_SKID_SIZE = Vector3.new(1.05, 0.07, 3.2)
local STINGER_SKID_TRANSPARENCY = 0.45
local STINGER_SKID_SECONDS = 0.34
local STINGER_SKID_END_SIZE = Vector3.new(0.32, 0.04, 4.0)

-- Over Drive charge: four outer arcs closing in and four inner ones opening out, counter-rotating.
local OD_CHARGE_MIN_SECONDS = 0.1
local OD_CHARGE_ARCS = 4
local OD_CHARGE_MARK_Y = 0.3
local OD_CHARGE_OUTER_SIZE = Vector3.new(0.34, 0.18, 2.2)
local OD_CHARGE_OUTER_COLOR = Color3.fromRGB(215, 65, 255)
local OD_CHARGE_OUTER_SPAWN_TRANSPARENCY = 0.38
local OD_CHARGE_INNER_SIZE = Vector3.new(0.24, 0.14, 1.4)
local OD_CHARGE_INNER_COLOR = Color3.fromRGB(255, 195, 255)
local OD_CHARGE_INNER_SPAWN_TRANSPARENCY = 0.28
local OD_CHARGE_FLOOR_DROP = 2.4
local OD_CHARGE_OUTER_RADIUS = 3.8
local OD_CHARGE_OUTER_CLOSE = 1.6
local OD_CHARGE_OUTER_JITTER_RATE = 26
local OD_CHARGE_OUTER_JITTER = 0.28
local OD_CHARGE_INNER_RADIUS = 1.3
local OD_CHARGE_INNER_OPEN = 1.8
local OD_CHARGE_INNER_JITTER_RATE = 30
local OD_CHARGE_INNER_JITTER = 0.18
local OD_CHARGE_OUTER_SPEED = 5.2
local OD_CHARGE_OUTER_SPEED_GAIN = 4.5
local OD_CHARGE_OUTER_WIDTH = 0.32
local OD_CHARGE_OUTER_HEIGHT = 0.18
local OD_CHARGE_OUTER_LENGTH = 1.05
local OD_CHARGE_OUTER_FADE = 0.48
local OD_CHARGE_OUTER_FADE_GAIN = 0.28
local OD_CHARGE_INNER_SPEED = 6.8
local OD_CHARGE_INNER_SPEED_GAIN = 5.0
local OD_CHARGE_INNER_LIFT = 0.08
local OD_CHARGE_INNER_WIDTH = 0.24
local OD_CHARGE_INNER_HEIGHT = 0.14
local OD_CHARGE_INNER_LENGTH = 0.95
local OD_CHARGE_INNER_FADE = 0.42
local OD_CHARGE_INNER_FADE_GAIN = 0.24

-- Over Drive precision cuts: dimensional slashes across the 3 closest locked enemies.
local OD_CUT_FINAL = Color3.fromRGB(255, 65, 98)
local OD_CUT_SECOND = Color3.fromRGB(255, 78, 204)
local OD_CUT_FIRST = Color3.fromRGB(185, 72, 255)
local OD_CUT_CORE_FINAL = Color3.fromRGB(255, 242, 158)
local OD_CUT_CORE = Color3.fromRGB(255, 228, 255)
local OD_CUT_LENGTH = 14.5
local OD_CUT_FINAL_LENGTH = 18.0
local OD_CUT_DURATION = 0.28
local OD_CUT_FLOOR_Y = 0.28

type BladeTearSpec = {
	center: Vector3,
	facingDir: Vector3,
	rollRad: number,
	length: number,
	primaryColor: Color3,
	coreColor: Color3,
}

-- Dynamic 360° whirlwind cyclone (`Torbellino`): pooled 3-layer spiral cyclone prefab
-- (`VfxSlashArc` with `whirlwindSwirl`) following the player + floor shock ring + ember debris.
function OriginalAbilityVfx.spin(root: BasePart)
	local radius = Config.SPIN_RADIUS
	local origin = Vector3.new(root.Position.X, SPIN_FLOOR_Y, root.Position.Z)

	SlashVfx.playFollow(root, "spinWhirlwind", radius)
	Vfx.ring({
		position = origin,
		from = 2.0,
		to = radius * 1.05,
		color = SPIN_RING_COLOR,
		duration = 0.38,
		width = 0.78,
		rise = 0.85,
	})
	Vfx.debris({
		origin = root.Position,
		count = 10,
		radius = radius * 0.4,
		color = SPIN_DEBRIS_COLOR,
		accentColor = SPIN_DEBRIS_ACCENT,
		speed = 24,
		upSpeed = 12,
		duration = 0.38,
		size = 0.34,
		stretch = true,
	})

	SoundPlayer.play("playerSpin")
	PlayerAnimator.playLocal("spin")
end

local function attachStingerTrail(root: BasePart, duration: number)
	local topAtt = Instance.new("Attachment")
	topAtt.Position = Vector3.new(0, STINGER_TRAIL_HALF_HEIGHT, 0)
	topAtt.Parent = root

	local botAtt = Instance.new("Attachment")
	botAtt.Position = Vector3.new(0, -STINGER_TRAIL_HALF_HEIGHT, 0)
	botAtt.Parent = root

	local trail = Instance.new("Trail")
	trail.Attachment0 = topAtt
	trail.Attachment1 = botAtt
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, STINGER_TRAIL_HEAD),
		ColorSequenceKeypoint.new(0.45, STINGER_TRAIL_MID),
		ColorSequenceKeypoint.new(1, STINGER_TRAIL_TAIL),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, STINGER_TRAIL_TRANSPARENCY),
		NumberSequenceKeypoint.new(0.6, STINGER_TRAIL_MID_TRANSPARENCY),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, STINGER_TRAIL_WIDTH_TAIL),
	})
	trail.Lifetime = STINGER_TRAIL_LIFETIME
	trail.LightEmission = 1
	trail.FaceCamera = false
	trail.Parent = root

	task.delay(duration + STINGER_TRAIL_STOP_GRACE, function()
		if trail.Parent then
			trail.Enabled = false
		end
	end)
	Debris:AddItem(trail, duration + STINGER_TRAIL_DEBRIS_GRACE)
	Debris:AddItem(topAtt, duration + STINGER_TRAIL_DEBRIS_GRACE)
	Debris:AddItem(botAtt, duration + STINGER_TRAIL_DEBRIS_GRACE)
end

local function finishStingerThrust(root: BasePart, dir: Vector3, needle: Part, halo: Part)
	if root.Parent then
		local endPos = root.Position + dir * 3.5
		Vfx.ring({
			position = Vector3.new(endPos.X, STINGER_FLOOR_Y, endPos.Z),
			from = 1.2,
			to = 6.2,
			color = STINGER_FLASH_COLOR,
			duration = 0.24,
			width = 0.55,
		})
		Vfx.burst({
			position = endPos,
			color = STINGER_END_BURST_CORE,
			fadeTo = STINGER_END_BURST_END,
			count = 16,
			speed = NumberRange.new(14, 28),
			lifetime = NumberRange.new(0.18, 0.35),
			size = 0.45,
			spread = 55,
			drag = 4,
			direction = dir,
		})
	end
	TweenService:Create(
		needle,
		TweenInfo.new(STINGER_NEEDLE_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = STINGER_NEEDLE_END_SIZE, Transparency = 1 }
	):Play()
	TweenService:Create(
		halo,
		TweenInfo.new(STINGER_HALO_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = STINGER_HALO_END_SIZE, Transparency = 1 }
	):Play()
	Debris:AddItem(needle, STINGER_NEEDLE_DEBRIS)
	Debris:AddItem(halo, STINGER_HALO_DEBRIS)
end

local function spawnStingerStepEcho(character: Instance?, curPos: Vector3, aimDir: Vector3, echoIndex: number)
	local tint = STINGER_ECHO_COLORS[((echoIndex - 1) % #STINGER_ECHO_COLORS) + 1]
	if character and character:IsA("Model") then
		Common.spawnCharacterEcho(character, tint, STINGER_ECHO_TRANSPARENCY, STINGER_ECHO_FADE)
	end
	if echoIndex % 2 == 1 then
		Vfx.spawnTweenedPart({
			size = Vector3.new(2.2, 2.2, 0.28),
			cframe = CFrame.lookAt(curPos + aimDir * 1.4, curPos + aimDir * 8),
			color = STINGER_MACH_COLOR,
			smooth = true,
			material = Enum.Material.ForceField,
			transparency = 0.2,
			duration = 0.2,
			goal = { Size = Vector3.new(5.2, 5.2, 0.12), Transparency = 1 },
		})
	end
	local skidPos = curPos - Vector3.new(0, STINGER_SKID_DROP, 0)
	Vfx.spawnTweenedPart({
		size = STINGER_SKID_SIZE,
		cframe = CFrame.lookAt(skidPos, skidPos + aimDir),
		color = tint,
		smooth = true,
		transparency = STINGER_SKID_TRANSPARENCY,
		duration = STINGER_SKID_SECONDS,
		goal = { Size = STINGER_SKID_END_SIZE, Transparency = 1 },
	})
end

-- DMC-style Stinger piercing thrust: ignition flash, supersonic Mach collar rings, echoes, trail.
function OriginalAbilityVfx.stinger(root: BasePart, direction: Vector3, isLocal: boolean?)
	local dir = Vfx.flatUnit(direction)
	local duration = Config.STINGER_DURATION
	local character = root.Parent

	if root.Parent then
		attachStingerTrail(root, duration)
	end

	Vfx.flash({
		position = root.Position,
		color = STINGER_FLASH_COLOR,
		range = 18,
		brightness = 4.2,
		duration = 0.28,
	})
	Vfx.burst({
		position = root.Position,
		color = STINGER_BURST_CORE,
		fadeTo = STINGER_BURST_END,
		count = 20,
		speed = NumberRange.new(16, 32),
		lifetime = NumberRange.new(0.2, 0.4),
		size = 0.5,
		spread = 45,
		drag = 4,
		direction = -dir,
	})

	local needle = Vfx.smoothPart(
		STINGER_NEEDLE_SIZE,
		CFrame.lookAt(root.Position + dir * STINGER_NEEDLE_SPAWN_LEAD, root.Position + dir * STINGER_SPAWN_AIM),
		STINGER_NEEDLE_COLOR,
		STINGER_NEEDLE_TRANSPARENCY
	)
	local halo = Vfx.smoothPart(
		STINGER_HALO_SIZE,
		CFrame.lookAt(root.Position + dir * STINGER_HALO_SPAWN_LEAD, root.Position + dir * STINGER_SPAWN_AIM),
		STINGER_HALO_COLOR,
		STINGER_HALO_TRANSPARENCY
	)
	halo.Material = Enum.Material.ForceField

	local startedAt = os.clock()
	local lastEchoAt = -1
	local echoIndex = 0
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= duration or not root.Parent then
			conn:Disconnect()
			finishStingerThrust(root, dir, needle, halo)
			return
		end
		local curPos = root.Position
		local aimDir = Vfx.flatUnit(root.CFrame.LookVector, dir)
		needle.CFrame = CFrame.lookAt(curPos + aimDir * STINGER_NEEDLE_LEAD, curPos + aimDir * STINGER_AIM)
		halo.CFrame = CFrame.lookAt(curPos + aimDir * STINGER_HALO_LEAD, curPos + aimDir * STINGER_AIM)
		if elapsed - lastEchoAt >= STINGER_ECHO_INTERVAL then
			lastEchoAt = elapsed
			echoIndex += 1
			spawnStingerStepEcho(character, curPos, aimDir, echoIndex)
		end
	end)

	if isLocal ~= false then
		SoundPlayer.play("abilityStinger")
		PlayerAnimator.playLocal("stinger")
	end
end

local function spawnOverDriveMarks(markedPositions: { any }, dur: number)
	for idx, rawPos in ipairs(markedPositions) do
		if typeof(rawPos) == "Vector3" then
			local ground = Vector3.new(rawPos.X, OD_CHARGE_MARK_Y, rawPos.Z)
			local lockColor = if idx == 3 then OD_CUT_FINAL elseif idx == 2 then OD_CUT_SECOND else OD_CUT_FIRST
			Vfx.ring({
				position = ground,
				from = 6.2,
				to = 1.8,
				color = lockColor,
				duration = dur,
				width = 0.62,
			})
			Vfx.spawnTweenedPart({
				size = Vector3.new(0.28, 12, 0.28),
				cframe = CFrame.new(rawPos + Vector3.new(0, 4.5, 0)),
				color = OD_CUT_CORE,
				smooth = true,
				transparency = 0.22,
				duration = dur,
				goal = { Size = Vector3.new(0.06, 16, 0.06), Transparency = 1 },
			})
		end
	end
end

local function stepOverDriveArcs(outerArcs: { Part }, innerArcs: { Part }, rootPos: Vector3, elapsed: number, p: number)
	local floorY = rootPos.Y - OD_CHARGE_FLOOR_DROP
	local outerR = OD_CHARGE_OUTER_RADIUS
		- p * OD_CHARGE_OUTER_CLOSE
		+ math.sin(elapsed * OD_CHARGE_OUTER_JITTER_RATE) * OD_CHARGE_OUTER_JITTER
	local innerR = OD_CHARGE_INNER_RADIUS
		+ p * OD_CHARGE_INNER_OPEN
		+ math.cos(elapsed * OD_CHARGE_INNER_JITTER_RATE) * OD_CHARGE_INNER_JITTER
	local outerCol = Color3.fromRGB(255, math.round(65 + p * 85), math.round(245 - p * 165))
	for i = 1, OD_CHARGE_ARCS do
		local oa = elapsed * (OD_CHARGE_OUTER_SPEED + p * OD_CHARGE_OUTER_SPEED_GAIN) + (i - 1) * (math.pi * 0.5)
		local opt = Vector3.new(rootPos.X + math.cos(oa) * outerR, floorY, rootPos.Z + math.sin(oa) * outerR)
		local otan = Vector3.new(-math.sin(oa), 0, math.cos(oa))
		outerArcs[i].Size = Vector3.new(OD_CHARGE_OUTER_WIDTH, OD_CHARGE_OUTER_HEIGHT, outerR * OD_CHARGE_OUTER_LENGTH)
		outerArcs[i].CFrame = CFrame.lookAt(opt, opt + otan)
		outerArcs[i].Color = outerCol
		outerArcs[i].Transparency = OD_CHARGE_OUTER_FADE - p * OD_CHARGE_OUTER_FADE_GAIN

		local ia = -elapsed * (OD_CHARGE_INNER_SPEED + p * OD_CHARGE_INNER_SPEED_GAIN)
			+ (i - 1) * (math.pi * 0.5)
			+ math.pi * 0.25
		local ipt = Vector3.new(
			rootPos.X + math.cos(ia) * innerR,
			floorY + OD_CHARGE_INNER_LIFT,
			rootPos.Z + math.sin(ia) * innerR
		)
		local itan = Vector3.new(-math.sin(ia), 0, math.cos(ia))
		innerArcs[i].Size = Vector3.new(OD_CHARGE_INNER_WIDTH, OD_CHARGE_INNER_HEIGHT, innerR * OD_CHARGE_INNER_LENGTH)
		innerArcs[i].CFrame = CFrame.lookAt(ipt, ipt + itan)
		innerArcs[i].Transparency = OD_CHARGE_INNER_FADE - p * OD_CHARGE_INNER_FADE_GAIN
	end
end

function OriginalAbilityVfx.playOverDriveCharge(root: BasePart, duration: number, markedPositions: { any }?): () -> ()
	local startedAt = os.clock()
	local dur = math.max(duration, OD_CHARGE_MIN_SECONDS)
	local model = Instance.new("Model")
	model.Name = "OverDriveChargeAura"
	model.Parent = workspace

	if type(markedPositions) == "table" then
		spawnOverDriveMarks(markedPositions, dur)
	end

	local outerArcs: { Part } = {}
	local innerArcs: { Part } = {}
	for _ = 1, OD_CHARGE_ARCS do
		table.insert(
			outerArcs,
			Vfx.part({
				parent = model,
				size = OD_CHARGE_OUTER_SIZE,
				cframe = CFrame.new(root.Position),
				color = OD_CHARGE_OUTER_COLOR,
				transparency = OD_CHARGE_OUTER_SPAWN_TRANSPARENCY,
			})
		)
		table.insert(
			innerArcs,
			Vfx.part({
				parent = model,
				size = OD_CHARGE_INNER_SIZE,
				cframe = CFrame.new(root.Position),
				color = OD_CHARGE_INNER_COLOR,
				transparency = OD_CHARGE_INNER_SPAWN_TRANSPARENCY,
			})
		)
	end

	local conn: RBXScriptConnection? = nil
	local function cleanup()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if model.Parent then
			model:Destroy()
		end
	end

	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startedAt
		if elapsed >= dur or not root:IsDescendantOf(workspace) or not model.Parent then
			cleanup()
			return
		end
		stepOverDriveArcs(outerArcs, innerArcs, root.Position, elapsed, math.clamp(elapsed / dur, 0, 1))
	end)
	return cleanup
end

local function spawnDimensionalBladeTear(spec: BladeTearSpec)
	local baseCf = CFrame.lookAt(spec.center, spec.center + spec.facingDir) * CFrame.Angles(0, 0, spec.rollRad)
	-- Outer crimson/violet dimensional slash ribbon expanding across the enemy.
	Vfx.spawnTweenedPart({
		size = Vector3.new(spec.length * 0.45, 0.95, 0.36),
		cframe = baseCf,
		color = spec.primaryColor,
		smooth = true,
		transparency = 0.08,
		duration = OD_CUT_DURATION,
		goal = { Size = Vector3.new(spec.length, 0.08, 0.10), Transparency = 1 },
	})
	-- Razor-bright incandescent core tear.
	Vfx.spawnTweenedPart({
		size = Vector3.new(spec.length * 0.55, 0.38, 0.22),
		cframe = baseCf,
		color = spec.coreColor,
		smooth = true,
		transparency = 0.0,
		duration = OD_CUT_DURATION * 0.85,
		goal = { Size = Vector3.new(spec.length * 1.15, 0.04, 0.06), Transparency = 1 },
	})
end

local function spawnOverDriveImpact(
	cutCenter: Vector3,
	ground: Vector3,
	primaryColor: Color3,
	coreColor: Color3,
	isFinal: boolean
)
	ImpactVfx.play("hitHeavy", cutCenter)
	Vfx.ring({
		position = ground,
		from = 1.4,
		to = if isFinal then 10.5 else 7.6,
		color = primaryColor,
		duration = if isFinal then 0.34 else 0.26,
		width = if isFinal then 0.85 else 0.62,
	})
	Vfx.flash({
		position = cutCenter,
		color = primaryColor,
		range = if isFinal then 22 else 16,
		brightness = if isFinal then 5.2 else 4.0,
		duration = 0.24,
	})
	Vfx.burst({
		position = cutCenter,
		color = coreColor,
		fadeTo = primaryColor,
		count = if isFinal then 26 else 16,
		speed = NumberRange.new(14, 30),
		lifetime = NumberRange.new(0.20, 0.42),
		size = if isFinal then 0.54 else 0.44,
		spread = 75,
		drag = 4,
	})
	if isFinal then
		Vfx.debris({
			origin = cutCenter,
			count = 10,
			radius = 1.4,
			color = primaryColor,
			accentColor = coreColor,
			speed = 22,
			upSpeed = 14,
			duration = 0.42,
			size = 0.44,
			stretch = true,
		})
	end
end

-- Corte Final (`overdriveWave`): precision dimensional Judgment Cut right across one of the 3
-- nearest locked enemies (`targetPos`), connected briefly back to the caster (`origin`).
function OriginalAbilityVfx.overDriveWave(origin: Vector3, targetPos: Vector3, waveIndex: number)
	local isFinal = waveIndex >= Config.OVERDRIVE_WAVES
	local primaryColor = if isFinal then OD_CUT_FINAL elseif waveIndex == 2 then OD_CUT_SECOND else OD_CUT_FIRST
	local coreColor = if isFinal then OD_CUT_CORE_FINAL else OD_CUT_CORE
	local cutLength = if isFinal then OD_CUT_FINAL_LENGTH else OD_CUT_LENGTH

	local delta = Vector3.new(targetPos.X - origin.X, 0, targetPos.Z - origin.Z)
	local dir = Vfx.flatUnit(delta)
	local cutCenter = targetPos + Vector3.new(0, 1.1, 0)
	local ground = Vector3.new(targetPos.X, OD_CUT_FLOOR_Y, targetPos.Z)

	if delta.Magnitude > 2.5 then
		Vfx.tether({
			from = origin + Vector3.new(0, 1.2, 0),
			to = cutCenter,
			color = primaryColor,
			coreColor = coreColor,
			duration = 0.22,
			width = if isFinal then 0.95 else 0.65,
			curve = 1.6,
		})
	end

	local preset = if isFinal then "defaultHeavy" else "finisher"
	local roll = if isFinal then math.rad(36) elseif waveIndex == 1 then math.rad(32) else math.rad(-34)
	SlashVfx.play({
		preset = preset,
		origin = cutCenter - dir * 2.0,
		direction = dir,
		radius = if isFinal then 9.5 else 7.8,
		rollRad = roll,
	})
	if isFinal then
		spawnDimensionalBladeTear({
			center = cutCenter,
			facingDir = dir,
			rollRad = math.rad(36),
			length = cutLength,
			primaryColor = primaryColor,
			coreColor = coreColor,
		})
		spawnDimensionalBladeTear({
			center = cutCenter,
			facingDir = dir,
			rollRad = math.rad(-36),
			length = cutLength,
			primaryColor = primaryColor,
			coreColor = coreColor,
		})
	else
		spawnDimensionalBladeTear({
			center = cutCenter,
			facingDir = dir,
			rollRad = roll,
			length = cutLength,
			primaryColor = primaryColor,
			coreColor = coreColor,
		})
	end

	spawnOverDriveImpact(cutCenter, ground, primaryColor, coreColor, isFinal)
end

return OriginalAbilityVfx
