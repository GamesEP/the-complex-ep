--!strict
--[[
	Bottom-center urgent plates: downed/revive, heavy charge, stun and grab escape. They share one
	anchor (above the boss bar when there is one) because at most one of them matters at a time.
	Charge and stun move every frame, so they arrive as bindings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Common = require(script.Parent.Common)
local ProgressTrack = require(script.Parent.ProgressTrack)

local STACK_GAP = 5
local HEADER_HEIGHT = 16
local HEAVY_HEADER_HEIGHT = 15
local STUN_LABEL_HEIGHT = 20

-- The plate builders below are plain functions, not components: they add no layer to the tree
-- and call no hook, so the Fragment's children are exactly what they were inline.

local function downedBanner(props)
	local reviving = props.reviveProgress > 0.01
	local reviveTone = if reviving then ui.VITAL else ui.STRIKE
	local clampedRevive = math.clamp(props.reviveProgress, 0, 1)

	return React.createElement(ui.Panel, {
		name = "DownedBanner",
		width = props.width,
		padding = 10,
		accentColor = reviveTone,
		accent = "left",
		strokeColor = reviveTone,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, STACK_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("TextLabel", {
				Size = UDim2.fromScale(0.72, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 14,
				TextColor3 = reviveTone,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = Text.t(if reviving then "hud.urgent.reviving" else "hud.urgent.downed"),
			}),
			Pct = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.3, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = `{math.floor(clampedRevive * 100)}%`,
			}),
		}),
		Track = React.createElement(ProgressTrack, {
			name = "ReviveTrack",
			order = 2,
			height = 10,
			color = reviveTone,
			fill = UDim2.fromScale(clampedRevive, 1),
			ticks = 4,
		}),
	})
end

local function heavyChargePlate(props)
	return React.createElement(ui.Panel, {
		name = "HeavyCharge",
		width = props.width,
		padding = 9,
		accentColor = ui.HEAVY,
		accent = "left",
		strokeColor = ui.HEAVY,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, STACK_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, HEAVY_HEADER_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("TextLabel", {
				Size = UDim2.fromScale(0.6, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 14,
				TextColor3 = ui.HEAVY,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = Text.t("hud.urgent.heavy"),
			}),
			Timer = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.45, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = props.heavyCharge:map(function(value: number)
					local total = props.heavyChargeSeconds or Config.HEAVY_CHARGE_SECONDS
					local secs = math.min(value * total, total)
					return `{Text.number(secs, 1)}s / {Text.number(total, 1)}s`
				end),
			}),
		}),
		Track = React.createElement(ProgressTrack, {
			name = "ChargeProgress",
			order = 2,
			height = 10,
			color = ui.HEAVY,
			fill = Common.fillOf(props.heavyCharge),
			ticks = 2,
		}),
	})
end

-- Always mounted; its visibility is a binding on the stun countdown, so it shows and hides
-- without a render.
local function stunBanner(props: any)
	return React.createElement(ui.Panel, {
		name = "StunBanner",
		size = UDim2.fromOffset(0, 0),
		automaticSize = Enum.AutomaticSize.XY,
		padding = 8,
		color = ui.INK,
		transparency = 0.06,
		accentColor = ui.HEAVY,
		accent = "left",
		accentWidth = 4,
		strokeColor = ui.HEAVY,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
		visible = Common.activeOf(props.stunRemaining),
	}, {
		Label = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, STUN_LABEL_HEIGHT),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = if props.compact then 14 else 16,
			TextColor3 = ui.HEAVY,
			Text = props.stunRemaining:map(function(secs: number)
				return Text.t("hud.urgent.stunned", { s = Text.number(math.max(secs, 0), 1) })
			end),
		}),
	})
end

local function grabEscape(props: any)
	return React.createElement(ui.Panel, {
		name = "GrabEscape",
		width = props.width,
		padding = 10,
		accentColor = ui.GRAB,
		accent = "left",
		strokeColor = ui.GRAB,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, STACK_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("Frame", {
				Size = UDim2.fromScale(0.75, 1),
				BackgroundTransparency = 1,
			}, {
				Row = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
				Label = React.createElement("TextLabel", {
					LayoutOrder = 1,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					BackgroundTransparency = 1,
					Font = ui.DISPLAY_FONT,
					TextSize = 14,
					TextColor3 = ui.GRAB,
					Text = Text.t("hud.urgent.grabbed"),
				}),
				Prompt = React.createElement(ui.InputGlyph, {
					layoutOrder = 2,
					action = "attack",
					size = HEADER_HEIGHT,
				}),
			}),
			Count = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.28, 1),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = `{props.grabProgress}/{props.grabGoal}`,
			}),
		}),
		Track = React.createElement(ProgressTrack, {
			name = "EscapeProgress",
			order = 2,
			height = 12,
			color = ui.GRAB,
			fill = UDim2.fromScale(math.clamp(props.grabProgress / math.max(props.grabGoal, 1), 0, 1), 1),
		}),
	})
end

local function UrgentOverlays(props: any)
	-- Fragment mounts every overlay directly onto Scaled.Frame so bottom-center anchors stay exact.
	return React.createElement(React.Fragment, nil, {
		DownedBanner = if props.downed then downedBanner(props) else nil,
		HeavyCharge = if props.chargingHeavy
				and not props.grabbed
				and not props.downed
			then heavyChargePlate(props)
			else nil,
		StunBanner = stunBanner(props),
		GrabEscape = if props.grabbed then grabEscape(props) else nil,
	})
end

return UrgentOverlays
