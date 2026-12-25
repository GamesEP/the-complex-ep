--!strict
--[[
	What each player did this run, for the title they get at the end of it (RP-31). Each counter is
	reported by the one place that already decides the event, through the functions the Run's wiring
	injects; `RunTitles` decides who gets which title. RunDirector says when a run begins and ends.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local RunTitles = require(Shared.features.run.RunTitles)

local RunTally = {}

local tallies: { [Player]: RunTitles.Counters } = {}

function RunTally.add(player: Player, counter: RunTitles.Counter, amount: number)
	-- A hit still in flight can report after its owner left, and nothing would forget them again.
	if not player.Parent then
		return
	end
	local tally = tallies[player]
	if not tally then
		tally = RunTitles.none()
		tallies[player] = tally
	end
	tally[counter] += amount
end

-- Health an enemy lost. With no attacker (a hazard, a poison whose caster left) it is nobody's.
function RunTally.addDamage(attacker: Player?, lost: number, isBoss: boolean)
	if not attacker then
		return
	end
	RunTally.add(attacker, "damage", lost)
	if isBoss then
		RunTally.add(attacker, "bossDamage", lost)
	end
end

-- A new run: nobody has done anything, and last run's titles come off.
function RunTally.reset()
	table.clear(tallies)
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.RunTitle, nil)
	end
end

function RunTally.forget(player: Player)
	tallies[player] = nil
end

-- The run ended: everyone still here gets their title.
function RunTally.publish()
	local counters: { [number]: RunTitles.Counters } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		counters[player.UserId] = tallies[player] or RunTitles.none()
	end
	local titles = RunTitles.pick(counters)
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute(Attr.Player.RunTitle, titles[player.UserId])
	end
end

return RunTally
