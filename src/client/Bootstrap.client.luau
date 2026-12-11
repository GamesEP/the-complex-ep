--[[
	Wiring only. Everything with behaviour lives in a feature; this decides what starts, and in
	what order — and the order is load-bearing where a comment says so.

	The same two rules as the server bootstrap: no behaviour in this file, and any ordering
	that matters is a comment on the line that depends on it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environment = require(ReplicatedStorage:WaitForChild("Shared").core.Environment)

local Client = script.Parent

local Layout = require(Client.ui.ScreenMetrics)
local GothicCursor = require(Client.ui.GothicCursor)
local SoundPlayer = require(Client.core.SoundPlayer)

local BuildStamp = require(Client.features.environment.ui.BuildStamp)
local ArenaTheme = require(Client.features.world.ArenaTheme)
local CombatHud = require(Client.features.combat.ui.CombatHud)
local CombatInput = require(Client.features.combat.CombatInput)
local ControlsModal = require(Client.features.controls.ui.ControlsModal)
local DevPanel = require(Client.features.debug.ui.DevPanel)
local DoorGuide = require(Client.features.run.DoorGuide)
local DropVisuals = require(Client.features.drops.DropVisuals)
local EnemyAnimator = require(Client.features.enemies.EnemyAnimator)
local HubIsolation = require(Client.features.hub.HubIsolation)
local HubPartyUi = require(Client.features.party.ui.HubPartyUi)
local IsoCamera = require(Client.features.camera.IsoCamera)
local Knockback = require(Client.features.combat.Knockback)
local LoadingCurtain = require(Client.features.world.LoadingCurtain)
local PlayerAnimator = require(Client.features.combat.PlayerAnimator)
local ReviveVisuals = require(Client.features.revive.ReviveVisuals)
local WipeReviveModal = require(Client.features.revive.ui.WipeReviveModal)
local RunResult = require(Client.features.run.ui.RunResult)
local StartScreen = require(Client.features.run.ui.StartScreen)
local TonemapperController = require(Client.features.tonemapping.TonemapperController)
local UpgradeChoice = require(Client.features.upgrades.ui.UpgradeChoice)

-- Before anything builds a ScreenGui: every panel asks Layout how much room it has and mounts
-- inside the UIScale it hands out, so it has to know the screen first.
Layout.start()
GothicCursor.start()
LoadingCurtain.start()

IsoCamera.start()
DropVisuals.start()
EnemyAnimator.start()
PlayerAnimator.start()
SoundPlayer.start()
CombatInput.start({
	shake = IsoCamera.shake,
	onRecorderCommand = if Environment.isStudio() then DevPanel.handleRecorderCommand else nil,
})
Knockback.start()
ArenaTheme.start()
DoorGuide.start()
HubIsolation.start()
ReviveVisuals.start()
TonemapperController.start()

-- Everywhere but production, so a screenshot always says which experience it came from. The
-- decision is here rather than inside the screen: a watermark that can decide for itself to be
-- visible is one bad boolean away from being visible to players.
if not Environment.isProduction() then
	BuildStamp.start()
	DevPanel.start({
		setArenaTheme = ArenaTheme.setDebugOverride,
		setTonemapper = TonemapperController.apply,
		writeCombatTelemetry = CombatInput.writeTelemetry,
		writeAnimTelemetry = PlayerAnimator.writeTelemetry,
	})
end

-- Last: it waits for the server to have built the room, and nothing above should wait with it.
ControlsModal.start()
CombatHud.start({
	onOpenControls = ControlsModal.toggle,
})
-- Zero-pause 1-of-3 upgrade banner sits over the HUD without blocking combat.
UpgradeChoice.start({
	onPickFeedback = function()
		IsoCamera.shake(0.28, 0.13)
	end,
})
-- Start-run & difficulty screen opens while RunState == "preparing"; WipeReviveModal opens on
-- full-squad downed countdown; RunResult opens on victory/defeat.
HubPartyUi.start({
	onLaunchFeedback = function()
		IsoCamera.shake(0.36, 0.16)
	end,
	onOpenControls = ControlsModal.toggle,
})
StartScreen.start({
	onOpenControls = ControlsModal.toggle,
})
WipeReviveModal.start()
RunResult.start()
