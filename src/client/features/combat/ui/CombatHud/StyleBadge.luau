--!strict
--[[
	Style Rank plate at the top right, beside the settings button (plans/gdd/ui.md "CombatHud",
	roadmap CD-04): the player's letter, the progress to the next one, and the squad letter under it.
	Hook-free: `CombatHud` reads the attributes and passes them in (docs/ui-architecture.md).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StyleRank = require(Shared.features.style.StyleRank)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

-- Cosmetic: one colour per letter, cold at D and hot at SSS.
local LETTER_COLORS = {
	Color3.fromRGB(150, 156, 170), -- D
	Color3.fromRGB(110, 190, 255), -- C
	Color3.fromRGB(90, 225, 170), -- B
	Color3.fromRGB(255, 214, 80), -- A
	Color3.fromRGB(255, 150, 50), -- S
	Color3.fromRGB(255, 80, 70), -- SS
	Color3.fromRGB(255, 60, 200), -- SSS
}
local WIDTH = 96
local WIDTH_COMPACT = 76
local LETTER_HEIGHT = 46
local LETTER_HEIGHT_COMPACT = 34
local METER_HEIGHT = 5
local SQUAD_HEIGHT = 14
-- Sobrecarga (CD-08) meter under the style plate, only for a player who owns the passive.
local OVERCHARGE_COLOR = Color3.fromRGB(90, 190, 255)
local OVERCHARGE_HEIGHT = 14
-- The climb kick: the letter swells by this much and settles back.
local KICK_SCALE = 0.45

export type Props = {
	rank: number,
	meter: number,
	squadRank: number?,
	-- 0..1 when the player owns the Sobrecarga passive, nil otherwise.
	overcharge: number?,
	overchargeActive: boolean,
	-- 1 the instant the letter climbs, easing to 0 (a binding from CombatHud).
	kick: any,
	topOffset: number,
	rightOffset: number,
	compact: boolean,
}

local function StyleBadge(props: Props)
	local rank = math.clamp(math.round(props.rank), 1, #LETTER_COLORS)
	local color = LETTER_COLORS[rank]
	local width = if props.compact then WIDTH_COMPACT else WIDTH
	local letterHeight = if props.compact then LETTER_HEIGHT_COMPACT else LETTER_HEIGHT
	local squadRank = props.squadRank
	local squadBlock = if squadRank then SQUAD_HEIGHT + 4 else 0
	local overcharge = props.overcharge
	local overchargeTop = letterHeight + METER_HEIGHT + 4 + squadBlock
	local overchargeReady = overcharge ~= nil and overcharge >= 1 and not props.overchargeActive
	return React.createElement("Frame", {
		Name = "StyleBadge",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -props.rightOffset, 0, props.topOffset),
		Size = UDim2.fromOffset(width, overchargeTop + (if overcharge then OVERCHARGE_HEIGHT + 4 else 0)),
		BackgroundTransparency = 1,
	}, {
		Letter = React.createElement("TextLabel", {
			Size = UDim2.new(1, 0, 0, letterHeight),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextScaled = true,
			TextColor3 = color,
			TextStrokeTransparency = 0.35,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = StyleRank.letter(rank),
		}, {
			Kick = React.createElement("UIScale", {
				Scale = props.kick:map(function(k: number)
					return 1 + KICK_SCALE * k * k
				end),
			}),
		}),
		Meter = React.createElement("Frame", {
			Position = UDim2.fromOffset(0, letterHeight + 2),
			Size = UDim2.new(1, 0, 0, METER_HEIGHT),
			BackgroundColor3 = ui.PANEL,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
		}, {
			Fill = React.createElement("Frame", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(math.clamp(props.meter, 0, 1), 1),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
			}),
		}),
		Squad = if squadRank
			then React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, letterHeight + METER_HEIGHT + 4),
				Size = UDim2.new(1, 0, 0, SQUAD_HEIGHT),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = if props.compact then 10 else 11,
				TextColor3 = ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = `ESCUADRÓN {StyleRank.letter(squadRank)}`,
			})
			else nil,
		Overcharge = if overcharge
			then React.createElement("Frame", {
				Position = UDim2.fromOffset(0, overchargeTop),
				Size = UDim2.new(1, 0, 0, OVERCHARGE_HEIGHT),
				BackgroundColor3 = ui.PANEL,
				BackgroundTransparency = 0.2,
				BorderSizePixel = 0,
			}, {
				Fill = React.createElement("Frame", {
					Size = UDim2.fromScale(if props.overchargeActive then 1 else math.clamp(overcharge, 0, 1), 1),
					BackgroundColor3 = OVERCHARGE_COLOR,
					BackgroundTransparency = if props.overchargeActive or overcharge >= 1 then 0 else 0.35,
					BorderSizePixel = 0,
				}),
				Content = React.createElement("Frame", {
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
				}, {
					Row = React.createElement("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 4),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Label = React.createElement("TextLabel", {
						LayoutOrder = 1,
						Size = UDim2.fromScale(0, 1),
						AutomaticSize = Enum.AutomaticSize.X,
						BackgroundTransparency = 1,
						Font = ui.MONO_FONT,
						TextSize = if props.compact then 8 else 9,
						TextColor3 = ui.TEXT,
						ZIndex = 2,
						Text = if props.overchargeActive then "SOBRECARGA ACTIVA" else "SOBRECARGA",
					}),
					Prompt = if overchargeReady
						then React.createElement(ui.InputGlyph, {
							layoutOrder = 2,
							action = "overcharge",
							size = OVERCHARGE_HEIGHT,
							zIndex = 2,
						})
						else nil,
				}),
			})
			else nil,
	})
end

return StyleBadge
