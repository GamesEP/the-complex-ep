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

	-- Rugido (Tank war-cry stun): radiating sonic shock rings + diamond core + rays.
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

	-- Coraza (Tank -75% armored shell): shield crest with dark inner armor cross.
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

	-- Santuario (Support 10 s healing zone): zone halo + medical cross (+).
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

	-- Barrera (Support squad defense buff): barrier dome protecting 3 squad nodes.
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

	-- Repulsión (Support push + stun shockwave): burst ring + 4 blast rays + core.
	shockwave = function(diameter, iconColor)
		local ringSz = math.round(diameter * 0.54)
		local rayLen = math.round(diameter * 0.24)
		local coreSz = math.round(diameter * 0.19)
		return {
			BlastRing = ring(0.5, 0.5, ringSz, iconColor, 2.6),
			RayTL = bar({
				x = 0.29,
				y = 0.29,
				w = rayLen,
				h = 4,
				rotation = 45,
				color = iconColor,
				zIndex = 2,
				stroke = 1.2,
			}),
			RayTR = bar({
				x = 0.71,
				y = 0.29,
				w = rayLen,
				h = 4,
				rotation = -45,
				color = iconColor,
				zIndex = 2,
				stroke = 1.2,
			}),
			RayBL = bar({
				x = 0.29,
				y = 0.71,
				w = rayLen,
				h = 4,
				rotation = -45,
				color = iconColor,
				zIndex = 2,
				stroke = 1.2,
			}),
			RayBR = bar({
				x = 0.71,
				y = 0.71,
				w = rayLen,
				h = 4,
				rotation = 45,
				color = iconColor,
				zIndex = 2,
				stroke = 1.2,
			}),
			Core = dot(0.5, 0.5, coreSz, iconColor, 1.6),
		}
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
