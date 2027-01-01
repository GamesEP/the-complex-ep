--!strict
--[[
	Rolling combat-math & debug event log overlay, the last of the column.
	Reads the immutable `DebugStore.combatLog` atom populated by `Remotes.DebugEvent`.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DebugStore = require(script.Parent.Parent.stores.DebugStore)
local DevLayout = require(script.Parent.DevLayout)
local DevPrimitives = require(script.Parent.DevPrimitives)

local Theme = Kit.Theme
local GAP = Theme.SPACE.XXS

local KIND_COLORS: { [string]: Color3 } = {
	hit = Theme.VITAL,
	hurt = Theme.DANGER,
	parry = Theme.FOCUS,
	warn = Theme.EMBER,
}

local function clearWidth(metrics: any): number
	return 2 * DevLayout.hit(metrics)
end

-- `visible`: how many lines there is room for (`DevLayout.logLines`).
local function CombatLogPanel(props: { visible: number })
	local metrics = Scaled.useLayout()
	local entries = hooks.useAtom(DebugStore.combatLog)
	local hit = DevLayout.hit(metrics)
	local gap = Theme.SPACE.S

	local first = math.max(1, #entries - props.visible + 1)
	local lines: { [string]: any } = {}
	if #entries == 0 then
		lines.Empty = React.createElement(DevPrimitives.Line, {
			name = "Empty",
			text = "(Sin eventos de combate aún)",
			color = Theme.DEV_MUTED,
		})
	end
	for index = first, #entries do
		local entry = entries[index]
		lines[`Line_{entry.seq}_{index}`] = React.createElement(DevPrimitives.Line, {
			name = `Line_{index - first + 1}`,
			text = `[{entry.tag}] {entry.text}`,
			color = KIND_COLORS[entry.kind],
			layoutOrder = index,
		})
	end
	local count = math.max(#entries - first + 1, 1)
	local height = count * Kit.textLine("LABEL", metrics) + (count - 1) * GAP

	return React.createElement(DevPrimitives.Panel, {
		name = "CombatLogPanel",
		size = UDim2.new(1, 0, 0, 3 * gap + hit + height),
		isOverlay = true,
		layoutOrder = 3,
	}, {
		Top = React.createElement(DevPrimitives.OverlayTop, {
			height = hit,
			actionsWidth = clearWidth(metrics) + gap + hit,
			gap = 0,
			actions = {
				ClearBtn = React.createElement(DevPrimitives.ChipButton, {
					name = "ClearBtn",
					text = "Limpiar",
					size = UDim2.fromOffset(clearWidth(metrics), hit),
					order = 2,
					onActivated = DebugStore.clearLog,
				}),
				LogClose = React.createElement(DevPrimitives.CloseButton, {
					name = "LogClose",
					order = 3,
					onActivated = function()
						DebugStore.setOverlay("combatLog", false)
					end,
				}),
			},
		}, {
			Title = React.createElement(DevPrimitives.Line, {
				name = "LogTitle",
				text = "COMBAT MATH LOG",
				color = Theme.DEV_ACCENT,
				size = UDim2.fromScale(1, 1),
			}),
		}),
		Lines = React.createElement(Kit.Stack, {
			name = "Lines",
			size = UDim2.new(1, 0, 0, height),
			gap = GAP,
			layoutOrder = 2,
		}, lines),
	})
end

return CombatLogPanel
