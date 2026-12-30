--[[
	Geometric ability silhouettes for the Hazard Arc circular actuators.

	Every emblem renders in crisp pure white when ready (dimming to cool silver on cooldown) with
	dark-ink contrast rims so the silhouette pops cleanly over any colored actuator fill.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

type EmblemBuilder = (diameter: number, iconColor: any) -> { [string]: any }

type BarProps = {
	x: number,
	y: number,
	w: number,
	h: number,
	color: any,
	rotation: number?,
	transparency: number?,
	zIndex: number?,
	radius: number?,
	stroke: number?,
}

local function ring(x: number, y: number, size: number, color: any, thickness: number, transparency: number?)
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		Circle = React.createElement(ui.Round, { radius = ui.CORNER_ROUND }),
		Stroke = React.createElement("UIStroke", {
			Color = color,
			Thickness = thickness,
			Transparency = transparency,
		}),
	})
end

local function dot(x: number, y: number, size: number, color: any, strokeThickness: number)
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, {
		Circle = React.createElement(ui.Round, { radius = ui.CORNER_ROUND }),
		Stroke = React.createElement("UIStroke", {
			Color = ui.INK,
			Thickness = strokeThickness,
		}),
	})
end

local function bar(opts: BarProps)
	local children: { [string]: any } = {
		Round = React.createElement(ui.Round, { radius = opts.radius or 2 }),
	}
	if opts.stroke then
		children.Stroke = React.createElement("UIStroke", {
			Color = ui.INK,
			Thickness = opts.stroke,
		})
	end
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(opts.x, opts.y),
		Size = UDim2.fromOffset(opts.w, opts.h),
		Rotation = opts.rotation,
		BackgroundColor3 = opts.color,
		BackgroundTransparency = opts.transparency,
		BorderSizePixel = 0,
		ZIndex = opts.zIndex,
	}, children)
end

-- A bar whose ink rim sits under every other inked bar, so pieces that overlap read as one shape
-- instead of showing a rim across each joint.
local function inkedBar(out: { [string]: any }, key: string, opts: BarProps)
	local rim = table.clone(opts)
	rim.color = ui.INK
	rim.stroke = 1.4
	rim.zIndex = 2
	out[`{key}Rim`] = bar(rim)
	local face = table.clone(opts)
	face.zIndex = 3
	out[key] = bar(face)
end

-- Default / Torbellino (`spin`): cyclone vortex + crossed spin blades + core.
local function buildSpinEmblem(diameter: number, iconColor: any): { [string]: any }
	local outerRing = math.round(diameter * 0.56)
	local innerRing = math.round(diameter * 0.3)
	local slashLen = math.round(diameter * 0.56)
	local coreSize = math.round(diameter * 0.16)
	return {
		OuterRing = ring(0.5, 0.5, outerRing, iconColor, 2.8),
		InnerRing = ring(0.5, 0.5, innerRing, iconColor, 1.8, 0.2),
		BladeA = bar({
			x = 0.5,
			y = 0.5,
			w = slashLen,
			h = 5,
			rotation = 38,
			color = iconColor,
			zIndex = 2,
			stroke = 1.4,
		}),
		BladeB = bar({
			x = 0.5,
			y = 0.5,
			w = slashLen,
			h = 5,
			rotation = -38,
			color = iconColor,
			zIndex = 2,
			stroke = 1.4,
		}),
		Core = dot(0.5, 0.5, coreSize, iconColor, 1.5),
	}
end

