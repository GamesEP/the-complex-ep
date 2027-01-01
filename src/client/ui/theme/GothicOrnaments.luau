--!strict
--[[
	Procedural Dark Fantasy Gothic UI ornaments & textures (`docs/ui-design-system.md`).

	Builds wrought-iron thorny corners, carved stone vignette surfaces, sculpted skull reliquary
	crests and glow auras entirely from native Roblox UI primitives + server-resolved uploaded textures (`Attr.vfxImage`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Palette)

local Gothic = {}

local STONE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 27, 34)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(18, 17, 22)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 11, 14)),
})

local VIGNETTE_TOP = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.28),
	NumberSequenceKeypoint.new(1, 1),
})

local VIGNETTE_BOTTOM = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(1, 0.22),
})

-- Reads a server-resolved `VfxAssetResolver` texture URI on `ReplicatedStorage` safely.
function Gothic.textureUri(key: string): string
	local ok, attrName = pcall(Attr.vfxImage, key)
	if not ok or type(attrName) ~= "string" then
		return ""
	end
	local uri = ReplicatedStorage:GetAttribute(attrName)
	return if type(uri) == "string" then uri else ""
end

-- Carved dark stone & obsidian interior with vertical depth gradient, faint weathered crack grain,
-- inner inset shadow vignette on top/bottom, and a recessed antique-bronze hairline inner rim.
function Gothic.StoneSurface(props: {
	zIndex: number?,
	innerRimColor: Color3?,
	innerRimTransparency: number?,
	tint: Color3?,
})
	local z = props.zIndex or 1
	local cracksUri = Gothic.textureUri("groundCracks")
	local rimColor = props.innerRimColor or Theme.BRONZE_DARK

	return React.createElement("Frame", {
		Name = "GothicStoneSurface",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = props.tint or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = if props.tint then 0.04 else 0.02,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = z,
	}, {
		Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 3) }),
		Depth = React.createElement("UIGradient", {
			Rotation = 90,
			Color = STONE_GRADIENT,
		}),
		Cracks = if cracksUri ~= ""
			then React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = cracksUri,
				ImageColor3 = Theme.IRON_LIGHT,
				ImageTransparency = 0.9,
				ScaleType = Enum.ScaleType.Crop,
				ZIndex = z,
			})
			else nil,
		VignetteTop = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundColor3 = Theme.INK,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Fade = React.createElement("UIGradient", { Rotation = 90, Transparency = VIGNETTE_TOP }),
		}),
		VignetteBottom = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundColor3 = Theme.INK,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Fade = React.createElement("UIGradient", { Rotation = 90, Transparency = VIGNETTE_BOTTOM }),
		}),
		InnerBevel = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -6, 1, -6),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 2) }),
			Rim = React.createElement("UIStroke", {
				Color = rimColor,
				Thickness = 1,
				Transparency = props.innerRimTransparency or 0.4,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		}),
	})
end

-- Radial ambient glow behind an active card, molten difficulty plate, or ember launch button.
function Gothic.GlowAura(props: {
	color: Color3,
	transparency: number?,
	spreadX: number?,
	spreadY: number?,
	zIndex: number?,
})
	local glowUri = Gothic.textureUri("softGlow")
	local sx = props.spreadX or 28
	local sy = props.spreadY or 24
	local alpha = props.transparency or 0.35

	return React.createElement("Frame", {
		Name = "GothicGlowAura",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, sx, 1, sy),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = props.zIndex or 0,
	}, {
		SoftHalo = if glowUri ~= ""
			then React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = glowUri,
				ImageColor3 = props.color,
				ImageTransparency = alpha,
				ScaleType = Enum.ScaleType.Stretch,
				ZIndex = props.zIndex or 0,
			})
			else React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = props.color,
				BackgroundTransparency = math.clamp(alpha + 0.42, 0.65, 0.92),
				BorderSizePixel = 0,
				ZIndex = props.zIndex or 0,
			}, {
				Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 10) }),
			}),
	})
end

