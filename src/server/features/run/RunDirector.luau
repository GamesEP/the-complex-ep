--!strict
--[[
	Single-floor 5-room Run controller (plans/gdd/loop.md, plans/roadmap.md VS-11..VS-12, VS-22).

	Owns Difficulty, `RunFlow` state (`preparing` -> `fighting` -> `transition` -> `victory` /
	`defeat`), manual North Blast Door room transitions, kill counting, wipe detection, and
	clean retry resets. Publishes `Floor`, `Room`, `RoomCount`, `RoomName`, `RunState`, `DoorOpen`,
	`RunStartedAt`, `RunElapsed`, `RunKills`, `RoomsCleared`, and `Difficulty` on `workspace.World`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local FloorGenerator = require(Shared.features.run.FloorGenerator)
local Remotes = require(Shared.core.Net.Remotes)
local RunFlow = require(Shared.features.run.RunFlow)

local RunDirector = {}

local world: Instance = nil :: any
local worldBuilder: any = nil
local waveDirector: any = nil
local combatService: any = nil
local dropService: any = nil
local enemyService: any = nil
local upgradeService: any = nil
local isHubMode: (() -> boolean)? = nil
local onHubDifficulty: ((Player, string) -> ())? = nil
local onHubStartRequest: ((Player) -> ())? = nil
local onReturnHubRequest: ((Player) -> ())? = nil
local getTeleportDifficulty: ((Player) -> string?)? = nil
local isAnyoneStandingFn: (() -> boolean)? = nil
local isWipeOfferActiveFn: (() -> boolean)? = nil
local onPlayerDiedFn: ((Player) -> ())? = nil
local resetReviveAll: (() -> ())? = nil
local reviveDownedAll: (() -> ())? = nil

local flow: RunFlow.State = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
local runPlan: FloorGenerator.RunPlan = FloorGenerator.generateRun()
local currentDifficulty: string = Config.DEFAULT_DIFFICULTY
local runGeneration = 0

-- Cached closed CFrames for the active arena's `BlastDoor` leaves (cleared whenever arenas swap).
local doorArenaRef: Instance? = nil
local doorLeftClosed: CFrame? = nil
local doorRightClosed: CFrame? = nil
local doorStatusBaseColor: Color3? = nil
local doorOpenedAt = 0

local function now(): number
	return workspace:GetServerTimeNow()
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

local function currentRoomPlan(): FloorGenerator.RoomPlan?
	local floorRooms = runPlan[flow.floor]
	return if floorRooms then floorRooms[flow.room] else nil
end

local function setBlastDoorOpen(open: boolean, instant: boolean?)
	doorOpenedAt = if open then now() else 0
	if world then
		world:SetAttribute(Attr.World.DoorOpen, open)
	end
	local arena = getActiveArena()
	if arena ~= doorArenaRef then
		doorArenaRef = arena
		doorLeftClosed = nil
		doorRightClosed = nil
		doorStatusBaseColor = nil
	end
	local blastDoor = arena and arena:FindFirstChild("BlastDoor")
	if not blastDoor then
		return
	end
	local left = blastDoor:FindFirstChild("DoorLeft")
	local right = blastDoor:FindFirstChild("DoorRight")
	local statusBar = blastDoor:FindFirstChild("DoorStatusBar")

	if left and left:IsA("BasePart") and not doorLeftClosed then
		doorLeftClosed = left.CFrame
	end
	if right and right:IsA("BasePart") and not doorRightClosed then
		doorRightClosed = right.CFrame
	end
	if statusBar and statusBar:IsA("BasePart") and not doorStatusBaseColor then
		doorStatusBaseColor = statusBar.Color
	end

	local slide = Config.BLAST_DOOR_SLIDE_DISTANCE or 8.4
	local dur = if instant then 0 else (Config.BLAST_DOOR_ANIM_SECONDS or 0.7)
	local info = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	if left and left:IsA("BasePart") and doorLeftClosed then
		local target = if open then doorLeftClosed * CFrame.new(-slide, 0, 0) else doorLeftClosed
		if dur <= 0 then
			left.CFrame = target
		else
			TweenService:Create(left, info, { CFrame = target }):Play()
		end
	end
	if right and right:IsA("BasePart") and doorRightClosed then
		local target = if open then doorRightClosed * CFrame.new(slide, 0, 0) else doorRightClosed
		if dur <= 0 then
			right.CFrame = target
		else
			TweenService:Create(right, info, { CFrame = target }):Play()
		end
	end
	if statusBar and statusBar:IsA("BasePart") then
		local targetColor = if open
			then Color3.fromRGB(68, 240, 152)
			else (doorStatusBaseColor or Color3.fromRGB(80, 215, 255))
		statusBar.Color = targetColor
		local light = statusBar:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = targetColor
		end
	end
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
end

local function repositionPlayersToSpawn(fullHeal: boolean)
	local spawnCF = getArenaPivot() * Config.SPAWN_OFFSET
	local players = Players:GetPlayers()
	for idx, player in ipairs(players) do
		local offset = Vector3.new(((idx - 1) % 2 - 0.5) * 4, 0, math.floor((idx - 1) / 2) * 4)
		if #players == 1 then
			offset = Vector3.zero
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
			if fullHeal then
				task.spawn(function()
					if not player.Parent then
						return
					end
					player:LoadCharacter()
					local freshChar = player.Character
					local freshRoot = freshChar and freshChar:FindFirstChild("HumanoidRootPart")
					if freshRoot and freshRoot:IsA("BasePart") then
						freshRoot.AssemblyLinearVelocity = Vector3.zero
						freshRoot.CFrame = spawnCF * CFrame.new(offset)
					end
				end)
			end
		else
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = spawnCF * CFrame.new(offset)
			if fullHeal and combatService and combatService.resetPlayerForRun then
				combatService.resetPlayerForRun(player)
			end
		end
	end
end

local function beginCurrentRoom(myGen: number)
	if runGeneration ~= myGen or flow.status ~= "fighting" then
		return
	end
	local roomDef = currentRoomPlan()
	if not roomDef then
		return
	end
	if worldBuilder and worldBuilder.swapArena then
		worldBuilder.swapArena(world, roomDef.arena)
	end
	setBlastDoorOpen(false, true)
	syncWorldAttributes()

	if roomDef.isBossRoom then
		Remotes.CombatSfx:FireAllClients("bossOhEntry", Vector3.new(0, 4, -40))
	end

	waveDirector.runRoom(roomDef.waves, function()
		if runGeneration ~= myGen or flow.status ~= "fighting" then
			return
		end
		local nextFlow = RunFlow.onRoomCleared(flow, now())
		flow = nextFlow
		syncWorldAttributes()

		if nextFlow.status == "victory" then
			if upgradeService then
				upgradeService.autoResolveAll()
			end
			Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
		elseif nextFlow.status == "transition" then
			-- Zero-pause 1-of-3 upgrade offer on every room clear + unlock North Blast Door!
			if upgradeService then
				upgradeService.offerRoomClearAll()
			end
			setBlastDoorOpen(true, false)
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
	if now() - doorOpenedAt < (Config.BLAST_DOOR_ANIM_SECONDS or 0.7) then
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
				beginCurrentRoom(runGeneration)
				return
			end
		end
	end
end

function RunDirector.isPaused(): boolean
	if isHubMode and isHubMode() then
		return true
	end
	if isWipeOfferActiveFn and isWipeOfferActiveFn() then
		return true
	end
	return flow.status == "preparing" or flow.status == "victory" or flow.status == "defeat"
end

function RunDirector.isInRun(): boolean
	return flow.status == "fighting" or flow.status == "transition"
end

function RunDirector.getDifficulty(): string
	return currentDifficulty
end

function RunDirector.onEnemyKilled()
	if flow.status == "fighting" then
		flow = RunFlow.recordKill(flow)
		if world then
			world:SetAttribute(Attr.World.RunKills, flow.kills)
		end
	end
end

-- Remote "ChooseDifficulty(diffId)". In Hub mode delegates to PartyService; on the Run start
-- screen (`preparing`) sets the run's difficulty directly.
function RunDirector.chooseDifficulty(player: Player, diffId: string)
	if not Difficulty.isValid(diffId) then
		return
	end
	if isHubMode and isHubMode() then
		if onHubDifficulty then
			onHubDifficulty(player, diffId)
		end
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

-- Starts or restarts a full 5-floor randomized run from Floor 1 Room 1 with fresh starter offers.
local function launchFreshRun()
	runGeneration += 1
	local myGen = runGeneration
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
	if upgradeService then
		upgradeService.resetAll()
	end
	if resetReviveAll then
		resetReviveAll()
	end
	runPlan = FloorGenerator.generateRun()
	flow = RunFlow.start(RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN), now())
	local firstDef = currentRoomPlan()
	if firstDef and worldBuilder and worldBuilder.swapArena then
		worldBuilder.swapArena(world, firstDef.arena)
	end
	setBlastDoorOpen(false, true)
	repositionPlayersToSpawn(true)
	syncWorldAttributes()

	-- Zero-pause starter 1-of-3 ability offer right as Floor 1 Room 1 opens.
	if upgradeService then
		upgradeService.offerStarterAll()
	end
	beginCurrentRoom(myGen)
end

-- Called by Hub/Teleport local fallback (or reserved Run server auto-launch) to begin a run.
function RunDirector.launchFromHub(diffId: string?)
	if Difficulty.isValid(diffId) then
		currentDifficulty = diffId :: string
	end
	launchFreshRun()
end

-- Stops any active run cleanly and transitions back to `preparing` (used when returning to Hub
-- locally in Studio or cleaning up).
function RunDirector.resetToPreparing()
	runGeneration += 1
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
	if upgradeService then
		upgradeService.resetAll()
	end
	if resetReviveAll then
		resetReviveAll()
	end
	flow = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
	setBlastDoorOpen(false, true)
	syncWorldAttributes()
end

-- Triggers full-squad wipe (called by Humanoid.Died fallback or ReviveService when all teammates
-- are downed / last standing teammate disconnects).
function RunDirector.triggerWipe()
	if flow.status ~= "fighting" and flow.status ~= "transition" then
		return
	end
	runGeneration += 1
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
	if upgradeService then
		upgradeService.resetAll()
	end
	if resetReviveAll then
		resetReviveAll()
	end
	setBlastDoorOpen(false, false)
	flow = RunFlow.onWipe(flow, now())
	syncWorldAttributes()
end

-- Remote "StartRun()". In Hub mode forwards to PartyService.requestLaunch; in Run mode starts
-- from the preparing screen.
function RunDirector.startRun(player: Player)
	if isHubMode and isHubMode() then
		if onHubStartRequest then
			onHubStartRequest(player)
		end
		return
	end
	if flow.status ~= "preparing" then
		return
	end
	launchFreshRun()
end

-- Remote "RetryRun()". Restarts from Floor 1 Room 1 after Victory or Defeat. The contract's `run`
-- phase keeps it out of the Hub; which state the run is in is ours.
function RunDirector.retryRun(_player: Player)
	if flow.status ~= "victory" and flow.status ~= "defeat" then
		return
	end
	launchFreshRun()
end

-- Remote "ReturnToHub()". Returns from RunResult (or active run) back to the Hub place/bay. Only
-- reachable in a Run: the contract declares it `run`.
function RunDirector.returnToHub(player: Player)
	if onReturnHubRequest then
		onReturnHubRequest(player)
	end
end

--=============================================================================
-- Admin debug hooks (called only through DebugService after contract + env check)
--=============================================================================

function RunDirector.debugJumpRoom(roomIndex: number): (boolean, string?)
	if roomIndex < 1 or roomIndex > flow.roomCount then
		return false, `invalid room {roomIndex}`
	end
	runGeneration += 1
	local myGen = runGeneration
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
	setBlastDoorOpen(false, true)
	repositionPlayersToSpawn(false)

	flow = RunFlow.jumpToRoom(flow, roomIndex, now())
	syncWorldAttributes()
	beginCurrentRoom(myGen)
	return true, `Jumped to Room {roomIndex}`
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
		local nextFlow = RunFlow.onRoomCleared(flow, now())
		flow = nextFlow
		syncWorldAttributes()
		if nextFlow.status == "victory" then
			if upgradeService then
				upgradeService.autoResolveAll()
			end
			Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
			return true, "Final room cleared (Victory)"
		elseif nextFlow.status == "transition" then
			if upgradeService then
				upgradeService.offerRoomClearAll()
			end
			setBlastDoorOpen(true, false)
			Remotes.CombatSfx:FireAllClients("doorOpen", Vector3.new(0, 6, -65))
			return true, `Room {nextFlow.room} cleared (Door open)`
		end
	elseif flow.status == "transition" then
		setBlastDoorOpen(true, false)
		return true, "Door opened"
	end
	return true, "Room cleared"
end

function RunDirector.debugOpenDoor(): (boolean, string?)
	if flow.status == "fighting" and flow.room < flow.roomCount then
		return RunDirector.debugClearRoom()
	end
	setBlastDoorOpen(true, false)
	Remotes.CombatSfx:FireAllClients("doorOpen", Vector3.new(0, 6, -65))
	return true, "Blast door opened"
end

function RunDirector.debugSetDifficulty(diffId: string): (boolean, string?)
	if not Difficulty.isValid(diffId) then
		return false, `unknown difficulty "{diffId}"`
	end
	currentDifficulty = diffId
	if world then
		world:SetAttribute(Attr.World.Difficulty, currentDifficulty)
	end
	return true, `Difficulty -> {diffId}`
end

function RunDirector.debugForceState(status: "preparing" | "victory" | "defeat"): (boolean, string?)
	runGeneration += 1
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
	setBlastDoorOpen(false, true)
	flow = RunFlow.forceStatus(flow, status, now())
	if status == "victory" and upgradeService then
		upgradeService.autoResolveAll()
		Remotes.CombatSfx:FireAllClients("bossOhVictory", Vector3.new(0, 4, 0))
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
		setBlastDoorOpen(false, true)
		repositionPlayersToSpawn(true)
		syncWorldAttributes()
	end
	return true, if enabled then "Sandbox ON" else "Sandbox OFF"
end

function RunDirector.debugTeleportToSpawn(player: Player): (boolean, string?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false, "no live character"
	end
	local spawnCF = getArenaPivot() * Config.SPAWN_OFFSET
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = spawnCF
	return true, "Teleported to spawn"
end

-- Bodies swapped out on purpose by `LoadCharacter`. The old humanoid still fires `Died` as it is
-- removed, which mid-run read as a real death: a lone player in god mode lost the run to the dev
-- panel's respawn button.
local replacedCharacters: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

function RunDirector.debugRespawnPlayer(player: Player): (boolean, string?)
	if player.Character then
		replacedCharacters[player.Character] = true
	end
	task.spawn(function()
		player:LoadCharacter()
	end)
	return true, "Respawning player"
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.Died:Connect(function()
		if replacedCharacters[character] then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		-- Auto-respawn is disabled (`Players.CharacterAutoLoads = false`) so fallen players stay
		-- dead on the defeat screen; only respawn manually if someone dies in Hub or `preparing`.
		if (isHubMode and isHubMode()) or flow.status == "preparing" then
			if player then
				task.delay(Config.RESPAWN_SECONDS, function()
					if not player.Parent then
						return
					end
					if not ((isHubMode and isHubMode()) or flow.status == "preparing") then
						return
					end
					local curChar = player.Character
					local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
					if not curChar or not curHum or curHum.Health <= 0 then
						player:LoadCharacter()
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

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	-- In a live reserved Run server (`ServerMode == "run"`), read the party's teleport difficulty
	-- from the first arriving player and auto-start once they load in.
	if (not isHubMode or not isHubMode()) and flow.status == "preparing" and getTeleportDifficulty then
		local tpDiff = getTeleportDifficulty(player)
		if Difficulty.isValid(tpDiff) then
			currentDifficulty = tpDiff :: string
			syncWorldAttributes()
			task.delay(1.0, function()
				if flow.status == "preparing" and (not isHubMode or not isHubMode()) then
					launchFreshRun()
				end
			end)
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
	isHubMode: (() -> boolean)?,
	onHubDifficulty: ((Player, string) -> ())?,
	onHubStartRequest: ((Player) -> ())?,
	onReturnHubRequest: ((Player) -> ())?,
	getTeleportDifficulty: ((Player) -> string?)?,
	isAnyoneStanding: (() -> boolean)?,
	isWipeOfferActive: (() -> boolean)?,
	onPlayerDied: ((Player) -> ())?,
	resetReviveAll: (() -> ())?,
	reviveDownedAll: (() -> ())?,
})
	world = dependencies.world
	worldBuilder = dependencies.worldBuilder
	waveDirector = dependencies.waveDirector
	combatService = dependencies.combatService
	dropService = dependencies.dropService
	enemyService = dependencies.enemyService
	upgradeService = dependencies.upgradeService
	isHubMode = dependencies.isHubMode
	onHubDifficulty = dependencies.onHubDifficulty
	onHubStartRequest = dependencies.onHubStartRequest
	onReturnHubRequest = dependencies.onReturnHubRequest
	getTeleportDifficulty = dependencies.getTeleportDifficulty
	isAnyoneStandingFn = dependencies.isAnyoneStanding
	isWipeOfferActiveFn = dependencies.isWipeOfferActive
	onPlayerDiedFn = dependencies.onPlayerDied
	resetReviveAll = dependencies.resetReviveAll
	reviveDownedAll = dependencies.reviveDownedAll

	runPlan = FloorGenerator.generateRun()
	flow = RunFlow.initial(Config.ROOMS_PER_FLOOR, Config.FLOORS_PER_RUN)
	currentDifficulty = Config.DEFAULT_DIFFICULTY
	setBlastDoorOpen(false, true)
	syncWorldAttributes()

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end

	RunService.Heartbeat:Connect(stepDoorTrigger)
end

return RunDirector
