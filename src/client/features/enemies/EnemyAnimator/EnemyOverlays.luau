--!strict
--[[
	Per-frame overlays on an enemy that are not an attack's hit area: the overhead alert icon,
	the stun halo, the axe enemy's in-hand axe hiding while its axe is thrown, the Paso Fantasma
	parry glint, and its speed ribbons and afterimages.

	Like the telegraphs, each runs every frame for every rig from `stepRig`, builds its parts the
	first frame they are needed and clears them the first frame they are not. The ribbons are the
	exception: `Trail`s and their attachments live on the rig's own parts and are only toggled,
	then torn down with the rest of the rig. See docs/combat.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)

local Types = require(script.Parent.Types)
local EnemyVfx = require(script.Parent.EnemyVfx)

type Rig = Types.Rig

local EnemyOverlays = {}

-- Paso Fantasma afterimages cycle through crimson-scarlet Gothic tints.
local PHANTOM_STEP_COLORS = {
	Color3.fromRGB(255, 36, 48),
	Color3.fromRGB(220, 18, 34),
	Color3.fromRGB(255, 86, 58),
	Color3.fromRGB(165, 14, 28),
}
local PHANTOM_AFTERIMAGE_INTERVAL = 0.042
-- A sword strike shows the blade ribbon for this long after it starts.
local PHANTOM_BLADE_STRIKE_SECONDS = 0.28

-- Body ribbon.
local PHANTOM_BODY_TOP = Vector3.new(0, 1.45, 0)
local PHANTOM_BODY_BOTTOM = Vector3.new(0, -0.85, 0)
local PHANTOM_BODY_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 215)),
	ColorSequenceKeypoint.new(0.28, Color3.fromRGB(255, 36, 48)),
	ColorSequenceKeypoint.new(0.7, Color3.fromRGB(185, 14, 28)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(78, 6, 14)),
})
local PHANTOM_BODY_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.06),
	NumberSequenceKeypoint.new(0.45, 0.3),
	NumberSequenceKeypoint.new(1, 1),
})
local PHANTOM_BODY_WIDTH = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0.68),
	NumberSequenceKeypoint.new(1, 0.05),
})
local PHANTOM_BODY_LIFETIME = 0.38
local PHANTOM_BODY_MIN_LENGTH = 0.08
local PHANTOM_BODY_LIGHT_EMISSION = 0.95

-- Blade ribbon, from `BladeBody` to `BladeTip` (or along the `Sword` Bone on the Gothic Sentinel).
local PHANTOM_BLADE_HILT = Vector3.new(0, 0, 0.65)
local PHANTOM_BLADE_TIP = Vector3.new(0, 0, -0.35)
local PHANTOM_BLADE_TIP_FALLBACK = Vector3.new(0, 0, -1.6) -- on `BladeBody`, when there is no tip
local PHANTOM_BLADE_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 232)),
	ColorSequenceKeypoint.new(0.32, Color3.fromRGB(255, 34, 44)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(145, 8, 22)),
})
local GOTHIC_BLADE_HILT = Vector3.new(0, 0.2, -0.2)
local GOTHIC_BLADE_TIP = Vector3.new(0, 1.85, -2.55)
local GOTHIC_BLADE_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 230)),
	ColorSequenceKeypoint.new(0.32, Color3.fromRGB(255, 34, 44)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(145, 8, 22)),
})
local PHANTOM_BLADE_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.02),
	NumberSequenceKeypoint.new(0.55, 0.35),
	NumberSequenceKeypoint.new(1, 1),
})
local PHANTOM_BLADE_LIFETIME = 0.3
local PHANTOM_BLADE_MIN_LENGTH = 0.05
local PHANTOM_BLADE_LIGHT_EMISSION = 1

