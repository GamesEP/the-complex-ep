--!strict
--[[
	Shared sculpted-metal vector primitives for Gothic upgrade card emblems (`CardEmblems/`).

	Every emblem uses the same dark-fantasy reliquary language:
	  - Recessed obsidian medallion with thin engraved rim & subtle radial glow
	  - Cast drop-shadow offset (+1, +2) for embossed 3D relief
	  - Forged metallic/arcane fill + crisp bone-ivory highlight edges
	Zero external image URLs — combines pure Luau vector shapes with uploaded project VFX
	textures (`softGlow`, `runeCircle`, `whirlwindSwirl`, `impactStar`) via `Attr.vfxImage`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.Palette)

local Primitives = {}

export type ElementMap = { [string]: any }

function Primitives.texUri(key: string): string
	local v = ReplicatedStorage:GetAttribute(Attr.vfxImage(key))
	return if type(v) == "string" then v else ""
end

function Primitives.mix(a: Color3, b: Color3, alpha: number): Color3
	return a:Lerp(b, alpha)
end

-- Crisp metallic/arcane bar with optional cast shadow and rounded tips.
function Primitives.bar(
	out: ElementMap,
	key: string,
	cx: number,
	cy: number,
	w: number,
	h: number,
	rot: number,
	col: Color3,
	z: number,
	alpha: number?,
	radius: number?,
	shadow: boolean?
)
	local a = alpha or 0.08
	if shadow ~= false then
		out[`{key}_S`] = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx + 1, cy + 2),
			Size = UDim2.fromOffset(w, h),
			Rotation = rot,
			BackgroundColor3 = Theme.INK,
			BackgroundTransparency = math.clamp(a + 0.35, 0, 0.92),
			BorderSizePixel = 0,
			ZIndex = z - 1,
		}, {
			Round = if radius and radius > 0
				then React.createElement("UICorner", { CornerRadius = UDim.new(0, radius) })
				else nil,
		})
	end
	out[key] = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		Rotation = rot,
		BackgroundColor3 = col,
		BackgroundTransparency = a,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = if radius and radius > 0
			then React.createElement("UICorner", { CornerRadius = UDim.new(0, radius) })
			else nil,
	})
end

-- Rotated diamond / jewel / pointed plate with optional outline stroke.
function Primitives.diamond(
	out: ElementMap,
	key: string,
	cx: number,
	cy: number,
	sz: number,
	col: Color3,
	z: number,
	fillAlpha: number?,
	strokeCol: Color3?,
	strokeThick: number?
)
	out[key] = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(sz, sz),
		Rotation = 45,
		BackgroundColor3 = col,
		BackgroundTransparency = fillAlpha or 0.12,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Edge = if strokeCol
			then React.createElement("UIStroke", {
				Color = strokeCol,
				Thickness = strokeThick or 1.2,
				Transparency = 0.2,
			})
			else nil,
	})
end

-- Circular or oval ring with optional fill.
function Primitives.ring(
	out: ElementMap,
	key: string,
	cx: number,
	cy: number,
	w: number,
	h: number,
	rot: number,
	strokeCol: Color3,
	thickness: number,
	z: number,
	strokeAlpha: number?,
	fillCol: Color3?,
	fillAlpha: number?
)
	out[key] = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		Rotation = rot,
		BackgroundColor3 = fillCol or strokeCol,
		BackgroundTransparency = fillAlpha or 1,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Edge = React.createElement("UIStroke", {
			Color = strokeCol,
			Thickness = thickness,
			Transparency = strokeAlpha or 0.15,
		}),
	})
end

-- Connects two 2D canvas coordinates with a clean rotated stroke bar.
function Primitives.segment(
	out: ElementMap,
	key: string,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thick: number,
	col: Color3,
	z: number,
	alpha: number?
)
	local dx = x2 - x1
	local dy = y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.5 then
		return
	end
	local rot = math.deg(math.atan2(dy, dx))
	Primitives.bar(out, key, (x1 + x2) * 0.5, (y1 + y2) * 0.5, len + thick * 0.35, thick, rot, col, z, alpha, thick)
end

-- Soft VFX texture backdrop (`softGlow`, `impactStar`, `whirlwindSwirl`, `runeCircle`).
function Primitives.texLayer(
	out: ElementMap,
	key: string,
	texName: string,
	cx: number,
	cy: number,
	sz: number,
	col: Color3,
	alpha: number,
	z: number,
	rot: number?
)
	local uri = Primitives.texUri(texName)
	if uri == "" then
		return
	end
	out[key] = React.createElement("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(sz, sz),
		Rotation = rot or 0,
		BackgroundTransparency = 1,
		Image = uri,
		ImageColor3 = col,
		ImageTransparency = alpha,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = z,
	})
end

-- Pointed medieval heater-shield silhouette (flat top + chamfered upper plate + tapered tip).
function Primitives.heaterShield(
	out: ElementMap,
	prefix: string,
	cx: number,
	cy: number,
	scale: number,
	col: Color3,
	rimCol: Color3,
	z: number
)
	local fill = Primitives.mix(col, Theme.OBSIDIAN, 0.58)
	local w = math.floor(26 * scale)
	local h = math.floor(17 * scale)
	local tipSz = math.floor(18.5 * scale)
	out[`{prefix}_Top`] = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy - math.floor(4 * scale)),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = fill,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 3) }),
		Edge = React.createElement("UIStroke", { Color = rimCol, Thickness = 1.5, Transparency = 0.12 }),
	})
	Primitives.diamond(out, `{prefix}_Tip`, cx, cy + math.floor(4 * scale), tipSz, fill, z, 0.08, rimCol, 1.5)
	-- Inner fill mask hides the seam between top plate and diamond tip.
	Primitives.bar(out, `{prefix}_Fill`, cx, cy - math.floor(1 * scale), w - 3, h - 2, 0, fill, z + 1, 0.05, 2, false)
	-- Vertical embossed steel ridge.
	Primitives.bar(
		out,
		`{prefix}_Ridge`,
		cx,
		cy + math.floor(1 * scale),
		2,
		math.floor(24 * scale),
		0,
		Primitives.mix(col, Theme.TEXT, 0.5),
		z + 2,
		0.25,
		1,
		false
	)
end

return Primitives