-- Four wrought-iron Gothic corner finials (diamond iron plates, bronze rivets, and sharp thorns).
function Gothic.CornerSpikes(props: {
	metalColor: Color3?,
	rivetColor: Color3?,
	size: number?,
	spiky: boolean?,
	wingedTop: boolean?,
	zIndex: number?,
})
	local metal = props.metalColor or Theme.IRON_DARK
	local rivet = props.rivetColor or Theme.GOLD_OLD
	local sz = props.size or 10
	local z = props.zIndex or 6
	local children: { [string]: any } = {}
	local corners = {
		{ name = "TL", x = 0, y = 0, ox = -2, oy = -2, rot = -45, top = true, sx = -1 },
		{ name = "TR", x = 1, y = 0, ox = 2, oy = -2, rot = 45, top = true, sx = 1 },
		{ name = "BL", x = 0, y = 1, ox = -2, oy = 2, rot = -135, top = false, sx = -1 },
		{ name = "BR", x = 1, y = 1, ox = 2, oy = 2, rot = 135, top = false, sx = 1 },
	}
	for _, c in ipairs(corners) do
		children[c.name] = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(c.x, c.ox, c.y, c.oy),
			Size = UDim2.fromOffset(sz, sz),
			Rotation = 45,
			BackgroundColor3 = metal,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Edge = React.createElement("UIStroke", {
				Color = rivet,
				Thickness = 1.2,
				Transparency = 0.15,
			}),
			Rivet = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(math.max(3, math.floor(sz * 0.36)), math.max(3, math.floor(sz * 0.36))),
				BackgroundColor3 = rivet,
				BorderSizePixel = 0,
				ZIndex = z + 1,
			}, {
				Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 99) }),
			}),
		})
		if props.spiky then
			children[`{c.name}_Spike`] = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(c.x, c.ox * 3.2, c.y, c.oy * 2.6),
				Size = UDim2.fromOffset(3, sz + 5),
				Rotation = c.rot,
				BackgroundColor3 = Theme.IRON_LIGHT,
				BorderSizePixel = 0,
				ZIndex = z - 1,
			})
		end
		if props.wingedTop and c.top then
			children[`{c.name}_Wing`] = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(c.x, c.sx * 11, 0, -5),
				Size = UDim2.fromOffset(18, 6),
				Rotation = c.sx * -22,
				BackgroundColor3 = metal,
				BorderSizePixel = 0,
				ZIndex = z - 1,
			}, {
				Edge = React.createElement(
					"UIStroke",
					{ Color = Theme.IRON_LIGHT, Thickness = 1, Transparency = 0.25 }
				),
			})
		end
	end
	return React.createElement("Frame", {
		Name = "GothicCornerSpikes",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, children)
end

local function skullEye(posX: number, eyeSize: number, eyeColor: Color3, z: number)
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(posX, 0.5),
		Size = UDim2.fromOffset(eyeSize, eyeSize),
		BackgroundColor3 = Theme.INK,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 99) }),
		Spark = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(2, 2),
			BackgroundColor3 = eyeColor,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}),
	})
end

-- Sculpted top-center wrought-iron crest crown with carved bone skull & flanking iron wings.
function Gothic.SkullCrest(props: {
	scale: number?,
	accentColor: Color3?,
	eyeColor: Color3?,
	zIndex: number?,
})
	local s = props.scale or 1
	local accent = props.accentColor or Theme.GOLD_OLD
	local eye = props.eyeColor or Theme.EMBER_CORE
	local z = props.zIndex or 8
	local skullD = math.round(20 * s)
	local eyeSz = math.max(3, math.round(4 * s))

	return React.createElement("Frame", {
		Name = "GothicSkullCrest",
		AnchorPoint = Vector2.new(0.5, 0.65),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(math.round(136 * s), math.round(28 * s)),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, {
		WingL = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(0.5, -math.round(6 * s), 0.62, 0),
			Size = UDim2.fromOffset(math.round(54 * s), math.round(8 * s)),
			Rotation = -10,
			BackgroundColor3 = Theme.IRON_DARK,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Edge = React.createElement("UIStroke", { Color = accent, Thickness = 1.1, Transparency = 0.25 }),
		}),
		WingR = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, math.round(6 * s), 0.62, 0),
			Size = UDim2.fromOffset(math.round(54 * s), math.round(8 * s)),
			Rotation = 10,
			BackgroundColor3 = Theme.IRON_DARK,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Edge = React.createElement("UIStroke", { Color = accent, Thickness = 1.1, Transparency = 0.25 }),
		}),
		CrownBack = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(math.round(28 * s), math.round(28 * s)),
			Rotation = 45,
			BackgroundColor3 = Theme.OBSIDIAN,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Edge = React.createElement("UIStroke", { Color = accent, Thickness = 1.6, Transparency = 0.1 }),
		}),
		Skull = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45),
			Size = UDim2.fromOffset(skullD, math.round(skullD * 0.92)),
			BackgroundColor3 = Theme.PARCHMENT,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 99) }),
			Edge = React.createElement("UIStroke", { Color = Theme.IRON_DARK, Thickness = 1.2 }),
			EyeL = skullEye(0.32, eyeSz, eye, z + 3),
			EyeR = skullEye(0.68, eyeSz, eye, z + 3),
		}),
		Jaw = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.78),
			Size = UDim2.fromOffset(math.round(11 * s), math.round(6 * s)),
			BackgroundColor3 = Theme.PARCHMENT,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 2) }),
			Edge = React.createElement("UIStroke", { Color = Theme.IRON_DARK, Thickness = 1 }),
		}),
	})
end

return Gothic
