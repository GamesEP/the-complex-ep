--!strict
--[[
	A fixed group of effect parts redrawn every frame (Voltaico's cage, for one).

	Moving a part through its own `CFrame` costs more than twice a slot in `BulkMoveTo`, and writing
	a value the part already has still costs a trip into the engine. So a caller sets every part
	every frame, the batch writes only what changed, and `flush` moves them all in one call.
]]

local PartBatch = {}

export type PartBatch = {
	parts: { Part },
	cframes: { CFrame },
	sizes: { Vector3 },
	colors: { Color3 },
	transparencies: { number },
}

-- As in `Parts.positionSegment`: ends this close are a point, drawn as a stub.
local MIN_DISTANCE = 1e-3
local STUB_LENGTH = 0.05
-- A shorter change than this is under a tenth of a pixel at the game's camera distance.
local SIZE_EPSILON = 1e-3

function PartBatch.new(parts: { Part }): PartBatch
	local batch: PartBatch = { parts = parts, cframes = {}, sizes = {}, colors = {}, transparencies = {} }
	for i, part in ipairs(parts) do
		batch.cframes[i] = part.CFrame
		batch.sizes[i] = part.Size
		batch.colors[i] = part.Color
		batch.transparencies[i] = part.Transparency
	end
	return batch
end

function PartBatch.set(
	batch: PartBatch,
	index: number,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	transparency: number
)
	local part = batch.parts[index]
	batch.cframes[index] = cframe
	if (batch.sizes[index] - size).Magnitude > SIZE_EPSILON then
		batch.sizes[index] = size
		part.Size = size
	end
	if batch.colors[index] ~= color then
		batch.colors[index] = color
		part.Color = color
	end
	if batch.transparencies[index] ~= transparency then
		batch.transparencies[index] = transparency
		part.Transparency = transparency
	end
end

-- Stretches part `index` along p0 -> p1, as `Vfx.positionSegment` does for a single part.
function PartBatch.segment(
	batch: PartBatch,
	index: number,
	p0: Vector3,
	p1: Vector3,
	thickness: number,
	color: Color3,
	transparency: number
)
	local length = (p1 - p0).Magnitude
	local isPoint = length < MIN_DISTANCE
	local cframe = if isPoint then CFrame.new(p0) else CFrame.lookAt((p0 + p1) * 0.5, p1)
	local size = Vector3.new(thickness, thickness, if isPoint then STUB_LENGTH else length)
	PartBatch.set(batch, index, cframe, size, color, transparency)
end

function PartBatch.flush(batch: PartBatch)
	workspace:BulkMoveTo(batch.parts, batch.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return PartBatch
