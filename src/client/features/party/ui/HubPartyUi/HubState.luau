--!strict
--[[
	Replicated Hub roster snapshot, custom hooks, and derived squad view state for `HubPartyUi`.
	The hooks (`useHubRoster`, `useHubClock`, `useProtocols`, `useBlessings`) are called unconditionally from the root component
	in `HubPartyUi/init.luau` (`docs/ui-architecture.md`).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local Blessings = require(Shared.features.monetization.Blessings)
local ProtocolNotice = require(Shared.features.party.ProtocolNotice)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")
local Products = require(Client.core.Products)
local hooks = require(Client.ui.hooks)

local BlessingChoice = require(script.Parent.Parent.Parent.stores.BlessingChoice)
local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)
local ProductPurchase = require(script.Parent.Parent.Parent.stores.ProductPurchase)
local ProtocolChoice = require(script.Parent.Parent.Parent.stores.ProtocolChoice)

local localPlayer = Players.LocalPlayer
local protocolsChanged = localPlayer:GetAttributeChangedSignal(Attr.Player.PartyProtocols)

export type PlayerSnapshot = {
	player: Player,
	userId: number,
	name: string,
	partyId: string,
	partyRole: string,
	partyPrivacy: string,
	partyDifficulty: string,
	partyLocked: boolean,
	partyOrder: number,
	standing: ProtocolNotice.Standing,
	partyHasProtocols: boolean,
	-- As the attributes have them, in text.
	blessingCharges: any,
	blessingsArmed: any,
}

export type HubViewState = {
	me: PlayerSnapshot?,
	partyCounts: { [string]: number },
	myPartyId: string,
	inParty: boolean,
	isLeader: boolean,
	myPrivacy: string,
	myDifficulty: string,
	isLocked: boolean,
	squadMembers: { PlayerSnapshot },
}

local PARTY_ATTRIBUTES = {
	Attr.Player.PartyId,
	Attr.Player.PartyRole,
	Attr.Player.PartyPrivacy,
	Attr.Player.PartyDifficulty,
	Attr.Player.PartyLocked,
	Attr.Player.PartyOrder,
	Attr.Player.HasProtocols,
	Attr.Player.ProfileStatus,
	Attr.Player.PartyHasProtocols,
	Attr.Player.BlessingCharges,
	Attr.Player.BlessingsArmed,
}
-- Only the local player's.
local PROTOCOL_ATTRIBUTES = {
	Attr.Player.PartyProtocols,
	Attr.Player.ProfileStatus,
	Attr.Player.TrialPaidWeek,
}

local BLESSING_ATTRIBUTES = {
	Attr.Player.ProfileStatus,
	Attr.Player.GroupRevives,
	Attr.Player.BoostEndsAt,
}

export type ProtocolState = {
	ids: { string },
	week: number?,
	paidWeek: number?,
}

local HubState = {}

local function snapshotPlayers(): { PlayerSnapshot }
	local list: { PlayerSnapshot } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local pid = p:GetAttribute(Attr.Player.PartyId)
		local role = p:GetAttribute(Attr.Player.PartyRole)
		local priv = p:GetAttribute(Attr.Player.PartyPrivacy)
		local diff = p:GetAttribute(Attr.Player.PartyDifficulty)
		local locked = p:GetAttribute(Attr.Player.PartyLocked) == true
		local order = p:GetAttribute(Attr.Player.PartyOrder)
		table.insert(list, {
			player = p,
			userId = p.UserId,
			name = p.DisplayName,
			partyId = if type(pid) == "string" then pid else "",
			partyRole = if type(role) == "string" then role else "",
			partyPrivacy = if type(priv) == "string" then priv else "",
			partyDifficulty = if Difficulty.isValid(diff) then diff :: string else Config.DEFAULT_DIFFICULTY,
			partyLocked = locked,
			partyOrder = if type(order) == "number" then order else 0,
			standing = ProtocolNotice.standing(
				p:GetAttribute(Attr.Player.HasProtocols) == true,
				p:GetAttribute(Attr.Player.ProfileStatus)
			),
			partyHasProtocols = p:GetAttribute(Attr.Player.PartyHasProtocols) == true,
			blessingCharges = p:GetAttribute(Attr.Player.BlessingCharges),
			blessingsArmed = p:GetAttribute(Attr.Player.BlessingsArmed),
		})
	end
	table.sort(list, function(a, b)
		if a.userId == b.userId then
			return false
		end
		if a.userId == localPlayer.UserId then
			return true
		end
		if b.userId == localPlayer.UserId then
			return false
		end
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.userId < b.userId
	end)
	return list
end

function HubState.useHubRoster(): { PlayerSnapshot }
	local roster, setRoster = React.useState(snapshotPlayers)

	React.useEffect(function()
		local conns: { RBXScriptConnection } = {}
		local playerConns: { [Player]: { RBXScriptConnection } } = {}

		local function refresh()
			setRoster(snapshotPlayers())
		end

		local function watchPlayer(p: Player)
			local list: { RBXScriptConnection } = {}
			playerConns[p] = list
			for _, attr in ipairs(PARTY_ATTRIBUTES) do
				table.insert(list, p:GetAttributeChangedSignal(attr):Connect(refresh))
			end
		end

		for _, p in ipairs(Players:GetPlayers()) do
			watchPlayer(p)
		end
		table.insert(
			conns,
			Players.PlayerAdded:Connect(function(p)
				watchPlayer(p)
				refresh()
			end)
		)
		table.insert(
			conns,
			Players.PlayerRemoving:Connect(function(p)
				local list = playerConns[p]
				if list then
					for _, c in ipairs(list) do
						c:Disconnect()
					end
					playerConns[p] = nil
				end
				task.defer(refresh)
			end)
		)
		refresh()

		return function()
			for _, c in ipairs(conns) do
				c:Disconnect()
			end
			for _, list in pairs(playerConns) do
				for _, c in ipairs(list) do
					c:Disconnect()
				end
			end
		end
	end, {})

	return roster
end

function HubState.useHubClock(): number
	local clockNow, setClockNow = React.useState(function()
		return workspace:GetServerTimeNow()
	end)

	React.useEffect(function()
		local acc = 0
		local conn = RunService.Heartbeat:Connect(function(dt: number)
			acc += dt
			if acc >= 0.2 then
				acc = 0
				if #PartyStore.invites() > 0 or PartyStore.notice() ~= nil then
					local t = workspace:GetServerTimeNow()
					PartyStore.pruneExpired(t)
					setClockNow(t)
				end
			end
		end)
		return function()
			conn:Disconnect()
		end
	end, {})

	return clockNow
end

-- What the group will play with, the week's trial and whether it has already paid this player.
function HubState.useProtocols(world: Instance): ProtocolState
	local waiting = hooks.useAtom(ProtocolChoice.waiting)
	local own = hooks.useAttributes(localPlayer, PROTOCOL_ATTRIBUTES)
	local week = hooks.useAttribute(world, Attr.World.TrialWeek)

	-- Every change, straight from the signal: two in one render would look like one, or like none.
	hooks.useSignal(protocolsChanged, function()
		ProtocolChoice.answered(localPlayer:GetAttribute(Attr.Player.PartyProtocols))
	end)
	React.useEffect(function(): (() -> ())?
		if #waiting == 0 then
			return nil
		end
		local thread = task.delay(ProtocolChoice.UNANSWERED_SECONDS, ProtocolChoice.giveUp, waiting)
		return function()
			if coroutine.status(thread) == "suspended" then
				task.cancel(thread)
			end
		end
	end, { waiting })

	return {
		ids = ProtocolChoice.current(own.PartyProtocols),
		week = if type(week) == "number" then week else nil,
		-- It outlives a profile that stopped being ready.
		paidWeek = if own.ProfileStatus == "ready" and type(own.TrialPaidWeek) == "number"
			then own.TrialPaidWeek
			else nil,
	}
end

function HubState.protocolsView(protocols: ProtocolState, view: HubViewState): ProtocolChoice.View
	local members: { ProtocolNotice.Member } = {}
	for _, entry in ipairs(view.squadMembers) do
		table.insert(members, { name = entry.name, standing = entry.standing })
	end
	return ProtocolChoice.view({
		ids = protocols.ids,
		difficulty = view.myDifficulty,
		week = protocols.week,
		paidWeek = protocols.paidWeek,
		canChoose = view.isLeader and not view.isLocked,
		isLeader = view.isLeader,
		unlocked = view.me ~= nil and view.me.partyHasProtocols,
		mine = if view.me then view.me.standing else "loading",
		members = members,
	})
end

-- Draws again each time the minutes left until `endsAt`, in Unix time, change.
local function useMinutesTo(endsAt: number)
	local _, setTicks = React.useState(0)
	React.useEffect(function(): (() -> ())?
		local active = true
		local function schedule()
			local left = endsAt - workspace:GetServerTimeNow()
			if left > 0 then
				task.delay(left % 60 + 0.05, function()
					if active then
						setTicks(function(count: number)
							return count + 1
						end)
						schedule()
					end
				end)
			end
		end
		schedule()
		return function()
			active = false
		end
	end, { endsAt })
end

-- The panel of blessings and products. It also ends each purchase the server already has.
function HubState.useBlessings(view: HubViewState): BlessingChoice.View
	local own = hooks.useAttributes(localPlayer, BLESSING_ATTRIBUTES)
	local offers = Products.useOffers(Config.PRODUCT_ORDER)
	local purchases = hooks.useAtom(ProductPurchase.all)
	local boostEndsAt = if type(own.BoostEndsAt) == "number" then own.BoostEndsAt else 0
	useMinutesTo(boostEndsAt)

	local members: { BlessingChoice.Member } = {}
	for _, entry in ipairs(view.squadMembers) do
		table.insert(members, {
			userId = entry.userId,
			name = entry.name,
			isLocal = entry.userId == localPlayer.UserId,
			isLeader = not view.inParty or entry.partyRole == "leader",
			order = entry.partyOrder,
			armed = Blessings.decodeArmed(entry.blessingsArmed),
			charges = Blessings.decodeCharges(entry.blessingCharges),
		})
	end
	local situation: BlessingChoice.Situation = {
		profileStatus = if type(own.ProfileStatus) == "string" then own.ProfileStatus else nil,
		members = members,
		revives = if type(own.GroupRevives) == "number" then own.GroupRevives else 0,
		boostEndsAt = boostEndsAt,
		now = workspace:GetServerTimeNow(),
		offers = offers :: any,
		purchases = purchases :: any,
	}

	-- On every render: it is what the player has now, and it changes nothing unless something arrived.
	React.useEffect(function()
		ProductPurchase.settle(BlessingChoice.held(situation))
	end)
	return BlessingChoice.view(situation)
end

function HubState.resolveViewState(roster: { PlayerSnapshot }, localUserId: number, launching: boolean): HubViewState
	local me: PlayerSnapshot? = nil
	local partyCounts: { [string]: number } = {}
	for _, entry in ipairs(roster) do
		if entry.userId == localUserId then
			me = entry
		end
		if entry.partyId ~= "" then
			partyCounts[entry.partyId] = (partyCounts[entry.partyId] or 0) + 1
		end
	end

	local myPartyId = if me then me.partyId else ""
	local inParty = myPartyId ~= ""
	local isLeader = not inParty or (me ~= nil and me.partyRole == "leader")
	local myPrivacy = if me and me.partyPrivacy ~= "" then me.partyPrivacy else "open"
	local myDifficulty = if me then me.partyDifficulty else Config.DEFAULT_DIFFICULTY
	local isLocked = (me ~= nil and me.partyLocked) or launching

	local squadMembers: { PlayerSnapshot } = {}
	if inParty then
		for _, entry in ipairs(roster) do
			if entry.partyId == myPartyId then
				table.insert(squadMembers, entry)
			end
		end
		table.sort(squadMembers, function(a, b)
			return a.partyOrder < b.partyOrder
		end)
	elseif me then
		table.insert(squadMembers, me)
	end

	return {
		me = me,
		partyCounts = partyCounts,
		myPartyId = myPartyId,
		inParty = inParty,
		isLeader = isLeader,
		myPrivacy = myPrivacy,
		myDifficulty = myDifficulty,
		isLocked = isLocked,
		squadMembers = squadMembers,
	}
end

return HubState
