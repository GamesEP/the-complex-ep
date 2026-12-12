--!strict
--[[
	Who counts as staff, in one place, so the flags and the admin-only remotes of both places
	cannot disagree about it.

	`Environment.isStudio()` rather than `RunService:IsStudio()`: they are the same test today, and
	they stop being the same the moment somebody wants a universe where the team has admin. The
	guard is written against the environment so that change is one row in Config rather than a
	grep for IsStudio. See docs/environments.md.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)

local Admin = {}

function Admin.isAdmin(player: Player): boolean
	return Environment.isStudio() or table.find(Config.ADMIN_USER_IDS, player.UserId) ~= nil
end

return Admin
