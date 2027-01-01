--!strict
--[[
	The buttons under each tab of the party window: one primary, and beside it why it is disabled or
	what the last press did. A notice of the server is said there while the window is open, so it never
	covers it (ui-mockups/design/hub-party.html).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local Products = require(Client.core.Products)
local Kit = require(Client.ui.kit)

local BlessingChoice = require(script.Parent.Parent.Parent.stores.BlessingChoice)
local PartyMenu = require(script.Parent.Parent.Parent.stores.PartyMenu)
local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local ProductPurchase = require(script.Parent.Parent.Parent.stores.ProductPurchase)
local HubRosterPanel = require(script.Parent.HubRosterPanel)
local HubState = require(script.Parent.HubState)
local News = require(script.Parent.News)
local SquadPanel = require(script.Parent.SquadPanel)

local Footer = {}

export type Situation = {
	tab: string,
	view: HubState.HubViewState,
	kickable: HubState.PlayerSnapshot?,
	agent: HubState.PlayerSnapshot?,
	-- Whether anybody else is in the Lobby.
	hasAgents: boolean,
	product: BlessingChoice.Row?,
	-- One that fits in its line.
	notice: PartyStore.NoticeItem?,
	isCompact: boolean,
	-- For the launch button, while the gamepad's focus starts on it.
	launchRef: any,
	onLaunch: () -> (),
	onLeave: () -> (),
}

-- Yields while Roblox's window is open.
local function buy(row: BlessingChoice.Row)
	local purchase = ProductPurchase.begin(row.id, row.held)
	if not purchase then
		return
	end
	local isAccepted = Products.prompt(row.id)
	ProductPurchase.finish(purchase, isAccepted)
	if isAccepted then
		task.delay(ProductPurchase.LATE_SECONDS, ProductPurchase.expire, purchase)
	end
end

local function launchButton(now: Situation): (Kit.ButtonProps, string?)
	local view = now.view
	local button: Kit.ButtonProps = {
		text = Text.t(if view.isLocked then "hub.squad.launching" else "hub.squad.start"),
		isBusy = view.isLocked,
		isDisabled = not view.isLeader,
		buttonRef = now.launchRef,
		onActivated = now.onLaunch,
	}
	local reason = if not view.isLeader and not view.isLocked then Text.t("hub.squad.reason.leader") else nil
	return button, reason
end

local function squadFooter(now: Situation): Kit.Footer
	local view, kickable = now.view, now.kickable
	local primary, reason = launchButton(now)
	local footer: Kit.Footer = { primary = primary, reason = reason }
	if kickable then
		local kick: Kit.ButtonProps = {
			text = Text.t("hub.squad.kick"),
			onActivated = function()
				PartyMenu.ask("kick", kickable.userId)
			end,
		}
		kick.variant = "danger"
		footer.secondary = kick
	elseif not view.inParty and not now.isCompact then
		footer.secondary = {
			text = Text.t("hub.squad.create"),
			isDisabled = view.isLocked,
			onActivated = SquadPanel.createParty,
		}
	end
	if view.inParty and not now.isCompact then
		local leave: Kit.ButtonProps = {
			text = Text.t("hub.squad.leave"),
			isDisabled = view.isLocked,
			onActivated = now.onLeave,
		}
		leave.variant = "danger"
		footer.tertiary = leave
	end
	return footer
end

local function rosterFooter(now: Situation): Kit.Footer
	local agent = now.agent
	if not agent then
		return {
			primary = { text = Text.t("hub.roster.invite"), isDisabled = true },
			reason = if now.hasAgents then Text.t("hub.roster.reason.none") else nil,
		}
	end
	local offer = HubRosterPanel.offer(agent, now.view)
	local invite: Kit.ButtonProps = {
		text = Text.t("hub.roster.invite"),
		isDisabled = not offer.canInvite,
		onActivated = function()
			Remotes.InvitePlayer:FireServer(agent.userId)
		end,
	}
	local isMoving = now.view.inParty
	local join: Kit.ButtonProps = {
		text = Text.t("hub.roster.join"),
		isDisabled = not offer.canJoin,
		onActivated = function()
			if isMoving then
				PartyMenu.ask("join", agent.partyId)
			else
				Remotes.JoinParty:FireServer(agent.partyId)
			end
		end,
	}
	-- Alone, a group is joined; in one already, others are brought to it. With neither possible, what would
	-- be done with them if it could.
	local isInviteFirst = if offer.canInvite and offer.canJoin
		then isMoving
		else offer.canInvite or (not offer.canJoin and agent.partyId == "")
	return {
		primary = if isInviteFirst then invite else join,
		secondary = if offer.canInvite and offer.canJoin then (if isInviteFirst then join else invite) else nil,
		reason = if offer.reason then Text.t(`hub.roster.reason.{offer.reason}`) else nil,
	}
end

local function blessingsFooter(now: Situation): Kit.Footer
	local row = now.product
	if not row then
		return {
			primary = { text = Text.t("blessings.buy.none"), isDisabled = true },
			reason = Text.t("blessings.reason.none"),
		}
	end
	local arm, offer = row.arm, row.buy
	local prepare: Kit.ButtonProps? = if arm
		then {
			text = Text.t(if arm.isArmed then "blessings.disarm" else "blessings.arm"),
			onActivated = function()
				Remotes.ArmBlessing:FireServer(arm.slot, arm.id)
			end,
		}
		else nil
	if not offer then
		-- Nothing to buy: what the player already has is what there is to do.
		return if prepare
			then { primary = prepare }
			else {
				primary = { text = Text.t("blessings.buy.none"), isDisabled = true },
				reason = Text.t("blessings.reason.closed"),
			}
	end
	return {
		primary = {
			text = offer.label,
			isDisabled = not offer.isOffer,
			-- It costs Robux, so it is pressed on purpose.
			isEnterBound = false,
			onActivated = function()
				buy(row)
			end,
		},
		secondary = prepare,
		reason = if row.price and not offer.isOffer then Text.t("blessings.reason.window") else nil,
	}
end

-- nil on a compact screen with nothing selected to act on: the list keeps the room. There its second
-- button comes apart, for the panel to put beside what is selected: two lines of buttons leave a phone's
-- sheet no list.
function Footer.of(now: Situation): (Kit.Footer?, Kit.ButtonProps?)
	local notice = now.notice
	local footer: Kit.Footer
	if now.tab == "roster" then
		if now.isCompact and not now.agent and not notice then
			return nil, nil
		end
		footer = rosterFooter(now)
	elseif now.tab == "blessings" then
		if now.isCompact and not now.product and not notice then
			return nil, nil
		end
		footer = blessingsFooter(now)
	elseif now.tab == "protocols" then
		local primary, reason = launchButton(now)
		footer = { primary = primary, reason = reason }
	else
		footer = squadFooter(now)
	end
	if notice then
		footer.reason = notice.text
		footer.reasonTone = News.tone(notice)
	end
	local beside: Kit.ButtonProps? = nil
	local second = footer.secondary
	if now.isCompact and second then
		local given = table.clone(second)
		given.name = "Secondary"
		beside = given
		footer.secondary = nil
	end
	return footer, beside
end

return Footer
