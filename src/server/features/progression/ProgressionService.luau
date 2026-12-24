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
	record: Record,
}

local deps: Deps

-- What this run has paid each user id. By id, not Player, so someone who drops and reconnects is
-- not paid again; that is also why there is no `forget`.
local ledger: { [number]: number } = {}
-- The run total `run-paid` last recorded, so leaving from the result screen does not repeat it.
local recorded: { [number]: number } = {}
-- The newest payment made to everyone, for a player whose profile turns ready after it was made.
local latest: { totals: Progression.RunTotals, final: boolean }? = nil

-- Writes nothing without a ready profile: an absent balance must not read as 0.
local function publishProfile(player: Player)
	local data = deps.readProfile(player)
	if not data then
		return
	end
	local progression = data.progression
	player:SetAttribute(Attr.Player.Currency, progression.currency)
	player:SetAttribute(Attr.Player.OwnedNodes, Progression.encodeIds(progression.nodes))
	player:SetAttribute(Attr.Player.OwnedAbilities, Progression.encodeIds(progression.abilities))
	player:SetAttribute(Attr.Player.OwnedPerks, Progression.encodeIds(progression.perks))
end

local function publishEarnings(player: Player, payout: Progression.Payout?, total: number?)
	player:SetAttribute(Attr.Player.RunEarnedEnemies, if payout then payout.enemies else nil)
	player:SetAttribute(Attr.Player.RunEarnedRooms, if payout then payout.rooms else nil)
	player:SetAttribute(Attr.Player.RunEarnedFloors, if payout then payout.floors else nil)
	player:SetAttribute(Attr.Player.RunEarnedBosses, if payout then payout.bosses else nil)
	player:SetAttribute(Attr.Player.RunEarnedTotal, total)
end

-- A new run: nobody has been paid for it yet.
function ProgressionService.beginRun()
	table.clear(ledger)
	table.clear(recorded)
	latest = nil
	for _, player in Players:GetPlayers() do
		publishEarnings(player, nil, nil)
	end
end

-- Pays what `totals`, the whole run so far, is worth beyond what the run already paid. Safe to
-- repeat. `final` says the run is over for this player, which is when it is recorded.
local function pay(player: Player, totals: Progression.RunTotals, final: boolean)
	if not deps.readProfile(player) then
		return
	end
	local userId = player.UserId
	local payout = Progression.payout(totals)
	local paid = ledger[userId] or 0
	local owed = Progression.owed(payout.total, paid)
	if owed > 0 then
		local applied = deps.updateProfile(player, function(data)
			data.progression.currency += owed
		end)
		if not applied then
			return
		end
		ledger[userId] = paid + owed
		publishProfile(player)
	end

	local total = paid + owed
	publishEarnings(player, payout, total)
	if final and recorded[userId] ~= total then
		recorded[userId] = total
		deps.record("progression", "run-paid", "a run was paid", { userId = userId, amount = owed, total = total })
	end
end

-- Pays everyone for the run so far. Each in its own thread: an error paying one player must not
-- cost the others, nor leave the run stuck in a cleared room.
function ProgressionService.payRun(totals: Progression.RunTotals, final: boolean)
	latest = { totals = totals, final = final }
	for _, player in Players:GetPlayers() do
		task.spawn(pay, player, totals, final)
	end
end

-- Pays one player who is leaving. Not `latest`: the run goes on for the others.
function ProgressionService.payLeaver(player: Player, totals: Progression.RunTotals)
	task.spawn(pay, player, totals, true)
end

local function purchase(player: Player, remote: string, kind: Progression.PurchaseKind, id: string)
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
	local applied = deps.updateProfile(player, function(data)
		local after = Progression.buy(data.progression, kind, id)
		if after then
			cost = data.progression.currency - after.currency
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
	publishProfile(player)
	deps.record("progression", "bought", `{kind} {id}`, {
		userId = player.UserId,
		kind = kind,
		id = id,
		cost = cost,
	})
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
	publishProfile(player)
	if latest then
		pay(player, latest.totals, latest.final)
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
