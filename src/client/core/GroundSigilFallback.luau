--!strict
--[[
	Procedural 2D vector ground-sigil fallbacks for `GroundAoE` `SurfaceGui` layers.

	Why: `Config.VFX_TEXTURES` declares high-res greyscale PNGs (`vfx-sanctuary-rose.png`,
	`vfx-electric-ring.png`, `vfx-shadow-vortex.png`, `vfx-necro-sigil.png`, `vfx-scorch-crater.png`)
	that are uploaded to GamesEP when `staging` runs `scripts/sync-assets.sh`. Until a texture has
	an uploaded ID in `AssetIds.json` (`tex.uri == ""`), `GroundAoE` uses this module inside its
	already-pooled `SurfaceGui` so every ability still displays its unmistakable custom symbol
	(rotating and fading smoothly) instead of a plain blank circle.

	The instant `AssetIds.json` carries the uploaded ID (`tex.uri ~= ""`), `GroundAoE` hides this
	fallback container and renders the uploaded PNG directly.
]]

local GroundSigilFallback = {}

export type SigilTintTarget = {
	frame: Frame,
	stroke: UIStroke?,
	fillWeight: number,
	strokeWeight: number,
}

export type SigilCache = {
	container: Frame,
	currentKey: string,
	targets: { SigilTintTarget },
}

local CANVAS = 512
local HALF = CANVAS * 0.5

local function makeBar(
	parent: Instance,
	targets: { SigilTintTarget },
	cx: number,
	cy: number,
	w: number,
	h: number,
	rotDeg: number,
	fillWeight: number,
	roundRadius: number?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(cx, cy)
	f.Size = UDim2.fromOffset(w, h)
	f.Rotation = rotDeg
	f.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Parent = parent
	if roundRadius and roundRadius > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, roundRadius)
		corner.Parent = f
	end
	table.insert(targets, { frame = f, stroke = nil, fillWeight = fillWeight, strokeWeight = 0 })
	return f
end

