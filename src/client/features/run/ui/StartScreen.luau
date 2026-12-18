--!strict
--[[
	The start screen (plans/gdd/ui.md, plans/roadmap.md VS-01 / VS-13):
	Difficulty selector (Fácil, Normal, Difícil, Zona Muerta) paired with the universal Pillar 1
	loadout summary and a bold INICIAR RUN button, all contained inside one centered Gothic panel.
	Everyone starts identical with the base sword and drafts their build from 1-of-3 upgrades during the run.

	Visible only while `World.RunState == "preparing"`.
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Difficulty = require(Shared.core.Difficulty)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local SoundPlayer = require(Client.core.SoundPlayer)
local UI = require(Client.ui.Mount)
local Layout = require(Client.ui.ScreenMetrics)
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local Gothic = ui.Gothic
local CONTENT_Z = 5

type DifficultyBarProps = {
	currentId: string,
	compact: boolean,
}

local function DifficultyBar(props: DifficultyBarProps)
	local currentId = props.currentId
	local currentDef = Difficulty.get(currentId)
	local count = math.max(#Config.DIFFICULTY_ORDER, 1)
	local gap = 6
	local buttons: { [string]: any } = {
		List = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for idx, diffId in ipairs(Config.DIFFICULTY_ORDER) do
		local def = Config.DIFFICULTIES[diffId]
		if def then
			local selected = diffId == currentId
			buttons[diffId] = React.createElement("TextButton", {
				Name = `Diff_{diffId}`,
				LayoutOrder = idx,
				Size = UDim2.new(1 / count, -math.ceil(gap * (count - 1) / count), 1, 0),
				BackgroundColor3 = if selected then def.color else ui.STEEL,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 11 else 13,
				TextColor3 = if selected then ui.INK else ui.TEXT,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = def.shortName,
				ZIndex = CONTENT_Z + 1,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					Remotes.ChooseDifficulty:FireServer(diffId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
				Stroke = React.createElement(ui.Outline, {
					color = if selected then ui.TEXT else def.color,
					thickness = if selected then 2 else 1.5,
				}),
			})
		end
	end

	local summary = string.format(
		"%s  ·  Enemigos ×%.2g  ·  Daño ×%.2g  ·  Vel. ×%.2g  ·  Vida ×%.2g",
		currentDef.description,
		currentDef.countMultiplier,
		currentDef.damageMultiplier,
		currentDef.speedMultiplier,
		currentDef.healthMultiplier
	)

	return React.createElement("Frame", {
		Name = "DifficultySelector",
		LayoutOrder = 3,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.14,
		BorderSizePixel = 0,
		ZIndex = CONTENT_Z,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = currentDef.color, thickness = 1.4 }),
		Pad = React.createElement(ui.Pad, { amount = 12 }),
		List = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 8),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Title = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = ui.MUTED,
			Text = `DIFICULTAD DEL SECTOR ({Config.FLOORS_PER_RUN} PISOS · {Config.ROOMS_PER_FLOOR} SALAS/PISO)`,
			ZIndex = CONTENT_Z + 1,
		}),
		Row = React.createElement("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundTransparency = 1,
			ZIndex = CONTENT_Z + 1,
		}, buttons),
		Summary = React.createElement("TextLabel", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 11,
			TextColor3 = currentDef.color,
			TextWrapped = true,
			Text = summary,
			ZIndex = CONTENT_Z + 1,
		}),
	})
end

local function BaseLoadoutPanel()
	return React.createElement("Frame", {
		Name = "BaseLoadout",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.14,
		BorderSizePixel = 0,
		ZIndex = CONTENT_Z,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
		Pad = React.createElement(ui.Pad, { amount = 12 }),
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Title = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = ui.HAZARD,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = `EQUIPO INICIAL UNIVERSAL  //  {Config.FLOORS_PER_RUN} PISOS ({Config.ROOMS_PER_FLOOR} SALAS C/U)`,
			ZIndex = CONTENT_Z + 1,
		}),
		Stats = React.createElement("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = `Vida {Config.PLAYER_MAX_HEALTH}  ·  Velocidad {Config.MOVE_SPEED}  ·  Espada Base (Combo 3 golpes + Ataque Pesado)  ·  Dash  ·  Bloqueo / Parry`,
			ZIndex = CONTENT_Z + 1,
		}),
		Progression = React.createElement("TextLabel", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = "Sin regeneración pasiva: cúrate con drops, Santuario o mejoras de Vida. Limpia cada sala y cruza la Puerta Norte para derrotar al jefe de cada piso.",
			ZIndex = CONTENT_Z + 1,
		}),
	})
