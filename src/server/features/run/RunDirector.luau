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

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Difficulty = require(Shared.core.Difficulty)
local FloorGenerator = require(Shared.features.run.FloorGenerator)
local Remotes = require(Shared.core.Net.Remotes)
local RunFlow = require(Shared.features.run.RunFlow)

local RunDirector = {}

-- What a Run needs from an arriving player's teleport data (`TravelPlan.Arrival` satisfies it).
type Arrival = { difficulty: string?, memberIds: { number }? }

local world: Instance = nil :: any
local worldBuilder: any = nil
local waveDirector: any = nil
local combatService: any = nil
local dropService: any = nil
local enemyService: any = nil
local upgradeService: any = nil
local onReturnLobbyRequest: ((Player) -> ())? = nil
local getArrival: ((Player) -> Arrival)? = nil
-- False while the player's saved profile is loading. Absent means settled.
local isProfileSettled: ((Player) -> boolean)? = nil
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
local runGeneration = 0
-- Bodies swapped out on purpose by `LoadCharacterAsync`. The old humanoid still fires `Died` as it is
-- removed, which mid-run read as a real death: a lone player in god mode lost the run to a respawn.
local replacedCharacters: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Cached closed CFrames & hardware offsets for the active arena's `BlastDoor` (cleared on swap).
type TrimOffset = { part: BasePart, offset: CFrame }
type PortcullisSpike = { part: BasePart, closed: CFrame }

local doorArenaRef: Instance? = nil
local doorLeftClosed: CFrame? = nil
local doorRightClosed: CFrame? = nil
local doorLeftTrims: { TrimOffset } = {}
local doorRightTrims: { TrimOffset } = {}
local doorPortcullis: { PortcullisSpike } = {}
local doorAnimConn: RBXScriptConnection? = nil
local doorOpenAlpha = 0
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

local function cancelDoorAnim()
	if doorAnimConn then
		doorAnimConn:Disconnect()
		doorAnimConn = nil
	end
end

local function collectTrimOffsets(leaf: BasePart, closedCF: CFrame): { TrimOffset }
	local out: { TrimOffset } = {}
	for _, child in ipairs(leaf:GetChildren()) do
		if child:IsA("BasePart") then
			table.insert(out, {
				part = child,
				offset = closedCF:ToObjectSpace(child.CFrame),
			})
		end
	end
	return out
end

local function swingLeafCFrame(closedCF: CFrame, size: Vector3, side: number, swingRad: number): CFrame
	-- Rotate around the outer stone-jamb hinge (`X = ±size.X/2, Z = -size.Z/2`) inward into the
	-- recessed northern cathedral passage (`side = -1` -> `+swingRad`, `side = +1` -> `-swingRad`).
	local hingeLocal = Vector3.new(side * (size.X * 0.5), 0, -size.Z * 0.5)
	local hingeWorld = closedCF * CFrame.new(hingeLocal)
	return hingeWorld * CFrame.Angles(0, -side * swingRad, 0) * CFrame.new(-hingeLocal)
end

