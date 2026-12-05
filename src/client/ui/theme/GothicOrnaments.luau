--!strict
--[[
	Procedural Dark Fantasy Gothic UI ornaments & textures (`docs/ui-design-system.md`).

	Builds wrought-iron thorny corners, carved stone vignette surfaces, sculpted skull reliquary
	crests, spiked side medallions, forged-iron chains with runes, heraldic watermarks, keycap
	seals (crimson wax / runic stone / forged iron), and translucent upgrade emblems entirely from
	native Roblox UI primitives + server-resolved uploaded textures (`Attr.vfxImage`).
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

-- Spiked circular iron side medallions framing heavy stone banners (e.g. `SectorHeader`).
function Gothic.SideMedallion(props: {
	side: "left" | "right",
	accentColor: Color3?,
	zIndex: number?,
})
	local isLeft = props.side == "left"
	local accent = props.accentColor or Theme.GOLD_OLD
	local z = props.zIndex or 6

	return React.createElement("Frame", {
		Name = if isLeft then "MedallionLeft" else "MedallionRight",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(if isLeft then 0 else 1, if isLeft then -8 else 8, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.OBSIDIAN,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 99) }),
		OuterRing = React.createElement("UIStroke", { Color = Theme.IRON_LIGHT, Thickness = 2.2 }),
		SpikeOuter = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(if isLeft then 0 else 1, if isLeft then -5 else 5, 0.5, 0),
			Size = UDim2.fromOffset(10, 4),
			BackgroundColor3 = Theme.IRON_LIGHT,
			BorderSizePixel = 0,
			ZIndex = z - 1,
		}),
		InnerCrest = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			Rotation = 45,
			BackgroundColor3 = Theme.IRON_DARK,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Edge = React.createElement("UIStroke", { Color = accent, Thickness = 1.2 }),
		}),
		CenterGem = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(5, 5),
			BackgroundColor3 = accent,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 99) }),
		}),
	})
end

local function ProceduralRune(props: {
	variant: "left" | "right",
	color: Color3,
	zIndex: number,
})
	local z = props.zIndex
	local c = props.color
	-- Draws a crisp geometric Norse-inspired rune with rotated thin strokes (never missing-glyph tofu).
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(12, 18),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, {
		Stem = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.32, 0, 0.5, 0),
			Size = UDim2.fromOffset(2, 16),
			BackgroundColor3 = c,
			BorderSizePixel = 0,
			ZIndex = z,
		}),
		UpperArm = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.58, 0, 0.34, 0),
			Size = UDim2.fromOffset(8, 2),
			Rotation = 38,
			BackgroundColor3 = c,
			BorderSizePixel = 0,
			ZIndex = z,
		}),
		MidArm = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.58, 0, 0.54, 0),
			Size = UDim2.fromOffset(8, 2),
			Rotation = -38,
			BackgroundColor3 = c,
			BorderSizePixel = 0,
			ZIndex = z,
		}),
		Leg = if props.variant == "right"
			then React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.62, 0, 0.74, 0),
				Size = UDim2.fromOffset(9, 2),
				Rotation = 52,
				BackgroundColor3 = c,
				BorderSizePixel = 0,
				ZIndex = z,
			})
			else nil,
	})
end

