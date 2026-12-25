--!strict
--[[
	Bespoke Dark Fantasy Gothic emblems for all 12 active abilities (`Config.ABILITIES`):
	  - `whirlwind`   (Torbellino / spin)
	  - `roar`        (Rugido / taunt)
	  - `cuirass`     (Coraza / bulwark & Coraza Templada / stat_hp)
	  - `lance`       (Estocada / stinger)
	  - `twinDaggers` (Vórtice / execute)
	  - `tripleSlash` (Corte Final / overdrive)
	  - `sanctuary`   (Santuario / healPulse)
	  - `stainedDome` (Barrera / protectField)
	  - `stormNova`   (Repulsión / shockwave)
	  - `sunLance`    (Lanza de Luz / lightLance)
	  - `frostSigil`  (Sello de Escarcha / frostSeal)
	  - `plagueScythe` (Guadaña de Peste / plagueScythe)

	All coordinates are authored on a crisp 56x56 medallion canvas centered at (28, 28).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.Palette)
local P = require(script.Parent.Primitives)

type ElementMap = P.ElementMap

local C = 28

local AbilityEmblems = {}

-- Torbellino (`spin`): twin opposing cyclone blades spiraling over a sharp metallic vortex.
function AbilityEmblems.whirlwind(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	P.texLayer(out, "Swirl", "whirlwindSwirl", C, C, 48, col, 0.32, z)
	P.ring(out, "OuterArc", C, C, 42, 42, 0, col, 1.4, z + 1, 0.35)
	for side = -1, 1, 2 do
		local tag = if side < 0 then "A" else "B"
		local base = if side < 0 then 0 else math.pi
		local prevX = C + math.cos(base) * 8
		local prevY = C + math.sin(base) * 8
		for step = 1, 4 do
			local u = step / 4
			local ang = base + u * 2.1
			local r = 8 + u * 13
			local nx = C + math.cos(ang) * r
			local ny = C + math.sin(ang) * r
			P.segment(out, `Blade{tag}_{step}`, prevX, prevY, nx, ny, 4.2 - u * 1.8, bright, z + 2, 0.08 + u * 0.12)
			prevX = nx
			prevY = ny
		end
	end
	P.diamond(out, "Hub", C, C, 10, bright, z + 3, 0.05, Theme.INK, 1)
	return out
end

-- Rugido (`taunt`): fanged war-helm / roaring maw radiating 3 concussive shock rings.
function AbilityEmblems.roar(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.5)
	local dark = P.mix(col, Theme.OBSIDIAN, 0.65)
	P.texLayer(out, "Star", "impactStar", C, C, 50, col, 0.45, z)
	P.ring(out, "Wave3", C, C, 46, 46, 0, col, 1.3, z + 1, 0.48)
	P.ring(out, "Wave2", C, C, 35, 35, 0, col, 1.6, z + 1, 0.25)
	P.ring(out, "Maw", C, C, 22, 24, 0, bright, 1.8, z + 2, 0.08, dark, 0.15)
	-- Upper & lower fangs framing the war cry.
	for _, dx in ipairs({ -5, 0, 5 }) do
		P.bar(out, `FangT_{dx}`, C + dx, C - 6, 3, 7, 0, bright, z + 3, 0.05, 1)
		P.bar(out, `FangB_{dx}`, C + dx, C + 6, 3, 6, 0, bright, z + 3, 0.1, 1)
	end
	-- Radial sonic spikes.
	for i = 0, 7 do
		local ang = math.rad(i * 45)
		P.segment(
			out,
			`Spike_{i}`,
			C + math.cos(ang) * 14,
			C + math.sin(ang) * 14,
			C + math.cos(ang) * 23,
			C + math.sin(ang) * 23,
			1.8,
			bright,
			z + 2,
			0.25
		)
	end
	return out
end

-- Coraza (`bulwark`) & Coraza Templada (`stat_hp`): sculpted Gothic plate cuirass with gorget,
-- layered angled pauldrons, beveled breastplate, riveted faulds, and bright central keel.
function AbilityEmblems.cuirass(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local metal = P.mix(col, Theme.STEEL_TOP, 0.32)
	local deep = P.mix(col, Theme.OBSIDIAN, 0.6)
	local glint = P.mix(col, Theme.TEXT, 0.55)
	P.texLayer(out, "Glow", "softGlow", C, C, 46, col, 0.55, z)

	-- Layered scalloped pauldrons (left & right).
	for _, s in ipairs({ -1, 1 }) do
		local tag = if s < 0 then "L" else "R"
		out[`PauldronTop_{tag}`] = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(C + s * 15, C - 9),
			Size = UDim2.fromOffset(14, 10),
			Rotation = s * 24,
			BackgroundColor3 = metal,
			BackgroundTransparency = 0.08,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 4) }),
			Edge = React.createElement("UIStroke", { Color = glint, Thickness = 1.2, Transparency = 0.2 }),
		})
		P.bar(out, `PauldronLow_{tag}`, C + s * 16, C - 3, 10, 5, s * 32, deep, z + 1, 0.08, 2)
		-- Breastplate rib contour lines.
		P.segment(out, `Rib_{tag}`, C + s * 2, C - 4, C + s * 9, C - 7, 1.5, glint, z + 4, 0.25)
	end

	-- Neck gorget collar.
	P.bar(out, "Gorget", C, C - 14, 14, 5, 0, glint, z + 3, 0.12, 2)
	-- Main sculpted torso breastplate + tapered waist point.
	P.heaterShield(out, "Torso", C, C + 1, 0.92, col, glint, z + 2)
	-- Waist belt + twin fauld tassets.
	P.bar(out, "Belt", C, C + 11, 20, 3, 0, col, z + 4, 0.05, 1)
	P.bar(out, "TassetL", C - 6, C + 16, 8, 6, 12, metal, z + 2, 0.12, 2)
	P.bar(out, "TassetR", C + 6, C + 16, 8, 6, -12, metal, z + 2, 0.12, 2)
	P.diamond(out, "Buckle", C, C + 11, 5, glint, z + 5, 0.04)
	return out
