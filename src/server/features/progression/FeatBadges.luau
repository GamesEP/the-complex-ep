--!strict
--[[
	The Roblox badge of the Hazañas that have one. It never decides anything: the feat is saved and paid
	first, and a badge that could not be given is tried again the next time the player joins. See
	docs/progression.md.
]]

local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)

local FeatBadges = {}

type Record = (string, string, string, { [string]: any }?) -> ()

local record: Record

-- Asked for in this session, by player and badge key, so nothing is asked twice.
local asked: { [Player]: { [string]: boolean } } = {}

-- Yields. The API refuses a badge the player has, hence the first question.
local function award(player: Player, key: string, badgeId: number)
	local ok, result = pcall(function(): boolean
		return BadgeService:UserHasBadgeAsync(player.UserId, badgeId)
			or not player.Parent
			or BadgeService:AwardBadgeAsync(player.UserId, badgeId)
	end)
	-- Roblox refuses one for a player who has left. They get it when they are back.
	if (not ok or not result) and player.Parent then
		record("progression", "badge-failed", if ok then "Roblox did not award it" else tostring(result), {
			userId = player.UserId,
			badge = key,
		})
	end
end

-- Does not yield. Nothing happens for a feat with no badge, or whose badge does not exist yet.
function FeatBadges.give(player: Player, def: Config.FeatDef)
	local key = def.badgeKey
	local badgeId = if key then Environment.id(key) else 0
	if not key or badgeId == 0 or not player.Parent then
		return
	end
	local keys = asked[player] or {}
	asked[player] = keys
	if not keys[key] then
		keys[key] = true
		task.spawn(award, player, key, badgeId)
	end
end

function FeatBadges.forget(player: Player)
	asked[player] = nil
end

function FeatBadges.start(recordFn: Record)
	record = recordFn
end

return FeatBadges
