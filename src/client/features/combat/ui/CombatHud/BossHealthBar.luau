--!strict
--[[
	Bottom-center boss plate. `read` decides from the World attributes whether there is a boss
	worth a bar at all; the urgent overlays stack above it when there is.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local ProgressTrack = require(script.Parent.ProgressTrack)

export type Boss = {
	-- Its kind, as in `Config.ENEMIES`.
	kind: string,
	health: number,
	maxHealth: number,
	phase: number,
}

local PLATE_PADDING = 9
local PLATE_ACCENT_WIDTH = 4
local HEADER_HEIGHT = 16
local HEALTH_WIDTH = 108
local HEALTH_WIDTH_COMPACT = 56
local TRACK_HEIGHT = 12
local TRACK_TICKS = 3

-- The boss to draw, or nil when there is none — no name, no max, or already at zero.
local function read(room: { [string]: any }): Boss?
	local bossName = if type(room.BossName) == "string" and room.BossName ~= "" then room.BossName else nil
	local bossHealth = if type(room.BossHealth) == "number" then room.BossHealth else 0
	local bossMaxHealth = if type(room.BossMaxHealth) == "number" and room.BossMaxHealth > 0
		then room.BossMaxHealth
		else 0
	local bossPhase = if type(room.BossPhase) == "number" then math.floor(room.BossPhase) else 1
	if bossName ~= nil and bossMaxHealth > 0 and bossHealth > 0 then
		return {
			kind = bossName,
			health = bossHealth,
			maxHealth = bossMaxHealth,
			phase = bossPhase,
		}
	end
	return nil
end

local function BossHealthBar(props: any)
	local ratio = math.clamp(props.health / props.maxHealth, 0, 1)
	local name = Text.t(`enemy.{props.kind}.title`)
	if props.compact then
		-- No room for the epithet or the maximum; the bar shows the share.
		name = string.split(name, " — ")[1]
	end
	local label = if props.phase >= 2 then Text.t("hud.boss.phase", { name = name, phase = props.phase }) else name
	local health = Text.number(math.ceil(props.health))
	local healthWidth = if props.compact then HEALTH_WIDTH_COMPACT else HEALTH_WIDTH

	return React.createElement(ui.Panel, {
		name = "BossBar",
		width = props.width,
		padding = PLATE_PADDING,
		accentColor = ui.STRIKE,
		accent = "left",
		accentWidth = PLATE_ACCENT_WIDTH,
		strokeColor = ui.STRIKE,
		strokeThickness = 2,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, props.bottomOffset),
	}, {
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
		}, {
			Title = React.createElement("TextLabel", {
				Size = UDim2.new(1, -healthWidth, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 14,
				TextColor3 = if props.phase >= 2 then ui.HAZARD else ui.STRIKE,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = label,
			}),
			Hp = React.createElement("TextLabel", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, healthWidth, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = if props.compact then health else `{health} / {Text.number(math.ceil(props.maxHealth))}`,
			}),
		}),
		Track = React.createElement(ProgressTrack, {
			name = "BossHealthBar",
			order = 2,
			height = TRACK_HEIGHT,
			color = ui.STRIKE,
			fill = UDim2.fromScale(ratio, 1),
			ticks = TRACK_TICKS,
		}),
	})
end

return {
	read = read,
	BossHealthBar = BossHealthBar,
}
