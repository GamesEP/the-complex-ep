--!strict
--[[
	Somebody who chose the Lobby whose trip outlasted the wait is in the next run while it goes on
	(docs/places.md#the-way-back). This says so, and if the trip fails for good lets them ask again:
	the result screen is the only other place that can.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Attr = require(Shared.core.Attr)
local Config = require(Shared.core.Config)
local Remotes = require(Shared.core.Net.Remotes)

local React = require(ReplicatedStorage:WaitForChild("Packages").react)

local Client = script:FindFirstAncestor("Client")

local UI = require(Client.ui.Mount)
local Scaled = require(Client.ui.DesignScale)
local Toast = require(Client.ui.Toast)
local hooks = require(Client.ui.hooks)
local ui = require(Client.ui.theme.Widgets)

local DISPLAY_ORDER = 56
local RETRY_SIZE = Vector2.new(150, 44)

local function ReturnNotice(props: { world: Instance })
	local trip = hooks.useAttribute(Players.LocalPlayer, Attr.Player.ReturnTrip)
	local runState = hooks.useAttribute(props.world, Attr.World.RunState)
	local isFailedShown, setFailedShown = React.useState(false)
	local isFighting = runState == "fighting" or runState == "transition"
	local hasFailed = isFighting and trip == "failed"

	React.useEffect(function(): (() -> ())?
		setFailedShown(hasFailed)
		if not hasFailed then
			return nil
		end
		local thread = task.delay(Config.RETURN_NOTICE_SECONDS, setFailedShown, false)
		return function()
			task.cancel(thread)
		end
	end, { hasFailed })

	local card: any = nil
	if isFighting and trip == "going" then
		card = React.createElement(Toast, {
			name = "ReturnNotice",
			text = "Volviendo al Lobby…",
			accent = ui.KINETIC,
		})
	elseif hasFailed and isFailedShown then
		card = React.createElement(Toast, {
			name = "ReturnNotice",
			text = "No pudimos llevarte al Lobby. Sigues en la run.",
			accent = ui.EMBER,
			action = React.createElement(ui.Button, {
				name = "Retry",
				order = 2,
				size = UDim2.fromOffset(RETRY_SIZE.X, RETRY_SIZE.Y),
				text = "REINTENTAR",
				onActivated = function()
					Remotes.ReturnToHub:FireServer()
				end,
			}),
		})
	end
	return React.createElement(Scaled.Frame, nil, { Card = card })
end

local screen = {}

function screen.start()
	local world = workspace:WaitForChild("World")
	return UI.mount("ReturnNotice", function()
		return React.createElement(ReturnNotice, { world = world })
	end, { displayOrder = DISPLAY_ORDER })
end

return screen
