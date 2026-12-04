--!strict
--[[
	The basic three-hit combo: pooled textured blade-slash crescents (`SlashVfx`), local windup
	pose, and pooled Gothic cross-flare impact / parry-deflect bursts (`ImpactVfx`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local CombatAudio = require(Shared.features.combat.CombatAudio)

local Client = script:FindFirstAncestor("Client")
local ImpactVfx = require(Client.core.ImpactVfx)
local SlashVfx = require(Client.core.SlashVfx)
local SoundPlayer = require(Client.core.SoundPlayer)
local Vfx = require(Client.core.Vfx)

local PlayerAnimator = require(script.Parent.Parent.PlayerAnimator)

local ComboVfx = {}

local SLASH_LIFT = 0.15
local FINISHER_BURST_LEAD = 2.6
local FINISHER_BURST_CORE = Color3.fromRGB(255, 244, 198)
local FINISHER_BURST_COLOR = Color3.fromRGB(248, 126, 42)
local FINISHER_BURST_COUNT = 14
local FINISHER_BURST_SPEED = NumberRange.new(18, 34)
local FINISHER_BURST_LIFETIME = NumberRange.new(0.16, 0.30)
local FINISHER_BURST_SIZE = 0.44
local FINISHER_BURST_SPREAD = 38
local FINISHER_BURST_DRAG = 4.5

local PARRY_RING_Y = 0.28
local PARRY_RING_FROM = 1.2
local PARRY_RING_TO = 8.5
local PARRY_RING_COLOR = Color3.fromRGB(255, 215, 85)
local PARRY_RING_SECONDS = 0.26
local PARRY_RING_WIDTH = 0.65
-- Perfect dodge flash (CD-05): the same ring grammar as the parry, in the blue that means "time".
local DODGE_RING_COLOR = Color3.fromRGB(90, 190, 255)
local DODGE_RING_TO = 11
local DODGE_RING_SECONDS = 0.38
-- Golpe de Gracia (CD-07): a white-gold burst and a wide ring, brighter than any combo hit.
local COUP_COLOR = Color3.fromRGB(255, 236, 180)
local COUP_FADE = Color3.fromRGB(255, 170, 60)
local COUP_RING_TO = 13
local COUP_RING_SECONDS = 0.45
local COUP_BURST_COUNT = 36
local COUP_BURST_SPEED = NumberRange.new(18, 34)
local COUP_BURST_LIFETIME = NumberRange.new(0.25, 0.55)

-- Pooled Gothic cross-flare impact burst on confirmed hitstop (`VfxImpactFlash.rbxmx`):
-- camera-facing star-glint + expanding shock ring + pooled sparks + 4x4 smoke + light flash.
function ComboVfx.hitSpark(position: Vector3, tier: string, armored: boolean?)
	local preset = if armored
		then "hitArmored"
		elseif tier == "heavy" then "hitHeavy"
		elseif tier == "medium" then "hitMedium"
		else "hitLight"
	ImpactVfx.play(preset, position)
end

-- Crisp golden Gothic parry deflect burst: pooled cathedral cross-flare + ground shock ring.
function ComboVfx.parryFlash(position: Vector3)
	local center = position + Vector3.new(0, 0.4, 0)
	local ground = Vector3.new(position.X, PARRY_RING_Y, position.Z)
	ImpactVfx.play("parryDeflect", center)
	Vfx.ring({
		position = ground,
		from = PARRY_RING_FROM,
		to = PARRY_RING_TO,
		color = PARRY_RING_COLOR,
		duration = PARRY_RING_SECONDS,
		width = PARRY_RING_WIDTH,
	})
end

function ComboVfx.perfectDodgeFlash(position: Vector3)
	Vfx.ring({
		position = Vector3.new(position.X, PARRY_RING_Y, position.Z),
		from = PARRY_RING_FROM,
		to = DODGE_RING_TO,
		color = DODGE_RING_COLOR,
		duration = DODGE_RING_SECONDS,
		width = PARRY_RING_WIDTH,
	})
end

function ComboVfx.coupDeGraceFlash(position: Vector3)
	Vfx.burst({
		position = position + Vector3.new(0, 1.2, 0),
		color = COUP_COLOR,
		fadeTo = COUP_FADE,
		count = COUP_BURST_COUNT,
		speed = COUP_BURST_SPEED,
		lifetime = COUP_BURST_LIFETIME,
		spread = 180,
		texture = "spark",
	})
	Vfx.ring({
		position = Vector3.new(position.X, PARRY_RING_Y, position.Z),
		from = PARRY_RING_FROM,
		to = COUP_RING_TO,
		color = COUP_COLOR,
		duration = COUP_RING_SECONDS,
		width = PARRY_RING_WIDTH,
	})
end

-- Plays only the local attack pose (used when a lunge starts so the windup plays during the
-- step-in and the attack audio fires at impact).
function ComboVfx.attackWindup(step: number)
	PlayerAnimator.playLocal("attack", step)
end

-- Pooled 3-layer textured forward crescent blade-slash for basic 3-hit melee combos (`VfxSlashArc.rbxmx`).
local function spawnLightSlashArc(root: BasePart, direction: Vector3, step: number)
	local dir = Vfx.flatUnit(direction)
	local isFinisher = step >= Config.COMBO_HITS
	local preset = if isFinisher then "finisher" elseif step == 2 then "light2" else "light1"
	local origin = root.Position + Vector3.new(0, SLASH_LIFT, 0)
	SlashVfx.play({
		preset = preset,
		origin = origin,
		direction = dir,
	})

	if isFinisher then
		Vfx.burst({
			position = origin + dir * FINISHER_BURST_LEAD,
			color = FINISHER_BURST_CORE,
			fadeTo = FINISHER_BURST_COLOR,
			count = FINISHER_BURST_COUNT,
			speed = FINISHER_BURST_SPEED,
			lifetime = FINISHER_BURST_LIFETIME,
			size = FINISHER_BURST_SIZE,
			spread = FINISHER_BURST_SPREAD,
			drag = FINISHER_BURST_DRAG,
			direction = dir,
		})
	end
end

function ComboVfx.slash(root: BasePart, direction: Vector3, step: number, animStarted: boolean?)
	SoundPlayer.play(CombatAudio.attackCue(step, Config.COMBO_HITS), nil, step)
	if not animStarted then
		PlayerAnimator.playLocal("attack", step)
	end
	if root and root.Parent then
		spawnLightSlashArc(root, direction, step)
	end
end

return ComboVfx
