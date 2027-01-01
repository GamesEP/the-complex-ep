--!strict
--[[
	Style Rank at the top right, beside the settings button (plans/gdd/ui.md "CombatHud", roadmap
	CD-04): the player's letter, the progress to the next one, and the squad's letter under it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local StyleRank = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

local WIDTH = 112
-- On a phone held upright, where the sector needs what is left of the line.
local WIDTH_PORTRAIT = 72
-- The climb kick: the letter swells by this much and settles back.
local KICK_SCALE = 0.45

export type Props = {
	rank: number,
	meter: number,
	squadRank: number?,
	-- 1 the instant the letter climbs, easing to 0 (a binding from CombatHud).
	kick: any,
	position: UDim2,
	isPortrait: boolean,
	-- The heights of a line of HERO and of LABEL.
	letterLine: number,
	squadLine: number,
}

local function width(isPortrait: boolean): number
	return if isPortrait then WIDTH_PORTRAIT else WIDTH
end

local function StyleBadge(props: Props)
	local rank = math.clamp(math.round(props.rank), 1, #Config.STYLE_LETTER_COLORS)
	local color = Config.STYLE_LETTER_COLORS[rank]
	local squadRank = props.squadRank
	local squadTop = props.letterLine + Theme.BAR.METER + Theme.SPACE.XXS
	-- Placed and not stacked: the letter swells, and would push what is under it.
	return React.createElement("Frame", {
		Name = "StyleBadge",
		AnchorPoint = Vector2.xAxis,
		Position = props.position,
		Size = UDim2.fromOffset(
			width(props.isPortrait),
			if squadRank then squadTop + props.squadLine else props.letterLine + Theme.BAR.METER
		),
		BackgroundTransparency = 1,
	}, {
		Letter = React.createElement(Kit.Text, {
			name = "StyleLetter",
			anchorPoint = Vector2.xAxis,
			position = UDim2.fromScale(1, 0),
			role = "HERO",
			text = StyleRank.letter(rank),
			color = color,
			isOutlined = true,
			isTruncated = true,
			alignment = Enum.TextXAlignment.Right,
			children = {
				Kick = React.createElement("UIScale", {
					Scale = props.kick:map(function(k: number)
						return 1 + KICK_SCALE * k * k
					end),
				}),
			},
		}),
		Meter = React.createElement(Kit.Bar, {
			name = "StyleMeter",
			position = UDim2.fromOffset(0, props.letterLine),
			value = props.meter,
			tone = color,
		}),
		Squad = if squadRank
			then React.createElement(Kit.Text, {
				name = "StyleSquad",
				anchorPoint = Vector2.xAxis,
				position = UDim2.new(1, 0, 0, squadTop),
				role = "LABEL",
				text = Text.t(
					if props.isPortrait then "hud.style.squad.portrait" else "hud.style.squad",
					{ letter = StyleRank.letter(squadRank) }
				),
				isOutlined = true,
				isFitted = true,
			})
			else nil,
	})
end

return {
	width = width,
	StyleBadge = StyleBadge,
}