-- Overhead alert icon.
local ALERT_SIZE = 56
local ALERT_HEIGHT = 3.4 -- above the top of the body
local ALERT_BOB = 0.32
local ALERT_BOB_FREQ = 14
local ALERT_TRIANGLE = "▲"
local ALERT_OUTLINE_SIZE = 54
local ALERT_OUTLINE_COLOR = Color3.fromRGB(22, 24, 30)
local ALERT_FILL_SIZE = 44
local ALERT_FILL_COLOR = Color3.fromRGB(255, 212, 38)
local ALERT_MARK_SIZE = 24
local ALERT_MARK_COLOR = Color3.fromRGB(20, 22, 28)

-- Golpe de Gracia glow: a pulsing white-gold outline on an enemy the server marks `Finishable`.
local FINISH_GLOW_COLOR = Color3.fromRGB(255, 240, 200)
local FINISH_GLOW_FILL_TRANSPARENCY = 0.7
local FINISH_GLOW_PULSE_FREQ = 6
local FINISH_GLOW_PULSE = 0.25

-- "This one is after you" mark (CD-03): a small red chevron under the health bar, only on the
-- enemies the server says are targeting the local player. A billboard, not a Highlight: up to 25
-- enemies can target one player and Roblox draws only 31 Highlights in total.
local TARGET_MARK_COLOR = Color3.fromRGB(255, 64, 52)
local TARGET_MARK_SIZE = 22
local TARGET_MARK_HEIGHT = 0.9 -- above the top of the body
local localUserId = game:GetService("Players").LocalPlayer.UserId

-- Stun halo.
local STUN_STAR_COUNT = 3
local STUN_STAR_COLOR_BRIGHT = Color3.fromRGB(255, 240, 120)
local STUN_STAR_COLOR = Color3.fromRGB(255, 195, 45)
local STUN_STAR_SIZE = 0.48
local STUN_HALO_HEIGHT = 1.45 -- above the top of the body
local STUN_ORBIT_SCALE = 0.45 -- of the body's width
local STUN_ORBIT_MIN = 1.35
local STUN_SPIN = 5.2
local STUN_BOB_FREQ = 9
local STUN_BOB = 0.14

-- Every in-hand battle-axe part is named with this prefix.
local AXE_PART_PREFIX = "Axe"

-- Parry glint.
local PARRY_GLINT_COLOR = Color3.fromRGB(255, 34, 48)
local PARRY_GLINT_FLASH_COLOR = Color3.fromRGB(255, 224, 175)
local PARRY_GLINT_ALPHA = 0.14
local PARRY_GLINT_SIZE = 1.35
local PARRY_GLINT_PULSE = 0.85
local PARRY_GLINT_PULSE_FREQ = 34
local PARRY_GLINT_FLICKER_FREQ = 38
local PARRY_GLINT_LIFT = Vector3.new(0, 2.2, 0)
local PARRY_GLINT_FORWARD = 1.4

-- Golden relic sanctuary shield bubble while buffed by a Predicador de Reliquias.
local RELIC_SHIELD_COLOR = Color3.fromRGB(255, 220, 105)
local RELIC_HASTE_COLOR = Color3.fromRGB(255, 175, 75)
local RELIC_BUBBLE_PADDING = 4.4
local RELIC_BUBBLE_PULSE_AMP = 0.05
local RELIC_BUBBLE_PULSE_FREQ = 8

local makeVfxPart: Types.MakeVfxPart = nil :: any
local ensureRigPart: Types.EnsureRigPart = nil :: any
local clearRigPart: (rig: Rig, field: string) -> () = nil :: any
local clearRigPartList: (rig: Rig, field: string) -> () = nil :: any
local spawnPhantomStepGhost = EnemyVfx.spawnPhantomStepGhost

function EnemyOverlays.init(context: Types.Context)
	makeVfxPart = context.makeVfxPart
	ensureRigPart = context.ensureRigPart
	clearRigPart = context.clearRigPart
	clearRigPartList = context.clearRigPartList
end

local function makeAttachment(name: string, position: Vector3, parent: Instance): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = position
	attachment.Parent = parent
	return attachment
end

