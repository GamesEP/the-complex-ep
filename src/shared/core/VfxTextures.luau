--!strict
--[[
	Pure resolver for greyscale VFX textures declared in `Config.VFX_TEXTURES`.

	Mirrors `CombatAudio.resolveId`: callers pass `Assets.id(spec.file)` so this module stays 100%
	pure and testable offline under `make test`. Once `make sync-assets` uploads the PNGs to
	GamesEP, every texture resolves to its uploaded Roblox asset URI; before upload (`id == 0`),
	callers get `isUploaded = false` plus the documented Studio fallback so effects stay clean and
	legible rather than showing blank white quads.
]]

local Config = require(script.Parent.Config)

local VfxTextures = {}

export type TextureSpec = {
	file: string,
	fallback: string,
	flipbookGrid: number?,
}

export type ResolvedTexture = {
	uri: string,
	isUploaded: boolean,
	useFlipbook: boolean,
}

function VfxTextures.spec(key: string): TextureSpec?
	return if Config.VFX_TEXTURES then Config.VFX_TEXTURES[key] else nil
end

-- Pure resolver (deterministic given `uploadedId` so `make test` validates offline).
function VfxTextures.resolveSpec(spec: TextureSpec?, uploadedId: number?): ResolvedTexture
	if not spec then
		return { uri = "", isUploaded = false, useFlipbook = false }
	end
	if type(uploadedId) == "number" and uploadedId > 0 then
		return {
			uri = `rbxassetid://{uploadedId}`,
			isUploaded = true,
			useFlipbook = (spec.flipbookGrid or 0) > 1,
		}
	end
	return {
		uri = spec.fallback or "",
		isUploaded = false,
		-- Built-in fallback sprites (`smoke_main.dds`) are single frames, never flipbook atlases.
		useFlipbook = false,
	}
end

function VfxTextures.resolve(key: string, uploadedId: number?): ResolvedTexture
	return VfxTextures.resolveSpec(VfxTextures.spec(key), uploadedId)
end

--=============================================================================
-- Self test
--=============================================================================

function VfxTextures.selfTest()
	local uploaded = VfxTextures.resolveSpec(
		{ file = "vfx-smoke-flipbook.png", fallback = "rbxasset://textures/particles/smoke_main.dds", flipbookGrid = 4 },
		123456789
	)
	assert(uploaded.uri == "rbxassetid://123456789", "uploaded texture must resolve to rbxassetid URI")
	assert(uploaded.isUploaded == true, "uploaded texture sets isUploaded = true")
	assert(uploaded.useFlipbook == true, "uploaded flipbook enables flipbook mode")

	local fallback = VfxTextures.resolveSpec(
		{ file = "vfx-smoke-flipbook.png", fallback = "rbxasset://textures/particles/smoke_main.dds", flipbookGrid = 4 },
		0
	)
	assert(fallback.uri == "rbxasset://textures/particles/smoke_main.dds", "un-uploaded texture uses fallback URI")
	assert(fallback.isUploaded == false, "un-uploaded texture sets isUploaded = false")
	assert(fallback.useFlipbook == false, "single-frame fallback disables flipbook slicing")

	local missing = VfxTextures.resolveSpec(nil, 0)
	assert(missing.uri == "" and not missing.isUploaded, "missing spec resolves safely to empty")

	for key, spec in pairs(Config.VFX_TEXTURES) do
		assert(
			type(spec.file) == "string" and string.sub(spec.file, -4) == ".png",
			`VFX_TEXTURES.{key} must point to a .png`
		)
		local r = VfxTextures.resolve(key, 0)
		assert(type(r.uri) == "string", `VfxTextures.resolve({key}) returns a string URI`)
	end
end

return VfxTextures
