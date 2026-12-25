local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local React = require(Packages.react)

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Text = require(Shared.core.Text)

local Client = script:FindFirstAncestor("Client")
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DevPrimitives = require(script.Parent.Parent.DevPrimitives)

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
			accent = if f >= 2 then ui.KINETIC else ui.HAZARD,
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
			accent = if isBoss then ui.STRIKE else ui.HAZARD,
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
			accent = ui.VITAL,
			order = 1,
			onActivated = function()
				DevPrimitives.send("clearRoom", {})
			end,
		}),
		OpenDoor = React.createElement(DevPrimitives.ChipButton, {
			text = if doorOpen then "Puerta Abierta" else "Abrir Puerta",
			active = doorOpen,
			accent = ui.VITAL,
			order = 2,
			onActivated = function()
				DevPrimitives.send("openDoor", {})
			end,
		}),
		Sandbox = React.createElement(DevPrimitives.ChipButton, {
			text = if sandbox then "Sandbox: ON" else "Sandbox: OFF",
			active = sandbox,
			accent = ui.KINETIC,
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
			accent = def.color,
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
			accent = ui.VITAL,
			order = 2,
			onActivated = function()
				DevPrimitives.send("forceRunState", { state = "victory" })
			end,
		}),
		Defeat = React.createElement(DevPrimitives.ChipButton, {
			text = "Defeat",
			active = runState == "defeat",
			accent = ui.STRIKE,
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
			accent = ui.HEAVY,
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

	return React.createElement("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, {
		Layout = React.createElement("UIListLayout", {
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Summary = React.createElement(ui.Title, {
			text = `Estado: {tostring(runState):upper()} · P{currentFloor}/{Config.FLOORS_PER_RUN} · S{currentRoom}/{world.RoomCount or Config.ROOMS_PER_FLOOR} ({roomName})`,
			font = ui.MONO_FONT,
			textSize = 11,
			color = ui.KINETIC,
			order = 1,
		}),
		FloorsHeader = React.createElement(DevPrimitives.SectionHeader, { text = "Saltar a Piso", order = 2 }),
		FloorsRow = React.createElement(
			DevPrimitives.WrapRow,
			{ order = 3 },
			buildFloorButtons(currentFloor, currentRoom)
		),
		RoomsHeader = React.createElement(DevPrimitives.SectionHeader, { text = "Saltar a Sala", order = 4 }),
		RoomsRow = React.createElement(
			DevPrimitives.WrapRow,
			{ order = 5 },
			buildRoomButtons(currentFloor, currentRoom, runState)
		),

		FlowHeader = React.createElement(
			DevPrimitives.SectionHeader,
			{ text = "Control de Sala y Oleadas", order = 6 }
		),
		FlowRow = React.createElement(
			DevPrimitives.WrapRow,
			{ order = 7 },
			buildFlowButtons(world.DoorOpen == true, sandbox)
		),

		DiffHeader = React.createElement(DevPrimitives.SectionHeader, { text = "Dificultad en Vivo", order = 8 }),
		DiffRow = React.createElement(DevPrimitives.WrapRow, { order = 9 }, buildDifficultyButtons(currentDiff)),

		StateHeader = React.createElement(DevPrimitives.SectionHeader, { text = "Forzar Estado de Run", order = 10 }),
		StateRow = React.createElement(DevPrimitives.WrapRow, { order = 11 }, buildRunStateButtons(runState)),

		PlayerHeader = React.createElement(DevPrimitives.SectionHeader, { text = "Posición y Respawn", order = 12 }),
		PlayerRow = React.createElement(DevPrimitives.WrapRow, { order = 13 }, buildPlayerButtons()),
	})
end

return RunTab
