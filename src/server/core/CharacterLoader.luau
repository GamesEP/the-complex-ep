--!strict
--[[
	The only caller of `LoadCharacterAsync`. A new body takes a moment, and Roblox advises against asking
	for another meanwhile, so whoever asks second waits for the first one's. See docs/revive.md.
]]

local CharacterLoader = {}

-- A load that has not returned by now is taken for lost. Without this limit one that never returns would
-- leave the player with no body until they rejoin.
local LOST_AFTER_SECONDS = 30

type Load = { lostAt: number }

local loads: { [Player]: Load } = setmetatable({}, { __mode = "k" }) :: any
-- Bodies swapped out on purpose. The old humanoid still fires `Died` as it is removed, which mid-run read
-- as a real death: a lone player in god mode lost the run to a respawn.
local replaced: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function CharacterLoader.livingHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

function CharacterLoader.wasReplaced(character: Model): boolean
	return replaced[character] == true
end

-- Yields until the player has a new body. False when the body is one somebody else had already asked for.
-- Errors when Roblox does.
function CharacterLoader.loadAsync(player: Player): boolean
	local hasWaited = false
	local running = loads[player]
	while running and os.clock() < running.lostAt do
		hasWaited = true
		task.wait()
		running = loads[player]
	end
	-- Also after a load taken for lost: its body can be there without the call having returned.
	if not player.Parent or (hasWaited and CharacterLoader.livingHumanoid(player)) then
		return false
	end

	local character = player.Character
	if character then
		replaced[character] = true
	end
	local load: Load = { lostAt = os.clock() + LOST_AFTER_SECONDS }
	loads[player] = load
	local ok, err = pcall(function()
		player:LoadCharacterAsync()
	end)
	if loads[player] == load then
		loads[player] = nil
	end
	if not ok then
		if character and player.Character == character then
			replaced[character] = nil
		end
		error(err, 0)
	end
	return true
end

return CharacterLoader
