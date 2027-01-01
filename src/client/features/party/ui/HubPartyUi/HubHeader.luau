--!strict
--[[
	What the Lobby has at the top of the screen (ui-mockups/design/hub-header.html), on two layers. Under
	the stations, where the player is and the settings button, which a compact sheet covers. Over them,
	an invitation with the time left to answer it and the party's notices, because they are read and
	answered whatever is open. The party window says both itself (`News`), so there they are not drawn.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Text = require(ReplicatedStorage:WaitForChild("Shared").core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local ScreenMetrics = require(Client.ui.ScreenMetrics)
local SettingsButton = require(Client.ui.SettingsButton)
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local Layout = require(script.Parent.Layout)
local News = require(script.Parent.News)

local Theme = Kit.Theme

local HubHeader = {}

local function place(metrics: any): (number, number)
	local margin = if metrics.compact then Theme.MARGIN_COMPACT else Theme.MARGIN
	return margin, ScreenMetrics.inset() + margin
end

function HubHeader.Header(props: { isStationOpen: () -> boolean, onOpenControls: (() -> ())? })
	local metrics = Scaled.useLayout()
	local isStationOpen = hooks.useAtom(props.isStationOpen)
	local margin, top = place(metrics)

	return React.createElement(Scaled.Frame, nil, {
		Header = if not isStationOpen
			then React.createElement(Kit.Stack, {
				name = "HubHeader",
				horizontal = Enum.HorizontalAlignment.Center,
				position = UDim2.fromOffset(margin, top),
				width = UDim.new(1, -2 * margin),
			}, {
				Title = React.createElement(Kit.Pill, {
					name = "HubTitlePill",
					text = Text.t("hub.title"),
					tone = Theme.GOLD_OLD,
				}),
			})
			else nil,
		-- The callback comes from the wiring, so this feature never requires `controls` by path.
		Settings = if props.onOpenControls
			then React.createElement(SettingsButton.Button, {
				size = SettingsButton.size(metrics.touch),
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.new(1, -margin, 0, top),
				onActivated = props.onOpenControls,
			})
			else nil,
	})
end

-- Where the toasts start: under the title, or at its place while a station hides it. On a phone held
-- upright a toast is as wide as the screen, so there it goes under the settings button, or under the line
-- with the station's close button.
local function newsTop(metrics: any, isStationOpen: boolean): number
	if not isStationOpen and Layout.isPortrait(metrics) then
		return SettingsButton.size(metrics.touch)
	elseif not isStationOpen then
		return (if metrics.compact then Theme.PILL_COMPACT else Theme.PILL) + Theme.SPACE.S
	elseif Layout.isPortrait(metrics) then
		return Theme.SPACE.M + Theme.CONTROL.SHEET_HEADER.pointer + Theme.SPACE.S
	end
	return 0
end

function HubHeader.News(props: { isStationOpen: () -> boolean }): any
	local metrics = Scaled.useLayout()
	local invite = hooks.useAtom(PartyStore.invites)[1]
	local notice = hooks.useAtom(PartyStore.notice)
	local isMenuOpen = hooks.useAtom(PartyStore.menuOpen)
	local isStationOpen = hooks.useAtom(props.isStationOpen)
	local left = hooks.useAtomBinding(PartyStore.inviteLeft)
	if isMenuOpen or not (invite or notice) then
		return nil
	end
	local margin, top = place(metrics)
	-- By who and by when: another one enters anew.
	local toasts: { [string]: any } = {}
	if invite then
		toasts[`Invite_{invite.partyId}`] = React.createElement(Kit.Toast, {
			name = "InviteToast",
			text = Text.t("hub.invite", { name = invite.fromName }),
			tone = Theme.EMBER,
			actions = News.answers(invite),
			left = left,
			layoutOrder = 1,
		})
	end
	if notice then
		toasts[`Notice_{notice.expiresAt}`] = React.createElement(Kit.Toast, {
			name = "NoticeToast",
			text = notice.text,
			tone = News.tone(notice),
			layoutOrder = 2,
		})
	end
	return React.createElement(Scaled.Frame, nil, {
		News = React.createElement(Kit.Stack, {
			name = "HubNews",
			horizontal = Enum.HorizontalAlignment.Center,
			position = UDim2.fromOffset(margin, top + newsTop(metrics, isStationOpen)),
			width = UDim.new(1, -2 * margin),
		}, toasts),
	})
end

return HubHeader
