--!strict
--[[
	Replicated Hub roster snapshot, custom hooks, and derived squad view state for `HubPartyUi`.
	Both hooks (`useHubRoster`, `useHubClock`) are called unconditionally from the root component
	in `HubPartyUi/init.luau` (`docs/ui-architecture.md`).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local PartyStore = require(script.Parent.Parent.Parent.stores.PartyStore)

local localPlayer = Players.LocalPlayer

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
}

local HubState = {}

function HubState.snapshotPlayers(): { PlayerSnapshot }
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
	local roster, setRoster = React.useState(HubState.snapshotPlayers)

	React.useEffect(function()
		local conns: { RBXScriptConnection } = {}
		local playerConns: { [Player]: { RBXScriptConnection } } = {}

		local function refresh()
			setRoster(HubState.snapshotPlayers())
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

function HubState.useHubClock(serverMode: any): number
	local clockNow, setClockNow = React.useState(function()
		return workspace:GetServerTimeNow()
	end)

	React.useEffect(function()
		if serverMode ~= "hub" then
			PartyStore.setLaunching(false)
			return
		end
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
	end, { serverMode })

	return clockNow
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
