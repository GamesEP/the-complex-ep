--!strict
--[[
	The Hazañas on the server (roadmap RP-32). The Run tells it what happens; it keeps who fell and how
	many runs in a row the group has played, and grants what `Feats` says was met. The Lobby starts it
	only for the badges of what is already saved. See docs/progression.md.

	A profile that is not ready earns nothing, and nothing is kept for later.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Text = require(Shared.core.Text)
local Feats = require(Shared.features.progression.Feats)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)

local FeatBadges = require(script.Parent.FeatBadges)
local ProgressionService = require(script.Parent.ProgressionService)

local FeatService = {}

type ProfileData = ProfileSchema.ProfileData
type Deps = {
	readProfile: (Player) -> ProfileData?,
	updateProfile: (Player, (ProfileData) -> ()) -> boolean,
	-- Cenizas that went into a profile, and what it has after them.
	onEarned: ((Player, "feat", string, number, number) -> ())?,
	record: (string, string, string, { [string]: any }?) -> (),
}

local deps: Deps

-- Somebody was downed or died: in this run, and since the current room began.
local hasRunFall = false
local hasRoomFall = false
-- This run is already in the streak. An admin jump can finish the same one twice.
local isRunCounted = false
local streak: Feats.Streak = { group = "", runs = 0 }
-- Their leaving can end the run while they are still in `Players`.
local leaving: Player? = nil

-- Who is taking part in the run, downed or not.
local function present(): { Player }
	local list: { Player } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= leaving and player:GetAttribute(Attr.Player.ReturnTrip) ~= "going" then
			table.insert(list, player)
		end
	end
	return list
end

local function grant(player: Player, ids: { string })
	local profile = deps.readProfile(player)
	if not profile then
		return
	end
	local outcome = Feats.advance(profile, ids)
	if not outcome.isChanged then
		return
	end
	local balance = profile.progression.currency
	-- One update for all of it: Cenizas saved without their mark would be paid again.
	local applied = deps.updateProfile(player, function(data)
		data.featRevives = outcome.featRevives
		data.progression.currency += outcome.cenizas
		for _, def in ipairs(outcome.earned) do
			data.feats[def.id] = true
		end
	end)
	if not applied then
		return
	end
	ProgressionService.publish(player)
	for _, def in ipairs(outcome.earned) do
		deps.record("progression", "feat-earned", def.id, { userId = player.UserId, amount = def.reward })
		local args =
			{ title = Text.msg(`feat.{def.id}.title`), reward = def.reward, currency = Text.msg("currency.name") }
		Remotes.RunNotice:FireClient(player, Text.msg("run.featDone", args))
		FeatBadges.give(player, def)
		balance += def.reward
		if deps.onEarned then
			deps.onEarned(player, "feat", def.id, def.reward, balance)
		end
	end
end

-- Each in its own thread: an error with one player must not cost the others, nor stop the run.
local function grantAll(players: { Player }, ids: { string })
	if #ids > 0 then
		for _, player in ipairs(players) do
			task.spawn(grant, player, ids)
		end
	end
end

-- A new run, or none. The streak goes on.
function FeatService.beginRun()
	hasRunFall = false
	hasRoomFall = false
	isRunCounted = false
end

function FeatService.beginRoom()
	hasRoomFall = false
end

-- Somebody was downed, or died without being downed (the void, a reset).
function FeatService.onFall()
	hasRunFall = true
	hasRoomFall = true
end

function FeatService.onBossDefeated(boss: string)
	local players = present()
	grantAll(players, Feats.ofBoss(boss, #players, hasRoomFall))
end

function FeatService.onFloorCleared(floor: number)
	grantAll(present(), Feats.ofFloor(floor))
end

-- Won or lost by playing: one that an admin command ends is not reported.
function FeatService.onRunFinished(isWon: boolean, difficulty: string)
	local players = present()
	if not isRunCounted then
		isRunCounted = true
		local userIds: { number } = {}
		for _, player in ipairs(players) do
			table.insert(userIds, player.UserId)
		end
		streak = Feats.nextStreak(streak, userIds)
	end
	grantAll(
		players,
		Feats.ofRun({
			isWon = isWon,
			difficulty = difficulty,
			present = #players,
			hasFallen = hasRunFall,
			streak = streak.runs,
		})
	)
end

-- `rescuer` got a teammate up by standing next to them.
function FeatService.onRescue(rescuer: Player)
	grantAll({ rescuer }, Feats.ofRevive())
end

-- The badges of what they had already done: some were earned before the badge existed.
local function giveSavedBadges(player: Player)
	local profile = deps.readProfile(player)
	if profile then
		for _, def in ipairs(Config.FEATS) do
			if profile.feats[def.id] then
				FeatBadges.give(player, def)
			end
		end
	end
end

local function onPlayer(player: Player)
	player:GetAttributeChangedSignal(Attr.Player.ProfileStatus):Connect(function()
		giveSavedBadges(player)
	end)
	-- It may have turned `ready` before we were watching.
	giveSavedBadges(player)
end

-- In the Run, before `ReviveService.forget`, which can end the run.
function FeatService.forget(player: Player)
	leaving = player
	FeatBadges.forget(player)
end

function FeatService.start(dependencies: Deps)
	deps = dependencies
	FeatBadges.start(dependencies.record)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end
end

return FeatService
