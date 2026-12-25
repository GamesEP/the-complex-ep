--!strict
--[[
	The preferences the player has moved and the server has not confirmed yet. The saved ones are the
	replicated attributes and are never copied here: what is shown is those with this on top, so a
	slider does not jump back between the end of a drag and the server's answer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local PreferenceDraft = {}

export type Patch = { [string]: any }

PreferenceDraft.values = Charm.atom({} :: Patch)

local unsent: { [string]: boolean } = {}

function PreferenceDraft.set(patch: Patch)
	local values = table.clone(PreferenceDraft.values())
	for field, value in pairs(patch) do
		values[field] = value
		unsent[field] = true
	end
	PreferenceDraft.values(values)
end

-- What is still to be sent, once.
function PreferenceDraft.take(): Patch?
	if next(unsent) == nil then
		return nil
	end
	local patch: Patch = {}
	for field in pairs(unsent) do
		patch[field] = PreferenceDraft.values()[field]
	end
	table.clear(unsent)
	return patch
end

-- The server published `saved`. Any other value is the answer to an older patch.
function PreferenceDraft.settle(field: string, saved: any)
	if unsent[field] or PreferenceDraft.values()[field] ~= saved then
		return
	end
	local values = table.clone(PreferenceDraft.values())
	values[field] = nil
	PreferenceDraft.values(values)
end

function PreferenceDraft.reset()
	table.clear(unsent)
	PreferenceDraft.values({})
end

function PreferenceDraft.selfTest()
	PreferenceDraft.reset()
	assert(PreferenceDraft.take() == nil, "nothing moved, nothing to send")

	PreferenceDraft.set({ musicVolume = 0.8 })
	PreferenceDraft.set({ musicVolume = 0.5, reducedVfx = true })
	local patch = PreferenceDraft.take()
	assert(patch and patch.musicVolume == 0.5 and patch.reducedVfx == true, "one patch with the last value of each")
	assert(PreferenceDraft.take() == nil, "and it is sent once")
	assert(PreferenceDraft.values().musicVolume == 0.5, "what was sent still shows until the server confirms it")

	-- The player goes on dragging before the first patch is confirmed.
	PreferenceDraft.set({ musicVolume = 0.3 })
	PreferenceDraft.settle("musicVolume", 0.5)
	assert(PreferenceDraft.values().musicVolume == 0.3, "the answer to an older patch does not move the slider")
	PreferenceDraft.settle("musicVolume", 0.3)
	local rest = PreferenceDraft.take()
	assert(rest and rest.musicVolume == 0.3, "a value that was not sent is not confirmed by a coincidence")
	PreferenceDraft.settle("musicVolume", 0.3)
	assert(PreferenceDraft.values().musicVolume == nil, "a confirmed value is read from the attribute again")
	assert(PreferenceDraft.values().reducedVfx == true, "and only that one")
	PreferenceDraft.reset()
end

return PreferenceDraft
