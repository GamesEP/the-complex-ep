--!strict
--[[
	Bespoke Dark Fantasy Gothic emblems for Stats, Passives, Infusions, and Dúos:
	  Stats:     `runicBlade`, `wingedBoot`, `hourglass`, `critCrosshair`,
	             `bloodChalice`, `warhammer`, `parryCrest`
	  Passives:  `doubleWings`, `twinChevrons`, `shadowStride`, `swiftFlux`; `overchargeBolt` (Sobrecarga, storm)
	  Infusions: `frostCrystal`, `plagueFlask`, `relicSun`, `duoConvergence`

	Authored on the same 56x56 sculpted medallion canvas centered at (28, 28) as `AbilityEmblems`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Parent.Palette)
local P = require(script.Parent.Primitives)

type ElementMap = P.ElementMap

local C = 28

local UpgradeEmblems = {}

-- Filo Rúnico (`stat_dmg`): Gothic greatsword on a dramatic diagonal with glowing fuller & runes.
function UpgradeEmblems.runicBlade(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.texLayer(out, "Star", "impactStar", C + 5, C - 5, 42, col, 0.45, z)
	P.segment(out, "Blade", C - 10, C + 10, C + 15, C - 15, 6.2, col, z + 2, 0.06)
	P.segment(out, "Edge", C - 9, C + 9, C + 16, C - 16, 2.4, bright, z + 3, 0.04)
	P.diamond(out, "Tip", C + 16, C - 16, 8, bright, z + 3, 0.04)
	P.bar(out, "Guard", C - 8, C + 8, 18, 4, 45, bright, z + 4, 0.04, 2)
	P.segment(out, "Grip", C - 10, C + 10, C - 16, C + 16, 3.6, Theme.BRONZE, z + 2, 0.05)
	P.diamond(out, "Pommel", C - 17, C + 17, 7, col, z + 4, 0.04, bright, 1.1)
	-- Floating arcane runes flanking the blade.
	P.diamond(out, "RuneL", C - 5, C - 8, 5, bright, z + 2, 0.18)
	P.diamond(out, "RuneR", C + 9, C + 5, 5, bright, z + 2, 0.18)
	return out
end

-- Represalia Sagrada (`stat_parry`): pointed Gothic heater shield backed by radiant shockwave
-- ring & pierced vertically by an upright holy greatsword.
function UpgradeEmblems.parryCrest(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.58)
	P.texLayer(out, "Burst", "impactStar", C, C, 50, col, 0.34, z)
	P.ring(out, "CounterRing", C, C, 44, 44, 0, col, 1.5, z + 1, 0.32)
	P.heaterShield(out, "Shield", C, C + 2, 0.96, col, bright, z + 2)
	-- Upright holy blade bisecting the crest.
	P.bar(out, "Blade", C, C - 2, 4, 40, 0, bright, z + 4, 0.04, 1)
	P.diamond(out, "Tip", C, C - 21, 6, bright, z + 5, 0.02)
	P.bar(out, "Guard", C, C + 10, 18, 3.5, 0, col, z + 5, 0.04, 2)
	P.diamond(out, "GuardGem", C, C + 10, 5, bright, z + 6, 0.02)
	P.diamond(out, "Pommel", C, C + 19, 5, col, z + 5, 0.06, bright, 1)
	return out
end

-- Paso Alado (`stat_spd`): sculpted swept Gothic wing (5 layered feathers) with speed streaks.
function UpgradeEmblems.wingedBoot(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	P.segment(out, "Wind1", C - 22, C + 10, C - 6, C + 10, 1.8, col, z + 1, 0.42)
	P.segment(out, "Wind2", C - 19, C + 16, C - 2, C + 16, 1.6, col, z + 1, 0.52)
	-- Wing spine + 5 gracefully graduated feathers sweeping up-right.
	P.segment(out, "Spine", C - 12, C + 8, C + 14, C - 14, 3.4, bright, z + 3, 0.06)
	local feathers = {
		{ 14, -13, 22, -32 },
		{ 10, -7, 20, -24 },
		{ 6, -1, 18, -16 },
		{ 2, 5, 16, -8 },
		{ -2, 10, 13, 2 },
	}
	for i, f in ipairs(feathers) do
		local c = if i <= 2 then bright else col
		P.bar(out, `Feather_{i}`, C + f[1] - 4, C + f[2], f[3], 4.2, f[4], c, z + 2, 0.08 + i * 0.04, 3)
	end
	return out
end

-- Ritmo Arcano (`stat_cdr`): antique bronze & arcane hourglass framed in a rune ring.
function UpgradeEmblems.hourglass(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.56)
	local glass = P.mix(col, Theme.OBSIDIAN, 0.6)
	P.texLayer(out, "Rune", "runeCircle", C, C, 50, col, 0.48, z)
	-- Top and bottom bronze caps + side pillars.
	P.bar(out, "CapT", C, C - 17, 24, 3.5, 0, bright, z + 3, 0.05, 2)
	P.bar(out, "CapB", C, C + 17, 24, 3.5, 0, bright, z + 3, 0.05, 2)
	P.bar(out, "PostL", C - 10, C, 2, 32, 0, col, z + 2, 0.25, 1, false)
	P.bar(out, "PostR", C + 10, C, 2, 32, 0, col, z + 2, 0.25, 1, false)
	-- Twin opposing sand bulbs + glowing sand stream.
	P.diamond(out, "BulbT", C, C - 9, 13, glass, z + 2, 0.15, col, 1.4)
	P.diamond(out, "BulbB", C, C + 9, 13, glass, z + 2, 0.15, col, 1.4)
	P.diamond(out, "SandB", C, C + 11, 7, bright, z + 3, 0.06)
	P.bar(out, "Stream", C, C, 2, 16, 0, bright, z + 3, 0.08, 1, false)
	return out
end

-- Estocada Letal (`stat_crit`): precision Gothic crosshair with 4 inward needles & crimson-gold glint.
function UpgradeEmblems.critCrosshair(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.64)
	P.texLayer(out, "Glint", "impactStar", C, C, 38, col, 0.28, z + 1)
	P.ring(out, "Outer", C, C, 40, 40, 0, col, 1.8, z + 1, 0.18)
	P.ring(out, "Inner", C, C, 22, 22, 0, bright, 1.2, z + 2, 0.35)
	for i = 0, 3 do
		local ang = math.rad(i * 90)
		P.segment(
			out,
			`Needle_{i}`,
			C + math.cos(ang) * 8,
			C + math.sin(ang) * 8,
			C + math.cos(ang) * 24,
			C + math.sin(ang) * 24,
			2.6,
			bright,
			z + 3,
			0.05
		)
	end
	P.diamond(out, "Bullseye", C, C, 8, bright, z + 4, 0.02, Theme.BLOOD_BRIGHT, 1.2)
	return out
end

-- Cáliz de Sangre (`stat_lifesteal`): sculpted Gothic goblet with a floating crimson drop above.
function UpgradeEmblems.bloodChalice(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.5)
	local crimson = Theme.BLOOD_BRIGHT
	P.texLayer(out, "Glow", "softGlow", C, C - 4, 42, crimson, 0.45, z)
	-- Floating blood drop above the rim.
	P.diamond(out, "Drop", C, C - 17, 7, crimson, z + 4, 0.04, bright, 1)
	-- Goblet cup bowl.
	out.Bowl = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(C, C - 3),
		Size = UDim2.fromOffset(22, 16),
		BackgroundColor3 = P.mix(col, Theme.OBSIDIAN, 0.45),
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ZIndex = z + 2,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 7) }),
		Edge = React.createElement("UIStroke", { Color = bright, Thickness = 1.5, Transparency = 0.12 }),
	})
	P.bar(out, "Rim", C, C - 10, 26, 3.5, 0, bright, z + 3, 0.04, 2)
	P.bar(out, "Wine", C, C - 6, 16, 4, 0, crimson, z + 3, 0.06, 2, false)
	-- Stem, knop, and flared Gothic base.
	P.bar(out, "Stem", C, C + 10, 4, 14, 0, col, z + 2, 0.06, 1)
	P.diamond(out, "Knop", C, C + 9, 7, bright, z + 3, 0.05)
	P.bar(out, "Base", C, C + 18, 20, 4, 0, bright, z + 3, 0.05, 2)
	return out