local function makeRing(
	parent: Instance,
	targets: { SigilTintTarget },
	cx: number,
	cy: number,
	w: number,
	h: number,
	rotDeg: number,
	thickness: number,
	strokeWeight: number,
	fillWeight: number?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(cx, cy)
	f.Size = UDim2.fromOffset(w, h)
	f.Rotation = rotDeg
	f.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = f

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = thickness
	stroke.Transparency = 1
	stroke.Parent = f

	table.insert(targets, {
		frame = f,
		stroke = stroke,
		fillWeight = fillWeight or 0,
		strokeWeight = strokeWeight,
	})
	return f
end

local function makeSegment(
	parent: Instance,
	targets: { SigilTintTarget },
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thickness: number,
	weight: number
)
	local dx = x2 - x1
	local dy = y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then
		return
	end
	local rot = math.deg(math.atan2(dy, dx))
	makeBar(parent, targets, (x1 + x2) * 0.5, (y1 + y2) * 0.5, len + thickness * 0.4, thickness, rot, weight, thickness)
end

local function buildSanctuaryRose(container: Frame, targets: { SigilTintTarget })
	-- Outer cathedral rose-window rings + inner sanctum halo.
	makeRing(container, targets, HALF, HALF, 466, 466, 0, 5.5, 0.95)
	makeRing(container, targets, HALF, HALF, 444, 444, 0, 2.4, 0.65)
	makeRing(container, targets, HALF, HALF, 194, 194, 0, 4.5, 0.92, 0.14)
	makeRing(container, targets, HALF, HALF, 174, 174, 0, 2.0, 0.55)

	-- 8 cathedral stained-glass petals + divider spokes.
	for i = 0, 7 do
		local spokeRad = math.rad(i * 45)
		makeSegment(
			container,
			targets,
			HALF + math.cos(spokeRad) * 98,
			HALF + math.sin(spokeRad) * 98,
			HALF + math.cos(spokeRad) * 224,
			HALF + math.sin(spokeRad) * 224,
			2.4,
			0.45
		)
		local petalAngle = i * 45 + 22.5
		local petalRad = math.rad(petalAngle)
		local px = HALF + math.cos(petalRad) * 158
		local py = HALF + math.sin(petalRad) * 158
		makeRing(container, targets, px, py, 108, 56, petalAngle, 3.6, 0.9, 0.12)
		makeRing(container, targets, px, py, 86, 36, petalAngle, 1.8, 0.52)
		local dotX = HALF + math.cos(petalRad) * 186
		local dotY = HALF + math.sin(petalRad) * 186
		makeRing(container, targets, dotX, dotY, 16, 16, 0, 2.2, 0.85)
	end

	-- Central glowing Gothic cross with flared arms.
	makeBar(container, targets, HALF, HALF, 128, 26, 0, 1.0, 10)
	makeBar(container, targets, HALF, HALF, 26, 128, 0, 1.0, 10)
	makeBar(container, targets, HALF, HALF, 38, 38, 45, 0.95, 4)
end

local function buildElectricRing(container: Frame, targets: { SigilTintTarget })
	-- Deterministic jagged high-voltage crown matching `vfx-electric-ring.png`.
	local segments = 24
	local ptsX: { number } = {}
	local ptsY: { number } = {}
	for i = 1, segments do
		local ang = ((i - 1) / segments) * math.pi * 2
		local jitter = if i % 3 == 0 then 212 elseif i % 2 == 0 then 176 else 196
		ptsX[i] = HALF + math.cos(ang) * jitter
		ptsY[i] = HALF + math.sin(ang) * jitter
	end

	for i = 1, segments do
		local nxt = (i % segments) + 1
		local mx = (ptsX[i] + ptsX[nxt]) * 0.5 + math.cos(i * 2.1) * 14
		local my = (ptsY[i] + ptsY[nxt]) * 0.5 + math.sin(i * 2.7) * 14
		makeSegment(container, targets, ptsX[i], ptsY[i], mx, my, 4.5, 0.98)
		makeSegment(container, targets, mx, my, ptsX[nxt], ptsY[nxt], 4.0, 0.92)

		-- Secondary jagged inner arc & lightning forks crackling toward the center.
		if i % 3 == 0 then
			local ang = ((i - 1) / segments) * math.pi * 2
			local inX = HALF + math.cos(ang + 0.14) * 124
			local inY = HALF + math.sin(ang + 0.14) * 124
			local tipX = HALF + math.cos(ang - 0.18) * 84
			local tipY = HALF + math.sin(ang - 0.18) * 84
			makeSegment(container, targets, ptsX[i], ptsY[i], inX, inY, 3.6, 0.88)
			makeSegment(container, targets, inX, inY, tipX, tipY, 2.6, 0.7)
			makeBar(container, targets, ptsX[i], ptsY[i], 14, 14, 45, 1.0, 2)
		elseif i % 2 == 0 then
			local ang = ((i - 1) / segments) * math.pi * 2
			local bX = HALF + math.cos(ang - 0.2) * 146
			local bY = HALF + math.sin(ang - 0.2) * 146
			makeSegment(container, targets, ptsX[i], ptsY[i], bX, bY, 2.4, 0.62)
		end
	end
end

local function buildShadowVortex(container: Frame, targets: { SigilTintTarget })
	-- 6 spiraling shadow-blade tendrils curling clockwise into a dark abyssal core.
	local arms = 6
	local steps = 6
	for arm = 0, arms - 1 do
		local baseAng = (arm / arms) * math.pi * 2
		local prevX = HALF + math.cos(baseAng) * 56
		local prevY = HALF + math.sin(baseAng) * 56
		for s = 1, steps do
			local u = s / steps
			local ang = baseAng + u * 1.48
			local r = 56 + u * 172
			local nx = HALF + math.cos(ang) * r
			local ny = HALF + math.sin(ang) * r
			local thick = 26 * (1 - 0.58 * u)
			local weight = 0.94 * (1 - 0.35 * u)
			makeSegment(container, targets, prevX, prevY, nx, ny, thick, weight)
			-- Sharp leading crescent highlight edge.
			local edgeAng = ang - 0.08
			local ex = HALF + math.cos(edgeAng) * (r + 5)
			local ey = HALF + math.sin(edgeAng) * (r + 5)
			makeSegment(container, targets, prevX, prevY, ex, ey, 4.5, 1.0 * (1 - 0.2 * u))
			prevX = nx
			prevY = ny
		end
	end
end

local function buildNecroSigil(container: Frame, targets: { SigilTintTarget })
	-- Fractured outer hexagon + twin overlapping equilateral triangles (bone hexagram) + inner diamond.
	local rOuter = 216
	local vertsX: { number } = {}
	local vertsY: { number } = {}
	for i = 1, 6 do
		local ang = math.rad(-90 + (i - 1) * 60)
		vertsX[i] = HALF + math.cos(ang) * rOuter
		vertsY[i] = HALF + math.sin(ang) * rOuter
	end

	-- Outer fractured hex perimeter (short gaps at each vertex).
	for i = 1, 6 do
		local nxt = (i % 6) + 1
		local sx = vertsX[i] + (vertsX[nxt] - vertsX[i]) * 0.14
		local sy = vertsY[i] + (vertsY[nxt] - vertsY[i]) * 0.14
		local ex = vertsX[i] + (vertsX[nxt] - vertsX[i]) * 0.86
		local ey = vertsY[i] + (vertsY[nxt] - vertsY[i]) * 0.86
		makeSegment(container, targets, sx, sy, ex, ey, 4.0, 0.72)
		-- Sharp bone-shard vertex tips.
		local rot = -90 + (i - 1) * 60
		makeBar(container, targets, vertsX[i], vertsY[i], 28, 12, rot, 1.0, 2)
	end

	-- Upward triangle (1 -> 3 -> 5) and downward triangle (2 -> 4 -> 6), double-lined.
	local tris = { { 1, 3, 5 }, { 2, 4, 6 } }
	for _, tri in ipairs(tris) do
		for k = 1, 3 do
			local a = tri[k]
			local b = tri[(k % 3) + 1]
			makeSegment(container, targets, vertsX[a], vertsY[a], vertsX[b], vertsY[b], 5.5, 0.96)
		end
	end

	-- Central vertical soul-diamond sigil.
	makeBar(container, targets, HALF, HALF, 28, 84, 0, 0.96, 12)
	makeRing(container, targets, HALF, HALF, 66, 124, 0, 3.6, 0.88)
end

local function buildScorchCrater(container: Frame, targets: { SigilTintTarget })
	-- Gunpowder blast starburst crater: molten core + 24 radial blast rays + outer scorch halo.
	makeRing(container, targets, HALF, HALF, 382, 382, 0, 22, 0.42)
	makeRing(container, targets, HALF, HALF, 152, 152, 0, 8, 0.85, 0.96)
	makeRing(container, targets, HALF, HALF, 96, 96, 0, 4, 0.95, 1.0)

	for i = 0, 23 do
		local ang = (i / 24) * math.pi * 2
		local innerR = 54
		local outerR = if i % 3 == 0 then 232 elseif i % 2 == 0 then 196 else 166
		local thick = if i % 3 == 0 then 9 else 5.5
		makeSegment(
			container,
			targets,
			HALF + math.cos(ang) * innerR,
			HALF + math.sin(ang) * innerR,
			HALF + math.cos(ang) * outerR,
			HALF + math.sin(ang) * outerR,
			thick,
			if i % 3 == 0 then 0.9 else 0.62
		)
	end
end

local function buildRuneCircle(container: Frame, targets: { SigilTintTarget })
	makeRing(container, targets, HALF, HALF, 456, 456, 0, 6, 0.96)
	makeRing(container, targets, HALF, HALF, 372, 372, 0, 3.5, 0.84)
	makeRing(container, targets, HALF, HALF, 260, 260, 0, 2.5, 0.68)
	for i = 0, 7 do
		local ang = math.rad(i * 45)
		local len = if i % 2 == 0 then 58 else 32
		makeBar(container, targets, HALF + math.cos(ang) * 208, HALF + math.sin(ang) * 208, len, 10, i * 45, 0.95, 3)
	end
end

local BUILDERS: { [string]: (Frame, { SigilTintTarget }) -> () } = {
	sanctuaryRose = buildSanctuaryRose,
	electricRing = buildElectricRing,
	shadowVortex = buildShadowVortex,
	necroSigil = buildNecroSigil,
	scorchCrater = buildScorchCrater,
	runeCircle = buildRuneCircle,
}

function GroundSigilFallback.hasKey(key: string?): boolean
	return key ~= nil and BUILDERS[key] ~= nil
end

function GroundSigilFallback.ensure(gui: SurfaceGui, key: string): SigilCache?
	local builder = BUILDERS[key]
	if not builder then
		return nil
	end

	local existing = gui:FindFirstChild("ProceduralSigil")
	local container: Frame
	if existing and existing:IsA("Frame") then
		container = existing
	else
		container = Instance.new("Frame")
		container.Name = "ProceduralSigil"
		container.AnchorPoint = Vector2.new(0.5, 0.5)
		container.Position = UDim2.fromScale(0.5, 0.5)
		container.Size = UDim2.fromOffset(CANVAS, CANVAS)
		container.BackgroundTransparency = 1
		container.BorderSizePixel = 0
		container.Visible = false
		container.Parent = gui
	end

	container:ClearAllChildren()
	local targets: { SigilTintTarget } = {}
	builder(container, targets)

	return {
		container = container,
		currentKey = key,
		targets = targets,
	}
end

function GroundSigilFallback.apply(cache: SigilCache, color: Color3, transparency: number, rotation: number?)
	local clamped = math.clamp(transparency, 0, 1)
	local visible = clamped < 0.99
	cache.container.Visible = visible
	if not visible then
		return
	end
	if rotation ~= nil then
		cache.container.Rotation = rotation
	end
	local alpha = 1 - clamped
	for _, t in ipairs(cache.targets) do
		if t.fillWeight > 0 then
			t.frame.BackgroundColor3 = color
			t.frame.BackgroundTransparency = math.clamp(1 - alpha * t.fillWeight, 0, 1)
		else
			t.frame.BackgroundTransparency = 1
		end
		if t.stroke and t.strokeWeight > 0 then
			t.stroke.Color = color
			t.stroke.Transparency = math.clamp(1 - alpha * t.strokeWeight, 0, 1)
		end
	end
end

function GroundSigilFallback.hide(cache: SigilCache?)
	if cache then
		cache.container.Visible = false
	end
end

return GroundSigilFallback
