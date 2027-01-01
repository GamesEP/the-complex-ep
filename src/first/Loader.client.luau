--!strict
--[[
	The first thing a client runs, in either place: put the curtain up and take Roblox's default
	loading screen down, before the rest of the game has replicated.

	Arriving by teleport, the previous place handed its curtain to TeleportService and it is still
	on screen; adopting it means the trip from the Lobby to a Run is one unbroken curtain rather
	than curtain, Roblox loading screen, curtain. `client/features/world/LoadingCurtain` fades it
	out when the room is ready. See docs/places.md.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")

local Curtain = require(script.Parent:WaitForChild("Curtain"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

local arriving = TeleportService:GetArrivingTeleportGui()
local gui = if arriving and arriving:IsA("ScreenGui") then arriving else Curtain.build(Curtain.JOINING)
gui.Name = Curtain.NAME
gui.Parent = playerGui

ReplicatedFirst:RemoveDefaultLoadingScreen()