-- 1. Continuous speed ribbon behind the body tracing every Paso Fantasma zigzag hop.
local function makeBodyTrail(rig: Rig, attachments: { Attachment })
	local a0 = makeAttachment("PhantomBodyTrailTop", PHANTOM_BODY_TOP, rig.body)
	local a1 = makeAttachment("PhantomBodyTrailBot", PHANTOM_BODY_BOTTOM, rig.body)
	table.insert(attachments, a0)
	table.insert(attachments, a1)

	local bodyTrail = Instance.new("Trail")
	bodyTrail.Name = "PhantomBodyRibbon"
	bodyTrail.Attachment0 = a0
	bodyTrail.Attachment1 = a1
	bodyTrail.Color = PHANTOM_BODY_COLOR
	bodyTrail.Transparency = PHANTOM_BODY_TRANSPARENCY
	bodyTrail.WidthScale = PHANTOM_BODY_WIDTH
	bodyTrail.Lifetime = PHANTOM_BODY_LIFETIME
	bodyTrail.MinLength = PHANTOM_BODY_MIN_LENGTH
	bodyTrail.LightEmission = PHANTOM_BODY_LIGHT_EMISSION
	bodyTrail.FaceCamera = false
	bodyTrail.Enabled = false
	bodyTrail.Parent = rig.body
	rig.phantomBodyTrail = bodyTrail
end

-- 2. Razor-sharp sword-blade ribbon attached along the single sword (`BladeBody` -> `BladeTip`,
-- or directly along the skinned `Sword` Bone for the single-mesh Gothic Sentinel).
local function makeBladeTrail(rig: Rig, attachments: { Attachment })
	local bladeBody = rig.model:FindFirstChild("BladeBody")
	local bladeTip = rig.model:FindFirstChild("BladeTip")
	local swordBone = rig.model:FindFirstChild("Sword", true)
	local b0: Attachment
	local b1: Attachment
	local trailColor: ColorSequence
	local trailParent: Instance
	if bladeBody and bladeBody:IsA("BasePart") then
		b0 = makeAttachment("PhantomBladeTrailHilt", PHANTOM_BLADE_HILT, bladeBody)
		if bladeTip and bladeTip:IsA("BasePart") then
			b1 = makeAttachment("PhantomBladeTrailTip", PHANTOM_BLADE_TIP, bladeTip)
		else
			b1 = makeAttachment("PhantomBladeTrailTip", PHANTOM_BLADE_TIP_FALLBACK, bladeBody)
		end
		trailColor = PHANTOM_BLADE_COLOR
		trailParent = bladeBody
	elseif swordBone and swordBone:IsA("Bone") then
		local bs = rig.boneScale
		b0 = makeAttachment("PhantomBladeTrailHilt", GOTHIC_BLADE_HILT * bs, swordBone)
		b1 = makeAttachment("PhantomBladeTrailTip", GOTHIC_BLADE_TIP * bs, swordBone)
		trailColor = GOTHIC_BLADE_COLOR
		trailParent = rig.body
	else
		return
	end
	table.insert(attachments, b0)
	table.insert(attachments, b1)

	local bladeTrail = Instance.new("Trail")
	bladeTrail.Name = "PhantomBladeRibbon"
	bladeTrail.Attachment0 = b0
	bladeTrail.Attachment1 = b1
	bladeTrail.Color = trailColor
	bladeTrail.Transparency = PHANTOM_BLADE_TRANSPARENCY
	bladeTrail.Lifetime = PHANTOM_BLADE_LIFETIME
	bladeTrail.MinLength = PHANTOM_BLADE_MIN_LENGTH
	bladeTrail.LightEmission = PHANTOM_BLADE_LIGHT_EMISSION
	bladeTrail.Enabled = false
	bladeTrail.Parent = trailParent
	rig.phantomBladeTrail = bladeTrail
end

local function ensurePhantomTrails(rig: Rig)
	if rig.phantomBodyTrail and rig.phantomBodyTrail.Parent then
		return
	end
	local attachments: { Attachment } = {}
	makeBodyTrail(rig, attachments)
	makeBladeTrail(rig, attachments)
	rig.phantomTrailAttachments = attachments
