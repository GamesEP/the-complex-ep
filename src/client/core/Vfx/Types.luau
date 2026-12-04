--!strict
--[[
	Shared spec types, easing curves, and greyscale texture resolvers used across `client/core/Vfx`
	and the pooled textured VFX players (`GroundAoE`, `SlashVfx`, `ImpactVfx`, `BeamVfx`).
	See docs/combat.md, "Effect primitives".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local VfxTextures = require(Shared.core.VfxTextures)

export type RingSpec = {
	position: Vector3,
	from: number,
	to: number,
	color: Color3,
	duration: number,
	width: number?,
	-- Height the ring rises by over its life (a dome reads better rising a little).
	rise: number?,
	-- A wide faint second ring under the core one: the soft edge glow.
	halo: boolean?,
	-- Starting opacity, 0 transparent .. 1 solid (default 0.95).
	opacity: number?,
}

export type Circle = {
	-- Moves and resizes the ring; `transparency` 1 hides it.
	set: (self: Circle, position: Vector3, radius: number, width: number, transparency: number) -> (),
	destroy: (self: Circle) -> (),
}

export type BurstSpec = {
	position: Vector3,
	color: Color3,
	count: number,
	speed: NumberRange?,
	lifetime: NumberRange?,
	size: number?,
	spread: number?,
	texture: ("spark" | "glow" | "smoke")?,
	gravity: number?,
	drag: number?,
	emission: number?,
	-- Second colour the particles fade towards.
	fadeTo: Color3?,
	-- Axis the `spread` cone opens around (default straight up).
	direction: Vector3?,
}

export type FlashSpec = {
	position: Vector3,
	color: Color3,
	range: number?,
	brightness: number?,
	duration: number?,
}

export type PartSpec = {
	parent: Instance?,
	name: string?,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	smooth: boolean?,
	size: Vector3?,
	cframe: CFrame?,
}

export type TweenedPartSpec = {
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

export type SilhouetteSpec = {
	model: Model,
	name: string,
	color: Color3,
	transparency: number,
	duration: number,
	parent: Instance?,
	skipName: string?,
	skipTransparency: number?,
	lifetime: number?,
}

export type PillarSpec = {
	position: Vector3,
	radius: number,
	height: number,
	color: Color3,
	coreColor: Color3?,
	duration: number,
	rings: number?,
}

export type TetherSpec = {
	from: Vector3 | BasePart,
	to: Vector3 | BasePart,
	color: Color3,
	coreColor: Color3?,
	duration: number,
	width: number?,
	curve: number?,
	textureKey: string?,
	textureSpeed: number?,
	textureLength: number?,
}

export type LightningSpec = {
	from: Vector3,
	to: Vector3,
	color: Color3,
	coreColor: Color3?,
	duration: number?,
	segments: number?,
	jitter: number?,
	thickness: number?,
	branches: number?,
	reseedInterval: number?,
}

export type DebrisSpec = {
	origin: Vector3,
	count: number,
	radius: number?,
	color: Color3,
	accentColor: Color3?,
	speed: number?,
	upSpeed: number?,
	gravity: number?,
	duration: number?,
	size: number?,
	stretch: boolean?,
	material: Enum.Material?,
}

export type Context = {
	ensureHeartbeat: () -> (),
	ring: (spec: RingSpec) -> (),
}

local Types = {}

-- Non-linear ease curves shared by all client VFX players (3-beat timing: never linear fades).
local ease = {}

function ease.cubicOut(u: number): number
	local inv = 1 - math.clamp(u, 0, 1)
	return 1 - inv * inv * inv
end

function ease.quadIn(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c
end

function ease.quadOut(t: number): number
	local inv = 1 - math.clamp(t, 0, 1)
	return 1 - inv * inv
end

function ease.cubicInOut(t: number): number
	local c = math.clamp(t, 0, 1)
	if c < 0.5 then
		return 4 * c * c * c
	end
	return 1 - ((-2 * c + 2) ^ 3) / 2
end

function ease.quintOut(t: number): number
	local inv = 1 - math.clamp(t, 0, 1)
	return 1 - inv * inv * inv * inv * inv
end

Types.ease = ease

-- Resolves a `Config.VFX_TEXTURES` key to its server-resolved full-res image URI (falling back
-- to `VfxTextures.resolveSpec` when running offline or before `VfxAssetResolver` finishes).
function Types.resolveTexture(key: string): VfxTextures.ResolvedTexture
	local spec = VfxTextures.spec(key)
	local resolvedUri = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	if type(resolvedUri) == "string" and resolvedUri ~= "" then
		return {
			uri = resolvedUri,
			isUploaded = true,
			useFlipbook = (spec ~= nil and (spec.flipbookGrid or 0) > 1),
		}
	end
	local id = if spec then Assets.id(spec.file) else 0
	return VfxTextures.resolveSpec(spec, id)
end

function Types.resolveTextureUri(key: string?): string
	if not key or key == "" then
		return ""
	end
	return Types.resolveTexture(key).uri
end

return Types
