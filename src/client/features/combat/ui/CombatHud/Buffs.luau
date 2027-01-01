--!strict
--[[
	The timed buffs and debuffs in the left column: the emblem of each, its seconds, and a border that
	empties. `SPECS` is also what `Clock` walks to feed the timers, so the chip at index i, the timer at
	index i and bit i of `BuffStore` are the same buff by construction.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)
local hooks = require(Client.ui.hooks)

local BuffStore = require(script.Parent.Parent.Parent.stores.BuffStore)
local BuffEmblems = require(script.Parent.Parent.BuffEmblems)

local Theme = Kit.Theme

export type BuffSpec = {
	-- Its instance, in the order they are listed.
	key: string,
	attribute: string,
	duration: number,
	-- A drop gives it, so "buffDuration" (`PermanentStats`) makes it longer. Rugido and the relic
	-- infusion write the same attributes for less time: their border just starts partly empty.
	fromDrop: boolean?,
	-- It is against the player, and its chip is marked.
	isHarmful: boolean?,
	tone: Color3,
	-- The emblem of what it makes better or of the ability it is from, or its own. A flat one where there
	-- is a choice: a sculpted one is three times the instances.
	icon: string?,
	parts: { Kit.Part }?,
}

-- What is against the player first: it is what may need an answer.
local SPECS: { BuffSpec } = {
	{
		key = "FrostDebuff",
		attribute = Attr.Player.FrostUntil,
		duration = Config.FROST_STACK_DURATION,
		isHarmful = true,
		tone = Config.DEBUFF_COLORS.frost,
		parts = BuffEmblems.PARTS.frost,
	},
	{
		key = "SlowDebuff",
		attribute = Attr.Player.SlowUntil,
		duration = Config.JAILER_SHACKLE_DURATION,
		isHarmful = true,
		tone = Config.DEBUFF_COLORS.shackle,
		parts = BuffEmblems.PARTS.shackle,
	},
	{
		key = "ArmorShredDebuff",
		attribute = Attr.Player.ArmorShredUntil,
		duration = Config.ALCHEMIST_ARMOR_SHRED_DURATION,
		isHarmful = true,
		tone = Config.DEBUFF_COLORS.armorShred,
		parts = BuffEmblems.PARTS.armorShred,
	},
	{
		key = "IceSlipDebuff",
		attribute = Attr.Player.IceSlipUntil,
		duration = Config.FROST_ICE_SLIP_DURATION,
		isHarmful = true,
		tone = Config.DEBUFF_COLORS.iceSlip,
		parts = BuffEmblems.PARTS.iceSlip,
	},
	{
		key = "SmokeBlindDebuff",
		attribute = Attr.Player.SmokeBlindUntil,
		duration = Config.NECRO_SMOKE_BLIND_DURATION,
		isHarmful = true,
		tone = Config.DEBUFF_COLORS.smokeBlind,
		parts = BuffEmblems.PARTS.smokeBlind,
	},
	{
		key = "DamageBuff",
		attribute = Attr.Player.DamageBuffUntil,
		duration = Config.BUFF_DAMAGE_DURATION,
		fromDrop = true,
		tone = Theme.BUFF_DAMAGE,
		icon = "attack",
	},
	{
		key = "SpeedBuff",
		attribute = Attr.Player.SpeedBuffUntil,
		duration = Config.BUFF_SPEED_DURATION,
		fromDrop = true,
		tone = Theme.BUFF_SPEED,
		icon = "dash",
	},
	{
		key = "DefenseBuff",
		attribute = Attr.Player.DefenseBuffUntil,
		duration = Config.BUFF_DEFENSE_DURATION,
		fromDrop = true,
		tone = Theme.BUFF_DEFENSE,
		icon = "block",
	},
	{
		key = "BulwarkBuff",
		attribute = Attr.Player.BulwarkUntil,
		duration = Config.BULWARK_DURATION,
		tone = Config.ABILITIES.bulwark.color,
		icon = "bulwark",
	},
	{
		key = "ProtectBuff",
		attribute = Attr.Player.ProtectBuffUntil,
		duration = Config.PROTECT_BUFF_DURATION,
		tone = Config.ABILITIES.protectField.color,
		icon = "protectField",
	},
}

-- What `count` chips and the gap over them take of a column this wide.
local function height(count: number, width: number): number
	local cell = Theme.CHIP + Theme.SPACE.S
	return math.ceil(count / math.max(math.floor((width + Theme.SPACE.S) / cell), 1)) * cell
end

-- A zone with a hook of its own: a buff that starts or ends renders this strip, and not the HUD.
local function BuffStrip(props: { timers: { any }, layoutOrder: number }): any
	local running = hooks.useAtom(BuffStore.running)
	if running == 0 then
		return nil
	end
	local chips: { [string]: any } = {}
	for index, spec in SPECS do
		if BuffStore.has(running, index) then
			local timer = props.timers[index]
			chips[spec.key] = React.createElement(Kit.Buff, {
				name = spec.key,
				layoutOrder = index,
				icon = spec.icon,
				parts = spec.parts,
				tone = spec.tone,
				isHarmful = spec.isHarmful,
				left = timer.charge,
				seconds = timer.words,
			})
		end
	end
	return React.createElement(Kit.Stack, {
		name = "Buffs",
		layoutOrder = props.layoutOrder,
		width = UDim.new(1, 0),
		isHorizontal = true,
		wraps = true,
	}, chips)
end

return {
	SPECS = SPECS,
	height = height,
	BuffStrip = BuffStrip,
}
