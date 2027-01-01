--!strict
--[[
	What the skill tree screen is showing and which purchase it is waiting for (roadmap RP-08).
	What the player owns is not here: that is the `Owned...` attributes.

	The server never answers a refused purchase, so a purchase that is not owned in time is given up
	and said to have failed.

	On a compact screen a selection is a second step, and `deselect` goes back from it. `last` outlives
	that, and `lastScroll` with it, so the list comes back where the player left it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charm = require(ReplicatedStorage:WaitForChild("Packages").charm)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.core.Config)
local Progression = require(Shared.features.progression.Progression)

local ProgressionStore = {}

export type Tab = "tree" | "ability" | "perk" | "feat"
export type Pending = { kind: Progression.PurchaseKind, id: string, at: number }
-- How the purchase in flight, or the last one given up, looks from one item.
export type Standing = "none" | "busy" | "waiting" | "failed" | "bought"

ProgressionStore.TABS = { "tree", "ability", "perk", "feat" } :: { Tab }
ProgressionStore.PURCHASE_TIMEOUT_SECONDS = 4

local FIRST_BRANCH: string = Config.TREE_BRANCHES[1].id

ProgressionStore.open = Charm.atom(false)
ProgressionStore.tab = Charm.atom("tree" :: Tab)
ProgressionStore.branch = Charm.atom(FIRST_BRANCH)
ProgressionStore.selected = Charm.atom(nil :: string?)
ProgressionStore.pending = Charm.atom(nil :: Pending?)
ProgressionStore.failed = Charm.atom(nil :: string?)
-- What was just bought, until something else is selected.
ProgressionStore.bought = Charm.atom(nil :: string?)
ProgressionStore.last = Charm.atom(nil :: string?)
-- How far down the list was when `last` was pressed, in design units.
ProgressionStore.lastScroll = Charm.atom(0)

local function clearSelection()
	ProgressionStore.selected(nil)
	ProgressionStore.failed(nil)
	ProgressionStore.bought(nil)
	ProgressionStore.last(nil)
	ProgressionStore.lastScroll(0)
end

-- What `selectBranch` takes, in the order the screen offers them.
function ProgressionStore.branchIds(): { string }
	local ids: { string } = {}
	for _, branch in ipairs(Config.TREE_BRANCHES) do
		table.insert(ids, branch.id)
	end
	return ids
end

function ProgressionStore.setOpen(isOpen: boolean)
	ProgressionStore.open(isOpen)
	if not isOpen then
		clearSelection()
		ProgressionStore.pending(nil)
	end
end

function ProgressionStore.selectTab(tab: Tab)
	ProgressionStore.tab(tab)
	clearSelection()
end

function ProgressionStore.stepTab(delta: number)
	local tabs = ProgressionStore.TABS
	local index = table.find(tabs, ProgressionStore.tab()) or 1
	ProgressionStore.selectTab(tabs[(index - 1 + delta) % #tabs + 1])
end

function ProgressionStore.selectBranch(branchId: string)
	ProgressionStore.branch(branchId)
	clearSelection()
end

function ProgressionStore.select(id: string, scroll: number?)
	ProgressionStore.selected(id)
	ProgressionStore.last(id)
	ProgressionStore.lastScroll(scroll or 0)
	-- Kept for the item it is about: the player may have been looking at another one when it failed.
	if ProgressionStore.failed() ~= id then
		ProgressionStore.failed(nil)
	end
	if ProgressionStore.bought() ~= id then
		ProgressionStore.bought(nil)
	end
end

function ProgressionStore.deselect()
	ProgressionStore.selected(nil)
end

-- False while another purchase is in flight, and then nothing may be sent.
function ProgressionStore.beginPurchase(kind: Progression.PurchaseKind, id: string, now: number): boolean
	if ProgressionStore.pending() then
		return false
	end
	ProgressionStore.failed(nil)
	ProgressionStore.bought(nil)
	ProgressionStore.pending({ kind = kind, id = id, at = now })
	return true
end

function ProgressionStore.settle(owned: (kind: Progression.PurchaseKind, id: string) -> boolean, now: number)
	local pending: Pending? = ProgressionStore.pending()
	if not pending then
		return
	end
	if owned(pending.kind, pending.id) then
		ProgressionStore.pending(nil)
		ProgressionStore.bought(pending.id)
	elseif now - pending.at >= ProgressionStore.PURCHASE_TIMEOUT_SECONDS then
		ProgressionStore.pending(nil)
		ProgressionStore.failed(pending.id)
	end
end

function ProgressionStore.standing(
	pending: Pending?,
	failed: string?,
	bought: string?,
	kind: Progression.PurchaseKind,
	id: string
): Standing
	if pending then
		return if pending.kind == kind and pending.id == id then "busy" else "waiting"
	end
	return if failed == id then "failed" elseif bought == id then "bought" else "none"
end

function ProgressionStore.reset()
	ProgressionStore.setOpen(false)
	ProgressionStore.tab("tree" :: Tab)
	ProgressionStore.branch(FIRST_BRANCH)
end

--=============================================================================
-- Self test
--=============================================================================

local function testNavigation()
	ProgressionStore.reset()
	assert(ProgressionStore.open() == false, "starts closed")
	assert(ProgressionStore.branch() == Config.TREE_BRANCHES[1].id, "starts on the first branch")

	local ids = ProgressionStore.branchIds()
	assert(#ids == #Config.TREE_BRANCHES, "every branch is offered")
	for index, id in ids do
		assert(id == Config.TREE_BRANCHES[index].id, "and by its id")
	end

	ProgressionStore.setOpen(true)
	assert(ProgressionStore.open() == true, "opens")
	ProgressionStore.stepTab(-1)
	assert(ProgressionStore.tab() == "feat", "left of the first tab is the last")
	ProgressionStore.stepTab(1)
	assert(ProgressionStore.tab() == "tree", "right of the last tab is the first")

	ProgressionStore.select("vitality_1")
	assert(ProgressionStore.selected() == "vitality_1", "selects")
	ProgressionStore.selectBranch("guard")
	assert(ProgressionStore.branch() == "guard" and ProgressionStore.selected() == nil, "a branch clears the selection")
	ProgressionStore.select("guard_1", 120)
	ProgressionStore.deselect()
	assert(ProgressionStore.selected() == nil and ProgressionStore.last() == "guard_1", "back remembers where it was")
	assert(ProgressionStore.lastScroll() == 120, "and how far down the list was")
	ProgressionStore.select("guard_1")
	ProgressionStore.selectTab("ability")
	assert(ProgressionStore.last() == nil and ProgressionStore.lastScroll() == 0, "a tab starts from its top")
	assert(ProgressionStore.tab() == "ability" and ProgressionStore.selected() == nil, "so does a tab")
	ProgressionStore.select("taunt")
	ProgressionStore.stepTab(1)
	assert(ProgressionStore.selected() == nil, "and stepping to one")
end

local function testPurchase()
	local function nothing(): boolean
		return false
	end
	ProgressionStore.reset()
	ProgressionStore.setOpen(true)
	ProgressionStore.select("vitality_1")
	assert(ProgressionStore.beginPurchase("node", "vitality_1", 100), "the first press buys")
	assert(not ProgressionStore.beginPurchase("node", "vitality_1", 100.1), "the second press does not")
	assert(not ProgressionStore.beginPurchase("perk", "reroll_1", 100.1), "nor does another item's button")

	ProgressionStore.settle(function(kind, id)
		return kind == "node" and id == "vitality_1"
	end, 101)
	assert(ProgressionStore.pending() == nil and ProgressionStore.failed() == nil, "owned: done, and nothing failed")
	assert(ProgressionStore.bought() == "vitality_1", "and it says what was bought")

	assert(ProgressionStore.beginPurchase("ability", "taunt", 200), "and the next one can start")
	assert(ProgressionStore.bought() == nil, "the last one is old news then")
	ProgressionStore.settle(nothing, 203.9)
	assert(ProgressionStore.pending() ~= nil and ProgressionStore.failed() == nil, "3.9 s is still in time")
	ProgressionStore.settle(nothing, 204)
	assert(ProgressionStore.pending() == nil and ProgressionStore.failed() == "taunt", "at 4 s it did not go through")
	ProgressionStore.settle(nothing, 300)
	assert(ProgressionStore.failed() == "taunt", "with nothing in flight there is nothing to settle")

	ProgressionStore.select("taunt")
	assert(ProgressionStore.failed() == "taunt", "coming back to the item still says so")
	ProgressionStore.select("bulwark")
	assert(ProgressionStore.failed() == nil, "another item does not")

	ProgressionStore.beginPurchase("ability", "taunt", 400)
	ProgressionStore.settle(nothing, 404)
	assert(ProgressionStore.beginPurchase("ability", "taunt", 405), "a failed purchase can be tried again")
	assert(ProgressionStore.failed() == nil, "and trying again is not a failure")

	ProgressionStore.setOpen(false)
	assert(ProgressionStore.selected() == nil and ProgressionStore.pending() == nil, "closing forgets both")
	ProgressionStore.beginPurchase("ability", "taunt", 500)
	ProgressionStore.settle(nothing, 504)
	ProgressionStore.setOpen(false)
	assert(ProgressionStore.failed() == nil, "and what failed")
end

local function testStanding()
	local standing = ProgressionStore.standing
	local pending: Pending = { kind = "node", id = "vitality_1", at = 0 }
	assert(standing(nil, nil, nil, "node", "vitality_1") == "none", "nothing in flight")
	assert(standing(pending, nil, nil, "node", "vitality_1") == "busy", "the item being bought is busy")
	assert(standing(pending, nil, nil, "node", "guard_1") == "waiting", "another item waits, and is not busy")
	assert(standing(nil, "vitality_1", nil, "node", "vitality_1") == "failed", "the item that failed says so")
	assert(standing(nil, "vitality_1", nil, "node", "guard_1") == "none", "and only that one")
	assert(standing(nil, nil, "vitality_1", "node", "vitality_1") == "bought", "the one just bought says so")
end

function ProgressionStore.selfTest()
	testNavigation()
	testPurchase()
	testStanding()
	ProgressionStore.reset()
end

return ProgressionStore
