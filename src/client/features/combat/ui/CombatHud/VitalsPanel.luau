--!strict
--[[
	Top-left column: the local player's vitals plate, squadmates' rows, passive badges, who brought the
	run's blessings and the timed buff chips, stacked by one UIListLayout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Buffs = require(script.Parent.Buffs)
local ProgressTrack = require(script.Parent.ProgressTrack)
local SquadVitals = require(script.Parent.SquadVitals)

local COLUMN_GAP = 6
local PLATE_PADDING = 8
local HEADER_HEIGHT = 16
local HEALTH_BAR_HEIGHT = 10
local HEALTH_TICKS = 3
local BADGE_HEIGHT = 20
local BADGE_GAP = 6

local function PassiveBadge(props: any)
	return React.createElement("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(0, BADGE_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = ui.PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = props.color, thickness = 1 }),
		Pad = React.createElement("UIPadding", {
			PaddingLeft = UDim.new(0, 6),
			PaddingRight = UDim.new(0, 6),
		}),
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, BADGE_HEIGHT),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = ui.labelSize(props.small),
			TextColor3 = props.color,
			Text = props.text,
		}),
	})
end

-- It wraps rather than cutting the name, which is what it is there to say.
-- Under the buff chips on a small screen, so a full column loses this and not a chip.
local function BlessingCredits(props: any)
	return React.createElement("TextLabel", {
		Name = "BlessingCredits",
		LayoutOrder = if props.small then 99 else 3,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = ui.PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Font = ui.BODY_FONT,
		TextSize = ui.labelSize(props.small),
		TextWrapped = true,
		TextColor3 = ui.PARCHMENT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = table.concat(props.blessings, "\n"),
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Pad = React.createElement(ui.Pad, { left = 6, right = 6, top = 3, bottom = 3 }),
	})
end

local function VitalsPanel(props: any)
	local squadStripChildren = SquadVitals.strip(props.squadMates, props.small)

	-- Top-left: sharp Sector Hazard vitals plate + timed drop buffs stacked underneath so
	-- both bottom-left BuildStamp (dev) and the mobile thumbstick stay 100% clear.
	return React.createElement("Frame", {
		Name = "VitalsColumn",
		Position = UDim2.fromOffset(ui.MARGIN, props.topOffset),
		Size = UDim2.fromOffset(props.width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, COLUMN_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Vitals = React.createElement(ui.Panel, {
			name = "Vitals",
			order = 0,
			size = UDim2.new(1, 0, 0, 0),
			padding = PLATE_PADDING,
			accentColor = props.hpTone,
			accent = "left",
			strokeColor = if props.hpRatio <= 0.25 then ui.STRIKE else ui.BORDER,
		}, {
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 5),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Header = React.createElement("Frame", {
				Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
				BackgroundTransparency = 1,
				LayoutOrder = 1,
			}, {
				Unit = React.createElement("TextLabel", {
					Size = UDim2.fromScale(0.6, 1),
					BackgroundTransparency = 1,
					Font = ui.MONO_FONT,
					TextSize = ui.labelSize(props.small),
					TextColor3 = ui.HAZARD,
					TextXAlignment = Enum.TextXAlignment.Left,
					Text = Text.t("hud.knight"),
				}),
				Value = React.createElement("TextLabel", {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.fromScale(1, 0),
					Size = UDim2.fromScale(0.4, 1),
					BackgroundTransparency = 1,
					Font = ui.MONO_FONT,
					TextSize = ui.labelSize(props.small),
					TextColor3 = ui.TEXT,
					TextXAlignment = Enum.TextXAlignment.Right,
					Text = `{math.ceil(props.displayHealth)} / {props.maxHealth}`,
				}),
			}),
			HealthBar = React.createElement(ProgressTrack, {
				name = "HealthBar",
				order = 2,
				height = HEALTH_BAR_HEIGHT,
				color = props.hpTone,
				fill = UDim2.fromScale(props.hpRatio, 1),
				ticks = HEALTH_TICKS,
			}),
		}),
		SquadVitals = if squadStripChildren
			then React.createElement("Frame", {
				Name = "SquadVitals",
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, squadStripChildren)
			else nil,
		PassivesRow = if props.hasDoubleJump
				or props.hasDoubleDash
				or props.hasDashBoost
				or props.hasSwiftDash
			then React.createElement("Frame", {
				Name = "PassivesRow",
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
			}, {
				Row = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, BADGE_GAP),
					Wraps = true,
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				DoubleJumpBadge = if props.hasDoubleJump
					then React.createElement(
						PassiveBadge,
						{ small = props.small, order = 1, color = ui.KINETIC, text = Text.t("hud.passive.doubleJump") }
					)
					else nil,
				DoubleDashBadge = if props.hasDoubleDash
					then React.createElement(PassiveBadge, {
						small = props.small,
						order = 2,
						color = ui.BUFF_SPEED,
						text = Text.t("hud.passive.doubleDash"),
					})
					else nil,
				DashBoostBadge = if props.hasDashBoost
					then React.createElement(
						PassiveBadge,
						{ small = props.small, order = 3, color = ui.HAZARD, text = Text.t("hud.passive.dashBoost") }
					)
					else nil,
				SwiftDashBadge = if props.hasSwiftDash
					then React.createElement(
						PassiveBadge,
						{ small = props.small, order = 4, color = ui.VITAL, text = Text.t("hud.passive.swiftDash") }
					)
					else nil,
			})
			else nil,
		Blessings = if #props.blessings > 0 then React.createElement(BlessingCredits, props) else nil,
		-- Its chips are ordered from 4 on.
		Buffs = React.createElement(Buffs.BuffStrip, { timers = props.buffTimers, small = props.small }),
	})
end

return VitalsPanel
