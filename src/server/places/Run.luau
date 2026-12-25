--[[
	The Run place's server, as wiring: build the world, wire every remote through the Dispatcher's
	contract, start the services, connect the player lifecycle. Everything with behaviour lives in
	a feature.

	Two rules keep this file readable as the game grows (CLAUDE.md):

	  1. **No behaviour here.** If a line does something other than name a module, call its
	     `start`, or connect a lifecycle event, it belongs in a feature.
	  2. **Order is only load-bearing where a comment says so.** Anywhere a `start` has to
	     come before another, say why on the line.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Place = require(Shared.core.Place)
local SelfTests = require(Shared.core.SelfTests)
local CombatAudio = require(Shared.features.combat.CombatAudio)
local Melee = require(Shared.features.combat.Melee)
local Waves = require(Shared.features.enemies.Waves)

local Server = script.Parent.Parent

local Admin = require(Server.core.Admin)
local Dispatcher = require(Server.core.Net.Dispatcher)
local VfxAssetResolver = require(Server.core.VfxAssetResolver)

local BlessingService = require(Server.features.monetization.BlessingService)
local CombatService = require(Server.features.combat.CombatService)
local ControlSettingsService = require(Server.features.controls.ControlSettingsService)
local DebugService = require(Server.features.debug.DebugService)
local DropService = require(Server.features.drops.DropService)
local EnemyService = require(Server.features.enemies.EnemyService)
local EventReporter = require(Server.features.analytics.EventReporter)
local FeatService = require(Server.features.progression.FeatService)
local FlagService = require(Server.features.flags.FlagService)
local LogSink = require(Server.features.telemetry.LogSink)
local ProfileService = require(Server.features.persistence.ProfileService)
local ProgressionService = require(Server.features.progression.ProgressionService)
local PurchaseService = require(Server.features.monetization.PurchaseService)
local ReviveService = require(Server.features.revive.ReviveService)
local RunDirector = require(Server.features.run.RunDirector)
local RunTally = require(Server.features.run.RunTally)
local SmokeService = require(Server.features.travel.SmokeService)
local StyleService = require(Server.features.style.StyleService)
local Travel = require(Server.features.travel.Travel)
local UpgradeService = require(Server.features.upgrades.UpgradeService)
local WaveDirector = require(Server.features.enemies.WaveDirector)
local ArenaDressing = require(Server.features.world.ArenaDressing)
local KitResolver = require(Server.features.kits.KitResolver)
local WorldBuilder = require(Server.features.world.WorldBuilder)

local Run = {}

-- The split below is by subject, so no one function is the whole game; `start` reads top to
-- bottom as the order things come up in.

local function startCombat(world: Folder)
	-- Pillar 1 (VS-01): everyone starts equal with the base sword and builds their kit from 1-of-3
	-- run upgrades. `RunDirector` owns the 5-room floor loop, Difficulty, StartRun/RetryRun, and pause.
	StyleService.start({
		isInRun = RunDirector.isInRun,
		isPaused = RunDirector.isPaused,
		tally = RunTally.add,
	})
	UpgradeService.start({
		onUpgradesChanged = CombatService.applyUpgrades,
		onCardPicked = EventReporter.onCardPicked,
		getFloor = RunDirector.getFloor,
	})
	-- Each takes the other through its `start` rather than by path (CLAUDE.md): enemies hurt players
	-- only through CombatService.hurt, so the dash's invulnerability and Co-op Downed cover every source.
	CombatService.start({
		enemies = EnemyService,
		isPaused = RunDirector.isPaused,
		onLethalDamage = ReviveService.onLethalDamage,
		onStyle = StyleService.award,
		onStyleHurt = StyleService.onHurt,
		tally = RunTally.add,
		consumeOvercharge = StyleService.consumeOvercharge,
		onBreakProps = function(player, origin, volume)
			return ArenaDressing.tryBreakInVolume(world, player, origin, volume)
		end,
		getModifiers = RunDirector.getModifiers,
	})
	CombatService.startCombatTick()
	ReviveService.start({
		world = world,
		isInRun = RunDirector.isInRun,
		onSquadWipe = RunDirector.triggerWipe,
		onPlayerDowned = CombatService.onPlayerDowned,
		onPlayerRevived = CombatService.onPlayerRevived,
		onFall = function()
			FeatService.onFall()
			EventReporter.onFall()
		end,
		onRescue = FeatService.onRescue,
		tally = RunTally.add,
		getModifiers = RunDirector.getModifiers,
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		saveProfileAsync = ProfileService.saveAsync,
		respawnAsync = RunDirector.respawnAsync,
		releaseGrab = EnemyService.releaseVictim,
		record = LogSink.record,
	})
	DropService.start({ world = world, onPickup = CombatService.applyDrop, isPaused = RunDirector.isPaused })
	EnemyService.start({
		hurt = RunDirector.raiseEnemyDamage(CombatService.hurt),
		world = world,
		onKill = function(pos: Vector3, kill: { kind: string, summoned: boolean, isBoss: boolean, by: Player? })
			local killer = kill.by or CombatService.currentAttacker()
			DropService.maybeSpawn(pos, StyleService.dropBonus(killer) + ProgressionService.dropBonus(killer))
			RunDirector.onEnemyKilled(kill, killer)
			CombatService.onEnemyKilled()
		end,
		onDamaged = function(lost: number, isBoss: boolean, by: Player?)
			RunTally.addDamage(by or CombatService.currentAttacker(), lost, isBoss)
		end,
		canGrab = CombatService.canGrab,
		setGrabbed = CombatService.setGrabbed,
		warnGrab = CombatService.warnGrab,
		warnParry = CombatService.warnParry,
		stun = CombatService.stun,
		applyFrost = CombatService.applyFrost,
		applySlow = CombatService.applySlow,
		applyArmorShred = CombatService.applyArmorShred,
		applyIceSlip = CombatService.applyIceSlip,
		applySmokeBlind = CombatService.applySmokeBlind,
		isPaused = RunDirector.isPaused,
		getModifiers = RunDirector.getModifiers,
		inArc = Melee.inArc,
		rangedFireCue = CombatAudio.rangedFireCue,
	})
end

local function startRunLoop(world: Folder)
	WaveDirector.start({
		world = world,
		getDifficulty = RunDirector.getDifficulty,
		isPaused = RunDirector.isPaused,
		getModifiers = RunDirector.getModifiers,
	})
	RunDirector.start({
		world = world,
		worldBuilder = WorldBuilder,
		waveDirector = WaveDirector,
		combatService = CombatService,
		dropService = DropService,
		enemyService = EnemyService,
		upgradeService = UpgradeService,
		onReturnLobbyRequest = function(players: { Player }): boolean
			return select(2, Travel.returnToLobby(players)) ~= "unavailable"
		end,
		getArrival = Travel.arrival,
		getLaunchArrival = Travel.launchArrival,
		isProfileSettled = ProfileService.isSettled,
		hasProtocols = ProgressionService.hasProtocols,
		beginRun = ProgressionService.beginRun,
		payRun = ProgressionService.payRun,
		payLeaver = ProgressionService.payLeaver,
		blessings = BlessingService,
		feats = FeatService,
		events = EventReporter,
		isAnyoneStanding = ReviveService.isAnyoneStanding,
		isWipeOfferActive = ReviveService.isWipeOfferActive,
		onPlayerDied = ReviveService.onCharacterDied,
		resetReviveAll = ReviveService.resetAll,
		resetStyleAll = StyleService.resetAll,
		reviveDownedAll = ReviveService.reviveDownedAll,
		bossEntryCue = CombatAudio.bossEntryCue,
	})
end

local function startSupport(world: Folder)
	-- Before anybody joins, so a player never spends their first frames with no flags resolved.
	FlagService.start({
		isStaff = Admin.isAdmin,
		record = LogSink.record,
	})
	ControlSettingsService.start({
		record = LogSink.record,
	})

	DebugService.start({
		world = world,
		runDirector = RunDirector,
		waveDirector = WaveDirector,
		enemyService = EnemyService,
		combatService = CombatService,
		upgradeService = UpgradeService,
		dropService = DropService,
		spawnPoint = Waves.spawnPoint,
		simulatePurchase = PurchaseService.simulate,
		isAdmin = Admin.isAdmin,
		onRunTouched = EventReporter.stopCounting,
		record = LogSink.record,
	})
end

local function wireRemotes()
	-- Every client->server remote, through the contract. The Dispatcher refuses a remote with no
	-- contract entry, so this list cannot quietly grow an unmetered channel.
	--
	-- `phases` answers the contract's `phase` field, one predicate per name in `Contract.PHASES`,
	-- each from the feature that owns the answer. `init` errors when this set and the contract's
	-- disagree, and `seal` when a remote the contract gives this place was left out.
	Dispatcher.init({
		place = Place.RUN,
		phases = {
			fighting = function(): boolean
				return not RunDirector.isPaused()
			end,
			standing = function(player: Player): boolean
				return not ReviveService.isDowned(player)
			end,
		},
		isAdmin = Admin.isAdmin,
	})

	Dispatcher.connect("Attack", CombatService.attack)
	Dispatcher.connect("HeavyCharge", CombatService.heavyCharge)
	Dispatcher.connect("HeavyAttack", CombatService.heavyAttack)
	Dispatcher.connect("Dash", CombatService.dash)
	Dispatcher.connect("Spin", CombatService.spin)
	Dispatcher.connect("Stinger", CombatService.stinger)
	Dispatcher.connect("OverDrive", CombatService.overDrive)
	Dispatcher.connect("Block", CombatService.block)
	Dispatcher.connect("GrabEscape", EnemyService.onGrabEscape)
	Dispatcher.connect("ChooseDifficulty", RunDirector.chooseDifficulty)
	Dispatcher.connect("StartRun", RunDirector.startRun)
	Dispatcher.connect("RetryRun", RunDirector.retryRun)
	Dispatcher.connect("ReturnToHub", RunDirector.returnToHub)
	Dispatcher.connect("SurrenderWipe", ReviveService.surrenderWipe)
	Dispatcher.connect("ReviveWindow", ReviveService.setWindow)
	Dispatcher.connect("UseGroupRevive", ReviveService.onSavedRevive)
	Dispatcher.connect("PickUpgrade", UpgradeService.onPickUpgrade)
	Dispatcher.connect("ReplaceAbility", UpgradeService.onReplaceAbility)
	Dispatcher.connect("RerollUpgrade", UpgradeService.onRerollUpgrade)
	Dispatcher.connect("ArmBlessing", BlessingService.arm)
	Dispatcher.connect("UseAbility", CombatService.useAbility)
	Dispatcher.connect("Overcharge", CombatService.overcharge)
	Dispatcher.connect("SetControlSettings", ControlSettingsService.setSettings)
	Dispatcher.connect("Diagnostic", LogSink.onClientReport)
	Dispatcher.connect("AdminCommand", DebugService.onCommand)
	Dispatcher.seal()
end

local function onPlayerRemoving(player: Player)
	-- Deferred, so it runs after every line below: a feature's `forget` can still write to the
	-- profile if it does not yield, and if nobody has taken the profile already. What
	-- a teleport owes is written before it starts. First, so an error below cannot skip it and
	-- leave the profile locked. See docs/persistence.md.
	task.defer(ProfileService.forget, player)
	-- Every feature holding per-player state forgets it here. One line per feature, in the
	-- same file as the joins, so "what leaks when somebody leaves" is answerable by reading
	-- rather than by grepping for PlayerRemoving.
	BlessingService.forget(player)
	CombatService.forget(player)
	ControlSettingsService.forget(player)
	DebugService.forget(player)
	EnemyService.forget(player)
	-- Before the revive service: losing its last undecided player can end the run there and then, and
	-- the titles are picked among whoever still has counters. The Hazañas of that end are not for them.
	RunTally.forget(player)
	FeatService.forget(player)
	ReviveService.forget(player)
	Travel.forget(player)
	UpgradeService.forget(player)
end

function Run.start()
	-- First, so everything below is inside the recording: a warning raised while the world is
	-- still being built is exactly the one nobody is in the game to see. It announces the
	-- environment and the build on the way up, which is the line every other line is read against.
	LogSink.start()

	-- Before anything that reports to it. It needs nothing below: a flag nobody has read yet has its default.
	EventReporter.startRun({
		place = Place.RUN,
		isEnabled = function(player: Player): boolean
			return FlagService.enabled("ANALYTICS", player)
		end,
		attackerKind = EnemyService.attackerKind,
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
			if product == "groupRevive" then
				ReviveService.onRevivePurchased(player)
			end
			EventReporter.onProductBought(player, product)
		end,
		record = LogSink.record,
	})

	-- Resolve uploaded greyscale VFX Decal IDs into full-res Image URIs on `ReplicatedStorage` once.
	VfxAssetResolver.start()

	-- Pure self tests, on the way up, in Studio only. They cost microseconds and they run at the
	-- moment somebody is about to find out they broke something. The same assertions run offline
	-- under `make test`, which is where they are cheap enough to run on every save. Discovered by
	-- walking, by the offline runner's rules, so the two lists cannot drift apart.
	if RunService:IsStudio() then
		SelfTests.run(Shared)
	end

	-- Early, so a profile is loading while the rest comes up.
	ProfileService.start({ record = LogSink.record })
	-- After the profiles, which it reads and watches.
	ProgressionService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		extrasFor = BlessingService.extrasFor,
		onEarned = EventReporter.onEarned,
		record = LogSink.record,
	})
	-- After the progression service, which publishes what it changes.
	FeatService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		onEarned = EventReporter.onEarned,
		record = LogSink.record,
	})
	-- After the profiles too.
	BlessingService.start({
		readProfile = ProfileService.read,
		updateProfile = ProfileService.update,
		record = LogSink.record,
	})

	-- Before the maps move: a stale Blender kit asset in Workspace.Maps would be cloned stale
	-- into every room.
	KitResolver.start({ record = LogSink.record })

	-- Before any feature: it moves the Studio-authored maps out of Workspace, and every service
	-- below takes the folder it returns.
	local world = WorldBuilder.build()
	Travel.start({ record = LogSink.record })
	Travel.startReturns({
		getDifficulty = RunDirector.getDifficulty,
		payLeaver = function(player: Player)
			ReviveService.settleLeaver(player)
			RunDirector.payLeaver(player)
		end,
	})
	-- Before the run loop, which starts and charges them.
	BlessingService.startRun({ world = world, isInRun = RunDirector.isInRun, roster = Travel.roster })

	startCombat(world)
	startRunLoop(world)
	startSupport(world)
	wireRemotes()
	-- Last: it sends an arrival back through the same path as the result screen's button.
	-- Dev-only; it refuses in production.
	SmokeService.startRun({
		getArrival = Travel.arrival,
		returnToLobby = RunDirector.returnToHub,
		isProfileSettled = ProfileService.isSettled,
		updateProfile = ProfileService.update,
		record = LogSink.record,
	})

	Players.PlayerRemoving:Connect(onPlayerRemoving)

	print(`run ready: {world:GetFullName()}`)
end

return Run
