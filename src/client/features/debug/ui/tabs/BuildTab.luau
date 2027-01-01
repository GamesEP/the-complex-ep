--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

local Theme = Kit.Theme

local PLAYER_ATTRS = {
	Attr.Player.AbilitySlot1,
	Attr.Player.AbilitySlot2,
	Attr.Player.AbilitySlot3,
	Attr.Player.AbilityLevel1,
	Attr.Player.AbilityLevel2,
	Attr.Player.AbilityLevel3,
}
for _, passiveDef in ipairs(Config.PASSIVE_UPGRADES) do
	table.insert(PLAYER_ATTRS, passiveDef.attribute)
end

local DROP_KINDS = {
	{ id = "heal", label = "Curación", color = Theme.VITAL },
	{ id = "damage", label = "Daño", color = Theme.BUFF_DAMAGE },
	{ id = "speed", label = "Velocidad", color = Theme.KINETIC },
	{ id = "defense", label = "Defensa", color = Theme.GOLD_OLD },
}

local function buildSlotButtons(
	attrs: { [string]: any },
	targetSlot: number,
	onSelect: (number) -> ()
): { [string]: any }
	local buttons: { [string]: any } = {}
	for slot = 1, Config.ABILITY_SLOTS do
		local id = attrs[Attr.abilitySlot(slot)]
		local lv = attrs[Attr.abilityLevel(slot)] or 0
		local def = if type(id) == "string" and id ~= "" then Config.ABILITIES[id] else nil
		local label = if def then `S{slot}: {Text.t(`ability.{id}.name`)} Lv.{lv}` else `S{slot}: Vacío`
		buttons[`Slot_{slot}`] = React.createElement(DevPrimitives.ChipButton, {
			text = label,
			active = targetSlot == slot,
			order = slot,
			onActivated = function()
				onSelect(slot)
			end,
		})
	end
	buttons.ClearSlot = React.createElement(DevPrimitives.ChipButton, {
		text = `Limpiar S{targetSlot}`,
		tone = Theme.DANGER,
		order = Config.ABILITY_SLOTS + 1,
		onActivated = function()
			DevPrimitives.send("clearAbilitySlot", { slot = targetSlot })
		end,
	})
	return buttons
end

local function buildLevelButtons(targetLevel: number, onSelect: (number) -> ()): { [string]: any }
	local buttons: { [string]: any } = {}
	for lv = 1, Config.ABILITY_MAX_LEVEL do
		buttons[`Lv_{lv}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `Lv.{lv}`,
			active = targetLevel == lv,
			order = lv,
			onActivated = function()
				onSelect(lv)
			end,
		})
	end
	return buttons
end

local function buildAbilityButtons(attrs: { [string]: any }, targetSlot: number, targetLevel: number): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, abilityId in ipairs(Config.UPGRADE_ABILITY_ORDER) do
		local def = Config.ABILITIES[abilityId]
		local owned = attrs[Attr.abilitySlot(targetSlot)] == abilityId
		buttons[`Ab_{abilityId}`] = React.createElement(DevPrimitives.ChipButton, {
			text = Text.t(`ability.{abilityId}.name`),
			active = owned,
			tone = if def then def.color else nil,
			order = i,
			onActivated = function()
				DevPrimitives.send("setAbilitySlot", {
					slot = targetSlot,
					abilityId = abilityId,
					level = targetLevel,
				})
			end,
		})
	end
	return buttons
end

local function buildOfferButtons(): { [string]: any }
	return {
		Offer1 = React.createElement(DevPrimitives.ChipButton, {
			text = "+1 Oferta Sala",
			order = 1,
			onActivated = function()
				DevPrimitives.send("pushUpgradeOffer", { count = 1, isStarter = false })
			end,
		}),
		Offer3 = React.createElement(DevPrimitives.ChipButton, {
			text = "+3 Cola",
			order = 2,
			onActivated = function()
				DevPrimitives.send("pushUpgradeOffer", { count = 3, isStarter = false })
			end,
		}),
		Starter = React.createElement(DevPrimitives.ChipButton, {
			text = "Oferta Inicial",
			order = 3,
			onActivated = function()
				DevPrimitives.send("pushUpgradeOffer", { count = 1, isStarter = true })
			end,
		}),
		Reset = React.createElement(DevPrimitives.ChipButton, {
			text = "Reset Build",
			tone = Theme.DANGER,
			order = 4,
			onActivated = function()
				DevPrimitives.send("resetBuild", {})
			end,
		}),
	}
end

local function buildPassiveButtons(attrs: { [string]: any }): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, def in ipairs(Config.PASSIVE_UPGRADES) do
		local on = attrs[def.attribute] == true
		buttons[`Pass_{def.id}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `{Text.t(`upgrade.{def.id}.title`)}: {if on then "ON" else "OFF"}`,
			active = on,
			order = i,
			onActivated = function()
				DevPrimitives.send("setPassive", { passiveId = def.id, enabled = not on })
			end,
		})
	end
	return buttons