end

type StartFooterProps = {
	compact: boolean,
	showControls: boolean,
	color: Color3,
	pending: boolean,
	onActivate: () -> (),
	onOpenControls: (() -> ())?,
}

local function StartFooter(props: StartFooterProps)
	local stacked = props.compact and props.showControls
	local footerH = if stacked then 88 else 48
	local showControls = props.showControls and props.onOpenControls ~= nil

	return React.createElement("Frame", {
		Name = "StartFooter",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, footerH),
		BackgroundTransparency = 1,
		ZIndex = CONTENT_Z,
	}, {
		Layout = React.createElement("UIListLayout", {
			FillDirection = if stacked then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Controls = if showControls
			then React.createElement("TextButton", {
				Name = "StartControlsButton",
				LayoutOrder = 1,
				Size = if stacked then UDim2.new(1, 0, 0, 34) else UDim2.new(0.42, -4, 1, 0),
				BackgroundColor3 = ui.OBSIDIAN,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = ui.GOLD_OLD,
				Text = "ESQUEMA DE CONTROL  [T]",
				ZIndex = CONTENT_Z + 1,
				[React.Event.Activated] = props.onOpenControls,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
				Stroke = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			})
			else nil,
		StartButton = React.createElement("TextButton", {
			Name = "StartRunButton",
			LayoutOrder = 2,
			Size = if showControls and not stacked then UDim2.new(0.58, -4, 1, 0) else UDim2.new(1, 0, 0, 46),
			BackgroundColor3 = props.color,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Font = ui.DISPLAY_FONT,
			TextSize = 18,
			TextColor3 = ui.INK,
			Text = if props.pending then "INICIANDO..." else "INICIAR RUN",
			ZIndex = CONTENT_Z + 1,
			[React.Event.Activated] = props.onActivate,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, { color = ui.TEXT, thickness = 1.5 }),
		}),
	})
end

type StartRunScreenProps = {
	world: Instance,
	onOpenControls: (() -> ())?,
}

local function StartRunScreen(props: StartRunScreenProps): any
	local metrics = Scaled.useLayout()
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local diffAttr = hooks.useAttribute(props.world, Attr.World.Difficulty)
	local currentDifficulty = if Difficulty.isValid(diffAttr) then diffAttr else Config.DEFAULT_DIFFICULTY
	local currentDef = Difficulty.get(currentDifficulty)
	local pending, setPending = React.useState(false)

	React.useEffect(function()
		if runState ~= "preparing" then
			setPending(false)
		end
	end, { runState })

	React.useEffect(function(): (() -> ())?
		if not pending then
			return nil
		end
		local active = true
		task.delay(6, function()
			if active then
				setPending(false)
			end
		end)
		return function()
			active = false
		end
	end, { pending })

	if runState ~= nil and runState ~= "preparing" then
		return nil
	end

	local panelW = math.min(metrics.room.X - 2 * ui.MARGIN, 660)
	local maxH = math.max(metrics.room.Y - Layout.inset() - 2 * ui.MARGIN, 280)
	local panelH = math.min(maxH, if metrics.compact then 456 else 520)
	local showControls = not metrics.touch and props.onOpenControls ~= nil
	local footerH = if metrics.compact and showControls then 88 else 48
	local footerClear = footerH + 18

	local function startRun()
		if pending then
			return
		end
		setPending(true)
		SoundPlayer.play("uiClick")
		Remotes.StartRun:FireServer()
	end

	return React.createElement(Scaled.Frame, nil, {
		-- Input-sinking backdrop while the pre-run screen is open.
		Backdrop = React.createElement("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = ui.INK,
			BackgroundTransparency = 0.24,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = true,
		}),
		Panel = React.createElement("Frame", {
			Name = "StartPanel",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, math.floor(Layout.inset() * 0.5)),
			Size = UDim2.fromOffset(panelW, panelH),
			BackgroundTransparency = 1,
			Active = true,
			ZIndex = 2,
		}, {
			Glow = React.createElement(Gothic.GlowAura, { color = ui.EMBER, transparency = 0.68, zIndex = 0 }),
			Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
			Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 2 }),
			Corners = React.createElement(Gothic.CornerSpikes, { size = 9, zIndex = 8 }),
			Inner = React.createElement("Frame", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				ZIndex = CONTENT_Z,
			}, {
				Pad = React.createElement(ui.Pad, { amount = if metrics.compact then 14 else 18 }),
				Body = React.createElement("ScrollingFrame", {
					Size = UDim2.new(1, 0, 1, -footerClear),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Active = true,
					ScrollBarThickness = 4,
					ScrollBarImageColor3 = ui.BRONZE,
					CanvasSize = UDim2.fromScale(0, 0),
					AutomaticCanvasSize = Enum.AutomaticSize.Y,
					ZIndex = CONTENT_Z,
				}, {
					List = React.createElement("UIListLayout", {
						Padding = UDim.new(0, 12),
						HorizontalAlignment = Enum.HorizontalAlignment.Center,
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Heading = React.createElement("TextLabel", {
						LayoutOrder = 1,
						Size = UDim2.new(1, 0, 0, 32),
						BackgroundTransparency = 1,
						Font = ui.DISPLAY_FONT,
						TextSize = if metrics.compact then 22 else 28,
						TextColor3 = ui.GOLD_OLD,
						Text = "EL COMPLEJO  //  SECTOR 01",
						ZIndex = CONTENT_Z + 1,
					}),
					Subheading = React.createElement("TextLabel", {
						LayoutOrder = 2,
						Size = UDim2.new(1, 0, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						Font = ui.BODY_FONT,
						TextSize = 14,
						TextColor3 = ui.PARCHMENT,
						TextWrapped = true,
						Text = "Todos inician iguales con la Espada Base. Al entrar elegirás tu primera habilidad y mejorarás tu build tras cada sala.",
						ZIndex = CONTENT_Z + 1,
					}),
					Difficulty = React.createElement(DifficultyBar, {
						currentId = currentDifficulty,
						compact = metrics.compact,
					}),
					Loadout = React.createElement(BaseLoadoutPanel),
				}),
				FooterDivider = React.createElement("Frame", {
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 0, 1, -(footerH + 10)),
					Size = UDim2.new(1, 0, 0, 1),
					BackgroundColor3 = ui.BRONZE,
					BackgroundTransparency = 0.4,
					BorderSizePixel = 0,
					ZIndex = CONTENT_Z,
				}),
				Footer = React.createElement(StartFooter, {
					compact = metrics.compact,
					showControls = showControls,
					color = currentDef.color,
					pending = pending,
					onActivate = startRun,
					onOpenControls = props.onOpenControls,
				}),
			}),
		}),
	})
