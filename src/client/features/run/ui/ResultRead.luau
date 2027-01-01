--!strict
--[[
	What the result reads of the players in the server, from their attributes: their titles and answers,
	the blessings they own, and who would fill the slots of the next run. Draws nothing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Blessings = require(Shared.features.monetization.Blessings)
local RunTitles = require(Shared.features.run.RunTitles)

local Client = script:FindFirstAncestor("Client")
local ReplayStore = require(Client.features.run.stores.ReplayStore)
local ReplayPanel = require(Client.features.run.ui.ReplayPanel)

local ResultRead = {}

-- What each reader below goes by, for `hooks.usePlayers`.
ResultRead.MEMBER_ATTRIBUTES = {
	Attr.Player.RunTitle,
	Attr.Player.ReplayChoice,
	Attr.Player.ReturnTrip,
}
ResultRead.NEXT_MEMBER_ATTRIBUTES = {
	Attr.Player.BlessingCharges,
	Attr.Player.BlessingsArmed,
	Attr.Player.PartyRole,
	Attr.Player.PartyOrder,
	Attr.Player.ReplayChoice,
	Attr.Player.ReturnTrip,
}

local function titleOf(player: Player): (string?, string?)
	local id = player:GetAttribute(Attr.Player.RunTitle)
	if type(id) ~= "string" then
		return nil, nil
	end
	return RunTitles.text(id)
end

-- The player's own title and what it is for, which has no row to be in when they are alone.
function ResultRead.ownTitle(): string?
	local name, line = titleOf(Players.LocalPlayer)
	return if name then `{name} · {line}` else nil
end

function ResultRead.members(): { ReplayPanel.Member }
	local members: { ReplayPanel.Member } = {}
	for _, player in Players:GetPlayers() do
		table.insert(members, {
			userId = player.UserId,
			name = player.DisplayName,
			title = titleOf(player) or "",
			choice = player:GetAttribute(Attr.Player.ReplayChoice) or "",
			trip = player:GetAttribute(Attr.Player.ReturnTrip) or "",
		})
	end
	table.sort(members, function(a, b)
		return a.userId < b.userId
	end)
	return members
end

-- Who would start the next run, for whose blessing fills each slot. As the server counts them
-- (`BlessingService`), and without those who chose the Lobby: they are gone before it starts.
function ResultRead.nextMembers(): { Blessings.Member }
	local members: { Blessings.Member } = {}
	for _, player in Players:GetPlayers() do
		local order = player:GetAttribute(Attr.Player.PartyOrder)
		if
			player:GetAttribute(Attr.Player.ReplayChoice) ~= "leave"
			and player:GetAttribute(Attr.Player.ReturnTrip) ~= "going"
		then
			table.insert(members, {
				userId = player.UserId,
				isLeader = player:GetAttribute(Attr.Player.PartyRole) == "leader",
				order = if type(order) == "number" then order else math.huge,
				armed = Blessings.decodeArmed(player:GetAttribute(Attr.Player.BlessingsArmed)),
				charges = Blessings.decodeCharges(player:GetAttribute(Attr.Player.BlessingCharges)),
			})
		end
	end
	return members
end

-- `player` holds attributes by name.
function ResultRead.options(player: { [string]: any }): { Blessings.Option }
	if player[Attr.Player.ProfileStatus] ~= "ready" then
		return {}
	end
	return Blessings.options(
		Blessings.decodeCharges(player[Attr.Player.BlessingCharges]),
		Blessings.decodeArmed(player[Attr.Player.BlessingsArmed])
	)
end

function ResultRead.situation(members: { ReplayPanel.Member }, endsAt: any, leaveHeld: boolean): ReplayStore.Situation
	local situation: ReplayStore.Situation = {
		isGroup = #members > 1,
		choice = "",
		trip = "",
		endsAt = if type(endsAt) == "number" then endsAt else 0,
		othersGoing = false,
		leaveHeld = leaveHeld,
	}
	for _, member in members do
		if member.userId == Players.LocalPlayer.UserId then
			situation.choice = member.choice
			situation.trip = member.trip
		elseif member.trip == "going" then
			situation.othersGoing = true
		end
	end
	return situation
end

return ResultRead