end

-- Temple del Acero (`stat_heavy_haste`): heavy Gothic warhammer & forge sparks.
function UpgradeEmblems.warhammer(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.55)
	P.texLayer(out, "Spark", "impactStar", C + 8, C - 10, 34, Theme.EMBER_CORE, 0.38, z)
	P.segment(out, "Haft", C - 14, C + 16, C + 10, C - 10, 4.2, Theme.BRONZE, z + 2, 0.05)
	P.diamond(out, "Butt", C - 15, C + 17, 6, col, z + 3, 0.05)
	-- Heavy beveled hammer head perpendicular to haft.
	out.Head = React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(C + 6, C - 7),
		Size = UDim2.fromOffset(26, 13),
		Rotation = 45,
		BackgroundColor3 = P.mix(col, Theme.STEEL_TOP, 0.35),
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		ZIndex = z + 3,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 3) }),
		Edge = React.createElement("UIStroke", { Color = bright, Thickness = 1.6, Transparency = 0.1 }),
	})
	P.bar(out, "HeadBand", C + 6, C - 7, 5, 14, 45, col, z + 4, 0.05, 1, false)
	P.diamond(out, "Spark1", C - 6, C - 16, 4, Theme.EMBER_CORE, z + 4, 0.05)
	P.diamond(out, "Spark2", C + 18, C + 4, 4, Theme.EMBER_CORE, z + 4, 0.05)
	return out
