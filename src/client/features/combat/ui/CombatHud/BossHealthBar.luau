--!strict
--[[
	The boss's plate, at the bottom of the bottom-center stack. `read` decides from the World attributes
	whether there is a boss worth a bar at all.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

-- Not the middle one, which would run through the number.
local QUARTERS = { 0.25, 0.75 }

export type Boss = {
	-- Its kind, as in `Config.ENEMIES`.
	kind: string,
	health: number,
	maxHealth: number,
	phase: number,
}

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

local function BossHealthBar(props: { boss: Boss, width: number, isCompact: boolean, layoutOrder: number })
	local boss = props.boss
	local name = Text.t(`enemy.{boss.kind}.title`)
	if props.isCompact then
		-- No room for the epithet.
		name = string.split(name, " — ")[1]
	end
	local isEnraged = boss.phase >= 2

	return React.createElement(Kit.Panel, {
		name = "BossBar",
		layoutOrder = props.layoutOrder,
		width = UDim.new(0, props.width),
		tone = Theme.DANGER,
		gap = Theme.SPACE.XS,
	}, {
		Title = React.createElement(Kit.Text, {
			name = "BossName",
			layoutOrder = 1,
			role = "PANEL_TITLE",
			text = if isEnraged then Text.t("hud.boss.phase", { name = name, phase = boss.phase }) else name,
			color = if isEnraged then Theme.FOCUS else nil,
			isTruncated = true,
		}),
		Health = React.createElement(Kit.Bar, {
			name = "BossHealthBar",
			layoutOrder = 2,
			kind = "boss",
			value = boss.health / boss.maxHealth,
			tone = Theme.DANGER,
			label = `{Text.number(math.ceil(boss.health))} / {Text.number(math.ceil(boss.maxHealth))}`,
			notches = QUARTERS,
		}),
	})
end

return {
	read = read,
	BossHealthBar = BossHealthBar,
}