-- Forged iron chain links + engraved rune tablets + fiery ember corners flanking the Hub CTA.
function Gothic.ChainFlanks(props: { hot: boolean?, zIndex: number? })
	local z = props.zIndex or 5
	local chainUri = Gothic.textureUri("chainLinks")
	local glowUri = Gothic.textureUri("softGlow")
	local emberAlpha = if props.hot then 0.14 else 0.34
	local runeCol = if props.hot then Theme.EMBER_CORE else Theme.GOLD_OLD

	local function flank(side: number, variant: "left" | "right")
		local anchorX = if side < 0 then 0 else 1
		local tag = if side < 0 then "Left" else "Right"
		return React.createElement("Frame", {
			Name = `ChainFlank_{tag}`,
			AnchorPoint = Vector2.new(anchorX, 0.5),
			Position = UDim2.new(anchorX, side * -4, 0.5, 0),
			Size = UDim2.new(0, 58, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = z,
		}, {
			EmberGlow = if glowUri ~= ""
				then React.createElement("ImageLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(if side < 0 then 0.25 else 0.75, 0, 0.5, 0),
					Size = UDim2.fromOffset(48, 48),
					BackgroundTransparency = 1,
					Image = glowUri,
					ImageColor3 = Theme.EMBER,
					ImageTransparency = emberAlpha,
					ZIndex = z,
				})
				else nil,
			Chain = if chainUri ~= ""
				then React.createElement("ImageLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(if side < 0 then 0.24 else 0.76, 0, 0.5, 0),
					Size = UDim2.fromOffset(30, 34),
					Rotation = side * 24,
					BackgroundTransparency = 1,
					Image = chainUri,
					ImageColor3 = Theme.BRONZE,
					ImageTransparency = 0.12,
					ScaleType = Enum.ScaleType.Fit,
					ZIndex = z + 1,
				})
				else React.createElement("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(if side < 0 then 0.22 else 0.78, 0, 0.5, 0),
					Size = UDim2.fromOffset(18, 12),
					Rotation = side * 25,
					BackgroundTransparency = 1,
					ZIndex = z + 1,
				}, {
					Link = React.createElement("UIStroke", { Color = Theme.BRONZE, Thickness = 2 }),
					Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 6) }),
				}),
			RuneTablet = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(if side < 0 then 0.76 else 0.24, 0, 0.5, 0),
				Size = UDim2.fromOffset(22, 28),
				BackgroundColor3 = Theme.OBSIDIAN,
				BackgroundTransparency = 0.12,
				BorderSizePixel = 0,
				ZIndex = z + 2,
			}, {
				Edge = React.createElement("UIStroke", {
					Color = if props.hot then Theme.EMBER else Theme.BRONZE,
					Thickness = 1.2,
				}),
				Rune = React.createElement(ProceduralRune, {
					variant = variant,
					color = runeCol,
					zIndex = z + 3,
				}),
			}),
		})
	end

	return React.createElement("Frame", {
		Name = "GothicChainFlanks",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, {
		Left = flank(-1, "left"),
		Right = flank(1, "right"),
	})
end

-- Faint Gothic heraldic shield + procedural bindrune watermark centered behind the Hub Roster panel.
function Gothic.HeraldicWatermark(props: { zIndex: number? })
	local z = props.zIndex or 2
	local runeUri = Gothic.textureUri("runeCircle")

	return React.createElement("Frame", {
		Name = "HeraldicWatermark",
		AnchorPoint = Vector2.new(0.5, 0.55),
		Position = UDim2.fromScale(0.5, 0.58),
		Size = UDim2.fromOffset(146, 162),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, {
		RuneRing = if runeUri ~= ""
			then React.createElement("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(156, 156),
				BackgroundTransparency = 1,
				Image = runeUri,
				ImageColor3 = Theme.IRON_LIGHT,
				ImageTransparency = 0.91,
				ZIndex = z,
			})
			else nil,
		ShieldTop = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.12),
			Size = UDim2.fromOffset(88, 74),
			BackgroundColor3 = Theme.IRON_LIGHT,
			BackgroundTransparency = 0.92,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Edge = React.createElement("UIStroke", {
				Color = Theme.IRON_LIGHT,
				Thickness = 2,
				Transparency = 0.84,
			}),
		}),
		ShieldTip = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.58),
			Size = UDim2.fromOffset(62, 62),
			Rotation = 45,
			BackgroundColor3 = Theme.IRON_LIGHT,
			BackgroundTransparency = 0.93,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Edge = React.createElement("UIStroke", {
				Color = Theme.IRON_LIGHT,
				Thickness = 2,
				Transparency = 0.84,
			}),
		}),
		BindStaff = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromOffset(4, 72),
			BackgroundColor3 = Theme.IRON_LIGHT,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}),
		BindDiamond = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.44),
			Size = UDim2.fromOffset(30, 30),
			Rotation = 45,
			BackgroundTransparency = 1,
			ZIndex = z + 1,
		}, {
			Edge = React.createElement("UIStroke", {
				Color = Theme.IRON_LIGHT,
				Thickness = 2.5,
				Transparency = 0.82,
			}),
		}),
		BindWingL = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.64),
			Size = UDim2.fromOffset(34, 3),
			Rotation = 38,
			BackgroundColor3 = Theme.IRON_LIGHT,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}),
		BindWingR = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.64),
			Size = UDim2.fromOffset(34, 3),
			Rotation = -38,
			BackgroundColor3 = Theme.IRON_LIGHT,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}),
	})
