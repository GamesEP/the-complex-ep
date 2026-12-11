--!strict
--[[
	Client-owned UI state for the desktop Controls modal (`ControlsModal.luau`).

	Plain Luau Charm store (no Roblox services beyond Charm lookup) so `make test ONLY=ui` asserts
	open/close/toggle transitions offline. The control-scheme settings themselves live on replicated
	Player attributes (`Attr.Player.ControlScheme` et al.), never duplicated here.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local ControlStore = {}

ControlStore.open = Charm.atom(false)

function ControlStore.isOpen(): boolean
	return ControlStore.open()
end

function ControlStore.setOpen(visible: boolean)
	ControlStore.open(visible == true)
end

function ControlStore.toggle(): boolean
	local nextState = not ControlStore.open()
	ControlStore.open(nextState)
	return nextState
end

function ControlStore.close()
	ControlStore.open(false)
end

function ControlStore.selfTest()
	ControlStore.close()
	assert(not ControlStore.isOpen(), "starts closed")
	assert(ControlStore.toggle() == true and ControlStore.isOpen(), "toggle opens modal")
	assert(ControlStore.toggle() == false and not ControlStore.isOpen(), "second toggle closes modal")
	ControlStore.setOpen(true)
	assert(ControlStore.isOpen(), "setOpen(true) opens")
	ControlStore.close()
	assert(not ControlStore.isOpen(), "close resets to false")
end

return ControlStore
