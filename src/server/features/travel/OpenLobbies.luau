--!strict
--[[
	Which Lobby servers are still open. Each Lobby keeps its own id in a MemoryStore, and a Run looks
	there before it sends a group home: a Lobby everybody has left closes, and a teleport to a closed
	server fails in front of the player. See docs/places.md#the-way-back.
]]

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Environment = require(Shared.core.Environment)

local OpenLobbies = {}

type Record = (string, string, string, { [string]: any }?) -> ()

local STORE_NAME = "OpenLobbies"

-- Keeps this server listed until it closes. If it dies without closing, its entry expires.
function OpenLobbies.announce(record: Record)
	-- Studio cannot teleport, and its server id is no use to anybody.
	if game.GameId == 0 or Environment.isStudio() then
		return
	end
	local store = MemoryStoreService:GetHashMap(STORE_NAME)
	local isClosing = false
	task.spawn(function()
		while not isClosing do
			local ok, err = pcall(function()
				store:SetAsync(game.JobId, true, Config.OPEN_LOBBY_EXPIRES_SECONDS)
			end)
			if not ok then
				record("travel", "lobby-not-listed", tostring(err))
			end
			task.wait(Config.OPEN_LOBBY_REFRESH_SECONDS)
		end
	end)
	game:BindToClose(function()
		isClosing = true
		pcall(function()
			store:RemoveAsync(game.JobId)
		end)
	end)
end

-- Yields. True only when the list was read and that server is not on it: with no answer, the
-- teleport itself finds out.
function OpenLobbies.isClosed(jobId: string): boolean
	local ok, value = pcall(function()
		return MemoryStoreService:GetHashMap(STORE_NAME):GetAsync(jobId)
	end)
	return ok and value == nil
end

return OpenLobbies
