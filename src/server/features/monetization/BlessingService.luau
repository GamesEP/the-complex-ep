--!strict
--[[
	Group blessings and the personal Cenizas boost, in both places: prepares charges in the saved
	profile and publishes what each player has. In a Run it also decides what this run is played with,
	charges it when the first room is cleared, and says what it adds to the payout. The rules are
	`Blessings`'. See docs/monetization.md.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Blessings = require(Shared.features.monetization.Blessings)
local Config = require(Shared.core.Config)
local ProfileSchema = require(Shared.features.progression.ProfileSchema)
local Progression = require(Shared.features.progression.Progression)

local Telemetry = require(script.Parent.Parent.Parent.core.Net.Telemetry)

local BlessingService = {}

type ProfileData = ProfileSchema.ProfileData
type Deps = {
	readProfile: (Player) -> ProfileData?,
	updateProfile: (Player, (ProfileData) -> ()) -> boolean,
	record: (string, string, string, { [string]: any }?) -> (),
}
type RunDeps = {
	world: Instance,
	isInRun: () -> boolean,
	-- Who leads the group, if anybody does, and everybody's user id, oldest first.
	roster: () -> (number?, { number }),
}

local WORLD_ATTRIBUTES: { [string]: { id: string, by: string } } = {
	combat = { id = Attr.World.BlessingCombat, by = Attr.World.BlessingCombatBy },
	fortune = { id = Attr.World.BlessingFortune, by = Attr.World.BlessingFortuneBy },
}

local deps: Deps
-- Nil in the Lobby.
local run: RunDeps? = nil

local actives: Blessings.Actives = {}
-- The slots a member whose profile turns ready now can still fill; none once a room is cleared.
local openSlots: Blessings.OpenSlots = {}
-- os.time(), like the profile's `boostEndsAt`. Nil while no run has begun.
local runStartedAt: number? = nil
local arrivedAt: { [Player]: number } = {}
-- Whether each user id's boost counts in this run. Decided once: one bought later is for the next
-- run, and one that ends midway goes on. By id, so a dropped connection does not change it.
local boosted: { [number]: boolean } = {}

local function publishProfile(player: Player)
	local data = deps.readProfile(player)
	player:SetAttribute(Attr.Player.BlessingCharges, if data then Blessings.encode(data.blessings.charges) else nil)
	player:SetAttribute(Attr.Player.BlessingsArmed, if data then Blessings.encode(data.blessings.armed) else nil)
	player:SetAttribute(Attr.Player.BoostEndsAt, if data then data.boostEndsAt else nil)
	-- `ReviveService` spends them and exists only in the Run; the Lobby has to show them too.
	player:SetAttribute(Attr.Player.GroupRevives, if data then data.groupRevives else nil)
end

local function applyTo(player: Player)
	player:SetAttribute(Attr.Player.Blessing, if actives.combat then actives.combat.id else "")
end

local function publishRun(world: Instance)
	for slot, names in pairs(WORLD_ATTRIBUTES) do
		local active = actives[slot]
		world:SetAttribute(names.id, if active then active.id else "")
		world:SetAttribute(names.by, if active then active.by else "")
	end
	for _, player in Players:GetPlayers() do
		applyTo(player)
	end
end

local function hasBoost(player: Player): boolean
	local startedAt = runStartedAt
	if not startedAt then
		return false
	end
	local decided = boosted[player.UserId]
	if decided == nil then
		local data = deps.readProfile(player)
		if not data then
			return false
		end
		decided = Blessings.boostCounts(data.boostEndsAt, startedAt, arrivedAt[player])
		boosted[player.UserId] = decided
	end
	return decided
end

-- What `player` earns on top in this run, for `Progression.payout`.
function BlessingService.extrasFor(player: Player): Progression.Extras
	return {
		blessing = Blessings.payoutExtra(actives),
		boost = if hasBoost(player) then Config.ASH_BOOST_PAYOUT else 0,
	}
end

-- Gone, or on their way home: they are still here until the teleport takes them.
local function isLeaving(player: Player?): boolean
	return player == nil or player:GetAttribute(Attr.Player.ReturnTrip) == "going"
end

local function membersOfNow(roster: () -> (number?, { number })): { Blessings.Member }
	local leaderId, order = roster()
	local members: { Blessings.Member } = {}
	for index, player in ipairs(Players:GetPlayers()) do
		local data = deps.readProfile(player)
		-- They would only fill the slot and leave with it.
		if data and not isLeaving(player) then
			table.insert(members, {
				userId = player.UserId,
				isLeader = player.UserId == leaderId,
				order = table.find(order, player.UserId) or #order + index,
				armed = data.blessings.armed,
				charges = data.blessings.charges,
			})
		end
	end
	return members
end

-- A profile turned ready with the run going on: its owner arrived after the start.
local function fillLate(player: Player)
	if not run or next(openSlots) == nil or not run.isInRun() then
		return
	end
	for _, member in ipairs(membersOfNow(run.roster)) do
		if member.userId == player.UserId then
			actives, openSlots = Blessings.fillLate(actives, openSlots, member, player.DisplayName)
			publishRun(run.world)
		end
	end
end

-- A run starts, once every profile has settled. Before the players' stats are worked out for it, so
-- they start with the health of their blessing.
function BlessingService.beginRun()
	if not run then
		return
	end
	runStartedAt = os.time()
	table.clear(boosted)
	actives = {}
	for slot, winner in pairs(Blessings.resolve(membersOfNow(run.roster))) do
		local owner = Players:GetPlayerByUserId(winner.userId)
		actives[slot] = {
			id = winner.id,
			userId = winner.userId,
			by = if owner then owner.DisplayName else "",
			charged = false,
		}
	end
	openSlots = Blessings.openSlots(actives)
	publishRun(run.world)
	for _, player in Players:GetPlayers() do
		hasBoost(player)
	end
end

-- Back to the start screen: no run, no blessings.
function BlessingService.clearRun()
	runStartedAt = nil
	table.clear(boosted)
	actives, openSlots = {}, {}
	if run then
		publishRun(run.world)
	end
end

local function take(userId: number, id: string): boolean
	local player = Players:GetPlayerByUserId(userId)
	local isSpent = false
	local isSaved = player ~= nil
		and deps.updateProfile(player, function(data)
			isSpent = Blessings.spend(data, id)
		end)
	local isCharged = isSaved and isSpent
	if player and isCharged then
		publishProfile(player)
	end
	deps.record(
		"monetization",
		if isCharged then "blessing-charged" else "blessing-not-charged",
		id,
		{ userId = userId }
	)
	return isCharged
end

-- Before the room is paid: Fortuna pays from the moment it is charged, that room included.
function BlessingService.onRoomCleared()
	if run then
		for _, active in pairs(actives) do
			if isLeaving(Players:GetPlayerByUserId(active.userId)) then
				actives = Blessings.withoutOwner(actives, active.userId)
			end
		end
		actives = Blessings.charge(actives, take)
		openSlots = {}
		publishRun(run.world)
	end
end

-- Remote "ArmBlessing(slot, id)"; an empty id disarms. A run in progress has already read what was
-- armed, so it is refused until that run is over.
function BlessingService.arm(player: Player, slot: string, id: string)
	if run and run.isInRun() then
		Telemetry.reject(player, "ArmBlessing", "in-run")
		return
	end
	local why: string? = nil
	local applied = deps.updateProfile(player, function(data)
		why = Blessings.arm(data, slot, id)
	end)
	if not applied then
		why = "unsaved"
	end
	if why then
		Telemetry.reject(player, "ArmBlessing", why)
		return
	end
	publishProfile(player)
end

-- A purchase was just written into the profile (`PurchaseService`).
function BlessingService.onGranted(player: Player)
	publishProfile(player)
end

function BlessingService.forget(player: Player)
	arrivedAt[player] = nil
	if run then
		actives = Blessings.withoutOwner(actives, player.UserId)
		publishRun(run.world)
	end
end

local function onPlayer(player: Player)
	arrivedAt[player] = os.time()
	local function onStatus()
		publishProfile(player)
		-- Now, not at the next payment: a boost bought in between must not count.
		hasBoost(player)
		fillLate(player)
	end
	player:GetAttributeChangedSignal(Attr.Player.ProfileStatus):Connect(onStatus)
	-- It may have turned `ready` before we were watching.
	onStatus()
	if run then
		applyTo(player)
	end
end

function BlessingService.start(dependencies: Deps)
	deps = dependencies
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

-- The Run's half.
function BlessingService.startRun(dependencies: RunDeps)
	run = dependencies
	publishRun(dependencies.world)
end

return BlessingService
