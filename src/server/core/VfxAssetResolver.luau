--!strict
--[[
	Resolves uploaded Open Cloud `Decal` IDs in `Config.VFX_TEXTURES` to their underlying full-res
	Roblox `Image` content URIs (`rbxassetid://<imageId>`) once on server boot and replicates them
	via attributes on `ReplicatedStorage` (`VfxImage_<key>`).

	Why: `scripts/sync-assets.sh` uploads PNGs as Open Cloud `Decal` assets, which return a Decal
	asset ID. `ParticleEmitter.Texture`, `Texture.Texture`, `Beam.Texture`, `Trail.Texture`, and
	`ImageLabel.Image` require the underlying Image asset ID at runtime. `InsertService:LoadAsset`
	is server-only, so resolving once here guarantees crisp full-res textures on every client.
]]

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Assets = require(Shared.core.Assets)
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)

local VfxAssetResolver = {}

function VfxAssetResolver.start()
	local textures = Config.VFX_TEXTURES
	if type(textures) ~= "table" then
		return
	end
	for key, spec in pairs(textures) do
		local decalId = Assets.id(spec.file)
		if decalId > 0 then
			task.spawn(function()
				local ok, container = pcall(function()
					return InsertService:LoadAsset(decalId)
				end)
				local resolved: string? = nil
				if ok and container then
					local decal = container:FindFirstChildOfClass("Decal")
					if decal and decal.Texture ~= "" then
						resolved = decal.Texture
					end
					container:Destroy()
				end
				-- Fallback thumbnail endpoint if `InsertService:LoadAsset` cannot load the Decal
				-- in an offline/unpermissioned Studio session so textures still render cleanly.
				if not resolved then
					resolved = `rbxthumb://type=Asset&id={decalId}&w=420&h=420`
				end
				ReplicatedStorage:SetAttribute(Attr.vfxImage(key), resolved)
			end)
		end
	end
end

return VfxAssetResolver
