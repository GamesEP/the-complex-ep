--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

local Theme = Kit.Theme

local PLAYER_ATTRS = {
	Attr.Player.Health,
	Attr.Player.MaxHealth,
	Attr.Player.UpgradeDamageMult,
	Attr.Player.UpgradeSpeedMult,
	Attr.Player.UpgradeCooldownMult,
	Attr.Player.DebugGodMode,
	Attr.Player.DebugNoCooldowns,
	Attr.Player.DebugDamageMult,
}

local function buildToggleButtons(god: boolean, noCd: boolean): { [string]: any }
	return {
		God = React.createElement(DevPrimitives.ChipButton, {
			text = if god then "God Mode: ON" else "God Mode: OFF",
			active = god,
			order = 1,
			onActivated = function()
				DevPrimitives.send("setGodMode", { enabled = not god })
			end,
		}),
		NoCd = React.createElement(DevPrimitives.ChipButton, {
			text = if noCd then "No Cooldowns: ON" else "No Cooldowns: OFF",
			active = noCd,
			order = 2,
			onActivated = function()
				DevPrimitives.send("setNoCooldowns", { enabled = not noCd })
			end,
		}),
	}
end

local function buildDamageMultButtons(dmgMult: number): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, mult in ipairs(Config.DEBUG_DAMAGE_MULTS) do
		buttons[`Mult_{mult}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `{mult}x`,
			active = dmgMult == mult,
			order = i,
			onActivated = function()
				DevPrimitives.send("setDamageMult", { mult = mult })
			end,
		})
	end
	return buttons
end

local function buildHealthButtons(): { [string]: any }
	return {
		FullHeal = React.createElement(DevPrimitives.ChipButton, {
			text = "Curar 100%",
			tone = Theme.VITAL,
			order = 1,
			onActivated = function()
				DevPrimitives.send("adjustHealth", { mode = "full" })
			end,
		}),
		SelfDmg = React.createElement(DevPrimitives.ChipButton, {
			text = "-25 HP",
			tone = Theme.EMBER,
			order = 2,
			onActivated = function()
				DevPrimitives.send("adjustHealth", { mode = "damage", amount = 25 })
			end,
		}),
		Set1 = React.createElement(DevPrimitives.ChipButton, {
			text = "Fijar 1 HP",
			tone = Theme.DANGER,
			order = 3,
			onActivated = function()
				DevPrimitives.send("adjustHealth", { mode = "set1" })
			end,
		}),
	}
end

local function CheatsTab(props: { player: Player })
	local attrs = hooks.useAttributes(props.player, PLAYER_ATTRS)
	local god = attrs.DebugGodMode == true
	local noCd = attrs.DebugNoCooldowns == true
	local dmgMult = attrs.DebugDamageMult or 1

	local hp = math.floor(attrs.Health or 0)
	local maxHp = math.floor(attrs.MaxHealth or Config.PLAYER_MAX_HEALTH)
	local upgDmg = attrs.UpgradeDamageMult or 1
	local upgSpd = attrs.UpgradeSpeedMult or 1
	local upgCdr = attrs.UpgradeCooldownMult or 1

	return React.createElement(Kit.Stack, { name = "CheatsTab" }, {
		Readout = React.createElement(DevPrimitives.Line, {
			name = "Readout",
			text = string.format(
				"HP %d/%d · Dmg %.2fx · Spd %.2fx · CDR %.2fx",
				hp,
				maxHp,
				upgDmg * dmgMult,
				upgSpd,
				upgCdr
			),
			color = Theme.DEV_ACCENT,
			layoutOrder = 1,
		}),

		TogglesHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "TogglesHeader", text = "Toggles de Combate", order = 2 }
		),
		TogglesRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "TogglesRow", order = 3 },
			buildToggleButtons(god, noCd)
		),

		DmgHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "DmgHeader", text = "Multiplicador de Daño", order = 4 }
		),
		DmgRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "DmgRow", order = 5 },
			buildDamageMultButtons(dmgMult)
		),

		HpHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "HpHeader", text = "Vida (ignora God Mode al autodañarse)", order = 6 }
		),
		HpRow = React.createElement(DevPrimitives.WrapRow, { name = "HpRow", order = 7 }, buildHealthButtons()),
	})
end

return CheatsTab
