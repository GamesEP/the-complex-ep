--!strict
--[[
	The CONTROLES tab of the settings window: the desktop control scheme, its options with a mouse and
	the keys it gives, or the gamepad's buttons while there is one in use. No hooks: the window reads the
	attributes and hands them down.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)
local Prompts = require(Shared.features.controls.Prompts)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local ui = require(Client.ui.theme.Widgets)

local ToggleRow = require(script.Parent.ToggleRow)

-- Over the window's stone (see ControlsModal).
local CONTENT_Z = 5

local ControlsPanel = {}

local function sendSetting(patch: { [string]: any })
	SoundPlayer.play("uiClick")
	Remotes.SetControlSettings:FireServer(patch)
end

local function SchemeCard(props: {
	def: ControlSchemes.SchemeDef,
	order: number,
	selected: boolean,
	compact: boolean,
})
	local def = props.def
	local border = if props.selected then ui.GOLD_OLD else ui.BRONZE_DARK
	local bg = if props.selected then Color3.fromRGB(34, 26, 22) else ui.OBSIDIAN
	return React.createElement("TextButton", {
		ZIndex = CONTENT_Z,
		Name = `Scheme_{def.id}`,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, if props.compact then 66 else 70),
		BackgroundColor3 = bg,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		[React.Event.Activated] = function()
			sendSetting({ scheme = def.id })
		end,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = border, thickness = if props.selected then 2 else 1.2 }),
		Pad = React.createElement(ui.Pad, { left = 12, right = 12, top = 8, bottom = 8 }),
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		TopRow = React.createElement("Frame", {
			ZIndex = CONTENT_Z,
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
		}, {
			Title = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				Size = UDim2.new(1, -135, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 13 else 15,
				TextColor3 = if props.selected then ui.GOLD_OLD else ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = if props.selected then `◆  {def.title}` else def.title,
			}),
			Badge = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(132, 18),
				BackgroundColor3 = if props.selected then ui.BLOOD else ui.STEEL,
				BorderSizePixel = 0,
				Font = ui.MONO_FONT,
				TextSize = 10,
				TextColor3 = if props.selected then ui.GOLD_OLD else ui.MUTED,
				Text = def.badge,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
			}),
		}),
		Summary = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = if props.compact then 11 else 12,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = def.summary,
		}),
	})
end

local function MouseOptionsSection(props: { settings: ControlSchemes.Settings, order: number })
	local s = props.settings
	return React.createElement("Frame", {
		ZIndex = CONTENT_Z,
		Name = "MouseOptions",
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Heading = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 11,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "OPCIONES DE APUNTADO CON RATÓN",
		}),
		Assist = React.createElement(ToggleRow, {
			order = 2,
			label = "Asistencia de cursor",
			detail = "Engancha al enemigo bajo el cursor o en su cono cercano (OFF = dirección 100% libre).",
			value = s.mouseAimAssist,
			onToggle = function()
				sendSetting({ mouseAimAssist = not s.mouseAimAssist })
			end,
		}),
		DashCursor = React.createElement(ToggleRow, {
			order = 3,
			label = "Dash hacia el cursor",
			detail = "Por defecto (NO) el Dash sigue tus teclas de movimiento para esquivar mientras atacas al cursor.",
			value = s.mouseDashToCursor,
			onToggle = function()
				sendSetting({ mouseDashToCursor = not s.mouseDashToCursor })
			end,
		}),
		Reticle = React.createElement(ToggleRow, {
			order = 4,
			label = "Indicador de mira en el suelo",
			detail = "Muestra una marca sutil en el suelo y una flecha de dirección a tus pies.",
			value = s.cursorReticle,
			onToggle = function()
				sendSetting({ cursorReticle = not s.cursorReticle })
			end,
		}),
	})
end

local function keyText(order: number, text: string)
	return React.createElement("TextLabel", {
		ZIndex = CONTENT_Z,
		LayoutOrder = order,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Font = ui.MONO_FONT,
		TextSize = 12,
		TextColor3 = ui.TEXT,
		Text = text,
	})
end

-- The inputs of one row: those of one way together, and a bar between two ways.
local function rowInputs(row: Prompts.Row): { [string]: any }
	local children: { [string]: any } = {
		List = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	if row.note then
		children.Note = keyText(1, row.note)
	end
	local order = 1
	for wayIndex, way in row.ways do
		if wayIndex > 1 then
			order += 1
			children[`Bar_{order}`] = keyText(order, "/")
		end
		for _, prompt in way do
			order += 1
			children[`Input_{order}`] = React.createElement(ui.InputGlyph, {
				layoutOrder = order,
				prompt = prompt,
				size = 18,
				zIndex = CONTENT_Z,
			})
		end
	end
	return children
end

local function KeybindSummary(props: { mode: Prompts.Mode, scheme: ControlSchemes.SchemeId, order: number })
	local rows = Prompts.rows(props.mode, props.scheme)
	local children: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Title = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			LayoutOrder = 0,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 11,
			TextColor3 = ui.GOLD_OLD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "ATAJOS ACTIVOS",
		}),
	}
	for idx, row in ipairs(rows) do
		children[`Row_{idx}`] = React.createElement("Frame", {
			ZIndex = CONTENT_Z,
			LayoutOrder = idx,
			Size = UDim2.new(1, 0, 0, 20),
			BackgroundTransparency = 1,
		}, {
			Action = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				Size = UDim2.new(0.58, 0, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = 12,
				TextColor3 = ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = row.label,
			}),
			Keys = React.createElement("Frame", {
				ZIndex = CONTENT_Z,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0.42, 0, 1, 0),
				BackgroundTransparency = 1,
			}, rowInputs(row)),
		})
	end
	return React.createElement("Frame", {
		ZIndex = CONTENT_Z,
		Name = "KeybindSummary",
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = ui.OBSIDIAN,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Pad = React.createElement(ui.Pad, { left = 10, right = 10, top = 8, bottom = 8 }),
		Rows = React.createElement("Frame", {
			ZIndex = CONTENT_Z,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, children),
	})
end

-- What goes in the window's body.
function ControlsPanel.children(
	settings: ControlSchemes.Settings,
	compact: boolean,
	mode: Prompts.Mode
): { [string]: any }
	local children: { [string]: any } = {}
	for idx, schemeId: ControlSchemes.SchemeId in ControlSchemes.ORDER do
		children[`Scheme_{schemeId}`] = React.createElement(SchemeCard, {
			def = ControlSchemes.DEFS[schemeId],
			order = idx,
			selected = settings.scheme == schemeId,
			compact = compact,
		})
	end
	if settings.scheme == "mouseAim" then
		children.MouseOptions = React.createElement(MouseOptionsSection, {
			settings = settings,
			order = 10,
		})
	end
	-- A phone's buttons are all on the screen: there is nothing to list.
	if mode ~= "touch" then
		children.Summary = React.createElement(KeybindSummary, {
			mode = mode,
			scheme = settings.scheme,
			order = 20,
		})
	end
	children.ParityNote = React.createElement("TextLabel", {
		ZIndex = CONTENT_Z,
		LayoutOrder = 30,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = ui.MONO_FONT,
		TextSize = 11,
		TextColor3 = ui.MUTED,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = "Mando y táctil mantienen apuntado por movimiento automáticamente. Santuario siempre se coloca a tus pies.",
	})
	return children
end

return ControlsPanel
