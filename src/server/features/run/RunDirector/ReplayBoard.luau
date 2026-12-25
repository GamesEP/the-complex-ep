--!strict
--[[
	The live vote at the end of a run: who is in it, what they answered, and what happens with the
	result (docs/run.md). `ReplayVote` has the rules; `init.luau` opens and closes the board with
	`RunState`, and is the only one that starts a run.

	Whoever is on their way home (`ReturnTrip` = "going") is not in the vote. If their trip fails for
	good they are back in it with no answer, so there is always a way on from the result screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local ReplayVote = require(Shared.features.run.ReplayVote)

local ReplayBoard = {}

export type Context = {
	setEndsAt: (serverTime: number) -> (),
	-- One trip for all of them. False where there is no Lobby to go to.
	sendHome: (players: { Player }) -> boolean,
	-- Starts the next run, or does nothing if it cannot start yet: it is asked again every step.
	launch: () -> (),
	-- Back to the Run's own start screen.
	reset: () -> (),
}

local ctx: Context = nil :: any

-- Nil while the run is not over.
local vote: ReplayVote.State? = nil
-- The vote has a result with somebody staying, and the leavers are being waited for.
local isDeparting = false
-- By user id: when the wait for each leaver began. Kept if their trip fails and they ask again, so
-- asking again and again does not hold the others here.
local goingSince: { [number]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

function ReplayBoard.init(context: Context)
	ctx = context
end

local function isGoing(player: Player): boolean
	return player:GetAttribute(Attr.Player.ReturnTrip) == "going"
end

local function setChoice(player: Player, choice: "" | ReplayVote.Choice)
	player:SetAttribute(Attr.Player.ReplayChoice, choice)
end

local function publishDeadline()
	local endsAt = if vote and not isDeparting then vote.endsAt else nil
	ctx.setEndsAt(endsAt or 0)
end

-- Not at the launch: a trip that failed just before it still has to be told, and the next run is
-- where that player reads it (`ReturnNotice`).
local function forgetFailedTrip(player: Player)
	if player:GetAttribute(Attr.Player.ReturnTrip) == "failed" then
		player:SetAttribute(Attr.Player.ReturnTrip, "")
	end
end

local function begin()
	isDeparting = false
	table.clear(goingSince)
	local asked: { number } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if isGoing(player) then
			setChoice(player, "leave")
		else
			setChoice(player, "")
			table.insert(asked, player.UserId)
		end
	end
	vote = ReplayVote.open(asked, now())
end

-- The run is over. Does nothing if the vote is already open.
function ReplayBoard.open()
	if not vote then
		for _, player in ipairs(Players:GetPlayers()) do
			forgetFailedTrip(player)
		end
		begin()
		publishDeadline()
	end
end

-- A run starts, or the Run goes back to its start screen.
function ReplayBoard.close()
	if vote then
		vote = nil
		isDeparting = false
		for _, player in ipairs(Players:GetPlayers()) do
			setChoice(player, "")
		end
	end
	publishDeadline()
end

-- Who joined, left the server, set off for the Lobby, or is back from a trip that failed.
local function withMembersOfNow(state: ReplayVote.State, t: number): ReplayVote.State
	local here: { [number]: boolean } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if not isGoing(player) then
			here[player.UserId] = true
			if not table.find(state.order, player.UserId) then
				state = ReplayVote.join(state, player.UserId, t)
				setChoice(player, "")
			end
		end
	end
	for _, userId in ipairs(state.order) do
		if not here[userId] then
			state = ReplayVote.remove(state, userId)
		end
	end
	return state
end

local function applyResult(result: ReplayVote.Result)
	local leavers: { Player } = {}
	for _, userId in ipairs(result.leave) do
		local player = Players:GetPlayerByUserId(userId)
		if player then
			setChoice(player, "leave")
			table.insert(leavers, player)
		end
	end
	local canLeave = #leavers == 0 or ctx.sendHome(leavers)
	if #result.again > 0 then
		-- With no Lobby to go to, the leavers are simply in the next run.
		isDeparting = true
	elseif canLeave then
		begin()
	else
		ctx.reset()
	end
end

local function stepDeparture(state: ReplayVote.State, t: number)
	local stayers = 0
	local waits: { number } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if isGoing(player) then
			goingSince[player.UserId] = goingSince[player.UserId] or t
			table.insert(waits, goingSince[player.UserId])
		elseif state.choices[player.UserId] == "again" then
			stayers += 1
		end
	end
	local verdict = ReplayVote.departure(stayers, waits, t)
	if verdict == "launch" then
		ctx.launch()
	elseif verdict == "reopen" then
		begin()
	end
end

-- Every frame, and right after an answer so that a solo player's acts at once.
function ReplayBoard.step()
	if not vote then
		return
	end
	local t = now()
	vote = withMembersOfNow(vote, t)
	if not isDeparting then
		local result = ReplayVote.resolve(vote, t)
		if result then
			applyResult(result)
		end
	end
	if vote and isDeparting then
		stepDeparture(vote, t)
	end
	publishDeadline()
end

-- A player's answer. On their way home already, they have none to give.
function ReplayBoard.choose(player: Player, choice: ReplayVote.Choice)
	if not vote or isGoing(player) then
		return
	end
	local state = withMembersOfNow(vote, now())
	local answered, leaveNow = ReplayVote.choose(state, player.UserId, choice)
	-- Once there is a result, the next run is about to start: leaving cannot wait for another vote.
	if leaveNow or (isDeparting and choice == "leave") then
		-- With no Lobby to go to, whatever they had answered stands.
		if not ctx.sendHome({ player }) then
			return
		end
		answered = ReplayVote.remove(answered, player.UserId)
	elseif choice == "again" then
		forgetFailedTrip(player)
	end
	vote = answered
	setChoice(player, choice)
	ReplayBoard.step()
end

return ReplayBoard
