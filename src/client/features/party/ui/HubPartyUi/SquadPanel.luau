--!strict
--[[
	Left/Top Hub squad panel: roster slots (1-4), privacy toggle, leave/kick controls,
	difficulty selector, and the Start Run launch button. Pure prop-driven components.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local HubState = require(script.Parent.HubState)

type PlayerSnapshot = HubState.PlayerSnapshot
type HubViewState = HubState.HubViewState

type DifficultySelectorProps = {
	layoutOrder: number,
	panelWidth: number,
	selectedDifficulty: string,
	isLeader: boolean,
	isLocked: boolean,
	compact: boolean,
}

local function DifficultySelector(props: DifficultySelectorProps)
	local buttons: { [string]: any } = {
		List = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local diffBtnW = math.floor((props.panelWidth - 44) / math.max(#Config.DIFFICULTY_ORDER, 1))
	local diffBtnH = if props.compact then 38 else 36
	for idx, diffId in ipairs(Config.DIFFICULTY_ORDER) do
		local d = Config.DIFFICULTIES[diffId]
		if d then
			local selected = diffId == props.selectedDifficulty
			buttons[diffId] = React.createElement("TextButton", {
				LayoutOrder = idx,
				Size = UDim2.fromOffset(diffBtnW, diffBtnH),
				BackgroundColor3 = if selected then d.color else ui.STEEL,
				BackgroundTransparency = if not props.isLeader and not selected then 0.45 else 0,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 11 else 12,
				TextColor3 = if selected then ui.INK else ui.TEXT,
				Text = d.shortName,
				[React.Event.Activated] = function()
					if props.isLeader and not props.isLocked then
						Remotes.ChooseDifficulty:FireServer(diffId)
					end
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
				Stroke = React.createElement(ui.Outline, {
					color = if selected then ui.TEXT else d.color,
					thickness = if selected then 2 else 1,
				}),
			})
		end
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, diffBtnH + 2),
		BackgroundTransparency = 1,
	}, buttons)
end

type SquadSlotListProps = {
	layoutOrder: number,
	squadMembers: { PlayerSnapshot },
	localUserId: number,
	inParty: boolean,
	isLeader: boolean,
	isLocked: boolean,
	compact: boolean,
}

local function SquadSlotList(props: SquadSlotListProps)
	local rowH = if props.compact then 28 else 32
	local slots: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, if props.compact then 4 else 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	for slotIdx = 1, Config.PARTY_MAX_PLAYERS do
		local member = props.squadMembers[slotIdx]
		local canKick = props.inParty
			and props.isLeader
			and not props.isLocked
			and member ~= nil
			and member.userId ~= props.localUserId
		slots[`Slot{slotIdx}`] = React.createElement("Frame", {
			LayoutOrder = slotIdx,
			Size = UDim2.new(1, 0, 0, rowH),
			BackgroundColor3 = if member then ui.STEEL else ui.INK,
			BackgroundTransparency = if member then 0.2 else 0.55,
			BorderSizePixel = 0,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, {
				color = if member and member.partyRole == "leader" then ui.HAZARD else ui.BORDER,
				thickness = 1,
			}),
			Pad = React.createElement("UIPadding", {
				PaddingLeft = UDim.new(0, 10),
				PaddingRight = UDim.new(0, 8),
			}),
			NameLabel = React.createElement("TextLabel", {
				Size = UDim2.new(1, -90, 1, 0),
				BackgroundTransparency = 1,
				Font = if member then ui.DISPLAY_FONT else ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = if member then ui.TEXT else ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = if member
					then (if member.userId == props.localUserId then `{member.name} (TÚ)` else member.name)
					else `RANURA 0{slotIdx}  ·  LIBRE`,
			}),
			RoleBadge = if member and not canKick
				then React.createElement("TextLabel", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(82, 20),
					BackgroundTransparency = 1,
					Font = ui.MONO_FONT,
					TextSize = 10,
					TextColor3 = if member.partyRole == "leader" or not props.inParty then ui.HAZARD else ui.KINETIC,
					TextXAlignment = Enum.TextXAlignment.Right,
					Text = if not props.inParty
						then "SOLO"
						elseif member.partyRole == "leader" then "LÍDER"
						else "MIEMBRO",
				})
				else nil,
			KickBtn = if canKick and member
				then React.createElement("TextButton", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 0),
					Size = UDim2.fromOffset(74, 22),
					BackgroundColor3 = ui.STRIKE,
					BorderSizePixel = 0,
					Font = ui.MONO_FONT,
					TextSize = 10,
					TextColor3 = ui.INK,
					Text = "EXPULSAR",
					[React.Event.Activated] = function()
						Remotes.KickMember:FireServer(member.userId)
					end,
				}, {
					Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
				})
				else nil,
		})
	end

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, slots)
end

type SquadHeaderRowProps = {
	layoutOrder: number,
	buttonHeight: number,
	view: HubViewState,
}

