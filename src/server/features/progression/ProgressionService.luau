--!strict
--[[
	Cenizas on the server, in both places: pays a run into the saved profile, sells unlocks in the
	Lobby, and publishes the balance, what is owned and the run's breakdown as player attributes.
	What a run pays and what may be bought are `Progression`'s rules. See docs/progression.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)
local Progression = require(Shared.features.progression.Progression)

local Telemetry = require(script.Parent.Parent.Parent.core.Net.Telemetry)

local ProgressionService = {}

type ProfileData = ProfileSchema.ProfileData
type Record = (string, string, string, { [string]: any }?) -> ()
type Deps = {
	readProfile: (Player) -> ProfileData?,
	updateProfile: (Player, (ProfileData) -> ()) -> boolean,
	-- What this player's run pays on top: the group's blessing and their own boost.
	extrasFor: ((Player) -> Progression.Extras)?,
	-- Only the Lobby sells, so only it says whether buying is switched off (`PROGRESSION_PURCHASES`).
	canBuy: ((Player) -> boolean)?,
	-- Cenizas that went in or out of a profile, and what it has after them.
	onEarned: ((Player, "run" | "trial", string, number, number) -> ())?,
	onSpent: ((Player, Progression.PurchaseKind, string, number, number) -> ())?,
	record: Record,
}

local deps: Deps

-- What this run has paid each user id. By id, not Player, so someone who drops and reconnects is
-- not paid again; that is also why there is no `forget`.
local ledger: { [number]: Progression.Paid } = {}
-- The run total `run-paid` last recorded, so leaving from the result screen does not repeat it.
local recorded: { [number]: number } = {}
-- The newest payment made to everyone, for a player whose profile turns ready after it was made.
local latest: { totals: Progression.RunTotals, final: boolean, trialWeek: number? }? = nil

-- Whether this player has won a run, which unlocks the Containment Protocols. A profile that is not
-- ready counts as not having them.
function ProgressionService.hasProtocols(player: Player): boolean
	local data = deps.readProfile(player)
	return data ~= nil and data.clears > 0
end

-- What the profile has, as attributes. Without a ready one it writes only `HasProtocols`: an absent
-- balance must not read as 0.
function ProgressionService.publish(player: Player)
	player:SetAttribute(Attr.Player.HasProtocols, ProgressionService.hasProtocols(player))
	local data = deps.readProfile(player)
	if not data then
		return
	end
	player:SetAttribute(Attr.Player.TrialPaidWeek, data.weeklyTrial)
	local progression = data.progression
	player:SetAttribute(Attr.Player.Currency, progression.currency)
	player:SetAttribute(Attr.Player.OwnedNodes, Progression.encodeIds(progression.nodes))
	player:SetAttribute(Attr.Player.OwnedAbilities, Progression.encodeIds(progression.abilities))
	player:SetAttribute(Attr.Player.OwnedPerks, Progression.encodeIds(progression.perks))
	player:SetAttribute(Attr.Player.Feats, Progression.encodeIds(data.feats))
	player:SetAttribute(Attr.Player.FeatRevives, data.featRevives)
end

-- `total` includes the `trial`, so the lines on the result screen add up to it.
local function publishEarnings(player: Player, payout: Progression.Payout?, trial: number?, total: number?)
	player:SetAttribute(Attr.Player.RunEarnedEnemies, if payout then payout.enemies else nil)
	player:SetAttribute(Attr.Player.RunEarnedRooms, if payout then payout.rooms else nil)
	player:SetAttribute(Attr.Player.RunEarnedFloors, if payout then payout.floors else nil)
	player:SetAttribute(Attr.Player.RunEarnedBosses, if payout then payout.bosses else nil)
	player:SetAttribute(Attr.Player.RunEarnedProtocols, if payout then payout.protocols else nil)
	player:SetAttribute(Attr.Player.RunEarnedBlessing, if payout then payout.blessing else nil)
	player:SetAttribute(Attr.Player.RunEarnedBoost, if payout then payout.boost else nil)
	player:SetAttribute(Attr.Player.RunEarnedTrial, trial)
	player:SetAttribute(Attr.Player.RunEarnedTotal, total)
end

-- A new run: nobody has been paid for it yet.
function ProgressionService.beginRun()
	table.clear(ledger)
	table.clear(recorded)
	latest = nil
	for _, player in Players:GetPlayers() do
		publishEarnings(player, nil, nil, nil)
	end
end

-- `before` is the balance they are added to.
local function reportEarned(player: Player, before: number, due: Progression.Due)
	local onEarned = deps.onEarned
	if not onEarned then
		return
	end
	if due.run > 0 then
		onEarned(player, "run", "run", due.run, before + due.run)
	end
	if due.trial > 0 then
		onEarned(player, "trial", "weekly_trial", due.trial, before + due.run + due.trial)
	end
end

-- Pays what `totals`, the whole run so far, is worth beyond what the run already paid. Safe to
-- repeat. `final` says the run is over for this player, which is when it is recorded. `trialWeek` is
-- the week whose trial the run is, if it is one.
local function pay(player: Player, totals: Progression.RunTotals, final: boolean, trialWeek: number?)
	local profile = deps.readProfile(player)
	if not profile then
		return
	end
	local userId = player.UserId
	local extras = if deps.extrasFor then deps.extrasFor(player) else nil
	local due = Progression.due(totals, extras, trialWeek, profile.weeklyTrial, ledger[userId])
	if due.run > 0 or due.trial > 0 or due.isNewWin then
		local before = profile.progression.currency
		-- One update for all of it: Cenizas saved without their week would be paid again.
		local applied = deps.updateProfile(player, function(data)
			data.progression.currency += due.run + due.trial
			if trialWeek and due.trial > 0 then
				data.weeklyTrial = trialWeek
			end
			if due.isNewWin then
				data.clears += 1
			end
		end)
		if not applied then
			return
		end
		ledger[userId] = due.after
		ProgressionService.publish(player)
		reportEarned(player, before, due)
	end

	local after = due.after
	local trial = if after.trial > 0 then after.trial else nil
	local total = after.run + after.trial
	publishEarnings(player, due.payout, trial, total)
	if final and recorded[userId] ~= total then
		recorded[userId] = total
		deps.record("progression", "run-paid", "a run was paid", {
			userId = userId,
			amount = due.run + due.trial,
			total = total,
			trial = trial,
		})
	end
end

-- Pays everyone for the run so far. Each in its own thread: an error paying one player must not
-- cost the others, nor leave the run stuck in a cleared room.
function ProgressionService.payRun(totals: Progression.RunTotals, final: boolean, trialWeek: number?)
	latest = { totals = totals, final = final, trialWeek = trialWeek }
	for _, player in Players:GetPlayers() do
		task.spawn(pay, player, totals, final, trialWeek)
	end
end

-- Pays one player who is leaving. Not `latest`: the run goes on for the others.
function ProgressionService.payLeaver(player: Player, totals: Progression.RunTotals, trialWeek: number?)
	task.spawn(pay, player, totals, true, trialWeek)
end

local function purchase(player: Player, remote: string, kind: Progression.PurchaseKind, id: string)
	if deps.canBuy and not deps.canBuy(player) then
		Telemetry.reject(player, remote, "paused")
		return
	end
	local profile = deps.readProfile(player)
	if not profile then
		Telemetry.reject(player, remote, "unsaved")
		return
	end
	-- Checked before `update`, where a refusal would be an error and read as a bug in the caller.
	local why = Progression.refusal(profile.progression, kind, id)
	if why then
		Telemetry.reject(player, remote, why)
		return
	end

	local cost: number? = nil
	local balance = 0
	local applied = deps.updateProfile(player, function(data)
		local after = Progression.buy(data.progression, kind, id)
		if after then
			cost = data.progression.currency - after.currency
			balance = after.currency
			-- Field by field: replacing the table would drop what a newer build added to it.
			for key, value in after :: any do
				(data.progression :: any)[key] = value
			end
		end
	end)
	if not applied or not cost then
		Telemetry.reject(player, remote, "unsaved")
		return
	end
	ProgressionService.publish(player)
	deps.record("progression", "bought", `{kind} {id}`, {
		userId = player.UserId,
		kind = kind,
		id = id,
		cost = cost,
	})
	if deps.onSpent then
		deps.onSpent(player, kind, id, cost, balance)
	end
end

-- Remote "BuyTreeNode(id)". The contract serves the three from the Lobby only.
function ProgressionService.buyTreeNode(player: Player, id: string)
	purchase(player, "BuyTreeNode", "node", id)
end

-- Remote "BuyUnlockable(id)": an ability for the run's upgrade pool.
function ProgressionService.buyUnlockable(player: Player, id: string)
	purchase(player, "BuyUnlockable", "ability", id)
end

-- Remote "BuyPerk(id)".
function ProgressionService.buyPerk(player: Player, id: string)
	purchase(player, "BuyPerk", "perk", id)
end

-- What `killer`'s skill tree adds to the drop chance of their kill (0 when there is none).
function ProgressionService.dropBonus(killer: Player?): number
	return if killer then PermanentStats.of(killer).dropChance else 0
end

-- The profile's status changed. One that is ready late, or belongs to someone back after a dropped
-- connection, is paid for what the run has reached and gets its breakdown.
local function onStatus(player: Player)
	ProgressionService.publish(player)
	if latest then
		pay(player, latest.totals, latest.final, latest.trialWeek)
	end
end

local function onPlayer(player: Player)
	player:GetAttributeChangedSignal(Attr.Player.ProfileStatus):Connect(function()
		onStatus(player)
	end)
	-- It may have turned `ready` before we were watching.
	onStatus(player)
end

function ProgressionService.start(dependencies: Deps)
	deps = dependencies
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return ProgressionService
