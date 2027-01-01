--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DebugCommands = require(Shared.features.debug.DebugCommands)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

local Theme = Kit.Theme

local function PresetsTab()
	local children: { [string]: any } = {
		Header = React.createElement(DevPrimitives.SectionHeader, {
			name = "Header",
			text = "Escenarios de Playtest en 1 Clic",
			order = 1,
		}),
	}

	for idx, presetId in ipairs(DebugCommands.PRESET_ORDER) do
		local def = DebugCommands.PRESETS[presetId]
		if def then
			children[`Preset_{presetId}`] = React.createElement(DevPrimitives.CommandCard, {
				title = def.title,
				body = def.description,
				tone = if presetId == "clean_reset" then Theme.DANGER else nil,
				order = idx + 1,
				onActivated = function()
					DevPrimitives.send("runPreset", { presetId = presetId })
				end,
			})
		end
	end

	return React.createElement(Kit.Stack, { name = "PresetsTab" }, children)
end

return PresetsTab
