--!strict
--[[
	Unified Dark Fantasy Gothic emblem medallion for all 43 upgrade cards (`UpgradeCard.luau`):
	12 active abilities, 8 repeatable stats, 5 unique passives, 12 infusions, and 6 Dúos.

	Each card renders its bespoke sculpted emblem inside a recessed dark-obsidian medallion with an
	engraved metallic rim and subtle arcane glow, scaled cleanly via `UIScale` on compact viewports.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Theme = require(script.Parent.Palette)

local AbilityEmblems = require(script.AbilityEmblems)
local P = require(script.Primitives)
local UpgradeEmblems = require(script.UpgradeEmblems)

export type EmblemKind =
	"whirlwind"
	| "roar"
	| "cuirass"
	| "lance"
	| "twinDaggers"
	| "tripleSlash"
	| "sanctuary"
	| "stainedDome"
	| "stormNova"
	| "sunLance"
	| "frostSigil"
	| "plagueScythe"
	| "runicBlade"
	| "parryCrest"
	| "wingedBoot"
	| "hourglass"
	| "critCrosshair"
	| "bloodChalice"
	| "warhammer"
	| "doubleWings"
	| "twinChevrons"
	| "shadowStride"
	| "swiftFlux"
	| "overchargeBolt"
	| "frostCrystal"
	| "plagueFlask"
	| "relicSun"
	| "duoConvergence"

local ABILITY_MAP: { [string]: EmblemKind } = {
	spin = "whirlwind",
	taunt = "roar",
	bulwark = "cuirass",
	stinger = "lance",
	execute = "twinDaggers",
	overdrive = "tripleSlash",
	healPulse = "sanctuary",
	protectField = "stainedDome",
	shockwave = "stormNova",
	lightLance = "sunLance",
	frostSeal = "frostSigil",
	plagueScythe = "plagueScythe",
	overcharge = "overchargeBolt",
}

local CARD_ID_MAP: { [string]: EmblemKind } = {
	stat_hp = "cuirass",
	stat_dmg = "runicBlade",
	stat_spd = "wingedBoot",
	stat_cdr = "hourglass",
	stat_crit = "critCrosshair",
	stat_lifesteal = "bloodChalice",
	stat_heavy_haste = "warhammer",
	stat_parry = "parryCrest",
	passive_double_jump = "doubleWings",
	passive_double_dash = "twinChevrons",
	passive_dash_boost = "shadowStride",
	passive_swift_dash = "swiftFlux",
	-- Legacy / preview aliases
	double_jump = "doubleWings",
	parry_retaliation = "parryCrest",
}

local BUILDERS: { [EmblemKind]: (Color3, number) -> P.ElementMap } = {
	whirlwind = AbilityEmblems.whirlwind,
	roar = AbilityEmblems.roar,
	cuirass = AbilityEmblems.cuirass,
	lance = AbilityEmblems.lance,
	twinDaggers = AbilityEmblems.twinDaggers,
	tripleSlash = AbilityEmblems.tripleSlash,
	sanctuary = AbilityEmblems.sanctuary,
	stainedDome = AbilityEmblems.stainedDome,
	stormNova = AbilityEmblems.stormNova,
	sunLance = AbilityEmblems.sunLance,
	frostSigil = AbilityEmblems.frostSigil,
	plagueScythe = AbilityEmblems.plagueScythe,
	runicBlade = UpgradeEmblems.runicBlade,
	parryCrest = UpgradeEmblems.parryCrest,
	wingedBoot = UpgradeEmblems.wingedBoot,
	hourglass = UpgradeEmblems.hourglass,
	critCrosshair = UpgradeEmblems.critCrosshair,
	bloodChalice = UpgradeEmblems.bloodChalice,
	warhammer = UpgradeEmblems.warhammer,
	doubleWings = UpgradeEmblems.doubleWings,
	twinChevrons = UpgradeEmblems.twinChevrons,
	shadowStride = UpgradeEmblems.shadowStride,
	swiftFlux = UpgradeEmblems.swiftFlux,
	overchargeBolt = UpgradeEmblems.overchargeBolt,
	frostCrystal = UpgradeEmblems.frostCrystal,
	plagueFlask = UpgradeEmblems.plagueFlask,
	relicSun = UpgradeEmblems.relicSun,
	duoConvergence = UpgradeEmblems.duoConvergence,
}

local MEDALLION_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 27, 34)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(18, 16, 21)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 10, 14)),
})

local CardEmblems = {}