local function SquadHeaderRow(props: SquadHeaderRowProps)
	local view = props.view
	local headerBtnH = props.buttonHeight

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, headerBtnH),
		BackgroundTransparency = 1,
	}, {
		Title = React.createElement("TextLabel", {
			Size = UDim2.new(0.55, 0, 1, 0),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 14,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = if view.inParty
				then `ESCUADRÓN ({#view.squadMembers}/{Config.PARTY_MAX_PLAYERS})`
				else "DESPLIEGUE EN SOLITARIO",
		}),
		Controls = React.createElement("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0.45, 0, 1, 0),
			BackgroundTransparency = 1,
		}, {
			Row = React.createElement("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				Padding = UDim.new(0, 6),
			}),
			PrivacyBtn = if not view.inParty
				then React.createElement("TextButton", {
					LayoutOrder = 1,
					Size = UDim2.fromOffset(118, headerBtnH),
					BackgroundColor3 = ui.KINETIC,
					BorderSizePixel = 0,
					Font = ui.MONO_FONT,
					TextSize = 11,
					TextColor3 = ui.INK,
					Text = "CREAR GRUPO",
					[React.Event.Activated] = function()
						if not view.isLocked then
							Remotes.CreateParty:FireServer("open")
						end
					end,
				}, { Corner = React.createElement(ui.Round, { radius = ui.CORNER }) })
				elseif view.isLeader then React.createElement("TextButton", {
					LayoutOrder = 1,
					Size = UDim2.fromOffset(98, headerBtnH),
					BackgroundColor3 = if view.myPrivacy == "open" then ui.VITAL else ui.HAZARD,
					BorderSizePixel = 0,
					Font = ui.MONO_FONT,
					TextSize = 11,
					TextColor3 = ui.INK,
					Text = if view.myPrivacy == "open" then "ABIERTO" else "PRIVADO",
					[React.Event.Activated] = function()
						if not view.isLocked then
							Remotes.SetPartyPrivacy:FireServer(if view.myPrivacy == "open" then "private" else "open")
						end
					end,
				}, { Corner = React.createElement(ui.Round, { radius = ui.CORNER }) })
				else nil,
			LeaveBtn = if view.inParty
				then React.createElement("TextButton", {
					LayoutOrder = 2,
					Size = UDim2.fromOffset(74, headerBtnH),
					BackgroundColor3 = ui.STEEL,
					BorderSizePixel = 0,
					Font = ui.MONO_FONT,
					TextSize = 11,
					TextColor3 = ui.STRIKE,
					Text = "SALIR",
					[React.Event.Activated] = function()
						if not view.isLocked then
							Remotes.LeaveParty:FireServer()
						end
					end,
				}, {
					Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
					Stroke = React.createElement(ui.Outline, { color = ui.STRIKE, thickness = 1 }),
				})
				else nil,
		}),
	})
end

export type SquadPanelProps = {
	width: number,
	compact: boolean,
	localUserId: number,
	view: HubViewState,
}

local function SquadPanel(props: SquadPanelProps)
	local view = props.view
	local diffDef = Difficulty.get(view.myDifficulty)

	return React.createElement(ui.Panel, {
		name = "SquadPanel",
		order = 1,
		size = UDim2.new(0, props.width, 0, 0),
		padding = if props.compact then 11 else 14,
		accentColor = diffDef.color,
		accent = "left",
		strokeColor = diffDef.color,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, if props.compact then 7 else 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		HeaderRow = React.createElement(SquadHeaderRow, {
			layoutOrder = 1,
			buttonHeight = if props.compact then 32 else 28,
			view = view,
		}),
		SquadList = React.createElement(SquadSlotList, {
			layoutOrder = 2,
			squadMembers = view.squadMembers,
			localUserId = props.localUserId,
			inParty = view.inParty,
			isLeader = view.isLeader,
			isLocked = view.isLocked,
			compact = props.compact,
		}),
		DiffHeader = React.createElement("TextLabel", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 14),
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 11,
			TextColor3 = ui.MUTED,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = `DIFICULTAD  ·  {Config.FLOORS_PER_RUN} PLANTAS ({Config.FLOORS_PER_RUN * Config.ROOMS_PER_FLOOR} SALAS)`,
		}),
		DiffRow = React.createElement(DifficultySelector, {
			layoutOrder = 4,
			panelWidth = props.width,
			selectedDifficulty = view.myDifficulty,
			isLeader = view.isLeader,
			isLocked = view.isLocked,
			compact = props.compact,
		}),
		DiffDesc = React.createElement("TextLabel", {
			LayoutOrder = 5,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 11,
			TextColor3 = diffDef.color,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
			Text = string.format(
				"%s  ·  Enemigos ×%.2g  ·  Daño ×%.2g  ·  Vida ×%.2g",
				diffDef.description,
				diffDef.countMultiplier,
				diffDef.damageMultiplier,
				diffDef.healthMultiplier
			),
		}),
		LaunchButton = React.createElement("TextButton", {
			Name = "HubStartRunButton",
			LayoutOrder = 6,
			Size = UDim2.new(1, 0, 0, 46),
			BackgroundColor3 = if view.isLeader then diffDef.color else ui.STEEL,
			BorderSizePixel = 0,
			Font = ui.DISPLAY_FONT,
			TextSize = 16,
			TextColor3 = if view.isLeader then ui.INK else ui.MUTED,
			Text = if view.isLocked
				then "DESPLEGANDO ESCUADRÓN..."
				elseif not view.isLeader then "ESPERANDO AL LÍDER..."
				elseif view.inParty then `INICIAR RUN ({#view.squadMembers} JUG.)`
				else "INICIAR RUN EN SOLITARIO",
			[React.Event.Activated] = function()
				if view.isLeader and not view.isLocked then
					PartyStore.setLaunching(true)
					Remotes.StartRun:FireServer()
				end
			end,
		}, {
			Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			Stroke = React.createElement(ui.Outline, { color = ui.TEXT, thickness = 1.5 }),
		}),
	})
end

return SquadPanel
