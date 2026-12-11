--!strict
--[[
	Studio-only `BindableEvent` bridge (`Players.LocalPlayer.StudioProbeDriver`) for automated
	Play-mode feel and telemetry probes (`scripts/studio-probes.mjs`).

	Because Studio MCP's `execute_luau` runs in a separate cached Luau VM from `Bootstrap.client`,
	probes cannot `require(CombatInput)` directly. Firing commands on this BindableEvent executes
	actions inside the live Game Client VM with frame-exact timing. Never mounted outside Studio.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

export type DriverActions = {
	beginAttack: () -> (),
	endAttack: () -> (),
	dash: () -> (),
	beginBlock: () -> (),
	endBlock: () -> (),
	castSlot: (slot: number) -> (),
	onRecorderCommand: ((command: string) -> ())?,
}

local StudioDriver = {}

function StudioDriver.mount(actions: DriverActions): BindableEvent
	local player = Players.LocalPlayer
	local existing = player:FindFirstChild("StudioProbeDriver")
	if existing then
		existing:Destroy()
	end

	local event = Instance.new("BindableEvent")
	event.Name = "StudioProbeDriver"
	event.Parent = player

	local syntheticMoveDir: Vector3? = nil

	RunService.RenderStepped:Connect(function()
		if not syntheticMoveDir then
			return
		end
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid and humanoid.Health > 0 then
			humanoid:Move(syntheticMoveDir, false)
		end
	end)

	event.Event:Connect(function(command: any, arg1: any)
		if command == "attackTap" then
			actions.beginAttack()
			actions.endAttack()
		elseif command == "attackHold" then
			actions.beginAttack()
		elseif command == "attackRelease" then
			actions.endAttack()
		elseif command == "dash" then
			actions.dash()
		elseif command == "blockStart" then
			actions.beginBlock()
		elseif command == "blockEnd" then
			actions.endBlock()
		elseif command == "castSlot" and type(arg1) == "number" then
			actions.castSlot(arg1)
		elseif command == "moveDir" then
			if typeof(arg1) == "Vector3" and arg1.Magnitude > 1e-3 then
				syntheticMoveDir = arg1.Unit
			else
				syntheticMoveDir = nil
				local character = player.Character
				local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
				if humanoid then
					humanoid:Move(Vector3.zero, false)
				end
			end
		elseif
			(command == "resetRecorder" or command == "dumpRecorder" or command == "stopRecorder")
			and actions.onRecorderCommand
		then
			actions.onRecorderCommand(command)
		end
	end)

	return event
end

return StudioDriver
