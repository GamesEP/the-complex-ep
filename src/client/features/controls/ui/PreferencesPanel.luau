--!strict
--[[
	The AUDIO and GRÁFICOS tabs of the settings window. No hooks: the window holds the values, as a
	binding for the sliders and as state for the switches.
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

type Tab = "audio" | "graphics"
type SliderSpec = { field: string, label: string }
type SwitchSpec = { field: string, label: string, detail: string }
-- Only the on/off fields of `Preferences.Values`, which are what a render needs.
export type Switches = { [string]: boolean }

local SLIDERS: { [Tab]: { SliderSpec } } = {
	audio = {
		{ field = "musicVolume", label = "MÚSICA" },
		{ field = "sfxVolume", label = "EFECTOS" },
	},
	graphics = {
		{ field = "screenShake", label = "TEMBLOR DE CÁMARA" },
	},
}

local SWITCHES: { [Tab]: { SwitchSpec } } = {
	audio = {},
	graphics = {
		{
			field = "sceneShadows",
			label = "SOMBRAS DEL ESCENARIO",
			detail = "Sin ellas va más fluido y el suelo se ve más claro.",
		},
		{
			field = "enemyShadows",
			label = "SOMBRAS DE ENEMIGOS",
			detail = "Sin ellas va algo más fluido con muchos enemigos.",
		},
		{
			field = "reducedGround",
			label = "ZONAS DE SUELO LIGERAS",
			detail = "Charcos y sellos sin halo, humo ni luz. Su borde no cambia.",
		},
		{
			field = "reducedVfx",
			label = "EFECTOS LIGEROS",
			detail = "Menos chispas y luces. Los avisos de peligro no cambian.",
		},
	},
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

-- The switches in `values`, or `previous` itself when none moved: a drag calls this on every step, and
-- React skips the render of a state that is the same table.
function PreferencesPanel.switches(values: Preferences.Values, previous: Switches?): Switches
	local switches: Switches = {}
	local same = previous ~= nil
	for _, specs in pairs(SWITCHES) do
		for _, spec in ipairs(specs) do
			local value = (values :: any)[spec.field] == true
			switches[spec.field] = value
			same = same and previous ~= nil and previous[spec.field] == value
		end
	end
	return if same and previous then previous else switches
end

local function slider(spec: SliderSpec, order: number, values: any, touch: boolean): any
	local field = spec.field
	return React.createElement(Slider, {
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

-- What goes in the window's body. `values` is a binding of `Preferences.Values`.
function PreferencesPanel.children(tab: Tab, values: any, switches: Switches, touch: boolean): { [string]: any }
	local children: { [string]: any } = {}
	local sliders = SLIDERS[tab]
	for order, spec in ipairs(sliders) do
		children[spec.field] = slider(spec, order, values, touch)
	end
	for index, spec in ipairs(SWITCHES[tab]) do
		local field = spec.field
		local value = switches[field]
		children[field] = React.createElement(ToggleRow, {
			order = #sliders + index,
			label = spec.label,
			detail = spec.detail,
			value = value,
			onToggle = function()
				SoundPlayer.play("uiClick")
				PreferencesApplier.preview({ [field] = not value })
				PreferencesApplier.commit()
			end,
		})
	end
	return children
end

return PreferencesPanel
