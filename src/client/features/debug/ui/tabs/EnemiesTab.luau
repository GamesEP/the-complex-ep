--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local DebugCommands = require(Shared.features.debug.DebugCommands)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

local Theme = Kit.Theme

local WORLD_ATTRS = {
	Attr.World.DebugAiMode,
	Attr.World.EnemiesLeft,
	Attr.World.BossName,
	Attr.World.BossHealth,
	Attr.World.BossMaxHealth,
}
local BOSS_HP_STEPS = { 0.75, 0.50, 0.25, 0.10 }

local function buildCatalogButtons(
	catalog: { DebugCommands.EnemyCatalogEntry },
	selectedIdx: number,
	onSelect: (number) -> ()
): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, entry in ipairs(catalog) do
		buttons[`Enemy_{i}`] = React.createElement(DevPrimitives.ChipButton, {
			text = entry.label,
			active = i == selectedIdx,
			tone = if entry.isBoss then Theme.DANGER else nil,
			order = i,
			onActivated = function()
				onSelect(i)
			end,
		})
	end
	return buttons
end

local function buildCountButtons(spawnCount: number, onSelect: (number) -> ()): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, n in ipairs(Config.DEBUG_SPAWN_COUNTS) do
		buttons[`Count_{n}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `x{n}`,
			active = spawnCount == n,
			order = i,
			onActivated = function()
				onSelect(n)
			end,
		})
	end
	return buttons
end

local function buildSpawnButtons(selected: DebugCommands.EnemyCatalogEntry?, spawnCount: number): { [string]: any }
	return {
		Spawn = React.createElement(DevPrimitives.ChipButton, {
			text = `Spawn {spawnCount}x {if selected then selected.label else "Enemy"}`,
			tone = Theme.VITAL,
			order = 1,
			onActivated = function()
				if selected then
					DevPrimitives.send("spawnEnemy", {
						kind = selected.kind,
						weapon = selected.weapon,
						count = spawnCount,
					})
				end
			end,
		}),
		Dummy = React.createElement(DevPrimitives.ChipButton, {
			text = "Spawn Dummy (9999 HP)",
			order = 2,
			onActivated = function()
				DevPrimitives.send("spawnDummy", {})
			end,
		}),
		KillAll = React.createElement(DevPrimitives.ChipButton, {
			text = "Kill All",
			tone = Theme.DANGER,
			order = 3,
			onActivated = function()
				DevPrimitives.send("killAllEnemies", {})
			end,
		}),
	}
end

local function buildAiModeButtons(aiMode: string): { [string]: any }
	return {
		Normal = React.createElement(DevPrimitives.ChipButton, {
			text = "Normal",
			active = aiMode == "normal",
			order = 1,
			onActivated = function()
				DevPrimitives.send("setAiMode", { mode = "normal" })
			end,
		}),
		NoAttack = React.createElement(DevPrimitives.ChipButton, {
			text = "Sin Ataques",
			active = aiMode == "noAttack",
			order = 2,
			onActivated = function()
				DevPrimitives.send("setAiMode", { mode = "noAttack" })
			end,
		}),
		Frozen = React.createElement(DevPrimitives.ChipButton, {
			text = "Congelada",
			active = aiMode == "frozen",
			order = 3,
			onActivated = function()
				DevPrimitives.send("setAiMode", { mode = "frozen" })
			end,
		}),
	}
end

local function buildSpecialButtons(): { [string]: any }
	return {
		Nearest = React.createElement(DevPrimitives.ChipButton, {
			text = "Reset CD Cercano",
			order = 1,
			onActivated = function()
				DevPrimitives.send("forceSpecial", {})
			end,
		}),
		Cone = React.createElement(DevPrimitives.ChipButton, {
			text = "Oh: Cono",
			tone = Theme.DANGER,
			order = 2,
			onActivated = function()
				DevPrimitives.send("forceSpecial", { move = "cone" })
			end,
		}),
		Leap = React.createElement(DevPrimitives.ChipButton, {
			text = "Oh: Salto",
			tone = Theme.DANGER,
			order = 3,
			onActivated = function()
				DevPrimitives.send("forceSpecial", { move = "leap" })
			end,
		}),
		Nova = React.createElement(DevPrimitives.ChipButton, {
			text = "Oh: Pulso",
			tone = Theme.DANGER,
			order = 4,
			onActivated = function()
				DevPrimitives.send("forceSpecial", { move = "nova" })
			end,
		}),
	}
end

local function buildBossHpButtons(): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, pct in ipairs(BOSS_HP_STEPS) do
		buttons[`BossHp_{i}`] = React.createElement(DevPrimitives.ChipButton, {
			text = `{math.floor(pct * 100)}%`,
			tone = Theme.DANGER,
			order = i,
			onActivated = function()
				DevPrimitives.send("setBossHpPercent", { percent = pct })
			end,
		})
	end
	return buttons
end

local function EnemiesTab(props: { world: Instance })
	local world = hooks.useAttributes(props.world, WORLD_ATTRS)
	local catalog = React.useMemo(DebugCommands.enemyCatalog, {})
	local selectedIdx, setSelectedIdx = React.useState(1)
	local spawnCount, setSpawnCount = React.useState(1)

	local aiMode = world.DebugAiMode or "normal"
	local selected = catalog[selectedIdx] or catalog[1]

	return React.createElement(Kit.Stack, { name = "EnemiesTab" }, {
		Status = React.createElement(DevPrimitives.Line, {
			name = "Status",
			text = `Activos: {world.EnemiesLeft or 0}/{Config.DEBUG_MAX_SPAWN_COUNT} · IA: {tostring(aiMode):upper()}`,
			color = Theme.DEV_ACCENT,
			layoutOrder = 1,
		}),

		CatalogHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "CatalogHeader", text = "Tipo y Variante de Arma", order = 2 }
		),
		CatalogRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "CatalogRow", order = 3 },
			buildCatalogButtons(catalog, selectedIdx, setSelectedIdx)
		),

		CountHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "CountHeader", text = "Cantidad y Spawn", order = 4 }
		),
		CountRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "CountRow", order = 5 },
			buildCountButtons(spawnCount, setSpawnCount)
		),
		SpawnRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "SpawnRow", order = 6 },
			buildSpawnButtons(selected, spawnCount)
		),

		AiHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "AiHeader", text = "Modo de IA", order = 7 }
		),
		AiRow = React.createElement(DevPrimitives.WrapRow, { name = "AiRow", order = 8 }, buildAiModeButtons(aiMode)),

		SpecialHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "SpecialHeader", text = "Forzar Especial / Boss Oh", order = 9 }
		),
		SpecialRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "SpecialRow", order = 10 },
			buildSpecialButtons()
		),

		BossHpHeader = React.createElement(DevPrimitives.SectionHeader, {
			name = "BossHpHeader",
			text = `Vida del Jefe ({math.floor(world.BossHealth or 0)}/{math.floor(world.BossMaxHealth or 0)})`,
			order = 11,
		}),
		BossHpRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "BossHpRow", order = 12 },
			buildBossHpButtons()
		),
	})
end

return EnemiesTab