end

-- Estocada (`stinger`): diagonal piercing rapier/lance with diamond tip, baroque guard & speed trails.
function AbilityEmblems.lance(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.texLayer(out, "Flash", "impactStar", C + 11, C - 11, 30, col, 0.35, z)
	-- 3 diagonal piercing slipstream lines.
	P.segment(out, "Trail1", C - 20, C + 6, C + 4, C - 18, 1.6, col, z + 1, 0.42)
	P.segment(out, "Trail2", C - 6, C + 20, C + 18, C - 4, 1.6, col, z + 1, 0.42)
	P.segment(out, "Trail3", C - 18, C + 18, C + 14, C - 14, 2.2, col, z + 1, 0.3)
	-- Tapered piercing lance blade + bright fuller.
	P.segment(out, "Shaft", C - 14, C + 14, C + 14, C - 14, 4.5, col, z + 2, 0.06)
	P.segment(out, "Fuller", C - 8, C + 8, C + 15, C - 15, 2.0, bright, z + 3, 0.04)
	P.diamond(out, "Tip", C + 15, C - 15, 8, bright, z + 4, 0.02)
	-- Crossguard & pommel.
	P.bar(out, "Guard", C - 8, C + 8, 16, 3.5, 45, bright, z + 4, 0.04, 2)
	P.diamond(out, "Pommel", C - 16, C + 16, 6, col, z + 4, 0.05, bright, 1)
	return out
end

-- Vórtice (`execute`): twin curved boomerang daggers orbiting along an elliptical arc.
function AbilityEmblems.twinDaggers(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.58)
	P.ring(out, "Orbit", C, C, 42, 26, -24, col, 1.6, z + 1, 0.32)
	P.ring(out, "OrbitInner", C, C, 30, 16, -24, bright, 1.1, z + 1, 0.52)
	for _, s in ipairs({ -1, 1 }) do
		local tag = if s < 0 then "A" else "B"
		local bx = C + s * 11
		local by = C - s * 8
		local rot = if s < 0 then -38 else 142
		P.bar(out, `Blade_{tag}`, bx, by, 18, 4, rot, bright, z + 3, 0.04, 2)
		P.bar(out, `Edge_{tag}`, bx + s * 2, by - s * 2, 12, 2, rot, col, z + 4, 0.1, 1, false)
		P.bar(out, `Guard_{tag}`, bx - s * 6, by + s * 4, 9, 2.5, rot + 90, col, z + 4, 0.06, 1)
	end
	P.diamond(out, "Center", C, C, 7, col, z + 2, 0.25, bright, 1)
	return out
end

-- Corte Final (`overdrive`): three jagged criss-crossing judgment slashes with bright impact star.
function AbilityEmblems.tripleSlash(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.68)
	P.texLayer(out, "Star", "impactStar", C, C, 46, col, 0.34, z)
	local slashes = {
		{ -19, -12, 19, 12, 4.2 },
		{ -17, 16, 18, -15, 4.6 },
		{ -12, -19, 14, 19, 3.6 },
	}
	for i, s in ipairs(slashes) do
		P.segment(out, `Glow_{i}`, C + s[1], C + s[2], C + s[3], C + s[4], s[5] + 2.4, col, z + 1, 0.45)
		P.segment(out, `Core_{i}`, C + s[1], C + s[2], C + s[3], C + s[4], s[5] * 0.62, bright, z + 2, 0.04)
	end
	P.diamond(out, "Clash", C, C, 9, bright, z + 3, 0.02)
	return out
end

-- Santuario (`healPulse`): Gothic cathedral rose-window with 8 radiating petals & central cross.
function AbilityEmblems.sanctuary(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	local dark = P.mix(col, Theme.OBSIDIAN, 0.62)
	P.ring(out, "Outer", C, C, 46, 46, 0, col, 1.8, z + 1, 0.14)
	P.ring(out, "Inner", C, C, 22, 22, 0, bright, 1.5, z + 2, 0.15, dark, 0.22)
	for i = 0, 7 do
		local ang = i * 45 + 22.5
		local rad = math.rad(ang)
		P.ring(
			out,
			`Petal_{i}`,
			C + math.cos(rad) * 16,
			C + math.sin(rad) * 16,
			11,
			5.5,
			ang,
			col,
			1.2,
			z + 1,
			0.22,
			col,
			0.78
		)
	end
	-- Central flared Gothic cross.
	P.bar(out, "CrossH", C, C, 16, 4, 0, bright, z + 3, 0.02, 2)
	P.bar(out, "CrossV", C, C, 4, 16, 0, bright, z + 3, 0.02, 2)
	P.diamond(out, "CrossHub", C, C, 6, bright, z + 4, 0.02)
	return out
end

-- Barrera (`protectField`): pointed cathedral stained-glass dome with lead ribs & central aegis.
function AbilityEmblems.stainedDome(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	local fill = P.mix(col, Theme.OBSIDIAN, 0.62)
	P.ring(out, "Dome", C, C + 1, 44, 44, 0, bright, 2.0, z + 1, 0.12, fill, 0.35)
	-- Stained-glass mullion ribs radiating from base.
	for _, dx in ipairs({ -12, 0, 12 }) do
		P.segment(out, `Rib_{dx}`, C + dx * 0.4, C + 18, C + dx, C - 16, 1.3, col, z + 2, 0.32)
	end
	P.segment(out, "Crossbar", C - 19, C + 2, C + 19, C + 2, 1.3, col, z + 2, 0.32)
	P.heaterShield(out, "Aegis", C, C + 1, 0.64, col, bright, z + 3)
	return out
end

-- Repulsión (`shockwave`): expanding shock ring emitting 6 jagged lightning arcs outward.
function AbilityEmblems.stormNova(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.texLayer(out, "Glow", "softGlow", C, C, 46, col, 0.45, z)
	P.ring(out, "Ring", C, C, 38, 38, 0, col, 1.8, z + 1, 0.2)
	for i = 0, 5 do
		local ang = math.rad(i * 60 + 15)
		local p1x, p1y = C + math.cos(ang) * 7, C + math.sin(ang) * 7
		local p2x, p2y = C + math.cos(ang + 0.22) * 14, C + math.sin(ang + 0.22) * 14
		local p3x, p3y = C + math.cos(ang - 0.14) * 23, C + math.sin(ang - 0.14) * 23
		P.segment(out, `BoltA_{i}`, p1x, p1y, p2x, p2y, 2.6, bright, z + 2, 0.06)
		P.segment(out, `BoltB_{i}`, p2x, p2y, p3x, p3y, 2.2, col, z + 2, 0.1)
	end
	P.diamond(out, "Core", C, C, 9, bright, z + 3, 0.04, col, 1.2)
	return out
end

-- Lanza de Luz (`lightLance`): upright winged spear rising out of a half-risen sun. Upright, so it
-- never reads as Estocada's diagonal lance.
function AbilityEmblems.sunLance(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	local sunY = C + 7
	P.texLayer(out, "Glow", "softGlow", C, sunY, 44, col, 0.45, z)
	for i, deg in ipairs({ 0, 32, 148, 180 }) do
		local ang = math.rad(-deg)
		P.segment(
			out,
			`Ray_{i}`,
			C + math.cos(ang) * 13,
			sunY + math.sin(ang) * 13,
			C + math.cos(ang) * 20,
			sunY + math.sin(ang) * 20,
			2.6,
			col,
			z + 1,
			0.1
		)
	end
	P.ring(out, "Sun", C, sunY, 20, 20, 0, col, 2.0, z + 2, 0.06, col, 0.45)
	P.bar(out, "Shaft", C, C + 4, 4, 36, 0, bright, z + 3, 0.04, 2)
	for _, s in ipairs({ -1, 1 }) do
		local tag = if s < 0 then "L" else "R"
		P.segment(out, `Wing_{tag}`, C + s * 2, C - 8, C + s * 8, C - 12, 2.8, col, z + 3, 0.05)
	end
	P.bar(out, "Head", C, C - 15, 6, 12, 0, bright, z + 4, 0.02, 2)
	P.diamond(out, "Tip", C, C - 20, 6, bright, z + 4, 0.02)
	return out
end

-- Sello de Escarcha (`frostSeal`): a floor seal, two rings with rune ticks between them, closed
-- around a small bare snowflake. The rings are what tell it from the Escarcha infusion's crystal.
function AbilityEmblems.frostSigil(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	local dark = P.mix(col, Theme.OBSIDIAN, 0.62)
	P.ring(out, "Outer", C, C, 44, 44, 0, bright, 2.0, z + 1, 0.08)
	P.ring(out, "Inner", C, C, 31, 31, 0, col, 1.6, z + 1, 0.12, dark, 0.3)
	for i = 0, 5 do
		local deg = i * 60
		local ang = math.rad(deg)
		P.bar(out, `Rune_{i}`, C + math.cos(ang) * 19, C + math.sin(ang) * 19, 5, 3, deg, bright, z + 2, 0.06, 1)
	end
	for i = 0, 2 do
		P.bar(out, `Arm_{i}`, C, C, 23, 2.8, i * 60 + 30, bright, z + 3, 0.04, 1)
	end
	P.diamond(out, "Core", C, C, 7, bright, z + 4, 0.02, col, 1.2)
	return out
end

-- Guadaña de Peste (`plagueScythe`): long snath, one curved blade and the poison dripping off it.
function AbilityEmblems.plagueScythe(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	P.texLayer(out, "Glow", "softGlow", C - 4, C - 6, 40, col, 0.55, z)
	P.segment(out, "Snath", C - 5, C + 21, C + 13, C - 17, 3.6, Theme.BRONZE, z + 2, 0.04)
	P.segment(out, "Grip", C + 2, C + 5, C + 9, C + 8, 3.0, Theme.BRONZE, z + 2, 0.06)
	local blade = {
		{ 13, -16, 4, -19, 6.0 },
		{ 5, -19, -5, -17, 5.6 },
		{ -4, -17, -13, -11, 4.6 },
		{ -12, -12, -18, -3, 3.2 },
	}
	for i, s in ipairs(blade) do
		P.segment(out, `Blade_{i}`, C + s[1], C + s[2], C + s[3], C + s[4], s[5], bright, z + 3, 0.03)
	end
	P.diamond(out, "Collar", C + 12, C - 16, 7, col, z + 4, 0.04, bright, 1.2)
	P.ring(out, "Drop1", C - 17, C + 6, 5, 7, 0, col, 1.0, z + 3, 0.1, col, 0.05)
	P.ring(out, "Drop2", C - 9, C - 2, 4, 6, 0, col, 1.0, z + 3, 0.1, col, 0.05)
	P.ring(out, "Drop3", C - 13, C + 15, 3, 4, 0, col, 1.0, z + 3, 0.1, col, 0.15)
	return out
end

return AbilityEmblems
