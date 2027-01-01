--!strict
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
local VfxBudget = require(Client.core.VfxBudget)

local Abyss = require(Client.features.world.Abyss)
local BuildStamp = require(Client.features.environment.ui.BuildStamp)
local ControlStore = require(Client.features.controls.stores.ControlStore)
local ControlsModal = require(Client.features.controls.ui.ControlsModal)
local PreferencesApplier = require(Client.features.controls.PreferencesApplier)
local HubAmbience = require(Client.features.hub.HubAmbience)
local HubPartyUi = require(Client.features.party.ui.HubPartyUi)
local HubShopUi = require(Client.features.shop.ui.HubShopUi)
local HubWeaponShopUi = require(Client.features.weapons.ui.HubWeaponShopUi)
local HubZones = require(Client.features.hub.HubZones)
local IsoCamera = require(Client.features.camera.IsoCamera)
local LoadingCurtain = require(Client.features.world.LoadingCurtain)
local PartyStore = require(Client.features.party.stores.PartyStore)
local ProfileNotice = require(Client.features.persistence.ui.ProfileNotice)
local ProgressionStore = require(Client.features.progression.stores.ProgressionStore)
local RunPreloader = require(Client.features.travel.RunPreloader)
local ShopStore = require(Client.features.shop.stores.ShopStore)
local SkillTree = require(Client.features.progression.ui.SkillTree)
local TonemapperController = require(Client.features.tonemapping.TonemapperController)
local TravelCurtain = require(Client.features.travel.TravelCurtain)
local WeaponShopStore = require(Client.features.weapons.stores.WeaponShopStore)

local Lobby = {}

function Lobby.start()
	-- Before anything builds a ScreenGui: every panel asks Layout how much room it has and mounts
	-- inside the UIScale it hands out, so it has to know the screen first.
	Layout.start()
	ProfileNotice.start({})
	GothicCursor.start()
	LoadingCurtain.start()

	IsoCamera.start()
	Abyss.start()
	SoundPlayer.start()
	PreferencesApplier.start({
		setMusic = SoundPlayer.setBgmVolumeScale,
		setSfx = SoundPlayer.setSfxVolumeScale,
		setShake = IsoCamera.setShakeScale,
		setReducedVfx = VfxBudget.setReduced,
		setReducedGround = VfxBudget.setGroundReduced,
	})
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
	HubZones.start({
		onEnterElevator = function()
			ShopStore.setOpen(false)
			WeaponShopStore.setOpen(false)
			ProgressionStore.setOpen(false)
			PartyStore.setMenuOpen(true)
		end,
		onLeaveElevator = function()
			PartyStore.setMenuOpen(false)
		end,
		onEnterShop = function()
			PartyStore.setMenuOpen(false)
			WeaponShopStore.setOpen(false)
			ProgressionStore.setOpen(false)
			ShopStore.setOpen(true)
		end,
		onLeaveShop = function()
			ShopStore.setOpen(false)
		end,
		onEnterTree = function()
			PartyStore.setMenuOpen(false)
			ShopStore.setOpen(false)
			WeaponShopStore.setOpen(false)
			ProgressionStore.setOpen(true)
		end,
		onLeaveTree = function()
			ProgressionStore.setOpen(false)
		end,
		onInteractWeaponRack = function()
			PartyStore.setMenuOpen(false)
			ShopStore.setOpen(false)
			ProgressionStore.setOpen(false)
			WeaponShopStore.setOpen(true)
		end,
		onLeaveWeaponRack = function()
			WeaponShopStore.setOpen(false)
		end,
	})
	HubShopUi.start({
		onDismiss = HubZones.dismissShop,
		isCovered = ControlStore.isOpen,
	})
	HubWeaponShopUi.start({ isCovered = ControlStore.isOpen })
	SkillTree.start({
		onDismiss = HubZones.dismissTree,
		isCovered = ControlStore.isOpen,
	})
	HubPartyUi.start({
		onLaunchFeedback = function()
			IsoCamera.shake(0.36, 0.16)
		end,
		onOpenControls = ControlsModal.toggle,
		onDismissMenu = HubZones.dismissElevator,
		isCovered = ControlStore.isOpen,
		-- Every station of this place, for what the header hides and what goes over them.
		isStationOpen = function(): boolean
			return PartyStore.menuOpen() or ShopStore.open() or WeaponShopStore.open() or ProgressionStore.open()
		end,
	})
end

return Lobby
