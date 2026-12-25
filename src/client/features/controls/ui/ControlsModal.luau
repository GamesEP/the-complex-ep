--!strict
--[[
	Desktop Control Scheme selector overlay (`plans/gdd/ui.md`, `docs/controls.md`).

	Toggleable anywhere (Hub, StartScreen, mid-Run) with `T` (never `Tab`) or the HUD/menu
	"Controles" button. Never pauses co-op runs. Writes changes via the contracted
	`SetControlSettings` remote; reads live values back from replicated Player attributes.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Remotes = require(Shared.core.Net.Remotes)
local ControlSchemes = require(Shared.features.controls.ControlSchemes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local ControlStore = require(script.Parent.Parent.stores.ControlStore)
local ControlsFocus = require(script.Parent.ControlsFocus)

local Gothic = ui.Gothic

-- Every ScreenGui here runs ZIndexBehavior.Global, so tree order does not lift content above the
-- panel: Gothic.StoneSurface paints at zIndex 1-2 and anything left at the default 1 renders
-- underneath it (an empty stone panel). Content sits above the surface, below the CornerSpikes (6).
local CONTENT_Z = 5

local CONTROL_ATTRIBUTES = {
	Attr.Player.ControlScheme,
	Attr.Player.MouseAimAssist,
	Attr.Player.MouseDashToCursor,
	Attr.Player.CursorReticle,
}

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

local function ToggleRow(props: {
	order: number,
	label: string,
	detail: string,
	value: boolean,
	onToggle: () -> (),
})
	return React.createElement("TextButton", {
		ZIndex = CONTENT_Z,
		Name = `Toggle_{props.order}`,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = ui.OBSIDIAN,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		[React.Event.Activated] = props.onToggle,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Pad = React.createElement(ui.Pad, { left = 10, right = 10, top = 5, bottom = 5 }),
		Label = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			Size = UDim2.new(1, -68, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 12,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.label,
		}),
		Detail = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.new(1, -68, 0, 14),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 10,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.detail,
		}),
		Pill = React.createElement("TextLabel", {
			ZIndex = CONTENT_Z,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(56, 22),
			BackgroundColor3 = if props.value then ui.VITAL else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 11,
			TextColor3 = if props.value then ui.INK else ui.MUTED,
			Text = if props.value then "ACTIVO" else "NO",
		}, {
			Corner = React.createElement(ui.Round, { radius = 2 }),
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
			detail = "Por defecto (NO) el Dash sigue tus teclas WASD para esquivar mientras atacas al cursor.",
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

local function KeybindSummary(props: { scheme: ControlSchemes.SchemeId, order: number })
	local rows = ControlSchemes.controlsRows(props.scheme)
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
			Size = UDim2.new(1, 0, 0, 18),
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
				Text = row.action,
			}),
			Keys = React.createElement("TextLabel", {
				ZIndex = CONTENT_Z,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0.42, 0, 1, 0),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Right,
				Text = row.keys,
			}),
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

local function ControlsModal(): any
	local player = Players.LocalPlayer
	local metrics = Scaled.useLayout()
	local isOpen = hooks.useAtom(ControlStore.open)
	local attrs = hooks.useAttributes(player, CONTROL_ATTRIBUTES)
	local closeRef = ControlsFocus.use(isOpen)

	if not isOpen then
		return nil
	end

	local settings = ControlSchemes.fromAttributes(
		attrs.ControlScheme,
		attrs.MouseAimAssist,
		attrs.MouseDashToCursor,
		attrs.CursorReticle
	)
	local panelW = math.min(if metrics.compact then 380 else 560, metrics.room.X - 2 * ui.MARGIN)
	local maxH = math.max(metrics.room.Y - (Layout.inset() + 2 * ui.MARGIN + 20), 260)

	local bodyChildren: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, schemeId: ControlSchemes.SchemeId in ControlSchemes.ORDER do
		bodyChildren[`Scheme_{schemeId}`] = React.createElement(SchemeCard, {
			def = ControlSchemes.DEFS[schemeId],
			order = idx,
			selected = settings.scheme == schemeId,
			compact = metrics.compact,
		})
	end
	if settings.scheme == "mouseAim" then
		bodyChildren.MouseOptions = React.createElement(MouseOptionsSection, {
			settings = settings,
			order = 10,
		})
	end
	bodyChildren.Summary = React.createElement(KeybindSummary, {
		scheme = settings.scheme,
		order = 20,
	})
	bodyChildren.ParityNote = React.createElement("TextLabel", {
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

	return React.createElement(Scaled.Frame, nil, {
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.42,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
			Selectable = false,
			[React.Event.Activated] = function()
				ControlStore.close()
			end,
		}),
		Panel = React.createElement("Frame", {
			Name = "ControlsPanel",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, Layout.inset() * 0.5),
			Size = UDim2.fromOffset(panelW, math.min(maxH, 540)),
			BackgroundTransparency = 1,
			Active = true,
			-- A gamepad's focus does not walk out to the menu behind.
			SelectionGroup = true,
			SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
			SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
			SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
			SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
		}, {
			Glow = React.createElement(Gothic.GlowAura, { color = ui.EMBER, transparency = 0.72, zIndex = 0 }),
			Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
			Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 2 }),
			Corners = React.createElement(Gothic.CornerSpikes, { size = 8, zIndex = 6 }),
			Inner = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				ZIndex = CONTENT_Z,
			}, {
				Pad = React.createElement(ui.Pad, { amount = 14 }),
				Header = React.createElement("Frame", {
					ZIndex = CONTENT_Z,
					Size = UDim2.new(1, 0, 0, 32),
					BackgroundTransparency = 1,
				}, {
					Title = React.createElement("TextLabel", {
						ZIndex = CONTENT_Z,
						Size = UDim2.new(1, -94, 1, 0),
						BackgroundTransparency = 1,
						Font = ui.TITLE_FONT,
						TextSize = if metrics.compact then 17 else 20,
						TextColor3 = ui.GOLD_OLD,
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Text = "ESQUEMAS DE CONTROL",
					}),
					CloseBtn = React.createElement("TextButton", {
						ZIndex = CONTENT_Z,
						Name = "CloseControls",
						ref = closeRef,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.fromScale(1, 0.5),
						Size = UDim2.fromOffset(86, 28),
						BackgroundColor3 = ui.BLOOD,
						BorderSizePixel = 0,
						Font = ui.DISPLAY_FONT,
						TextSize = 11,
						TextColor3 = ui.TEXT,
						Text = "CERRAR [T]",
						[React.Event.Activated] = function()
							SoundPlayer.play("uiClick")
							ControlStore.close()
						end,
					}, {
						Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
						Stroke = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.2 }),
					}),
				}),
				Body = React.createElement("ScrollingFrame", {
					ZIndex = CONTENT_Z,
					Position = UDim2.fromOffset(0, 40),
					Size = UDim2.new(1, 0, 1, -40),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Active = true,
					ScrollBarThickness = 4,
					CanvasSize = UDim2.fromScale(0, 0),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
				}, bodyChildren),
			}),
		}),
	})
end

local screen = {}

function screen.toggle()
	SoundPlayer.play("uiClick")
	ControlStore.toggle()
end

function screen.open()
	SoundPlayer.play("uiClick")
	ControlStore.setOpen(true)
end

function screen.start()
	-- `T` toggles the Controls overlay anywhere without ever touching `Tab` or Roblox's `Esc` menu.
	ContextActionService:BindActionAtPriority("ToggleControlsModal", function(_, state: Enum.UserInputState)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if UserInputService:GetFocusedTextBox() ~= nil then
			return Enum.ContextActionResult.Pass
		end
		SoundPlayer.play("uiClick")
		ControlStore.toggle()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 80, Enum.KeyCode.T)

	local mounted = UI.mount("ControlsModal", function()
		return React.createElement(ControlsModal, nil)
	end, { displayOrder = 95 })
	ControlsFocus.start(mounted.gui)
	return mounted
end

return screen
