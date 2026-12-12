local AssetIds = require(script.AssetIds)
local RunContent = require(script.RunContent)

local Assets = {}

-- Looks up a file from assets/ in the manifest `make sync-assets` writes. Returns 0 when
-- the file has not been uploaded yet, which every caller treats as "no media": better a
-- silent gun than a crash on a fresh clone.
function Assets.id(fileName: string): number
	local entry = AssetIds[fileName]
	if type(entry) ~= "table" then
		return 0
	end
	return tonumber(entry.assetId) or 0
end

export type RunContent = { image: { string }, mesh: { string }, sound: { string } }

local function uris(set: { [string]: boolean }): { string }
	local list: { string } = {}
	for id in set do
		table.insert(list, `rbxassetid://{id}`)
	end
	table.sort(list)
	return list
end

--[[
	Every content URI a Run will ask a client for, by kind: the meshes and textures inside its
	models and maps (`RunContent.json`, written by `make run-content`) and the media uploaded
	from `assets/`. The Lobby warms these while a party forms (`client/features/travel/
	RunPreloader`, docs/places.md). By kind because a bare URI is preloaded as an image, which
	fails for everything else. Sorted, so the order is the same on every client.
]]
function Assets.runContent(): RunContent
	local manifest = RunContent :: { image: { string }, mesh: { string } }
	local image: { [string]: boolean } = {}
	local mesh: { [string]: boolean } = {}
	local sound: { [string]: boolean } = {}
	for _, id in manifest.image do
		image[id] = true
	end
	for _, id in manifest.mesh do
		mesh[id] = true
	end
	for _, entry in AssetIds :: { [string]: any } do
		if type(entry) == "table" and type(entry.assetId) == "string" and tonumber(entry.assetId) then
			if entry.type == "Audio" then
				sound[entry.assetId] = true
			else
				image[entry.assetId] = true
			end
		end
	end
	return { image = uris(image), mesh = uris(mesh), sound = uris(sound) }
end

return Assets