end

-- Paso Fantasma continuous neon speed ribbon + sword blade trail + neon afterimages.
-- Runs after `applyPose` so afterimage snapshots capture the current frame's limb pose.
function EnemyOverlays.updatePhantomTrails(
	rig: Rig,
	model: Model,
	phase: any,
	strikeElapsed: number,
	parryTelegraph: boolean,
	clock: number
)
	local phantomActive = phase == "phantomStep"
	local phantomBladeActive = phantomActive
		or parryTelegraph
		or (rig.weapon == "sword" and strikeElapsed >= 0 and strikeElapsed < PHANTOM_BLADE_STRIKE_SECONDS)
	if phantomActive or phantomBladeActive then
		ensurePhantomTrails(rig)
	end
	if rig.phantomBodyTrail then
		rig.phantomBodyTrail.Enabled = phantomActive
	end
	if rig.phantomBladeTrail then
		rig.phantomBladeTrail.Enabled = phantomBladeActive
	end

	if phantomActive and clock - rig.lastAfterimageAt >= PHANTOM_AFTERIMAGE_INTERVAL then
		rig.lastAfterimageAt = clock
		rig.afterimageIndex = (rig.afterimageIndex % #PHANTOM_STEP_COLORS) + 1
		spawnPhantomStepGhost(model, PHANTOM_STEP_COLORS[rig.afterimageIndex])
	end
end

local function makeAlertLabel(
	gui: BillboardGui,
	name: string,
	y: number,
	scale: number,
	font: Enum.Font,
	text: string,
	textSize: number,
	color: Color3,
	zIndex: number
)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, y)
	label.Size = UDim2.fromScale(scale, scale)
	label.BackgroundTransparency = 1
	label.Font = font
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.ZIndex = zIndex
	label.Parent = gui
end

