--!strict
--[[
	Single Dark Fantasy Gothic Upgrade Reliquary Card (`UpgradeChoice.luau`).

	Renders each 1-of-3 choice as a carved dark-stone & forged-iron plaque with rarity-tailored
	ornamentation, glowing outer magic aura, translucent right-side thematic emblem, sculpted
	top-right keycap seal (crimson wax for Epic/Legendary, cyan runic stone for Passive, forged
	silver-iron for Rare/Abilities), and tactile fiery/arcane hover glow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)
local Gothic = require(Client.ui.theme.GothicOrnaments)

type CardVisualStyle = {
	auraColor: Color3,
	frameColor: Color3,
	innerRimColor: Color3,
	categoryColor: Color3,
	sealStyle: Gothic.KeycapSealStyle,
	spiky: boolean,
	hasSkullCrest: boolean,
	emblemKind: Gothic.EmblemKind,
}

local function pickEmblemKind(kind: string?, abilityId: string?, cardId: string?): Gothic.EmblemKind
	if kind == "passive" then
		return "wingsWind"
	end
	if abilityId == "bulwark" or abilityId == "protectField" then
		return "armor"
	end
	if abilityId == "healPulse" or abilityId == "taunt" or kind == "infusion" or kind == "duo" then
		return "sigil"
	end
	if kind == "newAbility" or kind == "upgradeAbility" or kind == "replaceAbility" then
		return "blades"
	end
	if type(cardId) == "string" and (string.find(cardId, "hp") or string.find(cardId, "armor")) then
		return "armor"
	end
	return "swordShield"
end

local function resolveCardStyle(props: {
	rarity: string?,
	kind: string?,
	abilityId: string?,
	cardId: string?,
	accent: Color3,
	frame: Color3?,
}): CardVisualStyle
	local emblem: Gothic.EmblemKind = pickEmblemKind(props.kind, props.abilityId, props.cardId)
	local rarity = props.rarity

	if rarity == "epic" or rarity == "legendary" then
		local aura = if rarity == "legendary" then ui.GOLD_OLD else ui.ARCANE_PURPLE
		return {
			auraColor = aura,
			frameColor = aura,
			innerRimColor = ui.GOLD_OLD,
			categoryColor = ui.GOLD_OLD,
			sealStyle = "wax",
			spiky = true,
			hasSkullCrest = true,
			emblemKind = emblem,
		}
	end
	if props.kind == "passive" then
		return {
			auraColor = ui.ARCANE_CYAN,
			frameColor = ui.IRON_LIGHT,
			innerRimColor = ui.ARCANE_CYAN,
			categoryColor = ui.ARCANE_CYAN,
			sealStyle = "runeStone",
			spiky = false,
			hasSkullCrest = false,
			emblemKind = emblem,
		}
	end
	if rarity == "rare" or props.kind == "newAbility" or props.kind == "upgradeAbility" then
		local aura = props.frame or ui.ARCANE_BLUE
		return {
			auraColor = aura,
			frameColor = aura,
			innerRimColor = ui.IRON_LIGHT,
			categoryColor = ui.ARCANE_CYAN,
			sealStyle = "iron",
			spiky = false,
			hasSkullCrest = false,
			emblemKind = emblem,
		}
	end
	local col = props.frame or props.accent
	return {
		auraColor = col,
		frameColor = ui.BRONZE,
		innerRimColor = col,
		categoryColor = ui.GOLD_OLD,
		sealStyle = "iron",
		spiky = false,
		hasSkullCrest = false,
		emblemKind = emblem,
	}
end

export type UpgradeCardProps = {
	name: string,
	order: number,
	width: number,
	compact: boolean,
	touch: boolean,
	accent: Color3,
	frame: Color3?,
	rarity: string?,
	kind: string?,
	abilityId: string?,
	cardId: string?,
	category: string,
	keycap: string,
	title: string,
	effect: string,
	onActivate: () -> (),
}

local function CardBodyText(props: {
	compact: boolean,
	touch: boolean,
	category: string,
	categoryColor: Color3,
	title: string,
	effect: string,
})
	local compact = props.compact
	return React.createElement("Frame", {
		Position = UDim2.fromOffset(11, if compact then 6 else 8),
		Size = UDim2.new(1, -24, 1, if compact then -12 else -14),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Category = React.createElement("TextLabel", {
			Size = UDim2.new(1, if props.touch then 0 else -26, 0, 14),
			BackgroundTransparency = 1,
			Font = ui.TITLE_FONT,
			TextSize = if compact then 9 else 10,
			TextColor3 = props.categoryColor,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = props.category,
			ZIndex = 6,
		}),
		Title = React.createElement("TextLabel", {
			Position = UDim2.fromOffset(0, if compact then 15 else 17),
			Size = UDim2.new(1, -20, 0, if compact then 20 else 24),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = if compact then 15 else 19,
			TextColor3 = ui.TEXT,
			TextStrokeColor3 = ui.INK,
			TextStrokeTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = props.title,
			ZIndex = 6,
		}),
		Effect = React.createElement("TextLabel", {
			Position = UDim2.fromOffset(0, if compact then 37 else 43),
			Size = UDim2.new(1, -14, 0, if compact then 26 else 30),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = if compact then 10 else 11,
			TextColor3 = ui.PARCHMENT,
			TextStrokeColor3 = ui.INK,
			TextStrokeTransparency = 0.45,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			Text = props.effect,
			ZIndex = 6,
		}),
	})
end

local function UpgradeCard(props: UpgradeCardProps)
	local hovered, setHovered = React.useState(false)
	local style = resolveCardStyle(props)
	local compact = props.compact
	local cardH = if compact then 74 else 92
	local auraAlpha = if hovered then 0.14 elseif style.hasSkullCrest then 0.24 else 0.38
	local strokeThick = if hovered then 2.8 elseif style.hasSkullCrest then 2.4 else 1.9

	return React.createElement("Frame", {
		Name = `{props.name}_Wrap`,
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(props.width, cardH),
		BackgroundTransparency = 1,
		ZIndex = if hovered then 8 else 4,
	}, {
		Aura = React.createElement(Gothic.GlowAura, {
			color = style.auraColor,
			transparency = auraAlpha,
			spreadX = if hovered then 30 else 22,
			spreadY = if hovered then 24 else 18,
			zIndex = 2,
		}),
		Button = React.createElement("TextButton", {
			Name = props.name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
			ZIndex = 4,
			[React.Event.MouseEnter] = function()
				setHovered(true)
			end,
			[React.Event.MouseLeave] = function()
				setHovered(false)
			end,
			[React.Event.Activated] = props.onActivate,
		}, {
			Surface = React.createElement(Gothic.StoneSurface, {
				innerRimColor = if hovered then ui.EMBER_CORE else style.innerRimColor,
				innerRimTransparency = if hovered then 0.15 else 0.35,
				zIndex = 3,
			}),
			OuterEdge = React.createElement(ui.Outline, {
				color = if hovered then ui.EMBER_CORE else style.frameColor,
				thickness = strokeThick,
				transparency = 0.05,
			}),
			Corners = React.createElement(Gothic.CornerSpikes, {
				size = if compact then 7 else 9,
				spiky = style.spiky,
				rivetColor = style.innerRimColor,
				zIndex = 7,
			}),
			Crest = if style.hasSkullCrest and not compact
				then React.createElement(Gothic.SkullCrest, {
					scale = 0.56,
					accentColor = ui.GOLD_OLD,
					eyeColor = style.auraColor,
					zIndex = 8,
				})
				else nil,
			Emblem = React.createElement(Gothic.CardEmblem, {
				kind = style.emblemKind,
				color = style.auraColor,
				zIndex = 4,
			}),
			Keycap = if not props.touch
				then React.createElement(Gothic.KeycapSeal, {
					keycap = props.keycap,
					style = style.sealStyle,
					accentColor = style.auraColor,
					compact = compact,
					zIndex = 9,
				})
				else nil,
			Body = React.createElement(CardBodyText, {
				compact = compact,
				touch = props.touch,
				category = props.category,
				categoryColor = style.categoryColor,
				title = props.title,
				effect = props.effect,
			}),
		}),
	})
end

return UpgradeCard
