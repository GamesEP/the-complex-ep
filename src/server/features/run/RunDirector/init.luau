--!strict
--[[
	Single-floor 5-room Run controller (plans/gdd/loop.md, plans/roadmap.md VS-11..VS-12, VS-22).

	Owns Difficulty, `RunFlow` state (`preparing` -> `fighting` -> `transition` -> `victory` /
	`defeat`), manual North Blast Door room transitions, kill counting, wipe detection, and
	clean retry resets. Publishes `Floor`, `Room`, `RoomCount`, `RoomName`, `RunState`, `DoorOpen`,
	`RunStartedAt`, `RunElapsed`, `RunKills`, `RoomsCleared`, and `Difficulty` on `workspace.World`.
	What comes after `victory` / `defeat` is the players' vote, in `ReplayBoard`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local FloorGenerator = require(Shared.features.run.FloorGenerator)
local PermanentStats = require(Shared.features.progression.PermanentStats)
local Progression = require(Shared.features.progression.Progression)
local Remotes = require(Shared.core.Net.Remotes)
local ReviveRules = require(Shared.features.revive.ReviveRules)
local RunFlow = require(Shared.features.run.RunFlow)

local CharacterLoader = require(script.Parent.Parent.Parent.core.CharacterLoader)
local ActiveProtocols = require(script.ActiveProtocols)
local BlastDoor = require(script.BlastDoor)
local ReplayBoard = require(script.ReplayBoard)
local RunTally = require(script.Parent.RunTally)

local RunDirector = {}

-- What a Run needs from an arriving player's teleport data (`TravelPlan.Arrival` satisfies it).
type Arrival = { difficulty: string?, memberIds: { number }?, protocols: string? }
-- The group's blessings, which last one run (`BlessingService`).
type RunBlessings = { beginRun: () -> (), onRoomCleared: () -> (), clearRun: () -> () }
-- What the Hazañas hear of a run (`FeatService`).
type RunFeats = {
	beginRun: () -> (),
	beginRoom: () -> (),
	onBossDefeated: (boss: string) -> (),
	onFloorCleared: (floor: number) -> (),
	onRunFinished: (isWon: boolean, difficulty: string) -> (),
}
-- What the analytics hear of a run (`EventReporter`).
type RunEvents = {
	onRunStarted: (difficulty: string) -> (),
	onRoomCleared: (floor: number, room: number) -> (),
	onRunLost: (floor: number, room: number, difficulty: string) -> (),
}

local world: Instance = nil :: any
local worldBuilder: any = nil
local waveDirector: any = nil
local combatService: any = nil
local dropService: any = nil
local enemyService: any = nil
local upgradeService: any = nil
-- False where there is no Lobby to go to.
local onReturnLobbyRequest: (({ Player }) -> boolean)? = nil
local getArrival: ((Player) -> Arrival)? = nil
-- The arrival that says what the run is played with, and the last one that did.
local getLaunchArrival: (() -> Arrival?)? = nil
local launchArrival: Arrival? = nil
-- False while the player's saved profile is loading. Absent means settled.
local isProfileSettled: ((Player) -> boolean)? = nil
local beginRunFn: (() -> ())? = nil
-- The boolean: the run is over. The number: the week whose trial it is, if it is one.
local payRunFn: ((Progression.RunTotals, boolean, number?) -> ())? = nil
local payLeaverFn: ((Player, Progression.RunTotals, number?) -> ())? = nil
local blessings: RunBlessings? = nil
local feats: RunFeats? = nil
local events: RunEvents? = nil
local autoStartScheduled = false
local launchWaiting = false
local expectedTeleportMembers: { number }? = nil
local isAnyoneStandingFn: (() -> boolean)? = nil
local isWipeOfferActiveFn: (() -> boolean)? = nil
local onPlayerDiedFn: ((Player) -> ())? = nil
local resetReviveAll: (() -> ())? = nil
local resetStyleAll: (() -> ())? = nil
local reviveDownedAll: (() -> ())? = nil
local bossEntryCueFn: ((string?) -> string)? = nil

local flow: RunFlow.State = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
local runPlan: FloorGenerator.RunPlan = FloorGenerator.generateRun()
local currentDifficulty: string = Config.DEFAULT_DIFFICULTY
-- An admin set it: no arrival changes it.
local isDifficultyForced = false
local runGeneration = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function isOver(): boolean
	return flow.status == "victory" or flow.status == "defeat"
end

local function anyoneAlive(): boolean
	if isAnyoneStandingFn then
		return isAnyoneStandingFn()
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and player:GetAttribute(Attr.Player.Downed) ~= true then
			return true
		end
	end
	return false
end

local function getActiveArena(): Model?
	if not world then
		return nil
	end
	local activeName = world:GetAttribute(Attr.World.ArenaModel)
	if type(activeName) == "string" and activeName ~= "" then
		local named = world:FindFirstChild(activeName)
		if named and named:IsA("Model") then
			return named
		end
	end
	local fallback = world:FindFirstChild(Config.ARENA_MODEL)
	return if fallback and fallback:IsA("Model") then fallback else nil
end

local function getArenaPivot(): CFrame
	local arena = getActiveArena()
	if arena then
		return arena:GetPivot()
	end
	return CFrame.identity
end

BlastDoor.init({
	getActiveArena = getActiveArena,
	setAttribute = function(open: boolean)
		if world then
			world:SetAttribute(Attr.World.DoorOpen, open)
		end
	end,
})

local function currentRoomPlan(): FloorGenerator.RoomPlan?
	local floorRooms = runPlan[flow.floor]
	return if floorRooms then floorRooms[flow.room] else nil
end

local function syncWorldAttributes()
	if not world then
		return
	end
	local roomDef = currentRoomPlan()
	local summary = RunFlow.summary(flow, now())
	world:SetAttribute(Attr.World.Floor, flow.floor)
	world:SetAttribute(Attr.World.FloorCount, flow.floorCount)
	world:SetAttribute(Attr.World.Room, flow.room)
	world:SetAttribute(Attr.World.RoomCount, flow.roomCount)
	world:SetAttribute(Attr.World.TotalRoomCount, summary.totalRoomCount)
	world:SetAttribute(Attr.World.RoomName, if roomDef then roomDef.name else `SALA {flow.room}`)
	world:SetAttribute(Attr.World.IsBossRoom, if roomDef then roomDef.isBossRoom else false)
	world:SetAttribute(Attr.World.RunState, flow.status)
	world:SetAttribute(Attr.World.RunStartedAt, flow.startedAt)
	world:SetAttribute(Attr.World.RunElapsed, math.floor(summary.elapsedSeconds))
	world:SetAttribute(Attr.World.RunKills, flow.kills)
	world:SetAttribute(Attr.World.RoomsCleared, flow.roomsCleared)
	world:SetAttribute(Attr.World.Difficulty, currentDifficulty)
	-- Here, so that the vote follows `RunState` however it got there, admin commands included.
	if isOver() then
		ReplayBoard.open()
	else
		ReplayBoard.close()
	end
end

local function totals(): Progression.RunTotals
	return RunFlow.totals(flow, currentDifficulty, ActiveProtocols.bonus())
end

-- Pays everyone for the run so far; repeating it is safe (docs/progression.md). Called before
-- `syncWorldAttributes`, so the result screen never opens on a payment, or a title, that has not
-- arrived.
local function payEveryone()
	if isOver() then
		RunTally.publish()
	end
	if payRunFn then
		payRunFn(totals(), isOver(), ActiveProtocols.trialWeek())
	end
end

-- The room is cleared: charged, paid and published, in that order. The payment needs the charge, and
-- the result screen the payment.
local function finishRoom(): RunFlow.RunStatus
	local before = flow
	flow = RunFlow.onRoomCleared(flow, now())
	if blessings then
		blessings.onRoomCleared()
	end
	payEveryone()
	if feats and flow.floorsCleared > before.floorsCleared then
		feats.onFloorCleared(flow.floor)
	end
	if feats and flow.status == "victory" then
		feats.onRunFinished(true, currentDifficulty)
	end
	if events then
		events.onRoomCleared(flow.floor, flow.room)
	end
	syncWorldAttributes()
	return flow.status
end

-- Whatever the last run paid says nothing about the next one, and neither do its titles. Not part of
-- `resetRunState`: a wipe calls that before the run it lost is counted.
local function beginPayments()
	RunTally.reset()
	if feats then
		feats.beginRun()
	end
	if beginRunFn then
		beginRunFn()
	end
end

-- No run: no protocols and no blessings.
local function clearExtras()
	ActiveProtocols.clear()
	if blessings then
		blessings.clearRun()
	end
end

-- Each at their own spot of the room's entrance.
local function placeAtSpawn(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local players = Players:GetPlayers()
	local offset = RunFlow.spawnOffset(table.find(players, player) or 1, #players)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = getArenaPivot() * Config.SPAWN_OFFSET * CFrame.new(offset)
	return true
end

local function repositionPlayersToSpawn(fullHeal: boolean)
	local myGen = runGeneration
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			-- Respawn dead/voided players on both fresh runs (`fullHeal = true`) and room advances
			-- (`fullHeal = false`, at co-op revive HP) so nobody stays stuck dead for the rest of a run.
			task.spawn(function()
				local isOurs = CharacterLoader.loadAsync(player)
				if not player.Parent or runGeneration ~= myGen then
					return
				end
				placeAtSpawn(player)
				-- A body somebody else asked for has its own health: a group revive gives all of it.
				if not fullHeal and isOurs then
					local freshHum = CharacterLoader.livingHumanoid(player)
					if freshHum then
						local bonus = PermanentStats.of(player).reviveHealth
						freshHum.Health = ReviveRules.reviveHealth(freshHum.MaxHealth, bonus)
					end
				end
			end)
		else
			placeAtSpawn(player)
			if fullHeal and combatService and combatService.resetPlayerForRun then
				combatService.resetPlayerForRun(player)
			end
		end
	end
end

local function beginCurrentRoom(myGen: number, arenaAlreadySwapped: boolean?)
	if runGeneration ~= myGen or flow.status ~= "fighting" then
		return
	end
	local roomDef = currentRoomPlan()
	if not roomDef then
		return
	end
	if feats then
		feats.beginRoom()
	end
	-- Sync fighting RoomState/RunState BEFORE swapping the arena so ArenaTheme binds the
	-- fresh room's floor palette immediately without flashing CLEARED_THEME.
	if world then
		world:SetAttribute(Attr.World.RoomState, "fighting")
	end
	syncWorldAttributes()
	if not arenaAlreadySwapped and worldBuilder and worldBuilder.swapArena then
		worldBuilder.swapArena(world, roomDef.arena)
	end
	BlastDoor.setOpen(false, true)

	if roomDef.isBossRoom then
		local entryCue = if bossEntryCueFn then bossEntryCueFn(roomDef.bossKind) else "bossOhEntry"
		Remotes.CombatSfx:FireAllClients(entryCue, Vector3.new(0, 4, -40))
	end

	waveDirector.runRoom(roomDef.waves, function()
		if
			runGeneration ~= myGen
			or flow.status ~= "fighting"
			or (isWipeOfferActiveFn and isWipeOfferActiveFn())
			or not anyoneAlive()
		then
			return
		end
		local status = finishRoom()

		if status == "victory" then
			if upgradeService then
				upgradeService.autoResolveAll()
			end
			Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
		elseif status == "transition" then
			-- Zero-pause 1-of-3 upgrade offer on every room clear + unlock North Blast Door!
			if upgradeService then
				upgradeService.offerRoomClearAll()
			end
			BlastDoor.setOpen(true, false)
			Remotes.CombatSfx:FireAllClients("doorOpen", Vector3.new(0, 6, -65))
		end
	end)
end

local function stepDoorTrigger()
	if flow.status ~= "transition" then
		return
	end
	-- Wait for the Blast Door slide animation so clearing the final enemy near the North wall
	-- never teleports the player out on frame 1 before they can see the door open or grab drops.
	if now() - BlastDoor.openedAt() < (Config.BLAST_DOOR_ANIM_SECONDS or 0.7) then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			humanoid
			and humanoid.Health > 0
			and player:GetAttribute(Attr.Player.Downed) ~= true
			and root
			and root:IsA("BasePart")
		then
			if RunFlow.inDoorZone(root.Position) then
				-- Player stepped through the opened North Blast Door: advance cleanly!
				local crossingFloor = RunFlow.isFloorBoundary(flow)
				if reviveDownedAll then
					reviveDownedAll()
				end
				if dropService then
					dropService.clear()
				end
				if combatService then
					combatService.clear()
				end
				-- Floor exit (Floor N Room 5 -> Floor N+1 Room 1): randomly resolve any queued
				-- unpicked upgrades per plans/gdd/systems.md so nobody carries queues across floors.
				if crossingFloor and upgradeService then
					upgradeService.autoResolveAll()
				end
				flow = RunFlow.advanceRoom(flow)
				local nextDef = currentRoomPlan()
				if nextDef and worldBuilder and worldBuilder.swapArena then
					worldBuilder.swapArena(world, nextDef.arena)
				end
				repositionPlayersToSpawn(false)
				beginCurrentRoom(runGeneration, true)
				return
			end
		end
	end
end

function RunDirector.isPaused(): boolean
	if isWipeOfferActiveFn and isWipeOfferActiveFn() then
		return true
	end
	return flow.status == "preparing" or isOver()
end

function RunDirector.isInRun(): boolean
	return flow.status == "fighting" or flow.status == "transition"
end

-- The floor the run is on (1 before a run starts).
function RunDirector.getFloor(): number
	return flow.floor
end

function RunDirector.getDifficulty(): string
	return currentDifficulty
end

-- What the run's Containment Protocols change (`ActiveProtocols`). Those of the last run stay until
-- the next one starts or everything is reset.
RunDirector.getModifiers = ActiveProtocols.getModifiers
RunDirector.raiseEnemyDamage = ActiveProtocols.raiseEnemyDamage

-- Summoned enemies are left out: a summoner kept alive would otherwise pay without end.
function RunDirector.onEnemyKilled(kill: { kind: string, summoned: boolean, isBoss: boolean }, killer: Player?)
	if flow.status == "fighting" and not kill.summoned then
		flow = RunFlow.recordKill(flow, kill.isBoss)
		if killer then
			RunTally.add(killer, "kills", 1)
		end
		if world then
			world:SetAttribute(Attr.World.RunKills, flow.kills)
		end
		if kill.isBoss and feats then
			feats.onBossDefeated(kill.kind)
		end
	end
end

-- Remote "ChooseDifficulty(diffId)" as a Run serves it: on the start screen (`preparing`) it sets
-- the run's difficulty. The Lobby wires the same remote to the party instead.
function RunDirector.chooseDifficulty(_player: Player, diffId: string)
	if not Difficulty.isValid(diffId) then
		return
	end
	if flow.status ~= "preparing" then
		return
	end
	currentDifficulty = diffId
	if world then
		world:SetAttribute(Attr.World.Difficulty, currentDifficulty)
	end
end

-- Empties the arena: the running waves, then every enemy, drop and combat effect.
local function stopBoard()
	waveDirector.stop()
	if enemyService then
		enemyService.clear()
	end
	if dropService then
		dropService.clear()
	end
	if combatService then
		combatService.clear()
	end
end

local function resetRunState()
	if upgradeService then
		upgradeService.resetAll()
	end
	if resetReviveAll then
		resetReviveAll()
	end
	if resetStyleAll then
		resetStyleAll()
	end
end

-- Starts or restarts a full 5-floor randomized run from Floor 1 Room 1 with fresh starter offers.
local function launchFreshRun()
	runGeneration += 1
	local myGen = runGeneration
	-- First, so the board cannot ask for this run twice.
	ReplayBoard.close()
	stopBoard()
	-- Before the players' stats are reset, which reads them.
	if blessings then
		blessings.beginRun()
	end
	resetRunState()
	beginPayments()
	ActiveProtocols.beginRun(currentDifficulty)
	runPlan = FloorGenerator.generateRun()
	flow = RunFlow.start(RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN), now())
	local firstDef = currentRoomPlan()
	if firstDef and worldBuilder and worldBuilder.swapArena then
		worldBuilder.swapArena(world, firstDef.arena)
	end
	BlastDoor.setOpen(false, true)
	repositionPlayersToSpawn(true)
	syncWorldAttributes()
	if events then
		events.onRunStarted(currentDifficulty)
	end

	-- Zero-pause starter 1-of-3 ability offer right as Floor 1 Room 1 opens.
	if upgradeService then
		upgradeService.offerStarterAll()
	end
	beginCurrentRoom(myGen, true)
end

local function allProfilesSettled(): boolean
	if isProfileSettled then
		for _, player in ipairs(Players:GetPlayers()) do
			if not isProfileSettled(player) then
				return false
			end
		end
	end
	return true
end

-- Launches once nobody's saved profile is still loading (docs/run.md). Yields, with no limit of its
-- own: whoever answers `isProfileSettled` settles everyone in the end.
local function launchOnceSettled()
	if launchWaiting then
		return
	end
	launchWaiting = true
	local generation = runGeneration
	local status = flow.status
	local function unchanged(): boolean
		return runGeneration == generation and flow.status == status
	end

	-- Protected, so an error cannot leave the flag set and refuse every later start.
	local ok, err = pcall(function()
		while unchanged() and not allProfilesSettled() do
			task.wait(0.2)
		end
	end)
	launchWaiting = false
	if not ok then
		error(err, 0)
	end
	-- With everyone gone it stays put, so whoever joins next still gets the start they came for.
	if unchanged() and #Players:GetPlayers() > 0 then
		launchFreshRun()
	end
end

-- Stops any active run cleanly and transitions back to `preparing`: where a Run with no Lobby to
-- return to (a place file in Studio, an unregistered universe) puts the player instead.
function RunDirector.resetToPreparing()
	runGeneration += 1
	stopBoard()
	resetRunState()
	beginPayments()
	clearExtras()
	flow = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
	BlastDoor.setOpen(false, true)
	syncWorldAttributes()
end

-- Triggers full-squad wipe (called by Humanoid.Died fallback or ReviveService when all teammates
-- are downed / last standing teammate disconnects).
function RunDirector.triggerWipe()
	if flow.status ~= "fighting" and flow.status ~= "transition" then
		return
	end
	runGeneration += 1
	stopBoard()
	resetRunState()
	BlastDoor.setOpen(false, false)
	flow = RunFlow.onWipe(flow, now())
	payEveryone()
	if feats then
		feats.onRunFinished(false, currentDifficulty)
	end
	if events then
		events.onRunLost(flow.floor, flow.room, currentDifficulty)
	end
	Remotes.CombatSfx:FireAllClients("runDefeat", Vector3.new(0, 4, 0))
	syncWorldAttributes()
end

-- A new body for a player who died, at the entrance of the room they are in by then. Yields.
function RunDirector.respawnAsync(player: Player)
	CharacterLoader.loadAsync(player)
	placeAtSpawn(player)
end

-- Remote "StartRun()" as a Run serves it: starts from the preparing screen. The Lobby wires the
-- same remote to PartyService.requestLaunch instead.
function RunDirector.startRun(_player: Player)
	if flow.status ~= "preparing" then
		return
	end
	launchOnceSettled()
end

-- Pays one player for the run so far. Safe to repeat. Called before each teleport home: once one
-- starts, the next server may already hold the profile (docs/persistence.md).
function RunDirector.payLeaver(player: Player)
	if payLeaverFn and flow.status ~= "preparing" then
		payLeaverFn(player, totals(), ActiveProtocols.trialWeek())
	end
end

-- Pays them and sends them home in one trip. False where there is no Lobby to go to.
local function sendHome(players: { Player }): boolean
	-- `Travel` pays before every teleport; here too, for a Run that resets instead and loses the run.
	for _, player in ipairs(players) do
		RunDirector.payLeaver(player)
	end
	return onReturnLobbyRequest ~= nil and onReturnLobbyRequest(players)
end

ReplayBoard.init({
	setEndsAt = function(serverTime: number)
		if world then
			world:SetAttribute(Attr.World.ReplayEndsAt, serverTime)
		end
	end,
	sendHome = sendHome,
	launch = function()
		-- The board waits for a profile that is loading, not `launchOnceSettled`: meanwhile the last
		-- player who wanted this run may leave.
		if isOver() and allProfilesSettled() then
			launchOnceSettled()
		end
	end,
	reset = RunDirector.resetToPreparing,
})

-- Remote "RetryRun()": the answer "play again" to the vote that follows Victory or Defeat. The
-- contract serves it from the Run place only; which state the run is in is ours.
function RunDirector.retryRun(player: Player)
	if isOver() then
		ReplayBoard.choose(player, "again")
	end
end

-- Remote "ReturnToHub()": the answer "leave" once the run is over; before that, the sender leaves for
-- the Lobby at once. Only a Run serves it (the contract's `place`).
function RunDirector.returnToHub(player: Player)
	if isOver() then
		ReplayBoard.choose(player, "leave")
	elseif not sendHome({ player }) then
		RunDirector.resetToPreparing()
	end
end

--=============================================================================
-- Admin debug hooks (called only through DebugService after contract + env check)
--=============================================================================

function RunDirector.debugJumpRoom(roomIndex: number, floorIndex: number?): (boolean, string?)
	if roomIndex < 1 or roomIndex > flow.roomCount then
		return false, `invalid room {roomIndex}`
	end
	if floorIndex ~= nil and (floorIndex < 1 or floorIndex > flow.floorCount) then
		return false, `invalid floor {floorIndex}`
	end
	runGeneration += 1
	local myGen = runGeneration
	stopBoard()
	BlastDoor.setOpen(false, true)
	repositionPlayersToSpawn(false)

	flow = RunFlow.jumpToRoom(flow, roomIndex, now(), floorIndex)
	syncWorldAttributes()
	beginCurrentRoom(myGen)
	return true, `Jumped to F{flow.floor} R{roomIndex}`
end

function RunDirector.debugClearRoom(): (boolean, string?)
	if flow.status == "preparing" then
		return false, "run has not started"
	end
	if flow.status == "victory" or flow.status == "defeat" then
		return false, `run already in {flow.status}`
	end
	runGeneration += 1
	waveDirector.stop()
	if enemyService then
		enemyService.clear()
	end
	if world then
		world:SetAttribute(Attr.World.RoomState, "cleared")
		world:SetAttribute(Attr.World.EnemiesLeft, 0)
	end

	if flow.status == "fighting" then
		local status = finishRoom()
		if status == "victory" then
			if upgradeService then
				upgradeService.autoResolveAll()
			end
			Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
			return true, "Final room cleared (Victory)"
		elseif status == "transition" then
			if upgradeService then
				upgradeService.offerRoomClearAll()
			end
			BlastDoor.setOpen(true, false)
			Remotes.CombatSfx:FireAllClients("doorOpen", Vector3.new(0, 6, -65))
			return true, `Room {flow.room} cleared (Door open)`
		end
	elseif flow.status == "transition" then
		BlastDoor.setOpen(true, false)
		return true, "Door opened"
	end
	return true, "Room cleared"
end

function RunDirector.debugOpenDoor(): (boolean, string?)
	if flow.status == "fighting" and (flow.room < flow.roomCount or flow.floor < flow.floorCount) then
		return RunDirector.debugClearRoom()
	end
	BlastDoor.setOpen(true, false)
	Remotes.CombatSfx:FireAllClients("doorOpen", Vector3.new(0, 6, -65))
	return true, "Blast door opened"
end

function RunDirector.debugSetDifficulty(diffId: string): (boolean, string?)
	if not Difficulty.isValid(diffId) then
		return false, `unknown difficulty "{diffId}"`
	end
	currentDifficulty = diffId
	isDifficultyForced = true
	if world then
		world:SetAttribute(Attr.World.Difficulty, currentDifficulty)
	end
	return true, `Difficulty -> {diffId}`
end

-- Skips the unlock. Whether it is the weekly trial depends on the difficulty at this moment. A run
-- that is over keeps what it was played with, or whoever goes home would be paid the difference.
function RunDirector.debugSetProtocols(ids: string): (boolean, string?)
	ActiveProtocols.force(ids)
	if not isOver() then
		ActiveProtocols.beginRun(currentDifficulty)
	end
	return true, `Protocols -> {if ids == "" then "none" else ids}`
end

function RunDirector.debugForceState(status: "preparing" | "victory" | "defeat"): (boolean, string?)
	runGeneration += 1
	stopBoard()
	BlastDoor.setOpen(false, true)
	flow = RunFlow.forceStatus(flow, status, now())
	if status == "preparing" then
		beginPayments()
		clearExtras()
	else
		payEveryone()
	end
	if status == "victory" and upgradeService then
		upgradeService.autoResolveAll()
		Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
	elseif status == "defeat" then
		Remotes.CombatSfx:FireAllClients("runDefeat", Vector3.new(0, 4, 0))
	elseif status == "preparing" then
		repositionPlayersToSpawn(true)
	end
	syncWorldAttributes()
	return true, `RunState -> {status}`
end

function RunDirector.debugSetSandbox(enabled: boolean): (boolean, string?)
	waveDirector.setSandbox(enabled)
	-- Entering Sandbox from preparing, victory, or defeat restores active fighting so debug
	-- combat & spawner tests work immediately without remaining paused.
	if enabled and flow.status ~= "fighting" then
		flow = RunFlow.jumpToRoom(flow, math.max(flow.room, 1), now())
		BlastDoor.setOpen(false, true)
		repositionPlayersToSpawn(true)
		syncWorldAttributes()
	end
	return true, if enabled then "Sandbox ON" else "Sandbox OFF"
end

function RunDirector.debugTeleportToSpawn(player: Player): (boolean, string?)
	if not placeAtSpawn(player) then
		return false, "no live character"
	end
	return true, "Teleported to spawn"
end

function RunDirector.debugRespawnPlayer(player: Player): (boolean, string?)
	task.spawn(CharacterLoader.loadAsync, player)
	return true, "Respawning player"
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		if CharacterLoader.wasReplaced(character) then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		-- Auto-respawn is disabled (`Players.CharacterAutoLoads = false`) so fallen players stay
		-- dead on the defeat screen; only respawn manually if someone dies while `preparing`.
		if flow.status == "preparing" then
			if player then
				task.delay(Config.RESPAWN_SECONDS, function()
					if not player.Parent then
						return
					end
					if flow.status ~= "preparing" then
						return
					end
					local curChar = player.Character
					local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
					if not curChar or not curHum or curHum.Health <= 0 then
						CharacterLoader.loadAsync(player)
					end
				end)
			end
			return
		end
		if flow.status == "fighting" or flow.status == "transition" then
			if player and onPlayerDiedFn then
				onPlayerDiedFn(player)
			elseif not anyoneAlive() then
				RunDirector.triggerWipe()
			end
		end
	end)
end

local function allExpectedMembersArrived(expected: { number }?): boolean
	if not expected or #expected <= 1 then
		return true
	end
	for _, userId in ipairs(expected) do
		if not Players:GetPlayerByUserId(userId) then
			return false
		end
	end
	return true
end

local function scheduleArrivalStart()
	if autoStartScheduled then
		return
	end
	autoStartScheduled = true
	task.spawn(function()
		local minStartAt = os.clock() + Config.RUN_ARRIVAL_MIN_SECONDS
		local maxWaitAt = os.clock() + Config.RUN_ARRIVAL_MAX_SECONDS
		while os.clock() < maxWaitAt do
			if flow.status ~= "preparing" then
				autoStartScheduled = false
				return
			end
			if os.clock() >= minStartAt and allExpectedMembersArrived(expectedTeleportMembers) then
				break
			end
			task.wait(0.2)
		end
		autoStartScheduled = false
		if flow.status == "preparing" then
			launchOnceSettled()
		end
	end)
end

-- The difficulty and the protocols the group chose in the Lobby. Only when they come from another
-- arrival than before: a companion coming in must not undo what was changed on the start screen.
local function takeLaunchSettings()
	local launch = if getLaunchArrival then getLaunchArrival() else nil
	if not launch or launch == launchArrival then
		return
	end
	launchArrival = launch
	if not isDifficultyForced then
		currentDifficulty = launch.difficulty :: string
	end
	ActiveProtocols.ask(launch.protocols)
	syncWorldAttributes()
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	-- Late-joining teammate arriving in an active run still gets their starter 1-of-3 ability offer.
	if
		(flow.status == "fighting" or flow.status == "transition")
		and upgradeService
		and upgradeService.offerStarterFor
	then
		upgradeService.offerStarterFor(player)
	end
	-- A party arriving from the Lobby carries its difficulty and roster: start on its own once
	-- everyone has loaded in, or after the grace timeout. A player with no such data (the Run
	-- place opened directly in Studio) gets the start screen instead.
	if flow.status == "preparing" and getArrival then
		local arrival = getArrival(player)
		if arrival.memberIds and not expectedTeleportMembers then
			expectedTeleportMembers = arrival.memberIds
		end
		if Difficulty.isValid(arrival.difficulty) then
			takeLaunchSettings()
			scheduleArrivalStart()
		end
	end
end

function RunDirector.start(dependencies: {
	world: Instance,
	worldBuilder: any?,
	waveDirector: any,
	combatService: any,
	dropService: any,
	enemyService: any,
	upgradeService: any,
	onReturnLobbyRequest: (({ Player }) -> boolean)?,
	getArrival: ((Player) -> Arrival)?,
	getLaunchArrival: (() -> Arrival?)?,
	isProfileSettled: ((Player) -> boolean)?,
	hasProtocols: ((Player) -> boolean)?,
	beginRun: (() -> ())?,
	payRun: ((Progression.RunTotals, boolean, number?) -> ())?,
	payLeaver: ((Player, Progression.RunTotals, number?) -> ())?,
	blessings: RunBlessings?,
	feats: RunFeats?,
	events: RunEvents?,
	isAnyoneStanding: (() -> boolean)?,
	isWipeOfferActive: (() -> boolean)?,
	onPlayerDied: ((Player) -> ())?,
	resetReviveAll: (() -> ())?,
	resetStyleAll: (() -> ())?,
	reviveDownedAll: (() -> ())?,
	bossEntryCue: ((string?) -> string)?,
})
	world = dependencies.world
	worldBuilder = dependencies.worldBuilder
	waveDirector = dependencies.waveDirector
	combatService = dependencies.combatService
	dropService = dependencies.dropService
	enemyService = dependencies.enemyService
	upgradeService = dependencies.upgradeService
	onReturnLobbyRequest = dependencies.onReturnLobbyRequest
	getArrival = dependencies.getArrival
	getLaunchArrival = dependencies.getLaunchArrival
	isProfileSettled = dependencies.isProfileSettled
	beginRunFn = dependencies.beginRun
	payRunFn = dependencies.payRun
	payLeaverFn = dependencies.payLeaver
	blessings = dependencies.blessings
	feats = dependencies.feats
	events = dependencies.events
	isAnyoneStandingFn = dependencies.isAnyoneStanding
	isWipeOfferActiveFn = dependencies.isWipeOfferActive
	onPlayerDiedFn = dependencies.onPlayerDied
	resetReviveAll = dependencies.resetReviveAll
	resetStyleAll = dependencies.resetStyleAll
	reviveDownedAll = dependencies.reviveDownedAll
	bossEntryCueFn = dependencies.bossEntryCue
	ActiveProtocols.start({ world = world, hasProtocols = dependencies.hasProtocols })

	runPlan = FloorGenerator.generateRun()
	flow = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
	currentDifficulty = Config.DEFAULT_DIFFICULTY
	BlastDoor.setOpen(false, true)
	syncWorldAttributes()

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end

	RunService.Heartbeat:Connect(stepDoorTrigger)
	RunService.Heartbeat:Connect(function()
		-- Normally open already. After an error while starting the next run it is not, and without a
		-- vote neither button on the result screen would do anything.
		if isOver() then
			ReplayBoard.open()
		end
		ReplayBoard.step()
	end)
end

return RunDirector
