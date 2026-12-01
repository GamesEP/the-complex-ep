local Players = game:GetService("Players")

--[[
	One counter per player per channel per second. Everything a client can ask the server for
	is metered — the ones that end in a DataStore write above all, or one client looping a
	remote at frame rate decides whether anybody else's session gets saved.
]]

local RateLimiter = {}

local actions: { [Player]: { [string]: { n: number, t: number } } } = {}

-- The seam the selfTest swaps, because it cannot wait a real second. An upvalue rather than a
-- field on RateLimiter, so every remote on the hot path pays nothing for it.
local clock: () -> number = os.clock

function RateLimiter.allow(player: Player, channel: string, perSecond: number): boolean
	local channels = actions[player]
	if not channels then
		-- Created on first use rather than on join, so a remote fired in the joining window
		-- is metered instead of dropped — the bucket is the defence, not the registration.
		channels = {}
		actions[player] = channels
	end
	local now = clock()
	local bucket = channels[channel]
	if not bucket or now - bucket.t >= 1 then
		bucket = { n = 0, t = now }
		channels[channel] = bucket
	end
	bucket.n += 1
	return bucket.n <= perSecond
end

Players.PlayerRemoving:Connect(function(player)
	actions[player] = nil
end)

-- Run offline by the `server-core` suite (docs/testing.md). Restores the clock and forgets its
-- stand-in players whatever happens, so it leaves nothing behind in a live module either.
function RateLimiter.selfTest()
	local t = 100
	local a: Player = {} :: any
	local b: Player = {} :: any
	clock = function(): number
		return t
	end

	local ok, err = pcall(function()
		local allow = RateLimiter.allow
		assert(allow(a, "Attack", 3), "1 of 3 is under the limit")
		assert(allow(a, "Attack", 3), "2 of 3 is under the limit")
		assert(allow(a, "Attack", 3), "3 of 3 is at the limit, and allowed")
		assert(not allow(a, "Attack", 3), "4 of 3 is over the limit")
		t = 100.999
		assert(not allow(a, "Attack", 3), "still the same window just short of a second")

		assert(allow(a, "Dash", 1), "another channel has its own count")
		assert(not allow(a, "Dash", 1), "and its own limit")
		assert(allow(b, "Attack", 3), "another player has their own count")

		t = 101
		assert(allow(a, "Attack", 3), "a second after the window opened, a new one starts")
		assert(allow(a, "Attack", 3), "and counts from zero")
		assert(allow(a, "Attack", 3), "up to the limit again")
		assert(not allow(a, "Attack", 3), "and refuses past it again")
	end)

	clock = os.clock
	actions[a] = nil
	actions[b] = nil
	if not ok then
		error(err, 0)
	end
end

return RateLimiter
