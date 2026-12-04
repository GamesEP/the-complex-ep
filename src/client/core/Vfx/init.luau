--!strict
--[[
	Shared client effect primitives the combat, enemy, revive, and run features draw with:
	- `Rings`   smooth Beam floor rings (`ring`, `circle`), `burst`s, and pooled `flash`es
	- `Dynamic` jagged `lightning` bolts, energy `pillar`s, curved `tether`s, and ballistic `debris`
	- `Parts`   inert/smooth parts (`part`, `smoothPart`, `spawnTweenedPart`), `silhouette`,
	            `getModelTemplate`, `flatUnit`, `positionSegment`, `destroyPartList`
	- `Types`   spec types, shared easing curves (`ease`), and `resolveTexture`/`resolveTextureUri`

	One lazy Heartbeat drives every live ring, flash, bolt, tether, and debris shard.
	See docs/combat.md, "Effect primitives".
]]

local RunService = game:GetService("RunService")

local Dynamic = require(script.Dynamic)
local Parts = require(script.Parts)
local Rings = require(script.Rings)
local Types = require(script.Types)

export type RingSpec = Types.RingSpec
export type Circle = Types.Circle
export type BurstSpec = Types.BurstSpec
export type FlashSpec = Types.FlashSpec
export type PartSpec = Types.PartSpec
export type TweenedPartSpec = Types.TweenedPartSpec
export type SilhouetteSpec = Types.SilhouetteSpec
export type PillarSpec = Types.PillarSpec
export type TetherSpec = Types.TetherSpec
export type LightningSpec = Types.LightningSpec
export type DebrisSpec = Types.DebrisSpec

local MAX_STEP_DT = 0.05

local heartbeat: RBXScriptConnection? = nil
local lastStepClock = os.clock()
local stepRings = Rings.step
local stepDynamic = Dynamic.step

local function step()
	local now = os.clock()
	local dt = math.clamp(now - lastStepClock, 0, MAX_STEP_DT)
	lastStepClock = now

	local ringsLive = stepRings(now)
	local dynamicLive = stepDynamic(now, dt)
	if not ringsLive and not dynamicLive and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

local function ensureHeartbeat()
	if not heartbeat then
		lastStepClock = os.clock()
		heartbeat = RunService.Heartbeat:Connect(step)
	end
end

local context: Types.Context = {
	ensureHeartbeat = ensureHeartbeat,
	ring = Rings.ring,
}
Rings.init(context)
Dynamic.init(context)

local Vfx = {
	-- Shared helpers for pooled textured VFX players.
	ease = Types.ease,
	resolveTexture = Types.resolveTexture,
	resolveTextureUri = Types.resolveTextureUri,
	getModelTemplate = Parts.getModelTemplate,

	-- Rings, bursts, flashes.
	ring = Rings.ring,
	circle = Rings.circle,
	burst = Rings.burst,
	flash = Rings.flash,

	-- Parts, silhouettes, segments.
	part = Parts.part,
	smoothPart = Parts.smoothPart,
	spawnTweenedPart = Parts.spawnTweenedPart,
	flatUnit = Parts.flatUnit,
	positionSegment = Parts.positionSegment,
	silhouette = Parts.silhouette,
	destroyPartList = Parts.destroyPartList,

	-- Dynamic primitives.
	lightning = Dynamic.lightning,
	pillar = Dynamic.pillar,
	tether = Dynamic.tether,
	debris = Dynamic.debris,
}

return Vfx
