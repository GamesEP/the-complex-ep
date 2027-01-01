--!strict
--[[
	The CONTROLES tab of the settings window: the desktop control scheme, its options with a mouse, and
	the keys it gives or the gamepad's buttons while there is one in use, all in one pane: beside the
	health plate there is no room for two. No hooks: the window reads the attributes and hands them down.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local Theme = Kit.Theme

-- Room for the longest line of keys: W A S D / ESPACIO.
local KEYS_WIDTH = 184

local MOUSE_OPTIONS = {
	{ field = "mouseAimAssist", text = "settings.mouse.assist" },
	{ field = "mouseDashToCursor", text = "settings.mouse.dash" },
	{ field = "cursorReticle", text = "settings.mouse.reticle" },
}

local ControlsPanel = {}

-- `attributes` is what `Player:GetAttributes()` returns, or any table keyed the same way.
function ControlsPanel.settings(attributes: { [string]: any }): ControlSchemes.Settings
	return ControlSchemes.fromAttributes(
		attributes[Attr.Player.ControlScheme],
		attributes[Attr.Player.MouseAimAssist],
		attributes[Attr.Player.MouseDashToCursor],
		attributes[Attr.Player.CursorReticle]
	)
end

local function sendSetting(patch: { [string]: any })
	Remotes.SetControlSettings:FireServer(patch)
end

local function selectScheme(id: string)
	sendSetting({ scheme = id })
end

-- The other value of a mouse option, by its field.
local function switchOption(field: string)
	local settings = ControlsPanel.settings(Players.LocalPlayer:GetAttributes())
	sendSetting({ [field] = not (settings :: any)[field] })
end

local function words(order: number, text: string): any
	return React.createElement(Kit.Text, { role = "LABEL", text = text, isFitted = true, layoutOrder = order })
end

-- The inputs of one row: those of one way together, and a bar between two ways.
local function rowInputs(row: Prompts.Row): any
	local children: { [string]: any } = {}
	if row.note then
		children.Note = words(1, row.note)
	end
	local order = 1
	for wayIndex, way in row.ways do
		if wayIndex > 1 then
			order += 1
			children[`Bar_{order}`] = words(order, "/")
		end
		for _, prompt in way do
			order += 1
			children[`Input_{order}`] = React.createElement(Kit.Glyph, { prompt = prompt, layoutOrder = order })
		end
	end
	return React.createElement(Kit.Stack, { isHorizontal = true, gap = Theme.SPACE.XS }, children)
end

local function keyList(mode: Prompts.Mode, scheme: ControlSchemes.SchemeId, order: number): any
	local rows: { [string]: any } = {}
	for index, row in Prompts.rows(mode, scheme) do
		rows[`Key_{index}`] = React.createElement(Kit.Row, {
			name = `Key_{index}`,
			title = row.label,
			trailing = rowInputs(row),
			trailingWidth = KEYS_WIDTH,
			size = UDim2.new(1, 0, 0, Theme.ROW_READ),
			layoutOrder = index,
		})
	end
	return React.createElement(Kit.Stack, { name = "Keys", layoutOrder = order }, {
		Heading = React.createElement(Kit.Section, {
			name = "KeysSection",
			title = Text.t("settings.keys.heading"),
			layoutOrder = 1,
		}),
		Rows = React.createElement(Kit.Stack, { name = "Rows", gap = Theme.SPACE.XS, layoutOrder = 2 }, rows),
	})
end

local function schemeChoices(selected: ControlSchemes.SchemeId, columns: number, order: number): any
	local options: { Kit.Tab } = {}
	for _, id: ControlSchemes.SchemeId in ControlSchemes.ORDER do
		table.insert(options, {
			id = id :: string,
			label = Text.t(`settings.scheme.{id}.title`),
			detail = Text.t(`settings.scheme.{id}.summary`),
		})
	end
	return React.createElement(Kit.Choices, {
		name = "Schemes",
		options = options,
		selected = selected :: string,
		onSelect = selectScheme,
		columns = columns,
		layoutOrder = order,
	})
end

local function addMouseOptions(children: { [string]: any }, settings: ControlSchemes.Settings, order: number)
	children.MouseSection = React.createElement(Kit.Section, {
		name = "MouseSection",
		title = Text.t("settings.mouse.heading"),
		layoutOrder = order,
	})
	for index, option in MOUSE_OPTIONS do
		local value = (settings :: any)[option.field] == true
		children[option.field] = React.createElement(Kit.ToggleRow, {
			name = option.field,
			id = option.field,
			title = Text.t(option.text),
			label = Text.t(`{option.text}.detail`),
			isOn = value,
			onActivated = switchOption,
			layoutOrder = order + index,
		})
	end
end

-- What goes in the window's body.
function ControlsPanel.children(
	settings: ControlSchemes.Settings,
	isCompact: boolean,
	mode: Prompts.Mode,
	scrollRef: any
): { [string]: any }
	local children: { [string]: any } = {
		-- These choices do nothing for the device in hand, and it says so.
		Note = if mode ~= "keyboard"
			then React.createElement(Kit.Text, {
				name = "Note",
				role = "BODY",
				text = Text.t("settings.parity"),
				color = Theme.PARCHMENT,
				size = UDim2.fromScale(1, 0),
				automaticSize = Enum.AutomaticSize.Y,
				layoutOrder = 1,
			})
			else nil,
		SchemeSection = React.createElement(Kit.Section, {
			name = "SchemeSection",
			title = Text.t("settings.section.scheme"),
			layoutOrder = 2,
		}),
		Schemes = schemeChoices(settings.scheme, if isCompact then 1 else #ControlSchemes.ORDER, 3),
	}
	if settings.scheme == "mouseAim" then
		addMouseOptions(children, settings, 10)
	end
	-- A phone's buttons are all on the screen: there are no keys to list.
	if mode ~= "touch" then
		children.Keys = keyList(mode, settings.scheme, 20)
	end
	return { Controls = React.createElement(Kit.List, { name = "ControlsPane", scrollRef = scrollRef }, children) }
end

return ControlsPanel
