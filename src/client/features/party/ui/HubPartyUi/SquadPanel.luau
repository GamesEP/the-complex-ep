--!strict
--[[
	The first tab of the party window: who is in the squad, and how its run will be. The leader, or a
	player alone, chooses; a member reads the same as facts. Selecting a teammate offers the leader to
	kick them. Hook-free but for the layout: `HubState` and `PartyMenu` decide.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Scaled = require(Client.ui.DesignScale)
local Kit = require(Client.ui.kit)

local PartyMenu = require(script.Parent.Parent.Parent.stores.PartyMenu)
local ProtocolChoice = require(script.Parent.Parent.Parent.stores.ProtocolChoice)
local HubState = require(script.Parent.HubState)
local Layout = require(script.Parent.Layout)

local Theme = Kit.Theme

local SQUAD_SHARE = 0.45

export type Props = {
	view: HubState.HubViewState,
	localUserId: number,
	-- The selected teammate, while the leader can kick them.
	kickable: HubState.PlayerSnapshot?,
	protocols: ProtocolChoice.View,
	-- The blessings of the next run, "" with none.
	blessings: string,
	onLeave: () -> (),
	-- On a compact screen: an invitation over the squad, and the button to kick the selected teammate.
	top: any?,
	beside: Kit.ButtonProps?,
}

local function chooseDifficulty(id: string)
	Remotes.ChooseDifficulty:FireServer(id)
end

local function createParty()
	Remotes.CreateParty:FireServer("open")
end

local function roleOf(props: Props, member: HubState.PlayerSnapshot): (string, string)
	if not props.view.inParty then
		return Text.t("hub.squad.role.solo"), "person"
	elseif member.partyRole == "leader" then
		return Text.t("hub.squad.role.leader"), "crown"
	end
	return Text.t("hub.squad.role.member"), "person"
end

local function memberRow(props: Props, member: HubState.PlayerSnapshot, order: number): any
	local view = props.view
	local isMe = member.userId == props.localUserId
	local role, icon = roleOf(props, member)
	return React.createElement(Kit.Row, {
		key = `{member.userId}`,
		-- By its place and not by who it is, as in the design.
		name = `Member_{order}`,
		id = member.userId,
		title = if isMe then Text.t("hub.squad.you", { name = member.name }) else member.name,
		label = role,
		icon = React.createElement(Kit.Emblem, { id = icon, size = Theme.ICON.CHIP }),
		isSelected = props.kickable ~= nil and props.kickable.userId == member.userId,
		-- Only what a leader can do something with is pressed.
		onActivated = if view.inParty
				and view.isLeader
				and not view.isLocked
				and not isMe
			then PartyMenu.selectMember
			else nil,
		layoutOrder = order,
	})
end

local function freeRow(slot: number): any
	return React.createElement(Kit.Row, {
		key = `Free_{slot}`,
		name = `Free_{slot}`,
		title = Text.t("hub.squad.free"),
		icon = React.createElement(Kit.Emblem, { id = "plus", size = Theme.ICON.CHIP, tone = Theme.MUTED }),
		isDisabled = true,
		layoutOrder = slot,
	})
end

local function difficultyPart(props: Props, columns: number): any
	local canChoose = props.view.isLeader and not props.view.isLocked
	local options: { Kit.Tab } = {}
	for _, id in Config.DIFFICULTY_ORDER do
		table.insert(options, { id = id, label = Text.t(`difficulty.{id}.short`) })
	end
	return React.createElement(React.Fragment, nil, {
		DifficultyTitle = React.createElement(Kit.Section, {
			name = "DifficultyTitle",
			title = Text.t(if canChoose then "hub.squad.difficulty" else "hub.squad.run"),
			detail = Text.t("hub.squad.length", {
				floors = Config.FLOORS_PER_RUN,
				rooms = Config.FLOORS_PER_RUN * Config.ROOMS_PER_FLOOR,
			}),
			layoutOrder = 10,
		}),
		Difficulty = if canChoose
			then React.createElement(Kit.Choices, {
				name = "Difficulty",
				options = options,
				selected = props.view.myDifficulty,
				onSelect = chooseDifficulty,
				columns = columns,
				layoutOrder = 11,
			})
			else React.createElement(Kit.Fact, {
				name = "DifficultyFact",
				label = Text.t("hub.squad.difficulty"),
				value = Text.t(`difficulty.{props.view.myDifficulty}.short`),
				layoutOrder = 11,
			}),
		Summary = Layout.words("Summary", Difficulty.summary(props.view.myDifficulty), 12),
	})
end

local function accessRow(isOpen: boolean): any
	return React.createElement(Kit.ToggleRow, {
		name = "Access",
		title = Text.t("hub.squad.access.title"),
		label = Text.t(if isOpen then "hub.squad.access.open" else "hub.squad.access.private"),
		isOn = isOpen,
		onActivated = function()
			Remotes.SetPartyPrivacy:FireServer(if isOpen then "private" else "open")
		end,
		layoutOrder = 13,
	})
end

-- What the other tabs have chosen for the run, and the access where it is only read.
local function facts(props: Props): any
	local view = props.view
	local canChoose = view.isLeader and not view.isLocked
	local hasProtocols, hasBlessings = props.protocols.count > 0, props.blessings ~= ""
	return React.createElement(Kit.Stack, { name = "Facts", gap = Theme.SPACE.XS, layoutOrder = 15 }, {
		Access = if view.inParty and not canChoose
			then React.createElement(Kit.Fact, {
				name = "AccessFact",
				label = Text.t("hub.squad.access"),
				value = Text.t(if view.myPrivacy == "open" then "hub.roster.open" else "hub.roster.private"),
				layoutOrder = 1,
			})
			else nil,
		Protocols = React.createElement(Kit.Fact, {
			name = "ProtocolsFact",
			label = Text.t("hub.tab.protocols"),
			value = if hasProtocols then props.protocols.bonus else Text.t("hub.squad.none.protocols"),
			tone = if hasProtocols then Theme.FOCUS else nil,
			layoutOrder = 2,
		}),
		Blessings = React.createElement(Kit.Fact, {
			name = "BlessingsFact",
			label = Text.t("hub.tab.blessings"),
			value = if hasBlessings then props.blessings else Text.t("hub.squad.none.blessings"),
			tone = if hasBlessings then Theme.FOCUS else nil,
			layoutOrder = 3,
		}),
	})
end

local function runPart(props: Props, columns: number): { [string]: any }
	local view = props.view
	return {
		Choice = difficultyPart(props, columns),
		Access = if view.inParty
				and view.isLeader
				and not view.isLocked
			then accessRow(view.myPrivacy == "open")
			else nil,
		Divider = React.createElement(Kit.Divider, { layoutOrder = 14 }),
		Facts = facts(props),
	}
end

local function widePanes(props: Props, rows: { any }, columns: number): any
	local count = #props.view.squadMembers
	local left, right = Layout.split(SQUAD_SHARE)
	for slot = count + 1, Config.PARTY_MAX_PLAYERS do
		table.insert(rows, freeRow(slot))
	end
	return React.createElement(React.Fragment, nil, {
		Squad = React.createElement(Kit.Pane, {
			name = "SquadPane",
			isScrolling = true,
			position = left.position,
			size = left.size,
		}, {
			Title = React.createElement(Kit.Section, {
				name = "SquadTitle",
				title = Text.t("hub.tab.squad"),
				detail = `{count}/{Config.PARTY_MAX_PLAYERS}`,
				layoutOrder = 0,
			}),
			Rows = React.createElement(React.Fragment, nil, rows),
		}),
		Run = React.createElement(Kit.Pane, {
			name = "RunPane",
			isScrolling = true,
			position = right.position,
			size = right.size,
		}, runPart(props, columns)),
	})
end

-- One pane: the squad two by two, then its run. What the wide window keeps in its footer beside the
-- launch is in here, because a second line of buttons would take a third of a phone's body.
local function compactPane(props: Props, members: { any }, columns: number): any
	local view = props.view
	local count = #view.squadMembers
	local rows: { any } = {}
	for order, member in view.squadMembers do
		rows[order] = React.createElement(Layout.Cell, {
			key = `{member.userId}`,
			row = members[order],
			button = if props.kickable and props.kickable.userId == member.userId then props.beside else nil,
			layoutOrder = order,
		})
	end
	if not view.inParty then
		table.insert(
			rows,
			React.createElement(Kit.Button, {
				key = "Create",
				name = "Create",
				text = Text.t("hub.squad.create"),
				isBlock = true,
				isDisabled = view.isLocked,
				onActivated = createParty,
				layoutOrder = count + 1,
			})
		)
	elseif count % 2 == 1 then
		table.insert(rows, freeRow(count + 1))
	end
	local children = runPart(props, columns)
	children.Top = props.top
	children.Members = React.createElement(Layout.Grid, { name = "Members", count = #rows, layoutOrder = 1 }, rows)
	children.Leave = if view.inParty
		then React.createElement(Kit.Button, {
			name = "Leave",
			text = Text.t("hub.squad.leave.group"),
			variant = "danger",
			isBlock = true,
			isDisabled = view.isLocked,
			onActivated = props.onLeave,
			layoutOrder = 16,
		})
		else nil
	return React.createElement(Kit.Pane, { name = "SquadPane", isScrolling = true }, children)
end

local SquadPanel = {}

SquadPanel.createParty = createParty

function SquadPanel.Panel(props: Props)
	local metrics = Scaled.useLayout()
	local columns = Layout.choiceColumns(metrics)
	local rows: { any } = {}
	for order, member in props.view.squadMembers do
		rows[order] = memberRow(props, member, order)
	end
	return if metrics.compact then compactPane(props, rows, columns) else widePanes(props, rows, columns)
end

return SquadPanel
