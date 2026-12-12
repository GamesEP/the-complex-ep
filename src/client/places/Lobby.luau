--[[
	The Lobby place's client, as wiring: the Hub room, the party screen, and getting ready to
	leave for a Run.

	This list is the Lobby's whole client — including its controls. Nothing of combat is started,
	so the Lobby's input is Roblox's own character controls plus what the screens below bind for
	themselves; to give the Lobby an input of its own, start it here. The same two rules as every
	bootstrap (CLAUDE.md): no behaviour in this file, and any ordering that matters is a comment
	on the line that depends on it.
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environment = require(ReplicatedStorage:WaitForChild("Shared").core.Environment)
local Curtain = require(ReplicatedFirst:WaitForChild("First"):WaitForChild("Curtain"))

local Client = script.Parent.Parent

local Layout = require(Client.ui.ScreenMetrics)
local GothicCursor = require(Client.ui.GothicCursor)
local SoundPlayer = require(Client.core.SoundPlayer)

local BuildStamp = require(Client.features.environment.ui.BuildStamp)
local ControlsModal = require(Client.features.controls.ui.ControlsModal)
local HubAmbience = require(Client.features.hub.HubAmbience)
local HubIsolation = require(Client.features.hub.HubIsolation)
local HubPartyUi = require(Client.features.party.ui.HubPartyUi)
local IsoCamera = require(Client.features.camera.IsoCamera)
local LoadingCurtain = require(Client.features.world.LoadingCurtain)
local RunPreloader = require(Client.features.travel.RunPreloader)
local TonemapperController = require(Client.features.tonemapping.TonemapperController)
local TravelCurtain = require(Client.features.travel.TravelCurtain)

local Lobby = {}

function Lobby.start()
	-- Before anything builds a ScreenGui: every panel asks Layout how much room it has and mounts
	-- inside the UIScale it hands out, so it has to know the screen first.
	Layout.start()
	GothicCursor.start()
	LoadingCurtain.start()

	IsoCamera.start()
	SoundPlayer.start()
	HubIsolation.start()
	HubAmbience.start()
	TonemapperController.start()

	-- The trip to a Run starts on the server, so the curtain it shows is handed over now.
	TravelCurtain.start(Curtain.TO_RUN)
	RunPreloader.start()

	-- Everywhere but production, so a screenshot always says which experience it came from.
	if not Environment.isProduction() then
		BuildStamp.start()
	end

	ControlsModal.start()
	HubPartyUi.start({
		onLaunchFeedback = function()
			IsoCamera.shake(0.36, 0.16)
		end,
		onOpenControls = ControlsModal.toggle,
	})
end

return Lobby