end

-- Doble Salto (`passive_double_jump`): twin ascending feathered wings over a spiraling wind glyph.
function UpgradeEmblems.doubleWings(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.58)
	P.texLayer(out, "Swirl", "whirlwindSwirl", C, C + 4, 44, col, 0.42, z)
	for _, s in ipairs({ -1, 1 }) do
		local tag = if s < 0 then "L" else "R"
		P.bar(out, `F1_{tag}`, C + s * 12, C - 9, 18, 4.2, s * -34, bright, z + 3, 0.05, 3)
		P.bar(out, `F2_{tag}`, C + s * 11, C - 2, 15, 3.8, s * -22, col, z + 2, 0.1, 3)
		P.bar(out, `F3_{tag}`, C + s * 9, C + 5, 12, 3.4, s * -10, col, z + 2, 0.18, 3)
	end
	-- Upward leap chevron between the wings.
	P.segment(out, "UpL", C - 6, C + 11, C, C + 4, 2.6, bright, z + 4, 0.06)
	P.segment(out, "UpR", C + 6, C + 11, C, C + 4, 2.6, bright, z + 4, 0.06)
	return out
end

-- Doble Dash (`passive_double_dash`): twin crisp layered momentum chevrons (`>>`) + speed streaks.
function UpgradeEmblems.twinChevrons(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.6)
	for idx, dx in ipairs({ -7, 7 }) do
		local c = if idx == 2 then bright else col
		local a = if idx == 2 then 0.04 else 0.2
		P.segment(out, `Top_{idx}`, C + dx - 8, C - 14, C + dx + 6, C, 4.2, c, z + idx + 1, a)
		P.segment(out, `Bot_{idx}`, C + dx - 8, C + 14, C + dx + 6, C, 4.2, c, z + idx + 1, a)
	end
	P.segment(out, "TrailT", C - 22, C - 7, C - 11, C - 7, 2.0, col, z + 1, 0.42)
	P.segment(out, "TrailB", C - 22, C + 7, C - 11, C + 7, 2.0, col, z + 1, 0.42)
	return out
