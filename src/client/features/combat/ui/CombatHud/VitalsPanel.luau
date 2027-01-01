--!strict
--[[
	Top-left column: the local player's health, the squad's, the passives owned, who brought the run's
	blessings and the timed buffs.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)
local hooks = require(Client.ui.hooks)

local BuffStore = require(script.Parent.Parent.Parent.stores.BuffStore)
local Buffs = require(script.Parent.Buffs)
local SquadVitals = require(script.Parent.SquadVitals)

local Theme = Kit.Theme

-- Not the middle one, which would run through the number.
local QUARTERS = { 0.25, 0.75 }

type Passive = { id: string, tone: Color3 }

local PASSIVES: { Passive } = {
	{ id = "doubleJump", tone = Theme.KINETIC },
	{ id = "doubleDash", tone = Theme.BUFF_SPEED },
	{ id = "dashBoost", tone = Theme.FOCUS },
	{ id = "swiftDash", tone = Theme.VITAL },
}

export type Props = {
	position: UDim2,
	width: number,
	-- From its top to what it must stay over: the thumbstick, or the bottom of the room.
	maxHeight: number,
	health: number,
	maxHealth: number,
	healthShare: number,
	healthTone: Color3,
	squadMates: { SquadVitals.Mate },
	-- The height of a line of LABEL.
	labelLine: number,
	bodyLine: number,
	blessings: { string },
	-- By the ids of `PASSIVES`.
	passives: { [string]: boolean },
	buffTimers: { any },
	-- Compact or touch.
	isSmall: boolean,
}

local function ownVitals(props: Props): any
	return React.createElement(Kit.Panel, {
		name = "Vitals",
		layoutOrder = 1,
		width = UDim.new(1, 0),
		tone = props.healthTone,
	}, {
		HealthBar = React.createElement(Kit.Bar, {
			name = "HealthBar",
			kind = "own",
			value = props.healthShare,
			tone = props.healthTone,
			label = `{math.ceil(props.health)} / {props.maxHealth}`,
			notches = QUARTERS,
			showsLost = true,
		}),
	})
end

-- The passives owned, and how many.
local function passivesRow(owned: { [string]: boolean }): (any, number)
	local tags: { [string]: any } = {}
	local count = 0
	for index, passive in PASSIVES do
		if owned[passive.id] then
			count += 1
			tags[passive.id] = React.createElement(Kit.Tag, {
				name = passive.id,
				layoutOrder = index,
				tone = passive.tone,
				text = Text.t(`hud.passive.{passive.id}`),
			})
		end
	end
	local row = React.createElement(Kit.Stack, {
		name = "PassivesRow",
		layoutOrder = 3,
		width = UDim.new(1, 0),
		isHorizontal = true,
		wraps = true,
		gap = Theme.SPACE.XS,
	}, tags)
	return row, count
end

-- It wraps rather than cutting the name, which is what it is there to say.
local function credits(props: Props): any
	return React.createElement(Kit.Text, {
		name = "BlessingCredits",
		layoutOrder = if props.isSmall then 6 else 4,
		role = "BODY",
		text = table.concat(props.blessings, "\n"),
		color = Theme.PARCHMENT,
		isOutlined = true,
		size = UDim2.fromScale(1, 0),
		automaticSize = Enum.AutomaticSize.Y,
	})
end

-- What gives way when the column is full, the credits first and then the passives: health and what is
-- running never do. A component, for its hook: a buff that starts renders this, and not the HUD.
local function Spare(props: Props): any
	local running = BuffStore.count(hooks.useAtom(BuffStore.running))
	local left = props.maxHeight
		- (2 * Theme.SPACE.S + Theme.BAR.OWN)
		- SquadVitals.height(#props.squadMates, props.labelLine)
		- Buffs.height(running, props.width)
	local passives, count = passivesRow(props.passives)
	-- The most each takes: two tags to a line, and a credit in two lines.
	local passivesHeight = math.ceil(count / 2) * (Theme.TAG + Theme.SPACE.XS) + Theme.SPACE.S - Theme.SPACE.XS
	local hasPassives = count > 0 and passivesHeight <= left
	if hasPassives then
		left -= passivesHeight
	end
	local named = #props.blessings
	local hasCredits = named > 0 and (count == 0 or hasPassives) and 2 * named * props.bodyLine + Theme.SPACE.S <= left
	return React.createElement(React.Fragment, nil, {
		Passives = if hasPassives then passives else nil,
		Blessings = if hasCredits then credits(props) else nil,
	})
end

local function VitalsPanel(props: Props)
	return React.createElement(Kit.Stack, {
		name = "VitalsColumn",
		position = props.position,
		width = UDim.new(0, props.width),
	}, {
		Vitals = ownVitals(props),
		SquadVitals = SquadVitals.panel(props.squadMates, props.labelLine, 2),
		Spare = React.createElement(Spare, props),
		Buffs = React.createElement(Buffs.BuffStrip, { timers = props.buffTimers, layoutOrder = 5 }),
	})
end

return VitalsPanel
