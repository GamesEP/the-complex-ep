--!strict
--[[
	Top-center Hub banner: carved obsidian & antique-bronze title plaque, Gothic private-party
	invite countdown toast, and status notice bar. Pure prop-driven components.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local ui = require(Client.ui.theme.Widgets)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)

local Gothic = ui.Gothic

-- The line, the timer and the gaps over the buttons of an invitation.
local INVITE_BUTTONS_TOP = 37

type InviteToastStackProps = {
	invites: { PartyStore.InviteItem },
	clockNow: number,
	availableWidth: number,
	height: number,
}

local function InviteToastStack(props: InviteToastStackProps): any
	local labelSize = Scaled.useLabelSize()
	local activeInvite = props.invites[1]
	if not activeInvite then
		return nil
	end
	local inviteRemain = math.max(activeInvite.expiresAt - props.clockNow, 0)
	local inviteRatio = math.clamp(inviteRemain / math.max(Config.PARTY_INVITE_SECONDS, 1), 0, 1)

	return React.createElement("Frame", {
		Name = "InviteToast",
		LayoutOrder = 2,
		-- Fixed: the glow reaches past the edges, and an automatic height grows to hold it.
		Size = UDim2.fromOffset(math.min(props.availableWidth, 430), props.height),
		BackgroundTransparency = 1,
	}, {
		Glow = React.createElement(Gothic.GlowAura, { color = ui.EMBER, transparency = 0.6, zIndex = 0 }),
		Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
		Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 2 }),
		Corners = React.createElement(Gothic.CornerSpikes, { size = 8, zIndex = 6 }),
		Body = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 4,
		}, {
			Pad = React.createElement(ui.Pad, { amount = 11 }),
			Stack = React.createElement("UIListLayout", {
				Padding = UDim.new(0, 7),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Label = React.createElement("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 18),
				BackgroundTransparency = 1,
				Font = ui.TITLE_FONT,
				TextSize = 14,
				TextColor3 = ui.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = Text.t("hub.invite", { name = activeInvite.fromName, s = math.ceil(inviteRemain) }),
				ZIndex = 5,
			}),
			TimerTrack = React.createElement("Frame", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 5),
				BackgroundColor3 = ui.INK,
				BorderSizePixel = 0,
				ZIndex = 5,
			}, {
				Fill = React.createElement("Frame", {
					Size = UDim2.fromScale(inviteRatio, 1),
					BackgroundColor3 = ui.EMBER,
					BorderSizePixel = 0,
					ZIndex = 6,
				}),
			}),
			Btns = React.createElement("Frame", {
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 1, -INVITE_BUTTONS_TOP),
				BackgroundTransparency = 1,
				ZIndex = 5,
			}, {
				Row = React.createElement("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					Padding = UDim.new(0, 8),
				}),
				Accept = React.createElement("TextButton", {
					LayoutOrder = 1,
					Size = UDim2.new(0.5, -4, 1, 0),
					BackgroundColor3 = Color3.fromRGB(48, 84, 52),
					BorderSizePixel = 0,
					Font = ui.TITLE_FONT,
					TextSize = labelSize,
					TextColor3 = ui.TEXT,
					Text = Text.t("hub.invite.accept"),
					ZIndex = 6,
					[React.Event.Activated] = function()
						Remotes.RespondInvite:FireServer(activeInvite.partyId, true)
					end,
				}, {
					Corner = React.createElement(ui.Round, { radius = 2 }),
					Edge = React.createElement(ui.Outline, { color = ui.GOLD_OLD, thickness = 1.2 }),
				}),
				Decline = React.createElement("TextButton", {
					LayoutOrder = 2,
					Size = UDim2.new(0.5, -4, 1, 0),
					BackgroundColor3 = ui.BLOOD,
					BorderSizePixel = 0,
					Font = ui.TITLE_FONT,
					TextSize = labelSize,
					TextColor3 = ui.TEXT,
					Text = Text.t("hub.invite.decline"),
					ZIndex = 6,
					[React.Event.Activated] = function()
						Remotes.RespondInvite:FireServer(activeInvite.partyId, false)
					end,
				}, {
					Corner = React.createElement(ui.Round, { radius = 2 }),
					Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 1.2 }),
				}),
			}),
		}),
	})
end

-- On the player's screen, in real pixels, however small the scale.
local MIN_TEXT_PIXELS = 12
local NOTICE_PAD = 12

type NoticeBannerProps = {
	notice: PartyStore.NoticeItem,
	availableWidth: number,
	scale: number,
}

local function NoticeBanner(props: NoticeBannerProps)
	local notice = props.notice
	local rim = if notice.tone == "error"
		then ui.BLOOD_BRIGHT
		elseif notice.tone == "warn" then ui.EMBER
		else ui.GOLD_OLD

	return React.createElement("Frame", {
		Name = "HubNoticeBar",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = ui.OBSIDIAN,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement(ui.Round, { radius = 2 }),
		Edge = React.createElement(ui.Outline, { color = rim, thickness = 1.4 }),
		Pad = React.createElement(ui.Pad, { left = NOTICE_PAD, right = NOTICE_PAD, top = 6, bottom = 6 }),
		Text = React.createElement("TextLabel", {
			Size = UDim2.fromOffset(0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 1,
			Font = ui.BODY_FONT,
			TextSize = math.max(MIN_TEXT_PIXELS, math.ceil(MIN_TEXT_PIXELS / props.scale)),
			TextColor3 = ui.TEXT,
			-- One line wherever it fits; a narrower screen wraps it instead of clipping it.
			TextWrapped = true,
			Text = notice.text,
		}, {
			MaxWidth = React.createElement("UISizeConstraint", {
				MaxSize = Vector2.new(props.availableWidth - 2 * NOTICE_PAD, math.huge),
			}),
		}),
	})
end

export type HubHeaderProps = {
	topOffset: number,
	compact: boolean,
	availableWidth: number,
	scale: number,
	invites: { PartyStore.InviteItem },
	inviteHeight: number,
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
		TitlePill = React.createElement("Frame", {
			Name = "HubTitlePill",
			LayoutOrder = 1,
			Size = UDim2.fromOffset(if props.compact then 312 else 412, if props.compact then 32 else 36),
			BackgroundTransparency = 1,
		}, {
			Surface = React.createElement(Gothic.StoneSurface, { innerRimColor = ui.GOLD_OLD, zIndex = 1 }),
			Edge = React.createElement(ui.Outline, { color = ui.BRONZE, thickness = 2 }),
			Corners = React.createElement(Gothic.CornerSpikes, { size = 7, zIndex = 5 }),
			Text = React.createElement("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Font = ui.DISPLAY_FONT,
				TextSize = if props.compact then 14 else 17,
				TextColor3 = ui.GOLD_OLD,
				TextStrokeColor3 = ui.INK,
				TextStrokeTransparency = 0.25,
				Text = Text.t("hub.title"),
				ZIndex = 5,
			}),
		}),
		InviteToast = if #props.invites > 0
			then React.createElement(InviteToastStack, {
				invites = props.invites,
				clockNow = props.clockNow,
				availableWidth = props.availableWidth,
				height = props.inviteHeight,
			})
			else nil,
		NoticeBar = if props.notice
			then React.createElement(NoticeBanner, {
				notice = props.notice,
				availableWidth = props.availableWidth,
				scale = props.scale,
			})
			else nil,
	})
end

return HubHeader
