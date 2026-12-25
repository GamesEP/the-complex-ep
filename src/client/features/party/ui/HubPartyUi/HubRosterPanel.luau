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
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local SoundPlayer = require(Client.core.SoundPlayer)
local Scaled = require(Client.ui.DesignScale)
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
	local labelSize = Scaled.useLabelSize()
	local buttonSize = UDim2.fromOffset(74, if Scaled.useLayout().touch then 40 else 26)
	local entry = props.entry
	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0, 153, 1, 0),
		BackgroundTransparency = 1,
		ZIndex = 6,
	}, {
		Row = React.createElement("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
		}),
		JoinBtn = if props.canJoinOpen
			then React.createElement("TextButton", {
				LayoutOrder = 1,
				Size = buttonSize,
				BackgroundColor3 = Color3.fromRGB(36, 62, 42),
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = labelSize,
				TextColor3 = ui.TEXT,
				Text = Text.t("hub.roster.join"),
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
				Size = buttonSize,
				BackgroundColor3 = Color3.fromRGB(48, 36, 26),
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = labelSize,
				TextColor3 = ui.GOLD_OLD,
				Text = Text.t("hub.roster.invite"),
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
	local labelSize = Scaled.useLabelSize()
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
		then Text.t("hub.roster.yours")
		elseif entry.partyId == "" then Text.t("hub.roster.solo")
		elseif entry.partyPrivacy == "open" then Text.t(
			"hub.roster.open",
			{ n = targetCount, max = Config.PARTY_MAX_PLAYERS }
		)
		else Text.t("hub.roster.private", { n = targetCount, max = Config.PARTY_MAX_PLAYERS })

	return React.createElement("Frame", {
		LayoutOrder = props.layoutOrder,
		Size = UDim2.new(1, 0, 0, 48),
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
			Size = UDim2.new(1, -159, 1, 0),
			BackgroundTransparency = 1,
			ZIndex = 6,
		}, {
			Name = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 5),
				Size = UDim2.new(1, 0, 0, 16),
				BackgroundTransparency = 1,
				Font = ui.TITLE_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = entry.name,
				ZIndex = 6,
			}),
			Status = React.createElement("TextLabel", {
				Position = UDim2.fromOffset(0, 23),
				Size = UDim2.new(1, 0, 0, 17),
				BackgroundTransparency = 1,
				Font = ui.BODY_FONT,
				TextSize = labelSize,
				TextColor3 = if sameParty then ui.GOLD_OLD elseif canJoinOpen then ui.ARCANE_CYAN else ui.MUTED,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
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
			Size = UDim2.new(1, 0, 0, 70),
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = 14,
			TextColor3 = ui.PARCHMENT,
			TextTransparency = 0.15,
			TextWrapped = true,
			Text = Text.t("hub.roster.empty"),
			ZIndex = 5,
		})
	end

	local pad = if props.compact then 12 else 14

	return React.createElement("Frame", {
		Name = "HubPlayersPanel",
		LayoutOrder = 2,
		Size = UDim2.new(0, props.width, 1, 0),
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 3,
	}, {
		Corner = React.createElement(ui.Round, { radius = ui.CORNER }),
		Edge = React.createElement(ui.Outline, { color = ui.IRON_DARK, thickness = 1.4 }),
		Watermark = React.createElement(Gothic.HeraldicWatermark, { zIndex = 4 }),
		Body = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 4,
		}, {
			Pad = React.createElement(ui.Pad, { amount = pad }),
			Header = React.createElement("TextLabel", {
				Size = UDim2.new(1, 0, 0, 22),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = 15,
				TextColor3 = ui.ARCANE_CYAN,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.3,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = Text.t("hub.roster.title", { n = #props.roster, max = Config.HUB_MAX_PLAYERS }),
				ZIndex = 5,
			}),
			-- Active = true sinks touch/mouse scroll input instead of handing drags to the camera.
			Scroll = React.createElement("ScrollingFrame", {
				Position = UDim2.fromOffset(0, 30),
				Size = UDim2.new(1, 0, 1, -30),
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