-- Ability and card ids, by the emblem each shows.
CardEmblems.ABILITY_KINDS = ABILITY_MAP
CardEmblems.CARD_KINDS = CARD_ID_MAP

-- The glyph alone, on its 56 by 56 canvas, without the medallion. Nil for an unknown kind.
function CardEmblems.glyph(kind: string, color: Color3, zIndex: number): P.ElementMap?
	local builder = (BUILDERS :: any)[kind]
	return if builder then builder(color, zIndex) else nil
end

-- Maps any card (`kind`, `abilityId`, `cardId`) to its exact sculpted Gothic emblem.
function CardEmblems.resolveKind(kind: string?, abilityId: string?, cardId: string?): EmblemKind
	if type(abilityId) == "string" and ABILITY_MAP[abilityId] then
		return ABILITY_MAP[abilityId]
	end
	if type(cardId) == "string" then
		if CARD_ID_MAP[cardId] then
			return CARD_ID_MAP[cardId]
		end
		if string.sub(cardId, 1, 4) == "duo_" or kind == "duo" then
			return "duoConvergence"
		end
		if string.sub(cardId, 1, 4) == "inf_" or kind == "infusion" then
			if string.find(cardId, "frost", 1, true) then
				return "frostCrystal"
			elseif string.find(cardId, "plague", 1, true) then
				return "plagueFlask"
			elseif string.find(cardId, "storm", 1, true) then
				return "overchargeBolt"
			elseif string.find(cardId, "relic", 1, true) then
				return "relicSun"
			end
		end
	end
	if kind == "passive" then
		return "doubleWings"
	end
	if kind == "duo" then
		return "duoConvergence"
	end
	if kind == "infusion" then
		return "relicSun"
	end
	if kind == "newAbility" or kind == "upgradeAbility" or kind == "replaceAbility" then
		return "runicBlade"
	end
	return "parryCrest"
end

-- The same by an ability's or a card's id alone, for a screen that has nothing else. Nil for an id that
-- is neither.
function CardEmblems.kindOf(id: string): EmblemKind?
	local family = string.sub(id, 1, 4)
	if family == "duo_" or family == "inf_" then
		return CardEmblems.resolveKind(if family == "duo_" then "duo" else "infusion", nil, id)
	end
	return ABILITY_MAP[id] or CARD_ID_MAP[id]
end

function CardEmblems.Emblem(
	props: {
		kind: EmblemKind,
		color: Color3,
		compact: boolean?,
		zIndex: number?,
		-- Where it sits and how big, for anything that is not an upgrade card.
		anchorPoint: Vector2?,
		position: UDim2?,
		scale: number?,
	}
)
	local scale = props.scale or (if props.compact then 0.82 else 1)
	local z = props.zIndex or 4
	local col = props.color
	local builder: (Color3, number) -> P.ElementMap = BUILDERS[props.kind] or UpgradeEmblems.parryCrest
	local glyphChildren = builder(col, z + 2)
	local glowUri = P.texUri("softGlow")

	return React.createElement("Frame", {
		Name = "GothicCardEmblem",
		AnchorPoint = props.anchorPoint or Vector2.new(1, 0.5),
		Position = props.position or UDim2.new(1, if props.compact then -7 else -10, 0.57, 0),
		Size = UDim2.fromOffset(56, 56),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.14,
		BorderSizePixel = 0,
		ZIndex = z,
	}, {
		Scale = if scale ~= 1 then React.createElement("UIScale", { Scale = scale }) else nil,
		Round = React.createElement("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
		Grad = React.createElement("UIGradient", { Rotation = 90, Color = MEDALLION_GRADIENT }),
		OuterRim = React.createElement("UIStroke", {
			Color = P.mix(col, Theme.BRONZE, 0.4),
			Thickness = 1.5,
			Transparency = 0.22,
		}),
		InnerRim = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(48, 48),
			BackgroundTransparency = 1,
			ZIndex = z + 1,
		}, {
			Round = React.createElement("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Ring = React.createElement("UIStroke", {
				Color = col,
				Thickness = 1,
				Transparency = 0.65,
			}),
		}),
		Aura = if glowUri ~= ""
			then React.createElement("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(52, 52),
				BackgroundTransparency = 1,
				Image = glowUri,
				ImageColor3 = col,
				ImageTransparency = 0.62,
				ZIndex = z + 1,
			})
			else nil,
		Glyph = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = z + 2,
		}, glyphChildren),
	})
end

return CardEmblems