-- Overhead yellow warning triangle with exclamation mark (`!`) shown above the head of grabbers
-- and single-sword Paso Fantasma units when activating their abilities.
local function createAlertGui(body: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "EnemyAlertIcon"
	gui.Size = UDim2.fromOffset(ALERT_SIZE, ALERT_SIZE)
	gui.StudsOffset = Vector3.new(0, body.Size.Y / 2 + ALERT_HEIGHT, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = body
	gui.LightInfluence = 0

	-- A dark triangle under a slightly smaller yellow one gives the fill an outline.
	local bold, black = Enum.Font.GothamBold, Enum.Font.GothamBlack
	makeAlertLabel(gui, "TriangleOutline", 0.5, 1, bold, ALERT_TRIANGLE, ALERT_OUTLINE_SIZE, ALERT_OUTLINE_COLOR, 1)
	makeAlertLabel(gui, "TriangleFill", 0.51, 1, bold, ALERT_TRIANGLE, ALERT_FILL_SIZE, ALERT_FILL_COLOR, 2)
	makeAlertLabel(gui, "Exclamation", 0.57, 0.6, black, "!", ALERT_MARK_SIZE, ALERT_MARK_COLOR, 3)

	gui.Parent = body
	return gui
end

-- Overhead yellow warning triangle (`!`) for Grabber and single-sword Paso Fantasma abilities.
local function updateAlertIcon(rig: Rig, model: Model, clock: number)
	if model:GetAttribute(Attr.Enemy.AlertIcon) == true then
		local alert = rig.alertGui
		if not alert or not alert.Parent then
			alert = createAlertGui(rig.body)
			rig.alertGui = alert
		end
		if alert then
			local baseY = rig.body.Size.Y / 2 + ALERT_HEIGHT
			alert.StudsOffset = Vector3.new(0, baseY + ALERT_BOB * math.abs(math.sin(clock * ALERT_BOB_FREQ)), 0)
		end
	else
		clearRigPart(rig, "alertGui")
	end
end

-- Spinning golden stun halo (3 orbiting stars above head) while stunned.
local function updateFinishGlow(rig: Rig, model: Model, clock: number)
	local finishable = model:GetAttribute(Attr.Enemy.Finishable) == true
	local glow = rig.finishGlow
	if not finishable then
		if glow then
			glow.Enabled = false
		end
		return
	end
	local active: Highlight
	if glow then
		active = glow
	else
		active = Instance.new("Highlight")
		active.Name = "FinishGlow"
		active.FillColor = FINISH_GLOW_COLOR
		active.OutlineColor = FINISH_GLOW_COLOR
		active.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		active.Adornee = model
		active.Parent = model
		rig.finishGlow = active
	end
	active.Enabled = true
	local pulse = 0.5 + 0.5 * math.sin(clock * FINISH_GLOW_PULSE_FREQ)
	active.FillTransparency = FINISH_GLOW_FILL_TRANSPARENCY + FINISH_GLOW_PULSE * pulse
	active.OutlineTransparency = FINISH_GLOW_PULSE * pulse
end

local function updateTargetMark(rig: Rig, model: Model)
	local targeted = model:GetAttribute(Attr.Enemy.TargetUserId) == localUserId
	local mark = rig.targetMark
	if not targeted then
		if mark then
			mark.Enabled = false
		end
		return
	end
	if mark then
		mark.Enabled = true
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "TargetMark"
	gui.Size = UDim2.fromOffset(TARGET_MARK_SIZE, TARGET_MARK_SIZE)
	gui.StudsOffset = Vector3.new(0, rig.body.Size.Y / 2 + TARGET_MARK_HEIGHT, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Adornee = rig.body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = TARGET_MARK_COLOR
	label.TextStrokeTransparency = 0.4
	label.Text = "▼"
	label.Parent = gui
	gui.Parent = rig.body
	rig.targetMark = gui
end

local function updateStunHalo(rig: Rig, pos: Vector3, isStunned: boolean, clock: number)
	if not isStunned then
		clearRigPartList(rig, "stunOrbs")
		return
	end
	local orbs = rig.stunOrbs
	if not orbs then
		local created: { Part } = {}
		for i = 1, STUN_STAR_COUNT do
			local color = if i == 1 then STUN_STAR_COLOR_BRIGHT else STUN_STAR_COLOR
			local star = makeVfxPart("EnemyStunStar", color, Enum.Material.Neon, Enum.PartType.Ball, 0.1)
			star.Size = Vector3.one * STUN_STAR_SIZE
			table.insert(created, star)
		end
		rig.stunOrbs = created
		orbs = created
	end
	local haloY = pos.Y + rig.body.Size.Y / 2 + STUN_HALO_HEIGHT
	local orbitR = math.max(rig.body.Size.X * STUN_ORBIT_SCALE, STUN_ORBIT_MIN)
	for i, star in ipairs(orbs :: { Part }) do
		if star.Parent then
			local angle = clock * STUN_SPIN + (i - 1) * (math.pi * 2 / 3)
			local bob = math.sin(clock * STUN_BOB_FREQ + i) * STUN_BOB
			star.Position = Vector3.new(pos.X + math.cos(angle) * orbitR, haloY + bob, pos.Z + math.sin(angle) * orbitR)
		end
	end
end

-- Hide every part of the axe enemy's in-hand battle-axe while its thrown axe is flying or
-- embedded in the floor (prefix match covers all detailed weapon parts automatically).
local function updateAxeVisibility(rig: Rig, model: Model)
	if rig.weapon ~= "axe" then
		return
	end
	local axeHidden = model:GetAttribute(Attr.Enemy.AxeThrown) == true
	local targetAlpha = if axeHidden then 1 else 0
	for _, child in ipairs(model:GetChildren()) do
		if
			child:IsA("BasePart")
			and child.Name:sub(1, #AXE_PART_PREFIX) == AXE_PART_PREFIX
			and child.Transparency ~= targetAlpha
		then
			child.Transparency = targetAlpha
		end
	end
end

-- Vivid pulsing parry-only glint while the Paso Fantasma finisher is winding up.
local function updateParryGlint(rig: Rig, pos: Vector3, parryTelegraph: boolean, clock: number)
	if not parryTelegraph then
		clearRigPart(rig, "parryGlint")
		return
	end
	local glint = ensureRigPart(
		rig,
		"parryGlint",
		"PhantomStepParryGlint",
		PARRY_GLINT_COLOR,
		Enum.Material.Neon,
		Enum.PartType.Ball,
		PARRY_GLINT_ALPHA
	)
	local pulse = PARRY_GLINT_SIZE + PARRY_GLINT_PULSE * math.abs(math.sin(clock * PARRY_GLINT_PULSE_FREQ))
	glint.Size = Vector3.one * pulse
	glint.Color = if math.sin(clock * PARRY_GLINT_FLICKER_FREQ) > 0 then PARRY_GLINT_COLOR else PARRY_GLINT_FLASH_COLOR
	glint.Transparency = PARRY_GLINT_ALPHA
	glint.Position = pos + PARRY_GLINT_LIFT + rig.body.CFrame.LookVector * PARRY_GLINT_FORWARD
end

-- Golden relic sanctuary shield bubble while buffed by a Predicador de Reliquias.
local function updateRelicShield(rig: Rig, model: Model, pos: Vector3, serverNow: number, clock: number)
	local relicShield = model:GetAttribute(Attr.Enemy.RelicShield)
	local relicHasteUntil = model:GetAttribute(Attr.Enemy.RelicHasteUntil)
	local hasRelicShield = type(relicShield) == "number" and relicShield > 0
	local hasRelicHaste = type(relicHasteUntil) == "number" and serverNow < relicHasteUntil
	if hasRelicShield or hasRelicHaste then
		local bubble = ensureRigPart(
			rig,
			"relicShieldBubble",
			"EnemyRelicShield",
			RELIC_SHIELD_COLOR,
			Enum.Material.ForceField,
			Enum.PartType.Ball,
			0.35
		)
		local pulse = 1 + RELIC_BUBBLE_PULSE_AMP * math.sin(clock * RELIC_BUBBLE_PULSE_FREQ)
		local diam = (math.max(rig.body.Size.X, rig.body.Size.Z) + RELIC_BUBBLE_PADDING) * pulse
		bubble.Size = Vector3.new(diam, (rig.body.Size.Y + RELIC_BUBBLE_PADDING) * pulse, diam)
		bubble.Position = pos + Vector3.new(0, 0.5, 0)
		bubble.Color = if hasRelicShield then RELIC_SHIELD_COLOR else RELIC_HASTE_COLOR
		bubble.Transparency = if hasRelicShield then 0.34 else 0.58
	else
		clearRigPart(rig, "relicShieldBubble")
	end
end

local function updateExpandedStatusOverlays(rig: Rig, model: Model, pos: Vector3, clock: number)
	-- Nigromante Vínculo de Hueso: 3 orbiting ivory bone plates around the protected ally.
	local boneShield = model:GetAttribute(Attr.Enemy.BoneShield)
	if type(boneShield) == "number" and boneShield > 0 then
		local orbs = rig.boneShieldOrbs
		if not orbs then
			local created: { Part } = {}
			for i = 1, 3 do
				local plate = makeVfxPart(
					`BoneShieldPlate_{i}`,
					Color3.fromRGB(224, 214, 188),
					Enum.Material.SmoothPlastic,
					Enum.PartType.Block,
					0.12
				)
				plate.Size = Vector3.new(0.45, 1.35, 0.95)
				table.insert(created, plate)
			end
			orbs = created
			rig.boneShieldOrbs = created
		end
		local orbitR = math.max(rig.body.Size.X, rig.body.Size.Z) * 0.55 + 1.8
		for i, plate in ipairs(orbs :: { Part }) do
			if plate.Parent then
				local ang = clock * 3.4 + (i - 1) * (math.pi * 2 / 3)
				local p = Vector3.new(pos.X + math.cos(ang) * orbitR, pos.Y + 0.6, pos.Z + math.sin(ang) * orbitR)
				plate.CFrame = CFrame.lookAt(p, Vector3.new(pos.X, p.Y, pos.Z))
			end
		end
	else
		clearRigPartList(rig, "boneShieldOrbs")
	end

	-- Centinela Gárgola Piel de Piedra: stony defensive carapace shell while petrified.
	if model:GetAttribute(Attr.Enemy.Petrified) == true then
		local shell = ensureRigPart(
			rig,
			"petrifyShell",
			"GargoylePetrifyShell",
			Color3.fromRGB(132, 134, 140),
			Enum.Material.Slate,
			Enum.PartType.Ball,
			0.38
		)
		local diam = math.max(rig.body.Size.X, rig.body.Size.Z) + 4.2
		shell.Size = Vector3.new(diam, rig.body.Size.Y + 3.4, diam)
		shell.Position = pos + Vector3.new(0, 0.4, 0)
	else
		clearRigPart(rig, "petrifyShell")
	end

	-- Caballero de la Ventisca: visible dark-frost cryo vent behind the back once reliquary shatters
	-- (works on both the skinned Blender MeshPart and any multi-part rig).
	if model:GetAttribute(Attr.Enemy.ReliquaryBroken) == true then
		local leak = ensureRigPart(
			rig,
			"reliquaryLeak",
			"FrostReliquaryBroken",
			Color3.fromRGB(58, 92, 118),
			Enum.Material.ForceField,
			Enum.PartType.Ball,
			0.48
		)
		local pulse = 1 + 0.12 * math.sin(clock * 12)
		leak.Size = Vector3.one * (2.6 * pulse)
		leak.Position = pos + Vector3.new(0, 0.9, 0) - rig.body.CFrame.LookVector * 1.65
	else
		clearRigPart(rig, "reliquaryLeak")
	end

	-- Artillero de Órgano Sobrecalentamiento: glowing hot-steam halo while venting.
	if model:GetAttribute(Attr.Enemy.Overheating) == true then
		local ring = ensureRigPart(
			rig,
			"overheatRing",
			"MinigunOverheatAura",
			Color3.fromRGB(255, 148, 68),
			Enum.Material.ForceField,
			Enum.PartType.Ball,
			0.45
		)
		local pulse = 1 + 0.08 * math.sin(clock * 16)
		ring.Size = Vector3.one * (8.5 * pulse)
		ring.Position = pos
	else
		clearRigPart(rig, "overheatRing")
	end

	-- Alquimista de la Peste Niebla de Esporas: eerie toxic spore cloak shimmer.
	if model:GetAttribute(Attr.Enemy.SmokeCloaked) == true then
		local cloak = ensureRigPart(
			rig,
			"smokeCloakShell",
			"AlchemistSporeCloak",
			Color3.fromRGB(92, 224, 68),
			Enum.Material.ForceField,
			Enum.PartType.Ball,
			0.42
		)
		cloak.Size = Vector3.new(5.8, 6.4, 5.8)
		cloak.Position = pos + Vector3.new(0, 0.4, 0)
	else
		clearRigPart(rig, "smokeCloakShell")
	end
end

function EnemyOverlays.updateStatusOverlays(
	rig: Rig,
	model: Model,
	pos: Vector3,
	isStunned: boolean,
	parryTelegraph: boolean,
	serverNow: number,
	clock: number
)
	updateAlertIcon(rig, model, clock)
	updateRelicShield(rig, model, pos, serverNow, clock)
	updateExpandedStatusOverlays(rig, model, pos, clock)
	updateStunHalo(rig, pos, isStunned, clock)
	updateFinishGlow(rig, model, clock)
	updateTargetMark(rig, model)
	updateAxeVisibility(rig, model)
	updateParryGlint(rig, pos, parryTelegraph, clock)
end

return EnemyOverlays
