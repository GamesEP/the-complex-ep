--!strict
--[[
	The countdown that opens when nobody in the group is standing: how long is left, who has a purchase
	window open, and who has surrendered. What happens when it is lost or somebody revives the group is
	ReviveService's. See docs/revive.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local ReviveRules = require(Shared.features.revive.ReviveRules)

local WipeOffer = {}

type Offer = {
	-- When it would end without any pause.
	unpausedEnd: number,
	-- What the windows already closed add up to.
	pausedFor: number,
	-- When the open window opened, or the first of several.
	openSince: number?,
	windows: { [Player]: boolean },
	surrendered: { [Player]: boolean },
	-- As published: when it ends, and until when it is stopped (0 when it is not). While it is stopped
	-- both assume that the window stays open to the limit.
	endsAt: number,
	pausedUntil: number,
}

local world: Instance? = nil
local offer: Offer? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

-- How many have surrendered, and of how many. `leaving` is still in the list during PlayerRemoving.
local function votes(current: Offer, leaving: Player?): (number, number)
	local surrendered, squad = 0, 0
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= leaving then
			squad += 1
			if current.surrendered[player] then
				surrendered += 1
			end
		end
	end
	return surrendered, squad
end

local function publish(leaving: Player?)
	if not world then
		return
	end
	local current = offer
	local surrendered, squad = 0, 0
	if current then
		surrendered, squad = votes(current, leaving)
	end
	world:SetAttribute(Attr.World.WipeReviveEndsAt, if current then current.endsAt else 0)
	world:SetAttribute(Attr.World.WipePausedUntil, if current then current.pausedUntil else 0)
	world:SetAttribute(Attr.World.WipeSurrenderCount, surrendered)
	world:SetAttribute(Attr.World.WipeSquadCount, squad)
	world:SetAttribute(Attr.World.WipeReviveActive, current ~= nil)
end

-- Works out the end again after a window opened or closed, or the pause ran out.
local function reckon(current: Offer)
	local t = now()
	local endsAt, paused = ReviveRules.pausedCountdown(current.unpausedEnd, current.pausedFor, current.openSince, t)
	local left = if current.openSince then Config.WIPE_REVIVE_PAUSE_MAX_SECONDS - paused else 0
	current.endsAt = endsAt + left
	current.pausedUntil = if left > 0 then t + left else 0
end

local function closeWindow(current: Offer, player: Player)
	if not current.windows[player] then
		return
	end
	current.windows[player] = nil
	if next(current.windows) == nil then
		local _, paused = ReviveRules.pausedCountdown(current.unpausedEnd, current.pausedFor, current.openSince, now())
		current.pausedFor = paused
		current.openSince = nil
		reckon(current)
	end
end

local function clearVotes()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
	end
end

function WipeOffer.isOpen(): boolean
	return offer ~= nil
end

function WipeOffer.open()
	if offer then
		return
	end
	local endsAt = now() + Config.WIPE_REVIVE_SECONDS
	offer = {
		unpausedEnd = endsAt,
		pausedFor = 0,
		openSince = nil,
		windows = {},
		surrendered = {},
		endsAt = endsAt,
		pausedUntil = 0,
	}
	clearVotes()
	publish()
end

function WipeOffer.close()
	offer = nil
	clearVotes()
	publish()
end

-- Time is up, or everybody left in the server has surrendered.
function WipeOffer.isLost(leaving: Player?): boolean
	local current = offer
	if not current then
		return false
	end
	return now() >= current.endsAt or ReviveRules.allSurrendered(votes(current, leaving))
end

function WipeOffer.surrender(player: Player)
	local current = offer
	if not current then
		return
	end
	current.surrendered[player] = true
	player:SetAttribute(Attr.Player.WipeSurrendered, true)
	publish()
end

-- Remote "ReviveWindow(open)": the player's purchase window opened or closed. It only stops the
-- countdown: what was bought arrives as a receipt.
function WipeOffer.setWindow(player: Player, isWindowOpen: boolean)
	local current = offer
	if not current or (current.windows[player] == true) == isWindowOpen then
		return
	end
	if isWindowOpen then
		current.windows[player] = true
		-- Whoever is paying wants to go on: with their vote still in, the others surrendering would end
		-- the run under the open window.
		current.surrendered[player] = nil
		player:SetAttribute(Attr.Player.WipeSurrendered, false)
		if not current.openSince then
			current.openSince = now()
			reckon(current)
		end
	else
		closeWindow(current, player)
	end
	publish()
end

-- Every frame while it is open: says when the pause ran out with a window still open.
function WipeOffer.step()
	local current = offer
	if current and current.pausedUntil > 0 and now() >= current.pausedUntil then
		reckon(current)
		publish()
	end
end

function WipeOffer.forget(player: Player)
	local current = offer
	if not current then
		return
	end
	closeWindow(current, player)
	current.surrendered[player] = nil
	local _, squad = votes(current, player)
	if squad == 0 then
		offer = nil
	end
	publish(player)
end

function WipeOffer.start(worldInstance: Instance?)
	world = worldInstance
	publish()
end

return WipeOffer
