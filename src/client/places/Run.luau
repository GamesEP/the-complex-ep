--!strict
--[[
	The Run place's client, as wiring: combat input, the HUD, and every screen of a run.
	Everything with behaviour lives in a feature; this decides what starts, and in what order —
	and the order is load-bearing where a comment says so.

	This list is the Run's whole client, including its controls (`CombatInput`). The Lobby has a
	list of its own (`places/Lobby`) and shares none of the combat half. The same two rules as
	every bootstrap (CLAUDE.md): no behaviour in this file, and any ordering that matters is a
	comment on the line that depends on it.
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environment = require(ReplicatedStorage:WaitForChild("Shared").core.Environment)
local Curtain = require(ReplicatedFirst:WaitForChild("First"):WaitForChild("Curtain"))

local Client = script.Parent.Parent

local Layout = require(Client.ui.ScreenMetrics)
local GothicCursor = require(Client.ui.GothicCursor)
local SoundPlayer = require(Client.core.SoundPlayer)
local VfxBudget = require(Client.core.VfxBudget)

local Abyss = require(Client.features.world.Abyss)
local BuildStamp = require(Client.features.environment.ui.BuildStamp)
local ArenaTheme = require(Client.features.world.ArenaTheme)
local CombatHud = require(Client.features.combat.ui.CombatHud)
local CombatInput = require(Client.features.combat.CombatInput)
local ControlStore = require(Client.features.controls.stores.ControlStore)
local ControlsModal = require(Client.features.controls.ui.ControlsModal)
local PreferencesApplier = require(Client.features.controls.PreferencesApplier)
local DevPanel = require(Client.features.debug.ui.DevPanel)
local DoorGuide = require(Client.features.run.DoorGuide)
local DropVisuals = require(Client.features.drops.DropVisuals)
local EnemyAnimator = require(Client.features.enemies.EnemyAnimator)
local HurtOverlay = require(Client.features.combat.ui.HurtOverlay)
local IsoCamera = require(Client.features.camera.IsoCamera)
local Knockback = require(Client.features.combat.Knockback)
local LoadingCurtain = require(Client.features.world.LoadingCurtain)
local PlayerAnimator = require(Client.features.combat.PlayerAnimator)
local ProfileNotice = require(Client.features.persistence.ui.ProfileNotice)
local ReviveVisuals = require(Client.features.revive.ReviveVisuals)
local WipeReviveModal = require(Client.features.revive.ui.WipeReviveModal)
local RunResult = require(Client.features.run.ui.RunResult)
local RunNotice = require(Client.features.run.ui.RunNotice)
local StartScreen = require(Client.features.run.ui.StartScreen)
local TonemapperController = require(Client.features.tonemapping.TonemapperController)
local TravelCurtain = require(Client.features.travel.TravelCurtain)
local UpgradeChoice = require(Client.features.upgrades.ui.UpgradeChoice)
local UpgradeStore = require(Client.features.upgrades.stores.UpgradeStore)

local Run = {}

local function isOfferOpen(): boolean
	return UpgradeStore.offer() ~= nil
end

function Run.start()
	-- Before anything builds a ScreenGui: every panel asks Layout how much room it has and mounts
	-- inside the UIScale it hands out, so it has to know the screen first.
	Layout.start()
	ProfileNotice.start({ isOfferOpen = isOfferOpen })
	GothicCursor.start()
	LoadingCurtain.start()

	IsoCamera.start()
	Abyss.start()
	DropVisuals.start()
	EnemyAnimator.start()
	PlayerAnimator.start()
	SoundPlayer.start()
	PreferencesApplier.start({
		setMusic = SoundPlayer.setBgmVolumeScale,
		setSfx = SoundPlayer.setSfxVolumeScale,
		setShake = IsoCamera.setShakeScale,
		setReducedVfx = VfxBudget.setReduced,
		setReducedGround = VfxBudget.setGroundReduced,
		setEnemyShadows = EnemyAnimator.setShadows,
	})
	CombatInput.start({
		shake = IsoCamera.shake,
		onRecorderCommand = if Environment.isStudio() then DevPanel.handleRecorderCommand else nil,
	})
	Knockback.start()
	ArenaTheme.start()
	DoorGuide.start()
	ReviveVisuals.start()
	TonemapperController.start()
	-- The trip back to the Lobby starts on the server, so the curtain it shows is handed over now.
	TravelCurtain.start(Curtain.TO_LOBBY)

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
		takenActions = UpgradeStore.takenActions,
	})
	HurtOverlay.start()
	-- Zero-pause 1-of-3 upgrade banner sits over the HUD without blocking combat.
	UpgradeChoice.start({
		onPickFeedback = function()
			IsoCamera.shake(0.28, 0.13)
		end,
	})
	-- Start-run & difficulty screen opens while RunState == "preparing"; WipeReviveModal opens on
	-- full-squad downed countdown; RunResult opens on victory/defeat.
	StartScreen.start({
		onOpenControls = ControlsModal.toggle,
		isCovered = ControlStore.isOpen,
	})
	WipeReviveModal.start({ isCovered = ControlStore.isOpen })
	RunResult.start({ isCovered = ControlStore.isOpen })
	RunNotice.start({
		isOfferOpen = isOfferOpen,
		isCovered = ControlStore.isOpen,
	})
end

return Run
