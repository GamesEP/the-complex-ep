--!strict
--[[
	Where this player's purchase of a group revive is, and what the revive button of the wipe screen
	reads. See docs/revive.md.

	"bought" lasts until the wipe closes: accepting the purchase is not having it, and the window is
	reported as open until the receipt revives the group.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.core.Text)

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)

local RevivePurchase = {}

export type Phase = "idle" | "window" | "bought"
export type Slot = {
	label: string,
	-- What a press does; "none" while a purchase is on its way.
	action: "use" | "buy" | "none",
}

-- Somebody else in the group; `saved` is how many group revives they have.
export type Teammate = { userId: number, name: string, saved: number }

RevivePurchase.phase = Charm.atom("idle" :: Phase)
-- The last window of this wipe closed without a purchase: cancelled, or Roblox could not open it.
RevivePurchase.isFailed = Charm.atom(false)

-- Which purchase is the current one: a window can outlive the wipe it was opened in.
local current = 0

function RevivePurchase.begin(): number
	current += 1
	RevivePurchase.isFailed(false)
	RevivePurchase.phase("window")
	return current
end

-- The window of purchase `id` closed. True when the server has to be told, so the countdown goes on.
function RevivePurchase.finish(id: number, isAccepted: boolean): boolean
	if id ~= current then
		return false
	end
	RevivePurchase.isFailed(not isAccepted)
	RevivePurchase.phase(if isAccepted then "bought" else "idle")
	return not isAccepted
end

-- The wipe is over.
function RevivePurchase.reset()
	current += 1
	RevivePurchase.isFailed(false)
	RevivePurchase.phase("idle")
end

-- Nil draws no button. A saved revive goes first, and needs no offer: it is already paid.
function RevivePurchase.slot(saved: number, offer: { price: number?, isOffered: boolean }, phase: Phase): Slot?
	if phase == "window" then
		return { label = Text.t("revive.buying"), action = "none" }
	elseif saved > 0 then
		return { label = Text.t("revive.useSaved", { n = saved }), action = "use" }
	elseif phase == "bought" then
		return { label = Text.t("revive.delivering"), action = "none" }
	elseif offer.isOffered then
		return { label = Text.t("revive.buy", { price = offer.price }), action = "buy" }
	end
	return nil
end

-- What to read when a teammate can revive the group for free and this player cannot; nil otherwise.
-- With several, the lowest id, so the name does not change while it is read.
function RevivePurchase.teammateText(saved: number, teammates: { Teammate }): string?
	local best: Teammate? = nil
	for _, teammate in ipairs(teammates) do
		if saved <= 0 and teammate.saved > 0 and (not best or teammate.userId < best.userId) then
			best = teammate
		end
	end
	return if best then Text.t("revive.teammateHas", { name = best.name }) else nil
end

local function testPurchase()
	local phase = RevivePurchase.phase
	local first = RevivePurchase.begin()
	assert(phase() == "window", "open")
	assert(RevivePurchase.finish(first, false) and phase() == "idle", "cancelled: the countdown goes on")
	assert(RevivePurchase.isFailed(), "and the screen says so")
	local second = RevivePurchase.begin()
	assert(not RevivePurchase.isFailed(), "until the next try")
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
	check("the price is Roblox's", 0, offer, "idle", "Revivir al grupo · 10 R$", "buy")
	check("a saved one goes first", 2, offer, "idle", "Usar revivir guardado (2)", "use")
	check("and works with no offer", 1, none, "idle", "Usar revivir guardado (1)", "use")
	check("one window at a time", 0, offer, "window", "Comprando…", "none")
	check("not bought twice while it arrives", 0, offer, "bought", "Entregando…", "none")
	check("one that could not be used at once", 1, offer, "bought", "Usar revivir guardado (1)", "use")
end

local function testTeammate()
	local ana = { userId = 1, name = "Ana", saved = 0 }
	local beto = { userId = 2, name = "Beto", saved = 1 }
	local caro = { userId = 3, name = "Caro", saved = 2 }
	local text = RevivePurchase.teammateText
	assert(text(0, { caro, ana, beto }) == "Beto tiene un revivir guardado.", "one name, whatever the order")
	assert(text(1, { beto }) == nil, "with one of your own, yours is the button")
	assert(text(0, { ana }) == nil and text(0, {}) == nil, "nobody has one")
end

function RevivePurchase.selfTest()
	testPurchase()
	testSlot()
	testTeammate()
end

return RevivePurchase
