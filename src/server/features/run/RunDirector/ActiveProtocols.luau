--!strict
--[[
	The Containment Protocols of the run: which ones the group asked for, and which it is played with
	(docs/run.md). `Protocols` has the rules; `init.luau` says when a run starts.

	What the run uses, the week included, is fixed when it starts. Everything it changes reads the one
	`Modifiers` table from `getModifiers`. If it is not what was asked for, `World.ProtocolNotice` says why.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local ProtocolNotice = require(Shared.features.party.ProtocolNotice)
local Protocols = require(Shared.features.run.Protocols)

local ActiveProtocols = {}

local world: Instance = nil :: any
-- Whether a player's saved profile has them unlocked; false without a ready one.
local hasProtocols: ((Player) -> boolean)? = nil

-- What the next run will ask for. Kept between runs, so the vote to play again keeps them.
local asked: { string } = {}
-- An admin set them: the unlock does not count, and no arrival changes them.
local skipsUnlock = false

local modifiers = Protocols.modifiers({})
local bonus = 0
local trialWeek: number? = nil

local function use(ids: { string }, week: number?)
	modifiers = Protocols.modifiers(ids)
	bonus = Protocols.bonus(ids)
	trialWeek = week
	world:SetAttribute(Attr.World.Protocols, Protocols.encode(ids))
	world:SetAttribute(Attr.World.ProtocolBonus, bonus)
	world:SetAttribute(Attr.World.WeeklyTrial, week ~= nil)
end

local function membersNow(): { ProtocolNotice.Member }
	local members: { ProtocolNotice.Member } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local isUnlocked = hasProtocols ~= nil and hasProtocols(player)
		local standing = ProtocolNotice.standing(isUnlocked, player:GetAttribute(Attr.Player.ProfileStatus))
		table.insert(members, { name = player.DisplayName, standing = standing :: ProtocolNotice.Standing })
	end
	return members
end

-- `text` comes from teleport data, which a client can forge: it is only what they would like.
function ActiveProtocols.ask(text: string?)
	if not skipsUnlock then
		asked = Protocols.parse(text)
	end
end

-- Decides what this run is played with. Everyone's profile must have settled: one that is still
-- loading counts as locked.
function ActiveProtocols.beginRun(difficulty: string)
	local week = Protocols.weekOf(os.time())
	local members = membersNow()
	local ids = Protocols.allowed(asked, {
		week = week,
		difficulty = difficulty,
		allUnlocked = skipsUnlock or ProtocolNotice.blocking(members) == nil,
	})
	use(ids, if Protocols.isWeeklyTrial(ids, week, difficulty) then week else nil)
	local notice = ProtocolNotice.runText(members, asked, ids, week, difficulty)
	world:SetAttribute(Attr.World.ProtocolNotice, if notice then HttpService:JSONEncode(notice) else "")
end

-- No run, no protocols. What was asked for stays.
function ActiveProtocols.clear()
	use({}, nil)
	world:SetAttribute(Attr.World.ProtocolNotice, "")
end

-- Admin: asked for from now on, unlocked or not.
function ActiveProtocols.force(text: string)
	asked = Protocols.parse(text)
	skipsUnlock = true
end

function ActiveProtocols.getModifiers(): Protocols.Modifiers
	return modifiers
end

-- What they add to the payout, as a fraction.
function ActiveProtocols.bonus(): number
	return bonus
end

-- The week whose trial this run is, or nil if it is not one.
function ActiveProtocols.trialWeek(): number?
	return trialWeek
end

-- `hurt` as the enemies get it, so that Sangre Cara covers every hit of theirs and nobody else's.
function ActiveProtocols.raiseEnemyDamage<Options, Result...>(
	hurt: (Player, number, Options) -> Result...
): (Player, number, Options) -> Result...
	return function(player: Player, amount: number, options: Options): Result...
		return hurt(player, amount * modifiers.damageMult, options)
	end
end

function ActiveProtocols.start(dependencies: { world: Instance, hasProtocols: ((Player) -> boolean)? })
	world = dependencies.world
	hasProtocols = dependencies.hasProtocols
	ActiveProtocols.clear()
end

return ActiveProtocols