end

local screen = {}

function screen.start(deps: { onOpenControls: (() -> ())? }?)
	local world = workspace:WaitForChild("World")
	local onOpenControls = if deps then deps.onOpenControls else nil

	local function isStartScreenActive(): boolean
		local rs = world:GetAttribute(Attr.World.RunState)
		return rs == nil or rs == "preparing"
	end

	ContextActionService:BindActionAtPriority("StartRunConfirm", function(_, inputState: Enum.UserInputState)
		if not isStartScreenActive() then
			return Enum.ContextActionResult.Pass
		end
		if inputState == Enum.UserInputState.Begin then
			SoundPlayer.play("uiClick")
			Remotes.StartRun:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.Return, Enum.KeyCode.J, Enum.KeyCode.ButtonA)

	local function cycleDifficulty(delta: number)
		local order = Config.DIFFICULTY_ORDER
		if #order == 0 then
			return
		end
		local current = world:GetAttribute(Attr.World.Difficulty)
		local idx = table.find(order, current) or table.find(order, Config.DEFAULT_DIFFICULTY) or 1
		local nextIdx = ((idx - 1 + delta) % #order) + 1
		SoundPlayer.play("uiClick")
		Remotes.ChooseDifficulty:FireServer(order[nextIdx])
	end

	ContextActionService:BindActionAtPriority("StartRunDiffPrev", function(_, inputState: Enum.UserInputState)
		if not isStartScreenActive() then
			return Enum.ContextActionResult.Pass
		end
		if inputState == Enum.UserInputState.Begin then
			cycleDifficulty(-1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.DPadLeft, Enum.KeyCode.Left)

	ContextActionService:BindActionAtPriority("StartRunDiffNext", function(_, inputState: Enum.UserInputState)
		if not isStartScreenActive() then
			return Enum.ContextActionResult.Pass
		end
		if inputState == Enum.UserInputState.Begin then
			cycleDifficulty(1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 60, Enum.KeyCode.DPadRight, Enum.KeyCode.Right)

	-- Above every other screen while open.
	return UI.mount("StartScreen", function()
		return React.createElement(StartRunScreen, { world = world, onOpenControls = onOpenControls })
	end, { displayOrder = 50 })
end

return screen
