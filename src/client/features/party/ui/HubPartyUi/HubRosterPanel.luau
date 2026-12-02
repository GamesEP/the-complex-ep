--!strict
--[[
	Right/Bottom Hub roster panel: scrollable list of other agents in the Hub with Join (open
	parties) and Invite actions. Pure prop-driven components.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local HubState = require(script.Parent.HubState)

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
				BackgroundColor3 = ui.VITAL,
				BorderSizePixel = 0,
				Font = ui.MONO_FONT,
				TextSize = 10,
				TextColor3 = ui.INK,
				Text = "UNIRSE",
				[React.Event.Activated] = function()
					Remotes.JoinParty:FireServer(entry.partyId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
			})
			else nil,
		InviteBtn = if props.canInvite
			then React.createElement("TextButton", {
				LayoutOrder = 2,
				Size = UDim2.fromOffset(64, 26),
				BackgroundColor3 = ui.KINETIC,
				BorderSizePixel = 0,
				Font = ui.MONO_FONT,
				TextSize = 10,
				TextColor3 = ui.INK,
				Text = "INVITAR",
				[React.Event.Activated] = function()
					Remotes.InvitePlayer:FireServer(entry.userId)
				end,
			}, {
				Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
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
		then "EN TU GRUPO"
		elseif entry.partyId == "" then "SOLO EN HUB"
		elseif entry.partyPrivacy == "open" then `ABIERTO ({targetCount}/{Config.PARTY_MAX_PLAYERS})`
		else `PRIVADO ({targetCount}/{Config.PARTY_MAX_PLAYERS})`

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = ui.STEEL,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Stroke = React.createElement(ui.Outline, { color = ui.BORDER, thickness = 1 }),
		Pad = React.createElement("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 8),
		}),
		Info = React.createElement("Frame", {
			Size = UDim2.new(1, -138, 1, 0),
			BackgroundTransparency = 1,
		}, {
			Name = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 5),
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = entry.name,
			}),
			Status = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 22),
				Size = UDim2.new(1, 0, 0, 14),
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = 10,
				TextColor3 = if sameParty then ui.VITAL elseif canJoinOpen then ui.KINETIC else ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = statusText,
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
			Size = UDim2.new(1, 0, 0, 48),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 12,
			TextColor3 = ui.MUTED,
			TextWrapped = true,
			Text = "No hay otros agentes en este Hub todavía. Puedes iniciar en solitario o crear un grupo abierto.",
		})
	end

	return React.createElement(ui.Panel, {
		name = "HubPlayersPanel",
		order = 2,
		size = UDim2.new(0, props.width, 0, 0),
		padding = 14,
		accentColor = ui.KINETIC,
		accent = "left",
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Header = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 13,
			TextColor3 = ui.KINETIC,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = `AGENTES EN EL HUB ({#props.roster}/{Config.HUB_MAX_PLAYERS})`,
		}),
		-- Active = true sinks touch/mouse scroll input instead of handing drags to the camera.
		Scroll = React.createElement("ScrollingFrame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, if props.twoColumn then (if props.compact then 240 else 280) else 190),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = true,
			ScrollBarThickness = 4,
			CanvasSize = UDim2.fromScale(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
		}, playerRows),
	})
end

return HubRosterPanel
