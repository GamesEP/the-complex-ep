--!strict
--[[
	Where this player's purchase of a group revive is, and what the revive button of the wipe screen
	reads. See docs/revive.md.

	"bought" lasts until the wipe closes: accepting the purchase is not having it, and the window is
	reported as open until the receipt revives the group.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local RevivePurchase = {}

export type Phase = "idle" | "window" | "bought"
export type Slot = {
	label: string,
	-- What a press does; "none" while a purchase is on its way.
	action: "use" | "buy" | "none",
}

RevivePurchase.phase = Charm.atom("idle" :: Phase)

-- Which purchase is the current one: a window can outlive the wipe it was opened in.
local current = 0

function RevivePurchase.begin(): number
	current += 1
	RevivePurchase.phase("window")
	return current
end

-- The window of purchase `id` closed. True when the server has to be told, so the countdown goes on.
function RevivePurchase.finish(id: number, isAccepted: boolean): boolean
	if id ~= current then
		return false
	end
	RevivePurchase.phase(if isAccepted then "bought" else "idle")
	return not isAccepted
end

-- The wipe is over.
function RevivePurchase.reset()
	current += 1
	RevivePurchase.phase("idle")
end

-- Nil draws no button. A saved revive goes first, and needs no offer: it is already paid.
function RevivePurchase.slot(saved: number, offer: { price: number?, isOffered: boolean }, phase: Phase): Slot?
	if phase == "window" then
		return { label = "COMPRANDO…", action = "none" }
	elseif saved > 0 then
		return { label = `USAR REVIVIR GUARDADO ({saved})`, action = "use" }
	elseif phase == "bought" then
		return { label = "ENTREGANDO…", action = "none" }
	elseif offer.isOffered then
		return { label = `REVIVIR AL GRUPO · {offer.price} R$`, action = "buy" }
	end
	return nil
end

local function testPurchase()
	local phase = RevivePurchase.phase
	local first = RevivePurchase.begin()
	assert(phase() == "window", "open")
	assert(RevivePurchase.finish(first, false) and phase() == "idle", "cancelled: the countdown goes on")
	local second = RevivePurchase.begin()
	assert(not RevivePurchase.finish(second, true) and phase() == "bought", "bought: stopped until it arrives")
	RevivePurchase.reset()
	assert(phase() == "idle", "the wipe is over")

	local old = RevivePurchase.begin()
	RevivePurchase.reset()
	RevivePurchase.begin()
	assert(not RevivePurchase.finish(old, false), "a window from an earlier wipe says nothing about this one")
	assert(phase() == "window", "and this one's is still open")
	RevivePurchase.reset()
end

local function testSlot()
	local none = { price = nil, isOffered = false }
	local offer = { price = 10, isOffered = true }
	local function check(name: string, saved: number, given: any, phase: Phase, label: string?, action: string?)
		local slot = RevivePurchase.slot(saved, given, phase)
		assert((slot and slot.label) == label and (slot and slot.action) == action, name)
	end
	check("nothing to offer: no button", 0, none, "idle", nil, nil)
	check("the price is Roblox's", 0, offer, "idle", "REVIVIR AL GRUPO · 10 R$", "buy")
	check("a saved one goes first", 2, offer, "idle", "USAR REVIVIR GUARDADO (2)", "use")
	check("and works with no offer", 1, none, "idle", "USAR REVIVIR GUARDADO (1)", "use")
	check("one window at a time", 0, offer, "window", "COMPRANDO…", "none")
	check("not bought twice while it arrives", 0, offer, "bought", "ENTREGANDO…", "none")
	check("one that could not be used at once", 1, offer, "bought", "USAR REVIVIR GUARDADO (1)", "use")
end

function RevivePurchase.selfTest()
	testPurchase()
	testSlot()
end

return RevivePurchase