local function applyBlastDoorPose(blastDoor: Instance, alpha: number)
	local clamped = math.clamp(alpha, 0, 1)
	doorOpenAlpha = clamped

	-- Stage 1 (0.00..0.45): heavy iron portcullis spikes rise cleanly into the stone header.
	local portT = math.clamp(clamped / 0.45, 0, 1)
	local portEase = 1 - (1 - portT) ^ 3
	local lift = (Config.BLAST_DOOR_PORTCULLIS_LIFT or 4.4) * portEase
	for _, spike in ipairs(doorPortcullis) do
		if spike.part.Parent then
			spike.part.CFrame = spike.closed + Vector3.new(0, lift, 0)
		end
	end

	-- Stage 2 (0.12..1.00): heavy oak double doors swing inward on their outer stone hinges.
	local leafT = math.clamp((clamped - 0.12) / 0.88, 0, 1)
	local leafEase = if leafT < 0.5 then 4 * leafT * leafT * leafT else 1 - ((-2 * leafT + 2) ^ 3) / 2
	local swingRad = math.rad(Config.BLAST_DOOR_SWING_DEG or 98) * leafEase
	local isBlocked = clamped < 0.25

	local left = blastDoor:FindFirstChild("DoorLeft")
	if left and left:IsA("BasePart") and doorLeftClosed then
		local cf = swingLeafCFrame(doorLeftClosed, left.Size, -1, swingRad)
		left.CFrame = cf
		left.CanCollide = isBlocked
		for _, trim in ipairs(doorLeftTrims) do
			if trim.part.Parent then
				trim.part.CFrame = cf * trim.offset
			end
		end
	end

	local right = blastDoor:FindFirstChild("DoorRight")
	if right and right:IsA("BasePart") and doorRightClosed then
		local cf = swingLeafCFrame(doorRightClosed, right.Size, 1, swingRad)
		right.CFrame = cf
		right.CanCollide = isBlocked
		for _, trim in ipairs(doorRightTrims) do
			if trim.part.Parent then
				trim.part.CFrame = cf * trim.offset
			end
		end
	end

	-- Stage 3 (0.18..1.00): reveal the glowing emerald sanctum portal veil & floor threshold.
	local glowT = math.clamp((clamped - 0.18) / 0.82, 0, 1)
	local portalGlow = blastDoor:FindFirstChild("DoorPortalGlow")
	if portalGlow and portalGlow:IsA("BasePart") then
		portalGlow.Transparency = 1 - 0.76 * glowT
		local portalLight = portalGlow:FindFirstChildOfClass("PointLight")
		if portalLight then
			portalLight.Brightness = 3.6 * glowT
		end
	end
	local portalFloor = blastDoor:FindFirstChild("DoorPortalFloor")
	if portalFloor and portalFloor:IsA("BasePart") then
		portalFloor.Transparency = 1 - 0.72 * glowT
	end

	local statusBar = blastDoor:FindFirstChild("DoorStatusBar")
	if statusBar and statusBar:IsA("BasePart") then
		local closedColor = doorStatusBaseColor or Color3.fromRGB(224, 174, 82)
		local openColor = Color3.fromRGB(84, 232, 148)
		local color = closedColor:Lerp(openColor, clamped)
		statusBar.Color = color
		local light = statusBar:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = color
			light.Brightness = 1.05 + 1.35 * clamped
		end
	end
end

local function setBlastDoorOpen(open: boolean, instant: boolean?)
	doorOpenedAt = if open then now() else 0
	if world then
		world:SetAttribute(Attr.World.DoorOpen, open)
	end
	cancelDoorAnim()
	local arena = getActiveArena()
	if arena ~= doorArenaRef then
		doorArenaRef = arena
		doorLeftClosed = nil
		doorRightClosed = nil
		doorLeftTrims = {}
		doorRightTrims = {}
		doorPortcullis = {}
		doorStatusBaseColor = nil
		doorOpenAlpha = 0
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
		doorLeftTrims = collectTrimOffsets(left, left.CFrame)
	end
	if right and right:IsA("BasePart") and not doorRightClosed then
		doorRightClosed = right.CFrame
		doorRightTrims = collectTrimOffsets(right, right.CFrame)
	end
	if #doorPortcullis == 0 then
		for _, child in ipairs(blastDoor:GetChildren()) do
			if child:IsA("BasePart") and string.sub(child.Name, 1, 16) == "PortcullisTooth_" then
				table.insert(doorPortcullis, { part = child, closed = child.CFrame })
			end
		end
	end
	if statusBar and statusBar:IsA("BasePart") and not doorStatusBaseColor then
		doorStatusBaseColor = statusBar.Color
	end

	local targetAlpha = if open then 1 else 0
	local dur = if instant then 0 else (Config.BLAST_DOOR_ANIM_SECONDS or 1.15)
	if dur <= 0 or math.abs(doorOpenAlpha - targetAlpha) < 0.001 then
		applyBlastDoorPose(blastDoor, targetAlpha)
		return
	end

	local startAlpha = doorOpenAlpha
	local elapsed = 0
	local capturedArena = arena
	doorAnimConn = RunService.Heartbeat:Connect(function(dt: number)
		if capturedArena ~= doorArenaRef or not blastDoor.Parent then
			cancelDoorAnim()
			return
		end
		elapsed += dt
		local t = math.clamp(elapsed / dur, 0, 1)
		local alpha = startAlpha + (targetAlpha - startAlpha) * t
		applyBlastDoorPose(blastDoor, alpha)
		if t >= 1 then
			cancelDoorAnim()
		end
	end)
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
	local myGen = runGeneration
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
			-- Respawn dead/voided players on both fresh runs (`fullHeal = true`) and room advances
			-- (`fullHeal = false`, at co-op revive HP) so nobody stays stuck dead for the rest of a run.
			if character then
				replacedCharacters[character] = true
			end
			task.spawn(function()
				if not player.Parent or runGeneration ~= myGen then
					return
				end
				player:LoadCharacterAsync()
				if not player.Parent or runGeneration ~= myGen then
					return
				end
				local freshChar = player.Character
				local freshRoot = freshChar and freshChar:FindFirstChild("HumanoidRootPart")
				if freshRoot and freshRoot:IsA("BasePart") then
					freshRoot.AssemblyLinearVelocity = Vector3.zero
					freshRoot.CFrame = spawnCF * CFrame.new(offset)
				end
				if not fullHeal and freshChar then
					local freshHum = freshChar:FindFirstChildOfClass("Humanoid")
					if freshHum and freshHum.Health > 0 then
						local reviveHp =
							math.max(1, math.round(freshHum.MaxHealth * Config.ALLY_REVIVE_HEALTH_FRACTION))
						freshHum.Health = math.min(reviveHp, freshHum.MaxHealth)
					end
				end
			end)
		else
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = spawnCF * CFrame.new(offset)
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
	-- Sync fighting RoomState/RunState BEFORE swapping the arena so ArenaTheme binds the
	-- fresh room's floor palette immediately without flashing CLEARED_THEME.
	if world then
		world:SetAttribute(Attr.World.RoomState, "fighting")
	end
	syncWorldAttributes()
	if not arenaAlreadySwapped and worldBuilder and worldBuilder.swapArena then
		worldBuilder.swapArena(world, roomDef.arena)
	end
	setBlastDoorOpen(false, true)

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
	return flow.status == "preparing" or flow.status == "victory" or flow.status == "defeat"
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

