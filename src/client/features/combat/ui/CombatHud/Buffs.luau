--!strict
--[[
	Timed drop buff chips under the vitals plate, one per `SPECS` entry, each with a live
	countdown. `SPECS` is also what `Clock` walks to feed the timers, so the chip at index i and the
	timer at index i are the same buff by construction.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local ui = require(Client.ui.theme.Widgets)

local Common = require(script.Parent.Common)

export type BuffSpec = {
	key: string,
	attribute: string,
	duration: number,
	-- A drop gives it, so "buffDuration" (`PermanentStats`) makes it longer. Rugido and the relic
	-- infusion write the same attributes for less time: their bar just starts partly full.
	fromDrop: boolean?,
	order: number,
	color: Color3,
	text: string,
}

local CHIP_HEIGHT = 26
-- The countdown bar along the chip's bottom edge; the label and timer stop this far above it.
local BAR_HEIGHT = 5
-- Gap between the accent stripe and the label, and between the timer and the right edge.
local TEXT_INSET = 6

local SPECS: { BuffSpec } = {
	{
		key = "DamageBuff",
		attribute = Attr.Player.DamageBuffUntil,
		duration = Config.BUFF_DAMAGE_DURATION,
		fromDrop = true,
		order = 4,
		color = ui.BUFF_DAMAGE,
		text = Text.t("hud.buff.damage", { v = math.round((Config.BUFF_DAMAGE_MULTIPLIER - 1) * 100) }),
	},
	{
		key = "SpeedBuff",
		attribute = Attr.Player.SpeedBuffUntil,
		duration = Config.BUFF_SPEED_DURATION,
		fromDrop = true,
		order = 5,
		color = ui.BUFF_SPEED,
		text = Text.t("hud.buff.speed", { v = math.round((Config.BUFF_SPEED_MULTIPLIER - 1) * 100) }),
	},
	{
		key = "DefenseBuff",
		attribute = Attr.Player.DefenseBuffUntil,
		duration = Config.BUFF_DEFENSE_DURATION,
		fromDrop = true,
		order = 6,
		color = ui.BUFF_DEFENSE,
		text = Text.t("hud.buff.defense", { v = math.round(Config.BUFF_DEFENSE_REDUCTION * 100) }),
	},
	{
		key = "BulwarkBuff",
		attribute = Attr.Player.BulwarkUntil,
		duration = Config.BULWARK_DURATION,
		order = 7,
		color = Color3.fromRGB(224, 162, 84),
		text = Text.t("hud.buff.bulwark", { v = math.round(Config.BULWARK_REDUCTION * 100) }),
	},
	{
		key = "ProtectBuff",
		attribute = Attr.Player.ProtectBuffUntil,
		duration = Config.PROTECT_BUFF_DURATION,
		order = 8,
		color = Color3.fromRGB(90, 205, 255),
		text = Text.t("hud.buff.barrier", { v = math.round(Config.PROTECT_BUFF_REDUCTION * 100) }),
	},
	{
		key = "FrostDebuff",
		attribute = Attr.Player.FrostUntil,
		duration = Config.FROST_STACK_DURATION,
		order = 9,
		color = Color3.fromRGB(115, 222, 255),
		text = Text.t("hud.debuff.frost"),
	},
	{
		key = "SlowDebuff",
		attribute = Attr.Player.SlowUntil,
		duration = Config.JAILER_SHACKLE_DURATION,
		order = 10,
		color = Color3.fromRGB(235, 132, 62),
		text = Text.t("hud.debuff.shackle"),
	},
	{
		key = "ArmorShredDebuff",
		attribute = Attr.Player.ArmorShredUntil,
		duration = Config.ALCHEMIST_ARMOR_SHRED_DURATION,
		order = 11,
		color = Color3.fromRGB(110, 232, 92),
		text = Text.t("hud.debuff.armorShred"),
	},
	{
		key = "IceSlipDebuff",
		attribute = Attr.Player.IceSlipUntil,
		duration = Config.FROST_ICE_SLIP_DURATION,
		order = 12,
		color = Color3.fromRGB(172, 240, 255),
		text = Text.t("hud.debuff.iceSlip"),
	},
	{
		key = "SmokeBlindDebuff",
		attribute = Attr.Player.SmokeBlindUntil,
		duration = Config.NECRO_SMOKE_BLIND_DURATION,
		order = 13,
		color = Color3.fromRGB(178, 96, 240),
		text = Text.t("hud.debuff.smokeBlind"),
	},
}

local function buffTimer(binding)
	return binding:map(function(secs: number)
		if secs <= 0.05 then
			return ""
		end
		return `{Text.number(secs, 1)}s`
	end)
end

local function BuffChip(props)
	return React.createElement("Frame", {
		Name = props.name,
		Size = UDim2.new(1, 0, 0, CHIP_HEIGHT),
		BackgroundColor3 = ui.PANEL,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		LayoutOrder = props.order,
		Visible = props.visible,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Stripe = React.createElement("Frame", {
			Size = UDim2.new(0, ui.ACCENT_WIDTH, 1, 0),
			BackgroundColor3 = props.color,
			BorderSizePixel = 0,
			ZIndex = 2,
		}),
		Label = React.createElement("TextLabel", {
			Position = UDim2.fromOffset(ui.ACCENT_WIDTH + TEXT_INSET, 0),
			Size = UDim2.new(0.68, -(ui.ACCENT_WIDTH + TEXT_INSET), 1, -BAR_HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = ui.labelSize(props.small),
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.text,
			ZIndex = 2,
		}),
		Timer = React.createElement("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -TEXT_INSET, 0, 0),
			Size = UDim2.new(0.36, 0, 1, -BAR_HEIGHT),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = ui.labelSize(props.small),
			TextColor3 = props.color,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = props.remaining,
			ZIndex = 2,
		}),
		BarTrack = React.createElement("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, ui.ACCENT_WIDTH, 1, 0),
			Size = UDim2.new(1, -ui.ACCENT_WIDTH, 0, BAR_HEIGHT),
			BackgroundColor3 = ui.INK,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, {
			Fill = React.createElement("Frame", {
				Size = props.fill,
				BackgroundColor3 = props.color,
				BorderSizePixel = 0,
			}),
		}),
	})
end

local function BuffStrip(props)
	local chips: { [string]: any } = {}
	for index, spec in ipairs(SPECS) do
		local timer = props.timers[index]
		chips[spec.key] = React.createElement(BuffChip, {
			name = spec.key,
			order = spec.order,
			color = spec.color,
			fill = Common.fillOf(timer.charge),
			remaining = buffTimer(timer.remain),
			visible = Common.activeOf(timer.charge),
			text = spec.text,
			small = props.small,
		})
	end
	-- Fragment keeps each BuffChip a direct child of VitalsColumn's UIListLayout.
	return React.createElement(React.Fragment, nil, chips)
end

return {
	SPECS = SPECS,
	BuffStrip = BuffStrip,
}
