--!strict
--[[
	Whether the settings window (`ControlsModal.luau`) is open and on which tab.

	Plain Luau Charm store (no Roblox services beyond Charm lookup) so `make test ONLY=ui` asserts its
	transitions offline. The settings themselves live on replicated Player attributes, never here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local ControlStore = {}

export type Tab = "controls" | "audio" | "graphics"

ControlStore.TABS = { "controls", "audio", "graphics" } :: { Tab }

ControlStore.open = Charm.atom(false)
ControlStore.tab = Charm.atom("controls" :: Tab)

function ControlStore.isOpen(): boolean
	return ControlStore.open()
end

-- The control schemes are for a keyboard and a mouse, so with touch it opens on the next tab.
function ControlStore.toggle(touch: boolean)
	local opening = not ControlStore.open()
	if opening then
		ControlStore.tab(if touch then "audio" else "controls")
	end
	ControlStore.open(opening)
end

function ControlStore.close()
	ControlStore.open(false)
end

function ControlStore.selectTab(tab: Tab)
	ControlStore.tab(tab)
end

function ControlStore.stepTab(delta: number)
	local tabs = ControlStore.TABS
	local index = table.find(tabs, ControlStore.tab()) or 1
	ControlStore.selectTab(tabs[(index - 1 + delta) % #tabs + 1])
end

function ControlStore.selfTest()
	ControlStore.close()
	assert(not ControlStore.isOpen(), "starts closed")
	ControlStore.toggle(false)
	assert(ControlStore.isOpen() and ControlStore.tab() == "controls", "opens on the controls")
	ControlStore.stepTab(1)
	assert(ControlStore.tab() == "audio", "steps to the next tab")
	ControlStore.stepTab(1)
	assert(ControlStore.tab() == "graphics", "and to the last one")
	ControlStore.stepTab(1)
	assert(ControlStore.tab() == "controls", "and round to the first one")
	ControlStore.stepTab(-1)
	assert(ControlStore.tab() == "graphics", "and back")
	ControlStore.toggle(false)
	assert(not ControlStore.isOpen(), "a second toggle closes it")

	ControlStore.selectTab("controls")
	ControlStore.toggle(true)
	assert(ControlStore.tab() == "audio", "on touch it opens where there is something to change")
	ControlStore.close()
	ControlStore.toggle(false)
	assert(ControlStore.tab() == "controls", "each opening starts on its own tab")
	ControlStore.close()
end

return ControlStore
