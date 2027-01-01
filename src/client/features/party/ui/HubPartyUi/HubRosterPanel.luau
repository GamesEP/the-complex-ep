--!strict
--[[
	The second tab of the party window: who else is in the Lobby, with the party each one is in.
	Pressing a player selects them; joining or inviting them is the window's primary button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Kit = require(Client.ui.kit)

local PartyMenu = require(script.Parent.Parent.Parent.stores.PartyMenu)
local HubState = require(script.Parent.HubState)
local Layout = require(script.Parent.Layout)

local Theme = Kit.Theme

-- Room for `TU GRUPO` and its like at the larger label.
local TRAILING_WIDTH = 120

local HubRosterPanel = {}

export type Props = {
	roster: { HubState.PlayerSnapshot },
	localUserId: number,
	view: HubState.HubViewState,
	selected: HubState.PlayerSnapshot?,
	-- For the selected one or the first.
	focusRef: any,
	-- On a compact screen: an invitation over the list, and the second button of the selected agent.
	top: any?,
	beside: Kit.ButtonProps?,
}

function HubRosterPanel.offer(entry: HubState.PlayerSnapshot, view: HubState.HubViewState): PartyMenu.Offer
	return PartyMenu.offer({
		partyId = entry.partyId,
		privacy = entry.partyPrivacy,
		isLocked = entry.partyLocked,
		count = view.partyCounts[entry.partyId] or 0,
	}, {
		partyId = view.myPartyId,
		isLeader = view.isLeader,
		isLocked = view.isLocked,
		count = #view.squadMembers,
	})
end

local function access(entry: HubState.PlayerSnapshot, view: HubState.HubViewState): any
	if entry.partyId == "" then
		return nil
	elseif entry.partyId == view.myPartyId then
		return React.createElement(Kit.Tag, { text = Text.t("hub.roster.yours"), tone = Theme.GOLD_OLD })
	elseif entry.partyPrivacy ~= "open" then
		return React.createElement(Kit.Tag, { text = Text.t("hub.roster.private") })
	end
	-- Lit while there is a place in it.
	return React.createElement(Kit.Tag, {
		text = Text.t("hub.roster.open"),
		tone = if HubRosterPanel.offer(entry, view).canJoin then Theme.VITAL else nil,
	})
end

local function agentRow(entry: HubState.PlayerSnapshot, props: Props, order: number, ref: any): any
	local isSelected = props.selected ~= nil and props.selected.userId == entry.userId
	local row = React.createElement(Kit.Row, {
		-- By its place and not by who it is, as in the design.
		name = `Agent_{order}`,
		id = entry.userId,
		title = entry.name,
		label = if entry.partyId == ""
			then Text.t("hub.roster.solo")
			else Text.t("hub.roster.party", {
				n = props.view.partyCounts[entry.partyId] or 1,
				max = Config.PARTY_MAX_PLAYERS,
				difficulty = Text.msg(`difficulty.{entry.partyDifficulty}.short`),
			}),
		icon = React.createElement(Kit.Emblem, { id = "person", size = Theme.ICON.CHIP }),
		trailing = access(entry, props.view),
		trailingWidth = TRAILING_WIDTH,
		isSelected = isSelected,
		onActivated = PartyMenu.selectAgent,
		buttonRef = ref,
	})
	return React.createElement(Layout.Cell, {
		key = `{entry.userId}`,
		row = row,
		button = if isSelected then props.beside else nil,
		layoutOrder = order,
	})
end

function HubRosterPanel.Panel(props: Props)
	local others: { HubState.PlayerSnapshot } = {}
	local focused = 1
	for _, entry in props.roster do
		if entry.userId ~= props.localUserId then
			table.insert(others, entry)
			if props.selected and props.selected.userId == entry.userId then
				focused = #others
			end
		end
	end
	local rows = {}
	for order, entry in others do
		rows[order] = agentRow(entry, props, order, if order == focused then props.focusRef else nil)
	end
	if #others == 0 and not props.top then
		return React.createElement(Kit.Pane, { name = "RosterPane" }, {
			Empty = React.createElement(Kit.Empty, { text = Text.t("hub.roster.empty") }),
		})
	end
	return React.createElement(Kit.Pane, { name = "RosterPane", isScrolling = true }, {
		Top = props.top,
		Empty = if #others == 0 then Layout.words("Empty", Text.t("hub.roster.empty"), 1, Theme.MUTED) else nil,
		Agents = React.createElement(Layout.Grid, { name = "Agents", count = #rows }, rows),
	})
end

return HubRosterPanel