local EMBLEMS: { [string]: EmblemBuilder } = {
	spin = buildSpinEmblem,

	-- Estocada (Damage forward thrust): spear shaft + arrowhead + speed streaks.
	stinger = function(diameter, iconColor)
		local shaftLen = math.round(diameter * 0.5)
		local headSz = math.round(diameter * 0.22)
		local streakLen = math.round(diameter * 0.28)
		return {
			Shaft = bar({ x = 0.45, y = 0.55, w = shaftLen, h = 5, rotation = -45, color = iconColor, stroke = 1.4 }),
			SpearHead = bar({
				x = 0.66,
				y = 0.34,
				w = headSz,
				h = headSz,
				rotation = 45,
				color = iconColor,
				zIndex = 3,
				stroke = 1.6,
			}),
			StreakTop = bar({
				x = 0.32,
				y = 0.36,
				w = streakLen,
				h = 3,
				rotation = -45,
				color = iconColor,
				transparency = 0.12,
			}),
			StreakBottom = bar({
				x = 0.62,
				y = 0.68,
				w = streakLen,
				h = 3,
				rotation = -45,
				color = iconColor,
				transparency = 0.12,
			}),
		}
	end,

	-- Corte Final (Damage 3 piercing slash waves): stacked crescent waves + core.
	overdrive = function(diameter, iconColor)
		local waveW = math.round(diameter * 0.52)
		local coreSz = math.round(diameter * 0.16)
		return {
			Wave1 = bar({
				x = 0.5,
				y = 0.29,
				w = math.round(waveW * 0.8),
				h = 4,
				rotation = -16,
				color = iconColor,
				stroke = 1.2,
			}),
			Wave2 = bar({
				x = 0.5,
				y = 0.5,
				w = waveW,
				h = 6,
				rotation = -16,
				color = iconColor,
				zIndex = 2,
				stroke = 1.4,
			}),
			Wave3 = bar({
				x = 0.5,
				y = 0.71,
				w = math.round(waveW * 0.88),
				h = 4,
				rotation = -16,
				color = iconColor,
				stroke = 1.2,
			}),
			Core = dot(0.5, 0.5, coreSz, iconColor, 1.4),
		}
	end,

	-- Rugido (war-cry stun): radiating sonic shock rings + diamond core + rays.
	taunt = function(diameter, iconColor)
		local outerSz = math.round(diameter * 0.62)
		local midSz = math.round(diameter * 0.4)
		local coreSz = math.round(diameter * 0.2)
		local rayLen = math.round(diameter * 0.18)
		return {
			OuterWave = ring(0.5, 0.52, outerSz, iconColor, 2.6, 0.05),
			MidWave = ring(0.5, 0.52, midSz, iconColor, 2.2),
			RoarCore = bar({
				x = 0.5,
				y = 0.52,
				w = coreSz,
				h = coreSz,
				rotation = 45,
				color = iconColor,
				zIndex = 3,
				stroke = 1.6,
			}),
			ShockRayL = bar({
				x = 0.24,
				y = 0.32,
				w = rayLen,
				h = 4,
				rotation = 35,
				color = iconColor,
				zIndex = 3,
				stroke = 1.2,
			}),
			ShockRayR = bar({
				x = 0.76,
				y = 0.32,
				w = rayLen,
				h = 4,
				rotation = -35,
				color = iconColor,
				zIndex = 3,
				stroke = 1.2,
			}),
		}
	end,

	-- Coraza (-75% armored shell): shield crest with dark inner armor cross.
	bulwark = function(diameter, iconColor)
		local shieldW = math.round(diameter * 0.46)
		local shieldH = math.round(diameter * 0.34)
		local tipSz = math.round(diameter * 0.32)
		return {
			ShieldTop = bar({
				x = 0.5,
				y = 0.41,
				w = shieldW,
				h = shieldH,
				color = iconColor,
				radius = 4,
				stroke = 1.8,
			}),
			ShieldBase = bar({
				x = 0.5,
				y = 0.56,
				w = tipSz,
				h = tipSz,
				rotation = 45,
				color = iconColor,
				radius = 3,
				stroke = 1.8,
			}),
			CoreVert = bar({ x = 0.5, y = 0.5, w = 4, h = math.round(diameter * 0.34), color = ui.INK, zIndex = 3 }),
			CoreHoriz = bar({ x = 0.5, y = 0.43, w = math.round(diameter * 0.26), h = 4, color = ui.INK, zIndex = 3 }),
		}
	end,

	-- Vórtice (Damage boomerang twin daggers): orbital ring + opposing blades + diamond hub.
	execute = function(diameter, iconColor)
		local ringSz = math.round(diameter * 0.58)
		local bladeLen = math.round(diameter * 0.46)
		local hubSz = math.round(diameter * 0.16)
		return {
			OrbitRing = ring(0.5, 0.5, ringSz, iconColor, 2.6),
			DaggerTop = bar({
				x = 0.57,
				y = 0.38,
				w = bladeLen,
				h = 5,
				rotation = -30,
				color = iconColor,
				zIndex = 2,
				stroke = 1.5,
			}),
			DaggerBottom = bar({
				x = 0.43,
				y = 0.62,
				w = bladeLen,
				h = 5,
				rotation = -30,
				color = iconColor,
				zIndex = 2,
				stroke = 1.5,
			}),
			Hub = bar({
				x = 0.5,
				y = 0.5,
				w = hubSz,
				h = hubSz,
				rotation = 45,
				color = iconColor,
				zIndex = 3,
				stroke = 1.5,
			}),
		}
	end,

	-- Santuario (10 s healing zone): zone halo + medical cross (+).
	healPulse = function(diameter, iconColor)
		local haloSz = math.round(diameter * 0.62)
		local armLen = math.round(diameter * 0.38)
		local armThick = math.max(math.round(diameter * 0.14), 7)
		return {
			ZoneHalo = ring(0.5, 0.5, haloSz, iconColor, 2.4),
			CrossV = bar({ x = 0.5, y = 0.5, w = armThick, h = armLen, color = iconColor, zIndex = 3, stroke = 1.5 }),
			CrossH = bar({ x = 0.5, y = 0.5, w = armLen, h = armThick, color = iconColor, zIndex = 3, stroke = 1.5 }),
		}
	end,

	-- Barrera (squad defense buff): barrier dome protecting 3 squad nodes.
	protectField = function(diameter, iconColor)
		local domeSz = math.round(diameter * 0.62)
		local pipSz = math.max(math.round(diameter * 0.13), 6)
		return {
			Dome = ring(0.5, 0.5, domeSz, iconColor, 2.8),
			PipCenter = dot(0.5, 0.41, pipSz + 2, iconColor, 1.4),
			PipLeft = dot(0.35, 0.58, pipSz, iconColor, 1.3),
			PipRight = dot(0.65, 0.58, pipSz, iconColor, 1.3),
		}
	end,

	-- Descarga (Chain Lightning Tempest): sharp zig-zag thunderbolt + electric halo.
	shockwave = function(diameter, iconColor)
		local segW = math.round(diameter * 0.30)
		local midW = math.round(diameter * 0.26)
		local sparkSz = math.max(math.round(diameter * 0.11), 5)
		return {
			OuterArc = ring(0.5, 0.5, math.round(diameter * 0.64), iconColor, 2.0, 0.25),
			BoltTop = bar({
				x = 0.52,
				y = 0.32,
				w = segW,
				h = 6,
				rotation = -58,
				color = iconColor,
				zIndex = 3,
				stroke = 1.4,
			}),
			BoltMid = bar({
				x = 0.50,
				y = 0.50,
				w = midW,
				h = 5,
				rotation = 12,
				color = iconColor,
				zIndex = 3,
				stroke = 1.4,
			}),
			BoltBot = bar({
				x = 0.48,
				y = 0.68,
				w = segW,
				h = 6,
				rotation = -58,
				color = iconColor,
				zIndex = 3,
				stroke = 1.4,
			}),
			SparkL = dot(0.26, 0.56, sparkSz, iconColor, 1.2),
			SparkR = dot(0.74, 0.44, sparkSz, iconColor, 1.2),
		}
	end,

	-- Lanza de Luz (piercing line): upright spear through a sun, so it is not Estocada's diagonal.
	lightLance = function(diameter, iconColor)
		local headSz = math.round(diameter * 0.2)
		local rayLen = math.round(diameter * 0.14)
		local function ray(x: number, y: number, rotation: number)
			return bar({ x = x, y = y, w = rayLen, h = 4, rotation = rotation, color = iconColor, stroke = 1.2 })
		end
		return {
			Sun = ring(0.5, 0.58, math.round(diameter * 0.32), iconColor, 2.8),
			Shaft = bar({
				x = 0.5,
				y = 0.54,
				w = 6,
				h = math.round(diameter * 0.62),
				color = iconColor,
				zIndex = 2,
				stroke = 1.4,
			}),
			SpearHead = bar({
				x = 0.5,
				y = 0.23,
				w = headSz,
				h = headSz,
				rotation = 45,
				color = iconColor,
				zIndex = 3,
				stroke = 1.6,
			}),
			RayLeft = ray(0.21, 0.58, 0),
			RayRight = ray(0.79, 0.58, 0),
			RayUpLeft = ray(0.28, 0.38, 42),
			RayUpRight = ray(0.72, 0.38, -42),
		}
	end,

	-- Sello de Escarcha (slowing zone): six-armed snowflake closed inside the zone's ring.
	frostSeal = function(diameter, iconColor)
		local emblem: { [string]: any } = {
			ZoneRing = ring(0.5, 0.5, math.round(diameter * 0.68), iconColor, 2.4),
		}
		for i = 0, 2 do
			inkedBar(emblem, `Arm{i}`, {
				x = 0.5,
				y = 0.5,
				w = math.round(diameter * 0.52),
				h = 4,
				rotation = i * 60 + 30,
				color = iconColor,
			})
		end
		local barbLen = math.round(diameter * 0.15)
		for i = 0, 5 do
			local angle = math.rad(i * 60 + 30)
			inkedBar(emblem, `Barb{i}`, {
				x = 0.5 + math.cos(angle) * 0.17,
				y = 0.5 + math.sin(angle) * 0.17,
				w = 3,
				h = barbLen,
				rotation = i * 60 + 30,
				color = iconColor,
			})
		end
		return emblem
	end,

	-- Guadaña de Peste (wide poisoning cut): snath, one curved blade and the poison dripping off it.
	plagueScythe = function(diameter, iconColor)
		local emblem: { [string]: any } = {
			Snath = bar({
				x = 0.62,
				y = 0.52,
				w = math.round(diameter * 0.7),
				h = 4,
				rotation = -70,
				color = iconColor,
				stroke = 1.4,
			}),
			DropHigh = dot(0.36, 0.5, math.max(math.round(diameter * 0.1), 5), iconColor, 1.2),
			DropLow = dot(0.27, 0.7, math.max(math.round(diameter * 0.12), 6), iconColor, 1.2),
		}
		local blade = {
			{ x = 0.62, y = 0.2, length = 0.3, thickness = 0.13, rotation = 4 },
			{ x = 0.42, y = 0.225, length = 0.24, thickness = 0.12, rotation = -20 },
			{ x = 0.27, y = 0.32, length = 0.22, thickness = 0.09, rotation = -46 },
			{ x = 0.18, y = 0.455, length = 0.18, thickness = 0.06, rotation = -68 },
		}
		for i, piece in ipairs(blade) do
			inkedBar(emblem, `Blade{i}`, {
				x = piece.x,
				y = piece.y,
				w = math.round(diameter * piece.length),
				h = math.round(diameter * piece.thickness),
				rotation = piece.rotation,
				color = iconColor,
			})
		end
		return emblem
	end,

	-- Sobrecarga (the transformation charged by a meter): a lightning bolt inside its charged ring.
	overcharge = function(diameter, iconColor)
		local emblem: { [string]: any } = {
			ChargeRing = ring(0.5, 0.5, math.round(diameter * 0.72), iconColor, 2.2, 0.2),
		}
		local bolt = {
			{ x = 0.49, y = 0.32, length = 0.36, rotation = -61 },
			{ x = 0.51, y = 0.5, length = 0.24, rotation = 10 },
			{ x = 0.52, y = 0.68, length = 0.38, rotation = -58 },
		}
		for i, piece in ipairs(bolt) do
			inkedBar(emblem, `Bolt{i}`, {
				x = piece.x,
				y = piece.y,
				w = math.round(diameter * piece.length),
				h = 5,
				rotation = piece.rotation,
				color = iconColor,
			})
		end
		return emblem
	end,
}

local AbilityEmblems = {
	ICON_READY = Color3.fromRGB(255, 255, 255),
	ICON_COOLDOWN = Color3.fromRGB(150, 162, 178),
}

function AbilityEmblems.build(kind: string, diameter: number, iconColor: any): { [string]: any }
	local builder = EMBLEMS[kind] or buildSpinEmblem
	return builder(diameter, iconColor)
end

return AbilityEmblems
