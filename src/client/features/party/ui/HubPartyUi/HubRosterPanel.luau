--!strict
--[[
	Right/Bottom Hub roster panel redesigned in Dark Fantasy Gothic style (`docs/ui-design-system.md`):
	forged thorny iron border, dark slate vignette, centered faint heraldic shield watermark,
	serif cyan-silver header, and carved dark-stone agent rows. Pure prop-driven components.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local ui = require(Client.ui.theme.Widgets)

local HubState = require(script.Parent.HubState)

local Gothic = ui.Gothic

type PlayerSnapshot = HubState.PlayerSnapshot
type HubViewState = HubState.HubViewState

type RosterRowActionsProps = {
	entry: PlayerSnapshot,
	canJoinOpen: boolean,
	canInvite: boolean,
}

local function RosterRowActions(props: RosterRowActionsProps)
	local entry = props.entry
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(132, 26),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 5),
		}),
		JoinBtn = if props.canJoinOpen
			then React.createElement("TextButton", {
				LayoutOrder = 1,
				Size = UDim2.fromOffset(62, 26),
				BackgroundColor3 = Color3.fromRGB(36, 62, 42),
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = 11,
				TextColor3 = ui.TEXT,
				Text = "UNIRSE",
				ZIndex = 7,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					Remotes.JoinParty:FireServer(entry.partyId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, { color = ui.VITAL, thickness = 1.2 }),
			})
			else nil,
		InviteBtn = if props.canInvite
			then React.createElement("TextButton", {
				LayoutOrder = 2,
				Size = UDim2.fromOffset(64, 26),
				BackgroundColor3 = Color3.fromRGB(48, 36, 26),
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = 11,
				TextColor3 = ui.GOLD_OLD,
				Text = "INVITAR",
				ZIndex = 7,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					Remotes.InvitePlayer:FireServer(entry.userId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			})
			else nil,
	})
end

type HubRosterRowProps = {
	layoutOrder: number,
	entry: PlayerSnapshot,
	view: HubViewState,
}

local function HubRosterRow(props: HubRosterRowProps)
	local entry = props.entry
	local view = props.view
	local sameParty = view.inParty and entry.partyId == view.myPartyId
	local targetCount = if entry.partyId ~= "" then (view.partyCounts[entry.partyId] or 1) else 0
	local canJoinOpen = entry.partyId ~= ""
		and not sameParty
		and entry.partyPrivacy == "open"
		and not entry.partyLocked
		and targetCount < Config.PARTY_MAX_PLAYERS
		and not view.isLocked
	local canInvite = not sameParty
		and view.isLeader
		and #view.squadMembers < Config.PARTY_MAX_PLAYERS
		and not entry.partyLocked
		and not view.isLocked

	local statusText = if sameParty
		then "EN TU ESCUADRÓN"
		elseif entry.partyId == "" then "SOLO EN EL VESTÍBULO"
		elseif entry.partyPrivacy == "open" then `ABIERTO ({targetCount}/{Config.PARTY_MAX_PLAYERS})`
		else `PRIVADO ({targetCount}/{Config.PARTY_MAX_PLAYERS})`

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = ui.STONE_SLOT,
		BackgroundTransparency = 0.16,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Stroke = React.createElement(ui.Outline, {
			color = if sameParty then ui.GOLD_OLD else ui.IRON_DARK,
			thickness = 1.2,
		}),
		Pad = React.createElement(ui.Pad, { left = 10, right = 8 }),
		Info = React.createElement("Frame", {
			Size = UDim2.new(1, -138, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 6,
		}, {
			Name = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 5),
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Font = ui.TITLE_FONT,
				TextSize = 13,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = entry.name,
				ZIndex = 6,
			}),
			Status = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 23),
				Size = UDim2.new(1, 0, 0, 14),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = 10,
				TextColor3 = if sameParty then ui.GOLD_OLD elseif canJoinOpen then ui.ARCANE_CYAN else ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = statusText,
				ZIndex = 6,
			}),
		}),
		Actions = React.createElement(RosterRowActions, {
			entry = entry,
			canJoinOpen = canJoinOpen,
			canInvite = canInvite,
		}),
	})
end

export type HubRosterPanelProps = {
	width: number,
	twoColumn: boolean,
	compact: boolean,
	roster: { PlayerSnapshot },
	localUserId: number,
	view: HubViewState,
	onClose: (() -> ())?,
}

local function HubRosterPanel(props: HubRosterPanelProps)
	local playerRows: { [string]: any } = {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	}
	local otherCount = 0
	for idx, entry in ipairs(props.roster) do
		if entry.userId ~= props.localUserId then
			otherCount += 1
			playerRows[`P_{entry.userId}`] = React.createElement(HubRosterRow, {
				layoutOrder = idx,
				entry = entry,
				view = props.view,
			})
		end
	end
	if otherCount == 0 then
		playerRows.Empty = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 54),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 12,
			TextColor3 = ui.PARCHMENT,
			TextTransparency = 0.15,
			TextWrapped = true,
			Text = "No hay otros agentes en este Hub todavía. Puedes iniciar en solitario o crear un grupo abierto.",
			ZIndex = 5,
		})
	end

	local panelH = if props.twoColumn then (if props.compact then 334 else 366) else 258
	local scrollH = panelH - 64

	return React.createElement("Frame", {
		Name = "HubPlayersPanel",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(props.width, panelH),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, {
		Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.IRON_DARK, zIndex = 1 }),
		OuterIron = React.createElement(ui.Outline, { color = ui.IRON_LIGHT, thickness = 2.2, transparency = 0.25 }),
		Corners = React.createElement(Gothic.CornerSpikes, {
			size = 9,
			spiky = true,
			rivetColor = ui.IRON_LIGHT,
			zIndex = 8,
		}),
		Watermark = React.createElement(Gothic.HeraldicWatermark, { zIndex = 2 }),
		CloseButton = if props.onClose
			then React.createElement("TextButton", {
				Name = "HubCloseMenuButton",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 10),
				Size = UDim2.fromOffset(24, 24),
				BackgroundColor3 = ui.BLOOD,
				BackgroundTransparency = 0.08,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Font = ui.MONO_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				Text = "X",
				ZIndex = 10,
				[React.Event.Activated] = function()
					SoundPlayer.play("uiClick")
					if props.onClose then
						props.onClose()
					end
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = 2 }),
				Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
			})
			else nil,
		Body = React.createElement("Frame", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 4,
		}, {
			Pad = React.createElement(ui.Pad, { amount = 16 }),
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Header = React.createElement("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 22),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 16,
				TextColor3 = ui.ARCANE_CYAN,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.3,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = `AGENTES EN EL HUB ({#props.roster}/{Config.HUB_MAX_PLAYERS})`,
				ZIndex = 5,
			}),
			-- Active = true sinks touch/mouse scroll input instead of handing drags to the camera.
			Scroll = React.createElement("ScrollingFrame", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, scrollH),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Active = true,
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = ui.BRONZE,
				CanvasSize = UDim2.fromScale(0, 0),
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				ZIndex = 5,
			}, playerRows),
		}),
	})
end

return HubRosterPanel