function RunDirector.onEnemyKilled()
	if flow.status == "fighting" then
		flow = RunFlow.recordKill(flow)
		if world then
			world:SetAttribute(Attr.World.RunKills, flow.kills)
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
	if resetStyleAll then
		resetStyleAll()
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
	if resetStyleAll then
		resetStyleAll()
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
	if resetStyleAll then
		resetStyleAll()
	end
	setBlastDoorOpen(false, false)
	flow = RunFlow.onWipe(flow, now())
	Remotes.CombatSfx:FireAllClients("runDefeat", Vector3.new(0, 4, 0))
	syncWorldAttributes()
end

-- Remote "StartRun()" as a Run serves it: starts from the preparing screen. The Lobby wires the
-- same remote to PartyService.requestLaunch instead.
function RunDirector.startRun(_player: Player)
	if flow.status ~= "preparing" then
		return
	end
	launchOnceSettled()
end

-- Remote "RetryRun()". Restarts from Floor 1 Room 1 after Victory or Defeat. The contract serves
-- it from the Run place only; which state the run is in is ours.
function RunDirector.retryRun(_player: Player)
	if flow.status ~= "victory" and flow.status ~= "defeat" then
		return
	end
	launchOnceSettled()
end

-- Remote "ReturnToHub()". Leaves the run for the Lobby place, from RunResult or mid-run. Only a
-- Run serves it (the contract's `place`).
function RunDirector.returnToHub(player: Player)
	if onReturnLobbyRequest then
		onReturnLobbyRequest(player)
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
	if flow.status == "fighting" and (flow.room < flow.roomCount or flow.floor < flow.floorCount) then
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

function RunDirector.debugRespawnPlayer(player: Player): (boolean, string?)
	if player.Character then
		replacedCharacters[player.Character] = true
	end
	task.spawn(function()
		player:LoadCharacterAsync()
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
						player:LoadCharacterAsync()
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
			currentDifficulty = arrival.difficulty :: string
			syncWorldAttributes()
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
	onReturnLobbyRequest: ((Player) -> ())?,
	getArrival: ((Player) -> Arrival)?,
	isProfileSettled: ((Player) -> boolean)?,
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
	isProfileSettled = dependencies.isProfileSettled
	isAnyoneStandingFn = dependencies.isAnyoneStanding
	isWipeOfferActiveFn = dependencies.isWipeOfferActive
	onPlayerDiedFn = dependencies.onPlayerDied
	resetReviveAll = dependencies.resetReviveAll
	resetStyleAll = dependencies.resetStyleAll
	reviveDownedAll = dependencies.reviveDownedAll
	bossEntryCueFn = dependencies.bossEntryCue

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
