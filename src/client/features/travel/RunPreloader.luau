--!strict
--[[
	Warms the Run's content while the player is still in the Lobby.

	A teleport is two waits: Roblox starting the destination server, which nothing here can
	shorten, and this client downloading what that place shows. The second one is the long one on
	a phone, and it does not have to happen during the trip — the content cache belongs to the
	client, not to the place, so a mesh fetched in the Lobby is already there in the Run.

	Low priority by construction: it starts after the Lobby has settled, works in small batches,
	and yields between them. See docs/places.md.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(ReplicatedStorage:WaitForChild("Shared").core.Assets)

local RunPreloader = {}

-- Long enough for the Lobby's own room and UI to finish loading first.
local START_DELAY_SECONDS = 4
-- Small, so one slow asset holds up a dozen requests rather than the whole list.
local BATCH_SIZE = 12

local started = false

-- `PreloadAsync` reads a bare string as an image, so each id rides in an instance whose class
-- says what it is. Never parented: they exist to be handed to the preloader and dropped.
local function carriers(): { Instance }
	local content = Assets.runContent()
	local list: { Instance } = {}
	for _, uri in content.mesh do
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = uri
		table.insert(list, mesh)
	end
	for _, uri in content.image do
		local decal = Instance.new("Decal")
		decal.Texture = uri
		table.insert(list, decal)
	end
	for _, uri in content.sound do
		local sound = Instance.new("Sound")
		sound.SoundId = uri
		table.insert(list, sound)
	end
	return list
end

function RunPreloader.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		task.wait(START_DELAY_SECONDS)
		local list = carriers()
		for first = 1, #list, BATCH_SIZE do
			local batch = table.move(list, first, math.min(first + BATCH_SIZE - 1, #list), 1, {})
			-- A failed fetch is not this module's to report: the Run asks for the same asset
			-- again and is the one that would notice.
			pcall(function()
				ContentProvider:PreloadAsync(batch)
			end)
			task.wait()
		end
	end)
end

return RunPreloader
