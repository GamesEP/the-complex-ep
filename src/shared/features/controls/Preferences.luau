--!strict
--[[
	The person's sound and picture settings, on every device: what is valid, what the defaults are
	and how a partial patch lands (docs/controls.md). The server saves them beside the control
	scheme, and the window reads them back from the replicated attributes.
]]

local Attr = require(script.Parent.Parent.Parent.core.Attr)
local Config = require(script.Parent.Parent.Parent.core.Config)

local Preferences = {}

export type Values = {
	musicVolume: number,
	sfxVolume: number,
	screenShake: number,
	reducedVfx: boolean,
	sceneShadows: boolean,
	enemyShadows: boolean,
	reducedGround: boolean,
}

-- Which replicated attribute each field is published on.
Preferences.ATTRIBUTES = {
	musicVolume = Attr.Player.MusicVolume,
	sfxVolume = Attr.Player.SfxVolume,
	screenShake = Attr.Player.ScreenShake,
	reducedVfx = Attr.Player.ReducedVfx,
	sceneShadows = Attr.Player.SceneShadows,
	enemyShadows = Attr.Player.EnemyShadows,
	reducedGround = Attr.Player.ReducedGround,
}

-- NaN fails both comparisons, and a client can send one.
local function fraction(value: any, current: number): number
	if type(value) == "number" and value >= 0 and value <= 1 then
		return value
	end
	return current
end

local function switch(value: any, current: boolean): boolean
	return if type(value) == "boolean" then value else current
end

function Preferences.defaults(): Values
	return {
		musicVolume = Config.DEFAULT_MUSIC_VOLUME,
		sfxVolume = Config.DEFAULT_SFX_VOLUME,
		screenShake = Config.DEFAULT_SCREEN_SHAKE,
		reducedVfx = Config.DEFAULT_REDUCED_VFX,
		sceneShadows = Config.DEFAULT_SCENE_SHADOWS,
		enemyShadows = Config.DEFAULT_ENEMY_SHADOWS,
		reducedGround = Config.DEFAULT_REDUCED_GROUND,
	}
end

-- Applies a partial patch field by field. A malformed field keeps the current value: a client that
-- sends NaN must not turn its own music back on.
function Preferences.merge(base: Values, patch: any): Values
	if type(patch) ~= "table" then
		return table.clone(base)
	end
	return {
		musicVolume = fraction(patch.musicVolume, base.musicVolume),
		sfxVolume = fraction(patch.sfxVolume, base.sfxVolume),
		screenShake = fraction(patch.screenShake, base.screenShake),
		reducedVfx = switch(patch.reducedVfx, base.reducedVfx),
		sceneShadows = switch(patch.sceneShadows, base.sceneShadows),
		enemyShadows = switch(patch.enemyShadows, base.enemyShadows),
		reducedGround = switch(patch.reducedGround, base.reducedGround),
	}
end

function Preferences.sanitize(raw: any): Values
	return Preferences.merge(Preferences.defaults(), raw)
end

-- `attributes` is what `Player:GetAttributes()` returns, or any table keyed the same way.
function Preferences.fromAttributes(attributes: { [string]: any }): Values
	local raw: { [string]: any } = {}
	for field, name in pairs(Preferences.ATTRIBUTES) do
		raw[field] = attributes[name]
	end
	return Preferences.sanitize(raw)
end

-- The nearest value a slider can rest on. Counted in whole steps, so presses do not pile up an error.
function Preferences.step(value: number): number
	local steps = math.round(1 / Config.PREFERENCE_STEP)
	return math.round(math.clamp(value, 0, 1) * steps) / steps
end

--=============================================================================
-- Self test
--=============================================================================

local function testSaved()
	local fresh = Preferences.sanitize(nil)
	assert(fresh.musicVolume == 1 and fresh.sfxVolume == 1, "nobody starts muted")
	assert(fresh.screenShake == 1 and fresh.reducedVfx == false, "nobody starts with lighter effects")
	assert(
		fresh.sceneShadows and fresh.enemyShadows and not fresh.reducedGround,
		"nobody starts with a plainer picture"
	)

	-- A table saved before these fields existed, or with only one of them.
	local old = Preferences.sanitize({ scheme = "mouseAim", musicVolume = 0.5 })
	assert(old.musicVolume == 0.5, "a saved value survives")
	assert(old.sfxVolume == 1 and old.screenShake == 1 and old.reducedVfx == false, "a missing one takes the default")
	assert(old.sceneShadows and old.enemyShadows, "a save from before the graphics tab keeps its shadows")
end

local function testPatch()
	local current = Preferences.sanitize({ musicVolume = 0.4, sfxVolume = 0, reducedVfx = true })
	for _, junk in { 0 / 0, math.huge, -1, 1.01, "1" } :: { any } do
		local after = Preferences.merge(current, { musicVolume = junk, reducedVfx = junk })
		assert(after.musicVolume == 0.4, `{junk} is not a volume, so the current one stays`)
		assert(after.reducedVfx == true, `{junk} is not a switch, so the current one stays`)
	end
	assert(Preferences.merge(current, "junk").musicVolume == 0.4, "a patch that is not a table changes nothing")

	local after = Preferences.merge(current, { screenShake = 0 })
	assert(after.screenShake == 0 and after.sfxVolume == 0, "a patch changes only the field it names")
	assert(current.screenShake == 1, "merge never changes its base")

	-- The switches that are on by default are the ones a patch turns off.
	local plain = Preferences.merge(current, { sceneShadows = false, enemyShadows = 0 })
	assert(plain.sceneShadows == false, "false is a value, not a missing one")
	assert(plain.enemyShadows == true, "a number is not a switch")
end

local function testStep()
	assert(Preferences.step(0.524) == 0.5, "to the nearest 0.05")
	assert(Preferences.step(0.526) == 0.55, "to the nearest 0.05, upwards")
	assert(Preferences.step(1.2) == 1 and Preferences.step(-0.3) == 0, "never past an end")
	-- Twenty presses must land exactly on the end, not at 0.99999.
	local value = 0
	for _ = 1, 20 do
		value = Preferences.step(value + Config.PREFERENCE_STEP)
	end
	assert(value == 1, "steps do not pile up an error")
end

local function testAttributes()
	local read = Preferences.fromAttributes({ [Attr.Player.SfxVolume] = 0.25, [Attr.Player.ReducedVfx] = true })
	assert(read.sfxVolume == 0.25 and read.reducedVfx == true, "each field reads its own attribute")
	assert(read.musicVolume == 1, "an attribute that has not arrived reads as the default")
end

function Preferences.selfTest()
	testSaved()
	testPatch()
	testStep()
	testAttributes()
end

return Preferences
