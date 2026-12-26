--[[
	The Lobby place's server, as wiring: the Hub room, parties, and the teleport into a Run.

	The same two rules as every bootstrap (CLAUDE.md): no behaviour here — a line names a module,
	calls its `start`, or connects a lifecycle event — and any ordering that matters is a comment
	on the line that depends on it.

	Nothing of combat is started. A Lobby server never runs a wave, so it never pays for one.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Place = require(Shared.core.Place)
local SelfTests = require(Shared.core.SelfTests)
local Text = require(Shared.core.Text)

local Server = script.Parent.Parent

local Admin = require(Server.core.Admin)
local Dispatcher = require(Server.core.Net.Dispatcher)

local BlessingService = require(Server.features.monetization.BlessingService)
local ControlSettingsService = require(Server.features.controls.ControlSettingsService)
local EventReporter = require(Server.features.analytics.EventReporter)
local FeatService = require(Server.features.progression.FeatService)
local FlagService = require(Server.features.flags.FlagService)
local HubService = require(Server.features.hub.HubService)
local KitResolver = require(Server.features.kits.KitResolver)
local LobbyCollisions = require(Server.features.hub.LobbyCollisions)
local LogSink = require(Server.features.telemetry.LogSink)
local OpenLobbies = require(Server.features.travel.OpenLobbies)
local PartyService = require(Server.features.party.PartyService)
local ProfileService = require(Server.features.persistence.ProfileService)
local ProgressionService = require(Server.features.progression.ProgressionService)
local PurchaseService = require(Server.features.monetization.PurchaseService)
local SmokeService = require(Server.features.travel.SmokeService)
local Travel = require(Server.features.travel.Travel)

local Lobby = {}

function Lobby.start()
	-- First, so everything below is inside the recording. It announces the environment and the
	-- build on the way up, which is the line every other line is read against.
	LogSink.start()

	-- Before anything that reports to it. It needs nothing below: a flag nobody has read yet has its default.
	EventReporter.startLobby({
		place = Place.LOBBY,
		isEnabled = function(player: Player): boolean
			return FlagService.enabled("ANALYTICS", player)
		end,
		previousGroup = Travel.previousGroup,
		record = LogSink.record,
	})

	-- Before anything here can yield: a receipt that finds no handler is marked as delivered and
	-- lost. It waits for the profiles, which start below. See docs/monetization.md.
	PurchaseService.start({
		isSettled = ProfileService.isSettled,
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		saveAsync = ProfileService.saveAsync,
		onGranted = function(player: Player, product: string)
			BlessingService.onGranted(player)
			EventReporter.onProductBought(player, product)
		end,
		record = LogSink.record,
	})

	-- Pure self tests, on the way up, in Studio only; the same set `make test` runs offline.
	if RunService:IsStudio() then
		SelfTests.run(Shared)
	end

	-- Early, so a profile is loading while the rest comes up.
	ProfileService.start({ record = LogSink.record })
	-- After the profiles, which it reads and watches.
	ProgressionService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		record = LogSink.record,
		canBuy = function(player: Player): boolean
			return FlagService.enabled("PROGRESSION_PURCHASES", player)
		end,
		onSpent = EventReporter.onSpent,
	})
	-- After the progression service. No Hazaña is met here: only the badges somebody is still owed.
	FeatService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		record = LogSink.record,
	})
	-- After the profiles too.
	BlessingService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		record = LogSink.record,
	})

	-- Before the room is read: a Blender kit asset placed in it may be older than its template.
	KitResolver.start({ record = LogSink.record })
	local world = HubService.start({ record = LogSink.record })
	LobbyCollisions.start()

	Travel.start({
		record = LogSink.record,
		onLaunchFailed = function(player: Player, message: string)
			PartyService.unlockPlayerParty(player, Text.msg("party.launch.teleportError", { reason = message }))
		end,
		onLaunched = EventReporter.onLaunched,
		isSmokeLaunch = SmokeService.isSmokeLaunch,
	})
	-- So a group in a run knows whether this server is still here to come back to.
	OpenLobbies.announce(LogSink.record)
	-- After the profiles, which say who has won a run.
	PartyService.start({
		onLaunchRequest = Travel.launchParty,
		record = LogSink.record,
		world = world,
		hasProtocols = ProgressionService.hasProtocols,
		canLaunch = function(player: Player): boolean
			return FlagService.enabled("PARTY_TELEPORT", player)
		end,
	})
	-- After the party service, which regroups the players who come back from the same run.
	Travel.watchTickets(PartyService.reunite)
	-- After the party service, whose launch it calls. Dev-only: it refuses in production.
	SmokeService.startLobby({
		requestLaunch = PartyService.requestLaunch,
		isProfileSettled = ProfileService.isSettled,
		updateProfile = ProfileService.update,
		record = LogSink.record,
	})

	-- Before anybody joins, so a player never spends their first frames with no flags resolved.
	FlagService.start({ isStaff = Admin.isAdmin, record = LogSink.record })
	ControlSettingsService.start({ record = LogSink.record })

	-- Every client->server remote this place serves, through the contract. The Lobby has no run,
	-- so it answers no phases; `seal` fails if a remote the contract gives it was left out.
	Dispatcher.init({ place = Place.LOBBY, phases = {}, isAdmin = Admin.isAdmin })

	Dispatcher.connect("ChooseDifficulty", PartyService.setDifficulty)
	Dispatcher.connect("StartRun", PartyService.requestLaunch)
	Dispatcher.connect("CreateParty", PartyService.createParty)
	Dispatcher.connect("SetPartyPrivacy", PartyService.setPartyPrivacy)
	Dispatcher.connect("JoinParty", PartyService.joinParty)
	Dispatcher.connect("InvitePlayer", PartyService.invitePlayer)
	Dispatcher.connect("RespondInvite", PartyService.respondInvite)
	Dispatcher.connect("LeaveParty", PartyService.leaveParty)
	Dispatcher.connect("KickMember", PartyService.kickMember)
	Dispatcher.connect("SetProtocols", PartyService.setProtocols)
	Dispatcher.connect("BuyTreeNode", ProgressionService.buyTreeNode)
	Dispatcher.connect("BuyUnlockable", ProgressionService.buyUnlockable)
	Dispatcher.connect("BuyPerk", ProgressionService.buyPerk)
	Dispatcher.connect("ArmBlessing", BlessingService.arm)
	Dispatcher.connect("SetControlSettings", ControlSettingsService.setSettings)
	Dispatcher.connect("Diagnostic", LogSink.onClientReport)
	Dispatcher.seal()

	-- Every feature holding per-player state forgets it here, one line per feature.
	Players.PlayerRemoving:Connect(function(player: Player)
		-- Deferred, so it runs after every line below: a feature's `forget` can still write to the
		-- profile if it does not yield, and if nobody has taken the profile already. What
		-- a teleport owes is written before it starts. First, so an error below cannot skip it and
		-- leave the profile locked. See docs/persistence.md.
		task.defer(ProfileService.forget, player)
		BlessingService.forget(player)
		ControlSettingsService.forget(player)
		EventReporter.forget(player)
		FeatService.forget(player)
		PartyService.forget(player)
		SmokeService.forget(player)
		Travel.forget(player)
	end)

	print(`lobby ready: {world:GetFullName()}`)
end

return Lobby
