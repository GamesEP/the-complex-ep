--!strict
--[[
	Bottom-center: what has to be answered now (heavy charge, stun, grab, downed and revive) stacked over
	the boss's plate, the one that matters most on top: downed, grabbed, stunned, charging
	(docs/ui-design-system.md, "HUD zones"). Charge and stun move every frame, so they arrive as bindings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)
local hooks = require(Client.ui.hooks)

local BuffStore = require(script.Parent.Parent.Parent.stores.BuffStore)

local Theme = Kit.Theme

-- A revive this far along is somebody's hand on them.
local REVIVING = 0.01

export type Props = {
	-- Of each plate.
	width: number,
	-- From the bottom of the room.
	bottom: number,
	downed: boolean,
	reviveProgress: number,
	chargingHeavy: boolean,
	-- Bindings of 0..1 and of seconds.
	heavyCharge: any,
	heavyChargeSeconds: number,
	stunRemaining: any,
	grabbed: boolean,
	grabProgress: number,
	grabGoal: number,
	-- The plate under them.
	boss: any,
}

-- The builders below are plain functions, not components, but for the stun's.

type PlateProps = {
	name: string,
	layoutOrder: number,
	width: number,
	tone: Color3,
	words: string,
	-- How much of it there is, in words and as 0..1: values or bindings.
	amount: any,
	share: any,
	isPressed: boolean?,
}

local function plate(props: PlateProps): any
	local words = React.createElement(Kit.Text, {
		name = "Words",
		layoutOrder = 1,
		role = "TITLE",
		text = props.words,
		isFitted = true,
	})
	return React.createElement(Kit.Panel, {
		name = props.name,
		layoutOrder = props.layoutOrder,
		width = UDim.new(0, props.width),
		tone = props.tone,
		gap = Theme.SPACE.XS,
	}, {
		-- A frame rather than a line of the kit's: the amount is at its other end.
		Line = React.createElement("Frame", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, Theme.ICON.GLYPH),
			BackgroundTransparency = 1,
		}, {
			Words = if props.isPressed
				then React.createElement(Kit.Stack, { isHorizontal = true }, {
					Words = words,
					Glyph = React.createElement(Kit.Glyph, { action = "attack", layoutOrder = 2 }),
				})
				else words,
			Amount = React.createElement(Kit.Text, {
				name = "Amount",
				role = "DATA",
				text = props.amount,
				isFitted = true,
				alignment = Enum.TextXAlignment.Right,
				anchorPoint = Vector2.xAxis,
				position = UDim2.fromScale(1, 0),
			}),
		}),
		Bar = React.createElement(Kit.Bar, {
			name = `{props.name}Bar`,
			layoutOrder = 2,
			value = props.share,
			tone = props.tone,
		}),
	})
end

local function heavyCharge(props: Props): any
	local total = props.heavyChargeSeconds
	return plate({
		name = "HeavyCharge",
		layoutOrder = 4,
		width = props.width,
		tone = Theme.EMBER,
		words = Text.t("hud.urgent.heavy"),
		amount = props.heavyCharge:map(function(value: number)
			return `{Text.number(math.min(value * total, total), 1)}s / {Text.number(total, 1)}s`
		end),
		share = props.heavyCharge,
	})
end

-- A component, for its hook: a stun that starts or ends renders this plate, and not the HUD.
local function StunBanner(props: { remaining: any, layoutOrder: number }): any
	local isStunned = hooks.useAtom(BuffStore.isStunned)
	local remaining = props.remaining
	local words = React.useMemo(function()
		return remaining:map(function(seconds: number)
			return Text.t("hud.urgent.stunned", { s = Text.number(math.max(seconds, 0), 1) })
		end)
	end, { remaining })
	if not isStunned then
		return nil
	end
	return React.createElement(Kit.Panel, {
		name = "StunBanner",
		layoutOrder = props.layoutOrder,
		tone = Theme.EMBER,
	}, {
		Words = React.createElement(Kit.Text, {
			role = "TITLE",
			isFitted = true,
			text = words,
		}),
	})
end

local function grabEscape(props: Props): any
	return plate({
		name = "GrabEscape",
		layoutOrder = 2,
		width = props.width,
		tone = Theme.GRAB,
		words = Text.t("hud.urgent.grabbed"),
		amount = `{props.grabProgress}/{props.grabGoal}`,
		share = props.grabProgress / math.max(props.grabGoal, 1),
		isPressed = true,
	})
end

local function downedBanner(props: Props): any
	local isReviving = props.reviveProgress > REVIVING
	local share = math.clamp(props.reviveProgress, 0, 1)
	return plate({
		name = "DownedBanner",
		layoutOrder = 1,
		width = props.width,
		tone = if isReviving then Theme.VITAL else Theme.DANGER,
		words = Text.t(if isReviving then "hud.urgent.reviving" else "hud.urgent.downed"),
		amount = `{math.floor(share * 100)}%`,
		share = share,
	})
end

local function UrgentOverlays(props: Props)
	return React.createElement(Kit.Stack, {
		name = "BottomCenter",
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.5, 0, 1, -props.bottom),
		horizontal = Enum.HorizontalAlignment.Center,
	}, {
		HeavyCharge = if props.chargingHeavy
				and not props.grabbed
				and not props.downed
			then heavyCharge(props)
			else nil,
		StunBanner = React.createElement(StunBanner, { remaining = props.stunRemaining, layoutOrder = 3 }),
		GrabEscape = if props.grabbed then grabEscape(props) else nil,
		DownedBanner = if props.downed then downedBanner(props) else nil,
		BossBar = props.boss,
	})
end

return UrgentOverlays