end

export type KeycapSealStyle = "wax" | "runeStone" | "iron"

-- Sculpted top-right keycap seal (`Q`, `E`, `F`): crimson wax seal for Epic/Legendary, carved
-- cyan runic stone for Passives, or forged iron/silver medallion for Rare/Abilities.
function Gothic.KeycapSeal(props: {
	keycap: string,
	style: KeycapSealStyle,
	accentColor: Color3,
	compact: boolean?,
	zIndex: number?,
})
	local z = props.zIndex or 8
	local sz = if props.compact then 24 else 28
	local bg = if props.style == "wax"
		then Theme.BLOOD
		elseif props.style == "runeStone" then Color3.fromRGB(24, 34, 40)
		else Theme.STEEL
	local rim = if props.style == "wax"
		then Theme.GOLD_OLD
		elseif props.style == "runeStone" then Theme.ARCANE_CYAN
		else Theme.IRON_LIGHT
	local textCol = if props.style == "runeStone" then Theme.ARCANE_CYAN else Theme.TEXT
	local radius = if props.style == "wax" then 99 elseif props.style == "runeStone" then 4 else 5

	return React.createElement("Frame", {
		Name = "KeycapSeal",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 4, 0, -4),
		Size = UDim2.fromOffset(sz, sz),
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, radius) }),
		OuterStroke = React.createElement("UIStroke", {
			Color = rim,
			Thickness = if props.style == "wax" then 2 else 1.6,
			Transparency = 0.08,
		}),
		InnerRing = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -5, 1, -5),
			BackgroundTransparency = 1,
			ZIndex = z + 1,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, radius) }),
			Ring = React.createElement("UIStroke", {
				Color = props.accentColor,
				Thickness = 1,
				Transparency = 0.45,
			}),
		}),
		Letter = React.createElement("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Theme.DISPLAY_FONT,
			TextSize = if props.compact then 14 else 16,
			TextColor3 = textCol,
			TextStrokeColor3 = Theme.INK,
			TextStrokeTransparency = 0.35,
			Text = props.keycap,
			ZIndex = z + 2,
		}),
	})
end

export type EmblemKind = "swordShield" | "wingsWind" | "armor" | "blades" | "sigil"

local function buildArmorEmblem(col: Color3, z: number): { [string]: any }
	local out: { [string]: any } = {
		Chest = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.52),
			Size = UDim2.fromOffset(30, 34),
			BackgroundColor3 = col,
			BackgroundTransparency = 0.72,
			BorderSizePixel = 0,
			ZIndex = z,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 5) }),
			Edge = React.createElement("UIStroke", { Color = col, Thickness = 1.6, Transparency = 0.55 }),
		}),
		CrestLine = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.52),
			Size = UDim2.fromOffset(3, 28),
			BackgroundColor3 = Theme.TEXT,
			BackgroundTransparency = 0.74,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}),
	}
	for _, sx in ipairs({ -1, 1 }) do
		out[`Pauldron_{sx}`] = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.54, sx * 19, 0.34, 0),
			Size = UDim2.fromOffset(16, 14),
			Rotation = sx * 20,
			BackgroundColor3 = col,
			BackgroundTransparency = 0.7,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 6) }),
			Edge = React.createElement("UIStroke", { Color = col, Thickness = 1.2, Transparency = 0.52 }),
		})
	end
	return out
