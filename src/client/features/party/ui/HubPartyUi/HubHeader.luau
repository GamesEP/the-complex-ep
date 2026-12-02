--!strict
--[[
	Top-center Hub banner: title pill, private party invite countdown toast, and status notice bar.
	Pure prop-driven components.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local ui = require(Client.ui.theme.Widgets)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)

type InviteToastStackProps = {
	invites: { PartyStore.InviteItem },
	clockNow: number,
	availableWidth: number,
}

local function InviteToastStack(props: InviteToastStackProps): any
	local activeInvite = props.invites[1]
	if not activeInvite then
		return nil
	end
	local inviteRemain = math.max(activeInvite.expiresAt - props.clockNow, 0)
	local inviteRatio = math.clamp(inviteRemain / math.max(Config.PARTY_INVITE_SECONDS, 1), 0, 1)

	return React.createElement(ui.Panel, {
		name = "InviteToast",
		order = 2,
		width = math.min(props.availableWidth, 420),
		padding = 10,
		accentColor = ui.HAZARD,
		accent = "left",
		strokeColor = ui.HAZARD,
		strokeThickness = 2,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Label = React.createElement("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 18),
			BackgroundTransparency = 1,
			Font = ui.DISPLAY_FONT,
			TextSize = 13,
			TextColor3 = ui.TEXT,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = `{activeInvite.fromName} te invita a su escuadrón ({math.ceil(inviteRemain)}s)`,
		}),
		TimerTrack = React.createElement("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 4),
			BackgroundColor3 = ui.INK,
			BorderSizePixel = 0,
		}, {
			Fill = React.createElement("Frame", {
				Size = UDim2.fromScale(inviteRatio, 1),
				BackgroundColor3 = ui.HAZARD,
				BorderSizePixel = 0,
			}),
		}),
		Btns = React.createElement("Frame", {
			LayoutOrder = 3,
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
		}, {
			Row = React.createElement("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8),
			}),
			Accept = React.createElement("TextButton", {
				LayoutOrder = 1,
				Size = UDim2.new(0.5, -4, 1, 0),
				BackgroundColor3 = ui.VITAL,
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = 12,
				TextColor3 = ui.INK,
				Text = "ACEPTAR",
				[React.Event.Activated] = function()
					Remotes.RespondInvite:FireServer(activeInvite.partyId, true)
				end,
			}, { Corner = React.createElement(ui.Round, { radius = ui.CORNER }) }),
			Decline = React.createElement("TextButton", {
				LayoutOrder = 2,
				Size = UDim2.new(0.5, -4, 1, 0),
				BackgroundColor3 = ui.STEEL,
				BorderSizePixel = 0,
				Font = ui.DISPLAY_FONT,
				TextSize = 12,
				TextColor3 = ui.TEXT,
				Text = "RECHAZAR",
				[React.Event.Activated] = function()
					Remotes.RespondInvite:FireServer(activeInvite.partyId, false)
				end,
			}, { Corner = React.createElement(ui.Round, { radius = ui.CORNER }) }),
		}),
	})
end

type NoticeBannerProps = {
	notice: PartyStore.NoticeItem,
}

local function NoticeBanner(props: NoticeBannerProps)
	local notice = props.notice
	return React.createElement(ui.Panel, {
		name = "HubNoticeBar",
		order = 3,
		size = UDim2.fromOffset(0, 0),
		automaticSize = Enum.AutomaticSize.XY,
		padding = 7,
		accentColor = if notice.tone == "error" then ui.STRIKE elseif notice.tone == "warn" then ui.HAZARD else ui.VITAL,
		accent = "left",
	}, {
		Text = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Font = ui.MONO_FONT,
			TextSize = 12,
			TextColor3 = ui.TEXT,
			Text = notice.text,
		}),
	})
end

export type HubHeaderProps = {
	topOffset: number,
	compact: boolean,
	availableWidth: number,
	invites: { PartyStore.InviteItem },
	notice: PartyStore.NoticeItem?,
	clockNow: number,
}

local function HubHeader(props: HubHeaderProps)
	return React.createElement("Frame", {
		Name = "HubHeader",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, props.topOffset),
		Size = UDim2.new(1, -2 * ui.MARGIN, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, {
		Stack = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		TitlePill = React.createElement(ui.Panel, {
			name = "HubTitlePill",
			order = 1,
			size = UDim2.fromOffset(0, 0),
			automaticSize = Enum.AutomaticSize.XY,
			padding = 8,
			accentColor = ui.KINETIC,
			accent = "left",
		}, {
			Text = React.createElement("TextLabel", {
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				Font = ui.MONO_FONT,
				TextSize = if props.compact then 12 else 14,
				TextColor3 = ui.TEXT,
				Text = "EL COMPLEJO  //  VESTÍBULO AISLADO DE DESPLIEGUE",
			}),
		}),
		InviteToast = if #props.invites > 0
			then React.createElement(InviteToastStack, {
				invites = props.invites,
				clockNow = props.clockNow,
				availableWidth = props.availableWidth,
			})
			else nil,
		NoticeBar = if props.notice then React.createElement(NoticeBanner, { notice = props.notice }) else nil,
	})
end

return HubHeader
