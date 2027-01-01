--!strict
--[[
	Which timed effects are running on the player: the buffs and debuffs, as one number with a bit for each
	`Buffs.SPECS` entry, and the stun. The HUD's clock writes them every frame and they only change as one
	starts or ends, so only what is running is mounted, and rendered at those edges alone; what moves in it
	is a binding. See docs/ui-architecture.md, "A screen with zones".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local BuffStore = {}

BuffStore.running = Charm.atom(0)
BuffStore.isStunned = Charm.atom(false)

function BuffStore.with(mask: number, index: number): number
	return bit32.bor(mask, bit32.lshift(1, index - 1))
end

function BuffStore.has(mask: number, index: number): boolean
	return bit32.btest(mask, bit32.lshift(1, index - 1))
end

function BuffStore.count(mask: number): number
	local count = 0
	while mask ~= 0 do
		count += 1
		-- Without its lowest bit.
		mask = bit32.band(mask, mask - 1)
	end
	return count
end

function BuffStore.set(mask: number)
	if BuffStore.running() ~= mask then
		BuffStore.running(mask)
	end
end

function BuffStore.setStunned(isStunned: boolean)
	if BuffStore.isStunned() ~= isStunned then
		BuffStore.isStunned(isStunned)
	end
end

function BuffStore.selfTest()
	local mask = BuffStore.with(BuffStore.with(0, 1), 10)
	assert(BuffStore.has(mask, 1) and BuffStore.has(mask, 10), "the first and the last buff are running")
	assert(not BuffStore.has(mask, 2), "and no other is")
	assert(BuffStore.count(mask) == 2 and BuffStore.count(0) == 0, "which makes two")
	assert(BuffStore.with(mask, 1) == mask, "a buff already running changes nothing")
end

return BuffStore
