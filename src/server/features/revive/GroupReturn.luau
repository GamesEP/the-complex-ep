--!strict
--[[
	The members a group revive has to give a new body, because they really died (the void, a reset), and
	what happens to the revive if none of them gets it: it goes back to whoever spent it. See
	docs/revive.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local CharacterLoader = require(script.Parent.Parent.Parent.core.CharacterLoader)

local GroupReturn = {}

export type Dependencies = {
	-- A new body for a player who died, in the room. Yields.
	respawnAsync: (Player) -> (),
	-- Gets up a player whose body is alive.
	standUp: (Player) -> (),
	-- Leaves one who comes with the revive already given back as a new room would.
	arrive: (Player) -> (),
	-- No body came in time.
	onFailed: (Player) -> (),
	-- True when a body that came too late can still get up: a run is going on, with no countdown open.
	canStandLate: () -> boolean,
	-- Puts one revive back in the player's profile. The second player is the one leaving, if it is that.
	giveBack: (Player, Player?) -> (),
}

-- One use of a group revive. Settled once somebody got up or it was given back, so that neither can
-- happen after the other, nor twice.
type Revival = { payer: Player, isSettled: boolean, isGivenBack: boolean }

local deps: Dependencies
local returning: { [Player]: Revival } = {}
-- Raised by `cancel`: a body asked for in an earlier run is none of this one's business.
local runCount = 0

local function giveBack(revival: Revival, leaving: Player?)
	if not revival.isSettled then
		revival.isSettled = true
		revival.isGivenBack = true
		deps.giveBack(revival.payer, leaving)
	end
end

local function giveBackIfNobodyComes(revival: Revival, leaving: Player?)
	for _, other in returning do
		if other == revival then
			return
		end
	end
	giveBack(revival, leaving)
end

-- True when the player got up.
local function finish(player: Player, revival: Revival): boolean
	returning[player] = nil
	if CharacterLoader.livingHumanoid(player) then
		revival.isSettled = true
		-- They asked to leave and got it back, but are still here: not the revive and its effect too.
		if revival.isGivenBack and player == revival.payer then
			deps.arrive(player)
		else
			deps.standUp(player)
		end
		return true
	end
	-- Before `onFailed`, which opens the countdown again: the button there needs the revive back.
	giveBackIfNobodyComes(revival)
	deps.onFailed(player)
	return false
end

-- Yields, for ever if Roblox never answers: the limit runs apart.
local function bringBack(player: Player, revival: Revival)
	local isLate = false
	local ownRun = runCount
	local function isWaiting(): boolean
		return returning[player] == revival
	end

	-- Enemies see the body before the load returns. `standUp` cuts this down to its own seconds.
	local arrival = player.CharacterAdded:Connect(function(character)
		if isWaiting() then
			local untilAt = workspace:GetServerTimeNow() + Config.WIPE_REVIVE_BODY_SECONDS
			character:SetAttribute(Attr.Character.ReviveImmuneUntil, untilAt)
		end
	end)
	task.delay(Config.WIPE_REVIVE_BODY_SECONDS, function()
		if isWaiting() then
			isLate = not finish(player, revival)
		end
	end)

	while isWaiting() do
		local ok, err = pcall(function()
			deps.respawnAsync(player)
		end)
		if not ok then
			warn(`group revive: {player.Name} got no new body: {err}`)
		end
		if CharacterLoader.livingHumanoid(player) then
			break
		end
		task.wait(Config.WIPE_REVIVE_BODY_RETRY_SECONDS)
	end
	arrival:Disconnect()

	if isWaiting() then
		finish(player, revival)
	elseif
		isLate
		and ownRun == runCount
		and not returning[player]
		and player.Parent
		and CharacterLoader.livingHumanoid(player)
		and deps.canStandLate()
	then
		if revival.isGivenBack then
			deps.arrive(player)
		else
			deps.standUp(player)
		end
	end
end

function GroupReturn.isReturning(player: Player): boolean
	return returning[player] ~= nil
end

-- `hasSomeoneUp`: another member got up at once, so the revive is well spent whatever happens here.
function GroupReturn.begin(payer: Player, dead: { Player }, hasSomeoneUp: boolean)
	local revival: Revival = { payer = payer, isSettled = hasSomeoneUp, isGivenBack = false }
	-- All of them before the first load, or one failing at once would think it was the only one.
	for _, player in ipairs(dead) do
		returning[player] = revival
	end
	for _, player in ipairs(dead) do
		task.spawn(bringBack, player, revival)
	end
end

-- For whoever is about to go: their profile closes with them, or passes to the next server, before it is
-- known whether anybody gets up. In doubt, they keep the revive.
function GroupReturn.settleLeaver(player: Player)
	for _, revival in returning do
		if revival.payer == player then
			giveBack(revival, player)
		end
	end
end

function GroupReturn.forget(player: Player)
	local own = returning[player]
	returning[player] = nil
	if own then
		giveBackIfNobodyComes(own, player)
	end
	GroupReturn.settleLeaver(player)
end

-- The run is over or starts again, and whoever was on their way back is its business now.
function GroupReturn.cancel()
	runCount += 1
	local unfinished = table.clone(returning)
	table.clear(returning)
	for _, revival in unfinished do
		giveBack(revival)
	end
end

function GroupReturn.start(dependencies: Dependencies)
	deps = dependencies
end

return GroupReturn
