--!strict
--[[
	Executes the waves of the current room handed to it by `RunDirector`: spawns each wave in
	order, waits until `EnemyService.count() == 0`, then invokes `onRoomCleared`.

	Publishes `Wave`, `WaveCount`, `EnemiesLeft`, and `RoomState` ("waiting" | "fighting" |
	"cleared") as attributes on `workspace.World` for `CombatHud` and `ArenaTheme`.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local DifficultyScaling = require(Shared.features.enemies.DifficultyScaling)
local Elites = require(Shared.features.enemies.Elites)
local Arena = require(Shared.core.Arena)
local Synergies = require(Shared.features.enemies.Synergies)
local Waves = require(Shared.features.enemies.Waves)

local EnemyService = require(script.Parent.EnemyService)

local WaveDirector = {}

local POLL_SECONDS = 0.2
-- Spawns sit this far inside the walls (clear of perimeter crates, cryo tanks, and consoles).
local SPAWN_INSET = 13

local world: Instance = nil :: any
local getDifficulty: (() -> string)? = nil
local isPaused: (() -> boolean)? = nil
-- What the run's protocols change in a wave.
local getModifiers: (() -> { countMult: number, extraElites: number })? = nil

-- Bumped by every `stop()` / `runRoom()`: any older loop sees a stale generation and exits cleanly.
local generation = 0
local sandboxMode = false

-- Floor-plane positions of every living, non-downed player so new waves spawn far from all of them.
local function livingPlayerPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
			and player:GetAttribute(Attr.Player.Downed) ~= true
		then
			table.insert(positions, Vector3.new(root.Position.X, 0, root.Position.Z))
		end
	end
	return positions
end

type Entry = {
	diffId: string,
	partySize: number,
	-- How far round the ring the first one enters.
	turn: number,
	-- By position in `kinds`.
	elites: { [number]: string }?,
	-- By kind, handed out in order.
	weapons: { [string]: { string } }?,
}

local function isBossKind(kind: string): boolean
	local spec = Config.ENEMY_KINDS[kind]
	return spec ~= nil and spec.isBoss == true
end

local function regularCount(kinds: { string }): number
	local count = 0
	for _, kind in ipairs(kinds) do
		if not isBossKind(kind) then
			count += 1
		end
	end
	return count
end

-- Bosses enter from the north door, everybody else from the outer ring, at least
-- `ENEMY_MIN_SPAWN_DISTANCE` studs away from every living player.
local function spawnKinds(kinds: { string }, entry: Entry)
	local obstacles = Config.getArenaObstacles(world:GetAttribute(Attr.World.ArenaModel))
	local farSlots = Waves.spawnRingFar(
		regularCount(kinds),
		livingPlayerPositions(),
		Config.ENEMY_MIN_SPAWN_DISTANCE,
		Config.ROOM_SIZE,
		SPAWN_INSET,
		0,
		entry.turn
	)
	local weaponCursor: { [string]: number } = {}
	local slotIdx = 0
	for kindIndex, kind in ipairs(kinds) do
		local rawPos: Vector3
		if isBossKind(kind) then
			-- Floor bosses enter dramatically from the North Blast Door bay!
			rawPos = Vector3.new(0, 0, -(Config.ROOM_SIZE.Y / 2 - 18))
		else
			slotIdx += 1
			rawPos = farSlots[slotIdx]
		end
		local weapons = if entry.weapons then entry.weapons[kind] else nil
		local forcedWeapon: string? = nil
		if weapons then
			local nextIdx = (weaponCursor[kind] or 0) + 1
			weaponCursor[kind] = nextIdx
			forcedWeapon = weapons[nextIdx]
		end
		EnemyService.spawn(kind, Arena.avoidObstacles(rawPos, 3.5, obstacles), entry.diffId, {
			weapon = forcedWeapon,
			partySize = entry.partySize,
			elite = if entry.elites then entry.elites[kindIndex] else nil,
		})
	end
end

-- Spawns the wave, and returns the kinds that did not fit under the cap (docs/combat.md).
local function spawnWave(waveSpec: { [string]: number }, index: number, waveCount: number): { string }
	local diffId = if getDifficulty then getDifficulty() else Config.DEFAULT_DIFFICULTY
	-- Read current live player count right as each wave spawns so mid-run abandonment (`HS-03`)
	-- automatically rescales subsequent waves and bosses while staying capped at MAX_ACTIVE_ENEMIES.
	local partySize = math.clamp(#Players:GetPlayers(), 1, Config.PARTY_MAX_PLAYERS)
	local horde = Waves.scaleHorde(waveSpec, Config.WAVE_SIZE_MULT)
	local budget = math.max(Config.MAX_ACTIVE_ENEMIES - EnemyService.count(), 1)
	local modifiers = if getModifiers then getModifiers() else nil
	local wave = DifficultyScaling.scaleWave(horde, diffId, partySize)
	local scaled, reserve = Waves.splitReserve(wave, if modifiers then modifiers.countMult else 1, budget)
	local kinds = Waves.expand(scaled)

	local floor = world:GetAttribute(Attr.World.Floor)
	local eliteCount = Elites.countForWave(
		if type(floor) == "number" then floor else 1,
		index,
		waveCount,
		diffId,
		if modifiers then modifiers.extraElites else 0
	)
	spawnKinds(kinds, {
		diffId = diffId,
		partySize = partySize,
		turn = (index - 1) * math.pi / math.max(regularCount(kinds), 1),
		elites = Elites.pick(kinds, eliteCount, math.random),
		weapons = Synergies.preferredWeaponsForWave(scaled),
	})
	return Waves.expand(reserve)
end

-- Lets in the next group of `waiting` if enough of the wave has died. Takes them out of the list.
local function enterReserve(waiting: { string })
	local free = Config.MAX_ACTIVE_ENEMIES - EnemyService.count()
	local size = Waves.reserveEntry(#waiting, free, Config.WAVE_RESERVE_GROUP)
	if size == 0 then
		return
	end
	local kinds: { string } = {}
	for _ = 1, size do
		-- At random, or each group would be all of one kind.
		table.insert(kinds, table.remove(waiting, math.random(#waiting)) :: string)
	end
	spawnKinds(kinds, {
		diffId = if getDifficulty then getDifficulty() else Config.DEFAULT_DIFFICULTY,
		partySize = math.clamp(#Players:GetPlayers(), 1, Config.PARTY_MAX_PLAYERS),
		turn = math.random() * 2 * math.pi,
	})
end

function WaveDirector.stop()
	generation += 1
	if world then
		world:SetAttribute(Attr.World.RoomState, "waiting")
		world:SetAttribute(Attr.World.EnemiesLeft, 0)
	end
end

function WaveDirector.isSandbox(): boolean
	return sandboxMode
end

function WaveDirector.setSandbox(enabled: boolean)
	sandboxMode = enabled == true
	if world then
		world:SetAttribute(Attr.World.DebugSandbox, sandboxMode)
	end
	if sandboxMode then
		generation += 1
		if world then
			world:SetAttribute(Attr.World.RoomState, "fighting")
			world:SetAttribute(Attr.World.EnemiesLeft, EnemyService.count())
		end
	end
end

function WaveDirector.runRoom(waves: { { [string]: number } }, onRoomCleared: () -> ())
	generation += 1
	local mine = generation

	if sandboxMode then
		world:SetAttribute(Attr.World.WaveCount, #waves)
		world:SetAttribute(Attr.World.Wave, 1)
		world:SetAttribute(Attr.World.RoomState, "fighting")
		world:SetAttribute(Attr.World.EnemiesLeft, EnemyService.count())
		return
	end

	task.spawn(function()
		local function current(): boolean
			return generation == mine
		end

		local function waitWhilePaused(): boolean
			while current() and isPaused and isPaused() do
				task.wait(POLL_SECONDS)
			end
			return current()
		end

		world:SetAttribute(Attr.World.WaveCount, #waves)
		for index, waveSpec in ipairs(waves) do
			if not waitWhilePaused() then
				return
			end
			world:SetAttribute(Attr.World.RoomState, "fighting")
			world:SetAttribute(Attr.World.Wave, index)
			local waiting = spawnWave(waveSpec, index, #waves)
			world:SetAttribute(Attr.World.EnemiesLeft, EnemyService.count() + #waiting)
			-- A wave with another behind it hands over once only its stragglers are left; the last
			-- wave has to be cleared for the door to open.
			local handOver = if index < #waves then Config.WAVE_CHAIN_REMAINING else 0
			repeat
				task.wait(POLL_SECONDS)
				if current() then
					if #waiting > 0 and not (isPaused and isPaused()) then
						enterReserve(waiting)
					end
					world:SetAttribute(Attr.World.EnemiesLeft, EnemyService.count() + #waiting)
				end
			until not current()
				or (
					not (isPaused and isPaused())
					and #waiting == 0
					and EnemyService.count() <= handOver
					and (handOver > 0 or not EnemyService.hasPendingBlasts())
				)
			if index < #waves and current() then
				task.wait(Config.WAVE_GAP_SECONDS)
			end
		end

		if not waitWhilePaused() then
			return
		end
		world:SetAttribute(Attr.World.RoomState, "cleared")
		world:SetAttribute(Attr.World.EnemiesLeft, 0)
		onRoomCleared()
	end)
end

function WaveDirector.start(dependencies: {
	world: Instance,
	getDifficulty: (() -> string)?,
	isPaused: (() -> boolean)?,
	getModifiers: (() -> { countMult: number, extraElites: number })?,
})
	world = dependencies.world
	getDifficulty = dependencies.getDifficulty
	isPaused = dependencies.isPaused
	getModifiers = dependencies.getModifiers
	world:SetAttribute(Attr.World.Wave, 1)
	world:SetAttribute(Attr.World.WaveCount, 1)
	world:SetAttribute(Attr.World.EnemiesLeft, 0)
	world:SetAttribute(Attr.World.RoomState, "waiting")
	world:SetAttribute(Attr.World.DebugSandbox, false)
end

return WaveDirector
