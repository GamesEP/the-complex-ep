--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)
local Kit = require(Client.ui.kit)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

local Theme = Kit.Theme

local WORLD_ATTRS = {
	Attr.World.Floor,
	Attr.World.Room,
	Attr.World.RoomCount,
	Attr.World.RoomName,
	Attr.World.RunState,
	Attr.World.Difficulty,
	Attr.World.DoorOpen,
	Attr.World.DebugSandbox,
}

local FLOOR_LABELS = {
	[1] = "P1",
	[2] = "P2 Oh",
	[3] = "P3 My",
	[4] = "P4 Gon",
	[5] = "P5 Final",
}

local function buildFloorButtons(currentFloor: number, currentRoom: number): { [string]: any }
	local buttons: { [string]: any } = {}
	for f = 1, Config.FLOORS_PER_RUN do
		buttons[`Floor{f}`] = React.createElement(DevPrimitives.ChipButton, {
			text = FLOOR_LABELS[f] or `P{f}`,
			active = currentFloor == f,
			order = f,
			onActivated = function()
				DevPrimitives.send("jumpRoom", { floor = f, room = currentRoom })
			end,
		})
	end
	return buttons
end

local function buildRoomButtons(currentFloor: number, currentRoom: number, runState: string): { [string]: any }
	local buttons: { [string]: any } = {}
	local floorDef = Config.FLOORS[currentFloor]
	local hasBoss = floorDef ~= nil and floorDef.bossRoom ~= nil
	for i = 1, Config.ROOMS_PER_FLOOR do
		local isBoss = hasBoss and i == Config.ROOMS_PER_FLOOR
		local label = if isBoss then `R{i} BOSS` else `R{i}`
		buttons[`Room{i}`] = React.createElement(DevPrimitives.ChipButton, {
			text = label,
			active = currentRoom == i and runState == "fighting",
			tone = if isBoss then Theme.DANGER else nil,
			order = i,
			onActivated = function()
				DevPrimitives.send("jumpRoom", { floor = currentFloor, room = i })
			end,
		})
	end
	return buttons
end

local function buildFlowButtons(doorOpen: boolean, sandbox: boolean): { [string]: any }
	return {
		ClearRoom = React.createElement(DevPrimitives.ChipButton, {
			text = "Limpiar Sala",
			tone = Theme.VITAL,
			order = 1,
			onActivated = function()
				DevPrimitives.send("clearRoom", {})
			end,
		}),
		OpenDoor = React.createElement(DevPrimitives.ChipButton, {
			text = if doorOpen then "Puerta Abierta" else "Abrir Puerta",
			active = doorOpen,
			tone = Theme.VITAL,
			order = 2,
			onActivated = function()
				DevPrimitives.send("openDoor", {})
			end,
		}),
		Sandbox = React.createElement(DevPrimitives.ChipButton, {
			text = if sandbox then "Sandbox: ON" else "Sandbox: OFF",
			active = sandbox,
			order = 3,
			onActivated = function()
				DevPrimitives.send("setSandbox", { enabled = not sandbox })
			end,
		}),
	}
end

local function buildDifficultyButtons(currentDiff: string): { [string]: any }
	local buttons: { [string]: any } = {}
	for i, diffId in ipairs(Config.DIFFICULTY_ORDER) do
		local def = Config.DIFFICULTIES[diffId]
		buttons[`Diff_{diffId}`] = React.createElement(DevPrimitives.ChipButton, {
			text = Text.t(`difficulty.{diffId}.short`),
			active = currentDiff == diffId,
			tone = def.color,
			order = i,
			onActivated = function()
				DevPrimitives.send("setDifficulty", { difficulty = diffId })
			end,
		})
	end
	return buttons
end

local function buildRunStateButtons(runState: string): { [string]: any }
	return {
		Preparing = React.createElement(DevPrimitives.ChipButton, {
			text = "Preparing",
			active = runState == "preparing",
			order = 1,
			onActivated = function()
				DevPrimitives.send("forceRunState", { state = "preparing" })
			end,
		}),
		Victory = React.createElement(DevPrimitives.ChipButton, {
			text = "Victory",
			active = runState == "victory",
			tone = Theme.VITAL,
			order = 2,
			onActivated = function()
				DevPrimitives.send("forceRunState", { state = "victory" })
			end,
		}),
		Defeat = React.createElement(DevPrimitives.ChipButton, {
			text = "Defeat",
			active = runState == "defeat",
			tone = Theme.DANGER,
			order = 3,
			onActivated = function()
				DevPrimitives.send("forceRunState", { state = "defeat" })
			end,
		}),
	}
end

local function buildPlayerButtons(): { [string]: any }
	return {
		Teleport = React.createElement(DevPrimitives.ChipButton, {
			text = "TP a Spawn",
			order = 1,
			onActivated = function()
				DevPrimitives.send("teleportSpawn", {})
			end,
		}),
		Respawn = React.createElement(DevPrimitives.ChipButton, {
			text = "Respawn (Test UI)",
			tone = Theme.EMBER,
			order = 2,
			onActivated = function()
				DevPrimitives.send("respawnPlayer", {})
			end,
		}),
	}
end

local function RunTab(props: { world: Instance })
	local world = hooks.useAttributes(props.world, WORLD_ATTRS)
	local currentFloor = world.Floor or 1
	local currentRoom = world.Room or 1
	local currentDiff = world.Difficulty or Config.DEFAULT_DIFFICULTY
	local runState = world.RunState or "preparing"
	local sandbox = world.DebugSandbox == true
	local roomId: string? = world.RoomName
	local roomName = if roomId and roomId ~= "" then Text.t(`room.{roomId}.name`) else "-"

	return React.createElement(Kit.Stack, { name = "RunTab" }, {
		Summary = React.createElement(DevPrimitives.Line, {
			name = "Summary",
			text = `{tostring(runState):upper()} · P{currentFloor}/{Config.FLOORS_PER_RUN} · S{currentRoom}/{world.RoomCount or Config.ROOMS_PER_FLOOR} · {roomName}`,
			color = Theme.DEV_ACCENT,
			layoutOrder = 1,
		}),
		FloorsHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "FloorsHeader", text = "Saltar a Piso", order = 2 }
		),
		FloorsRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "FloorsRow", order = 3 },
			buildFloorButtons(currentFloor, currentRoom)
		),
		RoomsHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "RoomsHeader", text = "Saltar a Sala", order = 4 }
		),
		RoomsRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "RoomsRow", order = 5 },
			buildRoomButtons(currentFloor, currentRoom, runState)
		),

		FlowHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "FlowHeader", text = "Control de Sala y Oleadas", order = 6 }
		),
		FlowRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "FlowRow", order = 7 },
			buildFlowButtons(world.DoorOpen == true, sandbox)
		),

		DiffHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "DiffHeader", text = "Dificultad en Vivo", order = 8 }
		),
		DiffRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "DiffRow", order = 9 },
			buildDifficultyButtons(currentDiff)
		),

		StateHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "StateHeader", text = "Forzar Estado de Run", order = 10 }
		),
		StateRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "StateRow", order = 11 },
			buildRunStateButtons(runState)
		),

		PlayerHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ name = "PlayerHeader", text = "Posición y Respawn", order = 12 }
		),
		PlayerRow = React.createElement(
			DevPrimitives.WrapRow,
			{ name = "PlayerRow", order = 13 },
			buildPlayerButtons()
		),
	})
end

return RunTab
