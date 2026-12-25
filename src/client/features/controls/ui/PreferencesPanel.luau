--!strict
--[[
	The SONIDO Y PANTALLA tab of the settings window. No hooks: the window holds the values, as a
	binding for the sliders and as state for the switch.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Preferences = require(Shared.features.controls.Preferences)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Slider = require(Client.ui.theme.Slider)

local PreferencesApplier = require(script.Parent.Parent.PreferencesApplier)
local ToggleRow = require(script.Parent.ToggleRow)

-- Over the window's stone (see ControlsModal).
local CONTENT_Z = 5
local TRACK_HEIGHT = 32
local TRACK_HEIGHT_TOUCH = 44

local SLIDERS = {
	{ field = "musicVolume", label = "MÚSICA" },
	{ field = "sfxVolume", label = "EFECTOS" },
	{ field = "screenShake", label = "TEMBLOR DE CÁMARA" },
}

local PreferencesPanel = {}

local function shown(field: string): number
	return (PreferencesApplier.shown() :: any)[field]
end

-- Only when it lands on another step, so a drag does not apply the same value every frame.
local function preview(field: string, value: number)
	local stepped = Preferences.step(value)
	if stepped ~= shown(field) then
		PreferencesApplier.preview({ [field] = stepped })
	end
end

-- What goes in the window's body. `values` is a binding of `Preferences.Values`.
function PreferencesPanel.children(values: any, reducedVfx: boolean, touch: boolean): { [string]: any }
	local children: { [string]: any } = {}
	for order, spec in ipairs(SLIDERS) do
		local field = spec.field
		children[field] = React.createElement(Slider, {
			name = field,
			order = order,
			zIndex = CONTENT_Z,
			label = spec.label,
			value = values:map(function(current: any): number
				return current[field]
			end),
			trackHeight = if touch then TRACK_HEIGHT_TOUCH else TRACK_HEIGHT,
			onChange = function(fraction: number)
				preview(field, fraction)
			end,
			onCommit = function()
				SoundPlayer.play("uiClick")
				PreferencesApplier.commit()
			end,
			onNudge = function(direction: number)
				preview(field, shown(field) + direction * Config.PREFERENCE_STEP)
				SoundPlayer.play("uiClick")
				PreferencesApplier.commit(Config.PREFERENCE_SEND_DELAY)
			end,
		})
	end
	children.ReducedVfx = React.createElement(ToggleRow, {
		order = #SLIDERS + 1,
		label = "EFECTOS LIGEROS",
		detail = "Menos chispas y luces. Los avisos de peligro no cambian.",
		value = reducedVfx,
		onToggle = function()
			SoundPlayer.play("uiClick")
			PreferencesApplier.preview({ reducedVfx = not reducedVfx })
			PreferencesApplier.commit()
		end,
	})
	return children
end

return PreferencesPanel