end

local function buildSwordShieldEmblem(col: Color3, z: number): { [string]: any }
	local starUri = Gothic.textureUri("impactStar")
	return {
		Aura = if starUri ~= ""
			then React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = starUri,
				ImageColor3 = col,
				ImageTransparency = 0.64,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = z,
			})
			else nil,
		Shield = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.52),
			Size = UDim2.fromOffset(30, 34),
			BackgroundColor3 = col,
			BackgroundTransparency = 0.78,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 6) }),
			Edge = React.createElement("UIStroke", { Color = col, Thickness = 1.6, Transparency = 0.5 }),
		}),
		SwordBlade = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.5),
			Size = UDim2.fromOffset(4, 52),
			BackgroundColor3 = Theme.TEXT,
			BackgroundTransparency = 0.58,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}),
		SwordGuard = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.68),
			Size = UDim2.fromOffset(18, 4),
			BackgroundColor3 = col,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			ZIndex = z + 2,
		}),
	}
end

local function buildWingsWindEmblem(col: Color3, z: number): { [string]: any }
	local swirlUri = Gothic.textureUri("whirlwindSwirl")
	local out: { [string]: any } = {
		Swirl = if swirlUri ~= ""
			then React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = swirlUri,
				ImageColor3 = col,
				ImageTransparency = 0.62,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = z,
			})
			else nil,
	}
	for i, rot in ipairs({ -34, -18, -2 }) do
		out[`Feather_{i}`] = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(0.92, 0, 0.25 + i * 0.16, 0),
			Size = UDim2.fromOffset(32 - i * 4, 5),
			Rotation = rot,
			BackgroundColor3 = col,
			BackgroundTransparency = 0.68,
			BorderSizePixel = 0,
			ZIndex = z + 1,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 4) }),
		})
	end
	return out
end

-- Translucent thematic right-side Gothic illustration inside each upgrade card.
function Gothic.CardEmblem(props: {
	kind: EmblemKind,
	color: Color3,
	zIndex: number?,
})
	local z = props.zIndex or 3
	local col = props.color
	local children: { [string]: any }

	if props.kind == "wingsWind" then
		children = buildWingsWindEmblem(col, z)
	elseif props.kind == "armor" then
		children = buildArmorEmblem(col, z)
	elseif props.kind == "blades" then
		children = {}
		for i, rot in ipairs({ -36, 36 }) do
			children[`Blade_{i}`] = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.52, 0.5),
				Size = UDim2.fromOffset(6, 54),
				Rotation = rot,
				BackgroundColor3 = col,
				BackgroundTransparency = 0.66,
				BorderSizePixel = 0,
				ZIndex = z,
			}, {
				Round = React.createElement("UICorner", { CornerRadius = UDim.new(0, 2) }),
			})
		end
	elseif props.kind == "sigil" then
		local runeUri = Gothic.textureUri("runeCircle")
		children = {
			Rune = if runeUri ~= ""
				then React.createElement("ImageLabel", {
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Image = runeUri,
					ImageColor3 = col,
					ImageTransparency = 0.64,
					ScaleType = Enum.ScaleType.Fit,
					ZIndex = z,
				})
				else nil,
			Diamond = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(22, 22),
				Rotation = 45,
				BackgroundTransparency = 1,
				ZIndex = z + 1,
			}, {
				Edge = React.createElement("UIStroke", { Color = col, Thickness = 1.6, Transparency = 0.5 }),
			}),
		}
	else
		children = buildSwordShieldEmblem(col, z)
	end

	return React.createElement("Frame", {
		Name = "GothicCardEmblem",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.54, 0),
		Size = UDim2.fromOffset(58, 58),
		BackgroundTransparency = 1,
		ZIndex = z,
	}, children)
end

return Gothic