end

-- Zancada Sombría (`passive_dash_boost`): elongated phantom dart arrow with shadowy wake.
function UpgradeEmblems.shadowStride(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.segment(out, "Wake1", C - 22, C - 9, C + 4, C - 9, 1.8, col, z + 1, 0.48)
	P.segment(out, "Wake2", C - 22, C + 9, C + 4, C + 9, 1.8, col, z + 1, 0.48)
	P.segment(out, "Shaft", C - 20, C, C + 16, C, 4.0, col, z + 2, 0.08)
	P.segment(out, "HeadT", C + 3, C - 12, C + 18, C, 4.2, bright, z + 3, 0.04)
	P.segment(out, "HeadB", C + 3, C + 12, C + 18, C, 4.2, bright, z + 3, 0.04)
	P.diamond(out, "Echo", C - 9, C, 8, bright, z + 3, 0.16)
	return out
end

-- Reflejos Ágiles (`passive_swift_dash`): rapid refresh arc wrapping an agile dash chevron.
function UpgradeEmblems.swiftFlux(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.6)
	P.ring(out, "Cycle", C, C, 40, 40, 0, col, 2.0, z + 1, 0.22)
	P.diamond(out, "NodeT", C, C - 20, 6, bright, z + 3, 0.04)
	P.diamond(out, "NodeB", C, C + 20, 6, col, z + 3, 0.12)
	P.segment(out, "ArrowT", C - 5, C - 10, C + 8, C, 3.8, bright, z + 3, 0.04)
	P.segment(out, "ArrowB", C - 5, C + 10, C + 8, C, 3.8, bright, z + 3, 0.04)
	P.segment(out, "Tail", C - 12, C, C + 4, C, 2.4, col, z + 2, 0.18)
	return out
end

-- Sobrecarga (the `overcharge` ability) & Storm infusions: jagged vertical lightning bolt inside a
-- charged arcane ring with 4 cardinal rune nodes.
function UpgradeEmblems.overchargeBolt(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.68)
	P.texLayer(out, "Glow", "softGlow", C, C, 48, col, 0.42, z)
	P.ring(out, "Ring", C, C, 42, 42, 0, col, 1.7, z + 1, 0.2)
	for i = 0, 3 do
		local ang = math.rad(i * 90)
		P.diamond(out, `Node_{i}`, C + math.cos(ang) * 21, C + math.sin(ang) * 21, 5, bright, z + 2, 0.08)
	end
	-- Crisp 3-segment Gothic lightning bolt.
	P.segment(out, "Bolt1", C + 5, C - 19, C - 6, C - 1, 4.6, bright, z + 3, 0.03)
	P.segment(out, "Bolt2", C - 6, C - 1, C + 7, C + 1, 4.4, bright, z + 3, 0.03)
	P.segment(out, "Bolt3", C + 7, C + 1, C - 5, C + 19, 4.6, bright, z + 3, 0.03)
	P.segment(out, "Core1", C + 5, C - 19, C - 6, C - 1, 2.0, Theme.TEXT, z + 4, 0.12)
	P.segment(out, "Core3", C + 7, C + 1, C - 5, C + 19, 2.0, Theme.TEXT, z + 4, 0.12)
	return out
end

-- Escarcha (`inf_frost_*`): 6-pointed crystalline snowflake with barbed ice branches & gem core.
function UpgradeEmblems.frostCrystal(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.65)
	for i = 0, 2 do
		local rot = i * 60
		P.bar(out, `Axis_{i}`, C, C, 42, 2.6, rot, bright, z + 2, 0.06, 1)
	end
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		local mx = C + math.cos(ang) * 14
		local my = C + math.sin(ang) * 14
		P.segment(
			out,
			`BarbA_{i}`,
			mx,
			my,
			mx + math.cos(ang + 0.85) * 6,
			my + math.sin(ang + 0.85) * 6,
			1.8,
			col,
			z + 2,
			0.14
		)
		P.segment(
			out,
			`BarbB_{i}`,
			mx,
			my,
			mx + math.cos(ang - 0.85) * 6,
			my + math.sin(ang - 0.85) * 6,
			1.8,
			col,
			z + 2,
			0.14
		)
	end
	P.diamond(out, "Core", C, C, 10, col, z + 3, 0.1, bright, 1.4)
	return out
end

-- Peste (`inf_plague_*`): alchemical plague flask with glowing toxic brew & rising bubbles.
function UpgradeEmblems.plagueFlask(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.5)
	local deep = P.mix(col, Theme.OBSIDIAN, 0.55)
	P.bar(out, "Cork", C, C - 18, 8, 5, 0, Theme.BRONZE, z + 3, 0.05, 1)
	P.bar(out, "Neck", C, C - 12, 8, 9, 0, deep, z + 2, 0.1, 2)
	P.bar(out, "NeckRim", C, C - 15, 12, 2.5, 0, bright, z + 3, 0.06, 1)
	P.ring(out, "Bulb", C, C + 5, 28, 26, 0, bright, 1.8, z + 2, 0.1, deep, 0.12)
	P.ring(out, "Brew", C, C + 8, 20, 14, 0, col, 1.0, z + 3, 0.25, col, 0.16)
	P.ring(out, "Bub1", C - 4, C + 6, 5, 5, 0, bright, 1.2, z + 4, 0.1)
	P.ring(out, "Bub2", C + 5, C + 2, 4, 4, 0, bright, 1.2, z + 4, 0.15)
	P.ring(out, "Bub3", C + 1, C - 22, 4, 4, 0, col, 1.2, z + 4, 0.25)
	return out
end

-- Reliquia (`inf_relic_*`): sacred cathedral sunburst with 8 alternating rays over a rune halo.
function UpgradeEmblems.relicSun(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.texLayer(out, "Rune", "runeCircle", C, C, 48, col, 0.4, z)
	for i = 0, 7 do
		local ang = math.rad(i * 45)
		local len = if i % 2 == 0 then 22 else 16
		local thick = if i % 2 == 0 then 3.2 else 2.0
		P.segment(
			out,
			`Ray_{i}`,
			C + math.cos(ang) * 7,
			C + math.sin(ang) * 7,
			C + math.cos(ang) * len,
			C + math.sin(ang) * len,
			thick,
			if i % 2 == 0 then bright else col,
			z + 2,
			0.06
		)
	end
	P.ring(out, "Halo", C, C, 18, 18, 0, bright, 1.6, z + 3, 0.1, col, 0.32)
	P.diamond(out, "Core", C, C, 7, bright, z + 4, 0.02)
	return out
end

-- Dúos (`duo_*`): twin interlocking elemental rings over a rune halo with central convergence star.
function UpgradeEmblems.duoConvergence(col: Color3, z: number): ElementMap
	local out: ElementMap = {}
	local bright = P.mix(col, Theme.TEXT, 0.62)
	P.texLayer(out, "Rune", "runeCircle", C, C, 50, col, 0.42, z)
	P.texLayer(out, "Star", "impactStar", C, C, 34, bright, 0.3, z + 2)
	P.ring(out, "RingL", C - 7, C, 28, 28, 0, col, 2.0, z + 1, 0.12)
	P.ring(out, "RingR", C + 7, C, 28, 28, 0, bright, 2.0, z + 1, 0.12)
	P.diamond(out, "Core", C, C, 10, bright, z + 3, 0.04, col, 1.4)
	return out
end

return UpgradeEmblems
