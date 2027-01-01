--!strict
--[[
	The AUDIO and GRÁFICOS tabs of the settings window. No hooks: the window holds the values, as a
	binding for the sliders and as state for the switches.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)
local Preferences = require(Shared.features.controls.Preferences)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Kit = require(Client.ui.kit)

local PreferencesApplier = require(script.Parent.Parent.PreferencesApplier)

type Tab = "audio" | "graphics"
-- A field's text is `settings.pref.<field>`, with a `.detail` for a switch.
type Group = { section: string, name: string, sliders: { string }, switches: { string } }
-- Only the on/off fields of `Preferences.Values`, which are what a render needs.
export type Switches = { [string]: boolean }

local PANES: { [Tab]: string } = { audio = "AudioPane", graphics = "GraphicsPane" }

local GROUPS: { [Tab]: { Group } } = {
	audio = {
		{ section = "volume", name = "VolumeSection", sliders = { "musicVolume", "sfxVolume" }, switches = {} },
	},
	graphics = {
		{ section = "camera", name = "CameraSection", sliders = { "screenShake" }, switches = {} },
		{
			section = "performance",
			name = "PerformanceSection",
			sliders = {},
			switches = { "sceneShadows", "enemyShadows", "reducedGround", "reducedVfx" },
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
	for _, groups in GROUPS do
		for _, group in groups do
			for _, field in group.switches do
				local value = (values :: any)[field] == true
				switches[field] = value
				same = same and previous ~= nil and previous[field] == value
			end
		end
	end
	return if same and previous then previous else switches
end

local function toggle(field: string)
	PreferencesApplier.preview({ [field] = not shown(field) })
	PreferencesApplier.commit()
end

local function slider(field: string, order: number, values: any): any
	return React.createElement(Kit.Slider, {
		name = field,
		layoutOrder = order,
		label = Text.t(`settings.pref.{field}`),
		value = values:map(function(current: any): number
			return current[field]
		end),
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
function PreferencesPanel.children(tab: Tab, values: any, switches: Switches, scrollRef: any): { [string]: any }
	local children: { [string]: any } = {}
	local order = 0
	local function add(name: string, make: (order: number) -> any)
		order += 1
		children[name] = make(order)
	end
	for _, group in GROUPS[tab] do
		add(group.name, function(at: number)
			return React.createElement(Kit.Section, {
				name = group.name,
				title = Text.t(`settings.section.{group.section}`),
				layoutOrder = at,
			})
		end)
		for _, field in group.sliders do
			add(field, function(at: number)
				return slider(field, at, values)
			end)
		end
		for _, field in group.switches do
			add(field, function(at: number)
				return React.createElement(Kit.ToggleRow, {
					name = field,
					id = field,
					title = Text.t(`settings.pref.{field}`),
					label = Text.t(`settings.pref.{field}.detail`),
					isOn = switches[field],
					onActivated = toggle,
					layoutOrder = at,
				})
			end)
		end
	end
	-- Keyed by its tab, so each one has a scroll of its own that starts at the top.
	return { [PANES[tab]] = React.createElement(Kit.List, { name = PANES[tab], scrollRef = scrollRef }, children) }
end

return PreferencesPanel