end

local function buildStatButtons(): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, def in ipairs(Config.STAT_UPGRADES) do
		buttons[`Stat_{def.id}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `+1 {Text.t(`upgrade.{def.id}.title`)}`,
			order = i,
			onActivated = function()
				DevPrimitives.send("addStatUpgrade", { statId = def.id, count = 1 })
			end,
		})
	end
	return buttons
end

local function buildDropButtons(action: string, prefix: string): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, item in ipairs(DROP_KINDS) do
		buttons[`{prefix}_{item.id}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `{prefix} {item.label}`,
			tone = item.color,
			order = i,
			onActivated = function()
				DevPrimitives.send(action, { kind = item.id })
			end,
		})
	end
	return buttons
end

local function BuildTab(props: { player: Player })
	local attrs = hooks.useAttributes(props.player, PLAYER_ATTRS)
	local targetSlot, setTargetSlot = React.useState(1)
	local targetLevel, setTargetLevel = React.useState(1)

	return React.createElement(Kit.Stack, { name = "BuildTab" }, {
		SlotHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "SlotHeader", text = "Hueco y Nivel Objetivo", order = 1 }
		),
		SlotRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "SlotRow", order = 2 },
			buildSlotButtons(attrs, targetSlot, setTargetSlot)
		),
		LevelRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "LevelRow", order = 3 },
			buildLevelButtons(targetLevel, setTargetLevel)
		),

		AbHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "AbHeader", text = "Equipar Habilidad en Hueco", order = 4 }
		),
		AbRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "AbRow", order = 5 },
			buildAbilityButtons(attrs, targetSlot, targetLevel)
		),

		OfferHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "OfferHeader", text = "Ofertas 1-de-3 y Cola", order = 6 }
		),
		OfferRow = React.createElement(DevPrimitives.WrapRow, { name = "OfferRow", order = 7 }, buildOfferButtons()),

		PassHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "PassHeader", text = "Pasivas de Movimiento", order = 8 }
		),
		PassRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "PassRow", order = 9 },
			buildPassiveButtons(attrs)
		),

		StatHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "StatHeader", text = "Mejoras de Estadísticas", order = 10 }
		),
		StatRow = React.createElement(DevPrimitives.WrapRow, { name = "StatRow", order = 11 }, buildStatButtons()),

		DropHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "DropHeader", text = "Spawnear Drops en el Suelo", order = 12 }
		),
		DropRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "DropRow", order = 13 },
			buildDropButtons("spawnDrop", "Drop")
		),

		BuffHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "BuffHeader", text = "Aplicar Buff Directo", order = 14 }
		),
		BuffRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "BuffRow", order = 15 },
			buildDropButtons("applyBuff", "Buff")
		),
	})
end

return BuildTab
