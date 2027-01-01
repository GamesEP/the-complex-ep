--!strict
--[[
	What the party window says over its tab: an invitation that is waiting, whatever the tab, and a notice
	too long for the footer's one line. With the window closed the same is a toast (`HubHeader`).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local Layout = require(script.Parent.Layout)

local Theme = Kit.Theme

-- Room for the two answers to an invitation.
local ANSWERS_WIDTH = 264
-- How many letters the footer has room for on a phone held upright, and beside three buttons on a tablet.
local FOOTER_LETTERS = 42

local TONES = { info = Theme.KINETIC, warn = Theme.EMBER, error = Theme.DANGER }

local News = {}

function News.tone(notice: PartyStore.NoticeItem): Color3
	return TONES[notice.tone]
end

-- Most of them do. One that names people or reasons may not.
function News.fitsFooter(notice: PartyStore.NoticeItem): boolean
	return (utf8.len(notice.text) or #notice.text) <= FOOTER_LETTERS
end

-- The two answers to an invitation, the one that accepts last.
function News.answers(invite: PartyStore.InviteItem): { Kit.ButtonProps }
	local decline: Kit.ButtonProps = {
		name = "Decline",
		text = Text.t("hub.invite.decline"),
		onActivated = function()
			Remotes.RespondInvite:FireServer(invite.partyId, false)
		end,
	}
	decline.variant = "quiet"
	local accept: Kit.ButtonProps = {
		name = "Accept",
		text = Text.t("hub.invite.accept"),
		onActivated = function()
			Remotes.RespondInvite:FireServer(invite.partyId, true)
		end,
	}
	return { decline, accept }
end

-- `size` is of each one; without it they are as wide as their words.
local function answerButtons(invite: PartyStore.InviteItem, size: UDim2?): { [string]: any }
	local buttons: { [string]: any } = {}
	for order, answer in News.answers(invite) do
		local given = table.clone(answer)
		given.isInline = true
		given.layoutOrder = order
		given.size = size
		buttons[answer.name :: string] = React.createElement(Kit.Button, given)
	end
	return buttons
end

-- Its own component, because of the seconds: the window does not render for them.
function News.Invite(props: { invite: PartyStore.InviteItem, layoutOrder: number })
	local metrics = Scaled.useLayout()
	local seconds = hooks.useAtom(PartyStore.inviteSeconds)
	local invite = props.invite
	local title = Text.t("hub.invite", { name = invite.fromName })
	local left = Text.t("hub.invite.left", { s = seconds })
	local hit = if metrics.touch then Theme.CONTROL.HIT.touch else Theme.CONTROL.HIT.pointer

	if Layout.isPortrait(metrics) then
		-- The sentence has the whole width, and the answers a line of their own.
		return React.createElement(Kit.Panel, {
			name = "Invite",
			tone = Theme.EMBER,
			pad = Theme.SPACE.M,
			width = UDim.new(1, 0),
			layoutOrder = props.layoutOrder,
		}, {
			Title = React.createElement(Kit.Text, {
				role = "TITLE",
				text = title,
				size = UDim2.fromScale(1, 0),
				automaticSize = Enum.AutomaticSize.Y,
				layoutOrder = 1,
			}),
			Left = React.createElement(Kit.Text, {
				role = "LABEL",
				text = left,
				color = Theme.MUTED,
				isUpper = true,
				layoutOrder = 2,
			}),
			Answers = React.createElement(
				Kit.Stack,
				{ isHorizontal = true, width = UDim.new(1, 0), layoutOrder = 3 },
				answerButtons(invite, UDim2.new(0.5, -Theme.SPACE.S / 2, 0, hit))
			),
		})
	end
	return React.createElement(Kit.Row, {
		name = "Invite",
		title = title,
		label = left,
		icon = React.createElement(Kit.Emblem, { id = "person", size = Theme.ICON.CHIP }),
		trailing = React.createElement(Kit.Stack, { isHorizontal = true }, answerButtons(invite)),
		trailingWidth = ANSWERS_WIDTH,
		-- A touch button is as tall as a row, and would stand on its border.
		size = UDim2.new(1, 0, 0, if metrics.touch then hit + 2 * Theme.SPACE.S else Kit.rowHeight(false)),
		layoutOrder = props.layoutOrder,
	})
end

function News.Notice(props: { notice: PartyStore.NoticeItem, layoutOrder: number })
	return React.createElement(Kit.Panel, {
		name = "Notice",
		tone = News.tone(props.notice),
		width = UDim.new(1, 0),
		layoutOrder = props.layoutOrder,
	}, { Words = Layout.words("NoticeWords", props.notice.text, 1, Theme.TEXT) })
end

return News
