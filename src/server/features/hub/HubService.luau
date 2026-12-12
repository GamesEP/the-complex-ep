--!strict
--[[
	The Lobby's Hub room (`plans/gdd/systems.md`, Hub).

	The room is not built here. It is authored in Studio in the Lobby place — `Workspace.World`,
	with the Hub model and a SpawnLocation inside it — and pulled into `places/lobby/`
	(docs/places.md). All this does is hold the place to what the code needs from it, and say so
	in the log when a Studio edit removed one: a missing folder or spawn is otherwise a client
	that waits for `World` forever, or a player standing at the origin under the floor.

	Hiding other players' avatars is the client's (`client/features/hub/HubIsolation`).
]]

local HubService = {}

type Record = (string, string, string, { [string]: any }?) -> ()

-- The name every client waits for, in both places.
local WORLD_NAME = "World"

function HubService.start(deps: { record: Record? }): Instance
	local world = workspace:FindFirstChild(WORLD_NAME)
	if not world then
		-- Stand one up so the client UI mounts and somebody can read the fault in `make logs`.
		local placeholder = Instance.new("Folder")
		placeholder.Name = WORLD_NAME
		placeholder.Parent = workspace
		world = placeholder
		if deps.record then
			deps.record("lobby", "world-missing", "the Lobby place has no Workspace.World", nil)
		end
		warn("Lobby place has no Workspace.World — pull it from Studio or rebuild (docs/places.md)")
	end
	if not world:FindFirstChildWhichIsA("SpawnLocation", true) then
		if deps.record then
			deps.record("lobby", "spawn-missing", "Workspace.World has no SpawnLocation", nil)
		end
		warn("Lobby Workspace.World has no SpawnLocation — players spawn at the origin")
	end
	return world :: Instance
end

return HubService
