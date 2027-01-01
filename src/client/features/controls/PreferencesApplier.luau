--!strict
--[[
	Makes the saved sound and picture preferences happen, and saves the ones the player moves.

	The setters come from the place wiring, because the camera and the sounds belong to other modules.
	See docs/controls.md, "Sound and picture".
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)
local Preferences = require(Shared.features.controls.Preferences)

local PreferenceDraft = require(script.Parent.stores.PreferenceDraft)

local PreferencesApplier = {}

type Setters = {
	setMusic: (number) -> (),
	setSfx: (number) -> (),
	setShake: (number) -> (),
	setReducedVfx: (boolean) -> (),
	setReducedGround: (boolean) -> (),
	-- The Lobby has no enemies.
	setEnemyShadows: ((boolean) -> ())?,
}
type Listener = (Preferences.Values) -> ()

local setters: Setters? = nil
local listeners: { [Listener]: boolean } = {}
local sendToken = 0
local lastSentAt = -math.huge

-- The replicated values, read once and then only when one of them changes: a drag asks on every step.
local saved: Preferences.Values? = nil
-- What is shown now, and what each setter was last given.
local current: Preferences.Values? = nil
local applied: { [string]: any } = {}

local function readSaved(): Preferences.Values
	local values = saved or Preferences.fromAttributes(Players.LocalPlayer:GetAttributes())
	saved = values
	return values
end

-- What the player sees and hears: the saved values, with what is not confirmed yet on top.
function PreferencesApplier.shown(): Preferences.Values
	local values = current or Preferences.merge(readSaved(), PreferenceDraft.values())
	current = values
	return values
end

local function setShadows(isOn: boolean)
	-- Both places are lit with shadows, so on is what they had.
	Lighting.GlobalShadows = isOn
end

-- Only the fields that moved reach their setter: some walk every enemy or every emitter.
local function apply()
	current = nil
	local values = PreferencesApplier.shown()
	local given = setters
	if not given then
		return
	end
	local moved = false
	local function put<T>(field: string, value: T, set: ((T) -> ())?)
		if applied[field] == value then
			return
		end
		applied[field] = value
		moved = true
		if set then
			set(value)
		end
	end
	put("musicVolume", values.musicVolume, given.setMusic)
	put("sfxVolume", values.sfxVolume, given.setSfx)
	put("screenShake", values.screenShake, given.setShake)
	put("reducedVfx", values.reducedVfx, given.setReducedVfx)
	put("reducedGround", values.reducedGround, given.setReducedGround)
	put("enemyShadows", values.enemyShadows, given.setEnemyShadows)
	put("sceneShadows", values.sceneShadows, setShadows)
	if moved then
		for listener in pairs(listeners) do
			listener(values)
		end
	end
end

-- Calls `listener` now and on every change, until the function it returns is called.
function PreferencesApplier.watch(listener: Listener): () -> ()
	listeners[listener] = true
	listener(PreferencesApplier.shown())
	return function()
		listeners[listener] = nil
	end
end

-- Applies a change without saving it: a drag calls this on every step.
function PreferencesApplier.preview(patch: { [string]: any })
	PreferenceDraft.set(patch)
	apply()
end

-- Saves what was previewed, in one patch. Never sooner than the last one allows, or the server's
-- rate limit would drop it without a word.
function PreferencesApplier.commit(delay: number?)
	sendToken += 1
	local token = sendToken
	local wait = math.max(delay or 0, lastSentAt + Config.PREFERENCE_SEND_DELAY - os.clock())
	local function send()
		if token ~= sendToken then
			return
		end
		local patch = PreferenceDraft.take()
		if patch then
			lastSentAt = os.clock()
			Remotes.SetControlSettings:FireServer(patch)
		end
	end
	if wait > 0 then
		task.delay(wait, send)
	else
		send()
	end
end

function PreferencesApplier.start(deps: Setters)
	setters = deps
	local player = Players.LocalPlayer
	for field, name in pairs(Preferences.ATTRIBUTES) do
		player:GetAttributeChangedSignal(name):Connect(function()
			saved = nil
			PreferenceDraft.settle(field, player:GetAttribute(name))
			apply()
		end)
	end
	apply()
end

return PreferencesApplier
